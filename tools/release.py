"""Package existing Godot exports and cross-compile both Linux room servers."""

import argparse
import gzip
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import posixpath
import re
import shutil
import stat
import struct
import subprocess
import sys
import tarfile
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
TAG = r"v[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]+)?"
WEB = (
    "index.html", "index.js", "index.pck", "index.wasm", "index.png",
    "index.icon.png", "index.apple-touch-icon.png",
    "index.audio.worklet.js", "index.audio.position.worklet.js",
)
APP = "Slimmy Drift.app/Contents/"
DATA = ("server/data/cars.json", "server/data/tracks.json", "server/data/reverse.json")
# Map Godot resource paths to their locations alongside standalone clients.
NOTICES = {
    "LICENSE": "LICENSE",
    "PRIVACY.md": "PRIVACY.md",
    "TERMS.md": "TERMS.md",
    "client/GODOT_LICENSE.txt": "licenses/GODOT_LICENSE.txt",
    "client/ui/fonts/OFL.txt": "licenses/OFL.txt",
}
PRIVATE = (".keystore", ".jks", ".p12", ".pfx", ".pem", ".key", ".mobileprovision")


def check_name(name):
    path = PurePosixPath(name)
    leaf = path.name.lower()
    if (path.is_absolute() or ".." in path.parts or "\\" in name or ":" in name
            or leaf.startswith(".env") or leaf.endswith(PRIVATE)
            or leaf in {"export_credentials.cfg", "override.cfg", "project.godot"}):
        raise ValueError("Unexpected private or unsafe path in export")


def unpack_pck(data):
    """Read the unencrypted Godot 4.7 PCK v4 directory. Offsets are file-base relative."""
    magic, version, _, _, _, flags, base, index = struct.unpack_from("<4s5IQQ", data)
    if magic != b"GDPC" or version != 4 or flags != 2:
        raise ValueError("Expected an unencrypted standalone Godot 4.7 PCK")
    count, = struct.unpack_from("<I", data, index)
    index += 4
    files = {}
    for _ in range(count):
        length, = struct.unpack_from("<I", data, index)
        index += 4
        name = data[index:index+length].rstrip(b"\0").decode("utf-8")
        index += length
        offset, size, digest, entry_flags = struct.unpack_from("<QQ16sI", data, index)
        index += 36
        content = data[base+offset:base+offset+size]
        # Godot writes an MD5 per resource. Release checksums use SHA-256.
        if (entry_flags or name in files or len(content) != size
                or hashlib.md5(content, usedforsecurity=False).digest() != digest):
            raise ValueError("Corrupt or unsupported PCK entry")
        files[name] = content
    return files


def check_client(files, tag):
    for name in files:
        check_name(name)
        if name.startswith(("addons/", "tests/", "tools/", "deploy/", "build/")):
            raise ValueError("Export includes development files")
    for name in ("project.binary", *DATA, *NOTICES):
        if not files.get(name):
            raise ValueError(f"Missing exported asset {name}")
    for name in NOTICES:
        if files[name] != (ROOT / name).read_bytes():
            raise ValueError(f"Exported {name} differs from the source. Re-export all clients")
    project = files["project.binary"]
    # ECFG stores a length-prefixed key followed by a serialized Variant.
    # Check the actual shipped settings, even for exports built on other hosts.
    for key, value in ((b"application/config/version", tag[1:].encode()),
                       (b"slimmy/network/server_url", b"")):
        marker = struct.pack("<I", len(key)) + key
        variant = struct.pack("<II", 4, len(value)) + value  # Variant::STRING
        variant += b"\0" * (-len(variant) % 4)
        expected = marker + struct.pack("<I", len(variant)) + variant
        if not project.startswith(b"ECFG") or project.count(marker) != 1 or expected not in project:
            raise ValueError(f"Expected client version {tag} and an empty default server URL")
    for name in DATA:
        if json.loads(files[name]) != json.loads((ROOT / name).read_bytes()):
            raise ValueError(f"Exported {name} differs from the server. Re-export all clients")


def check_bundle(path, tag, mac):
    # Copy these archives verbatim. Repacking can break APK signatures and
    # lose executable modes or symlinks inside a macOS application bundle.
    with zipfile.ZipFile(path) as bundle:
        if bundle.testzip() or len(bundle.namelist()) != len(set(bundle.namelist())):
            raise ValueError(f"Corrupt archive {path.name}")
        for item in bundle.infolist():
            check_name(item.filename)
            if mac and not item.filename.startswith("Slimmy Drift.app/"):
                raise ValueError("Unexpected file outside the macOS app")
            if stat.S_ISLNK(item.external_attr >> 16):
                target = bundle.read(item).decode("utf-8")
                link = posixpath.normpath(posixpath.join(posixpath.dirname(item.filename), target))
                check_name(link)
                if not mac or not link.startswith(APP):
                    raise ValueError("Unexpected symlink in client archive")
        if mac:
            binary = bundle.getinfo(APP + "MacOS/Slimmy Drift")
            if not (binary.external_attr >> 16) & 0o111:
                raise ValueError("The macOS application is missing its executable bit")
            files = unpack_pck(bundle.read(APP + "Resources/Slimmy Drift.pck"))
        else:
            for name in ("AndroidManifest.xml", "classes.dex", "lib/arm64-v8a/libgodot_android.so",
                         "lib/x86_64/libgodot_android.so"):
                bundle.getinfo(name)
            files = {n[7:]: bundle.read(n) for n in bundle.namelist() if n.startswith("assets/")}
            args = files.get("_cl_", b"")
            if b"://" in args or b"--server-url" in args or b"--remote-debug" in args:
                raise ValueError("Unexpected connection arguments in Android export")
        check_client(files, tag)


def required(path):
    if path.is_symlink() or not path.is_file() or not path.stat().st_size:
        raise ValueError(f"Expected a non-empty regular file at {path}")
    return path


def archive(output, files, executable=None):
    """Write only named files, with stable timestamps and portable Unix modes."""
    if output.suffix == ".zip":
        with zipfile.ZipFile(output, "w") as dest:
            for name, path in sorted(files.items()):
                info = zipfile.ZipInfo(name)
                info.create_system = 3
                info.external_attr = 0o100644 << 16
                info.compress_type = zipfile.ZIP_DEFLATED
                with required(path).open("rb") as src, dest.open(info, "w") as entry:
                    shutil.copyfileobj(src, entry)
    else:
        with output.open("wb") as raw, gzip.GzipFile("", "wb", fileobj=raw, mtime=0) as gz:
            with tarfile.open(mode="w|", fileobj=gz) as dest:
                for name, path in sorted(files.items()):
                    info = tarfile.TarInfo(name)
                    info.mode = 0o755 if name == executable else 0o644
                    info.size = required(path).stat().st_size
                    with path.open("rb") as src:
                        dest.addfile(info, src)


def android_filename(folder):
    # The signing job verifies the certificate. Bind its release-mode marker
    # to the exact APK so a stale file can't label another build as release.
    marker = folder / "release.sha256"
    if not marker.exists():
        return "android-debug.apk"
    digest = hashlib.sha256(required(folder / "SlimmyDrift.apk").read_bytes()).hexdigest()
    if marker.read_text(encoding="ascii").strip() != digest:
        raise ValueError("Mixed Android package and signing marker")
    return "android.apk"


def clients(build, output, tag):
    notices = {dest: ROOT / src for src, dest in NOTICES.items()}
    for platform, binary, extension in (("windows", "SlimmyDrift.exe", "zip"),
                                        ("linux", "SlimmyDrift.x86_64", "tar.gz")):
        folder = build / platform
        pack = required(folder / "SlimmyDrift.pck")
        check_client(unpack_pck(pack.read_bytes()), tag)
        archive(output(f"{platform}-x86_64.{extension}"),
                {binary: folder / binary, pack.name: pack, **notices}, binary)
    web = {name: required(build / "web" / name) for name in WEB}
    check_client(unpack_pck(web["index.pck"].read_bytes()), tag)
    html = web["index.html"].read_text(encoding="utf-8")
    if '<template id="game-loader">' not in html or "window.SlimmyMotion = createMotionBridge(" not in html:
        raise ValueError("Web export is missing landscape or gyro support. Run tools/project.py export Web")
    config = json.JSONDecoder().raw_decode(html.partition("const GODOT_CONFIG = ")[2])[0]
    for name in ("index.wasm", "index.pck"):
        if config["fileSizes"][name] != web[name].stat().st_size or config["args"]:
            raise ValueError("Mixed Web export or custom launch arguments")
    archive(output("web.zip"), {**web, **notices})
    for source, target in (("macos/SlimmyDrift.zip", "macos.zip"),
                            ("android/SlimmyDrift.apk", android_filename(build / "android"))):
        path = output(target)
        shutil.copyfile(required(build / source), path)
        check_bundle(path, tag, mac=target == "macos.zip")


def servers(work, output):
    if {p.name for p in (ROOT / "server/data").glob("*.json")} != {Path(p).name for p in DATA}:
        raise ValueError("Unexpected JSON beside the embedded cars and tracks")
    env = dict(os.environ, CGO_ENABLED="0", GOOS="linux", GOFLAGS="", GOWORK="off", GOENV="off")

    def go(*args):
        return subprocess.check_output(["go", "-C", "server", *args], cwd=ROOT, env=env,
                                       encoding="utf-8").strip()

    binary = work / "slimmy-server"
    for arch, label in (("amd64", "x86_64"), ("arm64", "arm64")):
        env["GOARCH"] = arch
        go("build", "-mod=readonly", "-buildvcs=false", "-ldflags=-s -w",
           "-o", str(binary), "-trimpath", ".")
        files = {binary.name: binary, "README.txt": ROOT / "tools/SERVER.txt",
                 **{name: ROOT / name for name in ("LICENSE", "PRIVACY.md", "TERMS.md")}}
        # Ask the selected toolchain for actual dependencies and their cache
        # directories. Include licenses even when the module cache is custom.
        goroot = Path(go("env", "GOROOT"))
        modules = {"Go": goroot}
        template = "{{with .Module}}{{if not .Main}}{{.Path}}@{{.Version}}|{{.Dir}}{{end}}{{end}}"
        for line in go("list", "-mod=readonly", "-deps", "-f", template, ".").splitlines():
            name, directory = line.split("|", 1)
            check_name(name)
            modules[name] = Path(directory)
        for name, directory in modules.items():
            notices = [p for p in directory.iterdir() if p.is_file() and
                       p.stem.upper() in {"LICENSE", "COPYING", "NOTICE", "PATENTS"}]
            if not any(p.stem.upper() in {"LICENSE", "COPYING"} for p in notices):
                raise ValueError(f"Missing license for {name}")
            for notice in notices:
                files[f"licenses/{name}/{notice.name}"] = notice
        archive(output(f"server-linux-{label}.tar.gz"), files, binary.name)


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def package(tag, build, destination):
    if not re.fullmatch(TAG, tag):
        raise ValueError("Use a version tag such as v0.4.0")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".slimmy-", dir=destination.parent) as temp:
        work = Path(temp).resolve()
        staging = work / "release"
        staging.mkdir()

        def output(suffix):
            return staging / f"SlimmyDrift-{tag}-{suffix}"

        clients(build, output, tag)
        servers(work, output)
        checksums = "".join(f"{sha256(p)}  {p.name}\n" for p in sorted(staging.iterdir()))
        (staging / "SHA256SUMS.txt").write_text(checksums, encoding="ascii", newline="\n")

        # Never merge an old release into a new one or replace an unrelated
        # directory. Keep the previous set intact until all builds succeed.
        previous = work / "previous"
        if destination.is_symlink():
            raise ValueError("Output directory cannot be a symlink")
        if destination.exists():
            for p in destination.iterdir():
                if (p.is_symlink() or not p.is_file() or
                        not re.fullmatch(rf"SHA256SUMS\.txt|SlimmyDrift-{TAG}-[\w.-]+\.(zip|apk|tar\.gz)", p.name)):
                    raise ValueError("Choose a dedicated output directory for release artifacts")
            destination.rename(previous)
        try:
            staging.rename(destination)
        except OSError:
            if previous.exists():
                previous.rename(destination)
            raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag", help="version tag matching the exported game, e.g. v0.4.0")
    parser.add_argument("--build-dir", type=Path, default=ROOT / "build", help="existing Godot exports")
    parser.add_argument("--output-dir", type=Path, help="defaults to <build-dir>/release")
    args = parser.parse_args()
    destination = args.output_dir or args.build_dir / "release"
    package(args.tag, args.build_dir, destination)
    print(f"Packaged {args.tag} in {destination}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, struct.error, subprocess.CalledProcessError,
            zipfile.BadZipFile) as error:
        sys.exit(f"Release failed. {error}")
