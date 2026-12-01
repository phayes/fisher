#!/usr/bin/env python3
"""Check Fisher's WGSL shaders with Tint, Chrome's shader compiler.

Fisher's Rust tools use another shader compiler, Naga. Tint can report errors
that those checks miss, including uniformity errors: operations such as a
workgroup barrier must be reached by all participating shader invocations
(parallel shader calls), not just those taking one branch.

This script compiles every `.wgsl` file below the supplied directory and prints
compiler diagnostics. It does not execute shaders. Chrome runs without a
browser window and uses SwiftShader, a software WebGPU adapter that works on
the CPU, so no physical GPU is needed.

Run it from the repository root, using a new or empty output directory to
avoid checking stale files left by an earlier export:

    cargo run --locked -- emit-wgsl target/wgsl
    python3 tools/tint-check/check.py target/wgsl

Requirements: Python 3.8 or later and Google Chrome or Chromium with WebGPU
support. No additional Python packages are needed.

- Chrome is found on `PATH` or in the usual macOS location. Set `CHROME` to an
  executable path or command name to choose another installation.
- Set `TINT_CHECK_CHROME_FLAGS` to pass extra flags, for example `--no-sandbox`
  where Chrome's sandbox cannot start.
- Set `TINT_CHECK_TIMEOUT` to change the report timeout in seconds (default 300).

Pass the whole export directory, not its `plain/` or `subgroups/` subdirectory.
Files whose relative paths start with `subgroups/` get an `enable subgroups;`
directive, which Tint requires for operations within subgroups. If the adapter
cannot support subgroups, these files are skipped and the check is incomplete.

The directory must not contain symbolic links; the check stops if it finds one.

Diagnostics use `file:line:column: type: message`, followed by the source line.
Line numbers refer to the files of this export; a later export can order
declarations differently.

Exit status:

- 0: every file was checked and none has an error.
- 1: every file was checked and at least one has an error.
- 2: the check is incomplete or cannot be trusted. Causes include a missing or
  stalled Chrome, an invalid setting, a symbolic link, no WebGPU adapter, no
  subgroup support, a report that does not cover exactly the files sent, and
  wrong results from the control shaders.

The controls check that a barrier reached by all invocations is accepted and
one reached by only some is rejected.

`test_check.py` beside this file tests the failure cases without Chrome:

    python3 -m unittest discover -s tools/tint-check
"""

import hmac
import http.server
import json
import math
import os
import secrets
import shlex
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

CHROME_NAMES = ["google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "chrome"]
MACOS_CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# Run WebGPU without a browser window on the software adapter. Disable startup
# prompts, background network activity, sync and extensions.
CHROME_FLAGS = [
    "--headless=new",
    "--enable-unsafe-webgpu",
    "--use-webgpu-adapter=swiftshader",
    "--no-first-run",
    "--no-default-browser-check",
    "--disable-background-networking",
    "--disable-sync",
    "--disable-extensions",
]
PAGE = Path(__file__).with_name("page.html")
# Seconds allowed for `chrome --version` to answer.
VERSION_TIMEOUT = 30
# Largest report accepted from the page, in bytes.
MAX_REPORT_BYTES = 64 * 1024 * 1024


class CheckError(Exception):
    """The check could not run or its result cannot be trusted (exit status 2)."""


def read_settings(environ):
    """Return `(extra_flags, timeout)` from the environment.

    `extra_flags` is the parsed `TINT_CHECK_CHROME_FLAGS` list. `timeout` is
    `TINT_CHECK_TIMEOUT` in seconds. Raise `CheckError` for unbalanced quotes in
    the flags or a timeout that is not a finite positive number.
    """
    try:
        extra_flags = shlex.split(environ.get("TINT_CHECK_CHROME_FLAGS", ""))
    except ValueError as error:
        raise CheckError("TINT_CHECK_CHROME_FLAGS could not be parsed: %s" % error)
    text = environ.get("TINT_CHECK_TIMEOUT", "300")
    try:
        timeout = float(text)
    except ValueError:
        timeout = math.nan
    if not (math.isfinite(timeout) and timeout > 0):
        raise CheckError(
            "TINT_CHECK_TIMEOUT must be a finite positive number of seconds, not %r." % text)
    return extra_flags, timeout


def collect_shaders(root):
    """Return the contents of every `.wgsl` file under `root`, keyed by path.

    Keys are paths relative to `root` with `/` separators. Each file is read
    once, here, so later changes on disk cannot alter what is checked. Raise
    `CheckError` for a symbolic link, an unreadable entry, or no shaders at all.
    """
    def unreadable(error):
        raise CheckError("could not read %s: %s" % (error.filename, error.strerror))

    shaders = {}
    for directory, subdirectories, names in os.walk(root, onerror=unreadable, followlinks=False):
        for name in subdirectories + names:
            path = Path(directory, name)
            # A link could point outside `root` or change target between checks.
            if path.is_symlink():
                raise CheckError("symbolic links are not supported: %s" % path)
        for name in names:
            path = Path(directory, name)
            if path.suffix != ".wgsl":
                continue
            if not path.is_file():
                raise CheckError("not a regular file: %s" % path)
            try:
                shaders[path.relative_to(root).as_posix()] = path.read_bytes()
            except OSError as error:
                raise CheckError("could not read %s: %s" % (path, error.strerror))
    if not shaders:
        raise CheckError("no .wgsl files under %s" % root)
    return shaders


def find_chrome(environ):
    """Return the Chrome path selected by `CHROME` or the default search.

    Return `None` if it cannot be found. An unresolved `CHROME` setting does not
    fall back to another installation.
    """
    chosen = environ.get("CHROME")
    if chosen:
        return chosen if Path(chosen).is_file() else shutil.which(chosen)
    for name in CHROME_NAMES:
        found = shutil.which(name)
        if found:
            return found
    return MACOS_CHROME if Path(MACOS_CHROME).is_file() else None


def chrome_version(chrome):
    """Return the version line printed by `chrome --version`.

    Raise `CheckError` if Chrome cannot be started or does not answer within
    `VERSION_TIMEOUT` seconds.
    """
    try:
        result = subprocess.run(
            [chrome, "--version"], capture_output=True, text=True, timeout=VERSION_TIMEOUT)
    except subprocess.TimeoutExpired:
        raise CheckError(
            "Chrome at %s did not report its version within %d seconds."
            % (chrome, VERSION_TIMEOUT))
    except OSError as error:
        raise CheckError("could not start Chrome at %s: %s" % (chrome, error))
    return result.stdout.strip() or "unknown version"


def make_handler(shaders, token, state):
    """Return an HTTP handler for the checker page and the shaders.

    `shaders` maps relative paths to file contents. `token` is the secret that
    the page URL carries and the report must repeat. The handler stores the
    first valid report in `state["report"]`, or a description of a malformed
    one in `state["problem"]`, then signals `state["done"]`.
    """
    manifest = json.dumps(sorted(shaders)).encode()

    class Handler(http.server.BaseHTTPRequestHandler):
        def send_body(self, body, content_type):
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def has_token(self):
            # Only the page opened by this run knows the token.
            query = self.path.partition("?")[2]
            return hmac.compare_digest(query, "token=" + token)

        def do_GET(self):
            path = self.path.partition("?")[0]
            if path == "/" and self.has_token():
                self.send_body(PAGE.read_bytes(), "text/html; charset=utf-8")
            elif path == "/manifest.json":
                self.send_body(manifest, "application/json")
            elif path.startswith("/wgsl/") and path[len("/wgsl/"):] in shaders:
                self.send_body(shaders[path[len("/wgsl/"):]], "text/plain; charset=utf-8")
            else:
                self.send_error(404)

        def do_POST(self):
            if self.path.partition("?")[0] != "/result" or not self.has_token():
                self.send_error(403)
                return
            # Keep the first report; ignore anything sent after it.
            if state["done"].is_set():
                self.send_error(409)
                return
            try:
                length = int(self.headers.get("Content-Length", ""))
                if not 0 <= length <= MAX_REPORT_BYTES:
                    raise ValueError("report of %d bytes is outside the accepted size" % length)
                state["report"] = json.loads(self.rfile.read(length).decode("utf-8"))
            except ValueError as error:
                state["problem"] = "the report could not be read: %s" % error
            self.send_body(b"", "text/plain")
            state["done"].set()

        def log_message(self, *args):
            pass

    return Handler


def run_chrome(chrome, shaders, extra_flags, timeout):
    """Compile `shaders` in Chrome without a browser window and return its report.

    `chrome` is the executable, `shaders` maps relative paths to file contents,
    `extra_flags` are added to the command line, and `timeout` is the number of
    seconds to wait for the report. The report is returned as parsed JSON and is
    not yet validated. Raise `CheckError` if Chrome cannot be started, exits
    early, sends an unreadable report, or sends none in time.
    """
    token = secrets.token_urlsafe(24)
    state = {"done": threading.Event(), "report": None, "problem": None}
    server = profile = log = process = None
    try:
        # Serve the page and shaders on a local port chosen by the system.
        server = http.server.ThreadingHTTPServer(
            ("127.0.0.1", 0), make_handler(shaders, token, state))
        threading.Thread(target=server.serve_forever, daemon=True).start()
        profile = tempfile.mkdtemp(prefix="fisher-tint-check-")
        log = tempfile.TemporaryFile()
        url = "http://127.0.0.1:%d/?token=%s" % (server.server_address[1], token)
        command = [chrome, *CHROME_FLAGS, "--user-data-dir=" + profile, *extra_flags, url]
        try:
            process = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=log)
        except OSError as error:
            raise CheckError("could not start Chrome at %s: %s" % (chrome, error))

        # Wait for the report, Chrome's exit, or the deadline.
        deadline = time.monotonic() + timeout
        reason = None
        while not state["done"].wait(0.25):
            if process.poll() is not None:
                # Chrome may have reported just before exiting.
                if not state["done"].wait(1):
                    reason = "exited early"
                break
            if time.monotonic() >= deadline:
                reason = "timed out after %g seconds" % timeout
                break
        if state["problem"]:
            raise CheckError(state["problem"])
        if state["report"] is None:
            log.seek(0)
            tail = log.read().decode(errors="replace").strip().splitlines()[-15:]
            detail = "\n".join(tail)
            raise CheckError(
                "Chrome %s without reporting results.%s"
                % (reason or "stopped", "\n" + detail if detail else ""))
        return state["report"]
    finally:
        if process is not None:
            process.terminate()
            try:
                process.wait(10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        if server is not None:
            server.shutdown()
            server.server_close()
        if log is not None:
            log.close()
        if profile is not None:
            shutil.rmtree(profile, ignore_errors=True)


def validate_report(report, names):
    """Check that `report` is well formed and covers exactly the files `names`.

    Return its list of file entries. Raise `CheckError` if the page reported a
    failure, the controls gave the wrong verdicts, a field has the wrong type,
    or the reported files are not exactly `names`, each once.
    """
    if not isinstance(report, dict):
        raise CheckError("the report is not a JSON object.")
    if report.get("fatal"):
        raise CheckError("the check could not run: %s" % report["fatal"])

    # Refuse results from a compiler that gets the known cases wrong.
    accepted, rejected = report.get("controlAccepted"), report.get("controlRejected")
    if accepted is not True or rejected is not True:
        raise CheckError(
            "the control shaders gave the wrong verdicts (valid shader accepted: %s, "
            "non-uniform barrier rejected: %s). Results are not trustworthy."
            % (accepted, rejected))

    # Check the shape of every entry before using any of it.
    entries = report.get("files")
    if not isinstance(entries, list):
        raise CheckError("the report has no list of files.")
    for entry in entries:
        well_formed = (
            isinstance(entry, dict)
            and isinstance(entry.get("file"), str)
            and isinstance(entry.get("skipped"), bool)
            and isinstance(entry.get("messages"), list)
            and all(
                isinstance(message, dict)
                and isinstance(message.get("type"), str)
                and isinstance(message.get("text"), str)
                and type(message.get("line")) is int
                and type(message.get("column")) is int
                and isinstance(message.get("source", ""), str)
                for message in entry["messages"])
        )
        if not well_formed:
            raise CheckError("the report has a malformed file entry: %r" % (entry,))

    # Require one result for each file sent: none missing, extra or repeated.
    reported = [entry["file"] for entry in entries]
    missing = sorted(set(names) - set(reported))
    extra = sorted(set(reported) - set(names))
    repeated = sorted({name for name in reported if reported.count(name) > 1})
    if missing or extra or repeated:
        raise CheckError(
            "the report does not cover exactly the %d file(s) sent (missing: %s; "
            "unexpected: %s; repeated: %s)."
            % (len(names), missing[:5] or "none", extra[:5] or "none", repeated[:5] or "none"))
    return entries


def check(arguments, environ):
    """Run the whole check and return the exit status 0 or 1.

    `arguments` holds the directory to check. Raise `CheckError` for anything
    that leaves the check incomplete or untrustworthy.
    """
    # Read every setting before starting anything.
    extra_flags, timeout = read_settings(environ)
    root = Path(arguments[0]).resolve()
    if not root.is_dir():
        raise CheckError("not a directory: %s" % root)
    shaders = collect_shaders(root)

    # Find Chrome and say which one is used.
    chrome = find_chrome(environ)
    if chrome is None:
        raise CheckError(
            "Chrome not found. Install Google Chrome or Chromium, or set CHROME to "
            "its executable. Nothing was checked.")
    print("Chrome: %s (%s)" % (chrome_version(chrome), chrome))

    # Compile everything in the browser and check the report is complete.
    report = run_chrome(chrome, shaders, extra_flags, timeout)
    entries = validate_report(report, list(shaders))
    print("Adapter: %s" % report.get("adapter", "unknown"))

    # Print diagnostics and count files with errors or missing coverage.
    failed, skipped = [], 0
    for entry in entries:
        skipped += entry["skipped"]
        for message in entry["messages"]:
            print("%s:%d:%d: %s: %s" % (
                entry["file"], message["line"], message["column"], message["type"],
                message["text"]))
            if message.get("source"):
                print("    %s" % message["source"])
        if any(message["type"] == "error" for message in entry["messages"]):
            failed.append(entry["file"])
    print("Checked %d file(s): %d with errors." % (len(entries) - skipped, len(failed)))
    if skipped:
        raise CheckError(
            "%d subgroup file(s) were not checked because the adapter does not "
            "support the `subgroups` feature." % skipped)
    return 1 if failed else 0


def main(arguments, environ):
    """Run the command line and return its exit status."""
    if len(arguments) != 1 or arguments[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0 if arguments and arguments[0] in ("-h", "--help") else 2
    try:
        return check(arguments, environ)
    except CheckError as error:
        sys.stdout.flush()
        print("error: %s" % error, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:], os.environ))
