"""A partial signing configuration must never silently create a debug build."""

import hashlib
import os
from pathlib import Path
import shutil
import ssl
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import project
import release
import verify_android


class SigningTests(unittest.TestCase):
    @unittest.skipUnless(os.name == "posix" and shutil.which("bash"), "Linux export job uses Bash")
    def test_official_tags_require_pin_and_all_credentials(self):
        # Fail before exporting, even if the entire signing configuration vanished.
        script = Path(__file__).resolve().parents[1] / ".github" / "scripts" / "export.sh"
        env = {
            "PATH": os.environ["PATH"], "PLATFORM": "Android", "GITHUB_EVENT_NAME": "push",
            "GITHUB_REF_TYPE": "tag", "GITHUB_REPOSITORY": "slimmy-drift/slimy-drift",
        }
        with tempfile.TemporaryDirectory() as workspace:
            for variable, name in (
                ("SIGNER_SHA256", "ANDROID_SIGNER_SHA256"),
                ("STORE_B64", "ANDROID_KEYSTORE_BASE64"),
                ("STORE_ALIAS", "ANDROID_KEY_ALIAS"),
                ("STORE_PASSWORD", "ANDROID_KEY_PASSWORD"),
            ):
                with self.subTest(missing=name):
                    result = subprocess.run(["bash", str(script)], env=env, cwd=workspace,
                                            capture_output=True, text=True)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn("Missing " + name, result.stderr)
                env[variable] = "fixture"

    def test_verified_signer(self):
        # Changing the display format must not affect key pinning.
        def cert(data):
            return ssl.DER_cert_to_PEM_cert(data).encode("ascii")

        signer = cert(b"signer")
        expected = hashlib.sha256(b"signer").hexdigest()
        for prefix in (b"Signer #1", b"Signer (minSdkVersion=24, maxSdkVersion=32)"):
            report = prefix + b" certificate SHA-256 digest: ignored\r\n" + signer
            self.assertEqual(verify_android.fingerprint(report), expected)
            self.assertEqual(verify_android.fingerprint(report + signer), expected)
        for report in (b"", signer + cert(b"other")):
            with self.assertRaises(ValueError):
                verify_android.fingerprint(report)

    def test_invalid_signature_fails_before_fingerprint(self):
        failure = subprocess.CalledProcessError(1, "apksigner")
        with patch.object(verify_android.subprocess, "check_output", side_effect=failure) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                verify_android.verify("apksigner", "game.apk")
            run.assert_called_once_with(["apksigner", "verify", "--print-certs", "--print-certs-pem", "game.apk"])

    def test_android_mode(self):
        self.assertEqual(project.export_mode("Android", {}), "--export-debug")
        self.assertEqual(project.export_mode("Web", {}), "--export-release")
        env = {"GODOT_ANDROID_KEYSTORE_RELEASE_" + part: "set" for part in ("PATH", "USER", "PASSWORD")}
        self.assertEqual(project.export_mode("Android", env), "--export-release")
        for part in env:
            with self.assertRaises(RuntimeError):
                project.export_mode("Android", {k: v for k, v in env.items() if k != part})

    def test_signing_marker_belongs_to_apk(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            apk = path / "SlimmyDrift.apk"
            apk.write_bytes(b"test")
            self.assertEqual(release.android_filename(path), "android-debug.apk")
            (path / "release.sha256").write_text(hashlib.sha256(b"test").hexdigest(), encoding="ascii")
            self.assertEqual(release.android_filename(path), "android.apk")
            apk.write_bytes(b"mixed")
            with self.assertRaises(ValueError):
                release.android_filename(path)
