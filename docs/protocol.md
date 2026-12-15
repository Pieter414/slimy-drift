# Slimmy Drift multiplayer protocol v5

Each game client owns one WebSocket and controls one seat. The Go server owns
the room, clock, cars, collisions, checkpoints and results. Clients send driving
inputs and render the latest server state. The host can configure and start a
race. A host change has no effect on the simulation.

Use the same release on the client and server so prediction matches the
authoritative physics. Slimmy Drift 0.5.0 uses **protocol 5**. Older clients
receive `version_mismatch`. The room includes bot and championship settings,
race modifiers, spectator reservations and per-seat cosmetics. The server
also owns votes, mid-race role changes, crew calls and the final award totals.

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
{"v":5,"type":"create","name":"Lime","car":"grt","paint":0,"style":0}
{"v":5,"type":"join","name":"Boba","code":"ABCD23","car":"bison","paint":4,"watch":true}
{"v":5,"type":"resume","token":"<private-token>"}
```

- `name` is 1–16 printable Unicode code points after trimming. Names can repeat.
- `code` is a six-character invite drawn from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`.
  The server trims whitespace and converts the code to uppercase.
- `car` and `paint` are optional on `create` and `join`. Defaults are `grt`
  and the chosen car's paint. Paint indices range from 0 to 8.
- Optional `style` is a 29-bit unsigned integer from 0 to 536870911,
  initially 0. See [driver_style.gd](../client/game/driver_style.gd).
  Starting at bit zero, the fields are hat (3 bits), face (2), glasses (2),
  livery (3), decal (2), number (7), smoke (3), skid (3) and horn (4).
  Cosmetics never affect driving stats.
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
{"v":5,"type":"welcome","id":1,"token":"<private-token>"}
```

## Manage the room

A `room` message replaces the entire roster and settings. This example shows
two players ready in Classic. Each `id` identifies a seat and its `team`
identifies the car. Seat IDs range from 1 to 20 and may have gaps.

```json
{
  "v":5, "type":"room", "code":"ABCD23", "capacity":10, "host":1,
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
| `{"v":5,"type":"car","car":"sprint","paint":1,"style":12}` | Changing car, paint or style in the lobby clears that driver's ready flag. Omit paint for the model default. Omit style to keep the current style. |
| `{"v":5,"type":"settings","track":"grove","laps":2}` | The host chooses a circuit and 1–5 laps in the lobby. A change clears everyone's ready flag. |
| `{"v":5,"type":"rules","mode":"pairs","adaptive":true,"revision":0}` | The host sets the car sharing mode and adaptive racing together in the lobby. |
| `{"v":5,"type":"options","bots":3,"level":1,"rounds":3,"mods":5,"swap":true,"revision":0}` | The host sets grid fill, difficulty, championship length, modifiers and Hot Swap. Only `level` is optional and keeps its previous value if omitted. |
| `{"v":5,"type":"roll","revision":0}` | The host rolls a different nonzero modifier mask. |
| `{"v":5,"type":"vote","track":"random"}` | A player sets their ballot to a circuit ID or `random`. Use an empty string to withdraw. |
| `{"v":5,"type":"tally","revision":0}` | The host applies the winning ballot and clears the votes. |
| `{"v":5,"type":"restart","revision":0}` | In the lobby, the host resets the current championship and ballots. |
| `{"v":5,"type":"ready","ready":true,"track":"tide","laps":3,"revision":0}` | Everyone, including the host, acknowledges the exact circuit, lap count and revision on screen. Send `ready:false` to withdraw, with no settings required. |
| `{"v":5,"type":"start"}` | The host starts when all human seats are online and ready. At least two human seats or one human plus a bot are required. |
| `{"v":5,"type":"wave"}` | The server broadcasts `{"v":5,"type":"wave","id":1}` to the room, including the sender. |
| `{"v":5,"type":"horn"}` | During countdown or racing, an unfinished driver can honk once per 60 simulation ticks. The server broadcasts `{"v":5,"type":"horn","id":1}` only to that room. |
| `{"v":5,"type":"call","cue":"left"}` | During countdown or racing, an unfinished shared car can exchange `left`, `right`, `go` or `brake`. Only its connected crew, including the sender, receive `{"v":5,"type":"call","id":1,"cue":"left"}`. Each sender has a 60-tick cooldown separate from the horn. |
| `{"v":5,"type":"reset"}` | Only the seat with Recover can return the car to the last validated checkpoint. The race clock keeps running. |
| `{"v":5,"type":"ping","seq":71}` | Only the sender receives `{"v":5,"type":"pong","seq":71}`. The game measures round-trip time with a separate sequence from driving input. |
| `{"v":5,"type":"rematch"}` | In results, the host returns everyone to the same lobby, advances the championship if active, increments `revision` and clears all ready flags. |
| `{"v":5,"type":"leave"}` | At any time after joining, release the seat, invalidate the token and close normally. |

Use the IDs in [cars.json](../server/data/cars.json) and
[tracks.json](../server/data/tracks.json). Godot loads these and the matching
[reverse routes](../server/data/reverse.json). Go embeds them at build time.
Rebuild both when changing the catalog.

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

Rematch after a nonfinal round advances the counter and draws an unplayed
circuit. The host can override it or tally a vote. The final rematch,
changing `rounds` or an explicit `restart` resets scores and history. A
departing player's score expires with their lobby seat, or at rematch if
they left during a race. A later occupant starts with zero.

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
{"v":5,"type":"crew","revision":1,"assignments":[{"id":1,"team":2,"controls":50},{"id":2,"team":2,"controls":13}]}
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

## Drive and read snapshots

The phase sequence is `lobby → intro → countdown → racing → results → lobby`.
Only the starting grid can drive. The server advances at 60 Hz and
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
{"v":5,"type":"input","seq":23,"throttle":0.95,"steer":-0.32,"handbrake":true}
```

- `seq` is a strictly increasing integer from 1 through 2147483647 per seat.
  The twenty entries in `acks` echo the last accepted sequence at index
  `id - 1`, initially 0. The car's `seq` echoes the captain's entry or 0 for
  a bot. The server
  ignores older and duplicate input. Resume clears that driver's server-side
  sequence and controls. A new race starts with fresh sequences for all seats.
- Both axes range from −1 to 1. Positive throttle accelerates forward,
  negative throttle brakes into reverse and positive steering turns right.
  `handbrake` is a boolean.
- The server filters each seat's input by its current action mask before
  merging the crew's controls. Brake wins over Gas and opposing turns cancel.
  Each car reports the merged `throttle`, `steering` and `handbrake` plus the
  five permitted input bits in `held` before conflicts are resolved. Recover
  is a separate command. The smoothed physical steering value is `steer`.
- The server keeps the latest input and clears it after 18 ticks without an
  update (300 ms). It ignores input outside a race or after a car finishes.
  Countdown inputs can update the held controls but cannot move a car.
- `reset` follows the recovery rules below. Repeated requests within 120 ticks
  of recovery and requests outside `racing` have no effect.
- Play the local horn immediately and ignore the broadcast for your own ID.
  Look up the sender's `team` to locate their car. The server ignores
  repeated honks during the cooldown, including after a reset or reconnect.
  Use the captain's style and model and the car's position and velocity to
  play that car's horn and engine locally. The network carries no audio samples.

The first grid snapshot for the example room is shown below. `time_ms` is
the elapsed simulation time relative to the green light. `remaining_ms` counts
down to the start, then to the race deadline, and is zero during results.

```json
{
  "v":5, "type":"race", "phase":"intro", "tick":0,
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

Combine the following bits in the room's `mods` field (0–255). The catalog
stays unchanged. A zero mask uses the standard handling described below.

| Bit | Modifier | Effect |
| ---: | --- | --- |
| 1 | Black Ice | Grip multiplier drops from 1 at 9 m/s to 0.18 at 16 m/s. |
| 2 | Low Gravity | Airborne gravity falls from 20 to 11 m/s². The force on road grades stays the same. |
| 4 | Bumper Cars | Triples hard impact impulses and side shove. After impact, cap horizontal speed at 65 m/s. |
| 8 | Tiny Trouble | Scale car size, collision capsules and vertical clearance by 0.62. |
| 16 | Random Garage | Draw shuffled car models without replacement for the grid, using their default paints. Use the actual captain and bot selections sent with the intro. Lobby selections return on rematch. |
| 32 | Sudden Death | Every 1,800 ticks after green, eliminate the last active car until a sole survivor wins. A finish across the line stops elimination first. No effect with only one car. |
| 64 | Reverse Circuit | Use the reverse course with the same ID, opposite grid heading and separately generated ramp approaches. |
| 128 | Unstable Weather | Change weather every 900 ticks according to the race clock. |

For Unstable Weather let `k = max(0, tick - 540)` and `t = k / 60` seconds.
The stage is `(floor(k / 900) + 1) % 5`. Values 0–4 mean clear, rain, snow,
fog and wind, so each race starts in rain. Rain and snow reduce grip to
0.85 and 0.68 respectively, using the same linear 9–16 m/s speed range
as Black Ice. Grip multipliers stack. In wind, apply XZ acceleration of
`(1.14 × sin(1.25 × t), 0.84 × cos(0.9 × t))` m/s² on the ground,
scaled by `clamp((speed - 4) / 8, 0, 1)`. Fog affects visibility only.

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
  contacts and scoring come from the server. Use the local seat's acknowledgement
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
  This visual adjustment never changes collision or scoring data.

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

Each edge has a 2.6 m grass shoulder. `offroad` indicates reduced acceleration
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

Each car in a `results` race snapshot includes six additional integer fields.
Rely on these server totals even after a disconnect or spectator join.

| Field | Meaning |
| --- | --- |
| `contacts` | Hard impacts as either attacker or victim. `hits` counts only attacks. |
| `victims` | Falls by this car within 150 simulation ticks of being rammed. |
| `airtime_ms` | Accumulated flight time excluding falls. |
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

## Reconnect or leave

An unexpected disconnect reserves the seat for 30 seconds. The server marks
the driver offline and releases their inputs. The current role's `controls`
stay in the roster even while offline. Distribute missing actions in ascending
bit order, cycling through connected teammates in ascending seat order.
Restore the current role masks when everyone returns. Newly acquired actions
require fresh input. With nobody online the car slows and skips car contacts.
An offline captain's ID still identifies the car. Its model, paint and style
stay fixed. Hot Swap continues rotating the base roles on schedule, then
redistributes any offline members' actions. A returning member takes the
current role, even if a lap ended during their absence.
The clock keeps running. Send `resume` on a new socket
using the last welcome token. A valid token also permits takeover while the
old socket still appears live. The old socket receives close code 4001.
In the lobby both disconnect and takeover clear the driver's readiness.
The driver must confirm the latest settings again.

When an entirely offline, unfinished car reconnects during racing, it
receives 1.25 seconds of protection, including 0.75 seconds without car
contact. A car can receive this shield once every 900 ticks. A live socket
takeover or a teammate returning to an occupied car cannot trigger it.

[GameSession](../client/network/game_session.gd) polls queued messages first.
During intro, countdown or racing, four seconds without a new race frame starts a
resume attempt. The same limit applies while waiting for the first results
frame. The lobby and a completed scoreboard can remain idle indefinitely.
Keep the last frame during an outage. Allow eight seconds per connection
attempt and retry for up to 25 seconds, starting at 500 ms and doubling to
four seconds with 0–250 ms of jitter. Resume sends the current state directly.
Discard pending prediction on disconnect. Replay an unconfirmed garage choice
only if that seat returns to the lobby with a different selection.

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
`invalid_options` and `no_votes`. Invalid lap counts or invalid circuit
ballots produce `invalid_track`. A tally with no online votes returns
`no_votes`. A ready command with stale or missing settings, or a host
action with an outdated revision, produces
`settings_changed`. Show the latest room and wait for
the driver to confirm it.

```json
{"v":5,"type":"notice","code":"not_ready"}
```

A rejected opening, invalid message or rate violation sends `error` and closes
with 1008. The close reason repeats the code because Godot may receive the
close before reading the final text message. Handle either path once.

```json
{"v":5,"type":"error","code":"room_not_found"}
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
| Incoming messages | Maximum 1024 bytes each. All messages share 35 per second with a burst of 35. Non-input commands also share 8 per second with a burst of 16. |
| Outgoing messages | Each client has a 64-message queue and a five-second write deadline. Keep polling while connected. |
| Heartbeat | The server sends a WebSocket ping every 15 seconds and allows eight seconds for the pong. No application heartbeat is required. |

The client bounds its inbound WebSocket buffer to 1 MiB and 256 packets.
When several consecutive race snapshots accumulate between polls, it
applies the latest one before processing the next control or room message.
Room changes, calls and horns keep their order. The server limits the
number of network address rate-limit entries to `max(256, MAX_CONNECTIONS × 4)`.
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
to the next grid. The command starts and stops its own local server.
Run `SLIMMY_BOT_MATRIX=1 go -C server test -count=1 -run '^TestBotMatrix$' ./...`
for the optional [bot suite](../server/pilot_test.go). It drives each model
on every course, both directions and both starting lanes, then samples
modifier combinations and ten-car races with traffic.
With a local server running, use
`godot --headless --path . --script res://tests/online_race.gd` to drive two
clients through a full lap, contact, recovery, matching standings and rematch.
