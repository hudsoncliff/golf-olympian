"""実際の CI フックを、ダミーの plist と回帰テストで検証する。通信・Xcode は不要。"""

import base64
import os
from pathlib import Path
import plistlib
import shutil
import stat
import subprocess
import tempfile
import unittest


class CloudSetupTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="golf-cloud-tests-")
        self.addCleanup(self.temporary.cleanup)
        self.repository = Path(self.temporary.name) / "repository with spaces"
        self.project = self.repository / "GolfOlympicsiOSApp"
        self.destination = self.project / "GolfOlympics/GoogleService-Info.plist"
        self.destination.parent.mkdir(parents=True)
        source_scripts = Path(__file__).resolve().parents[1] / "ci_scripts"
        shutil.copytree(source_scripts, self.project / "ci_scripts")
        (self.project / "Tests").mkdir()
        self.runner = self.project / "Tests/run.sh"
        self.marker = self.repository / "regression-ran"
        self.runner.write_text('set -eu\nprintf called > "$CI_PRIMARY_REPOSITORY_PATH/regression-ran"\n')
        self.config = {
            "BUNDLE_ID": "com.example.golf",
            "GOOGLE_APP_ID": "1:123:ios:example",
            "API_KEY": "dummy-key-must-not-be-logged",
            "GCM_SENDER_ID": "123",
            "PROJECT_ID": "example-project",
        }
        self.data = plistlib.dumps(self.config)
        self.environment = {
            **os.environ,
            "CI_XCODE_CLOUD": "TRUE",
            "CI_PRIMARY_REPOSITORY_PATH": str(self.repository),
            "CI_BUNDLE_ID": self.config["BUNDLE_ID"],
            "FIREBASE_PLIST_BASE64": base64.b64encode(self.data).decode(),
        }

    def run_hook(self):
        result = subprocess.run(
            ["bash", str(self.project / "ci_scripts/ci_post_clone.sh")],
            env=self.environment,
            cwd=self.temporary.name,
            capture_output=True,
            text=True,
        )
        self.assertNotIn(self.config["API_KEY"], result.stdout + result.stderr)
        encoded = self.environment.get("FIREBASE_PLIST_BASE64", "")
        if encoded:
            self.assertNotIn(encoded, result.stdout + result.stderr)
        return result

    def assert_setup_failed(self):
        self.assertNotEqual(self.run_hook().returncode, 0)
        self.assertFalse(self.marker.exists(), "設定エラー時は回帰テストに進まない")

    def test_restores_plist_and_runs_regression(self):
        result = self.run_hook()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(plistlib.loads(self.destination.read_bytes()), self.config)
        self.assertEqual(stat.S_IMODE(self.destination.stat().st_mode), 0o600)
        self.assertTrue(self.marker.exists())
        self.assertFalse((self.destination.parent / "GoogleService-Info-Debug.plist").exists())

    def test_accepts_multiline_base64(self):
        self.environment["FIREBASE_PLIST_BASE64"] = base64.encodebytes(self.data).decode()
        self.assertEqual(self.run_hook().returncode, 0)

    def test_accepts_binary_plist(self):
        data = plistlib.dumps(self.config, fmt=plistlib.FMT_BINARY)
        self.environment["FIREBASE_PLIST_BASE64"] = base64.b64encode(data).decode()
        self.assertEqual(self.run_hook().returncode, 0)
        self.assertEqual(self.destination.read_bytes(), data)

    def test_missing_environment(self):
        for key in ("CI_XCODE_CLOUD", "CI_PRIMARY_REPOSITORY_PATH", "CI_BUNDLE_ID", "FIREBASE_PLIST_BASE64"):
            with self.subTest(key=key):
                value = self.environment.pop(key)
                try:
                    self.assert_setup_failed()
                    self.assertFalse(self.destination.exists())
                finally:
                    self.environment[key] = value

    def test_rejects_invalid_input(self):
        inputs = ["invalid-base64!", base64.b64encode(b"<plist>broken").decode(),
                  base64.b64encode(plistlib.dumps(["unexpected array"])).decode()]
        for encoded in inputs:
            with self.subTest(encoded=encoded):
                self.environment["FIREBASE_PLIST_BASE64"] = encoded
                self.assert_setup_failed()
                self.assertFalse(self.destination.exists())

    def test_rejects_incomplete_config(self):
        del self.config["GOOGLE_APP_ID"]
        self.environment["FIREBASE_PLIST_BASE64"] = base64.b64encode(plistlib.dumps(self.config)).decode()
        self.assert_setup_failed()
        self.assertFalse(self.destination.exists())

    def test_rejects_wrong_bundle_id(self):
        self.environment["CI_BUNDLE_ID"] = "com.example.different"
        self.assert_setup_failed()
        self.assertFalse(self.destination.exists())

    def test_does_not_overwrite_existing_config(self):
        self.destination.write_bytes(b"existing local config")
        self.assert_setup_failed()
        self.assertEqual(self.destination.read_bytes(), b"existing local config")

    def test_repeated_setup_with_same_config(self):
        self.assertEqual(self.run_hook().returncode, 0)
        self.marker.unlink()
        self.assertEqual(self.run_hook().returncode, 0)
        self.assertTrue(self.marker.exists())

    def test_regression_failure_stops_hook(self):
        self.runner.write_text("exit 23\n")
        self.assertEqual(self.run_hook().returncode, 23)


if __name__ == "__main__":
    unittest.main()
