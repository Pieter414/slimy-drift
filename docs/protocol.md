# Slimmy Drift multiplayer protocol v8

<a id="slimmy-drift-multiplayer-protocol-v7"></a>
<a id="slimmy-drift-multiplayer-protocol-v6"></a>

Slimmy Drift 0.8.0 through 0.11.0 use **protocol 8**. Use 0.9.1
or newer for matching handbrake prediction and the optional `delete_profile`
social operation. Earlier protocol versions receive `version_mismatch`.
In 0.11.0, graphics preferences stay on the device. Drivers using Default
and Realistic can share a room with the same weather and race clock.
In 0.10.2, servers send [`start_rules`](#starting-grid-and-timers) in
rooms and listings. Older clients can still race with a v0.10.2 server
but display the default countdown and elimination interval.
In 0.10.1, [Blind checkpoint swaps](#blind-crews-and-handoffs) are
negotiated per car on Ready. Older peers keep the original fixed driver.
In 0.10.0 a host can bring a Story challenge into a room through the existing
`preset` message. Its race rules travel without the trip ID, characters,
goals, unlocks or Assist. A room result never awards Story progress.
Each human seat has its own WebSocket. The Go server owns membership,
inputs, simulation time, collisions, progression, scores and results.
The host chooses the rules and starts each race. A host change leaves
the simulation running.

Start with [the Go wire types](../server/protocol.go) and
[the Godot validator](../client/network/lobby_protocol.gd). In v8 the
room's `mode` decides who drives each car, `event` sets the objective,
`mods` combines modifiers and damage, and `tune` travels with each driving
input. Values such as `job` are meaningful only in the selected event.
WebSocket protocol 8, Workshop codes `SD6` and `SD8`, and replay format `SDR4` have
independent versions.

| Topic | Reference |
| --- | --- |
| Connection | [Endpoints](#service-endpoints) · [Join](#connect-and-join) · [Directory](#room-directory) · [Invitations and Hybrid](#invitations-and-local-drivers) |
| Setup | [Commands](#manage-the-room) · [Presets](#room-presets) · [Style](#vehicle-style) · [Championships](#bots-voting-and-championships) · [Workshop](#workshop-circuits) |
| Multiplayer | [Crews](#share-the-controls) · [Blind and Relay](#blind-crews-and-handoffs) · [Events](#events) · [Practice](#practice-while-waiting) · [Voice](#proximity-voice) |
| Simulation | [Frames](#drive-and-read-snapshots) · [Modifiers](#race-modifiers) · [Tuning and damage](#vehicle-setup-and-damage) · [Prediction](#motion-contacts-and-prediction) |
| Finishing | [Results](#checkpoints-and-results) · [Crash Court](#crash-court) · [Replays](#recording-a-race) · [Rematch and reconnect](#reconnect-or-leave) |
| New in v8 | [Room chat](#room-chat) · [Series](#playlists-and-knockouts) · [Crew challenges](#crew-challenges) · [Race Director](#race-director-and-predictions) · [Social API](#social-api) |
| Operations | [Cloud](#optional-save-sync-and-clubs) · [Limits](#errors-and-connection-limits) · [Diagnostics](#connection-quality) · [Telemetry](#service-telemetry) · [Checks](#check-protocol-changes) |

## Service endpoints

| Request | Purpose |
| --- | --- |
| `GET /ws` | Upgrade to WebSocket for rooms, driving and optional voice. |
| `GET /healthz` | Liveness. Returns HTTP 200 with `ok`. |
| `GET /readyz` | Admission status. Returns HTTP 200 with `ready`, or 503 with `draining` during shutdown. |
| `POST /api/sync` | [Optional save sync and clubs](#optional-save-sync-and-clubs). Independent of racing and disabled by default. |
| `POST /api/social` | [Friends, clubs and the community catalog](#social-api). Temporary unless `CLOUD_DIR` is set. |

See [deployment](deployment.md) for the reverse proxy, origin checks,
limits and endpoint configuration. The server keeps active rooms in memory.

## Connect and join

Use `GET /ws` with a WebSocket upgrade. The web client follows the page
host and port, using WSS for HTTPS. Native clients resolve `--server-url=`,
`SLIMMY_SERVER_URL`, the preferred endpoint, then
`slimmy/network/server_url` in that order. Public builds use WSS.
The [resolver](../client/network/server_endpoint.gd) permits the local
server at `ws://127.0.0.1:8787/ws`. Debug builds can also use WS on a LAN.
Keep credentials, queries and fragments out of endpoint URLs.

Send **one UTF-8 JSON object per text message**, including the integer `v`
and string `type`. The server rejects unknown fields, extra JSON values and
unsupported versions. Binary messages are reserved for [proximity voice](#proximity-voice)
after joining. Send the first message within 10 seconds of the upgrade.
Start with `create`, `join`, `resume` or a one-time [directory query](#room-directory).
Each line below is a separate example.

```jsonl
{"v":8,"type":"create","name":"Lime","car":"grt","paint":0,"style":0}
{"v":8,"type":"join","name":"Boba","code":"ABCD23","car":"bison","paint":4,"watch":true}
{"v":8,"type":"resume","token":"<private-token>"}
```

- `name` is 1–16 printable Unicode code points after trimming. Names can repeat.
- `code` is a six-character invite drawn from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`.
  The server trims whitespace and converts the code to uppercase.
- `car` and `paint` are optional on `create` and `join`. Defaults are `grt`
  and the chosen car's paint. Paint indices range from 0 to 8.
- Optional `style` is an unsigned [53-bit cosmetic selection](#vehicle-style).
  The default is 0.
- A driver can share an optional [license card](#driver-cards) on `create`
  or `join`. Omit the card to keep those statistics private.
- A lobby `join` always gets a racing seat. On an active grid or results
  screen, `watch:true` joins as a spectator if a new seat is available.
  The game's Join button sends this flag automatically. Without that opt-in
  the server returns `race_active`. A fresh join never recovers a reserved
  seat. Only `resume` with the original private token can do that.
- A successful create, join or resume returns a private `welcome`, then a `room` snapshot.
  An ongoing race also sends a `race` snapshot. Wait for the room before
  enabling actions. Treat the opaque token as a bearer credential. Keep it
  in memory and out of logs, URLs, invite links and save files.

```json
{"v":8,"type":"welcome","id":1,"token":"<private-token>"}
```

### Room directory

Before joining, a socket may send `{"v":8,"type":"rooms"}` once. This
query leaves all seats available. After the reply, close the socket or send an ordinary
opening command. Use a fresh socket for a new query. The directory is a
snapshot from this server, so a subsequent join can still fail.

```json
{"v":8,"type":"rooms","region":"Jakarta","rooms":[{"code":"ABCD23","track":"tide","mode":"classic","laps":3,"occupied":2,"capacity":10,"adaptive":true,"bots":0,"level":1,"rounds":1,"mods":0,"swap":false}]}
```

`region` is the optional `SERVER_REGION` label of up to 24 printable ASCII
characters. Missing `rooms` means an empty list. The server returns up to
32 entries in unspecified order. Each is a listed lobby with an online host
and at least one free seat. `occupied` includes reservations. Each row
includes the room options, with `event` omitted for a standard race.
Workshop tracks use the placeholder `workshop`. The directory omits player
identities, cards and the course code. A public listing exposes the invite
code to anyone able to query this server.

The [room browser](../client/ui/room_browser.gd) closes this temporary
socket after reading a valid reply. It allows eight seconds for the full
request. The displayed round trip measures the query after the handshake.
[Per-seat ping](#connection-quality) becomes available after joining.

### Invitations and local drivers

The [invite helper](../client/network/social.gd) can share a six-character
code or an HTTPS link such as `https://play.example.org/#join=ABCD23` for a
WSS endpoint at the origin’s `/ws` path. The Web game must be served at the
site root. Prefixed paths produce a code-only QR. Web clients read the fragment once and
validate the code. The fragment carries no seat token. The QR code contains
the same link or just the invite code if the server URL is unsuitable or
the link would exceed 106 UTF-8 bytes.

[Hybrid play](../client/network/local_party.gd) uses the same protocol.
Two to four people on one desktop occupy separate Classic seats. Each
guest sends `join` on a separate socket and keeps a separate seat ID,
token, input sequence, latency sample and reconnect state. Guests count
toward ordinary room and connection limits. If a guest becomes host, the
client sends host commands on that elected socket. The primary session
coordinates Ready after loading. Mobile, spectators, shared cars and Hide
and Seek cannot add local guests. Changing to an incompatible setup releases
the guest seats.

## Manage the room

A `room` message replaces the entire roster and settings. Missing arrays
such as `grid`, `watchers`, `schedule`, `links`, `standings` and `played`
default to empty. Default `level` to 1, `style` to 0, `listed` to false
and `event` and `vote` to empty strings. This example shows two players
ready in Classic. Each `id` identifies a human seat and its `team` identifies
the car, even in a team-scoring event. Seat IDs range from 1 to 20 and
may have gaps.

```json
{
  "v":8, "type":"room", "code":"ABCD23", "capacity":10, "host":1,
  "track":"tide", "laps":3, "phase":"lobby",
  "mode":"classic", "adaptive":true, "revision":0,
  "bots":0, "level":1, "rounds":1, "round":1, "mods":0, "swap":false, "start_rules":{},
  "players":[
    {"id":1,"team":1,"controls":63,"name":"Lime","ready":true,"online":true,"car":"grt","paint":0,"style":0},
    {"id":2,"team":2,"controls":63,"name":"Boba","ready":true,"online":true,"car":"bison","paint":4,"style":0}
  ]
}
```

The creator is the first host. If the host disconnects or leaves, the lowest
online racer ID becomes host. If only spectators remain online the lowest
online spectator ID takes over. A returning driver keeps their original ID and
the new host keeps control. Rooms start with `tide` and three laps.

`capacity` counts seats available in the current mode. Classic allows 10
players. All four shared modes allow 20. The configured `ROOM_CAPACITY` can lower
either limit. A disconnected player's reservation still counts. Switching
from shared cars to Classic with more than ten occupied seats returns
`too_many_players` and leaves the room unchanged. With ten or fewer, seat
IDs survive the switch. A player with ID 20 can race in Classic alongside
nine others. Roster order follows ascending captain ID, then bot ID.
This also sets the default [starting positions](#starting-grid-and-timers).

`players` holds the human grid, including retired drivers until rematch.
Optional `watchers` holds spectators who reserved previously unused seats.
Each entry has the same shape as a player with `team = id`, `controls = 63`
and `ready = false`. Spectators do not control a car, vote mid-race or
participate in scoring. They enter the lobby on rematch and can race next.
The combined number of human seats, including retired seats on the current
grid and reservations, must fit `capacity`.

A minimal race needs two ready seats or one ready seat and a bot. After
configuring the room, wait for the latest snapshot and warm the circuit
and car meshes before sending `ready:true`. Every human, including the host,
confirms the same `track`, `laps` and `revision`. The host then sends `start`.
The following examples are independent commands.

| Command sent by a client | When and what changes |
| --- | --- |
| `{"v":8,"type":"car","car":"sprint","paint":1,"style":12}` | Changing car, paint or style in the lobby clears that driver's ready flag. Omit paint for the model default. Omit style to keep the current style. |
| `{"v":8,"type":"settings","track":"grove","laps":2}` | The host chooses a built-in circuit or Workshop code and 1–5 laps in the lobby. A change clears everyone's ready flag. |
| `{"v":8,"type":"rules","mode":"pairs","adaptive":true,"revision":0}` | The host sets the car sharing mode and adaptive racing together in the lobby. |
| `{"v":8,"type":"options","bots":3,"level":1,"rounds":3,"event":"teams","mods":5,"swap":false,"revision":0}` | The host sets grid fill, difficulty, championship, event, modifiers, damage and Hot Swap. Omitting `level` keeps the difficulty. Omitting `event` selects a standard circuit race. |
| `{"v":8,"type":"roll","revision":0}` | The host rolls a different set of two to four compatible modifiers, preserving the event and damage level. |
| `{"v":8,"type":"listing","listed":true}` | The host opts the lobby into the public directory. Send `false` to withdraw. This choice survives rematches without affecting readiness or revision. |
| `preset` | The host applies a [complete setup](#room-presets) in one revision-checked action. |
| `{"v":8,"type":"vote","track":"random"}` | A player sets their ballot to a built-in circuit ID or `random`. Use an empty string to withdraw. |
| `{"v":8,"type":"tally","revision":0}` | The host applies the winning ballot and clears the votes. |
| `{"v":8,"type":"restart","revision":0}` | In the lobby, the host resets the current championship and ballots. |
| `{"v":8,"type":"ready","ready":false,"track":"tide","laps":3,"revision":0}` | Announce loading by including all three current settings. This seat stays unready and appears as `loading:true` in the lobby. Omission of `loading` means false. |
| `{"v":8,"type":"ready","ready":true,"track":"tide","laps":3,"revision":0}` | Everyone, including the host, acknowledges the exact circuit, lap count and revision on screen. Send `ready:false` without settings to cancel loading or withdraw. |
| `{"v":8,"type":"start"}` | The host starts when everyone on the grid is online and ready. Require at least two humans or a human and a bot, plus the [event and mode requirements](#events). |
| `{"v":8,"type":"practice"}` | Enter free drive in the lobby with an independent car. This clears your ready flag. |
| `{"v":8,"type":"pit"}` | Exit free drive and keep the same lobby seat. |
| `{"v":8,"type":"voice","channel":2,"mutes":2}` | Enable hold to talk and mute seat 2. Send `channel` 0 to turn voice off. |
| `{"v":8,"type":"wave"}` | The server broadcasts `{"v":8,"type":"wave","id":1}` to the room, including the sender. |
| `{"v":8,"type":"horn"}` | During countdown or racing, an unfinished driver can honk once per 60 simulation ticks. The server broadcasts `{"v":8,"type":"horn","id":1}` only to that room. |
| `{"v":8,"type":"call","cue":"left"}` | During countdown or racing, an unfinished shared car can exchange `left`, `right`, `go` or `brake`. Only its connected crew, including the sender, receive `{"v":8,"type":"call","id":1,"cue":"left"}`. Each sender has a 60-tick cooldown separate from the horn. |
| `{"v":8,"type":"react","cue":"nice"}` | During countdown or racing, a racing seat can broadcast `laugh`, `sorry`, `nice` or `foul` once every two seconds. The room receives `react` with the sender's `id` and `cue`. |
| `{"v":8,"type":"reset"}` | Only the seat with Recover can request a return to the last validated checkpoint. The clock keeps running. |
| `{"v":8,"type":"judge","cue":"neither"}` | Vote on the [Crash Court](#crash-court) incident during results. |
| `{"v":8,"type":"ping","seq":71}` | Only the sender receives `{"v":8,"type":"pong","seq":71}`. Lobby replies may include `links`. Use a separate sequence from driving input. |
| `{"v":8,"type":"rematch"}` | In results, the host returns everyone to the same lobby, advances the championship if active, increments `revision` and clears all ready flags. |
| `{"v":8,"type":"leave"}` | At any time after joining, release the seat, invalidate the token and close normally. |

Use the IDs in [cars.json](../server/data/cars.json) and
[tracks.json](../server/data/tracks.json). Godot loads these and the matching
[reverse routes](../server/data/reverse.json). Go embeds them at build time.
Rebuild both when changing the catalog.

### Room chat

```json
{"v":8,"type":"chat","text":"One more race?"}
{"v":8,"type":"quiet","target":2,"quiet":true}
```

Lobby seats can send a trimmed message of 1–140 printable characters at
most once per 850 ms. The server broadcasts `chat` with the sender’s `id`
and `text` to this room. There is no server history. The client keeps up to
50 messages in memory. The host can set another seat’s `quiet` flag until
it is cleared or the seat is released. Silence, a rapid repeat or pasted
private keys produce `notice` with `chat_rejected`. A personal mute also
hides reactions and voice locally. Chat is unavailable while racing or
driving in the paddock.

### Room presets

Godot stores four room slots in `user://room_presets.json` and up to 24
[named race presets](presets.md) in the local profile. The ten starter
recipes ship with the client. All use the same host command and the room's
current revision. The client sends only race settings. Names, stars, server
addresses, invitations, listing consent and seat data stay out of the packet.

```json
{"v":8,"type":"preset","revision":4,"track":"grove","laps":2,"mode":"pairs","adaptive":true,"bots":2,"level":1,"rounds":3,"event":"relay","mods":0,"swap":false,"schedule":["grove","tide","mesa"]}
```

Send all fields shown except `event`, which defaults to Circuit. The
schedule must be an array. Use `[]` for no plan, otherwise `track` must
equal the first built-in stop. The server validates the complete setup
before applying it. Success rebuilds crews if the mode changes, resets
the cup and ballots, increments `revision` and clears all readiness.
The host and listing choice remain unchanged. Mixed cups also carry
`playlist`, with one event per scheduled round and the opening event in
`event`. Send `knockout: true` for an eligible knockout cup.

The client handles race share codes locally. A code contains `SR1.`, a
Base64URL body without padding, a dot and the first eight lowercase hex
digits of SHA-256 over that encoded body. The body is UTF-8 JSON with a
`name` of up to 24 characters and an `options` object using the setup
fields above without `v`, `type` or `revision`. A custom `track` includes
the Workshop layout. The entire code is limited to 1,536 characters.
The checksum detects copying mistakes. The [client validator](../client/game/race_presets.gd)
still checks every field before showing the preview. Importing a code
never sends a command to the room.

### Starting grid and timers

Protocol 8 servers supporting this extension include `start_rules` in every
`room` and directory entry, even when empty. Send it only to a server that
advertises it. Omitting it in `options` preserves the room's settings.
Omitting it in `preset` restores defaults. An explicit object replaces the
entire set, so `{}` clears it. The object also travels in `SR1` race options.

```json
{"v":8,"type":"options","revision":4,"bots":2,"rounds":3,"mods":32,"swap":false,"start_rules":{"order":"custom","slots":"201","limit":120,"grace":15,"interval":20,"countdown":5}}
```

All fields are optional. Timer values are whole seconds. Zero or omission
selects the default. Unknown fields and invalid values reject the command.

| Field | Values and effect |
| --- | --- |
| `order` | `""` uses roster order. `humans_last` moves human cars behind bots. `random` draws once per race. `reverse` reverses the previous GP results, including DNFs, and appends newcomers in roster order. Round one uses roster order. |
| `slots` | Required for `order:"custom"`; empty or absent otherwise. A string of 2–10 digits containing every index from zero through length minus one exactly once. `"201"` puts the third car on pole, then the first and second. Skip unavailable indices and append extra roster entries in order. |
| `limit` | 30–1800 for the whole race, replacing 360 seconds per lap outside timed events. |
| `duration` | 30–1800 instead of the event deadline for `arena`, `seek`, `infection`, `tandem`, `crown` and `bounty`. The `seek` clock includes the initial 20 seconds. |
| `grace` | 5–120 after the first finish, or −1 to keep the full deadline. The default online cap is 30. The cap never extends the deadline. `chained` waits for a complete chain. `boss` and `journey` always retain their full clocks. |
| `interval` | 5–120 between Sudden Death eliminations. Defaults to 30. |
| `countdown` | 1, 3 or 5 seconds of visible lights. Defaults to 3. The [server phase clock](#drive-and-read-snapshots) stays fixed. |

The server assigns one position per car at the start. Read `place` and the
car pose from the first snapshot. Preserve roster order for input ownership,
event roles, teams, pairings and model rotation. Only physical placement
and Wrong Way direction follow the new positions. A mixed cup uses the
applicable clock for each leg. When applying a setup the client drops timers
unused by every leg. Paddock practice ignores `start_rules`.

### Vehicle style

`style` ranges from 0 to 9007199254740991. Preserve integer precision
through JSON and use arithmetic or wide integers when extracting fields.
JavaScript's ordinary bitwise operators truncate to 32 bits. In
[driver_style.gd](../client/game/driver_style.gd), bit 0 is least significant.

| Bits, inclusive | Selection |
| --- | --- |
| 0–2, 3–4, 5–6 | Hat, face, glasses |
| 7–9, 10–11, 12–18 | Livery, decal, number 0–99 |
| 19–21, 22–24 | Smoke and skid colors |
| 25–30 | Horn. With bit 52 clear, zero follows the model, 1–24 select the corresponding `HORNS` entry and 32–47 select entries 25–40 by subtracting 7. |
| 31–32, 33–34, 35–36 | Kit, wing, rims |
| 37–41, 42–46 | Plate initials. Zero is blank, 1–26 are A–Z. A nonblank prefix also shows the two-digit race number. |
| 47–49, 50–51 | Decal X and Y. X codes 5–7 map to −3…−1, Y code 3 maps to −1. Other codes are the offset. |
| 52 | Second horn bank. When set, values 0–19 in bits 25–30 select entries 41–60 by adding 41. |

Reserved numbers, horns and initials render as stock. A captain's style
applies to the shared vehicle. These selections do not alter physics.

### Driver cards

A `card` shares five integers with everyone in the room, including spectators.
It can appear on a human entry in `players` or `watchers`. These are local,
self-reported statistics. The server uses its own results for standings.

```json
{"v":8,"type":"car","car":"grt","paint":0,"card":{"title":3,"color":1,"races":68,"wins":12,"rams":206}}
```

Use `title` 0–7, `color` 0–4, `races` and `rams` 0–9999999 and `wins` from
zero through `races`. Missing fields in a submitted card default to zero.
The server sends all five fields when a card is present. An invalid card
fails decoding with `invalid_message`.

Each `car` command replaces the card. Omitting `card` or sending `null`
removes it. To change just the card, send the current model and paint and
keep the current style. This preserves readiness and revision.

### Connection quality

The server measures each socket with a WebSocket ping 200 ms after opening,
then two seconds after each successful pong. In the lobby, `room` and `pong`
can carry `links`. Each entry has a unique human seat ID and the latest
round-trip time in whole milliseconds, from 0 to 9999. A new connection
starts without a sample. Offline seats and samples at least five seconds
old are omitted. A missing seat means unknown latency.

```json
{"v":8,"type":"pong","seq":71,"links":[{"id":1,"ms":37},{"id":2,"ms":62}]}
```

The separate application `ping` accepts `seq` from 1 to 2147483647. The
Godot client sends one every two seconds, waits up to four seconds and
measures its own round trip from the matching `pong`. Replace the whole
latency table on each `room` or matching `pong`, treating absent `links`
as an empty array. Practice uses the lobby table. Once the starting grid
forms, the server omits `links` until rematch.

The online HUD also computes local diagnostics without sending a new
message. Age is wall time since the last distinct snapshot, and jitter
is the smoothed absolute difference between the arrival interval and
the interval implied by the server ticks. Give each new observation
15% weight. Queue counts pending 60 Hz prediction ticks. Correction
measures remaining local position error in meters.

**Gaps** is the percentage of nominal 20 Hz snapshots missing from the
last 100 scheduled updates, about five seconds. Count multiples of three
in the tick stream. Extra snapshots between scheduled updates cannot
fill a gap. Repeated snapshots at the same tick do not refresh age.
Phase changes and reconnects reset the sample window. A dash means
there is no estimate yet. This measures skipped states at the game,
including [queue coalescing](#errors-and-connection-limits). It cannot
measure TCP packet loss. See [snapshot_window.gd](../client/network/snapshot_window.gd).

### Bots, voting and championships

`bots` is the requested count from 0 to 9. The server fills only the grid
spaces left after forming human teams, up to ten cars total. The optional
`grid` array is the actual bot roster available in setup and throughout
the race. Its entries have `id` (21–29), `name`, `car`, `paint` and `style`.
Bots occupy no human seat, send no commands and have no entry in `acks`.
For example, four people in Pairs with `bots = 9` get two human cars and
eight bots. Switching to Classic in setup produces four human cars and
six bots. The requested value remains nine. After the grid forms, a
disconnect, rejoin or spectator arrival cannot add, replace or remove a
bot. The server recalculates the available bot slots on rematch.
The [server pilot](../server/pilot.go) uses normal controls, car physics
and checkpoint rules. The three `level` values are Chill (0), Quick (1,
the default) and Wild (2). Wild can steer toward passing rivals for contact.
Independently, both simulations assign cornering caution and passing
behavior by bot order. One rival is midfield, two are pro and rookie,
and larger grids mix the three. The extra lift into bends fades by the
square of the lap number. Neither engine stats nor seat permissions change.
Course checks and disconnect stand-ins retain the neutral pilot.

A lobby ballot appears as the optional `vote` field on the seat. Only
online players' ballots count. Voting does not change readiness. A tally
resolves ties uniformly among the most popular choices. If `random` wins,
the server draws uniformly from circuits yet to be played in this series,
falling back to the full catalog if necessary. Changing the selected
circuit, tallying, restarting or starting the race clears ballots.
Rejected starts leave them intact. On a shared desktop the ballot's
player selector switches between local seats in device order. Each
socket submits its own vote. A reconnecting guest cannot vote until
they have rejoined the same lobby.

`rounds = 1` means a single race. Values 3, 5 and 10 start a championship.
`round` is one-based. On results, the server appends the completed circuit
ID to `played` and publishes `standings` entries with `id`, `name`, `points`
and `wins`. Both arrays are omitted while empty. Scoring occurs once per
round of a championship. Each member of a crew receives the car's full
score. From first to tenth, points are 25, 18, 15, 12, 10, 8, 6, 4, 2
and 1. A DNF scores zero.
Tables sort by points, then wins, then lower ID. Bot IDs retain their
standings between rounds even if fewer bots fit the next grid.

In Team Racing championships, `team_scores` is an additional two-element
array ordered Mint, Cherry. Add each finishing car's points **once** to
its squad total regardless of crew size. Personal standings still include
each seat. Squad totals belong to the series, even when members change.

The host can plan a Grand Prix by adding `schedule` to `options`.

```json
{"v":8,"type":"options","bots":3,"rounds":3,"mods":0,"swap":false,"schedule":["grove","tide","mesa"],"revision":0}
```

A nonempty schedule must list exactly one built-in circuit ID per round of
a multi-round championship. Repeats are allowed. The server returns
`invalid_options` for a bad round count or length and `invalid_track` for
an unknown ID. Omitting `schedule` or sending `null` preserves the order
when `rounds` stays the same. Changing the length of the championship
without supplying an order clears the schedule. Send `[]` to clear it
explicitly. Empty schedules are omitted from `room`.

Changing the schedule or round count, switching into or out of Team
Racing, sending `restart` or rematching after the final round resets
scores and history, clears ballots and selects the first scheduled circuit
if present. Other rematches advance to `schedule[round - 1]` for the new round or draw an unplayed circuit.
The host can override the current stop with `settings` or a tally without
changing later stops. It records each completed round in `played`.
A departing player's score expires with their lobby seat, or at rematch
if they left during a race. A later occupant starts with zero.

### Playlists and knockouts

```json
{"v":8,"type":"options","bots":3,"rounds":3,"mods":0,"swap":false,"level":1,"schedule":["tide","pasar","grocery"],"playlist":["","kiri","crown"],"knockout":false,"revision":0}
```

`options` and `preset` accept `playlist`, a sequence of event IDs for 3, 5
or 10 rounds, and `knockout`, a boolean. Send the full playlist to retain
it. Omission or an empty array selects one event for the series. The
active `event` follows the current leg. Each event must accept the same
seat mode and modifiers, with a two-lap minimum for Haunted Lap or Road
Sabotage anywhere in the list. Impossible Journey requires a dedicated
series. Mixed championships award individual points even on team legs.

A Knockout requires Classic cars. Teams and Journey are excluded.
The final two rounds are the semifinal and final. A `bracket` object
holds `semis` in pairing order [seed 1, seed 4, seed 2, seed 3], `final`
with the two finalists and `winner`. Entries are IDs. Zero denotes an
empty slot or pending outcome. A bye advances automatically. Compare
finish places within each duel. Other cars can win a race without
taking the tournament. [See the bracket rules](../server/tournament.go).

### Workshop circuits

The host sends the full track code in `settings.track` or `preset.track`.
Echo the same case-sensitive string in `ready.track`. Use it to resolve
the `room` route and any matching `played` entry. Voting, random draws and planned
schedules only use built-in IDs. The following example is also a
[test fixture](../server/blueprint_test.go).

```json
{"v":8,"type":"settings","track":"SD6030404040404040447220e6122126e30586e581458620f455a0c02","laps":1}
```

A code starts with `SD6` (45–129 characters in total) or `SD8` (67–207).
The rest is lowercase hexadecimal. The [client encoder](../client/game/blueprint.gd) and
[server decoder](../server/blueprint.go) use this layout.

| Bytes | Meaning |
| --- | --- |
| 0 | `theme + 3 × width`, from 0 to 8. Themes 0–2 are `tide`, `grove` and `mesa`. Widths 0–2 give road half-widths of 4.6, 5.5 and 6.4 m. |
| 1–7 | Gate offsets 0–8. Subtract 4 and multiply by 2 m to shift each intermediate ring from its usual position. |
| Starting at 8 for `SD6`, 11 for `SD8` | 4–18 pins of three bytes (`SD6`) or five (`SD8`). For X then Z, subtract 64 and multiply by 4 m. Each coordinate must lie within ±220 m. The third byte holds elevation 6–48 m in the low six bits and a jump choice for the outgoing span in the top two. Values 0, 1 and 2 mean no jump, a four-segment gap and a six-segment gap. |
| Last | Start with 61. For every preceding byte, replace the checksum with `(31 × checksum + byte) mod 256`. |

#### Extended layouts

`SD8` adds these fields. Use `SD6` if all extra fields are zero. The server
rejects duplicate encodings to preserve a single identifier for recordings,
votes and lap records. Bit 0 is the least significant bit.

| Byte | Meaning |
| --- | --- |
| 8 | Terrain 0–3 selects the original terrain, islands, ravines or high peaks. |
| 9–10 | Little-endian weather cycle. Zero follows room settings. Otherwise set bit 15 and pack five three-bit stages starting at bit 0. Stages 0–4 mean clear, rain, snow, fog or wind. Each lasts 900 race ticks including 300 ticks of transition. |
| Fourth byte of each pin | Bits 0–1 select open road, tunnel, bridge or crossroads. Bits 2–4 select no obstacle, train, traffic, boulder, rotor, drawbridge or crumble. Bits 5–7 select no prop, blossoms, checkers, lights, stalls, pinwheels, crystals or balloons. |
| Fifth byte of each pin | Zero without an obstacle. Otherwise bits 0–2 give the cycle in seconds minus three. Bits 3–4 give a phase offset in quarter cycles. Bits 5–6 select middle, early or late placement. Bit 7 must be zero. |

Each pin describes its outgoing span. Allow at most four intersections.
At a level crossing, mark one span as crossroads. For an overpass mark
the upper span as a bridge with at least 14 m of clearance. Each timed
obstacle needs a safe slot in both directions. See
[placement checks](../server/workshop_layout.go) for reserved areas around
the grid, rings, jumps and crossings. A Workshop test lap includes the
authored hazards and forecast even with a single driver.

#### Geometry

The fixed start straight passes through `(0, 12, 56)`, `(0, 12, 0)` and
`(0, 12, -56)` in XYZ meters. Insert the pins after that straight and loop
back to its beginning. Both ends sample the spline at 24 steps per span in
millimeters, then resample eight checkpoint sections. The horizontal route
must be 350–2100 m long. Each paved edge must project forward along
both endpoint tangents with 1 cm added to the half-width for clearance.
The server checks spacing, grades, clearance and jump placement in both
directions before accepting the course. A malformed or undriveable plan
returns `invalid_track`. The compiled tracks stay in
the room. A code contains no executable content, paths or obstacle scripts.

For each jump, the unmodified lip and bank must be within 2 m of one
another in elevation. The finished lip sits **4.696 m above the far bank**
in either direction, giving a minimum-speed launch about a second of flight.
Starting six samples before the lip, use cumulative fractions of
1/15, 3/15, 6/15, 9/15, 12/15 and 15/15 of the total rise. Round each
elevation to the nearest millimeter.
Reject a placement with no climb or any approach segment steeper than 50%.
The hidden guide across the gap stays at bank height. The road before
the ramp and from the landing onward keeps its original elevation.
[Two-way races](#two-way-circuits) derive a different, shared road from
the validated plan.

#### Live editing

`room.sheet` is an optional ephemeral drawing with a positive `revision`,
an `author` seat ID and a complete `track` code. Its revision is independent
of the race setup revision. Editing requires a lobby driver who is out of
Practice and has cleared their Ready flag. The host opens the drawing.

```json
{"v":8,"type":"workshop","cue":"open","revision":0,"track":"SD6030404040404040447220e6122126e30586e581458620f455a0c02"}
```

| Cue | Operation |
| --- | --- |
| `open` | Host sends revision 0 and a starting drawing. A room update announces it. |
| `change` | Any eligible driver sends the latest sheet revision and the replacement drawing. The server checks canonical bytes, accepts unfinished geometry and broadcasts a compact `sheet` message with `cue: "change"` and the new `sheet`. |
| `test` | The host echoes the sheet revision and code. Both directions must compile. The host must clear a planned schedule, and any Practice drivers on a different route must pit. Changing the route clears readiness. A room update precedes a `sheet` event with `cue: "test"`. Each participating client then opts in with `practice`. |
| `close` | The host sends the latest sheet revision without a track. A room update removes the drawing. |

A stale revision returns `sheet` with `cue: "stale"` to the sender and
includes the current drawing if it still exists. A change within 90 ms
of the previous accepted change returns `cue: "busy"`. Keep one edit
in flight. Reconcile changes against the last acknowledged drawing
before retrying. The client keeps a private copy of conflicting edits
and applies independent changes to different pins or options.

Public listings use the optional Friends service. Before `publish`
can list a layout, the server drives a complete lap in each direction.
Room drawings are never submitted to that service automatically.

### Share the controls

Every human car has one captain, the seat whose `id` equals `team`.
Its model, paint and style determine the car. Any seat can be captain
regardless of who hosts. The server groups occupied seats in ascending
order and selects the first seat of each group as its initial captain.

| `mode` | Automatic grouping | Driving masks in group order |
| --- | --- | --- |
| `classic` | One car per person | 63 |
| `pairs` | Pairs, with a final trio for an odd roster | 19, 44 or 33, 12, 18 |
| `trios` | Take pairs until the remaining count divides by three | 19, 44 or 33, 12, 18 |
| `guided` | Blind pairs, grouped like `pairs` | Captain 63, navigators 0 |
| `guided3` | Blind trios, grouped like `trios` | Captain 63, navigators 0 |

A lone seat gets 63 in any lobby. The action bits are Gas 1, Brake 2,
Left 4, Right 8, Drift 16 and Recover 32. Horn, crew calls, reactions,
voice and menus are independent of the mask.

After switching the example room to Pairs, the host can make Boba captain and
give them Gas and both turns. Lime now handles Brake, Drift and Recover.

```json
{"v":8,"type":"crew","revision":1,"assignments":[{"id":1,"team":2,"controls":50},{"id":2,"team":2,"controls":13}]}
```

Submit the full roster exactly once per seat. Each captain must be in their
own crew and group sizes must match the mode. In ordinary crews, assign each
action exactly once and split them equally. In guided crews, assign all six
to the captain. The server applies the whole roster or sends `invalid_crew`.

`rules`, `crew`, `options`, `preset`, `roll`, `tally` and `restart`
require the current `revision`, an integer from 0 through 2147483647.
Include it in a loading announcement and a positive `ready` too. Only a
positive `ready` can omit it at revision zero. Track and lap changes are checked independently. Changing rules,
options, assignments or shared lobby membership increments `revision` and
clears everyone's readiness. Successful preset, roll, tally and restart
actions do the same. A mode or shared membership change rebuilds the default
crews. A captain changing model, paint or style in a shared lobby increments
the revision and clears that crew's readiness. A change of route, laps or
revision cancels all loading announcements. A client that resumes an
unfinished load may announce it again after verifying those three settings.
A seat in practice, offline or already ready cannot also be loading.

### Blind crews and handoffs

A guided car needs at least two human seats. Its current driver owns all six
actions and sees only a narrow view ahead, with no mirror, rear view or
minimap. Navigators see the course and can give directions by `call` or
voice. They cannot steer, operate the pedals, change gear or recover the car,
even while the driver reconnects. A host can change the captain through
`crew` before the race. Visibility is a Godot presentation rule. Every
participant receives the same simulation frame, including the navigators
and spectators. The server enforces driving authority independently.

In a Blind lobby, a v0.10.1 server sets `blind_driver` to the opening
driver's ID on each captain's row in `room.players`. Only when this field
is present, include `"blind_swap":true` on a positive `ready` to confirm
support. Omit it for loading and withdrawal. If any member of a car uses
an older client, the server omits `blind_driver` for that car during the
race and its captain keeps the wheel. Other cars can still rotate.

For cars with handoffs, read the active seat from the captain's
`blind_driver`. The car ID, `team`, `controls` and per-seat input sequences
stay stable across handoffs. The captain starts, followed by the other
members in ascending seat ID order, then back to the captain. Each valid
checkpoint, including the line starting another lap, advances to the next
connected teammate. The starting grid, a missed ring, a recovery and the
final finish do not count. Events without rings keep their opening roles.
The server clears held input and tuning and sends a `room` update followed
by a `race` frame immediately. Discard old predicted controls and switch
the blindfold, camera permissions, HUD and inputs together.

For example, start from the two-player Classic room above. Wait for the
new room revision after each command. These commands select Blind pairs,
then give Boba the wheel while Lime navigates.

```jsonl
{"v":8,"type":"rules","mode":"guided","adaptive":true,"revision":0}
{"v":8,"type":"crew","revision":1,"assignments":[{"id":1,"team":2,"controls":0},{"id":2,"team":2,"controls":63}]}
```

The older `Blind Driver` modifier works only with `pairs` and `trios`.
It hides the view of the active Left owner unless that seat has all six
actions. The split stays in effect. Choosing Classic or a guided mode by
`rules` clears that modifier, Hot Swap and any Relay event.
Selecting ordinary Pairs or Trios clears No Brakes to preserve the brake
and drift teammate's controls. Relay, Classic and guided crews have a
single driver at the wheel and can still use No Brakes.

While a connection is down, stop sending input and keep the last confirmed
blindfold. An empty input mask during a reconnect must never reveal the
road, minimap, mirror or driver labels. Replace the last assignment on the
next authoritative room snapshot.

During Broken Telephone, the driver and end navigator cannot exchange
calls, voice, horns or reactions directly. The messenger can hear both
seats. The link remains closed during a messenger's absence.
Nearby rival cars can still hear voice and everyone outside that car
receives its horns and public reactions. Finishing closes the outgoing
race channel. The server ignores waves from the start of the intro
until everyone returns to the lobby.

With `swap = true`, a Pairs or Trios car crossing a lap boundary schedules
a switch 180 ticks later. Its temporary `swap_tick` is the absolute simulation tick
for the handoff. Display a warning before that tick. Each member then takes
the next member's mask in ascending seat order, wrapping at the end. The
server clears held inputs, reapplies disconnect rules and sends a fresh
room snapshot with updated `controls`. Send fresh inputs for the new role.
The original assignments return for rematch. With Hot Swap or Blind Driver,
the host can set up a lobby alone but needs a second human to start.

In `relay`, `room.players[].controls` still describes the normal split.
Use the car's `job` in the latest frame to find the **only** seat with
all six actions. The captain drives first, followed by the other members
in ascending seat ID order. The scheduled leg index is
`floor(cleared_gates / 2) mod crew_size`, excluding the initial start.
The server checks the holder at each crossing and roster update, skipping
offline seats in cyclic order. A change clears held controls and tuning.
`job = 0` means no human holds the baton. Bots drive their own cars.

### Crew challenges

Choose at most one of the four role modifiers below. They are exclusive
with Hot Swap and the older Blind Driver rule. The room keeps the original
seat masks for the next race. Use each race frame’s active assignments
when deciding which buttons to enable. The server discards held input
when changing ownership.

- **Trust Fall** on Pairs or Trios announces a `swap_tick` 180 ticks
  ahead. Every 900 racing ticks the server redistributes all six actions
  equally. If any seat would repeat its previous assignment, rotate the
  previous masks instead.
- **Broken Telephone** needs full Blind trios. The seat after the current
  driver in the rotation is the messenger. The third is the navigator.
  Within this car, navigator and driver must pass voice and calls through
  the messenger. Horns and reactions follow the same restriction. Losing
  the messenger leaves that link broken.
- **Remote Mechanic** needs Pairs or Trios with Arcade or Hardcore damage.
  Helpers send `call` with `cue` of `left` or `right` for gear down or up,
  `go` for cooling or `brake` for repair. The car’s `cool` and `service`
  counters give remaining ticks out of 480 and 1,200. Helpers share
  cooldowns.
- **Backseat Camera** uses the same helper seats. Calls left, right,
  brake and go set `view` to 1, −1, 2 and 0. A non-front view lasts at
  most 240 ticks. In either helper mode, a connected teammate takes the
  driving mask when the captain drops.

[Server assignments and radio](../server/crew_challenges.go) ·
[Multiplayer tests](../tests/control_room.gd)

### Events

The [server](../server/events.go) and [Godot](../client/driving/events.gd)
use the same string IDs. Select one `event` per room. The empty string is
a normal circuit. Circuit, Delivery Disaster, Relay Race, The Floor Is Lava,
Kiri Bang!, Haunted Lap, Road Sabotage, Double Trouble, Boss Race and
Impossible Journey allow a single **car**. The other events need at least
two cars after grouping, including bots. Guided modes, Relay and Double
Trouble require at least two **humans**, even with bots. On an
otherwise eligible one-car grid, [rival modifiers](#race-modifiers) may
still require another vehicle.

Use `job`, `meter`, `until` and `opposite` from each car in the current
snapshot. Their defaults are 0, 0, 0 and false. Except for the pedal
reading in Double Trouble, `until` is an absolute 60 Hz simulation tick.
Timers and scores are authoritative. A hard contact
here means a collision that increments the car's `contacts` counter.
Event deadlines below are defaults; [custom timers](#starting-grid-and-timers)
can replace them. First car and adjacent cars refer to roster order.

| `event` | Roles, scoring and end condition |
| --- | --- |
| `""` | Circuit. The first car through the last ring wins. |
| `wrong_way` | Wrong Way. Even one-based grid positions start in the opposing direction with `opposite:true`. Each car follows its own ordered rings on the same road. |
| `potato` | Hot Potato. The first car starts with `job = 1` and an 18-second fuse. A hard hit transfers the job and its unchanged `until`. Transfers share a 90-tick cooldown. Expiry eliminates the holder if several active cars remain. A missing holder is replaced from active roster order with a fresh fuse. |
| `cops` | Cops & Robbers. Alternating jobs 1 (runner) and 2 (cop). Each cross-role hit gives the runner 30 arrest points with a 60-tick cooldown. After three seconds, nearby cops can also pin a runner moving below 5 m/s. Reaching 100 retires the runner. |
| `arena` | Last Car Standing. Race on a disc of radius 36 m. After six seconds it contracts by 0.0075 m per tick down to 2 m. Crossing the edge eliminates the car. At 90 seconds the remaining car closest to the center wins, with roster order breaking ties. |
| `infection` | Infection. The first car starts infected (`job = 1`). A hard hit on an infected car spreads the role to a survivor. Conversions share a 36-tick cooldown. Survivors can escape by finishing or lasting 120 seconds. |
| `delivery` | Delivery Disaster. Cargo `meter` starts at 100. A hard contact removes 25 with a 45-tick cooldown. A recovery removes 40. At zero, inputs cut out and the load refills at tick `until`. Breaking the load on recovery sets a 90-tick wait. Crossing the final ring empty forces recovery. |
| `tandem` | Tandem Drift. Adjacent cars share a `job`, with a final trio on an odd grid. Two active partners drifting at least 0.1, less than 16 m apart horizontally and within 2 m vertically, each earn `1 + floor((16 − distance) × 0.24)` points per tick. Rank by `meter`, ending at the first finish or 150 seconds. |
| `relay` | Relay Race. [One driver at a time](#blind-crews-and-handoffs) in ordinary Pairs or Trios. Rotate every two gates. |
| `lava` | The Floor Is Lava. Retire cars with `progress` below `(elapsed_seconds − 16) × 1.7 / 360`. Falling back to a checkpoint can put a car behind this front. |
| `seek` | Hide and Seek. A 105 m disc with 30 obstacles. The first car (`job = 1`) waits blind for 20 seconds. A seeker in range then marks a hider's `meter` as 100 and eliminates it. Leaving the area returns the car inside the ring and counts a recovery. Deadline 110 seconds. |
| `teams` | Team Racing. Alternate Mint (`job = 1`) and Cherry (`job = 2`) by roster order. Individual finish order and [team scores](#bots-voting-and-championships) are distinct. |
| `chained` | Chained Together. Roster neighbors share a chain `job`, with a final trio for odd grids. `meter` is tension from 0 to 100. A separation over 44 horizontal meters recalls the group to its earliest cleared ring. The last member sets the group's time. Individual finish order breaks ties. One DNF ends the chain. |
| `kiri` | Kiri Bang! Force the angkot. At 32 km/h or slower, board at rings 1 and 5 and collect fares at 3 and 7. `job` is 1 aboard, 2 missed or 3 paid. Rank finishers by fares in `meter`, then time. |
| `haunted` | Haunted Lap. Two or more laps. Every previous lap plays on a loop and physically collides with the grid. `echoes` on each owner is an optional array of up to four current poses, each `[x, y, z, yaw]`. Sample at 10 Hz and resolve at 60 Hz. |
| `sabotage` | Road Sabotage. Two or more laps. Honk before the last lap to choose a side at the next numbered ring. The lap line reveals `job` (1–7) and `meter` (1 left, 2 right). A car within 1.78 m and 1.5 m vertically triggers a lateral spring, disarmed for 180 ticks. |
| `double` | Double Trouble. Exact Pairs. The captain steers the front, selects gears and recovers. The partner steers the rear and controls Drift. Both have pedals. Braking wins simultaneous inputs. Rear steering is `(job − 10) / 10`. Rear and front pedals are `(meter − 100) / 100` and `(until − 100) / 100`. Missing values decode as zero before applying offsets. A surviving seat takes all controls. |
| `crown` | King of the Hill. Catch the crown or steal it by contact. `job = 1` owns it. Above 3 m/s earn one `meter` tick per simulation tick. Three stationary seconds pass it to the leader. Transfers have a 75-tick cooldown. Highest meter at 90 seconds or the first finish wins. |
| `convoy` | Truck Convoy. Car one drives the truck (`job = 1`). Raiders (2) alternate with escorts (3). Raider hits remove 12–22 points from cargo `meter`, with a 75-tick cooldown. Nearby escorts repair the moving truck. The truck and escorts win on delivery. Raiders win at zero cargo, timeout or truck DNF. |
| `bounty` | Bounty Hunter. Knock a privately assigned car off the road within 240 ticks of hard contact. Each successful claim increments `meter` and assigns the next eligible car. Highest meter at 90 seconds or the first finish wins. |
| `boss` | Boss Race. All racers must finish. `job` tracks shared lives. The threat front in laps is `(meter − 50000) / 100000`, with 16 seconds of head start, 155 seconds per lap and 180 ticks of pause per ring divided by grid size. Each catch costs one life and sets the threat back 14 seconds. |
| `journey` | Impossible Journey. A full 3, 5 or 10 stage championship with Arcade or Hardcore damage. `job` is the 1-based stage, `meter` the stage count. Carry heat, temperature, tire wear, alignment, flat and lost wheels across stages. Reset when the championship ends. |

Road Sabotage and Bounty Hunter send a private message on room snapshots
and when a mission changes. For example, `{"v":8,"type":"mission","id":5}`
means the left of ring 3 in Road Sabotage, or target car 5 in Bounty Hunter.
An absent or zero `id` clears the selection. The trap encoding is twice the
ring number for the right side and one less for the left. Only the captain
and their co-drivers receive it. Keep missions out of spectator streams,
room listings and [replay files](replays.md). The server picks a trap if
the driver did not honk. See [the race guide](events8.md) for driving tips.

On a shared desktop, each tile reads its own mission from the socket for
that seat. A finished tile may follow a rival but cannot display that
rival’s private objective. Director warnings use the common race clock.

Cops and infected cars loop instead of finishing. For Cops, Infection and
Hide and Seek, pursuers win by catching everyone before a runner escapes.
Surviving runners win if one escapes, no pursuers remain or time expires.
Tag and pin range is 4.6 m horizontally and 2.8 m vertically. In Arena,
Hot Potato or Lava with at least two starting cars the last survivor
wins immediately if nobody has finished yet. A solo Lava driver still
has to finish. Use the server's `place` and `finish_ms` for the final order.

Arena and Hide and Seek replace the circuit with a platform 44 m above
the starting surface. They ignore manual Recover and reject Hot Swap,
Sudden Death, Double Back, Shrinking Road, Musical Cars, Shared Fate,
Invisible Rivals, Low Gravity, Reverse Circuit, Bouncy Suspension, alternate
surfaces, fuel stops and breakaway roads.
Hide and Seek automatically adds Tiny Trouble for the
race without changing the host's lobby selection. Cops, Infection, Hot
Potato, Lava and Tandem reject Sudden Death. Relay rejects Blind Driver
and Hot Swap. Explicit incompatible `options` or `preset` requests receive
`invalid_options`.

## Practice while waiting

Send `practice` while in the lobby. The [server](../server/practice.go)
keeps `room.phase` at `lobby` and sets `practice:true` on participating
seats. An absent flag means false. Entering again has no effect. Up to
ten seats can drive at once, otherwise the sender gets `practice_full`.
Each participant drives their own car with all six actions, even on a
shared team. Use the seat ID for this car. The lobby's `team` and
`controls` still describe the upcoming race.

The first entrant starts a free drive at tick 540 on the selected route.
Reverse Circuit applies. Bots, events, adaptive racing, damage, other
modifiers and Hot Swap stay off. New entrants get 1.25 seconds of protection.
Only participants receive `type:"practice"` snapshots with the
[race frame](#drive-and-read-snapshots) fields and `phase:"racing"`. The server sends one after a room update and
every third simulation tick. Reconcile cars by seat ID as drivers enter
and leave. Lap five wraps back to lap one. `time_ms` wraps every 1800000 ms
and `remaining_ms` stays at 1800000. This session has no deadline, results,
replay recording or championship score.

Send `input`, `reset` and `horn` as in a race. Practice honks reach only
the practicing seats. The server ignores crew calls and returns `wrong_phase`
for `ready` or `car` while practicing. Send `pit` before readying up. A
disconnect, takeover or departure also removes that practice car. A route
or direction change returns everyone to the lobby. The last car leaving
ends the simulation. Starting a race creates a fresh grid and new input
sequences.

## Proximity voice

Voice uses the existing room socket. Each connection starts with channel
0 and an empty mute mask, including after resume. Send `voice` with a
required integer `channel` and optional `mutes` to replace both settings.
Channel 0 turns voice off, 1 listens and 2 permits both listening and
hold to talk. `mutes` defaults to zero and ranges from 0 to 1048575.
Set bit `id - 1` to mute that human seat. Reapply preferences on a new
connection. The server keeps these choices private.

Only channel 2 can send binary messages. Each message is an independent
40 ms mono packet at 8 kHz. The [codec](../client/audio/speech.gd) averages
the two input channels and downsamples to 320 samples.

| Byte | Encoding |
| --- | --- |
| 0 | Send zero. The server replaces this with the authenticated sender's seat ID, 1–20. |
| 1 | Sequence number, incremented modulo 256 for each transmitted packet. |
| 2–321 | One byte per sample `v` in [−1, 1]. Set bit 7 for negative values and the lower seven bits to `round(127 × log(1 + 255 × abs(v)) / log(256))`. |

Decode magnitude `m` as `(256^(m / 127) - 1) / 255` and apply the sign.
The [relay](../server/voice.go) rejects a length other than 322 bytes, a
nonzero sender byte or an unauthorized sender with `invalid_message`.
It forwards packets to other listening seats in the same room only if the
listener has not muted the sender and the two cars are less than 60 m
apart in 3D. Active co-drivers share a position. Both sides must be in
practice or driving unfinished cars during countdown or racing. Speech
that arrives after the sender pits or finishes is discarded.

The [Godot client](../client/audio/proximity.gd) starts microphone capture
on a fresh talk press, stops on release or lost focus, and pans nearby
voices relative to the camera. Listeners can drop stale or duplicate
packets. Speech is never included in race snapshots or saved replays.

## Drive and read snapshots

The phase sequence is `lobby → intro → countdown → racing → results → lobby`.
In a race only the starting grid can drive. The server advances at 60 Hz and
sends a full `race` every third tick during intro, countdown and racing, normally
20 Hz. Phase and roster changes send an immediate `room` followed by the
current `race` if one exists. Multiple snapshots can have the same tick.

The six-second `intro` starts at tick 0 with `time_ms = -9000`. Clients use this
clock for the unskippable multiplayer flyover, including after reconnecting.
Driving inputs, resets and horns are ignored throughout the intro. At tick 360
the server starts `countdown` with `time_ms = -3000`. It enters `racing` at
tick 540 with `time_ms = 0`. The first movement occurs on tick 541.
Clients with `start_rules.countdown` show the lights starting at
`time_ms = -1000 × countdown` and use the rest of the nine seconds for
the flyover. Keep validating the wire phases against the same server ticks.
Enable the horn, reactions, crew calls and proximity chat only once the
flyover has ended and the server has entered countdown. With five lights
this happens at three seconds to go, and with one light at one second.
Send a fresh set of controls every three ticks while driving, even if unchanged.

```json
{"v":8,"type":"input","seq":23,"throttle":0.95,"steer":-0.32,"handbrake":true,"tune":0}
```

- `seq` is a strictly increasing integer from 1 through 2147483647 per seat.
  The twenty entries in `acks` echo the last accepted sequence at index
  `id - 1`, initially 0. The car's `seq` echoes the captain's entry or 0 for
  a bot. The server ignores older and duplicate input.
  Resume clears that driver's server-side sequence and controls.
  A new race starts with fresh sequences for all seats.
- Both axes range from −1 to 1. Positive throttle accelerates forward,
  negative throttle brakes into reverse and positive steering turns right.
  `handbrake` is a boolean.
- Optional `tune` is an integer from 0 to 53. The current Gas owner's
  [vehicle setup](#vehicle-setup-and-damage) applies to the whole car.
  Send zero from everyone else. Missing `tune` means zero on that input.
- The server filters each seat's input by its current action mask before
  merging the crew's controls. Brake wins over Gas and opposing turns cancel.
  Each car reports the merged `throttle`, `steering` and `handbrake` plus the
  five permitted input bits in `held` before conflicts are resolved. Recover
  is a separate command. These values describe requested input before
  modifiers. The smoothed physical steering value is `steer`.
- The server keeps the latest input and clears it after 18 ticks without an
  update (300 ms). It ignores input from spectators and finished crews.
  Countdown inputs can update the held controls but cannot move a car.
- `reset` follows the recovery rules below. Repeated requests within 120 ticks
  of recovery and requests outside `racing` have no effect.
- Play the local horn immediately and ignore the broadcast for your own ID.
  Look up the sender's `team` in a race or their seat ID in practice.
  The server ignores repeated honks during the cooldown, including after
  a reset or reconnect.
  Use the captain's style and model and the car's position and velocity to
  play that car's horn and engine locally. Musical Cars uses the active
  model for the engine and stock horn. Voice is the only sampled audio
  transmitted over the socket.

The first grid snapshot for the example room is shown below. `time_ms` is
the elapsed simulation time relative to the green light. `remaining_ms` counts
down to the start, then to the race deadline, and is zero during results.
Cars are complete states. Reset missing numeric fields to zero and omitted
flags to false, including after a nonzero value. This applies to `swap_tick`,
`dirt`, `draft`, `blast_tick`, [event fields](#events) and
[vehicle state](#vehicle-setup-and-damage). Missing `debris` or `trail`
means no object. Do not carry values over from a previous frame.

```json
{
  "v":8, "type":"race", "phase":"intro", "tick":0,
  "time_ms":-9000, "remaining_ms":9000,
  "acks":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0],
  "cars":[
    {
      "id":1, "seq":0, "x":-2.1, "y":0, "z":5, "vx":0, "vy":0, "vz":0,
      "throttle":0, "steering":0, "handbrake":false, "held":0, "assist":0,
      "pitch":0, "air":0, "fall":0, "offroad":false, "gate":0,
      "yaw":0, "yaw_rate":0, "steer":0, "mass":1.1, "spin":0,
      "stun":0, "protect":0, "crash":0, "drifting":0, "braking":false,
      "hits":0, "drift":0, "lap":1, "checkpoint":0, "progress":0,
      "place":1, "recoveries":0, "finish_ms":0
    },
    {
      "id":2, "seq":0, "x":2.1, "y":0, "z":5, "vx":0, "vy":0, "vz":0,
      "throttle":0, "steering":0, "handbrake":false, "held":0, "assist":0,
      "pitch":0, "air":0, "fall":0, "offroad":false, "gate":0,
      "yaw":0, "yaw_rate":0, "steer":0, "mass":1.4, "spin":0,
      "stun":0, "protect":0, "crash":0, "drifting":0, "braking":false,
      "hits":0, "drift":0, "lap":1, "checkpoint":0, "progress":0,
      "place":2, "recoveries":0, "finish_ms":0
    }
  ]
}
```

### Adaptive racing

There is one entry in `cars` per captain and per bot, in ascending ID order. The
[server](../server/balance.go) evaluates each car once per tick. For each
opponent, subtract this car's verified `progress` from the opponent's progress
in laps. A gap within 0.5% of a lap contributes zero. At 9% the effect reaches
full strength. For a gap `g`, set `x = clamp((abs(g) - 0.005) / 0.085, 0, 1)`
and use `sign(g) × x × (2 - x)`. Average over other connected cars, including
finishers and excluding DNFs. Move `assist` 1/60 of the way to that mean each
tick. A car alone, offline, retired or finished has zero assist.

With adaptive racing enabled, use `assist` directly when positive and half
its value when negative. Multiply top speed, grip and steering by one plus
14%, 18% and 10% of that strength, respectively. Acceleration and mass stay
fixed. With adaptive racing off, `assist` stays at zero. Solo races with rivals
use [the same rules](../client/driving/balance.gd). Time trials use fixed stats.
Arena and Hide and Seek have no course progress. Both suspend catch-up
assists for the event while retaining the room's `adaptive` preference.

### Race modifiers

`mods` combines 40 modifier bits (0–25 and 28–41) with a damage level.
The [server](../server/options.go) and [client](../client/game/rules.gd)
accept a nonnegative integer up to 4397979402239. Use a 64-bit mask. Bits 26 and 27 are mutually exclusive.
Use neither for Cosmetic, add 67108864 for Arcade, or add 134217728 for
Hardcore. A zero mask uses standard handling. Slipstream, dirty tires and
built-in course features work independently of these bits. If Hot Swap,
Musical Cars, Shrinking Road or Double Back is enabled, the server raises a one-lap choice
to two laps. Check the returned `room.laps` before sending `ready`.

Bumper Cars, Sudden Death, Shared Fate, Growing Cars, Explosive Horn,
Musical Cars, Magnet Cars, Repulsion, Invisible Rivals, Slippery Slime
and Loose Cargo or Tow Rescue need at least two **cars**, including bots. A crew may
choose them before rivals join. The server checks the actual grid on
`start`. Both `roll` and the local rule picker skip modifiers missing
a required rival or teammate, and skip Tiny Trouble in Hide and Seek.

| Bit value | Modifier | Effect |
| ---: | --- | --- |
| 1 | Black Ice | Grip multiplier drops from 1 at 9 m/s to 0.18 at 16 m/s. |
| 2 | Low Gravity | Airborne gravity falls from 20 to 11 m/s². The force on road grades stays the same. |
| 4 | Bumper Cars | Triples hard impact impulses and side shove. After impact, cap horizontal speed at 65 m/s. |
| 8 | Tiny Trouble | Scale car size, collision capsules and vertical clearance by 0.62. |
| 16 | Random Garage | Draw shuffled car models without replacement for the grid, using their default paints. Use the actual captain and bot selections sent with the intro. Lobby selections return on rematch. |
| 32 | Sudden Death | Every `60 × interval` ticks after green (default 1,800), eliminate the last active car until a sole survivor wins. A finish across the line stops elimination first. |
| 64 | Reverse Circuit | Use the reverse course with the same ID, opposite grid heading and separately generated ramp approaches. |
| 128 | Unstable Weather | Begin a new weather transition every 900 ticks. |
| 256 | No Brakes | Ignore the handbrake. Ignore opposing throttle when longitudinal speed exceeds 0.25 m/s in either direction. Drivers can still reverse from rest. |
| 512 | Shared Fate | Tether neighboring roster entries in pairs. On an odd grid the last three form a chain. |
| 1024 | Growing Cars | Multiply visual and collision size by `1 + 0.1 × min(hits, 5)`. This stacks with Tiny Trouble. |
| 2048 | Random Steering | Reverse the merged steering axis for 180 ticks in each 1080-tick block. |
| 4096 | Explosive Horn | A honk during racing can push nearby cars once per car every 300 ticks. |
| 8192 | Blind Driver | Only in ordinary Pairs or Trios. The active seat with Left loses its view unless it owns all six actions. |
| 16384 | Musical Cars | On each new lap use the next starting model, wrapping around the grid. Keep the car ID, paint, style, crew and score. |
| 32768 | One Wheel Missing | Remove the last wheel, scale rear lateral grip to 52% and add a small steering pull under power. Repair leaves this rule intact. |
| 65536 | Earthquake | Shake grounded cars for the final 150 ticks of every 1200-tick block. |
| 131072 | Magnet Cars | Attract cars within 18 m. Force falls linearly with distance. |
| 262144 | Repulsion | Push cars apart within 9 m. Combines with Magnet Cars. |
| 524288 | Invisible Rivals | Hide other cars for the last 180 ticks of each 720-tick cycle. The server continues contact checks. |
| 1048576 | Slippery Slime | Deposit a short `trail`. Crossing a rival's streak sets `slime` to 150 ticks. |
| 2097152 | Bouncy Suspension | Rebound on a landing above 4 m/s relative descent. Standard, soft and stiff coefficients are 0.46, 0.36 and 0.56. Maximum rebound is 6 m/s. |
| 4194304 | Shrinking Road | The highest lap reached sets the shared `narrow` stage 0–4. Multiply the usable road half-width by `1 − 0.11 × narrow`. The fall boundary stays fixed. |
| 8388608 | Fog of War | Keep the fog range at 6–32 m, including in clear weather. |
| 16777216 | Loose Cargo | Moving cars can drop cargo as physical `debris` at staggered intervals. |
| 33554432 | Double Back | Reverse heading and horizontal velocity at each intermediate lap boundary. Toggle `opposite` and give at least 0.85 seconds of protection. |
| 268435456 | Flooded Lanes | Water reduces control on wet patches. |
| 536870912 | Mud Bath | Soft soil slows the car and leaves ruts. |
| 1073741824 | Sand Trap | Loose sand adds drag. |
| 2147483648 | Crosswinds | Side force varies with mass and the shared clock. |
| 4294967296 | Breakaway Road | Marked spans crack for three seconds before a 2.5-second gap. |
| 8589934592 | Fuel Stops | Spend 0.016 fuel per tick at full throttle. A 120-tick pit stop restores 100. |
| 17179869184 | Tow Rescue | A horn can tow a stranded car within 14 m on the same level for up to 240 ticks. |
| 34359738368 | Blowouts | 120 ticks of sliding at ≥75% of rated speed can puncture a rear tire. |
| 68719476736 | Night Shift | Headlights, night sky and darkened circuit. |
| 137438953472 | Trust Fall | Redraw equal driving masks every 900 ticks. |
| 274877906944 | Broken Telephone | Blind trios relay directions through the messenger. |
| 549755813888 | Remote Mechanic | Helpers shift gears, cool the engine and repair damage. |
| 1099511627776 | Backseat Camera | Helpers aim the driver’s camera. |
| 2199023255552 | Race Director | A spectator or automatic controller spends points on hazards. |

The authority can additionally set transient effect bits 42–47 internally.
Reject those bits in client commands. Optional car fields `fuel` and
`burst` give tank level and blowout risk, `tow` gives the pulling car’s ID
and `towing` gives ticks remaining on the tether. The towed car honks to
release. A horn that attaches or releases a tow skips the Explosive Horn
pulse. Road Sabotage excludes both modifiers so honks select traps.

Use `k = max(0, tick - 540)` for elapsed ticks since green. The
[interaction rules](../server/chaos.go) keep time in simulation ticks.
No extra events are needed to synchronize these effects. Weather uses
this shared clock on the server and in [Godot](../client/world/weather.gd).
A late joiner can reconstruct the current blend immediately. Presentation
can differ by a few frames of interpolation and by particle quality.

- **Unstable Weather** targets stage `(floor(k / 900) + 1) % 5`. Values
  0–4 mean clear, rain, snow, fog and wind. Over the first 300 ticks of
  each stage, blend from the previous stage using `u² × (3 - 2u)` where
  `u = min(1, (k % 900) / 300)`. The first shower fades in from clear.
  At full strength rain and snow reduce grip to 0.85 and 0.68 respectively
  over the same linear 9–16 m/s speed range as Black Ice. Grip multipliers
  stack. Wind adds grounded XZ acceleration of
  `(1.14 × sin(1.25 × t), 0.84 × cos(0.9 × t))` m/s² for `t = k / 60`,
  scaled by the wind blend and `clamp((speed - 4) / 8, 0, 1)`. Fog affects
  visibility only.
- **Shared Fate** links active, connected cars in the original roster.
  A link pulls beyond 8 m of horizontal slack and fades from 32 to 40 m.
  It disengages during a fall, with vertical separation over 9 m or while
  either car has more than 0.5 seconds of protection.
- **Random Steering** uses block `b = floor(k / 1080)`. Invert steering
  starting at offset `480 + ((71 × b² + 241 × b + 137) % 360)` within the
  block. Every car uses this same clock.
- **Explosive Horn** keeps the usual per-seat sound cooldown. Read
  `blast_tick` as the absolute tick of the last pulse, or zero before the
  first one. The shared cooldown survives recovery, seat changes and
  reconnects. A falling car or one with over 0.5 seconds of protection
  cannot emit a pulse. It affects unprotected, connected, unfinished
  rivals within 14 m horizontally and at most 4 m vertically, excluding
  falls. Force drops with distance and car mass. A pulse can contribute
  to `victims` without awarding a car contact or hit.
- **Musical Cars** uses `(slot + lap - 1) % car_count` in the zero-based
  starting roster, including bots, finishers and disconnected crews. Use
  the models in the intro roster after any Random Garage draw. Each car
  switches on its own lap boundary. Hot Swap changes input ownership on
  its separate timer.
- **Magnet Cars and Repulsion** combine their forces before dividing by
  each car's mass. Reduce the effect below 4 m/s using the slower car.
  Ignore falling cars, vertical separation over 3 m and `protect > 0.5`.
- **Slippery Slime and Loose Cargo** use a single trail and a single
  debris slot per car. Obstacles can affect connected, unfinished rivals.
  This caps the number of obstacles even during long races.

### Race Director and predictions

```json
{"v":8,"type":"direct","cue":"herd"}
{"v":8,"type":"predict","target":2,"stake":25}
```

A `director` on race frames contains `id` (seat or zero for automatic),
`points`, `hazard`, `start`, `end` and `ready`. Times are absolute ticks.
The first eligible connected spectator keeps control while present. The
next eligible watcher takes over the same balance and timer. A race
starts with 50 points, earns one per racing second up to 100 and permits
a first call five seconds after green. A call spends points, warns the
room for 240 ticks, applies the effect from `start` up to but excluding
`end`, then locks calls for 600 ticks. The automatic director waits three
extra seconds. `hazard` is empty and `start` and `end` are zero when idle.

| Cue | Points | Seconds | Effect |
| --- | ---: | ---: | --- |
| `storm` | 25 | 15 | Rain and reduced grip |
| `herd` | 35 | 10 | Two dinosaurs cross each incident span |
| `fridge` | 20 | 8 | Fridges drop on marked targets |
| `float` | 30 | 12 | Lower airborne gravity |
| `traffic` | 30 | 10 | Three vehicles cross the road |
| `bridge` | 40 | 10 | Open the marked deck gaps |
| `night` | 20 | 12 | Blackout |
| `quake` | 55 | 30 | Shared road shake |

Other spectators start with 100 room points. Predict one active car by
ID with 10, 25 or 50 points in the first minute of a race with at least
two cars and no finisher. A player with a pick cannot take the Director
slot. Only that spectator receives `prediction` with a `pick` object
containing `car`, `stake`, remaining `points` and `settled`. On results
a first-place finisher returns double the stake. With no finisher the
stake returns. These points cannot be purchased or transferred. They
have no effect on race scores and expire with the seat.

[Director](../server/director.go) · [Predictions](../server/prediction.go)

### Vehicle setup and damage

The packed input `tune = gear + 6 × countersteer + 18 × suspension` uses
the latest **absolute** selections. Repeated packets cannot shift twice.
Only the effective Gas owner's input determines this value. The next
driving step publishes the applied `tune` on the car.

| Selection | Values |
| --- | --- |
| `gear` | 0 automatic, 1–5 manual. Opposing throttle still brakes into reverse. |
| `countersteer` | 0 standard, 1 off, 2 strong. Independent of adaptive racing's `assist`. |
| `suspension` | 0 standard, 1 soft, 2 stiff. Changes weight transfer and landing rebound. |

The catalog's `layout` is 0 for rear-wheel drive, 1 for front-wheel drive
and 2 for all-wheel drive. Under power, lateral speeds above 8 m/s reduce
grip at the driven axle, up to 12% at 14 m/s. AWD distributes the demand
with up to 3.5% loss at both axles. Braking transfers load to the front
and acceleration to the rear. See [mechanics](mechanics.md) for controls
and [vehicle.go](../server/vehicle.go) for the torque and damage curves.

| Sparse car field | Shape and interpretation |
| --- | --- |
| `tune` | Applied setup, 0–53. |
| `heat`, `temp`, `wear` | Engine heat, tire temperature and tire wear. Each ranges from 0 through 100, rounded to thousandths. Power falls above 85 heat, tire grip falls above 75 temperature, and wear can lead to a puncture. |
| `flat`, `lost` | 0 for intact, 1–2 for front corners, 3–4 for rear corners. Only one field can be nonzero. Hardcore permits a detached wheel. |
| `pull` | Steering bias from −0.18 through 0.18. |
| `roll` | Signed barrel roll angle in radians, magnitude up to 2π. |
| `pit` | Consecutive service ticks, 0–120. This field is separate from the lobby `pit` command. |
| `slime` | Remaining grip penalty in ticks, 0–150. |
| `streak` | Continuous high-slip ticks used for the drift combo. |
| `narrow` | Shared road contraction stage, 0–4. |
| `debris` | `[kind,x,y,z,ticks]`. Kind 1 is crash debris, 2 is cargo. Lifetime 1–360 ticks. A valid hit consumes the object. |
| `trail` | `[x,y,z,dx,dz,ticks]` with unit XZ direction rounded to four decimals. Lifetime 1–108 ticks. |

Cosmetic keeps impact reactions and leaves mechanical damage off.
Arcade and Hardcore enable accumulating damage. Stop at 1.5 m/s or less
on a checkpoint shoulder for 120 grounded ticks to repair. The eligible
area extends 6 m along the road on either side of a ring and from 0.2 m
inside the original pavement edge to the outside of the 2.6 m shoulder.
Service clears heat, temperature, wear, pull, lost or flat wheels, dirt
and slime. Recovery preserves mechanical damage and resets service
progress. Shortcuts and platform events have no checkpoint service pads.

### Ice handling and drift points

The [server](../server/drive.go) and [Godot predictor](../client/driving/drive_model.gd)
advance the same model once per 60 Hz tick. Carry velocity and orientation
separately. A car can face backward while it continues sliding down the road.

- The model smooths `steer` and computes tire slip at front and rear axles
  1.35 m from the center. Ice scales each car's grip to 23% of its catalog
  value. Lifting the throttle cuts forward drag to 10% of the full-power
  value. A steering flick can leave the car sliding for several seconds.
- Countersteer to catch a slide and brake before the corner. Opposing throttle
  applies up to 13 m/s² of braking before drag and increases grip by 25%.
  Powered reverse reaches 12 m/s. A car that spins around at speed can slide
  backwards faster than this.
- On the ground, a rear lock opposes longitudinal motion by up to 4.2 m/s²
  and stops at zero. Powered thrust and its speed limiter retain 45% on
  RWD, 65% on FWD and 55% on AWD. With both brakes applied, a broadside
  slide reduces the longitudinal bite of each. Brake bite drops linearly
  from 100% at 1 m/s of lateral speed to 50% at 8 m/s. No Brakes and
  airborne cars ignore the handbrake.
- Above 4 m/s of horizontal travel, the handbrake scales the remaining front
  grip to 68% and rear grip to 5%. It disables steering assistance so the
  driver can hold a turn through a full rotation. `braking` indicates
  opposing throttle or handbrake use.
- On a valid finish, the authoritative car stops participating in contact.
  The client draws a separate rollout for up to 2.5 seconds, following
  the car for 1.6 seconds before switching views. That extra motion has no
  effect on times, points or replay data.
- `drifting` ranges from 0 to 1. Above 6 m/s of horizontal travel, the model
  measures slip as `atan2(abs(lateral), max(1, abs(longitudinal)))` in radians.
  Intensity rises linearly from zero at 0.11 radians to full at 0.56 radians.
  This scores a broadside slide through a spin. Straight reverse, stunned
  and airborne movement earn no drift points.
- `drift` is the integer part of the accumulated score. Each tick adds
  `drifting × horizontal_speed × 10 × combo / 60`. With `drifting > 0.12`,
  increment `streak`, otherwise clear it. An impact, recovery or airborne
  driving tick also clears the chain. Use
  `combo = 1 + min(4, floor(streak / 90))`. The separate Tandem score
  lives in `meter`.

### Dirt and slipstream

On grass, each grounded driving tick sets `dirt` to 150. On pavement it
falls by one per grounded tick. Returning to the road multiplies grip by
`1 - 0.24 × clamp((speed - 9) / 7, 0, 1) × dirt / 150`. Recovery clears
both `dirt` and `draft`.

A car at 8 m/s or faster can follow another traveling at least 11 m/s.
Both must be connected, unfinished and on pavement, with no more than
0.5 seconds of protection. Their horizontal velocity directions must have
a dot product of at least 0.9 after normalization. The maximum horizontal
and vertical separations are 22 m and 5 m. Measure the gap along the
leader's velocity. The leader must be more than 2 m ahead and lateral
separation must be below `1.35 + 0.045 × gap` meters.

Each tick in this slipstream adds 3 to `draft`, capped at 90. It decays
by one per tick outside the wake and clears when only one car remains
on the grid. Forward throttle on pavement adds up to
`1.65 × throttle × draft / 90` m/s² of thrust while driving forward.

### Motion, contacts and prediction

- `x`, `y` and `z` are meters at the base of the car. `vx`, `vy` and `vz` are
  meters per second. The XZ forward vector is `(-sin(yaw), -cos(yaw))`.
  Positive `yaw` turns left and positive `pitch` raises the nose. Both are
  radians. Driver-controlled rotations use `yaw_rate`. Add `spin` from a
  collision or fall to get the total rotation in radians per second.
- Car contacts use a relative `mass` multiplier and each model's optional
  `capsule` pair of half-length and bumper radius in meters. The default
  `[2.05, 1.05]` gives a 4.1 m by 2.1 m capsule. Scale both dimensions
  with Tiny Trouble and Growing Cars. Cars can pass over one another
  when vertical separation exceeds 1.55 m times the larger size scale.
  A closing speed of at least 3 m/s between unprotected cars gives the
  driver with greater incoming momentum along the collision normal a `hits`
  credit. Both receive an impact and 0.5 seconds of protection. `crash` is
  visual intensity from 0 to 1. `stun` and `protect` are seconds remaining.
- A hard forward hit by `fork` can launch a grounded victim. When the
  attacker's forward vector dotted with the contact normal toward the
  victim exceeds 0.6, set the victim's `air` to 1/60 and `vy` to
  `4.5 + 5 × power` m/s. Here `power = clamp((closing_speed - 1.5) / 13.5, 0.18, 1)`.
- The `fridge` model extends its collision radius by 0.55 m times the
  size scale when `drifting > 0.35`. Loose visual panels and slime ejection
  are local effects. The [damage state](#vehicle-setup-and-damage) controls
  physical impairment and persistent obstacles.
- [OnlineRace](../client/driving/online_race.gd) predicts the local car,
  surface changes, launches, hazards and falls at 60 Hz. It estimates
  slipstream and tether forces from the latest traffic sample. Replace
  the prediction with each new server state, discard acknowledged inputs
  and replay the remaining ticks. While smoothing errors, limit each step
  to 0.26 m of position correction, rising to 0.54 m for large errors,
  and 0.14 radians of angular correction.
  The client retains up to 24 pending ticks and stops predicting after 15
  ticks (250 ms) without updates. Car contacts and scoring come from the
  server. Use the local seat's acknowledgement
  for replay and combine its inputs with the last known teammate controls and
  the server's latest `assist`.
- Render opponents from up to eight timestamped snapshots. Adjust the
  playback delay between 3 and 8 simulation ticks to absorb uneven arrival.
  Use velocity-constrained cubic Hermite interpolation in XZ and during
  continuous flight in Y. When `hits` changes, interpolate linearly.
  Snap on respawn, direction reversal, finish or phase change. Coast for
  up to 6 ticks (100 ms) if a frame is late. Once the server
  acknowledges local input, move nearby opponents' rendered positions toward
  the prediction clock by up to 20 ticks along their velocity. The limit on
  each change rises from 0.12 to 0.21 m per tick with relative speed.
  The effect fades beyond 16 m and ends at 48–78 m depending on relative
  speed. Freeze the offset on stalls. Check closest approach up to 1.65 s
  ahead. Suppress alignment across large elevation changes or falls.
  For a likely contact, blend toward the last server-relative spacing
  to avoid projecting an oncoming car through the driver.
  During nearby impacts, blend toward the latest relative positions
  within 12 m so stale velocities do not carry rivals through the driver.
  This visual adjustment never changes collision or scoring data.
- [Frame diagnostics](#connection-quality) stay local. The client
  animates obstacles on the predicted or interpolated clock while keeping
  the server tick for weather, race timing and recording.

### Road grades

The server, local races and online prediction use the same road force.
For each segment, divide its elevation change by its horizontal length
to get grade `s`. Project downhill gravity onto the horizontal road tangent
with `-2s / (1 + s²)` m/s². Apply it once per grounded tick after tire
forces and collisions, before deriving vertical speed. The direction follows
the road even during slides and reverse driving. Scale by `min(speed / 2, 1)`
for horizontal speed in m/s to keep stopped cars at rest.

Each `ramp_starts[i]` marks the first segment of a raised launch ramp.
The road force is zero from there through the gap, resuming at
`landings[i]` on ordinary tracks or six samples farther on two-way tracks.
A car in flight only uses airborne gravity, including the tick it
touches down.

### Two-way circuits

Wrong Way and Double Back use [one physical road](../server/two_way.go)
for both approaches, including Workshop circuits. Resolve the absolute
direction as `Reverse Circuit XOR opposite` per car. Use
[Godot's two-way route](../client/game/two_way.gd) for the gate indices,
hazards and jump heights. Both directions share the start line, four-sample
gaps and six-sample approaches on each side. The lips have equal elevation.
Mirrored obstacle motion follows the original world-space tangent.
Bridges become traffic and crumbling planks become rocks to avoid
directional kickers. A reversal preserves the gate count. Discard the
old interpolation history when `opposite` changes.

### Shortcuts and moving obstacles

Built-in circuit data can include `shortcuts` and `hazards`. Both directions
have their own sample indices. The [server](../server/road_features.go)
derives positions from the route and tick, so snapshots carry no separate
obstacle transforms.

A shortcut joins `from` to `to` on the same checkpoint leg. It is a level
straight with 1.8 m of road on each side and no grass shoulder. Where the
routes overlap, use the nearer centerline. Interpolate progress between
the two indices. The shortcut bypasses main-road ramps, hazards and grade
forces while retaining the same checkpoint order.

Hazards activate with more than one car on the grid. For each, use
`clock = ((max(0, tick - 540) + phase) % period) / period`. Check only
segments from `index - 2` through `index + 4` to avoid collisions on
unrelated stretches of road. A `train` or `traffic` crossing has three
moving bodies, a `rock` crosses once per cycle and a `rotor` sweeps from
side to side. Grounded, unprotected cars can be knocked sideways.

A `bridge` or `crumble` raises a launch ramp from clock 0.28 up to 0.72
and removes four road segments from 0.35 up to 0.65. A forward crossing
on pavement at 8 m/s or more launches from 1 m above the lip with 8.6 m/s
of vertical speed. A grounded car on the missing deck falls.

### Jumps, falls and recovery

Track `points` contain ordered XYZ samples. Each `ramps[i]` gives the point
index of a takeoff lip and `landings[i]` gives the first point on the far
bank. The segments from the lip up to the bank have no road or shoulders.
The centerline continues across the gap to guide drivers and track progress.
Every checkpoint must have solid ground beneath it.

Cross a lip in the forward direction on pavement at 8 m/s or faster to launch.
Apply a single kick along the lip tangent. For a horizontal gap length
`span` in meters and the catalog mass multiplier, the additional speed in
m/s is `clamp(span + 0.4 − speed_along_road, 0, 1.5 + 3 × clamp(mass − 1, 0, 0.4))`.
Fast approaches receive no boost. Use the resulting forward speed for takeoff.
The initial vertical speed is `clamp(0.28 × speed_along_road, 5.5, 9)` m/s
on a normal route or 10.2 m/s on a two-way circuit. Default gravity is
20 m/s². With multiple cars on `orbit` it drops to 15 m/s² for the last
360 ticks of each 720-tick cycle after green. Low Gravity takes precedence
at 11 m/s². `air` measures seconds since launch and returns to zero
on landing. Steering can adjust yaw in the air. Horizontal momentum carries
the car across the gap. Throttle and brakes resume on landing.

To clear a gap, the car's base must reach the bank at or above road height.
Interpolate its elevation at the instant it crosses the edge between ticks.
A low jump falls under gravity and bounces off the cliff face if it reaches
the bank. Creeping off the lip, crossing on grass and reversing off the
far bank all start a fall immediately.

Each main road edge has a 2.6 m grass shoulder. `offroad` indicates reduced acceleration
and extra drag there. Losing support beyond the grass starts a tumble.
`fall` counts seconds of irreversible free fall and triggers automatic
recovery at 1.35 seconds. Falling cars cannot score gates or collide.

Automatic and manual recovery stop the car at the most recently cleared
ring and face it along the circuit. Before crossing the start, the recovery
point is five meters behind it. Each recovery increments `recoveries` by one.
Use a change of this counter to snap the car to the new position and clear
prediction history. Recovery adds zero time to the result and grants 1.25
seconds of impact protection. Car contacts are disabled
for the first 0.75 seconds so other drivers can pass through the spawn.

### Checkpoints and results

Cross the start line, then pass eight ordered gates per lap, with the last
gate at the finish line. `gate` is the next ring index, starting at 0.
`checkpoint` tracks the last cleared ring, initially 0. Each index from
0 to 7 refers to the track sample at `index × point_count / 8`.

Each ring faces along the road, centered 2.1 m above the surface, with a radius
of `half_width + 0.5` meters. The server checks where the car center, 0.9 m
above its base, crosses the ring plane between ticks. The nearest route
sample must project to within 1% of a lap of the expected gate. Only
forward crossings under 5% of a lap per tick count. Passing outside the next ring triggers
recovery. `lap` is one-based and `progress` measures completed laps plus
the fraction reached toward the next gate. Use `place` for display.

For a standard circuit, the default deadline is 360 seconds per lap.
The first finish normally caps remaining time at 30 seconds. Both values
can be [customized](#starting-grid-and-timers). Results begin when
all cars have finished or retired. Cars still racing at the deadline
receive a DNF. `finish_ms` is 0 while active, −1 for a DNF and otherwise
the elapsed time at the finish in milliseconds. [Events](#events) can
use an earlier deadline or award a finish without a final ring crossing.

**The first car across the line wins a standard circuit.** For signed
plane distances `a < 0` and `b >= 0`, the crossing time in ticks since
the green light is `tick - 541 + (-a / (b - a))`. The server retains that fractional
tick to rank finishes even when the displayed milliseconds are identical.
Use each car's one-based `place` for ordering. Finishers lead, followed
by active cars by progress and then DNFs. In elimination events, later
recorded eliminations rank higher among DNFs. Tandem compares the drift
`meter` immediately after separating DNFs from the field. Remaining ties
use progress, then lower car ID.

Each car in a `results` race snapshot includes eight additional integer
fields and an `impacts` array. Rely on these server totals even after a
disconnect or spectator join. The Godot decoder treats a missing award as
zero and accepts an omitted or empty impact breakdown.

| Field | Meaning |
| --- | --- |
| `contacts` | Hard impacts as either attacker or victim. `hits` counts only attacks. |
| `distance_m`, `race_ms` | Whole metres driven and active racing time in milliseconds. For session average speed, divide total distance by total time and convert to km/h. |
| `impacts` | 30 nonnegative counts indexed directly by the other car's ID. Index 0 is unused. Each hard contact increments both cars' entries for each other. |
| `victims` | Falls by this car within 150 simulation ticks of being rammed or hit by a horn pulse. |
| `airtime_ms` | Accumulated flight time excluding falls. |
| `air_distance` | Total horizontal distance flown, excluding falls, rounded to meters. |
| `longest_fall` | Largest vertical drop during a single fall, rounded to meters. |
| `drift_ms` | Longest uninterrupted scoring drift. |
| `honks` | Accepted horn messages from this car's crew. |
| `comeback` | Positions gained from this car's worst place to its finish, at least zero. |

Finished crews stay in the room and receive all snapshots. A spectator
client can follow any car with `finish_ms == 0` without a network command.
The server ignores a finished crew's driving inputs, resets and horns. The
final leaderboard, including departed seats, stays available through any
host change or reconnect until the host requests `rematch`. The lobby then
keeps all occupied and reserved seats, preserving manual assignments if
the roster is unchanged. Players may change cars and the host may choose
a new circuit and rules before the next readiness check.

### Crash Court

The server keeps the largest relative speed from a hard car-to-car
contact of at least 3 m/s, breaking ties by first occurrence. If there is
an incident, `room.court` first appears in results. Its `left` and `right`
fields are **car IDs** and `at_ms` is measured from the green light.
A racer can send one `judge` ballot per **seat**, including on a shared
car. Spectators cannot vote. Duplicate, stale and ineligible votes are
ignored. The server broadcasts the updated court as `verdict` and includes
it in subsequent result room snapshots.

```jsonl
{"v":8,"type":"judge","cue":"right"}
{"v":8,"type":"verdict","court":{"at_ms":8120,"left":1,"right":2,"votes":[0,1,0],"voted":1}}
```

`votes` contains counts for `left`, `right` and `neither`, in that order.
Bit `id − 1` in `voted` indicates a human seat has voted. A verdict has
no effect on times, order or championship standings.

### Recording a race

The [recorder](../client/replay/tape.gd) samples authoritative race frames
from the green light at up to 10 Hz. It keeps the last result even if the
usual six-tick interval has not elapsed. A repeated final tick replaces
that sample. A late spectator can record a partial race. Practice is
excluded. Replay files stay on the client.

[SDR4](replays.md#sdr4-format) includes the route ID or Workshop code,
layout fingerprint, event, modifier and damage bits, starting models,
53-bit styles, car poses, Race Director timing and per-car event and
mechanical state. Horn markers replay sounds locally. Playback reconstructs
Musical Cars from grid and lap and Haunted Lap echoes from earlier samples.
SDR1, SDR2 and SDR3 imports require recognized layouts. Driver
names and Workshop codes can identify players and tracks when shared.
Speech, cards, private targets, ping data, invitations, cloud keys and
resume tokens stay out of the replay. Playback and What If? practice
cannot earn race credit or send room inputs.

## Reconnect or leave

A road car with no connected driver for 60 racing ticks can receive
`auto_drive:true`. The temporary pilot yields immediately to a returning
driver and stops before the final sector. It does not take over in
practice, arena-style events, Blind Driver or guided cars. Connected
teammates still cover missing ordinary controls. See the [stand-in tests](../server/standin_test.go).

An unexpected disconnect reserves the seat for 30 seconds. The server
marks it offline and releases its inputs. The current role's `controls`
stay in the roster even while offline. The clock keeps running.

- In ordinary Pairs and Trios, distribute missing actions in ascending
  bit order, cycling through connected teammates in ascending seat order.
  Hot Swap rotates the base roles on schedule and then redistributes
  missing actions. Restore the current role masks on return, even when
  someone missed a lap boundary. Newly acquired actions need fresh input.
- In Blind pairs and trios a disconnect alone cannot transfer control.
  The car can coast while the current driver reconnects. A navigator retains
  zero driving actions until a handoff. If the current driver leaves or their reservation expires before the
  finish, the car receives a DNF even if its navigators remain online.
- In Relay, use the latest `job` instead of redistributing individual
  buttons. The server can switch holders when a seat disconnects or rejoins.
- With nobody online the car slows and skips car contacts. An offline
  captain's ID still identifies the car. Its starting model, paint and
  style remain in the roster. Musical Cars retains the original roster order.

Send `resume` on a new socket using the last welcome token. A valid
token also permits takeover while the old socket still appears live. The old socket receives close code 4001.
In the lobby both disconnect and takeover clear the driver's readiness and
loading status and remove their practice car. The driver must confirm the latest settings
again. A resumed socket also needs a new voice subscription and heartbeat
sample.

When an entirely offline, unfinished car reconnects during racing, it
receives 1.25 seconds of protection, including 0.75 seconds without car
contact. A car can receive this shield once every 900 ticks. A live socket
takeover or a teammate returning to an occupied car cannot trigger it.

[GameSession](../client/network/game_session.gd) polls queued messages first.
During practice, intro, countdown or racing, four seconds without a new
simulation frame starts a resume attempt. The same limit applies while
waiting for the first results frame. An idle lobby and a completed
scoreboard need no simulation frames.
Keep the last frame during an outage. Allow eight seconds per connection
attempt and retry for up to 25 seconds, starting at 500 ms and doubling to
four seconds with 0–250 ms of jitter. Resume sends the current state directly.
Discard pending prediction on disconnect. Replay an unconfirmed garage choice
only if that seat returns to the lobby with a different selection or card.

An explicit `leave` or expired reservation removes the token. During a
race the roster keeps the departed driver's name, car, paint, style and
final stats through results. Apart from a departing active Blind driver, losing
a seat causes a DNF only after the car's last connected or reserved seat
leaves or expires. A spectator who sends `leave` frees their slot
immediately. A network drop still reserves it for 30 seconds. The server
removes an empty room once no connected or reserved seats remain. Rooms and tokens exist only in memory and disappear
on server restart.

## Optional save sync and clubs

Save transfer and friend boards use [a separate HTTP handler](../server/cloud.go).
They work without joining a room. A running race never requires a cloud
account. The server enables this feature only with an absolute `CLOUD_DIR`.
`CLOUD_LIMIT` defaults to 1024 and limits saves and boards separately.

Derive the HTTPS endpoint by replacing the WSS endpoint's final `/ws`
with `/api/sync`. [Godot](../client/network/cloud_client.gd) also allows
HTTP on loopback. Send one UTF-8 JSON object via `POST` with
`Content-Type: application/json`, no query string and no WebSocket `v`
or `type`. Responses use JSON and `Cache-Control: no-store`. The client
disables redirects, caps the response at 256 KiB and waits up to 12 seconds.
It binds unlocked credentials to the selected server and rejects replies
if the endpoint has changed.

### Save keys and revisions

A private save key is `S-` followed by 26 characters drawn from
`ABCDEFGHIJKLMNOPQRSTUVWXYZ234567`. Keep it in the request body. Anyone
with the key can fetch, replace or delete the save. Godot keeps the key
in memory until lock or exit. Save it privately before closing the game.
The server uses SHA-256 digests of keys as file identifiers. The operator
can read the archive, so use a trusted server.

| `op` | Request fields besides `op` | Successful response |
| --- | --- | --- |
| `create` | `save` | New private `key` and `revision:1`. |
| `pull` | `key` | Current `revision` and `save` for local preview. |
| `push` | `key`, current `revision`, `save` | The next `revision`. |
| `delete` | `key`, current `revision` | `{}`. Removes the cloud save, its board entries and boards it owns. Local progress remains on the device. |

The cloud revision belongs to this save, independently of any room.
A stale push or deletion returns `conflict`. Fetch the current copy and
review it before uploading again. Board operations report the current
revision but do not acknowledge a newer save on the client's behalf.

`save` is standard Base64 of an [SDP1 archive](../client/game/archive.gd).
The decoded archive is 72–131072 bytes. Concatenate `SDP1`, a newline, the
64-character lowercase SHA-256 hex digest of the UTF-8 payload, another
newline and the JSON object starting with `{`. The server checks size,
envelope, checksum, UTF-8 and JSON structure. Godot validates the profile
before accepting a restore. Exported data can include name, controls,
cosmetics, Workshop drafts, career history and records. Keep credentials,
room codes and microphone settings out of the archive.

### Invite-only boards

Use a separate `B-` invite with the same 26-character alphabet. Friends
use their **own** private save keys and the shared board invite. A board
can have up to 20 drivers, and one save can belong to eight boards.

| `op` | Request fields besides `op` | Effect |
| --- | --- | --- |
| `new_board` | `key`, `name`, `times` | Create a board, publish the owner's entry and return `invite`. |
| `board` | `key`, `invite` | Read the board without publishing or taking a member slot. |
| `publish` | `key`, `invite`, `name`, `times` | Join or update a display name and merge personal bests. Omitted or empty times preserve existing times. |
| `leave` | `key`, `invite` | Remove this entry. If the owner leaves, close the board. |

Reads and publications return `revision`, optional `owner:true` and
`members` sorted by name. Each entry has `name`, `times` and optional
`self:true`. The response excludes keys and save contents. Names must be
nonblank with at most 16 printable Unicode code points.

`times` maps `<track>_ice8_<layout>_<laps>` to integer milliseconds.
With 0.9.1 the layout field for times and best ghosts includes the
handbrake revision. Older times survive local export and import but
are excluded from new comparisons. Recorded poses retain the unchanged
v8 course fingerprint so existing tapes still load.
Use a built-in route, eight lowercase hexadecimal layout digits, and
a lap count from 1 to 5. Allowed times are 1 through `360000 × laps`.
The entry count cannot exceed five times the built-in circuit count. Godot
publishes regular solo records for the current layout. Recoveries are
allowed. Each circuit and lap count has one slot. A different layout hash
replaces the previous time in that slot. Two hashes for one slot in a
single request are invalid. For the same record ID the faster time wins.
The server checks key syntax and bounds. These times are
self-reported and do not affect authoritative race results.

### Cloud responses and limits

Always inspect `error` in addition to HTTP status. For example,
`{"error":"conflict"}` can arrive with status 200.

| HTTP status | Meaning |
| --- | --- |
| 200 | Successful operation or application error. Codes include `invalid`, `unknown`, `bad_invite`, `conflict`, `full`, `crowded`, `too_many` and `storage`. |
| 400 | `invalid`. Malformed request, unknown field, extra JSON or body above 256 KiB. |
| 403 | `invalid`. Client or origin rejected, query present or wrong content type. |
| 404 | `offline`. This server has cloud sync disabled. |
| 429 or 503 | `busy`. Shared admission budget exhausted, draining or all four cloud request slots occupied. |

The server allows four seconds to read the body. Club changes and save
writes run separately from the room simulation.

## Social API

Use `POST /api/social` on the game origin with `Content-Type: application/json`.
Send one JSON object up to 4,096 bytes, without a query string. The service
shares four HTTP slots with save sync. Authenticated requests put the private
`key` in the body. The client holds it in memory for the selected server.
Game WebSocket tokens, board invitations and cloud save keys grant no social
access. The JSON field `error` describes rejected operations. Responses
disable HTTP caching.

```json
{"op":"register","name":"Mina"}
{"op":"courses"}
```

| Operation | Additional fields and effect |
| --- | --- |
| `register` | Supply a 1–16 character printable `name` and no key. Save the returned private `F-` key separately. Share only the public `id`, a D followed by fourteen hex digits. |
| `login`, `status`, `logout` | A profile includes `friends`, `requests`, `blocked`, `temporary` and optional `club`. Refresh roughly every 24 seconds. Presence expires after 65 seconds without contact. Logout clears presence. |
| `delete_profile` | Supply the private `key` and its own public `id` to confirm. Returns `{"ok":true}`, or `signin` for an invalid key and `confirm` for a missing or mismatched ID. Introduced in 0.9.1. |
| `request`, `accept`, `reject`, `remove`, `block`, `unblock` | Target a public `id`. Crossing requests create a mutual friendship. Up to 40 friends, 40 incoming requests and 40 blocks. |
| `follow`, `unfollow`, `exclude` | Follow a friend by `id`, clear your own choice, or stop a specified follower. Follows live in memory. |
| `invite`, `gather`, `dismiss` | Pass a six-character room `code` to invite a friend by `id` or gather all followers. Dismiss by sender `id`. Invitations expire in five minutes and do not reserve seats. |
| `club_create`, `club_style` | Supply a printable `name` up to 22 characters, `color` 0–8 and `emblem` 0–5. Only the owner sees the private `C-` invite. |
| `club_join`, `club_remove`, `club_leave` | Join via `invite`, remove a member by `id` or leave your club. One club per profile, 20 members maximum. The owner leaving ends the club. |
| `courses` | Public without a key. Returns `courses`, including code, author, rating totals and a weekly pick. An authenticated read also includes the caller’s own vote and favorites. |
| `publish`, `withdraw` | Publish a `name` of up to 28 characters and a `track` code or withdraw your own course by `id`. Up to eight layouts per author, 100 per server. The server rejects duplicates and tests a new route with a pilot before committing. |
| `rate`, `favorite` | Send the course `id` with `rating` 1–5 or the `favorite` boolean. Authors cannot rate their own entries. |

Deletion revokes the key and removes the profile, relationships, requests,
blocks, party activity, invites, club membership, publications, ratings
and favorites. An owned club closes. Save sync, time boards and live
seats have separate identities. A failed write returns `storage` and reloads
the previous directory. Only a positive acknowledgement confirms deletion.

A standalone server keeps the directory in memory by default. For durability
use the same private `CLOUD_DIR` on restart, with one writer and backups.
The maximum number of profiles is the smaller of `CLOUD_LIMIT` and 1,024.
Party, presence, invitation and racing state are transient.

[Directory](../server/friends.go) · [Catalog](../server/community.go) ·
[Client validation](../client/network/club_client.gd) · [Operations](deployment.md#friends-clubs-and-shared-courses)

## Errors and connection limits

A `notice` rejects an action and keeps the connection open. Possible codes
are `host_only`, `players_needed`, `guide_needed`, `relay_needed`, `crew_needed`,
`rivals_needed`, `not_ready`, `wrong_phase`, `invalid_car`, `invalid_crew`,
`too_many_players`, `settings_changed`, `invalid_track`, `invalid_options`,
`practice_full`, `no_votes` and `rate_limited`. For `guide_needed`, `relay_needed` or
`crew_needed` add a human teammate. For `rivals_needed` add a bot or
another crew. Invalid lap counts,
bad Workshop codes and unknown circuits on a schedule or ballot produce
`invalid_track`. A tally with no online votes returns `no_votes`. A ready
command with stale or missing settings, or a host action with an outdated
revision, produces `settings_changed`. Show the latest room and wait for
the driver to confirm it.

```json
{"v":8,"type":"notice","code":"not_ready"}
```

A `rate_limited` notice means a command was skipped. Keep driving on the
same connection and let the player retry the action later. The server
continues to accept steering, acceleration, braking, drifting and leaving
while the separate command budget refills.

A rejected opening, invalid message or hard traffic limit sends `error`
and closes with 1008. The close reason repeats the code because Godot may receive the
close before reading the final text message. Handle either path once.

```json
{"v":8,"type":"error","code":"room_not_found"}
```

| Failure | Codes |
| --- | --- |
| Opening data | `invalid_name`, `invalid_code`, `invalid_car`, `session_expired` |
| Admission | `room_not_found`, `room_full`, `race_active`, `server_full` |
| Protocol | `version_mismatch`, `invalid_message`, `rate_limited` |
| Other WebSocket closes | 1000 on leave, 1012 `server_restart`, 1013 `slow_consumer`, 4001 `session_replaced` |

Timeouts, oversized messages and transport failures can close the socket
without a JSON error. Never auto-resume a replaced session.

| Limit | Server behavior |
| --- | --- |
| Browser origin | Same origin by default. `ALLOWED_ORIGINS` replaces this with exact HTTP(S) origins. Native clients may omit `Origin`. Invalid origin or proxy headers return HTTP 403. |
| Admission per IPv4 address or IPv6 /64 | Up to 40 simultaneous connections. One admission per second with a burst of 40, shared by WebSocket upgrades and cloud requests. Excess requests receive HTTP 429. |
| Global capacity | Defaults are 512 admissions at once, 128 rooms and up to 20 seats per room. Capacity exhaustion or draining returns HTTP 503. Configurable room size is 2–20, capped at 10 in Classic. |
| Incoming text | Maximum 1024 bytes per message. Each socket has a budget of 240 messages, refilled at 80 per second. Exhausting it closes the connection. |
| Commands except `input` and `leave` | A second budget allows 16 commands per second with a burst of 48. The server silently drops excess `horn`, `wave`, `react`, `call` and `reset` commands. Other skipped commands produce at most one `rate_limited` notice per second. |
| Incoming speech | Exactly 322 bytes per packet. The relay forwards up to 26 packets per second with a burst of 8 and drops excess audio. Exceeding the separate socket limit of 32 packets per second with a burst of 200 closes the connection. |
| Outgoing text | Each client has a 64-message queue and a five-second write deadline. Keep polling while connected. |
| Outgoing speech | Each listener has a six-packet queue, a 75-packet per second limit with a burst of 9 and a two-second write deadline. The server drops excess speech and prioritizes queued gameplay data. |
| Heartbeat | The server allows eight seconds for each WebSocket pong, or 45 seconds for a ping sent while the seat is loading in the lobby. Samples of eight seconds or longer are discarded. See [connection quality](#connection-quality) for timing. The application `ping` is optional. |

Each Godot race session bounds its inbound WebSocket buffer to 1 MiB and 256 packets.
When several consecutive race or practice snapshots accumulate between
polls, it applies the latest one before processing the next text command
or room message. Room changes, calls and horns keep their order. The
client discards speech with 12 or more packets still waiting.

The server limits the number of network address rate-limit entries
to `max(256, MAX_CONNECTIONS × 4)`. It sweeps entries with no active
reservation more than a minute after the last recorded attempt.
With `TRUST_PROXY=true` the immediate peer must be loopback or private,
and the proxy must replace `X-Real-IP` and `X-Forwarded-Proto` with
single valid values. Direct mode ignores those forwarding headers.

### Service telemetry

The server emits a `lobby status` line about once per minute. These are
operator logs. They contain no room IDs, names, IP addresses or credentials.

| Fields | Interpretation |
| --- | --- |
| `connections`, `rooms`, `seats` | Current admitted requests, live rooms and reserved session tokens. An active sync request counts toward connections. |
| `rejected_upgrades_total` | Accumulated admission-budget rejections since startup, including cloud requests using the same budget. Origin failures happen before that counter. |
| `ws_received_bytes`, `ws_sent_bytes` | Incoming WebSocket message payloads and successfully written queued payloads during this interval. Includes speech. Excludes HTTP, transport framing and heartbeat control frames. |
| `voice_received_bytes`, `voice_sent_bytes` | Binary speech payload subsets for the interval. Do not add these to the WebSocket totals. |
| `simulation_steps` | Calls to advance the entire lobby this interval. Count once per server tick, independent of the number of rooms. |
| `catchup_resets` | Scheduler overruns still outstanding after up to six catch-up steps. The server starts a fresh interval instead of growing the backlog. |

Payload and simulation counters reset at each report. Divide bytes by
actual elapsed seconds to estimate application throughput. Use the
[client diagnostics](#connection-quality) to investigate one driver's
experience.

## Check protocol changes

Keep the [Go decoder](../server/protocol.go), [Godot validator](../client/network/lobby_protocol.gd)
and examples in sync. Bump the version for incompatible changes. After importing
the project, run `go -C server test ./...` with `GODOT_BIN` pointing to the
Godot console executable to include [handling parity](../server/parity_test.go).
The [full-room test](../server/full_room_test.go) opens 20 local WebSockets,
checks mode limits, assigns teams and exercises a simultaneous departure.
Use `python tools/project.py check --group NAME` to isolate related tests.
The online groups start and stop a temporary loopback server.

| Group | Coverage |
| --- | --- |
| `client` | Decoder, prediction, [event logic](../tests/events.gd) and [vehicle mechanics](../tests/mechanics.gd). |
| `lobby` | Setup, crews, [guided races](../tests/guided_online.gd), [directory and presets](../tests/social.gd). |
| `party` | Modifiers, cups, spectators, rematch and [Crash Court](../tests/court_online.gd). |
| `paddock` | [Practice and voice](../tests/practice.gd), custom routes and [cloud transfer](../tests/cloud.gd). |
| `hybrid` | [Multiple local sessions](../tests/hybrid.gd) on one desktop. |
| `race`, `spectating` | Full online racing and spectator transitions. |

See also [voice relay tests](../server/voice_test.go),
[modifier interactions](../server/chaos_test.go), [event tests](../server/events_test.go)
and [cloud storage tests](../server/cloud_test.go).
Run `SLIMMY_BOT_MATRIX=1 go -C server test -count=1 -run '^TestBotMatrix$' ./...`
for the optional [bot suite](../server/pilot_test.go). The suite exercises the catalog,
route directions, modifier combinations and traffic.
With a local server running, use
`godot --headless --path . --script res://tests/online_race.gd` to drive two
clients through a full lap, contact, recovery, matching standings and rematch.
