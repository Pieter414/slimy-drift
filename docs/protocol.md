# Slimmy Drift multiplayer protocol v6

Each game client owns one WebSocket and controls one seat. The Go server owns
the room, clock, cars, collisions, checkpoints and results. Clients send driving
inputs and render the latest server state. The host can configure and start a
race. A host change has no effect on the simulation.

Use the same release on the client and server so prediction matches the
authoritative physics. Slimmy Drift 0.6.0 uses **protocol 6**. Older clients
receive `version_mismatch`. Version 6 adds lobby practice, driver cards,
planned Grand Prix rounds, Workshop circuits, proximity voice and per-seat
latency. It also expands the modifier mask, horn choices and race statistics.

## Connect and join

Use `GET /ws` with a WebSocket upgrade. Public builds connect over WSS.
The local development address is `ws://127.0.0.1:8787/ws`. The web client
uses the page host and port. The [native endpoint resolver](../client/network/server_endpoint.gd)
also accepts a configured server URL.

Send **one UTF-8 JSON object per text message**, including the integer `v`
and string `type`. The server rejects unknown fields, extra JSON values and
unsupported versions. Binary messages are reserved for [proximity voice](#proximity-voice)
after joining. Send one of these opening messages within 10 seconds of
the upgrade. Each line is a separate example.

```jsonl
{"v":6,"type":"create","name":"Lime","car":"grt","paint":0,"style":0}
{"v":6,"type":"join","name":"Boba","code":"ABCD23","car":"bison","paint":4,"watch":true}
{"v":6,"type":"resume","token":"<private-token>"}
```

- `name` is 1–16 printable Unicode code points after trimming. Names can repeat.
- `code` is a six-character invite drawn from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`.
  The server trims whitespace and converts the code to uppercase.
- `car` and `paint` are optional on `create` and `join`. Defaults are `grt`
  and the chosen car's paint. Paint indices range from 0 to 8.
- Optional `style` is a 30-bit unsigned integer from 0 to 1073741823,
  initially 0. See [driver_style.gd](../client/game/driver_style.gd).
  Starting at bit zero, the fields are hat (3 bits), face (2), glasses (2),
  livery (3), decal (2), number (7), smoke (3), skid (3) and horn (5).
  Horn 0 follows the current model. Indices 1–24 select a horn from the
  stable `HORNS` list. Reserved horns 25–31 and numbers 100–127 render as
  stock. Cosmetics never affect driving stats.
- A driver can share an optional [license card](#driver-cards) on `create`
  or `join`. Omit the card to keep those statistics private.
- A lobby `join` always gets a racing seat. On an active grid or results
  screen, `watch:true` joins as a spectator if a new seat is available.
  The game's Join button sends this flag automatically. Without that opt-in
  the server returns `race_active`. A fresh join never recovers a reserved
  seat. Only `resume` with the original private token can do that.
- A successful opening returns a private `welcome`, then a `room` snapshot.
  An ongoing race also sends a `race` snapshot. Wait for the room before
  enabling actions. Treat the opaque token as a bearer credential. Keep it
  in memory and out of logs, URLs, invite links and save files.

```json
{"v":6,"type":"welcome","id":1,"token":"<private-token>"}
```

## Manage the room

A `room` message replaces the entire roster and settings. Missing arrays
such as `grid`, `watchers`, `schedule`, `links`, `standings` and `played`
default to empty. The client defaults an absent `level` to 1, `style` to
0 and `vote` to an empty string. This example shows two players ready in
Classic. Each `id` identifies a seat and its `team` identifies the car.
Seat IDs range from 1 to 20 and may have gaps.

```json
{
  "v":6, "type":"room", "code":"ABCD23", "capacity":10, "host":1,
  "track":"tide", "laps":3, "phase":"lobby",
  "mode":"classic", "adaptive":true, "revision":0,
  "bots":0, "level":1, "rounds":1, "round":1, "mods":0, "swap":false,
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
players. Pairs and Trios allow 20. The configured `ROOM_CAPACITY` can lower
either limit. A disconnected player's reservation still counts. Switching
from shared cars to Classic with more than ten occupied seats returns
`too_many_players` and leaves the room unchanged. With ten or fewer, seat
IDs survive the switch. A player with ID 20 can race in Classic alongside
nine others. Grid positions follow ascending captain ID, then bot ID.

`players` holds the human grid, including retired drivers until rematch.
Optional `watchers` holds spectators who reserved previously unused seats.
Each entry has the same shape as a player with `team = id`, `controls = 63`
and `ready = false`. Spectators do not control a car, vote mid-race or
participate in scoring. They enter the lobby on rematch and can race next.
The combined number of human seats, including retired seats on the current
grid and reservations, must fit `capacity`.

| Command sent by a client | When and what changes |
| --- | --- |
| `{"v":6,"type":"car","car":"sprint","paint":1,"style":12}` | Changing car, paint or style in the lobby clears that driver's ready flag. Omit paint for the model default. Omit style to keep the current style. |
| `{"v":6,"type":"settings","track":"grove","laps":2}` | The host chooses a built-in circuit or Workshop code and 1–5 laps in the lobby. A change clears everyone's ready flag. |
| `{"v":6,"type":"rules","mode":"pairs","adaptive":true,"revision":0}` | The host sets the car sharing mode and adaptive racing together in the lobby. |
| `{"v":6,"type":"options","bots":3,"level":1,"rounds":3,"mods":5,"swap":true,"revision":0}` | The host sets grid fill, difficulty, championship length, modifiers and Hot Swap. Both `level` and `schedule` are optional. Omitting `level` keeps the previous difficulty. |
| `{"v":6,"type":"roll","revision":0}` | The host rolls a different nonzero modifier mask. |
| `{"v":6,"type":"vote","track":"random"}` | A player sets their ballot to a built-in circuit ID or `random`. Use an empty string to withdraw. |
| `{"v":6,"type":"tally","revision":0}` | The host applies the winning ballot and clears the votes. |
| `{"v":6,"type":"restart","revision":0}` | In the lobby, the host resets the current championship and ballots. |
| `{"v":6,"type":"ready","ready":true,"track":"tide","laps":3,"revision":0}` | Everyone, including the host, acknowledges the exact circuit, lap count and revision on screen. Send `ready:false` to withdraw, with no settings required. |
| `{"v":6,"type":"start"}` | The host starts when all human seats are online and ready. At least two human seats or one human plus a bot are required. |
| `{"v":6,"type":"practice"}` | Enter free drive in the lobby with an independent car. This clears your ready flag. |
| `{"v":6,"type":"pit"}` | Exit free drive and keep the same lobby seat. |
| `{"v":6,"type":"voice","channel":2,"mutes":2}` | Enable hold to talk and mute seat 2. Send `channel` 0 to turn voice off. |
| `{"v":6,"type":"wave"}` | The server broadcasts `{"v":6,"type":"wave","id":1}` to the room, including the sender. |
| `{"v":6,"type":"horn"}` | During countdown or racing, an unfinished driver can honk once per 60 simulation ticks. The server broadcasts `{"v":6,"type":"horn","id":1}` only to that room. |
| `{"v":6,"type":"call","cue":"left"}` | During countdown or racing, an unfinished shared car can exchange `left`, `right`, `go` or `brake`. Only its connected crew, including the sender, receive `{"v":6,"type":"call","id":1,"cue":"left"}`. Each sender has a 60-tick cooldown separate from the horn. |
| `{"v":6,"type":"reset"}` | Only the seat with Recover can return the car to the last validated checkpoint. The race clock keeps running. |
| `{"v":6,"type":"ping","seq":71}` | Only the sender receives `{"v":6,"type":"pong","seq":71}`. Lobby replies may include `links`. Use a separate sequence from driving input. |
| `{"v":6,"type":"rematch"}` | In results, the host returns everyone to the same lobby, advances the championship if active, increments `revision` and clears all ready flags. |
| `{"v":6,"type":"leave"}` | At any time after joining, release the seat, invalidate the token and close normally. |

Use the IDs in [cars.json](../server/data/cars.json) and
[tracks.json](../server/data/tracks.json). Godot loads these and the matching
[reverse routes](../server/data/reverse.json). Go embeds them at build time.
Rebuild both when changing the catalog.

### Driver cards

A `card` shares five integers with everyone in the room, including spectators.
It can appear on a human entry in `players` or `watchers`. These are local,
self-reported statistics. The server uses its own results for standings.

```json
{"v":6,"type":"car","car":"grt","paint":0,"card":{"title":3,"color":1,"races":68,"wins":12,"rams":206}}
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
{"v":6,"type":"pong","seq":71,"links":[{"id":1,"ms":37},{"id":2,"ms":62}]}
```

The separate application `ping` accepts `seq` from 1 to 2147483647. The
Godot client sends one every two seconds, waits up to four seconds and
measures its own round trip from the matching `pong`. Replace the whole
latency table on each `room` or matching `pong`, treating absent `links`
as an empty array. Practice uses the lobby table. Once the starting grid
forms, the server omits `links` until rematch.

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

A lobby ballot appears as the optional `vote` field on the seat. Only
online players' ballots count. Voting does not change readiness. A tally
resolves ties uniformly among the most popular choices. If `random` wins,
the server draws uniformly from circuits yet to be played in this series,
falling back to the full catalog if necessary. Changing the selected
circuit, tallying, restarting or starting the race clears ballots.

`rounds = 1` means a single race. Values 3, 5 and 10 start a championship.
`round` is one-based. On results, the server appends the completed circuit
ID to `played` and publishes `standings` entries with `id`, `name`, `points`
and `wins`. Both arrays are omitted while empty. Scoring occurs once per
round. Each member of a crew receives the car's full score. From first to
tenth, points are 25, 18, 15, 12, 10, 8, 6, 4, 2 and 1. A DNF scores zero.
Tables sort by points, then wins, then lower ID. Bot IDs retain their
standings between rounds even if fewer bots fit the next grid.

The host can plan a Grand Prix by adding `schedule` to `options`.

```json
{"v":6,"type":"options","bots":3,"rounds":3,"mods":0,"swap":false,"schedule":["grove","tide","mesa"],"revision":0}
```

A nonempty schedule must list exactly one built-in circuit ID per round of
a multi-round championship. Repeats are allowed. The server returns
`invalid_options` for a bad round count or length and `invalid_track` for
an unknown ID. Omitting `schedule` or sending `null` preserves the order
when `rounds` stays the same. Changing the length of the championship
without supplying an order clears the schedule. Send `[]` to clear it
explicitly. Empty schedules are omitted from `room`.

Changing the schedule or round count, sending `restart` or rematching
after the final round resets scores and history, clears ballots and
selects the first scheduled circuit if present. Other rematches advance
to `schedule[round - 1]` for the new round or draw an unplayed circuit.
The host can override the current stop with `settings` or a tally without
changing later stops. The server records the actual circuit in `played`.
A departing player's score expires with their lobby seat, or at rematch
if they left during a race. A later occupant starts with zero.

### Workshop circuits

The host sends the full track code in `settings.track`. Echo the same
case-sensitive string in `ready.track` and use it to resolve the `room`
route and any matching `played` entry. Voting, random draws and planned
schedules only use built-in IDs. The following example is also a
[test fixture](../server/blueprint_test.go).

```json
{"v":6,"type":"settings","track":"SD6030404040404040447220e6122126e30586e581458620f455a0c02","laps":1}
```

A code consists of `SD6` followed by lowercase hexadecimal bytes, 45–129
characters total. The [client encoder](../client/game/blueprint.gd) and
[server decoder](../server/blueprint.go) use this layout.

| Bytes | Meaning |
| --- | --- |
| 0 | `theme + 3 × width`, from 0 to 8. Themes 0–2 are `tide`, `grove` and `mesa`. Widths 0–2 give road half-widths of 4.6, 5.5 and 6.4 m. |
| 1–7 | Gate offsets 0–8. Subtract 4 and multiply by 2 m to shift each intermediate ring from its usual position. |
| Starting at 8 | 4–18 pins of three bytes each. For X then Z, subtract 64 and multiply by 4 m. Each coordinate must lie within ±220 m. The last byte holds elevation 6–48 m in the low six bits and a jump choice for the outgoing span in the top two. Values 0, 1 and 2 mean no jump, a four-segment gap and a six-segment gap. |
| Last | Start with 61. For every preceding byte, replace the checksum with `(31 × checksum + byte) mod 256`. |

The fixed start straight passes through `(0, 12, 56)`, `(0, 12, 0)` and
`(0, 12, -56)` in XYZ meters. Insert the pins after that straight and loop
back to its beginning. Both ends sample the spline at 24 steps per span in
millimeters, then resample eight checkpoint sections. The horizontal route
must be 350–2100 m long. Each paved edge must project forward along
both endpoint tangents with 1 cm added to the half-width for clearance.
The server checks spacing, grades, clearance and jump placement in both
directions before accepting `settings`. A malformed
or undriveable plan returns `invalid_track`. The compiled tracks stay in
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

### Share the controls

Every human car has one captain, the seat whose `id` equals `team`. Its model,
paint and style determine the car. Any seat can be captain regardless of who hosts.
The server groups occupied seats in ascending order. Classic assigns each
player one car. Pairs uses pairs plus a final trio for an odd number of
players. Trios assigns pairs until the remaining count divides by three.
A single seat keeps all controls while waiting for more players.

The bit values in `controls` are Gas 1, Brake 2, Left 4, Right 8, Drift 16 and
Recover 32. Classic uses 63, pairs default to 19 and 44, and trios default to
33, 12 and 18. All players have their own horn, camera and menus.

After switching the example room to Pairs, the host can make Boba captain and
give them Gas and both turns. Lime now handles Brake, Drift and Recover.

```json
{"v":6,"type":"crew","revision":1,"assignments":[{"id":1,"team":2,"controls":50},{"id":2,"team":2,"controls":13}]}
```

Submit the full roster exactly once per seat. Each captain must be in their
own crew. Every car must have all six actions exactly once, divided equally,
and the group sizes must match the mode. The server accepts the entire
assignment or rejects it with `invalid_crew`.

Changes to rules, options, assignments or shared lobby membership increment
`revision` and clear everyone's readiness. Successful `roll`, `tally` and
`restart` do the same. A mode or membership change also rebuilds default
crews. A captain changing model, paint or style in a shared lobby increments
the revision and clears that crew's readiness. Send the current revision with
`rules`, `crew`, `options`, `roll`, `tally`, `restart` and a positive `ready`.
Only `ready` can omit it at revision zero. Track and lap changes are checked
independently.

With `swap = true`, a shared car crossing a lap boundary schedules a switch
180 ticks later. Its temporary `swap_tick` is the absolute simulation tick
for the handoff. Display a warning before that tick. Each member then takes
the next member's mask in ascending seat order, wrapping at the end. The
server clears held inputs, reapplies disconnect rules and sends a fresh
room snapshot with updated `controls`. Send fresh inputs for the new role.
The original assignments return for rematch. The setting has no effect on
single-driver cars.

## Practice while waiting

Send `practice` while in the lobby. The [server](../server/practice.go)
keeps `room.phase` at `lobby` and sets `practice:true` on participating
seats. An absent flag means false. Entering again has no effect. Up to
ten seats can drive at once, otherwise the sender gets `practice_full`.
Each participant drives their own car with all six actions, even on a
shared team. Use the seat ID for this car. The lobby's `team` and
`controls` still describe the upcoming race.

The first entrant starts a free drive at tick 540 on the selected route.
Reverse Circuit applies. Bots, adaptive racing, other modifiers and Hot Swap
stay off. New entrants get 1.25 seconds of protection. Only participants
receive `type:"practice"` snapshots, with the [race frame](#drive-and-read-snapshots)
fields and `phase:"racing"`. The server sends one after a room update and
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
Send a fresh set of controls every three ticks while driving, even if unchanged.

```json
{"v":6,"type":"input","seq":23,"throttle":0.95,"steer":-0.32,"handbrake":true}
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
  The server ignores
  repeated honks during the cooldown, including after a reset or reconnect.
  Use the captain's style and model and the car's position and velocity to
  play that car's horn and engine locally. Musical Cars uses the active
  model for the engine and stock horn. Voice is the only sampled audio
  transmitted over the socket.

The first grid snapshot for the example room is shown below. `time_ms` is
the elapsed simulation time relative to the green light. `remaining_ms` counts
down to the start, then to the race deadline, and is zero during results.
The server omits zero-valued `swap_tick`, `dirt`, `draft` and `blast_tick`.
Read missing fields as zero on every frame, including after a nonzero value.

```json
{
  "v":6, "type":"race", "phase":"intro", "tick":0,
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

### Race modifiers

Combine the following bits in the room's `mods` field (0–65535). The
[server](../server/options.go) and [client](../client/game/rules.gd)
use the same 16-bit mask. A zero mask uses standard handling. Slipstream,
dirty tires and built-in course features work independently of these bits.

| Bit | Modifier | Effect |
| ---: | --- | --- |
| 1 | Black Ice | Grip multiplier drops from 1 at 9 m/s to 0.18 at 16 m/s. |
| 2 | Low Gravity | Airborne gravity falls from 20 to 11 m/s². The force on road grades stays the same. |
| 4 | Bumper Cars | Triples hard impact impulses and side shove. After impact, cap horizontal speed at 65 m/s. |
| 8 | Tiny Trouble | Scale car size, collision capsules and vertical clearance by 0.62. |
| 16 | Random Garage | Draw shuffled car models without replacement for the grid, using their default paints. Use the actual captain and bot selections sent with the intro. Lobby selections return on rematch. |
| 32 | Sudden Death | Every 1,800 ticks after green, eliminate the last active car until a sole survivor wins. A finish across the line stops elimination first. No effect with only one car. |
| 64 | Reverse Circuit | Use the reverse course with the same ID, opposite grid heading and separately generated ramp approaches. |
| 128 | Unstable Weather | Begin a new weather transition every 900 ticks. |
| 256 | No Brakes | Ignore the handbrake. Ignore opposing throttle when longitudinal speed exceeds 0.25 m/s in either direction. Drivers can still reverse from rest. |
| 512 | Shared Fate | Tether neighboring grid positions in pairs. On an odd grid the last three form a chain. |
| 1024 | Growing Cars | Multiply visual and collision size by `1 + 0.1 × min(hits, 5)`. This stacks with Tiny Trouble. |
| 2048 | Random Steering | Reverse the merged steering axis for 180 ticks in each 1080-tick block. |
| 4096 | Explosive Horn | A honk during racing can push nearby cars once per car every 300 ticks. |
| 8192 | Blind Driver | In an online shared car the client covers the view of the active seat with Left. A seat holding all actions keeps its view. |
| 16384 | Musical Cars | On each new lap use the next starting model, wrapping around the grid. Keep the car ID, paint, style, crew and score. |
| 32768 | One Wheel Missing | Remove the right rear wheel, scale rear lateral grip to 52% and add a small steering pull under power. |

Use `k = max(0, tick - 540)` for elapsed ticks since green. The
[interaction rules](../server/chaos.go) keep time in simulation ticks.
No extra events are needed to synchronize these effects.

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
- **Shared Fate** links active, connected cars in the original grid.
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
  starting grid, including bots, finishers and disconnected crews. Use
  the models in the intro roster after any Random Garage draw. Each car
  switches on its own lap boundary. Hot Swap changes input ownership on
  its separate timer.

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
- Above 4 m/s of horizontal travel, the handbrake scales the remaining front
  grip to 68% and rear grip to 5%. It disables steering assistance so the
  driver can hold a turn through a full rotation. `braking` indicates
  opposing throttle or handbrake use.
- `drifting` ranges from 0 to 1. Above 6 m/s of horizontal travel, the model
  measures slip as `atan2(abs(lateral), max(1, abs(longitudinal)))` in radians.
  Intensity rises linearly from zero at 0.11 radians to full at 0.56 radians.
  This scores a broadside slide through a spin. Straight reverse, stunned
  and airborne movement earn no drift points.
- `drift` is the integer part of the accumulated score. Each tick adds
  `drifting × horizontal_speed × 10 / 60` to the running total.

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
  Panel damage and slime ejection are local effects.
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
- Render opponents from timestamped snapshots. Adjust the playback delay
  between 3 and 8 simulation ticks to absorb uneven packet arrival. Coast
  for up to 6 ticks (100 ms) if the next snapshot is late. Once the server
  acknowledges local input, move nearby opponents' rendered positions toward
  the prediction clock by up to 20 ticks along their velocity. The limit on
  each change rises from 0.12 to 0.21 m per tick with relative speed.
  The effect fades beyond 16 m and ends at 48–78 m depending on relative
  speed. Freeze the offset on stalls. Check closest approach up to 1.65 s
  ahead. For a likely contact, blend toward the last server-relative spacing
  to avoid projecting an oncoming car through the driver.
  During nearby impacts, blend toward the latest relative positions
  within 12 m so stale velocities do not carry rivals through the driver.
  This visual adjustment never changes collision or scoring data.
- Frame age, jitter, pending prediction ticks, correction distance and the
  stall flag are local diagnostics. The client animates obstacles on the
  predicted or interpolated clock while keeping the server tick for race
  timing and recording.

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
`landings[i]`. Ramp markings use the same indices. A car in flight only
uses airborne gravity, including the tick it touches down.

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
The initial vertical speed is `clamp(0.28 × speed_along_road, 5.5, 9)` m/s.
Default gravity is 20 m/s². `air` measures seconds since launch and returns to zero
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
above its base, crosses the ring plane between ticks. Only forward crossings
under 5% of a lap per tick count. Passing outside the next ring triggers
recovery. `lap` is one-based and `progress` measures completed laps plus
the fraction reached toward the next gate. Use `place` for display.

The initial deadline is 360 seconds per lap. The first finish caps the
remaining race at 30 seconds. Results begin when all cars have finished
or retired. Any car still racing at the deadline receives a DNF.
`finish_ms` is 0 while active, −1 for a DNF and otherwise the elapsed time
at the final ring, rounded to the nearest millisecond.

**The first car across the line wins.** For a crossing between signed plane
distances `a < 0` and `b >= 0`, the crossing time in ticks since the green
light is `tick - 541 + (-a / (b - a))`. The server retains that fractional
tick to rank finishes even when the displayed milliseconds are identical.
Use each car's one-based `place` for ordering. Finishers lead, followed by
active cars by progress and then DNFs. In Sudden Death, later eliminations
rank higher among DNFs. Remaining ties use progress, then lower car ID.

Each car in a `results` race snapshot includes eight additional integer
fields and an `impacts` array. Rely on these server totals even after a
disconnect or spectator join. The Godot decoder treats a missing award as
zero and accepts an omitted or empty impact breakdown.

| Field | Meaning |
| --- | --- |
| `contacts` | Hard impacts as either attacker or victim. `hits` counts only attacks. |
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

### Recording a race

The [recorder](../client/replay/tape.gd) samples the race at 10 Hz and
keeps the final result. A result received again at the same tick replaces
that sample. The server sends no replay file. The client writes
[SDR2](replays.md) with the route ID or Workshop code, direction-specific
layout fingerprint, starting models, styles and all 16 modifier bits.
It can still read SDR1 recordings for recognized legacy layouts. Replay
playback reconstructs model changes from the starting order and lap.
Horn markers replay local effects, and a short pulse age preserves the
Explosive Horn visual. Speech, cards, latency samples, invite codes and
resume tokens stay out of the recording. Playback cannot earn race credit.

## Reconnect or leave

An unexpected disconnect reserves the seat for 30 seconds. The server marks
the driver offline and releases their inputs. The current role's `controls`
stay in the roster even while offline. Distribute missing actions in ascending
bit order, cycling through connected teammates in ascending seat order.
Restore the current role masks when everyone returns. Newly acquired actions
require fresh input. With nobody online the car slows and skips car contacts.
An offline captain's ID still identifies the car. Its starting model,
paint and style remain in the roster. Musical Cars continues using the
original order. Hot Swap rotates the base roles on schedule, then
redistributes any offline members' actions. A returning member takes the
current role, even if a lap ended during their absence.
The clock keeps running. Send `resume` on a new socket
using the last welcome token. A valid token also permits takeover while the
old socket still appears live. The old socket receives close code 4001.
In the lobby both disconnect and takeover clear the driver's readiness
and remove their practice car. The driver must confirm the latest settings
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

An explicit `leave` or expired reservation removes the token. During a race,
the roster keeps the departed driver's name, car, paint, style and final
stats through results. A departure causes an unfinished car to receive a DNF
only after its last connected or reserved seat leaves or expires. A spectator
who sends `leave` frees their slot immediately. A network drop still reserves
it for 30 seconds. The server removes an empty room once no connected or
reserved seats remain. Rooms and tokens exist only in memory and disappear
on server restart.

## Errors and connection limits

A `notice` rejects an action and keeps the connection open. Possible codes are
`host_only`, `players_needed`, `not_ready`, `wrong_phase`, `invalid_car`,
`invalid_crew`, `too_many_players`, `settings_changed`, `invalid_track`,
`invalid_options`, `practice_full` and `no_votes`. Invalid lap counts,
bad Workshop codes and unknown circuits on a schedule or ballot produce
`invalid_track`. A tally with no online votes returns `no_votes`. A ready
command with stale or missing settings, or a host action with an outdated
revision, produces `settings_changed`. Show the latest room and wait for
the driver to confirm it.

```json
{"v":6,"type":"notice","code":"not_ready"}
```

A rejected opening, invalid message or rate violation sends `error` and closes
with 1008. The close reason repeats the code because Godot may receive the
close before reading the final text message. Handle either path once.

```json
{"v":6,"type":"error","code":"room_not_found"}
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
| Upgrades per IPv4 address or IPv6 /64 | 40 simultaneous sockets and 1 new upgrade per second with a burst of 40. This accommodates one full shared room reconnecting over the same network. Excess requests receive HTTP 429. |
| Global capacity | Defaults are 512 sockets, 128 rooms and up to 20 seats per room. Socket exhaustion or draining returns HTTP 503. Configurable room size is 2–20, capped at 10 in Classic. |
| Incoming text | Maximum 1024 bytes per message. Text messages share 35 per second with a burst of 35. Commands other than `input` also share 8 per second with a burst of 16. |
| Incoming speech | Exactly 322 bytes per packet. Each sender may send 26 packets per second. The relay drops speech above a burst of 8, and ingress above a burst of 32 closes the connection. |
| Outgoing text | Each client has a 64-message queue and a five-second write deadline. Keep polling while connected. |
| Outgoing speech | Each listener has a six-packet queue, a 75-packet per second limit with a burst of 9 and a two-second write deadline. The server drops excess speech and prioritizes queued gameplay data. |
| Heartbeat | The server allows eight seconds for each WebSocket pong. See [connection quality](#connection-quality) for timing. The application `ping` is optional. |

The client bounds its inbound WebSocket buffer to 1 MiB and 256 packets.
When several consecutive race or practice snapshots accumulate between
polls, it applies the latest one before processing the next text command
or room message. Room changes, calls and horns keep their order. The
client discards speech with 12 or more packets still waiting.

The server limits the number of network address rate-limit entries
to `max(256, MAX_CONNECTIONS × 4)`.
It sweeps entries with no active socket more than a minute after their
last connection attempt.

## Check protocol changes

Keep the [Go decoder](../server/protocol.go), [Godot validator](../client/network/lobby_protocol.gd)
and examples in sync. Bump the version for incompatible changes. After importing
the project, run `go -C server test ./...` with `GODOT_BIN` pointing to the
Godot console executable to include [handling parity](../server/parity_test.go).
The [full-room test](../server/full_room_test.go) opens 20 local WebSockets,
checks mode limits, assigns teams and exercises a simultaneous departure.
Use `python tools/project.py check --group party` for two real loopback
scenarios covering bots, shared crews, a spectator reconnect and promotion
to the next grid. Run `python tools/project.py check --group paddock` for
[practice and voice](../tests/practice.gd), including a custom route,
planned championship, shared license, mid-session join and mute. Each
group starts and stops its own local server. The [voice relay tests](../server/voice_test.go)
cover delivery boundaries. The [modifier tests](../server/chaos_test.go)
check interactions on the server.
Run `SLIMMY_BOT_MATRIX=1 go -C server test -count=1 -run '^TestBotMatrix$' ./...`
for the optional [bot suite](../server/pilot_test.go). It drives each model
on every course, both directions and both starting lanes, then samples
modifier combinations and ten-car races with traffic.
With a local server running, use
`godot --headless --path . --script res://tests/online_race.gd` to drive two
clients through a full lap, contact, recovery, matching standings and rematch.
