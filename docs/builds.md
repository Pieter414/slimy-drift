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
compressed circuit scenes in `client/world/baked/`. They are disposable. A
missing scene or changed layout falls back to generating the world in memory.
Run **prepare** again after editing the scenery or shaders. **check** and
**export** always prepare the project themselves.

## Tests

```sh
python tools/project.py check
python tools/project.py check --race
```

The second command adds Go race detection. It needs a compatible C toolchain.
Run it in Linux, WSL with a Linux Godot binary, or CI if your Windows C compiler
cannot build 64-bit Go programs with cgo.

The checks run Go formatting, dependency verification, vet, server tests and
a cross-language physics comparison. Headless Godot tests cover the network
parser, all 18 car/track combinations, bot grids, vehicle suspension and crash
reactions, settings, touch, ghosts and restart. The helper starts its own server
on a free loopback port for the lobby, race preparation, reconnect and full
online race tests. Expect a real lap to take around a minute.

For a fast server-only pass, run `go -C server test ./...`. To run the
interactive part of the test suite individually, start `go -C server run .`
and use e.g. `godot --headless --path . --script res://tests/room_play.gd`.
Keep test clients on a local endpoint. Headless tests disable saves and sound.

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
| Android | `build/android/SlimmyDrift.apk` | Debug-signed ARM64 and x86-64 test build with Internet permission. |
| iOS | `build/ios/SlimmyDrift.zip` | Xcode project export on macOS. Finish signing and device builds in Xcode. |

The client uses `com.slimmydrift.game` as the example app ID. Confirm the ID,
versions, ownership, platform permissions and signing before store submission.
The export helper checks desktop, Web and Android packages for the startup
art, audio bus, baked scenes, game data and licenses. It also checks that the
editor assistant and its debugger have been stripped.
The GitHub workflow runs tests and provides a Web artifact for seven days.
It has no deployment step or signing credentials.

### Android

Follow the [Godot Android export guide](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html).
In **Editor Settings → Export → Android**, set Java SDK Path to a JDK 17
directory and Android SDK Path to the SDK root. Use current platform tools
and the required SDK platform and build tools. The local test used build
tools 36.1.0. Export the debug APK, then install with `adb install -r
build/android/SlimmyDrift.apk` on your selected test device. For a USB test
server on your development computer, `adb reverse tcp:8787 tcp:8787` maps
`localhost` on that device to the local Go server. Remove the mapping after
testing with `adb reverse --remove tcp:8787`.

For a store release use a separate release keystore and the required signed
bundle format in Godot. Keep passwords, keys and export credentials out of
version control. A debug APK cannot update an installed copy signed by a
different key.

### iOS

Use [Godot's iOS export workflow](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_ios.html)
on a Mac with Xcode. Select your Apple team, replace the example bundle ID
if needed and run `python3 tools/project.py export iOS`. Open the exported
project, set signing and provisioning in Xcode and test on a real device.
No team ID or certificates are bundled here.

## Manual release checks

1. Open a fresh install. Confirm the slime artwork, garage turntable and sound
   after the first interaction. Check volume, camera and keyboard changes after
   relaunch.
2. Check landscape and portrait, a narrow phone, a wide desktop, a gamepad and
   a browser. Hold steering, gas and drift together. Switch cameras while held.
3. Start a cold race on each track. Watch the real stage labels. Confirm the
   countdown starts with the circuit visible, the next ring lights up and a
   fall costs two seconds. Check restart and local replay.
4. Host and join on different platforms. Change the track during preparation,
   check that everyone must ready again, drive into another car and confirm
   both displays agree. Test short reconnects, a host leaving, results and rematch.
5. Verify public HTTPS and WSS on a staging hostname before sharing a release.

## Regenerate source assets

- Edit the plans in `tools/generate_tracks.py` and run it to update the shared
  JSON. Refresh the 720×360 circuit previews after visual changes. Re-bake
  and rebuild the server and all clients together.
- `python tools/compose.py` regenerates the original audio bank with NumPy,
  SciPy and FFmpeg installed. The rendered audio is tracked.
- `godot --path . --script tools/render_boot.gd` regenerates the startup PNG
  from the game's logo and mascot. Use a graphical Godot process.
