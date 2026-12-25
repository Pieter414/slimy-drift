"""Build and test Slimmy Drift with the standard library, Godot and Go."""
import argparse
import contextlib
from concurrent.futures import ThreadPoolExecutor
import hashlib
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
# tests in one checkout with the same per-group server isolation as CI.
CLIENT = (
    "network", "net_motion", "crew", "balance", "vehicles", "audio", "garage",
    "updates", "archive", "weather", "graphics", "split_screen", "tape", "studio", "replay_library", "results",
    "touch", "touch_editor", "gamepad", "play", "presentation", "race_features", "festival", "chaos", "workshop",
    "events", "mechanics", "training", "performance", "field_guide", "disasters", "crash_props", "tournament", "friendship",
    "glow_up", "dashboard", "galleries", "paddock_ui", "finish", "legal",
    "story", "travel_board", "trip_integration", "presets", "start_rules", "stage2_policy", "stage2_driving", "bot_lab",
)
ROAD = ("road_surface", "road_clearance", "road_features_view")
ROOMS = {
    "lobby": ("multiplayer", "lobby", "room_play", "shared_race", "crew_play", "guided_online", "road_online", "social"),
    "party": ("party_online", "watch_party", "court_online"),
    "paddock": ("practice", "cloud"),
    "social": ("friends_online", "director_online", "control_room", "co_build", "trip_online"),
    "hybrid": ("hybrid",),
    "race": ("online_race",),
    "spectating": ("spectate_online",),
}
SOLO_SHARDS = 16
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
    try:
        result = run(os.environ["GODOT_BIN"], "--headless", "--path", ".", *args,
                     capture=True, timeout=timeout)
    except subprocess.CalledProcessError as exc:
        # Preserve scene assertions in CI even when Godot exits non-zero.
        if "--script" in args or "--quit-after" in args:
            print((exc.stdout or "") + (exc.stderr or ""), file=sys.stderr)
        raise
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
    godot("--script", "res://tools/bake_vehicles.gd")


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
                   MAX_CONNECTIONS="32", MAX_ROOMS="8", ROOM_CAPACITY="20",
                   CLOUD_DIR=str(Path(temp) / "saves"), CLOUD_LIMIT="8", SERVER_REGION="Local test")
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
    # These two long, single-threaded driving sweeps account for millions
    # of ticks but own no concurrent state. Keep them in every check and
    # run the race detector on the room, service and network tests.
    base = ("go", "-C", "server", "test", "-count=1")
    sweeps = "^Test(CircuitsAreDrivable|JumpsAfterCheckpointReset)$"
    if race:
        run(*base, "-race", "-skip", sweeps, "./...", timeout=540)
        run(*base, "-run", sweeps, "./...", timeout=360)
    else:
        run(*base, "-cover", "./...", timeout=540)


def check_solo(shard, *, parallel=False):
    # Three simulations sharing one development machine can take over
    # 20 minutes under load. CI runs each group on a dedicated runner.
    timeout = 1800 if parallel else 810
    godot("--script", "res://tests/solo.gd", "--", str(shard), str(SOLO_SHARDS), timeout=timeout)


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
        workers = min(3, max(1, (os.cpu_count() or 2) // 2))
        with ThreadPoolExecutor(max_workers=workers) as pool:
            list(pool.map(lambda i: check_solo(i, parallel=True), range(SOLO_SHARDS)))
    elif group in SOLO:
        check_solo(SOLO.index(group))
    # Keep the account store and per-IP admission budget private to each
    # group. A preceding cloud suite must not rate-limit the social tests.
    for suite, scripts in ROOMS.items():
        if group not in ("all", suite):
            continue
        with room_server():
            for name in scripts:
                timeout = 300 if name in ("online_race", "spectate_online") else 150
                godot("--script", f"res://tests/{name}.gd", timeout=timeout)
    print(f"Checks passed ({group}).")


def check_package(preset):
    """Check packaged resources without starting a platform-specific client."""
    out = BUILD / preset.lower()
    documents = ("LICENSE", "PRIVACY.md", "TERMS.md")
    if preset == "Android":
        with zipfile.ZipFile(out / "SlimmyDrift.apk") as apk:
            entries = (n for n in apk.namelist() if n.startswith("assets/"))
            data = "\n".join(entries).encode() + apk.read("assets/project.binary")
            data += b"".join(apk.read(f"assets/{name}") for name in documents)
    elif preset == "macOS":
        with zipfile.ZipFile(out / "SlimmyDrift.zip") as archive:
            data = archive.read("Slimmy Drift.app/Contents/Resources/Slimmy Drift.pck")
    elif preset in ("Windows", "Linux", "Web"):
        data = (out / ("index.pck" if preset == "Web" else "SlimmyDrift.pck")).read_bytes()
    else:
        return  # iOS exports an Xcode project. Check the built app on the Mac.

    # Check the actual contents so stale or partial legal notices can't ship.
    for name in documents:
        if (ROOT / name).read_bytes() not in data:
            raise RuntimeError(f"{preset} export is missing the current {name}")
    # Packed resource paths are present in the PCK's unencrypted file index.
    tracks = json.loads((ROOT / "server/data/tracks.json").read_text(encoding="utf-8"))
    cars = json.loads((ROOT / "server/data/cars.json").read_text(encoding="utf-8"))
    required = ["client/boot.png", "server/data/cars.json", "server/data/tracks.json", "server/data/reverse.json",
                "client/GODOT_LICENSE.txt", "client/ui/fonts/OFL.txt", "default_bus_layout.tres"]
    required.extend(f"client/world/baked/{track['id']}.scn" for track in tracks)
    required.extend(f"client/world/baked/{track['id']}_reverse.scn" for track in tracks)
    required.extend(f"client/world/previews/{track['id']}.png.import" for track in tracks)
    required.extend(f"client/audio/{track['id']}.ogg.import" for track in tracks)
    required.extend(f"client/audio/trip{i}.ogg.import" for i in range(1, 9))
    required.extend(["client/audio/menu.ogg.import", "client/ui/art/car_cards.webp.import",
                     "client/ui/art/callouts.svg.import", "client/ui/fonts/SlimmySigns.ttf.import"])
    required.extend(f"client/ui/art/{style}.webp.import" for style in ("default", "realistic", "realistic_compatibility"))
    required.extend(f"client/render/sky/{kind}.hdr.import" for kind in ("day", "moon", "lava", "city", "space", "studio"))
    required.extend(f"client/render/maps/{kind}.png.import" for kind in ("grain", "asphalt"))
    required.extend(icon.relative_to(ROOT).as_posix() + ".import"
                    for icon in (ROOT / "client/ui/art/symbols").glob("*.svg"))
    required.extend(f"client/vehicles/baked/{car['id']}.res" for car in cars)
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
    # IDBFS syncs the whole mount, including deletions from another tab's snapshot.
    # Mount only this build's user directory so the normal game's database stays closed.
    lab = "Slimmy Drift Bot Lab"
    head = head.replace("<title>Slimmy Drift</title>", f"<title>{lab}</title>")
    before, declaration, rest = loader.partition("const GODOT_CONFIG = ")
    if not declaration:
        raise RuntimeError("Missing Godot Web loader configuration")
    config, offset = json.JSONDecoder().raw_decode(rest)
    config["persistentPaths"] = [f"/userfs/{lab}"]
    loader = before + declaration + json.dumps(config, separators=(",", ":")) + rest[offset:]
    web = ROOT / "tools/web"
    script = "\n".join((web / filename).read_text(encoding="utf-8")
                       for filename in ("motion.js", "landscape.js"))
    index.write_text(f'{head}{marker}\n<template id="game-loader">{loader}</template>\n'
                     f'<script>\n{script}</script>\n{end}{tail}', encoding="utf-8")


def export_mode(preset, env):
    if preset != "Android":
        return "--export-release"
    credentials = [env.get("GODOT_ANDROID_KEYSTORE_RELEASE_" + name)
                   for name in ("PATH", "USER", "PASSWORD")]
    if any(credentials) and not all(credentials):
        raise RuntimeError("Provide all three Godot Android release keystore variables")
    return "--export-release" if all(credentials) else "--export-debug"


def export(presets):
    for preset in presets:
        (BUILD / preset.lower()).mkdir(exist_ok=True)
        mode = export_mode(preset, os.environ)
        if preset == "Android":
            marker = BUILD / "android" / "release.sha256"
            marker.unlink(missing_ok=True)
        godot(mode, preset, timeout=600)
        if preset == "Web":
            configure_web(BUILD / "web/index.html")
        check_package(preset)
        if preset == "Android" and mode == "--export-release":
            package = BUILD / "android" / "SlimmyDrift.apk"
            marker.write_text(hashlib.sha256(package.read_bytes()).hexdigest() + "\n", encoding="ascii")
        print(f"Exported {preset} to {BUILD / preset.lower()}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    tasks = parser.add_subparsers(dest="command", required=True)
    tasks.add_parser("matrix", help="Print the Actions test groups as JSON")
    tasks.add_parser("prepare", help="Import resources and bake circuits and stock vehicles")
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
