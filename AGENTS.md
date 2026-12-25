# Slimmy Drift

A Godot 4.7.2 game and a single authoritative Go room server. Friends race
through checkpoint rings on narrow, icy circuits. They can hit one another,
launch off ramps and tumble off the road. Keep the bright miniature cars and
floppy slime co-drivers original. There are no guardrails.

## Work by ownership

- Open `project.godot` at the repository root in standard Godot 4.7.2.
  Keep GL Compatibility and single-thread Web support.
- `client/main.gd` owns transitions between menus, loading, driving and results.
  Keep the loader visible before doing expensive work. Warm the track and car
  meshes before sending Ready. Test practice, cancel, host changes, rematch
  and reconnect. Practice has separate cars and never awards results.
- `client/ui/` owns presentation. Keep the game landscape-only, including
  mobile Web in a portrait browser. Check phone cutouts, wide windows,
  keyboard, gamepad and multiple fingers. The HUD and five control layouts
  share `client/driving/touch_layout.gd`. `client/game/profile.gd` owns local
  preferences. Keep motion data on the device. Test Gyro in both landscape
  orientations with the touch fallback. Keep the minimap route, dial faces
  and touch artwork cached. Move markers and knobs by transform and check
  frame times during continuous steering. Never store network credentials
  or tokens in the profile. Keep backups in `client/game/archive.gd`
  private and bounded. Test import, preview and undo.
  The home screen, garage and setup use the shared theme in `client/ui/`.
  Test focus return with keys and a controller, safe insets on a narrow
  display, all three HUD presets and Reduced motion. Keep stars and Quick
  Race usable offline. `client/game/quick_race.gd` recalls a validated solo
  setup with the current car. Never resume a room or store seat data there.
- `client/story/` defines the offline [Road Trip](docs/road-trip.md). Keep
  stop IDs and star masks stable. Rebuild unlocks from prerequisites.
  `client/ui/trip/` owns the map and passport. Only a validated final
  Story result can award progress. Keep Quick Race, ordinary selections,
  drills, invited friends, replays and room results separate. Test both
  fork orders, Assist, the final cup, save transfer and replaying a stop.
- `client/game/race_presets.gd` validates [saved races](docs/presets.md)
  and share codes. Keep codes free of identity, invite, seat and save data.
  `client/ui/presets/` owns previews and scope checks. Previewing, starring
  and importing must leave active race settings unchanged. Preserve Solo
  and Local play drafts separately. Test room changes, host migration,
  full grids, a later GP round and missing Workshop layouts.
- `client/help/` and `client/ui/field_guide.gd` explain the catalog, events,
  controls, rules, settings and room options. Keep each guide entry, preview,
  contextual `?` and eligibility message aligned with the feature. Test
  `tests/field_guide.gd` and check navigation on a phone and a gamepad.
- Project driver tags from the rendered camera and interpolated car pose.
  Keep the minimap free of names. Use the standings for driver order and
  keep the spectator target separate from the local seat and its results.
  In a room only the host can return the group to setup. A rematch must
  preserve the invite code, crew and previous finish board.
- Keep local play and online split screen desktop-only. Check `Profile.handheld`
  in setup and at launch. A touch preference or attached gamepad cannot
  change that decision. Offline split screen uses one simulation. Online,
  `client/network/local_party.gd` manages independent Classic seats. Test
  hotplug, host migration, votes, and `pad_rumble.gd` feedback by driver.
  Record each race once, even if the server repeats a final frame on reconnect.
- `client/replay/` owns the bounded recording format and local library.
  Validate imports before allocation and playback. Playback, guest ghosts
  and spectators cannot earn career credit. See [the replay format](docs/replays.md).
  `layout_id` fingerprints the course for v8 tapes. `record_id` also
  includes the handling revision for ghosts, best times and boards.
  Keep older keys in profile backups when changing how a car drives.
  Keep older recording IDs stable. Test legacy tapes and current high-altitude
  recordings. What If practice must stay isolated from the source tape,
  multiplayer and race rewards.
  The release check in `client/game/release_check.gd` must leave offline
  play usable and only open official release pages on user request.
- `client/network/` owns the GameSession autoload, endpoint selection, reconnection
  and validation. Update both endpoints, tests and [the protocol](docs/protocol.md)
  together. Preserve compatibility or bump the protocol version. Keep
  ping samples per seat, expire them on disconnect and update lobby rows
  in place. Voice starts off. Use generated audio for relay tests, keep
  speech out of recordings and drop late packets before delaying controls.
- `server/` owns membership, identity, readiness, the 60 Hz simulation and race
  results. Keep Classic and solo at 10 cars and shared rooms at 20 seats.
  In Circuit, first to cross wins. Recoveries count without adding time. Accept input
  only from the owning seat. Keep broadcasts within a
  room, network I/O outside room locks and all per-peer queues bounded.
- A seat owns input. Its captain's ID identifies the car. Keep the six actions,
  splits and disconnect rules in `server/crew.go` and `client/game/crew.gd`
  synchronized. In Blind crews the captain drives first. Rotate all six
  controls and the blindfold at each checkpoint. Keep the current role on
  reconnect. Navigators keep the horn and radio. Rotate Broken Telephone
  call routing with its roles. Relay changes drivers every two gates.
  Clear held inputs and tuning on a change of driver.
  Match `server/balance.go` and `client/driving/balance.gd`
  and keep time trials, fixed rivals and adaptive race records separate.
  Test Trust Fall handoffs and blind role visibility after reconnect.
  Validate the grid against every round of a mixed Grand Prix.
- Match physics in `server/drive.go` and `client/driving/drive_model.gd`.
  The parity test covers climbs and descents on every circuit. Use the shared
  ramp start and landing indices to separate road gravity from jump physics.
  Keep visual suspension, the chase camera, effects and slime reactions
  independent of the authoritative simulation. Use `road_surface.gd` for
  smooth wheel height across road edges and sloped turns.
- Keep the modifier bit mask, lap handoffs and Grand Prix points in sync
  between the server and `client/game/rules.gd`. Test forward and reverse
  routes, including takeoff, landing, eliminations, and last-seat disconnects.
- Match `client/game/start_rules.gd` and `server/start_rules.go`. Starting
  positions move cars without changing seat ownership or event roles. Keep
  the protocol 8 start clock fixed when changing the visible lights. Test
  radio and voice with both short and long countdowns.
- Match events, modifiers, vehicle effects and two-way routes on both sides.
  Review `server/events.go`, `server/options.go` and `client/driving/events.gd`
  together. Use race ticks for weather and hazards. Check lobbies, presets,
  rematch, replays and bots when changing constraints. Crash Court votes never
  change results. See the [gameplay audit](docs/audit.md).
- Keep private rooms off the directory. Cloud saves and friend boards use
  `server/cloud.go` and `client/network/cloud_client.gd`. Test with temporary
  storage, include revision conflicts and keep keys out of URLs, logs, profile
  exports and replays. Keep the in-flight transfer alive across menu changes.
  Exercise `/api/social` with persistent and in-memory test accounts.
  Test guest edits, resync and stale revisions in collaborative Workshop.
  Friends profile deletion uses the matching private key and public code.
  Test removal with disposable data only. Never couple it to cloud save
  deletion or room membership. Keep [privacy](PRIVACY.md) and [terms](TERMS.md)
  in sync with these features. The offline reader and release packages use
  those same files. Verify both documents with `tests/legal.gd`.
- Both sides read `server/data/`. Edit the plans in `tools/generate_tracks.py`
  and run it to rebuild the track JSON. Rendering lives in `client/world/`.
  Track previews, three flyover shots, and a distinct original song keyed
  by track ID accompany every route. Re-bake after changing scenery.
  Bump `BAKE_VERSION` in `client/world/circuit.gd` when changing generated
  geometry. Keep procedural fallback working. Match Workshop validation, geometry
  and rounding in `server/blueprint.go` and `client/game/blueprint.gd`.
  Test custom tracks and moving hazards forward and in reverse.
- `client/render/` owns [the two graphics styles](docs/rendering.md).
  Keep Default on Compatibility and use Forward+ only by desktop opt-in.
  Never change simulation state or visibility distances to achieve a look.
  Keep sky, weather and material overrides local to each view. Verify
  `tests/graphics.gd`, then compare real frames on both renderers.
  Test night, snow, lava, the mirror, split screens and Reduced motion.
- `client/vehicles/` builds meshes. Re-bake stock cars after changes to the
  models. Preserve archive compatibility and keep custom styles procedural.
  Regenerate garage thumbnails after changes to the car order or meshes.
  With a graphical renderer, run
  `godot --path . --audio-driver Dummy --script tools/render_car_cards.gd`.
  Append `-- --scratch` for a preview. Commit `client/ui/art/car_cards.webp`
  and its import settings when updating the atlas.
  `tools/compose.py` renders the audio library.
  The bundled arrow and dot fallback keeps Web independent of system fonts.
  Only regenerating it with `python tools/draw_symbols.py` needs fontTools.
  Preserve licenses for fonts and third-party code. Treat `addons/godot_ai/`
  and `.agents/skills/` as pinned upstream files.

## Verification

From the repository root, set `GODOT_BIN` to the Godot console executable if
`godot` is missing from PATH. Use Go 1.26+ and Python 3.10+.

```sh
python tools/project.py prepare
python tools/project.py check
python -m unittest discover -s tools -p 'test_*.py'
node --test tests/web_motion.mjs
python tools/project.py export Web
docker compose --profile web config --quiet
```

The check command imports assets, bakes tracks, checks Go formatting, runs vet,
tests simulation parity and drives the scenes against an isolated local server.
Use `check --race` with a supported Go race detector toolchain for concurrency
changes. Look for Godot script errors even when an editor command exits 0.
Run `gofmt` on changed Go files. For a UI or graphics change also inspect an
actual rendered build. For proxy changes test the containers locally.
Release packages and tag checks are documented in [the build guide](docs/builds.md#github-releases).
Register new Godot tests in `tools/project.py` so local verification and
the Actions matrix stay aligned. Use `check --group NAME` for one job.
Use `python tools/project.py matrix` to list the CI groups and
`check --group paddock` to isolate practice and proximity chat.
Use `check --group social` for friends, Race Director, shared controls and
collaborative Workshop. The full check exercises all 16 solo shards.
To drive all 60 Story stops in a fresh campaign, use
`godot --headless --path . --script tests/story.gd -- --tour`.
Use `python tools/compose.py --story-only` to rebuild the eight chapter themes.
Keep race detection separate from the coverage and bot-matrix pass.

## Repository boundaries

- Commit Godot `.uid` and `.import` sidecars with source files. Keep `.godot/`,
  baked scenes, exports, private endpoints, credentials and signing files out of Git.
- Official Android updates retain the release key and increase the version
  code. Verify the signer against `docs/builds.md`. Never replace the key
  or publish a debug build to work around a missing secret.
- Public clients use WSS. Keep resume tokens in memory and out of logs.
- Local play and tests must work without a live VPS. Do not access a VPS, change
  DNS or deploy from this project without separate explicit instructions.
- Keep deployment changes in sync with [the example environment](.env.example)
  and [the deployment guide](docs/deployment.md).
