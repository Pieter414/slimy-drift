"""Exercise release assembly with tiny synthetic exports and a stub Go toolchain."""

import hashlib
import json
from pathlib import Path
import stat
import struct
import tarfile
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from tools import project as build, release


def project(endpoint=b""):
    data = b"ECFG" + struct.pack("<I", 2)
    for name, value in ((b"application/config/version", b"0.4.0"),
                        (b"slimmy/network/server_url", endpoint)):
        variant = struct.pack("<II", 4, len(value)) + value + b"\0" * (-len(value) % 4)
        data += struct.pack("<I", len(name)) + name + struct.pack("<I", len(variant)) + variant
    return data


def pack(files):
    content = bytearray()
    index = bytearray(struct.pack("<I", len(files)))
    for path, data in files.items():
        name = path.encode()
        index += struct.pack("<I", len(name)) + name
        digest = hashlib.md5(data, usedforsecurity=False).digest()
        index += struct.pack("<QQ16sI", len(content), len(data), digest, 0)
        content += data
    header = struct.pack("<4s5IQQ", b"GDPC", 4, 4, 7, 2, 2, 40, 40 + len(content))
    return header + content + index


class ReleaseTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.out = self.root / "release"
        self.assets = {name: (release.ROOT / name).read_bytes()
                       for name in (*release.DATA, *release.NOTICES)}
        self.assets["project.binary"] = project()

    def test_project_notices(self):
        # The server directory is a standalone Docker build context.
        self.assertEqual((release.ROOT / "server/LICENSE").read_bytes(), self.assets["LICENSE"])
        for name in release.NOTICES:
            missing = self.assets.copy()
            missing.pop(name)
            with self.subTest(notice=name), self.assertRaisesRegex(ValueError, "Missing exported asset"):
                release.check_client(missing, "v0.4.0")
            with self.subTest(notice=name), self.assertRaisesRegex(ValueError, "differs"):
                release.check_client(self.assets | {name: b"old terms"}, "v0.4.0")

    def test_rejects_stale_and_private_exports(self):
        for changes in ({"project.binary": project(b"wss://private.invalid/ws")},
                        {"server/data/cars.json": b"[]"}, {"local/key.keystore": b"private"}):
            with self.assertRaises(ValueError):
                release.check_client(self.assets | changes, "v0.4.0")
        with self.assertRaises(ValueError):
            release.check_client(self.assets, "v1.0.0")
        with self.assertRaises(ValueError):
            release.package("../../bad", self.root, self.out)

    def test_landscape_loader_rejects_unknown_web_shell(self):
        path = self.root / "index.html"
        path.write_text("<body><noscript></noscript><script></script></body>", encoding="utf-8")
        with self.assertRaisesRegex(RuntimeError, "Web loader"):
            build.configure_web(path)

    def test_web_saves_use_a_separate_database(self):
        path = self.root / "index.html"
        path.write_text('<title>Slimmy Drift</title><body><noscript></noscript>'
                        '<script src="index.js"></script><script>const GODOT_CONFIG = '
                        '{"args":[],"persistentPaths":["/userfs"]};</script></body>', encoding="utf-8")
        build.configure_web(path)
        html = path.read_text(encoding="utf-8")
        config = json.JSONDecoder().raw_decode(html.partition("const GODOT_CONFIG = ")[2])[0]
        settings = (build.ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertIn("config/use_custom_user_dir=true", settings)
        name = settings.split('config/custom_user_dir_name="')[1].split('"')[0]
        self.assertEqual(config["persistentPaths"], [f"/userfs/{name}"])
        self.assertIn(f"<title>{name}</title>", html)

    def test_release(self):
        def write(name, data=b"stub"):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
            return path

        pck = pack(self.assets)
        for folder in ("windows", "linux"):
            write(f"{folder}/SlimmyDrift.pck", pck)
            write(f"{folder}/.env")
        write("windows/SlimmyDrift.exe")
        write("linux/SlimmyDrift.x86_64")
        for name in release.WEB:
            write("web/" + name)
        write("web/index.pck", pck)
        html = write("web/index.html", b'<body><noscript></noscript><script src="index.js"></script>'
                     b'<script>const GODOT_CONFIG = {"fileSizes":{"index.wasm":4,'
                     b'"index.pck":%d},"args":[]};</script></body>' % len(pck))
        build.configure_web(html)
        write("web/index.old.js")
        mac = write("macos/SlimmyDrift.zip")
        with zipfile.ZipFile(mac, "w") as archive:
            binary = zipfile.ZipInfo(release.APP + "MacOS/Slimmy Drift")
            binary.external_attr = 0o100755 << 16
            archive.writestr(binary, b"stub")
            link = zipfile.ZipInfo(release.APP + "MacOS/current")
            link.external_attr = (stat.S_IFLNK | 0o777) << 16
            archive.writestr(link, b"Slimmy Drift")
            archive.writestr(release.APP + "Resources/Slimmy Drift.pck", pck)
        apk = write("android/SlimmyDrift.apk")
        write("android/signing.jks")
        with zipfile.ZipFile(apk, "w") as archive:
            for name in ("AndroidManifest.xml", "classes.dex", "lib/arm64-v8a/libgodot_android.so",
                         "lib/x86_64/libgodot_android.so"):
                archive.writestr(name, b"stub")
            for name, data in self.assets.items():
                archive.writestr("assets/" + name, data)

        def go(command, *, cwd, env, encoding):
            self.assertEqual(command[:3], ["go", "-C", "server"])
            if command[3] == "env":
                return str(write("go/LICENSE").parent)
            if command[3] == "list":
                return "test.invalid/dep@v1|" + str(write("dep/LICENSE.txt").parent)
            self.assertIn("-trimpath", command)
            self.assertEqual((env["CGO_ENABLED"], env["GOOS"]), ("0", "linux"))
            Path(command[command.index("-o") + 1]).write_bytes(env["GOARCH"].encode())
            return ""

        write("release/SlimmyDrift-v0.1.0-web.zip")
        with patch.object(release.subprocess, "check_output", go):
            release.package("v0.4.0", self.root, self.out)
        prefix = str(self.out / "SlimmyDrift-v0.4.0-")
        self.assertEqual(mac.read_bytes(), Path(prefix + "macos.zip").read_bytes())
        self.assertEqual(apk.read_bytes(), Path(prefix + "android-debug.apk").read_bytes())
        with zipfile.ZipFile(prefix + "web.zip") as web:
            self.assertEqual(web.read("LICENSE"), self.assets["LICENSE"])
            self.assertEqual(web.read("PRIVACY.md"), self.assets["PRIVACY.md"])
            self.assertTrue(set(release.WEB).issubset(web.namelist()))
            self.assertNotIn("index.old.js", web.namelist())
            launcher = web.read("index.html")
            self.assertEqual(launcher.count(b'<script src="index.js">'), 1)
            self.assertIn(b'<template id="game-loader">', launcher)
            self.assertIn(b'window.visualViewport', launcher)
            self.assertIn(b'function createMotionBridge(', launcher)
        with zipfile.ZipFile(prefix + "windows-x86_64.zip") as win:
            self.assertEqual(win.read("LICENSE"), self.assets["LICENSE"])
            self.assertEqual(win.read("TERMS.md"), self.assets["TERMS.md"])
            self.assertEqual(win.read("licenses/GODOT_LICENSE.txt"), self.assets["client/GODOT_LICENSE.txt"])
            self.assertEqual(win.read("licenses/OFL.txt"), self.assets["client/ui/fonts/OFL.txt"])
            self.assertEqual(win.read("SlimmyDrift.pck"), pck)
            self.assertNotIn(".env", win.namelist())
        with tarfile.open(prefix + "linux-x86_64.tar.gz") as linux:
            self.assertEqual(linux.extractfile("LICENSE").read(), self.assets["LICENSE"])
            self.assertEqual(linux.getmember("SlimmyDrift.x86_64").mode, 0o755)
            self.assertEqual(linux.extractfile("SlimmyDrift.pck").read(), pck)
        for arch, label in (("amd64", "x86_64"), ("arm64", "arm64")):
            with tarfile.open(prefix + f"server-linux-{label}.tar.gz") as server:
                self.assertEqual(server.extractfile("LICENSE").read(), self.assets["LICENSE"])
                for notice in ("PRIVACY.md", "TERMS.md"):
                    self.assertEqual(server.extractfile(notice).read(), self.assets[notice])
                self.assertEqual(server.extractfile("slimmy-server").read(), arch.encode())
                self.assertEqual(server.getmember("slimmy-server").mode, 0o755)
                self.assertIn("licenses/test.invalid/dep@v1/LICENSE.txt", server.getnames())
        hashes = (self.out / "SHA256SUMS.txt").read_text().splitlines()
        self.assertEqual(len(list(self.out.iterdir())), 8)
        self.assertEqual(len(hashes), 7)
        for line in hashes:
            digest, name = line.split("  ")
            self.assertEqual(hashlib.sha256((self.out / name).read_bytes()).hexdigest(), digest)
