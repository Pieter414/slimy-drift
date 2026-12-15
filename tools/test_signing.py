"""A partial signing configuration must never silently create a debug build."""

import hashlib
from pathlib import Path
import ssl
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import project
import release
import verify_android


class SigningTests(unittest.TestCase):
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
