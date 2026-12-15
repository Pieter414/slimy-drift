# Slimmy Drift replays

Use **Replays** to review saved races. The player can seek, change cameras,
switch drivers and adjust playback speed. A hard contact can produce a short,
slow-motion highlight. A replay started by a late spectator begins at the
first observed race sample.

The `.sdr` file travels independently of the room server. Sharing a file
shares driver names, cosmetics, driving history and the UTC recording date.
The file excludes room codes, account data, resume tokens, chat and audio.
Horn markers trigger the game's own sounds. SHA-256 detects damage. It does
not prove the race was genuine. Playback cannot change a result or earn
career progress.

The [recorder](../client/replay/tape.gd) accepts the same race snapshots
locally and online. It keeps one sample per six simulation ticks (10 Hz)
plus the exact final result. A final update at an existing tick replaces
that sample. Seeking uses binary search and interpolates poses, including
the shortest yaw arc. Recovery teleports and network gaps over 350 ms cut
directly to the next observed pose. A new hit credited by the simulation
can nominate a nearby impacted car for a highlight. Falling within 2.5 s
increases its priority.

## Storage and import

The [library](../client/replay/library.gd) stores up to 24 local entries
within a 96 MiB total budget. When it is full, export or delete old entries
before saving another. Import requires the same installed circuit layout,
direction and car definitions. The decoder resolves IDs only against the
built-in catalog and checks the recorded layout fingerprint. It rejects
unknown versions, truncation, invalid metadata and impossible row sizes.
It checks grounded poses against the installed road, bounds airborne
travel, and validates motion, recovery jumps and timestamps. Integer
fields exclude nonfinite numbers. No Godot objects, resource paths or
executable content are deserialized.

## SDR1 format

All multibyte integers are little-endian. The body is uncompressed with a
hard 8 MiB file limit, 1–10 cars and 1–5 laps. A race lasts up to 360 seconds
per lap. Playable files contain 2–18,002 rows. A complete 30-minute race with ten cars
fits in the limit.

| Header offset | Bytes | Meaning |
| --- | ---: | --- |
| 0 | 4 | ASCII `SDR1` |
| 4 | 4 | Unix timestamp in seconds, UTC |
| 8 | 2 | Row count |
| 10, 11 | 1 each | ASCII lengths of circuit ID and layout `record_id` |
| 12–15 | 1 each | [Modifier mask](protocol.md), laps, car count, highlight car ID (zero if absent) |
| 16 | 4 | Signed highlight time in milliseconds, −1 if absent |

The two ASCII strings immediately follow the header. Each car then has
four one-byte fields (ID, paint, name length in Unicode scalar values,
model ID length in bytes), a 32-bit cosmetic style, the driver name as
UTF-32LE without a byte order mark and the ASCII model ID. Names may
combine up to three crew members and are capped at 64 characters.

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
| 23 | u8 | Braking, off-road, handbrake in bits 0, 1 and 2 |
| 24–27 | 4 × u8 | Lap, next gate, last checkpoint and place |
| 28–29 | u16 | Recoveries |
| 30–33 | i32 | Finish milliseconds, 0 while racing or −1 for DNF |
| 34–39 | u16, u32 | Credited hits and drift score |
| 40–43 | u16, i8, u8 | Progress in 0.0001 laps, throttle scaled by 127, protection in hundredths of a second |

The last 32 bytes hold the raw SHA-256 digest of all preceding bytes.
See [the format tests](../tests/tape.gd) for a complete example and malformed
files that must fail even after recomputing a valid checksum.
