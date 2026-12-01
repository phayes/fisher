"""Tests for `check.py` that need no browser.

A small stand-in program plays the part of Chrome. It answers `--version`,
then sends `check.py` a report chosen by the `FAKE_CHROME_MODE` environment
variable, so each test can show how the checker treats one kind of report.

Run from the repository root:

    python3 -m unittest discover -s tools/tint-check
"""

import os
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

CHECK = Path(__file__).with_name("check.py")

# The stand-in for Chrome. Its last argument is the page URL, as for Chrome.
FAKE_CHROME = textwrap.dedent('''\
    #!/usr/bin/env python3
    import json, os, sys, time, urllib.request

    mode = os.environ.get("FAKE_CHROME_MODE", "ok")
    if "--version" in sys.argv:
        if mode == "stall-version":
            time.sleep(600)
        print("Fake Chrome 1.0")
        sys.exit(0)
    if mode == "exit-early":
        sys.exit(3)
    if mode == "stall":
        time.sleep(600)

    page = sys.argv[-1]
    origin, _, query = page.partition("/?")
    files = json.load(urllib.request.urlopen(origin + "/manifest.json"))

    def entry(name, messages=()):
        return {"file": name, "skipped": False, "messages": list(messages)}

    error = {"type": "error", "line": 3, "column": 5, "text": "made-up error", "source": "x"}
    report = {"adapter": "fake", "subgroups": True, "controlAccepted": True,
              "controlRejected": True, "files": [entry(name) for name in files]}
    if mode == "shader-error":
        report["files"][0] = entry(files[0], [error])
    elif mode == "echo-source":
        # Report what the server sends for the first file, to show where it reads from.
        text = urllib.request.urlopen(origin + "/wgsl/" + files[0]).read().decode()
        report["files"][0] = entry(files[0], [dict(error, type="info", text=text.strip())])
    elif mode == "no-files":
        report["files"] = []
    elif mode == "missing-file":
        report["files"].pop()
    elif mode == "extra-file":
        report["files"].append(entry("plain/not_sent.wgsl"))
    elif mode == "repeated-file":
        report["files"].append(entry(files[0]))
    elif mode == "malformed-entry":
        report["files"][0] = {"file": files[0], "skipped": "no", "messages": []}
    elif mode == "malformed-message":
        report["files"][0] = entry(files[0], [{"type": "error", "line": "3"}])
    elif mode == "not-an-object":
        report = ["not", "a", "report"]
    elif mode == "controls-wrong":
        report["controlRejected"] = False
    elif mode == "controls-absent":
        del report["controlAccepted"]
    elif mode == "fatal":
        report = {"fatal": "no WebGPU adapter was found", "files": []}
    elif mode == "skipped-subgroups":
        report["subgroups"] = False
        for item in report["files"]:
            item["skipped"] = item["file"].startswith("subgroups/")

    body = json.dumps(report).encode()
    if mode == "not-json":
        body = b"{ this is not JSON"
    if mode in ("wrong-token", "no-token"):
        # A report from a process that does not know this run's token.
        query = "token=guess" if mode == "wrong-token" else ""
        target = origin + "/result" + ("?" + query if query else "")
        try:
            urllib.request.urlopen(urllib.request.Request(target, data=body, method="POST"))
        except Exception:
            pass
        sys.exit(0)
    urllib.request.urlopen(urllib.request.Request(origin + "/result?" + query, data=body, method="POST"))
    time.sleep(600)
''')


class CheckerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        # Resolved, so paths in messages match on systems where the temporary
        # directory is itself reached through a link.
        base = self.base = Path(self.temp.name).resolve()
        # Shaders to check: one plain file and one subgroup file.
        self.shaders = base / "wgsl"
        (self.shaders / "plain").mkdir(parents=True)
        (self.shaders / "subgroups").mkdir()
        (self.shaders / "plain" / "a.wgsl").write_text("fn a() {}\n")
        (self.shaders / "subgroups" / "b.wgsl").write_text("fn b() {}\n")
        # The stand-in browser, and a private directory for temporary files so a
        # test can see whether anything was left behind.
        self.chrome = base / "fake-chrome"
        self.chrome.write_text(FAKE_CHROME)
        self.chrome.chmod(self.chrome.stat().st_mode | stat.S_IXUSR)
        self.scratch = base / "tmp"
        self.scratch.mkdir()

    def tearDown(self):
        self.temp.cleanup()

    def run_check(self, mode="ok", directory=None, **environment):
        """Run check.py against the stand-in browser and return the finished process."""
        env = dict(os.environ, CHROME=str(self.chrome), FAKE_CHROME_MODE=mode,
                   TMPDIR=str(self.scratch), TINT_CHECK_TIMEOUT="20")
        env.pop("TINT_CHECK_CHROME_FLAGS", None)
        env.update(environment)
        return subprocess.run(
            [sys.executable, str(CHECK), str(directory or self.shaders)],
            env=env, capture_output=True, text=True, timeout=120)

    def assert_untrusted(self, result, expected_text):
        """Assert exit status 2, the reason on stderr, and no leftover temporary files."""
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn(expected_text, result.stderr)
        self.assertEqual(list(self.scratch.iterdir()), [])

    def test_complete_clean_report_passes(self):
        result = self.run_check("ok")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("Chrome: Fake Chrome 1.0", result.stdout)
        self.assertIn("Checked 2 file(s): 0 with errors.", result.stdout)
        self.assertEqual(list(self.scratch.iterdir()), [])

    def test_shader_error_fails_with_status_one(self):
        result = self.run_check("shader-error")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("plain/a.wgsl:3:5: error: made-up error", result.stdout)
        self.assertIn("Checked 2 file(s): 1 with errors.", result.stdout)

    def test_report_must_cover_exactly_the_files_sent(self):
        for mode, detail in [
            ("no-files", "missing: ['plain/a.wgsl', 'subgroups/b.wgsl']"),
            ("missing-file", "missing: ['subgroups/b.wgsl']"),
            ("extra-file", "unexpected: ['plain/not_sent.wgsl']"),
            ("repeated-file", "repeated: ['plain/a.wgsl']"),
        ]:
            with self.subTest(mode=mode):
                result = self.run_check(mode)
                self.assert_untrusted(result, "does not cover exactly the 2 file(s) sent")
                self.assertIn(detail, result.stderr)

    def test_malformed_reports_are_rejected(self):
        for mode, text in [
            ("malformed-entry", "malformed file entry"),
            ("malformed-message", "malformed file entry"),
            ("not-an-object", "not a JSON object"),
            ("not-json", "the report could not be read"),
            ("controls-wrong", "control shaders gave the wrong verdicts"),
            ("controls-absent", "control shaders gave the wrong verdicts"),
            ("fatal", "no WebGPU adapter was found"),
        ]:
            with self.subTest(mode=mode):
                self.assert_untrusted(self.run_check(mode), text)

    def test_skipped_subgroup_files_make_the_check_incomplete(self):
        result = self.run_check("skipped-subgroups")
        self.assert_untrusted(result, "1 subgroup file(s) were not checked")
        self.assertIn("Checked 1 file(s): 0 with errors.", result.stdout)

    def test_report_without_the_run_token_is_ignored(self):
        for mode in ["wrong-token", "no-token"]:
            with self.subTest(mode=mode):
                self.assert_untrusted(self.run_check(mode), "without reporting results")

    def test_symbolic_links_stop_the_check(self):
        outside = self.base /"outside.wgsl"
        outside.write_text("fn outside() {}\n")
        link = self.shaders / "plain" / "link.wgsl"
        link.symlink_to(outside)
        self.assert_untrusted(self.run_check("ok"), "symbolic links are not supported: %s" % link)
        link.unlink()

        # A linked directory is refused too, even though its files look ordinary.
        elsewhere = self.base /"elsewhere"
        elsewhere.mkdir()
        (elsewhere / "c.wgsl").write_text("fn c() {}\n")
        linked_directory = self.shaders / "linked"
        linked_directory.symlink_to(elsewhere, target_is_directory=True)
        self.assert_untrusted(
            self.run_check("ok"), "symbolic links are not supported: %s" % linked_directory)

    def test_shaders_are_served_from_the_contents_read_at_the_start(self):
        # The stand-in replaces `plain/a.wgsl` on disk before asking the server
        # for it. The server must still send what was read when the check began.
        swap = textwrap.dedent('''\
            import pathlib, sys
            if "--version" not in sys.argv:
                pathlib.Path(%r).write_text("fn swapped() {}\\n")
            ''') % str(self.shaders / "plain" / "a.wgsl")
        script = FAKE_CHROME.replace("import json, os, sys, time, urllib.request",
                                     "import json, os, sys, time, urllib.request\n" + swap, 1)
        self.chrome.write_text(script)
        result = self.run_check("echo-source")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("plain/a.wgsl:3:5: info: fn a() {}", result.stdout)
        self.assertNotIn("swapped", result.stdout)
        self.assertEqual((self.shaders / "plain" / "a.wgsl").read_text(), "fn swapped() {}\n")

    def test_invalid_settings_are_rejected_before_anything_starts(self):
        for value in ["nan", "inf", "-1", "0", "soon"]:
            with self.subTest(timeout=value):
                result = self.run_check("ok", TINT_CHECK_TIMEOUT=value)
                self.assert_untrusted(result, "TINT_CHECK_TIMEOUT must be a finite positive number")
                self.assertNotIn("Chrome:", result.stdout)
        result = self.run_check("ok", TINT_CHECK_CHROME_FLAGS="--flag 'unfinished")
        self.assert_untrusted(result, "TINT_CHECK_CHROME_FLAGS could not be parsed")
        self.assertNotIn("Chrome:", result.stdout)

    def test_extra_flags_reach_the_browser(self):
        # The stand-in exits early when it sees this flag, which only happens if
        # the flag was passed through.
        script = FAKE_CHROME.replace(
            'if mode == "exit-early":', 'if mode == "exit-early" or "--made-up-flag" in sys.argv:', 1)
        self.chrome.write_text(script)
        result = self.run_check("ok", TINT_CHECK_CHROME_FLAGS="--made-up-flag")
        self.assert_untrusted(result, "Chrome exited early without reporting results")

    def test_browser_that_exits_or_stalls_is_reported(self):
        self.assert_untrusted(
            self.run_check("exit-early"), "Chrome exited early without reporting results")
        self.assert_untrusted(
            self.run_check("stall", TINT_CHECK_TIMEOUT="1"),
            "Chrome timed out after 1 seconds without reporting results")

    def test_missing_or_unusable_browser_is_reported(self):
        missing = self.run_check("ok", CHROME=str(self.base /"no-such-chrome"))
        self.assert_untrusted(missing, "Chrome not found")
        not_executable = self.base /"plain-file"
        not_executable.write_text("not a program")
        self.assert_untrusted(
            self.run_check("ok", CHROME=str(not_executable)), "could not start Chrome")

    def test_directory_without_shaders_is_reported(self):
        empty = self.base /"empty"
        empty.mkdir()
        self.assert_untrusted(self.run_check("ok", directory=empty), "no .wgsl files under")
        self.assert_untrusted(
            self.run_check("ok", directory=empty / "absent"), "not a directory")


class VersionProbeTests(unittest.TestCase):
    def test_stalled_version_probe_times_out(self):
        # Import the module to shorten the probe's limit for this one test.
        sys.path.insert(0, str(CHECK.parent))
        try:
            import check
        finally:
            sys.path.pop(0)
        with tempfile.TemporaryDirectory() as temp:
            chrome = Path(temp) / "fake-chrome"
            chrome.write_text(FAKE_CHROME)
            chrome.chmod(chrome.stat().st_mode | stat.S_IXUSR)
            original, check.VERSION_TIMEOUT = check.VERSION_TIMEOUT, 1
            os.environ["FAKE_CHROME_MODE"] = "stall-version"
            try:
                with self.assertRaises(check.CheckError) as raised:
                    check.chrome_version(str(chrome))
            finally:
                check.VERSION_TIMEOUT = original
                del os.environ["FAKE_CHROME_MODE"]
        self.assertIn("did not report its version within 1 seconds", str(raised.exception))


if __name__ == "__main__":
    unittest.main()
