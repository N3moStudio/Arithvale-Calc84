"""Exercise the live test guard without network access or real secrets."""
import json
import io
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from contextlib import redirect_stdout, redirect_stderr

import cloud_probe as probe


class ProbeRunnerTests(unittest.TestCase):
    def setUp(self):
        self.values = dict.fromkeys(probe.FIELDS, "")

    def test_absent_and_incomplete_secrets_cannot_pass(self):
        with self.assertRaises(SystemExit):
            probe.configured(self.values)
        for name in probe.FIELDS:
            with self.subTest(name=name), self.assertRaises(SystemExit):
                probe.configured({**self.values, name: "example"})

    def test_session_precedes_password_and_credentials_are_separate(self):
        values = {key: "example-" + key for key in probe.FIELDS}
        self.assertEqual(probe.configured(values), ["mega", "koofr"])
        mega = probe.inputs("mega", values)
        self.assertEqual(mega["session"], values["MEGA_TEST_SESSION"])
        self.assertFalse(mega["email"] or mega["password"])
        koofr = probe.inputs("koofr", values)
        self.assertFalse(koofr["appKey"] or koofr["session"])
        self.assertEqual(koofr["password"], values["KOOFR_TEST_APP_PASSWORD"])
        local = probe.inputs("loopback", values)
        self.assertFalse(any(local[k] for k in ("email", "password", "session", "appKey")))

    def exercise(self, outcome):
        device = "ABCDEF01-2345-4678-9012-3456789ABCDE"
        with tempfile.TemporaryDirectory() as base:
            old = Path.cwd()
            os.chdir(base)
            try:
                sim = Path(".build/simulator")
                sim.mkdir(parents=True)
                (sim / "device-id.txt").write_text(device)
                container = Path(base) / device / "test-container"
                library = container / "Library"
                library.mkdir(parents=True)
                config = library / "calc84-probe-input.json"
                result = library / "calc84-probe-passed"
                updated = container.with_name("new-container")

                def command(argv, **options):
                    if argv[0] == "xcodebuild":
                        data = json.loads(config.read_text())
                        self.assertEqual(data["provider"], "loopback")
                        if outcome.startswith("moved"):
                            container.rename(updated)
                        if outcome.endswith("timeout"):
                            raise subprocess.TimeoutExpired("xcodebuild", 480)
                        if outcome == "moved":
                            (updated / "Library" / result.name).write_text(data["nonce"])
                        elif outcome != "skipped":
                            result.write_text(data["nonce"] if outcome in ("pass", "wrong-test") else "stale")
                    output = b"Test Case '-[Calc84AppTests.CloudProbeTests testConfiguredTransfer]' passed (0.1 seconds)."
                    return subprocess.CompletedProcess(argv, 0, stdout=output if outcome != "wrong-test" else b"")

                def lookup(*args, **kwargs):
                    return str(updated if updated.exists() else container)

                with patch.object(subprocess, "run", side_effect=command), \
                     patch.object(subprocess, "check_output", side_effect=lookup):
                    try:
                        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
                            return probe.run("loopback", self.values)
                    finally:
                        self.assertFalse(config.exists() or result.exists())
                        self.assertFalse(list((updated / "Library").glob("calc84-probe-*")))
            finally:
                os.chdir(old)

    def test_only_matching_completion_nonce_passes(self):
        self.assertTrue(self.exercise("pass"))
        self.assertFalse(self.exercise("skipped"))
        self.assertFalse(self.exercise("stale"))
        self.assertFalse(self.exercise("wrong-test"))

    def test_timeout_still_cleans_up(self):
        with self.assertRaises(subprocess.TimeoutExpired):
            self.exercise("timeout")

    def test_host_reinstall_relocates_completion_and_sensitive_inputs(self):
        self.assertTrue(self.exercise("moved"))
        with self.assertRaises(subprocess.TimeoutExpired):
            self.exercise("moved-timeout")

    def test_failure_labels_never_echo_xcode_output(self):
        failure = subprocess.CompletedProcess([], 65, stdout=b"Transfer check failed during restore private-example")
        self.assertEqual(probe.failure_stage(failure, Path("missing")), "restore")
        failure.stdout = b"unhandled failure private-example"
        self.assertEqual(probe.failure_stage(failure, Path("missing")), "test discovery or simulator launch")


if __name__ == "__main__":
    unittest.main()
