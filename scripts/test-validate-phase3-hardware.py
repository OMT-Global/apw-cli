#!/usr/bin/env python3
"""Synthetic pre-install gate tests; no real signing, install, or hardware use."""

import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().with_name("validate-phase3-hardware.sh")
KEY = "com.apple.developer.associated-domains"
MATCH = "webcredentials:login.example.test"


class AssociatedDomainGateTests(unittest.TestCase):
    def run_gate(self, payload, accepted, url="https://login.example.test/login"):
        with tempfile.TemporaryDirectory(prefix="apw domain gate ") as directory:
            root = Path(directory)
            tools = root / "bin"
            tools.mkdir()
            app = root / "APW.app" / "Contents" / "MacOS" / "APW"
            app.parent.mkdir(parents=True)
            fixture = root / "entitlements.plist"
            fixture.write_bytes(payload)
            trace = root / "calls"
            commands = {
                "uname": '#!/bin/sh\nprintf "Darwin\\n"\n',
                "codesign": '#!/bin/sh\nif [ "$1" = "-d" ]; then cat "$PLIST_FIXTURE"; fi\n',
                "spctl": "#!/bin/sh\nexit 0\n",
                "xcrun": "#!/bin/sh\nexit 0\n",
                "plutil": "#!/bin/sh\nexit 90\n",
            }
            for name, contents in commands.items():
                path = tools / name
                path.write_text(contents)
                path.chmod(0o755)
            app.write_text("#!/bin/sh\nexit 91\n")
            app.chmod(0o755)
            cli = tools / "apw"
            cli.write_text('#!/bin/sh\nprintf "%s %s\\n" "$1" "$2" >> "$CALL_TRACE"\nexit 73\n')
            cli.chmod(0o755)
            env = dict(os.environ, PATH=str(tools) + os.pathsep + os.defpath,
                       PLIST_FIXTURE=str(fixture), CALL_TRACE=str(trace), TMPDIR=str(root))
            result = subprocess.run(
                ["bash", str(SCRIPT), "--app", str(app.parents[2]), "--apw", str(cli),
                 "--url", url, "--report", str(root / "report.md")],
                env=env, input=b"", stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                timeout=10,
            )
            calls = trace.read_text() if trace.exists() else ""
            self.assertEqual(result.returncode, 73 if accepted else 1, result.stderr)
            self.assertEqual(calls, "app install\n" if accepted else "")
            if not accepted:
                self.assertIn(b"phase3 validation failed:", result.stderr)
                self.assertNotIn(b"Traceback", result.stderr)
            self.assertFalse((root / "report.md").exists())
            self.assertFalse(list(root.glob("apw-entitlements.*")))

    def test_plist_shape_and_exact_array_entry(self):
        cases = [
            ({KEY: [MATCH]}, True),
            ({KEY: ["applinks:other.example.test", MATCH]}, True),
            ({KEY: ["webcredentials:other.example.test"]}, False),
            ({KEY: [MATCH + ".evil.test"]}, False),
            ({KEY: [MATCH + "/path"]}, False),
            ({KEY: [MATCH + "?mode=developer"]}, False),
            ({KEY: ["webcredentials:*.example.test"]}, False),
            ({KEY: ["prefix-" + MATCH]}, False),
            ({KEY: [" " + MATCH]}, False),
            ({KEY: ["applinks:login.example.test"]}, False),
            ({"unrelated": MATCH}, False),
            ({}, False),
            ({KEY: []}, False),
            ({KEY: MATCH}, False),
            ({KEY: {MATCH: True}}, False),
            ({KEY: [MATCH, 1]}, False),
            ({KEY: [False]}, False),
            ([MATCH], False),
        ]
        for value, accepted in cases:
            with self.subTest(value=value):
                self.run_gate(plistlib.dumps(value), accepted)
        with self.subTest(format="binary"):
            self.run_gate(plistlib.dumps({KEY: [MATCH]}, fmt=plistlib.FMT_BINARY), True)
        for payload in (b"", b"not a plist webcredentials:login.example.test",
                        b"<plist><dict>webcredentials:login.example.test"):
            with self.subTest(malformed=payload):
                self.run_gate(payload, False)

    def test_negative_host_must_be_unentitled(self):
        for entry in ("webcredentials:unsupported.invalid", "webcredentials:unsupported.invalid?mode=developer", "webcredentials:*.invalid"):
            with self.subTest(entry=entry):
                self.run_gate(plistlib.dumps({KEY: [MATCH, entry]}), False)

    def test_https_host_is_bound_to_entitlement(self):
        cases = [
            ("https://LOGIN.example.test/path?query=yes#fragment", True),
            ("https://login.example.test:8443/path", True),
            ("https://other.example.test", False),
            ("https://login.example.test.evil.test", False),
            ("https://login.example.test@other.example.test", False),
            ("https:///login.example.test", False),
            ("https://", False),
            ("https://[broken", False),
            ("https://login.example.test:bad", False),
            ("https://login.example.test\n.evil.test", False),
        ]
        for url, accepted in cases:
            with self.subTest(url=url):
                self.run_gate(plistlib.dumps({KEY: [MATCH]}), accepted, url)


if __name__ == "__main__":
    unittest.main()
