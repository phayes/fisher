#!/usr/bin/env python3
"""Compile Taadle's WGSL shaders with Tint, Chrome's shader compiler.

Use this check alongside Taadle's Rust checks, which use the Naga compiler.
Tint can catch errors those checks miss, including uniformity errors. For
example, every invocation (parallel shader call) in a workgroup must reach a
workgroup barrier, which waits for those calls to synchronize.

The checker reads every `.wgsl` file below the supplied directory and prints
compiler diagnostics without executing the shaders. Chrome runs without a
window and uses SwiftShader, which provides WebGPU on the CPU. No physical
GPU is needed.

Run from the repository root. Use a new or empty export directory so files
left by an earlier export are not included:

    cargo run --locked -- emit-wgsl target/wgsl
    python3 tools/tint-check/check.py target/wgsl

Requirements: Python 3.8 or later and Google Chrome or Chromium with WebGPU
support. No additional Python packages are needed.

- Set `CHROME` to an executable path or command name to select Chrome.
  Otherwise, the checker searches `PATH`, then the usual macOS location.
- Set `TINT_CHECK_CHROME_FLAGS` to add command-line flags. Use shell quoting
  for values containing spaces. For example, use `--no-sandbox` where Chrome's
  sandbox cannot start.
- Set `TINT_CHECK_TIMEOUT` to a finite positive number of seconds to wait for
  the report (default 300).

Pass the whole export directory, including both `plain/` and `subgroups/`.
Files with relative paths starting with `subgroups/` receive the directive
`enable subgroups;`. Tint requires it for operations that let smaller groups
of shader calls cooperate within a workgroup. If the adapter lacks subgroup
support, those files are skipped and the check is incomplete.

The checker rejects symbolic links found inside the supplied directory. It
also rejects shader file names with characters other than letters, digits,
`.`, `_`, `-` and `=`, because the page requests each file by name in a URL.

Diagnostics use `file:line:column: type: message`, followed by the source line
when available. Line numbers refer to this export; exporting again can change
the order of declarations.

Exit status:

- 0: every file was checked and none has an error.
- 1: every file was checked and at least one has an error.
- 2: the check is incomplete or cannot be trusted. Possible causes include
  missing or stalled Chrome, invalid settings, a symbolic link inside the
  directory, no WebGPU adapter, unsupported subgroups, missing or duplicate
  file results, unexpected files in the report, or failed control checks.

The control checks compile two small shaders with known outcomes: a barrier
reached by all invocations must be accepted, and one reached by only some
must be rejected.

Run `test_check.py` to check success and failure handling without Chrome:

    python3 -m unittest discover -s tools/tint-check
"""

import hmac
import http.server
import json
import math
import os
import re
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
# Use SwiftShader without a browser window, and disable first-run prompts,
# default-browser checks, background networking, sync, and extensions.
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
# Time limit in seconds for the Chrome version command.
VERSION_TIMEOUT = 30
# Maximum report body size in bytes.
MAX_REPORT_BYTES = 64 * 1024 * 1024
# Relative shader paths the checker accepts: these need no escaping in a URL.
SAFE_NAME = re.compile(r"[A-Za-z0-9._=-]+(/[A-Za-z0-9._=-]+)*")
# Diagnostic types WebGPU defines. Only `error` fails a shader.
MESSAGE_TYPES = ("error", "warning", "info")


class CheckError(Exception):
    """Signal an incomplete or untrustworthy check; the CLI returns exit status 2."""


def read_settings(environ):
    """Return `(extra_flags, timeout)` from the environment mapping.

    Parse `TINT_CHECK_CHROME_FLAGS` into a list using shell quoting, defaulting
    to no extra flags. Read `TINT_CHECK_TIMEOUT` in seconds, defaulting to 300.
    Raise `CheckError` if the flags cannot be parsed or the timeout is not a
    finite positive number.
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
    """Return `.wgsl` file bytes keyed by paths relative to directory `root`.

    Keys use `/` separators. The returned contents are used throughout the
    check, so changes after reading a file do not affect its compilation.
    Raise `CheckError` for symbolic links inside `root`, directory traversal
    errors, unreadable or non-regular `.wgsl` files, or no `.wgsl` files.
    """
    def unreadable(error):
        raise CheckError("could not read %s: %s" % (error.filename, error.strerror))

    shaders = {}
    for directory, subdirectories, names in os.walk(root, onerror=unreadable, followlinks=False):
        for name in subdirectories + names:
            path = Path(directory, name)
            # Reject file and directory links, including those without a `.wgsl` suffix.
            if path.is_symlink():
                raise CheckError("symbolic links are not supported: %s" % path)
        for name in names:
            path = Path(directory, name)
            if path.suffix != ".wgsl":
                continue
            if not path.is_file():
                raise CheckError("not a regular file: %s" % path)
            # The page asks for each file by name in a URL. Refuse names that a
            # URL would read differently, such as ones containing `?` or `#`.
            relative = path.relative_to(root).as_posix()
            if not SAFE_NAME.fullmatch(relative):
                raise CheckError(
                    "unsupported characters in file name: %s (use letters, digits, "
                    "`.`, `_`, `-` and `=`)" % path)
            try:
                shaders[relative] = path.read_bytes()
            except OSError as error:
                raise CheckError("could not read %s: %s" % (path, error.strerror))
    if not shaders:
        raise CheckError("no .wgsl files under %s" % root)
    return shaders


def find_chrome(environ):
    """Return a Chrome path using the environment mapping, or `None` if not found.

    A nonempty `CHROME` selects a file path or a command on `PATH`; if it is
    not found, do not try other installations. Otherwise search `PATH`, then
    the usual macOS location. Finding a file does not prove it can run.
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
    """Return trimmed stdout from `chrome --version`, or `"unknown version"`.

    `chrome` is an executable path or command name. Raise `CheckError` if it
    cannot start or finish within `VERSION_TIMEOUT` seconds. The command's
    exit status is not checked.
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
    """Return an HTTP handler class that serves the page, file list, and shaders.

    `shaders` maps relative paths to file bytes. Requests for the page and
    report submission must include the secret `token` in the URL. The file
    list and shader contents do not require it.

    `state` holds a `done` threading event and `report` and `problem` values.
    An accepted submission stores parsed JSON in `report`, or a read error
    in `problem`, then sets `done`. Report contents are validated separately.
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
            # Require the exact token query supplied in this run's page URL.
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
            report = problem = None
            try:
                length = int(self.headers.get("Content-Length", ""))
                if not 0 <= length <= MAX_REPORT_BYTES:
                    raise ValueError("report of %d bytes is outside the accepted size" % length)
                report = json.loads(self.rfile.read(length).decode("utf-8"))
            except ValueError as error:
                problem = "the report could not be read: %s" % error
            # Keep only the first submission, even if two arrive together.
            with state["lock"]:
                if state["done"].is_set():
                    self.send_error(409)
                    return
                state["report"], state["problem"] = report, problem
                state["done"].set()
            self.send_body(b"", "text/plain")

        def log_message(self, *args):
            pass

    return Handler


def run_chrome(chrome, shaders, extra_flags, timeout):
    """Return the parsed report from compiling `shaders` in headless Chrome.

    `chrome` is an executable path or command name. `shaders` maps relative
    paths to file bytes, and `extra_flags` adds Chrome command-line arguments.
    `timeout` is the report wait limit in seconds. The caller must validate
    the returned JSON before using its results.

    Raise `CheckError` if Chrome cannot start, exits before reporting, sends
    an unreadable report, or does not report in time. Stop Chrome and remove
    its temporary profile when finished.
    """
    token = secrets.token_urlsafe(24)
    state = {
        "done": threading.Event(),
        "lock": threading.Lock(),
        "report": None,
        "problem": None,
    }
    server = profile = log = process = None
    try:
        # Start a local server on an available port and give Chrome a fresh profile.
        try:
            server = http.server.ThreadingHTTPServer(
                ("127.0.0.1", 0), make_handler(shaders, token, state))
        except OSError as error:
            raise CheckError("could not start the local server: %s" % error)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            profile = tempfile.mkdtemp(prefix="taadle-tint-check-")
            log = tempfile.TemporaryFile()
        except OSError as error:
            raise CheckError("could not create temporary files: %s" % error)
        url = "http://127.0.0.1:%d/?token=%s" % (server.server_address[1], token)
        command = [chrome, *CHROME_FLAGS, "--user-data-dir=" + profile, *extra_flags, url]
        try:
            process = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=log)
        except OSError as error:
            raise CheckError("could not start Chrome at %s: %s" % (chrome, error))

        # Wait until a report arrives, Chrome exits, or the timeout expires.
        deadline = time.monotonic() + timeout
        reason = None
        while not state["done"].wait(0.25):
            if process.poll() is not None:
                # Allow time to finish receiving a report sent just before exit.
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
    """Return file entries after checking the report structure and coverage.

    `report` is parsed JSON; `names` lists the shader paths sent to Chrome.
    Raise `CheckError` for a reported fatal error, failed or missing control
    checks, malformed file entries or messages, or paths that do not match
    `names` exactly once each. Entries may still contain errors or skips.
    """
    if not isinstance(report, dict):
        raise CheckError("the report is not a JSON object.")
    if report.get("fatal"):
        raise CheckError("the check could not run: %s" % report["fatal"])

    # Both control shaders must produce their expected outcomes.
    accepted, rejected = report.get("controlAccepted"), report.get("controlRejected")
    if accepted is not True or rejected is not True:
        raise CheckError(
            "the control shaders gave the wrong verdicts (valid shader accepted: %s, "
            "non-uniform barrier rejected: %s). Results are not trustworthy."
            % (accepted, rejected))

    # Check required fields and their types before reading file diagnostics.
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
                and message.get("type") in MESSAGE_TYPES
                and isinstance(message.get("text"), str)
                and type(message.get("line")) is int
                and type(message.get("column")) is int
                and isinstance(message.get("source", ""), str)
                for message in entry["messages"])
        )
        if not well_formed:
            raise CheckError("the report has a malformed file entry: %r" % (entry,))

    # Require each submitted file exactly once, with no unexpected files.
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
    """Print compiler diagnostics and return 0 for no errors or 1 for shader errors.

    `arguments` must contain one directory path; `environ` supplies settings.
    Both statuses require complete coverage and successful control checks.
    Raise `CheckError` if the check is incomplete or its report is invalid.
    """
    # Validate flags and timeout, then read the shader files before starting Chrome.
    extra_flags, timeout = read_settings(environ)
    root = Path(arguments[0]).resolve()
    if not root.is_dir():
        raise CheckError("not a directory: %s" % root)
    shaders = collect_shaders(root)

    # Select Chrome and print its version and executable path.
    chrome = find_chrome(environ)
    if chrome is None:
        raise CheckError(
            "Chrome not found. Install Google Chrome or Chromium, or set CHROME to "
            "its executable. Nothing was checked.")
    print("Chrome: %s (%s)" % (chrome_version(chrome), chrome))

    # Compile the shaders, then validate the report and its file coverage.
    report = run_chrome(chrome, shaders, extra_flags, timeout)
    entries = validate_report(report, list(shaders))
    print("Adapter: %s" % report.get("adapter", "unknown"))

    # Print diagnostics and count files with errors and files skipped.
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
    """Handle CLI arguments and return an exit status.

    `arguments` excludes the program name; `environ` supplies settings.
    Print usage for help or invalid arguments. Return 0 for help or a clean
    check, 1 for shader errors, and 2 for invalid arguments or `CheckError`.
    """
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
