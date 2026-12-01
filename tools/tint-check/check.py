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

Diagnostics use `file:line:column: type: message`, followed by the source line.
Line numbers refer to the files of this export; a later export can order
declarations differently. Exit status is 0 when all files
were checked without errors, 1 for shader errors, and 2 for a reported setup
failure, an incomplete check, or unexpected results from the control shaders.
The controls check that a barrier reached by all invocations is accepted and
one reached by only some is rejected.
"""

import http.server
import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import threading
from pathlib import Path

CHROME_NAMES = ["google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "chrome"]
MACOS_CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# Use WebGPU without a browser window or physical GPU. `run_chrome` supplies
# a temporary profile so the default launch does not use the user's profile.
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


def find_chrome():
    """Return the Chrome path selected by `CHROME` or the default search.

    Return `None` if it cannot be found. An unresolved `CHROME` setting does not
    fall back to another installation.
    """
    chosen = os.environ.get("CHROME")
    if chosen:
        return chosen if Path(chosen).is_file() else shutil.which(chosen)
    for name in CHROME_NAMES:
        found = shutil.which(name)
        if found:
            return found
    return MACOS_CHROME if Path(MACOS_CHROME).is_file() else None


def make_handler(root, files, state):
    """Return an HTTP handler for the checker page and shader files.

    `files` lists shader paths relative to `root`. The handler stores the
    browser's result in `state["report"]` and signals `state["done"]` on receipt.
    """
    allowed = set(files)

    class Handler(http.server.BaseHTTPRequestHandler):
        def send_body(self, body, content_type):
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path == "/":
                self.send_body(PAGE.read_bytes(), "text/html; charset=utf-8")
            elif self.path == "/manifest.json":
                self.send_body(json.dumps(files).encode(), "application/json")
            elif self.path.startswith("/wgsl/") and self.path[len("/wgsl/"):] in allowed:
                # Serve only paths listed in the shader manifest.
                body = (root / self.path[len("/wgsl/"):]).read_bytes()
                self.send_body(body, "text/plain; charset=utf-8")
            else:
                self.send_error(404)

        def do_POST(self):
            if self.path != "/result":
                self.send_error(404)
                return
            length = int(self.headers.get("Content-Length", 0))
            state["report"] = json.loads(self.rfile.read(length))
            self.send_body(b"", "text/plain")
            state["done"].set()

        def log_message(self, *args):
            pass

    return Handler


def run_chrome(chrome, root, files, timeout):
    """Compile shaders in Chrome without a browser window and return its report.

    `chrome` is the executable; `files` contains shader paths relative to
    `root`. The report timeout is `timeout` seconds. If Chrome exits early
    or times out without reporting, print a diagnostic to stderr and return
    `None`. Launch errors propagate to the caller.
    """
    state = {"done": threading.Event(), "report": None}
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), make_handler(root, files, state))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    profile = tempfile.mkdtemp(prefix="fisher-tint-check-")
    extra = shlex.split(os.environ.get("TINT_CHECK_CHROME_FLAGS", ""))
    url = "http://127.0.0.1:%d/" % server.server_address[1]
    command = [chrome, *CHROME_FLAGS, "--user-data-dir=" + profile, *extra, url]
    log = tempfile.TemporaryFile()
    process = subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=log)
    try:
        # Stop waiting if Chrome exits or the report timeout expires.
        waited = 0.0
        while not state["done"].wait(0.5):
            waited += 0.5
            if process.poll() is not None or waited >= timeout:
                break
    finally:
        process.terminate()
        try:
            process.wait(10)
        except subprocess.TimeoutExpired:
            process.kill()
        server.shutdown()
        shutil.rmtree(profile, ignore_errors=True)
    if state["report"] is None:
        reason = "timed out after %d seconds" % timeout if waited >= timeout else "exited early"
        log.seek(0)
        tail = log.read().decode(errors="replace").strip().splitlines()[-15:]
        print("error: Chrome %s without reporting results." % reason, file=sys.stderr)
        print("\n".join(tail), file=sys.stderr)
    return state["report"]


def main(arguments):
    if len(arguments) != 1 or arguments[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0 if arguments and arguments[0] in ("-h", "--help") else 2

    # Find shaders recursively under the supplied directory.
    root = Path(arguments[0]).resolve()
    files = sorted(
        path.relative_to(root).as_posix()
        for path in root.rglob("*.wgsl")
        # Leave out links that point outside the directory.
        if path.is_file() and root in path.resolve().parents
    )
    if not files:
        print("error: no .wgsl files under %s" % root, file=sys.stderr)
        return 2

    # Report the Chrome installation used for this check.
    chrome = find_chrome()
    if chrome is None:
        print(
            "error: Chrome not found. Install Google Chrome or Chromium, or set CHROME to "
            "its executable. Nothing was checked.",
            file=sys.stderr,
        )
        return 2
    try:
        version = subprocess.run([chrome, "--version"], capture_output=True, text=True)
    except OSError as error:
        print("error: could not start Chrome at %s: %s" % (chrome, error), file=sys.stderr)
        return 2
    print("Chrome: %s (%s)" % (version.stdout.strip() or "unknown version", chrome))

    # Request the browser compilation report.
    try:
        timeout = float(os.environ.get("TINT_CHECK_TIMEOUT", "300"))
    except ValueError:
        print("error: TINT_CHECK_TIMEOUT must be a number of seconds.", file=sys.stderr)
        return 2
    try:
        report = run_chrome(chrome, root, files, timeout)
    except OSError as error:
        print("error: could not start Chrome at %s: %s" % (chrome, error), file=sys.stderr)
        return 2
    if report is None:
        return 2
    if report.get("fatal"):
        print("error: the check could not run: %s" % report["fatal"], file=sys.stderr)
        return 2
    print("Adapter: %s" % report.get("adapter", "unknown"))

    # Require both control shaders to give their expected results.
    if not (report.get("controlAccepted") and report.get("controlRejected")):
        print(
            "error: the control shaders gave the wrong verdicts (valid shader accepted: %s, "
            "non-uniform barrier rejected: %s). Results are not trustworthy."
            % (report.get("controlAccepted"), report.get("controlRejected")),
            file=sys.stderr,
        )
        return 2

    # Print diagnostics and count files with errors or missing coverage.
    failed, skipped = [], 0
    for entry in report["files"]:
        skipped += entry["skipped"]
        for message in entry["messages"]:
            print("%s:%d:%d: %s: %s" % (
                entry["file"], message["line"], message["column"], message["type"],
                message["text"]))
            if message.get("source"):
                print("    %s" % message["source"])
        if any(message["type"] == "error" for message in entry["messages"]):
            failed.append(entry["file"])
    checked = len(report["files"]) - skipped
    print("Checked %d file(s): %d with errors." % (checked, len(failed)))
    if skipped:
        print(
            "error: %d subgroup file(s) were not checked because the adapter does not "
            "support the `subgroups` feature." % skipped,
            file=sys.stderr,
        )
        return 2
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
