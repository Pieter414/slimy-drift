# Hosting a game night

The game runs on one Go process with a WebSocket at `/ws`. A single HTTPS
site proxies that path and the `/api/sync` and `/api/social` APIs. Serving
the browser game at the same origin is optional. Native players type
the same hostname in **Multiplayer**. No hostname is selected in this repo.
The examples below are a runbook for a future deployment. GitHub Actions
and the local test commands do not connect to a VPS.

<a id="upgrade-to-080"></a>
<a id="upgrade-to-090"></a>

<a id="upgrade-to-091"></a>

<a id="upgrade-to-0100"></a>

<a id="upgrade-to-0101"></a>

<a id="upgrade-to-0102"></a>

## Upgrade to 0.11.0

Graphics run on each player's device. A room running v0.10.2 can stay online
while players upgrade to v0.11.0. Both graphics styles use the same protocol,
weather clock and race rules. An existing v0.10.2 server needs no changes.

For [Grid & timers](presets.md#grid-and-timers), use v0.10.2 or later
on the server and all clients.
The server advertises `start_rules` in protocol 8. Older clients can join
but may display default timers.

Version 0.10.1 introduced the input burst fix. Blind checkpoint
swaps turn on when everyone in the same car uses a v0.10.1 client or
newer. Older clients and servers keep the opening driver. The update
uses protocol 8 and needs no new configuration or storage migration.

The v0.9.1 server already handles the v0.10.0 client, including room
presets and shared challenges. Story progress and custom presets travel
in the optional save backup. Keep both clients on v0.10.0 or newer when
moving a save between devices.

When upgrading from before v0.9.1, update clients and the server together
for matching handbrake and bot behavior. The WebSocket messages remain
compatible with v8. Older clients can see corrections when using Drift. The Friends profile
deletion action requires a 0.9.1 or newer server. Existing social and
cloud data require no migration. Back up the private state directory
while stopped and keep a copy of the previous binary for rollback.

Before switching, check the lobby counters for connected and reserved
seats. Wait for rooms to empty. Verify the new archive against the
release checksums. Restart only the game process. Check local readiness
and run a private two-player test including a rematch. A binary rollback
can reuse the current data. Do not restore a pre-deletion social snapshot
over the current one without reconciling removal requests.

The [privacy policy](../PRIVACY.md) and [terms](../TERMS.md) cover the
official game and service. If you run a separate server, tell players
who runs it, which logs and backups you keep, how to contact you and how
to remove their data. Avoid logging API request bodies, invite codes,
WebSocket traffic and credentials.

Use [**protocol 8**](protocol.md) on the server and every racing client. Different protocol versions can
fail with `version_mismatch` or `invalid_message` if an older server receives
new fields. Plan the switch between events. Restarting the server discards
all rooms, reservations and Grand Prix standings. Keep the previous server
binary and browser export together for rollback. After the upgrade, reload
open browser tabs and update native installs before trying to resume play.

The Go executable embeds the car catalog and both circuit directions.
Build clients and server from the same commit. Check older `ROOM_CAPACITY`
overrides before inviting a full room. No extra database, asset service or
WebSocket endpoint is required for custom circuits, practice or voice.
The server validates each Workshop layout and distributes the code to room
members. [Replay files](replays.md) and profile backups stay on players'
devices unless shared.

### Optional saves and friends' boards

Compose mounts the named `slimmy-saves` volume at `/data`. The server
stores saves, time boards, social profiles, clubs and published courses here.
To disable save sync and keep social data only in memory, set `CLOUD_DIR=` in `.env` and recreate the server.
A standalone binary starts without persistence. To enable it, set
`CLOUD_DIR` to a writable private directory outside the Web root. Use one
writer per directory. The container runs as UID 65532.

- Back up the volume separately from the game binaries. Stop writes during a
  consistent backup of all saves, boards and the social directory. Restore permissions for the
  server user before restarting. Keep the volume on upgrade. Removing
  volumes with `down -v` erases these saves.
- The operator can read the data. Serve `POST /api/sync` and `POST /api/social` over HTTPS. Keep
  request bodies, key material, files and backups private. Friends see the
  name and chosen time trials a player publishes. Board times come from
  player devices and are suitable for friendly competition.
- Give players the [save and board guide](play.md#cloud-saves-and-friends).
  Each private save key grants control over one profile. A board invite
  grants access to the board. There is no password recovery service.
- Plan disk space for up to `CLOUD_LIMIT` accounts and the same number
  of boards. The service limits profile payloads to 128 KiB and accepts
  at most four concurrent sync requests. Repeated guest requests share
  the per-address admission controls. Monitor storage and quota errors.

### Friends, clubs and shared courses

Use the [current proxy routes](../deploy/nginx/locations.conf) even if the
older WebSocket route still connects. Serve the APIs on the same origin
as the game and keep their responses out of caches. The social endpoint
works without save sync. With an empty `CLOUD_DIR` it labels profiles
temporary and the server loses the directory on restart.

- The social directory holds up to the smaller of `CLOUD_LIMIT` and 1,024
  profiles. It stores a hash of each sign-in key, the friend graph, club
  memberships and up to 100 community entries. Authors publish their name
  and course code to anyone browsing that server. Players can withdraw
  their own courses. Copies other players saved remain on their devices.
- The directory and sync share four request slots. One publication at a time
  runs the test driver before adding a route. No extra database is needed.
- Party follows, online status and invitations are temporary. Room invitations
  expire in five minutes. The server keeps no transcript of room chat. Avoid
  logging request bodies at the proxy. An F- key signs a person into Friends,
  a C- invite grants club access and a D code is a public friend identifier.
  None of these can restore a lost profile backup.

### What travels through the server

Each seat has a ping indicator in the lobby. The server times a round trip
to each client about every two seconds. Only the room gets those numbers.
A missing sample shows an empty meter until a fresh measurement arrives.
Compare the same player's row on two devices. See [connection quality](protocol.md#connection-quality)
for the separate game and WebSocket measurements.

[Proximity chat](play.md#talk-to-nearby-drivers) defaults to off. It uses
short binary frames on the gameplay WebSocket. A proxy must support both
text and binary frames. Use HTTPS for the public Web client and allow the
game origin to request microphone permission if players want to talk.
The room server can read the speech it relays. Keep message bodies out of
proxy traces and logs. Voice is audible to nearby opponents too. The
server keeps no recordings and the replay format excludes speech.

## Try the stack locally

```sh
python tools/project.py export Web
docker compose --profile web config --quiet
docker compose --profile web up -d --build --wait
docker compose --profile web ps
curl -fsS http://127.0.0.1:8787/readyz
curl -fsS -H 'Content-Type: application/json' -d '{"op":"courses"}' http://127.0.0.1:8080/api/social
```

Open [the browser client](http://127.0.0.1:8080) in two windows. Create a
room and join by code. The optional `web` profile serves the export with
[Nginx](../deploy/nginx/local.conf). Its upstream uses the Compose service
name. Both published ports bind only to 127.0.0.1. Stop this environment with
`docker compose --profile web down`.

For a focused preflight, run `python tools/project.py check --group party`
with the Godot console executable on `PATH` or set in `GODOT_BIN`. It uses
a temporary loopback service and checks shared controls, a bot opponent,
championship scoring, late spectator admission, reconnect and rematch.
Use `--group paddock` for practice, voice relay with generated samples,
custom circuits, license sharing and a return to the lobby.
Use `--group social` for friends, clubs, collaborative building, crew roles,
late spectator predictions and Race Director controls.
To exercise the proxy manually, start a Pairs lobby with two people and a
bot. Have a third person use the same code during the race. Verify that the
spectator can watch without taking the wheel, then enter setup when the
host returns the group to the room.

## Public hostname and TLS

1. Choose a dedicated hostname you control and obtain a trusted certificate
   for it. Replace every `play.example.com` in a **copy** of
   [site.conf](../deploy/nginx/site.conf). Set the actual certificate paths.
   This example assumes one Nginx hop directly in front of the service.
2. Choose a tested commit. Build the browser export from it. Use the same
   revision on the server. Copy [.env.example](../.env.example) to a local
   `.env` in the Compose directory. For the supplied host Nginx configuration
   the relevant lines are as follows.

   ```dotenv
   HOST_PORT=8787
   TRUST_PROXY=true
   ALLOWED_ORIGINS=https://play.example.com
   ```

3. Validate `docker compose config --quiet` and run
   `docker compose up -d --build --wait server` on the chosen host. Leave
   the optional local Web profile off. The sample assumes the host can
   connect to the service on `127.0.0.1:8787`. Check `/readyz` there.
4. Stage the contents of `build/web/` together in a versioned directory.
   Point `/var/www/slimmy-drift` to that release. Nginx needs read access.
   Load the normal MIME table with a mapping of `.wasm` to
   `application/wasm`. A mismatched JS, PCK or WASM from another release can
   prevent startup.
5. Place [locations.conf](../deploy/nginx/locations.conf) at
   `/etc/nginx/slimmy-locations.conf` and enable the edited site as a separate
   virtual host. Verify `nginx -t` before reloading. The location forwards
   WebSocket upgrades, overwrites the real IP and protocol headers, compresses
   static assets and revalidates stable export filenames. Only the HTTPS site
   and optional HTTP redirect need public game traffic.
6. Check the public page, then create and join from two separate devices. The
   browser follows the page origin at `wss://play.example.com/ws`. Native
   clients can use the bare hostname or the full WSS URL. Run through a
   complete circuit and rematch before inviting a larger group.

**Proxy trust matters.** With `TRUST_PROXY=true`, keep the service behind the
private proxy that sets both headers. A direct WebSocket connection without
them will fail. Never publish the Go listener to the public interface in this
mode. If another CDN or proxy is added, review client address handling and
origin checks at each hop first.

## Configuration

Compose reads `.env` for substitution. A directly launched Go executable
uses process environment variables. It does not parse `.env` itself.

| Name | Default | Effect |
| --- | --- | --- |
| `HOST_PORT` | 8787 | Compose host loopback port. Match the Nginx upstream when changing it. |
| `WEB_PORT` | 8080 | Loopback browser preview only. |
| `LISTEN_ADDR` | `127.0.0.1:8787` | Direct Go listener. The container uses `:8787` internally. |
| `ROOM_CAPACITY` | 20 | Maximum human seats per room, from 2 to 20. Classic caps at 10. Pairs, Trios and their Blind modes can use all 20 seats. Spectators and disconnected reservations count toward this limit. |
| `MAX_ROOMS` | 128 | In-memory room limit, from 1 to 65536. |
| `MAX_CONNECTIONS` | 512 | Concurrent socket limit, from 1 to 65536. Leave spare slots for reconnects. |
| `ALLOWED_ORIGINS` | empty | Same-origin browser handshake by default. Set exact comma-separated HTTP(S) origins, without a path, wildcard or trailing slash. |
| `TRUST_PROXY` | false | Accept replacement headers only from an immediate private or loopback peer. |
| `SERVER_REGION` | empty | Room browser label. Up to 24 printable ASCII characters. |
| `CLOUD_DIR` | `/data` in Compose, empty for a direct run | Private storage directory. Empty disables save sync and keeps social data in memory. |
| `CLOUD_LIMIT` | 1024 | Maximum saves and maximum boards, each 1–32768. Also bounds the social directory up to 1,024 profiles. |

Native endpoint priority is `-- --server-url=wss://play.example.com/ws`,
`SLIMMY_SERVER_URL`, saved server field, then `slimmy/network/server_url` in
`project.godot`. Only a debug build automatically falls back to the development
server. Native release players may explicitly select `localhost` for the bundled
loopback address. A browser release requires HTTPS outside loopback.

## Mobile Web

Export through `python tools/project.py export Web` to include the landscape
launcher. Allow the page to load its own frame. The example proxy sets
`X-Frame-Options: SAMEORIGIN`. If adding a content security policy, keep
`frame-ancestors 'self'` and allow same-origin frames.

The optional Gyro layout reads device motion on the phone. Serve the game
over HTTPS or loopback. If you set a `Permissions-Policy`, allow
`accelerometer=(self)` and `gyroscope=(self)`. Leave the touch slider
available when the browser or device cannot supply motion data. Only the
normalized steering input goes to the server.

## Estimate room costs

Before raising the limits, run the simulation benchmark on comparable hardware.

```sh
go -C server test -run '^$' -bench '^BenchmarkRaceUpdates$' -benchmem
```

Each operation advances 1, 8 or 64 full Pairs rooms by 50 ms. Each room
contains 20 seats sharing 10 cars. The benchmark includes
three physics steps, encoding the snapshot and queueing it for every driver.
Compare `ns/op` with that 50,000,000 ns budget. The `payload-MB/s` column counts
total outbound game data per simulated second across all rooms. Measure with the current build and the rules you expect to use. The 64-room
case exercises 1,280 simulated seats and bypasses socket admission limits.
Allow extra capacity for incoming controls, framing, TLS, network latency
optional voice and the Web download. Those costs are outside this benchmark.
A talking driver sends about 8 KB/s of audio payload. The relay caps each
listener at 75 packets per second, about 24 KB/s. Test with real
clients before setting connection limits.

Bots use server CPU and take vehicle slots without opening sockets. A
single person can start a ten-car Classic race against nine bots. Include
that case in capacity tests alongside full human rooms. Spectators use a
socket and receive the same 20 Hz snapshots as drivers. A room can never
exceed ten cars, even when a group joins between rounds.

## Operation and recovery

- Use `docker compose ps`, `docker compose logs --tail=100 server` and
  `docker compose exec server /slimmy-server healthcheck`. The Go listener
  serves liveness at `/healthz` and readiness at `/readyz`. The public site
  forwards `/ws`, `/api/sync` and `/api/social` to it.
- The service logs aggregate room, seat, connection and rejected upgrade
  counts every minute. Each interval reports WebSocket and voice bytes in
  both directions, simulation steps and catch-up resets. Monitor memory,
  CPU, network egress and disconnects.
  The Compose resource caps are starting limits. Load test the target host
  before promising a player capacity.
- Rooms start private. Hosts can list them on this server. A listed code is
  visible to people browsing that server. Unlisting stops new listings and
  leaves existing codes usable. Race seats are temporary.
  Anyone with a code and an available seat can join setup or watch a running
  race, including results. A spectator can become host if every racer goes
  offline. Tokens are connection credentials. Keep them in memory and out of
  logs and URLs.
- One process owns all rooms. A short network interruption reserves a seat for
  30 seconds after disconnect. A returning player can use the active client's
  in-memory token. Reopening the app with just the invite code requests a
  new seat. **Restarting the process ends all rooms**. Avoid multiple replicas
  behind a load balancer until room routing and shared state are designed.
- Schedule upgrades between games. Keep the last tested source revision, Web
  directory and environment settings. On a regression, rebuild the previous
  server revision and switch the Web directory back as a pair. Recheck health
  and play a short race. There is no database migration or saved race state.

See [the protocol](protocol.md) for limits, recovery and version compatibility.
