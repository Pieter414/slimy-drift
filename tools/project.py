"""Build and test Slimmy Drift with the standard library, Godot and Go."""
import argparse
import contextlib
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
PRESETS = ("Web", "Windows", "Linux", "macOS", "Android", "iOS")
# These groups are also the Actions matrix. Local "check" runs the same
# tests in one checkout and shares one temporary server across online groups.
CLIENT = (
    "network", "net_motion", "crew", "balance", "vehicles", "audio", "garage",
    "updates", "archive", "weather", "split_screen", "tape", "replay_library", "results",
    "touch", "touch_editor", "gamepad", "play", "presentation", "race_features", "festival", "chaos", "workshop",
)
ROAD = ("road_surface", "road_clearance", "road_features_view")
ROOMS = {
    "lobby": ("multiplayer", "lobby", "room_play", "shared_race", "crew_play"),
    "party": ("party_online", "watch_party"),
    "paddock": ("practice",),
    "race": ("online_race",),
    "spectating": ("spectate_online",),
}
SOLO_SHARDS = 8
SOLO = tuple(f"solo-{i + 1}" for i in range(SOLO_SHARDS))
GROUPS = ("server", "client", "roads", *ROOMS, *SOLO)
OFFLINE = (*CLIENT, *ROAD, "solo")
ONLINE = tuple(name for group in ROOMS.values() for name in group)


def matrix():
    return [{"suite": group, "needs_go": group == "server" or group in ROOMS}
            for group in GROUPS]


def run(*args, timeout=180, capture=False):
    print("+ " + " ".join(map(str, args)), flush=True)
    return subprocess.run(args, cwd=ROOT, check=True, timeout=timeout,
                          capture_output=capture, encoding="utf-8", errors="replace")


def godot(*args, timeout=150):
    # Some import, script and export errors leave the editor exit status at zero.
    result = run(os.environ["GODOT_BIN"], "--headless", "--path", ".", *args,
                 capture=True, timeout=timeout)
    output = result.stdout + result.stderr
    if "ERROR:" in output:
        print(output, file=sys.stderr)
        raise RuntimeError("Godot reported errors")
    for line in output.splitlines():
        if not line.lstrip().startswith(("[ ", "Godot Engine", "[godot_ai", "ADDING:")) and line.strip():
            print(line)


def prepare():
    engine = shutil.which(os.environ.get("GODOT_BIN", "godot"))
    if not engine:
        raise RuntimeError("Put Godot 4.7.2 on PATH or set GODOT_BIN to its executable")
    os.environ["GODOT_BIN"] = str(Path(engine).resolve())
    os.environ["GODOT_AI_DISABLE_TELEMETRY"] = "1"
    BUILD.mkdir(exist_ok=True)
    (BUILD / ".gdignore").touch()
    godot("--import", timeout=300)
    godot("--script", "res://tools/bake_tracks.gd")


@contextlib.contextmanager
def room_server():
    # A new loopback server keeps tests away from configured games and real players.
    with tempfile.TemporaryDirectory(prefix="slimmy-server-") as temp:
        binary = Path(temp) / ("server.exe" if os.name == "nt" else "server")
        run("go", "-C", "server", "build", "-o", str(binary), ".")
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
            addr = "127.0.0.1:" + str(probe.getsockname()[1])
        env = dict(os.environ, LISTEN_ADDR=addr, TRUST_PROXY="false", ALLOWED_ORIGINS="",
                   MAX_CONNECTIONS="32", MAX_ROOMS="8", ROOM_CAPACITY="20")
        os.environ["SLIMMY_SERVER_URL"] = f"ws://{addr}/ws"
        process = subprocess.Popen([str(binary)], cwd=ROOT, env=env)
        try:
            deadline = time.monotonic() + 12
            direct = urllib.request.build_opener(urllib.request.ProxyHandler({}))
            while True:
                if process.poll() is not None or time.monotonic() > deadline:
                    raise RuntimeError("Test server did not become ready")
                try:
                    with direct.open(f"http://{addr}/readyz", timeout=1) as response:
                        if response.status == 200:
                            break
                except OSError:
                    pass
                time.sleep(0.1)
            yield
        finally:
            process.terminate()
            try:
                process.wait(timeout=12)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()


def check_server(race):
    files = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "server").rglob("*.go"))
    pending = run("gofmt", "-l", *files, capture=True).stdout
    if pending:
        raise RuntimeError(f"Run gofmt on\n{pending}")
    run("go", "-C", "server", "mod", "verify")
    run("go", "-C", "server", "vet", "./...")
    # Combining -race and -cover instruments every hot-loop counter with
    # atomic writes. CI gets coverage from the separate bot-matrix pass.
    flag = "-race" if race else "-cover"
    run("go", "-C", "server", "test", "-count=1", flag, "./...", timeout=540)


def check_solo(shard):
    godot("--script", "res://tests/solo.gd", "--", str(shard), str(SOLO_SHARDS), timeout=540)


def check(race, group="all"):
    if group in ("all", "server"):
        check_server(race)
    if group in ("all", "client"):
        godot("--quit-after", "5")
        for name in CLIENT:
            godot("--script", f"res://tests/{name}.gd")
    if group in ("all", "roads"):
        for name in ROAD:
            godot("--script", f"res://tests/{name}.gd", timeout=300)
    if group == "all":
        # The pure solo simulations share the prepared assets read-only.
        workers = min(4, max(1, (os.cpu_count() or 2) // 2))
        with ThreadPoolExecutor(max_workers=workers) as pool:
            list(pool.map(check_solo, range(SOLO_SHARDS)))
    elif group in SOLO:
        check_solo(SOLO.index(group))
    if group == "all" or group in ROOMS:
        with room_server():
            for name in (ONLINE if group == "all" else ROOMS[group]):
                timeout = 300 if name in ("online_race", "spectate_online") else 150
                godot("--script", f"res://tests/{name}.gd", timeout=timeout)
    print(f"Checks passed ({group}).")


def check_package(preset):
    """Check packaged resources without starting a platform-specific client."""
    out = BUILD / preset.lower()
    if preset == "Android":
        with zipfile.ZipFile(out / "SlimmyDrift.apk") as apk:
            entries = (n for n in apk.namelist() if n.startswith("assets/"))
            data = "\n".join(entries).encode() + apk.read("assets/project.binary")
    elif preset == "macOS":
        with zipfile.ZipFile(out / "SlimmyDrift.zip") as archive:
            data = archive.read("Slimmy Drift.app/Contents/Resources/Slimmy Drift.pck")
    elif preset in ("Windows", "Linux", "Web"):
        data = (out / ("index.pck" if preset == "Web" else "SlimmyDrift.pck")).read_bytes()
    else:
        return  # iOS exports an Xcode project. Check the built app on the Mac.

    # Packed resource paths are present in the PCK's unencrypted file index.
    tracks = json.loads((ROOT / "server/data/tracks.json").read_text(encoding="utf-8"))
    cars = json.loads((ROOT / "server/data/cars.json").read_text(encoding="utf-8"))
    required = ["client/boot.png", "server/data/cars.json", "server/data/tracks.json", "server/data/reverse.json",
                "client/GODOT_LICENSE.txt", "client/ui/fonts/OFL.txt", "default_bus_layout.tres"]
    required.extend(f"client/world/baked/{track['id']}.scn" for track in tracks)
    required.extend(f"client/world/baked/{track['id']}_reverse.scn" for track in tracks)
    required.extend(f"client/world/previews/{track['id']}.png.import" for track in tracks)
    required.extend(f"client/audio/{track['id']}.ogg.import" for track in tracks)
    required.append("client/audio/menu.ogg.import")
    required.extend(f"client/audio/vehicles/{car['id']}_{clip}.wav.import"
                    for car in cars for clip in ("engine", "horn"))
    for path in required:
        if path.encode() not in data:
            raise RuntimeError(f"{preset} export is missing {path}")
    # project.binary records the editor plugin preference even when its
    # files and the debugger's autoload are correctly stripped.
    data = data.replace(b"res://addons/godot_ai/plugin.cfg", b"")
    if b"addons/godot_ai/" in data or b"_mcp_game_helper" in data:
        raise RuntimeError(f"{preset} unexpectedly includes editor tooling")


def configure_web(index):
    """Keep the exported splash and loader inert until we choose their viewport."""
    html = index.read_text(encoding="utf-8")
    head, marker, body = html.partition("</noscript>")
    loader, end, tail = body.partition("</body>")
    if not marker or not end or loader.count("<script") != 2 or '<script src="index.js">' not in loader:
        raise RuntimeError("Unexpected Godot Web loader. Review tools/web/landscape.js")
    web = ROOT / "tools/web"
    script = "\n".join((web / filename).read_text(encoding="utf-8")
                       for filename in ("motion.js", "landscape.js"))
    index.write_text(f'{head}{marker}\n<template id="game-loader">{loader}</template>\n'
                     f'<script>\n{script}</script>\n{end}{tail}', encoding="utf-8")


def export(presets):
    for preset in presets:
        (BUILD / preset.lower()).mkdir(exist_ok=True)
        mode = "--export-debug" if preset == "Android" else "--export-release"
        godot(mode, preset, timeout=600)
        if preset == "Web":
            configure_web(BUILD / "web/index.html")
        check_package(preset)
        print(f"Exported {preset} to {BUILD / preset.lower()}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    tasks = parser.add_subparsers(dest="command", required=True)
    tasks.add_parser("matrix", help="Print the Actions test groups as JSON")
    tasks.add_parser("prepare", help="Import resources and bake circuit scenes")
    checks = tasks.add_parser("check", help="Verify the server, scenes and a full multiplayer race")
    checks.add_argument("--group", choices=("all", *GROUPS), default="all",
                        help="Run a single independent Actions job locally")
    checks.add_argument("--race", action="store_true", help="Enable Go's data race detector")
    builds = tasks.add_parser("export", help="Build using installed Godot export templates")
    builds.add_argument("presets", nargs="+", choices=PRESETS)
    args = parser.parse_args()
    if args.command == "matrix":
        print(json.dumps(matrix(), separators=(",", ":")))
        return
    prepare()
    if args.command == "check":
        check(args.race, args.group)
    if args.command == "export":
        export(args.presets)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        if isinstance(error, subprocess.CalledProcessError):
            print(error.stdout or "", error.stderr or "", file=sys.stderr)
        sys.exit(str(error))
