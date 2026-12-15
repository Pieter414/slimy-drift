"""A partial signing configuration must never silently create a debug build."""

import hashlib
from pathlib import Path
import tempfile
import unittest

import project
import release


class SigningTests(unittest.TestCase):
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
