# Run, test and export

Use the standard [Godot 4.7.2 editor and matching export templates](https://github.com/godotengine/godot/releases/tag/4.7.2-stable).
Python 3.10+ runs the project helper without third-party packages. The server
and the full test suite use Go 1.26+. All commands below start at the repository
root. The editor and offline game also work without Go or Python.

## Point the helper at Godot

Skip this when `godot` is on PATH. On Windows, choose the console executable so
the checks can read compiler diagnostics.

```powershell
$env:GODOT_BIN = "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"
python tools/project.py prepare
```

```sh
export GODOT_BIN=/path/to/godot
python3 tools/project.py prepare
```

Open `project.godot` and press F5. The helper imports resources and builds
compressed circuit scenes in `client/world/baked/` and stock vehicle meshes
in `client/vehicles/baked/`. Both folders are disposable. A missing scene
or changed layout falls back to generating the world in memory. Source
builds check vehicle geometry against a hash of the vehicle scripts, driver
style and car catalog. Missing or outdated meshes regenerate in memory.
Run **prepare** again after editing scenery, shaders or vehicle geometry.
**check** and **export** always prepare and verify both sets of assets.
To update only the stock cars after importing, run Godot with
`--headless --path . --script res://tools/bake_vehicles.gd`.

## Tests

```sh
python tools/project.py check
python tools/project.py check --race
```

The regular client checks cover the full Story route graph, goals, save
round trips and all ten starter presets. For a longer driving test, run
`godot --headless --path . --script tests/story.gd -- --tour`. The bot
starts with a fresh trip and must earn every unlock by driving each
event. See [the gameplay audit](audit.md#road-trip-and-presets).

The first command reports Go coverage. The second runs the Go race
detector separately. Combining the race detector and coverage counters slows
the simulation enough to time out on hosted runners. Use Linux, WSL with a
Linux Godot binary, or CI if your C compiler cannot build 64-bit Go programs
with cgo. The race detector covers the room, network and service tests.
The long single-threaded circuit and checkpoint driving sweeps run in a
separate, uninstrumented pass in the same job. Coverage runs separately
with the full bot matrix.

The checks run Go formatting, module verification, vet, server tests and a
cross-language physics comparison. They exercise all 2,400 car and circuit
combinations, full grids and 80 route directions.
They also check split-screen cameras, the Workshop, moving hazards,
profile transfer, legacy replays, achievements, custom mobile layouts,
the field guide, tournament seeds, social cards, fuel and bridge failures,
update prompts and suspension at the road edge. Online tests
use a temporary loopback server. Two full races cover spectators, dropouts,
results and rematches. Those races run in parallel on GitHub and take about
seven minutes together when run sequentially on one computer.

The full local run shares one import across up to three parallel solo
simulations. Each group has 30 minutes on a shared machine. The same group
gets 13½ minutes when run individually.

To reproduce one Actions job, run only its group. Each invocation imports
and bakes its own project, so use separate checkouts if running several at
once.

```sh
python tools/project.py matrix
python tools/project.py check --group server --race
python tools/project.py check --group solo-2
python tools/project.py check --group spectating
```

Use `SLIMMY_BOT_MATRIX=1 go -C server test -count=1 -cover ./...` in a
POSIX shell for the additional coverage pass and bot scenarios. In PowerShell
set `$env:SLIMMY_BOT_MATRIX = "1"` before the command and remove it when
finished. Point `GODOT_BIN` at the matching Godot build for parity checks.

Run `node --test tests/web_motion.mjs` with Node.js 20+ to check browser
motion permissions, rotation and stale readings without a phone. This test
uses only Node's standard library. The exported game runs without Node.

For a fast server-only pass, run `go -C server test ./...`. To run the
interactive part of the test suite individually, start `go -C server run .`
and use e.g. `godot --headless --path . --script res://tests/room_play.gd`.
Keep test clients on a local endpoint. Headless tests disable saves. Audio
checks use a dummy output driver.

## Exports

Install templates for the exact editor version using the Godot template
manager. Choose one or more case-sensitive preset names.

```sh
python tools/project.py export Web Windows Linux macOS
python tools/project.py export Android
```

| Preset | Artifact | Distribution notes |
| --- | --- | --- |
| Web | `build/web/index.html` and siblings | Serve the entire directory over HTTP locally or HTTPS publicly. Single-thread, WebGL 2. |
| Windows | `build/windows/SlimmyDrift.exe` | Keep `SlimmyDrift.pck` alongside the x86-64 executable. |
| Linux | `build/linux/SlimmyDrift.x86_64` | Keep its PCK alongside and preserve the executable bit. Use `chmod +x` if needed. |
| macOS | `build/macos/SlimmyDrift.zip` | Universal app archive. Use Apple signing and notarization before public distribution. |
| Android | `build/android/SlimmyDrift.apk` | ARM64 and x86-64 APK with Internet, vibration and optional microphone access. |
| iOS | `build/ios/SlimmyDrift.zip` | Xcode project export on macOS. Finish signing and device builds in Xcode. |

The client uses `com.slimmydrift.game` as the example app ID. Confirm the ID,
versions, ownership, platform permissions and signing before store submission.
The export helper checks desktop, Web and Android packages for the startup
art, audio bus, every song, engine and horn, all previews, baked scenes,
game data and licenses. It also checks that the
editor assistant and its debugger have been stripped.

All six export presets include the [project license](../LICENSE). The
standalone Windows, Linux, Web and server archives also carry a readable
`LICENSE` at the top level. The server has its own [copy](../server/LICENSE)
so the Docker image can include `/LICENSE` with just the server directory
as its build context. Keep both copies identical. The release tests check
them before packaging.

## GitHub Releases

[Game and server](../.github/workflows/ci.yml) checks pull requests, pushes
to `main`, version tags and manual runs. In one branch, the source checks
verify both generated track files, run the Python and Web motion tests
and read the test groups from [the project helper](../tools/project.py).
These 26 jobs can run in parallel. A separate Go job runs coverage
with `SLIMMY_BOT_MATRIX=1` while the race detector runs in the server job.

| Group | Main checks |
| --- | --- |
| `server` | Go formatting, vet, race detection, Godot parity |
| `client` | Game launch, controls, garage, settings, updates, replays, local play and UI |
| `roads` | Surface continuity, scenery, landings and camera clearance |
| `solo-1` through `solo-16` | 150 car and circuit pairings per job, plus full grid checks |
| `lobby`, `party` | Classic and shared rooms, voting, late joins, radio, series and reconnects |
| `paddock` | Practice, cloud saves, friends’ times, proximity audio, license sharing, scheduled rounds and custom circuits |
| `social` | Friends, parties, clubs, the Race Director, crew challenges, tournaments and live Workshop edits |
| `hybrid` | Several desktop drivers racing in one online room |
| `race`, `spectating` | Real-time multiplayer runs against separate local servers |

In parallel the [Godot setup script](../.github/scripts/godot.sh) verifies
one template archive and splits it by platform. Web, Windows, Linux,
macOS and Android build independently. A pull request builds Web only.
Web checks include the local Compose proxy, its headers and a multiplayer
connection through it. Pushes and manual runs also check the Linux launch,
Android signature and all seven release packages.

The stable `verify` check requires the complete test matrix and all expected
builds, including the package job when applicable. A newer push can cancel
an older run on the same branch. Tag runs finish independently. The Web
artifact remains available for seven days. A manual run also keeps the
release bundle for two days.

For a local rehearsal, export Web, Windows, Linux, macOS and Android as above.
Use the version in `project.godot` prefixed with `v` when packaging.

```sh
python -m unittest discover -s tools -p 'test_*.py'
python tools/release.py v0.11.0
```

The packager checks the exported game data, version, empty public server
setting and bundled copies of LICENSE, PRIVACY.md and TERMS.md. It then
builds both Linux servers and writes the archives with
`SHA256SUMS.txt` in `build/release/`. From that folder, run
`sha256sum --check SHA256SUMS.txt` or use `Get-FileHash` on Windows.

Add release notes in `docs/releases/vX.Y.Z.md` for the exact tag, following
the [v0.10.0 example](releases/v0.10.0.md). If that file is absent, the workflow
asks GitHub to generate the notes.

To publish, update `config/version` in `project.godot` and increment the
Android version code in `export_presets.cfg`. Wait for green checks on the
release commit. Push an annotated `vX.Y.Z` tag on that commit. The tag must
match the game version. The workflow rebuilds and verifies the packages.
Only the final job has write permission and creates a GitHub Release. No
server is deployed. Use matching packages for a fresh installation.
Versions 0.8.0 through 0.11.0 use [protocol 8](protocol.md). Use v0.10.2 or later
on the server and all clients for [Grid & timers](presets.md#grid-and-timers). Blind
checkpoint handoffs require v0.10.1 on the server and all seats in that
car. Older crews retain their starting driver. Story progression is local.
Shared challenges and presets send existing room settings.

The complete trailer, update trailer, circuit tour, stereo demo, chapter
soundtrack, sampler and three example replays are optional attachments. They stay out of client
packages and Git history. Verify them with `MEDIA-SHA256SUMS.txt`. Keep the game
and server archives under the separate `SHA256SUMS.txt` generated by CI.
The README links to specific release assets. When changing a download
target, check that the exact filename exists on that tag.

For playback in the README, upload a compact H.264/AAC MP4 as a GitHub
attachment. Put its standalone `https://github.com/user-attachments/assets/…`
URL on a line with blank lines above and below. Check the rendered README
signed out, including playback and seeking. Use release asset links only
for explicitly labeled downloads.

### Android

**v0.11.0 uses Android version code 15.** With the release key it updates
the official v0.10.2 (code 14), v0.10.1 (code 13),
v0.10.0 (code 12), v0.9.1 (code 11), v0.9.0 (code 10) and v0.8.0 (code 9) APKs with the
same app ID and signing key.
The release certificate has SHA-256 fingerprint
`ef023d1195e51971c7de84a1c86a00c37649ad30176a80dfb232fcd3a0f5a4f5`.
Test builds from v0.7.0 and earlier have a different signer. Before uninstalling one,
[export the profile and any saved replays](play.md#move-your-save) to
storage outside the app. Verify the files, install the release APK and
restore them. Personal-best ghosts are outside the profile export.
Future upgrades use the release key.

Follow the [Godot Android export guide](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html).
The Android preset uses the [adaptive monochrome icon layer](https://docs.godotengine.org/en/stable/classes/class_editorexportplatformandroid.html#class-editorexportplatformandroid-property-launcher-icons-adaptive-monochrome-432x432)
with the [slime silhouette](../client/android_slime.svg). The default game
icon supplies the full-color artwork. Android vibration uses the `VIBRATE` permission. For **Hold to talk**, the APK declares
microphone access. Leave speech off to play without granting that permission.

In **Editor Settings → Export → Android**, set Java SDK Path to a JDK 17
directory and Android SDK Path to the SDK root. Use current platform tools
and the required SDK platform and build tools. The local test used build
tools 36.1.0. Export the debug APK, then install with `adb install -r
build/android/SlimmyDrift.apk` on your selected test device. For a USB test
server on your development computer, `adb reverse tcp:8787 tcp:8787` maps
`localhost` on that device to the local Go server. Remove the mapping after
testing with `adb reverse --remove tcp:8787`.

For repeatable APK upgrades, keep the same app ID and release key and increase
`version/code` for each tag. Set all three
[Godot signing variables](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html#environment-variables)
for local release exports. They are `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`,
`GODOT_ANDROID_KEYSTORE_RELEASE_USER` and `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`.
The alias and keystore must use the same password. Keep an offline backup of
the key. Never commit the key or passwords.

For GitHub tag pushes set three Actions secrets. Store the base64-encoded
keystore in `ANDROID_KEYSTORE_BASE64`, its alias in `ANDROID_KEY_ALIAS` and the
password in `ANDROID_KEY_PASSWORD`. Pin the signing certificate via the
repository variable `ANDROID_SIGNER_SHA256` (64 hex characters, no colons).
Official tag builds require the pin and all three secrets. Forks can omit
the pin.
Only the Android tag job receives secrets. It verifies the APK certificate
against the keystore, removes the temporary file and packages `android.apk`.
Partial configuration stops the build. In an unconfigured fork the existing
`android-debug.apk` path stays available as a test build. CI gives debug
exports a temporary key. Switching keys can require uninstalling an older
build. Export a backup before uninstalling or local data will be erased.
Use the required signed app bundle format for store distribution. For emulator testing use hardware graphics. The
SwiftShader renderer can hit a [shader uniform limit](https://github.com/godotengine/godot/issues/109550)
and display a blank screen.

### iOS

Use [Godot's iOS export workflow](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_ios.html)
on a Mac with Xcode. Select your Apple team, replace the example bundle ID
if needed and run `python3 tools/project.py export iOS`. Open the exported
project, set signing and provisioning in Xcode and test on a real device.
No team ID or certificates are bundled here.

## Manual release checks

1. Open a fresh install. Check the three lessons, Skip and How to play.
   Confirm the garage turntable and sound after the first interaction. Check
   that settings persist and the lessons stay closed after relaunch.
2. Test both landscape orientations and a mobile browser held upright. The
   game stays horizontal. Check the five layouts under Settings → Mobile
   at minimum and maximum spacing. Hold gas, steering and Drift together.
   Check the road hold gesture too. Verify the FPS panel clears cutouts and
   the mirror updates every rendered frame until disabled.
   For Gyro, test left and right with the device upright and angled, recenter,
   then rotate the phone 180° without restarting. Test a Web permission
   denial, touch override and a seat with only one steering direction.
3. Start a cold race on each track. Match the flight, track preview, music
   credit and actual song. Skip the flyover in solo and check the synchronized
   online countdown. Confirm a recovery adds no time. Test restart and replay.
4. Host and join on different platforms. Test Classic, Pairs and Trios. Swap
   seats and actions, check the captain's car and every driver's permissions.
   Change the track during preparation, check that everyone must ready again
   and verify the rear car is visible before a bump. Listen to a pass and a
   horn through headphones. Check that overhead names follow the cars while
   the standings change. Check ping, adaptive and fixed races, spectator
   controls, reconnect handoffs and host changes. Return to the same room,
   change car and circuit, and check Last race before starting the rematch.
5. Start a Grand Prix and check points through a rematch and a host change.
   Try Hot Swap in a trio, a private crew call, a spectator who joins late,
   and a gap on each reverse route. Confirm the ghost target remains below
   the mirror on a phone. Export and import a full replay on another device.
6. Check the exported game's update prompt against a controlled version.
   Test offline startup, reminder on the next launch, skipping one version,
   and the manual check. Validate HTTPS and WSS separately when staging a
   public server.
7. Check every driver's ping in a two-client lobby. Pause one connection
   and confirm the stale sample disappears. Start practice, join late,
   return to the same room and launch a shared car. Try **Listen**, **Mute**
   and **Hold to talk** on two devices with headphones. Check grant, denial,
   release, loss of focus and leaving the room.
8. Import a Workshop code on the host, run it in reverse, then replay
   the recording on a second device. Verify profile export, preview,
   restore and undo with a disposable profile. Keep replays separate.
9. Open the field guide from the home screen, event setup, a rule and a
   setting. Search for a crew challenge, pause the demo and return. Check
   the same selection still has focus. Repeat with touch and a gamepad.
10. Cross a ring in Blind pairs and trios. Check the wheel, map, mirror and
    blindfold on both devices. In Broken Telephone check all three roles
    after each change. Reconnect mid-leg and test a rematch. Let the last
    car time out and check the animated summary, highlights and standings.
11. Check a private Workshop with two editors, a late joiner, a test lap,
    a publish and a withdrawal. Restart a disposable server with the same
    private data directory and verify club membership and course ratings.

## Regenerate source assets

- Edit the plans in `tools/generate_tracks.py` and run it to update the shared
  JSON. The generator checks [difficulty](circuits.md) against the original
  three circuits. Refresh the 720×360 previews and the shots in
  `client/world/vistas.gd` after visual changes. Re-bake and rebuild the
  server and all clients together. For a preview rehearsal, run
  `godot --path . --script tools/render_previews.gd -- --scratch all`.
  Inspect `build/track-previews/` before omitting `--scratch` and passing
  the specific track IDs to refresh.
- `python tools/compose.py` regenerates the original audio bank with NumPy,
  SciPy and FFmpeg installed. Use `python tools/compose.py --vehicles-only`
  to regenerate the 60 engine and horn pairs or `--music-only` for the
  menu and 40 circuit themes. The rendered audio is tracked.
- `godot --path . --script tools/render_boot.gd` regenerates the startup PNG
  from the game's logo and mascot. Use a graphical Godot process.
