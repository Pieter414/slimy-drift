# Slimmy Drift

Run commands from the root. Use standard Godot 4.7.2, Python 3.10+ and Go 1.26+.
Set `GODOT_BIN` to the console executable if `godot` is missing from `PATH`.

## Run focused checks

- `python3 tools/project.py matrix` lists CI groups. Run one with
  `python3 tools/project.py check --group lobby`. Omit `--group lobby` for
  the full suite, including 16 solo shards. Each room group starts its own
  loopback server with temporary saves and fresh rate limits.
- `check` and `export` both run `prepare` first. They write the same imports
  and baked assets, so run concurrent jobs in separate checkouts.
- For one offline test, run `python3 tools/project.py prepare` on a fresh
  checkout, then `godot --headless --path . --script res://tests/story.gd`.
  Append `-- --tour` for the full campaign. Check output for `ERROR:` even
  on exit 0. Inspect UI changes with a graphical renderer.
- Register each new `tests/*.gd` once in `CLIENT`, `ROAD` or `ROOMS` in
  `tools/project.py`. `tools/test_matrix.py` enforces this. Go owns `drive_parity.gd`.
- `go -C server test -count=1 -run '^TestCrewLayouts$' .` runs one Go test.
  Direct Go runs skip `TestGodotParity` unless `GODOT_BIN` is set.
  `python3 tools/project.py check --group server --race` sets it, checks
  `gofmt`, verifies modules and runs vet and tests. Keep the expensive
  [bot coverage pass](.github/workflows/ci.yml) separate from race detection.
- CI also runs `python3 -m unittest discover -s tools -p 'test_*.py'` and
  `node --test tests/web_motion.mjs` (Node 20+) outside `project.py check`.

## Keep client and server in sync

- `client/main.tscn` starts `client/main.gd`. Show the loader before warming
  track and car meshes. Send Ready only if the `GameSession` lobby revision
  still matches the one used for preparation.
- Go owns room state, the 60 Hz simulation and results. Mirror `server/drive.go`
  in `client/driving/drive_model.gd`, including ramp and landing boundaries.
  Keep visual suspension and camera effects out of physics.
- Match `client/game/start_rules.gd` and `server/start_rules.go`. Starting
  positions move cars without changing seat ownership or event roles. Keep
  the protocol 8 start clock fixed when changing the visible lights. Test
  radio and voice with both short and long countdowns.
- Match events, modifiers and eligibility in `server/{events,options}.go`,
  `client/driving/events.gd` and `client/game/rules.gd`. Check both directions
  and every round of mixed cups. Mirror Workshop rounding and validation in
  `server/blueprint.go` and `client/game/blueprint.gd`.
- A seat owns input. The captain's ID identifies the car across handoffs.
  Match `server/crew.go` and `client/game/crew.gd`. Clear held inputs and
  tuning on handoff and preserve roles on reconnect. Keep network I/O outside
  room locks, broadcasts room-local and per-peer queues bounded.
- For wire changes, update `server/protocol.go`, `client/network/lobby_protocol.gd`, tests and
  [the protocol](docs/protocol.md) together. Bump both versions for breaking changes.
- For manual rooms, run `go -C server run .` and enter `localhost` in two
  native clients. Web uses the page origin for `/ws` and ignores
  `SLIMMY_SERVER_URL`. Public clients require WSS.

## Protect player state

- The HUD, controller and touch editor share `client/driving/touch_layout.gd`.
  Keep the game landscape-only even in a portrait browser.
- Disable split screen when `Profile.handheld` is true at setup or launch.
  Offline drivers share one simulation. Online, `client/network/local_party.gd`
  manages independent Classic seats. A repeated final frame after reconnect
  must not duplicate a recording or reward.
- Only validated final solo Story results advance the [Road Trip](docs/road-trip.md).
  Preserve stop IDs and star masks. Practice, replays and spectators earn no credit.
  Keep [preset](docs/presets.md) previews and imports separate from active settings.
- In `client/game/catalog.gd`, `layout_id` identifies the course for [replays](docs/replays.md).
  `record_id` also includes the handling revision for ghosts, times and boards.
  Preserve legacy keys in `client/game/archive.gd` when handling changes.
- Keep resume tokens in memory. Exclude credentials from URLs, logs, profiles,
  share codes and recordings. Keep motion data on-device and speech out of replays.
  Test account deletion with disposable data only. Keep `PRIVACY.md` and
  `TERMS.md` current. The offline reader and exports use those files directly.

## Regenerate and package assets

- `client/render/` owns [the two graphics styles](docs/rendering.md).
  Keep Default on Compatibility and use Forward+ only by desktop opt-in.
  Never change simulation state or visibility distances to achieve a look.
  Keep sky, weather and material overrides local to each view. Verify
  `tests/graphics.gd`, then compare real frames on both renderers.
  Test night, snow, lava, the mirror, split screens and Reduced motion.
- Edit circuit plans in `tools/generate_tracks.py`, then run
  `python3 tools/generate_tracks.py`. Commit both `server/data/tracks.json`
  and `server/data/reverse.json`. Rebuild both sides: Go embeds the catalogs
  and Godot reads them as resources.
- Bump `BAKE_VERSION` in `client/world/circuit.gd` for mesh changes that leave
  the route unchanged. Re-run `prepare` after scenery or vehicle changes.
  Keep procedural fallback working. See [previews and audio](docs/builds.md#regenerate-source-assets).
- After changing car order or meshes, regenerate `client/ui/art/car_cards.webp`
  with `godot --path . --audio-driver Dummy --script tools/render_car_cards.gd`.
  This requires graphics. Append `-- --scratch` for a preview.
- Commit `.uid` and `.import` sidecars. Leave `.godot/`, baked scenes, vehicle
  caches and exports untracked. Treat `addons/godot_ai/` and `.agents/skills/`
  as [pinned upstream files](docs/tooling.md).
- Keep GL Compatibility and single-threaded Web. Use matching export templates
  and `python3 tools/project.py export Web` to inject the landscape loader and
  motion bridge. For proxy changes, test the export locally with
  `docker compose --profile web up --build --wait`.
- [Android updates](docs/builds.md#android) require the original signer and a
  higher version code. With all release credentials unset, `export Android`
  builds a debug APK. Never publish it.
- Do not access a VPS, change DNS or deploy without separate explicit instructions.
  Keep deployment changes in sync with `.env.example` and [the deployment guide](docs/deployment.md).
