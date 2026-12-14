# Slimmy Drift multiplayer protocol v2

Each game client owns one WebSocket and controls one seat. The Go server owns
the room, clock, cars, collisions, checkpoints and results. Clients send driving
inputs and render the latest server state. The host can configure and start a
race. A host change has no effect on the simulation.

## Connect and join

Use `GET /ws` with a WebSocket upgrade. Public builds connect over WSS.
The local development address is `ws://127.0.0.1:8787/ws`. The web client
uses the page host and port. The [native endpoint resolver](../client/network/server_endpoint.gd)
also accepts a configured server URL.

Send **one UTF-8 JSON object per text message**, including the integer `v`
and string `type`. The server rejects unknown fields, binary data, extra JSON
values and unsupported versions. Send one of these opening messages within
10 seconds of the upgrade. Each line is a separate example.

```jsonl
{"v":2,"type":"create","name":"Lime","car":"grt","paint":0}
{"v":2,"type":"join","name":"Boba","code":"ABCD23","car":"bison","paint":4}
{"v":2,"type":"resume","token":"<private-token>"}
```

- `name` is 1–16 printable Unicode code points after trimming. Names can repeat.
- `code` is a six-character invite drawn from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`.
  The server trims whitespace and converts the code to uppercase.
- `car` and `paint` are optional on `create` and `join`. Defaults are `grt`
  and the chosen car's paint. Paint indices range from 0 to 7.
- A successful opening returns a private `welcome`, then a `room` snapshot.
  An ongoing race also sends a `race` snapshot. Wait for the room before
  enabling actions. Treat the opaque token as a bearer credential. Keep it
  in memory and out of logs, URLs, invite links and save files.

```json
{"v":2,"type":"welcome","id":1,"token":"<private-token>"}
```

## Manage the room

A `room` message replaces the entire roster and settings. This example shows
two players after they have both readied up. Use `id` to match players to cars.
Seat IDs range from 1 to `capacity` and may have gaps.

```json
{
  "v":2, "type":"room", "code":"ABCD23", "capacity":8, "host":1,
  "track":"tide", "laps":3, "phase":"lobby",
  "players":[
    {"id":1,"name":"Lime","ready":true,"online":true,"car":"grt","paint":0},
    {"id":2,"name":"Boba","ready":true,"online":true,"car":"bison","paint":4}
  ]
}
```

The creator is the first host. If the host disconnects or leaves, the lowest
online seat ID becomes host. A returning driver keeps their original ID and
the new host keeps control. Rooms start with `tide` and three laps.

| Command sent by a client | When and what changes |
| --- | --- |
| `{"v":2,"type":"car","car":"sprint","paint":1}` | In the lobby, changing car or paint clears that driver's ready flag. Omit paint to use the model default. |
| `{"v":2,"type":"settings","track":"grove","laps":2}` | The host chooses a circuit and 1–5 laps in the lobby. A change clears everyone's ready flag. |
| `{"v":2,"type":"ready","ready":true,"track":"tide","laps":3}` | Everyone, including the host, acknowledges the exact circuit and lap count on screen. Send `ready:false` to withdraw, with no settings required. |
| `{"v":2,"type":"start"}` | The host starts when at least two seats are occupied and every occupied seat is online and ready. |
| `{"v":2,"type":"wave"}` | The server broadcasts `{"v":2,"type":"wave","id":1}` to the room, including the sender. |
| `{"v":2,"type":"horn"}` | During countdown or racing, an unfinished driver can honk once per 60 simulation ticks. The server broadcasts `{"v":2,"type":"horn","id":1}` only to that room. |
| `{"v":2,"type":"reset"}` | During a race, recover at the last validated checkpoint with a two-second penalty. |
| `{"v":2,"type":"rematch"}` | In results, the host returns everyone to the lobby with the same selections. All ready flags clear. |
| `{"v":2,"type":"leave"}` | At any time after joining, release the seat, invalidate the token and close normally. |

Use the IDs in [cars.json](../server/data/cars.json) and
[tracks.json](../server/data/tracks.json). Godot loads both files and Go embeds
them at build time. Rebuild both when changing the catalog.

## Drive and read snapshots

The phase sequence is `lobby → countdown → racing → results → lobby`.
New joins are allowed only in the lobby. The server advances at 60 Hz and
sends a full `race` every third tick during countdown and racing, normally
20 Hz. Phase and roster changes send an immediate `room` followed by the
current `race` if one exists. Multiple snapshots can have the same tick.

The countdown starts at tick 0 with `time_ms = -3000`. At tick 180 the server
enters `racing` with `time_ms = 0`. The first movement occurs on tick 181.
Send a fresh set of controls every three ticks while driving, even if unchanged.

```json
{"v":2,"type":"input","seq":23,"throttle":0.95,"steer":-0.32,"handbrake":true}
```

- `seq` is a strictly increasing integer from 1 through 2147483647. Each
  car's snapshot echoes its last accepted sequence, initially 0. The server
  ignores older and duplicate input. Resume clears that driver's server-side
  sequence and controls. A new race starts with fresh sequences for all seats.
- Both axes range from −1 to 1. Positive throttle accelerates forward,
  negative throttle brakes into reverse and positive steering turns right.
  `handbrake` is a boolean.
- The server keeps the latest input and clears it after 18 ticks without an
  update (300 ms). It ignores input outside a race or after a car finishes.
  Countdown inputs can update the held controls but cannot move a car.
- `reset` follows the recovery rules below. Repeated requests within 120 ticks
  of recovery and requests outside `racing` have no effect.
- Play the local horn immediately and ignore the broadcast for your own ID.
  Resolve a remote horn from the driver's car and position. The server ignores
  repeated honks during the cooldown, including after a reset or reconnect.

The first grid snapshot for the example room is shown below. `time_ms` is
the elapsed simulation time relative to the green light. `remaining_ms` counts
down to the start, then to the race deadline, and is zero during results.

```json
{
  "v":2, "type":"race", "phase":"countdown", "tick":0,
  "time_ms":-3000, "remaining_ms":3000,
  "cars":[
    {
      "id":1, "seq":0, "x":-2.1, "y":0, "z":5, "vx":0, "vy":0, "vz":0,
      "pitch":0, "air":0, "fall":0, "offroad":false, "gate":0,
      "yaw":0, "yaw_rate":0, "steer":0, "mass":1.1, "spin":0,
      "stun":0, "protect":0, "crash":0, "drifting":0, "braking":false,
      "hits":0, "drift":0, "lap":1, "checkpoint":0, "progress":0,
      "place":1, "penalty_ms":0, "finish_ms":0
    },
    {
      "id":2, "seq":0, "x":2.1, "y":0, "z":5, "vx":0, "vy":0, "vz":0,
      "pitch":0, "air":0, "fall":0, "offroad":false, "gate":0,
      "yaw":0, "yaw_rate":0, "steer":0, "mass":1.4, "spin":0,
      "stun":0, "protect":0, "crash":0, "drifting":0, "braking":false,
      "hits":0, "drift":0, "lap":1, "checkpoint":0, "progress":0,
      "place":2, "penalty_ms":0, "finish_ms":0
    }
  ]
}
```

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

### Motion, contacts and prediction

- `x`, `y` and `z` are meters at the base of the car. `vx`, `vy` and `vz` are
  meters per second. The XZ forward vector is `(-sin(yaw), -cos(yaw))`.
  Positive `yaw` turns left and positive `pitch` raises the nose. Both are
  radians. Driver-controlled rotations use `yaw_rate`. Add `spin` from a
  collision or fall to get the total rotation in radians per second.
- Car contacts use 4.1 m by 2.1 m capsules and a relative `mass` multiplier.
  Cars can pass over one another when more than 1.55 m apart vertically.
  A closing speed of at least 3 m/s between unprotected cars gives the
  driver with greater incoming momentum along the collision normal a `hits`
  credit. Both receive an impact and 0.5 seconds of protection. `crash` is
  visual intensity from 0 to 1. `stun` and `protect` are seconds remaining.
- [OnlineRace](../client/driving/online_race.gd) predicts the local car,
  grass, launches and falls at 60 Hz. Replace the prediction with each new
  server state, discard acknowledged inputs and replay the remaining ticks.
  Smooth small errors in the rendered pose. The client retains up to 24 pending
  ticks and stops predicting after 15 ticks (250 ms) without updates. Car
  contacts and scoring come from the server.
- Render opponents from timestamped snapshots. Adjust the playback delay
  between 3 and 8 simulation ticks to absorb uneven packet arrival. Coast
  for up to 6 ticks (100 ms) if the next snapshot is late.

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
Gravity is 20 m/s². `air` measures seconds since launch and returns to zero
on landing. Steering can adjust yaw in the air. Horizontal momentum carries
the car across the gap. Throttle and brakes resume on landing.

To clear a gap, the car's base must reach the bank at or above road height.
Interpolate its elevation at the instant it crosses the edge between ticks.
A low jump falls under gravity and bounces off the cliff face if it reaches
the bank. Creeping off the lip, crossing on grass and reversing off the
far bank all start a fall immediately.

Each edge has a 2.6 m grass shoulder. `offroad` indicates reduced acceleration
and extra drag there. Losing support beyond the grass starts a tumble.
`fall` counts seconds of irreversible free fall and triggers automatic
recovery at 1.35 seconds. Falling cars cannot score gates or collide.

Automatic and manual recovery stop the car at the most recently cleared
ring and face it along the circuit. Before crossing the start, the recovery
point is five meters behind it. Each recovery adds 2000 ms to `penalty_ms`
and grants 1.25 seconds of impact protection. Car contacts are disabled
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

The initial deadline is 240 seconds per lap. The first finish caps the
remaining race at 30 seconds. Results begin when all cars have finished or
retired. `finish_ms` is 0 while active, −1 for a DNF and otherwise the final
time **including penalties**. The server ranks finishers by adjusted time,
then active cars by progress, then DNFs by progress. Lower seat ID breaks
ties. Results stay available until rematch or room removal.

## Reconnect or leave

An unexpected disconnect reserves the seat for 30 seconds. The server marks
the driver offline, releases their inputs, slows their car and excludes it
from car contacts. The clock keeps running. Send `resume` on a new socket
using the last welcome token. A valid token also permits takeover while the
old socket still appears live. The old socket receives close code 4001.
In the lobby both disconnect and takeover clear the driver's readiness.
The driver must confirm the latest settings again.

[GameSession](../client/network/game_session.gd) polls queued messages first.
During countdown or racing, four seconds without a new race frame starts a
resume attempt. The same limit applies while waiting for the first results
frame. The lobby and a completed scoreboard can remain idle indefinitely.
Keep the last frame during an outage. Allow eight seconds per connection
attempt and retry for up to 25 seconds, starting at 500 ms and doubling to
four seconds with 0–250 ms of jitter. Resume sends the current state directly.
Discard pending prediction on disconnect. Replay an unconfirmed garage choice
only if that seat returns to the lobby with a different selection.

An explicit `leave` or expired reservation removes the token. During a race,
the roster keeps the departed driver's name, car, paint and final stats through
results. An unfinished driver receives a DNF. The server removes an empty room
once no connected or reserved seats remain. Rooms and tokens exist only in
memory and disappear on server restart.

## Errors and connection limits

A `notice` rejects an action and keeps the connection open. Possible codes are
`host_only`, `players_needed`, `not_ready`, `wrong_phase`, `invalid_car`,
`settings_changed` and `invalid_track`. Invalid lap counts in a settings
change produce `invalid_track`. A ready command with stale or missing
settings produces `settings_changed`. Show the latest room and wait for
the driver to confirm it.

```json
{"v":2,"type":"notice","code":"not_ready"}
```

A rejected opening, invalid message or rate violation sends `error` and closes
with 1008. The close reason repeats the code because Godot may receive the
close before reading the final text message. Handle either path once.

```json
{"v":2,"type":"error","code":"room_not_found"}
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
| Upgrades per IPv4 address or IPv6 /64 | 32 simultaneous sockets and 1 new upgrade per second with a burst of 16. Excess requests receive HTTP 429. |
| Global capacity | Defaults are 512 sockets, 128 rooms and 8 seats per room. Socket exhaustion or draining returns HTTP 503. Configurable room size is 2–8. |
| Incoming messages | Maximum 1024 bytes each. All messages share 35 per second with a burst of 35. Non-input commands also share 8 per second with a burst of 16. |
| Outgoing messages | Each client has a 32-message queue and a five-second write deadline. Keep polling while connected. |
| Heartbeat | The server sends a WebSocket ping every 15 seconds and allows eight seconds for the pong. No application heartbeat is required. |

## Check protocol changes

Keep the [Go decoder](../server/protocol.go), [Godot validator](../client/network/lobby_protocol.gd)
and examples in sync. Bump the version for incompatible changes. After importing
the project, run `go -C server test ./...` with `GODOT_BIN` pointing to the
Godot console executable to include [handling parity](../server/parity_test.go).
With a local server running, use
`godot --headless --path . --script res://tests/online_race.gd` to drive two
clients through a full lap, contact, recovery, matching standings and rematch.
