# Slimmy Drift replays

From home, open **Studio → Replays** to watch a saved race or
[race a friend’s ghost](sharing.md#try-the-trailer-lap). Choose
**Studio → Track workshop** to [build a circuit](circuits.md#track-workshop).

| Open Studio from home | Find a saved run in Race replays |
| :---: | :---: |
| [![Studio with Replays and Track workshop](media/studio-v09.jpg)](media/studio-v09.jpg) | [![A saved race selected in the replay library](media/library-v09.jpg)](media/library-v09.jpg) |

## Watch a race

On the [results screen](play.md#save-and-share-a-replay), choose
**Watch replay** to open the player straight away.
Use **Save replay** to keep a copy on this device. If you joined late,
**Watch partial** starts with the first sample you received. Free practice
has no recording.

The library shows four races per page, newest first. Use the arrows or
controller shoulder buttons to turn the page. Pick a circuit thumbnail
by its UTC save or import time. The preview shows the duration, lap
count, number of cars, event and modifiers. Choose **Watch replay**.

- Drag the timeline to seek. Press **Space** to pause or resume. Use
  **J / L** or **−5 s / +5 s** to skip five seconds in either direction.
- Tap **1×** to cycle through 2×, 4×, quarter speed and half speed.
  The camera button cycles through **Chase**, **Orbit** and **Drone**.
- In a race with several drivers, switch cars with **‹ Car / Car ›**
  or the controller shoulder buttons.
- Press **Studio** in the player to [edit the camera](#replay-studio),
  [inspect a hit](#inspect-a-hit) or [drive the approach again](#try-a-different-line).

[Export a replay](sharing.md#save-and-share-a-race) to let a friend
choose their own view. For a video they can play outside the game,
[export a clip](#export-a-clip) on desktop.

### What a replay contains

The `.sdr` file travels independently of the room server. Sharing a file
shares driver names, cosmetics, driving history and the UTC recording date.
A [Workshop](circuits.md#track-workshop) replay also carries the circuit
code. Room codes, resume tokens, licenses, latency samples, crew calls and
microphone audio stay out of the file. Horn markers trigger local sound
effects. The SHA-256 checksum detects corruption but cannot authenticate a
race. Playback cannot change a result or earn career progress.

## Replay Studio

During playback, **Studio** pauses the action and opens five tabs.
Use **Fly** to move freely, **Path** for a camera move, **Photo** for
lighting, **Save** for framing and exports, or **Hits** to study a crash.
The timeline stays at the bottom. **Hide UI** clears the panels and
**Show UI** brings them back. **Done** closes the editor while keeping
the current view. Select the camera button beside playback speed to
return to Chase.

| **Camera path** · Two saved poses | **Save** · Portrait framing |
| :---: | :---: |
| [![A camera move with two keyframes at Tidepool Bay](media/studio-path-v07.jpg)](media/studio-path-v07.jpg) | [![The vertical crop guide beside replay export controls](media/studio-save-v07.jpg)](media/studio-save-v07.jpg) |

### Fly and step through contact

Choose **Fly free** and drag the scene to aim. Use the movement and zoom
buttons, or use **W A S D** to move, **Q / E** for height and **Shift**
to move faster. A gamepad's left stick moves and the right stick aims.
**Aim at car** brings the selected driver back into view.

Tap **‹ Frame** or **Frame ›** to pause on the previous or next recorded
sample. The comma and period keys do the same in a full replay, even
with Studio closed. A typical step is 100 ms. The buttons follow the
actual recording through network gaps and the final short interval.

### Set a camera path

1. Find a good angle, then select **Path → Add key**.
2. Seek to another time. Fly to a new position and aim or zoom.
3. Add another key and select **Run path**. Playback moves between your
   poses and pauses on the last key.

With **Path** open, yellow triangles below the timeline mark your keys.
Use **‹ Key** and **Key ›** to revisit a pose. Adding a key at the same
timestamp replaces it. Use **Delete key** to remove that pose. Up to 24
keys stay in the current replay session. Save a video before you leave
to keep the move. Editing never rewrites the original recording.

### Photo mode

**Photo** adds warm, cool or rim lighting to the existing scenery.
Adjust exposure with **EV −** and **EV +**. Cycle **Blur** to soften
nearby and distant objects. Focus follows your selected car until you
choose a manual distance with **Nearer** or **Farther**. Select the
distance to switch back to automatic focus. **Reset look** restores the
original lighting, exposure, blur and focus.

| **Photo** · Focus on one driver | **Saved image** · Controls hidden |
| :---: | :---: |
| [![Studio adding warm light and focus to the blue bajaj](media/studio-photo-v07.jpg)](media/studio-photo-v07.jpg) | [![Exported image of the race at Tidepool Bay](media/studio-export-v07.jpg)](media/studio-export-v07.jpg) |

**Photo → Save photo** and **Save → Save PNG** both render a clean
image without controls. The Web build requests a download.
Native builds use the system file picker when available. If the device
has no supported file picker, hide the controls and use a screenshot.

### Inspect a hit

Open **Hits** and use **‹ Hit** or **Hit ›** to visit a crash, lost wheel,
roll or fall. **Watch cut** lines up both bumpers for a slow-motion pass.
Pause with **Space** to inspect a frame. **Show data** marks the estimated
direction on a car diagram and displays speed before and after, closing
speed when another racer can be identified, and the game's impact strength.
**Δv** measures the change in velocity over the displayed interval, including
a change of direction. A 100% impact means maximum game strength. The
recording cannot measure real-world force or reconstruct an exact contact
point between samples. Direction can be unclear after a network gap.

**Compare** follows a second driver at the same instant. Use the playback
car arrows to change the left view and **Other car ›** to change the
right when there are three or more drivers. Choose **Single view** to
go back. Exporting a PNG or AVI with Compare active places both cameras
side by side in landscape or stacks them in portrait.

**Save highlight card** makes a PNG from the main camera. The card shows
the car model, circuit, timestamp and performance. Within 700 ms of an
inspected driver's hit it can show the contact figures. Driver names and
editor panels stay out of the image.

| **Hits** · Inspect the collision | **Highlight card** · Share a PNG |
| :---: | :---: |
| [![A rear impact measured at Tidepool Bay](media/studio-cut-v08.png)](media/studio-cut-v08.png) | [![Exported card with car, time and collision stats](media/studio-card-v08.png)](media/studio-card-v08.png) |

### Try a different line

Find a crash or pause anywhere in the recording. Choose the car you want
and select **Hits → What If?**. Practice starts five seconds before the
selected moment, or at the earliest available sample if less was recorded.
A car that already finished starts from its last live section. Use your
normal keyboard, touch or controller settings to drive. You control all
six actions, even for a car that had several drivers.

Traffic follows the recording until contact. A car you bump switches to
local physics and AI, as does an identified opponent just before the original
hit. Remaining active opponents switch to AI at the end of the recording.
The [practice simulation](../client/replay/practice_run.gd) continues
through the finish or practice timeout. It restores the road, car condition,
timed weather and recorded Director incidents. It's a driving exercise.
Private missions, crew duties, event scoring and final standings stay in
the original race. The sampled poses cannot reconstruct every steering or
suspension input in between.

**Retry**, **Enter** or **D-pad up** repeats the take. Choose **Studio**,
**Escape** or **Start** to return to the same playhead and cameras.
This practice never sends input to the room, earns progress, changes a
result or replaces the saved recording.

### Export a clip

The **Save** tab controls both photo and movie framing. Choose **16:9**
for 1280 × 720 or **9:16** for 720 × 1280. Dark side guides indicate the
area outside the frame. A screen narrower than the selected ratio shows
less of the scene at the sides than the resulting file.

- In a native desktop build, choose **5**, **10**, **15** or **30 seconds**
  and select **Export AVI**. The clip starts at the playhead, or the first
  camera key when Path is active. It uses the selected playback speed
  and stops at the chosen length, final key or end of the recording.
- **Crash reel** finds up to five distinct impacts, exits, flips and loose
  wheels. Playback slows near each incident. **Reel to AVI** exports that
  edit directly. A quiet race may have no qualifying moment.
- **Auto vertical clip** chooses a portrait edit from the strongest
  incidents, long jumps and close finishes. It falls back to a peak-speed
  shot of your selected driver. It always uses one camera.
- **Audio on** adds a 48 kHz, 16-bit stereo soundtrack from car engines,
  skids, horn cues and impacts. Select **Muted** for a silent video.
  The [offline mixer](../client/replay/film_audio.gd) uses only game samples.
  Voice chat, microphones, system audio and music stay out of the clip.
- Video exports use **Motion JPEG AVI** at **24 fps**. They contain
  the rendered world without controls, name tags or overlays.
  The desktop writer streams to a temporary file beside the destination
  and caps each video at 30 seconds and 256 MiB. Watch the progress bar
  during export or press **Cancel** to remove the unfinished copy.
  A shorter clip uses less storage.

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

The Studio crash reel separately scores sudden impacts, wheel loss,
rolls and falls. It favors an incident that sends a car off the road,
keeps adjacent cuts at least 3.15 seconds apart and plays them in race
order. **Crash Court** reviews a single incident from two seconds before
to three seconds after contact, clipped to the available recording. The
normal playback controls stay available until the board returns.

## Storage and import

The [library](../client/replay/library.gd) stores up to 24 local entries
within a 96 MiB total budget. When it fills, export anything you want
to keep and delete local entries to make space. Importing the same
bytes twice selects the existing entry. Replays are separate from
[profile backups](play.md#move-your-save).

The decoder resolves a built-in circuit ID or validates the complete
[`SD6` or `SD8` track code](protocol.md#workshop-circuits). It checks the
direction-specific layout fingerprint and model IDs before accepting
the recording. It rejects unknown versions, truncation, invalid metadata
and impossible row sizes. It checks grounded poses against the road, shortcuts or event platform,
bounds airborne travel and validates motion, recovery jumps
and timestamps. It never loads Godot objects, resource paths or executable
content from a replay.

The longest `SD8` blueprint takes 207 characters. Its local filename uses
a short `ws8_` prefix and the first 32 hexadecimal digits of the blueprint’s
SHA-256 digest. Ghost paths and best-time keys use the same identifier.
The library reads the bounded header and code for a list preview. The
complete code and the recording checksum stay in the replay.

## SDR4 format

All multibyte integers are little-endian. The body is uncompressed with a
hard 16 MiB file limit, 1–10 cars and 1–5 laps. SDR4 accepts up to 30 minutes
for any lap count, including [custom clocks](presets.md#grid-and-timers).
Older formats retain the 360-second-per-lap bound. Playable files contain
2–18,002 rows. A complete 30-minute race with ten cars fits in the limit.

| Header offset | Bytes | Meaning |
| --- | ---: | --- |
| 0 | 4 | ASCII `SDR4` |
| 4 | 4 | Unix timestamp in seconds, UTC |
| 8 | 2 | Row count |
| 10, 11 | 1 each | ASCII lengths of circuit ID or Workshop code and layout `record_id` |
| 12 | 1 | Low byte of the [modifier mask](protocol.md#race-modifiers) |
| 13–15 | 1 each | Laps, car count, crash highlight car ID (zero if absent) |
| 16 | 4 | Signed crash highlight time in milliseconds, −1 if absent |
| 20–24 | 5 | Modifier bits 8–41 in little-endian order, remaining high bits zero |
| 25 | 1 | Event index in [`Events.IDS`](../client/driving/events.gd), zero for Circuit |

The two ASCII strings immediately follow the 26-byte header. Each car then has
four one-byte fields (ID, paint, name length in Unicode scalar values,
model ID length in bytes), a 64-bit field for the [53-bit cosmetic
style](../client/game/driver_style.gd), 32-bit total distance in meters,
the driver name as
UTF-32LE without a byte order mark and the ASCII model ID. Names may
combine up to three crew members and are capped at 64 characters. The
roster stores starting models. **Musical Cars** derives the current
model from roster order and lap. Weather and course obstacles use
elapsed race time, so seeking does not rerun the driving simulation.

Each row begins with elapsed milliseconds since green as a 32-bit
unsigned integer and a 16-bit horn mask. Bit zero denotes the first car in
roster order. Next is a 16-byte Race Director block. The first four bytes
are seat ID (0 for automatic), points, incident index plus one in
[`Disasters.IDS`](../client/game/disasters.gd) (0 for none) and a presence
flag. The following three unsigned 32-bit fields are the start, end and
next available ticks. An absent block is all zero. After this 22-byte row
header comes one 90-byte record per car in roster order.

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
| 44–46 | 3 × u8 | Tune, flat wheel in bits 0–2 plus event role in bits 3–7, detached wheel |
| 47–49 | 3 × u8 | Fuel in half units, burst ticks, tow target in bits 0–4 plus road shrink step in bits 5–7 |
| 50–53 | u32 | Event points or meter in bits 0–20 and service ticks in bits 21–31 |
| 54–57 | u32 | Event deadline in bits 0–17, cooldown in 18–26, view + 1 in 27–28, automatic driving in 29, opposite direction in 30, bit 31 zero |
| 58–60 | i16, i8 | Roll in 1/5000 radians, steering pull in 1/500 units |
| 61–63 | 3 × u8 | Engine heat, tyre temperature and wear in half units |
| 64–69 | u8, u8, u16, u8, u8 | Slime, pit time, drift chain, dirt and draft ticks |
| 70–79 | u16, 3 × i16, u8, u8 | Debris lifetime, XYZ in 0.02 m units, type and towing ticks |
| 80–89 | u16, 3 × i16, 2 × i8 | Trail lifetime, XYZ in 0.02 m units and forward vector scaled by 127 |

A zero lifetime means the corresponding prop is absent.
For **Explosive Horn**, the upper five bits of byte 23 are zero for no
pulse or 1–30 for ages 0–29 simulation ticks. The separate horn mask in
the row records the sound even when the pulse is recharging.

The last 32 bytes hold the raw SHA-256 digest of all preceding bytes.
See [the format tests](../tests/tape.gd) for a complete example and malformed
files that must fail even after recomputing a valid checksum.

## SDR3 format

The v0.7 format has a 24-byte header with modifier bits 8–31 at bytes
20–22 and the event at byte 23. Styles occupy 52 bits, distance is absent
and a six-byte row header holds time and horns. Each car occupies 90 bytes.
Bytes 44–49 are tune, flat wheel, lost wheel, opposite direction, event
role and road shrink step. Bytes 50–57 hold two unsigned 32-bit fields
for score and deadline. Byte 79 is padding. The reader checks the v0.7
layout fingerprint before upgrading any row.

## SDR2 format

The reader accepts v0.6 `SDR2` files with a recognized layout fingerprint
from [the 18 earlier circuits](../client/game/legacy_courses.gd) or a matching Workshop
course. The header ends after byte 20 with a 16-bit modifier mask split
between bytes 12 and 20. The style is a 32-bit field using the low 30 bits.
Car records end at byte 43. Newer fields start at zero on import.

## SDR1 format

The reader also accepts v0.5 `SDR1` files for the 12 original circuit
layouts in either direction. The 20-byte header ends after the crash
timestamp, with the full 8-bit modifier mask at byte 12. Roster and row
sizes match SDR2. The upper five bits of car byte 23 are zero. The
reader compares the layout ID against the v0.5 fingerprints in
[`LEGACY_LAYOUTS`](../client/replay/tape.gd). New exports always write
`SDR4`, including when sharing a previously imported `SDR1`, `SDR2` or `SDR3` run.
