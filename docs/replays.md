# Slimmy Drift replays

Use **Replays** to review saved races. The player can seek, change cameras,
switch drivers and adjust playback speed. See the [playback controls](play.md#save-and-share-a-replay)
or [race Bean and Nia's recorded laps](sharing.md#try-the-trailer-lap).
Late spectators can save a partial replay beginning at the first observed
race sample. Free practice has no recording.

The `.sdr` file travels independently of the room server. Sharing a file
shares driver names, cosmetics, driving history and the UTC recording date.
A [Workshop](circuits.md#track-workshop) replay also carries the circuit
code. Room codes, resume tokens, licenses, latency samples, crew calls and
microphone audio stay out of the file. Horn markers trigger local sound
effects. The SHA-256 checksum detects corruption but cannot authenticate a
race. Playback cannot change a result or earn career progress.

## Capture and highlights

The [recorder](../client/replay/tape.gd) accepts the same race snapshots
locally and online. It keeps one sample per six simulation ticks (10 Hz)
plus the exact final result. A final update at an existing tick replaces
that sample. Seeking uses binary search and interpolates poses, including
the shortest yaw arc. Across a recovery or a network gap over 350 ms,
playback holds the previous pose until the next sample.

The [highlight selector](../client/replay/reel.gd) builds a reel of up
to four moments from the recording. A new hit credited by the simulation
can nominate a nearby impacted car for **Crash Cam**. Falling within 2.5 s
raises its priority. **Photo Finish** looks for finishers within 500 ms,
preferring the battle for first. It skips Sudden Death. **Off the Map**
and **Big Air** look for long falls and flights away from other highlights.
The [replay director](../client/replay/director.gd) slows each shot near
the action. The file stores only the crash marker. Other shots come from
the sampled race.

## Storage and import

The [library](../client/replay/library.gd) stores up to 24 local entries
within a 96 MiB total budget. When it fills, export anything you want
to keep and delete local entries to make space. Importing the same
bytes twice selects the existing entry. Replays are separate from
[profile backups](play.md#move-your-save).

The decoder resolves a built-in circuit ID or validates the complete
[`SD6` track code](protocol.md#workshop-circuits). It checks the
direction-specific layout fingerprint and model IDs before accepting
the recording. It rejects unknown versions, truncation, invalid metadata
and impossible row sizes. It checks grounded poses against the road and
shortcuts, bounds airborne travel and validates motion, recovery jumps
and timestamps. It never loads Godot objects, resource paths or executable
content from a replay.

## SDR2 format

All multibyte integers are little-endian. The body is uncompressed with a
hard 8 MiB file limit, 1–10 cars and 1–5 laps. A race lasts up to 360 seconds
per lap. Playable files contain 2–18,002 rows. A complete 30-minute race with ten cars
fits in the limit.

| Header offset | Bytes | Meaning |
| --- | ---: | --- |
| 0 | 4 | ASCII `SDR2` |
| 4 | 4 | Unix timestamp in seconds, UTC |
| 8 | 2 | Row count |
| 10, 11 | 1 each | ASCII lengths of circuit ID or Workshop code and layout `record_id` |
| 12 | 1 | Low byte of the [modifier mask](protocol.md#race-modifiers) |
| 13–15 | 1 each | Laps, car count, crash highlight car ID (zero if absent) |
| 16 | 4 | Signed crash highlight time in milliseconds, −1 if absent |
| 20 | 1 | High byte of the modifier mask |

The two ASCII strings immediately follow the 21-byte header. Each car then has
four one-byte fields (ID, paint, name length in Unicode scalar values,
model ID length in bytes), a 32-bit field for the [30-bit cosmetic
style](../client/game/driver_style.gd), the driver name as
UTF-32LE without a byte order mark and the ASCII model ID. Names may
combine up to three crew members and are capped at 64 characters. The
roster stores starting models. **Musical Cars** derives the current
model from starting order and lap. Weather and course obstacles use
elapsed race time, so seeking does not rerun the driving simulation.

Each row begins with elapsed milliseconds since green as a 32-bit
unsigned integer and a 16-bit horn mask. Bit zero denotes the first car in
roster order. The row continues with one 44-byte record per car in that
same order, regardless of current place.

| Car offset | Encoding | Meaning |
| --- | --- | --- |
| 0–5 | 3 × i16 | X, Y, Z position in 0.02 m units |
| 6–11 | 3 × i16 | X, Y, Z velocity in 1/256 m/s units |
| 12–15 | 2 × i16 | Yaw and pitch in 0.0001 radian units |
| 16–19 | 2 × u16 | Air and fall time in milliseconds |
| 20–22 | u8, i8, u8 | Impact, steering and drift intensity scaled by 255, 127 and 255 |
| 23 | u8 | Braking, off-road and handbrake in bits 0–2. Bits 3–7 hold the Explosive Horn pulse age. |
| 24–27 | 4 × u8 | Lap, next gate, last checkpoint and place |
| 28–29 | u16 | Recoveries |
| 30–33 | i32 | Finish milliseconds, 0 while racing or −1 for DNF |
| 34–39 | u16, u32 | Credited hits and drift score |
| 40–43 | u16, i8, u8 | Progress in 0.0001 laps, throttle scaled by 127, protection in hundredths of a second |

For **Explosive Horn**, the upper five bits of byte 23 are zero for no
pulse or 1–30 for ages 0–29 simulation ticks. The separate horn mask in
the row records the sound even when the pulse is recharging.

The last 32 bytes hold the raw SHA-256 digest of all preceding bytes.
See [the format tests](../tests/tape.gd) for a complete example and malformed
files that must fail even after recomputing a valid checksum.

## SDR1 format

The v0.6 reader also accepts v0.5 `SDR1` files for the 12 original circuit
layouts in either direction. The 20-byte header ends after the crash
timestamp, with the full 8-bit modifier mask at byte 12. Roster and row
sizes are unchanged. The upper five bits of car byte 23 are zero. The
reader compares the layout ID against the v0.5 fingerprints in
[`LEGACY_LAYOUTS`](../client/replay/tape.gd). New exports always write
`SDR2`, including when sharing a previously imported `SDR1` run.
