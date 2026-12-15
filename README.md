<h1 align="center">
  <a href="#watch-the-trailer">
    <img src="docs/media/slimmy-drift.png" width="100%" alt="Slimmy Drift — watch the gameplay trailer">
  </a>
</h1>

<p align="center">
  <strong>You steer. Your friend has the brakes. Everyone can honk.</strong>
</p>

<p align="center">
  <a href="https://github.com/slimmy-drift/slimy-drift/releases/latest"><b>Download the game</b></a> ·
  <a href="#watch-the-trailer">Watch v0.6.0 (2m 38s)</a> ·
  <a href="#full-trailer">Full trailer (9m 18s)</a> ·
  <a href="#start-playing">Quick start</a> ·
  <a href="docs/play.md#host-a-room">Host a room</a> ·
  <a href="#cross-play-and-controls">Platforms &amp; controls</a>
</p>

**Slimmy Drift** is a multiplayer drift racer with tiny cars, floppy slime
co-drivers and no guardrails. Catch your friend's slipstream, squeeze
past on the jump and hope the train’s gone by the time you land.

**24 cars · 18 circuits · 36 routes · 4-player split screen · Up to 20 friends online**

## Watch the trailer

**No Insurance · v0.6.0** &nbsp; [Full release notes](docs/releases/v0.6.0.md)

https://github.com/user-attachments/assets/8c168eb0-933a-4dd9-b4d7-1ac03b1524d6

At **0:35** a shopping cart meets a forklift. At **1:06** the driver loses
sight of the road and has to trust a friend. At **2:20** two cars cross
the line **183 milliseconds** apart.

[Watch all nine minutes](#full-trailer) ·
[Pick a chapter](docs/trailer.md) ·
[Download the new chapter (900p MP4, 191 MB)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/No-Insurance-v0.6.0.mp4)

### Try this with friends

| **Blind Driver** · “Right! My other right!” | **Explosive Horn** · Clear a lane |
| :---: | :---: |
| [![A blindfolded driver receives a Right call from a teammate](docs/media/blind-v06.jpg)](docs/play.md#share-a-car) | [![A forklift races through the neon flyovers while the horn recharges](docs/media/fork-v06.jpg)](docs/play.md#set-up-the-grid) |

- **One car, three people.** Hand one friend the steering, another the
  brakes and drift, and keep the gas and recovery button. Turn on
  **Hot Swap** to trade jobs every lap.
- **Two cars, one tether.** Combine **Shared Fate** and **Explosive Horn**.
  Honk your rival off a cliff and see how long it takes to follow them.
- **Four views, one couch.** Split a keyboard, add gamepads and race
  [side by side](docs/play.md#local-play). Switch on **Musical Cars** and
  the office chair you started in might become a school bus on lap two.
- **One player, nine rivals.** Race a full grid offline or leave the road
  to yourself and [try to beat a chair](#ghost-challenge).

| **Local play** · Four players on Sakura Ridge | **Musical Cars** · Click the chair to see lap two |
| :---: | :---: |
| [![Four players jump between the cherry trees in split screen](docs/media/split-v05.jpg)](docs/play.md#local-play) | [![The same player races a Chairman GT on lap one](docs/media/chair-v06.jpg)](docs/media/seats-v06.jpg) |

## Start playing

[**Download the latest release**](https://github.com/slimmy-drift/slimy-drift/releases/latest)
or pick a **v0.6.0** build below. Solo and local play work offline.
Online rooms need a matching [self-hosted server](#build-and-host).

| Platform | Download | Getting started |
| --- | --- | --- |
| Windows | [x64 ZIP](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/SlimmyDrift-v0.6.0-windows-x86_64.zip) | Extract everything. Keep `SlimmyDrift.exe` and its `.pck` together. |
| Linux | [x64 archive](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/SlimmyDrift-v0.6.0-linux-x86_64.tar.gz) | Extract and run `SlimmyDrift.x86_64`. |
| macOS | [App ZIP](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/SlimmyDrift-v0.6.0-macos.zip) | This build is unsigned. |
| Android | [Test APK](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/SlimmyDrift-v0.6.0-android-debug.apk) | Each build uses a fresh test key. Read the upgrade note before uninstalling. |
| Web | [Web ZIP](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/SlimmyDrift-v0.6.0-web.zip) | [Serve the files](docs/play.md#browser-preview) over HTTP locally or HTTPS online. |
| iOS | [Build guide](docs/builds.md#ios) | Export and sign on a Mac with Xcode. |

**Upgrading from v0.5.0?** Update everyone’s game and room server together.
New handling starts fresh lap records. Old replay files still play.
On Android, removing the old APK erases its local progress. Export
replays before uninstalling. From v0.6.0 onward you can also [back up
your garage, career and settings](docs/play.md#move-your-save).
The [update prompt](docs/play.md#get-updates) lets you visit GitHub,
wait until next launch or skip a version.

**First lap?** Open **How to play**, then try **Solo race → Tidepool Bay**.
Aim for the rings in order. Brake before you turn. Save speed for climbs,
watch for a green jump target and press **R** to recover at the last ring.

## Share a car

[Create a room](docs/play.md#host-a-room), send friends the server address
and six-character invite code, then pick a mode. **Classic** fits ten
drivers. **Pairs** and **Trios** fit twenty people in up to ten cars.
A group of five can race as a pair against a trio.

[![The multiplayer lobby with live signal bars, ping and ready status for each driver](docs/media/room-v06.jpg)](docs/play.md#host-a-room)

**Check everyone's connection before you start.** Each player has their own
signal bars and ping to the room server. A dropped connection shows **Lost**.
While friends are joining, hit **Practice** for a free drive together.
Everyone gets their own car until the race.

| **Pairs** · Three actions each | **Practice** · Drive while you wait |
| :---: | :---: |
| [![The host can see each crew member’s role and connection](docs/media/crew-v06.jpg)](docs/play.md#share-a-car) | [![Free driving on Swiss Cheese with three drivers and an active voice indicator](docs/media/practice-v06.jpg)](docs/play.md#practice-while-you-wait) |

Open **Edit crews** to swap people or controls. In a pair, one person
gets **Gas, Brake and Drift**. The other gets **Left, Right and Recover**.
If someone disconnects, the others cover their controls until they return.

Use the private **crew radio** to call turns, or enable [proximity
chat](docs/play.md#talk-to-nearby-drivers) and hold **V**, **D-pad up**
or **Hold to talk**. By default voice is off. Anyone listening within
60 m can hear you, including the person you're about to overtake.

<details>
<summary><strong>Hear the cars pass you in stereo (24s)</strong></summary>

https://github.com/user-attachments/assets/9ead3053-7d9e-4d65-8aa0-db978fd80c3c

</details>

## Race through a kitchen

The six new circuits each have **34 or 35 bends, five jumps and two
shortcuts**. Watch for white arrows on a mint edge. A shortcut is just
3.6 m wide. A second car on the race grid wakes up the moving hazards.

| Swiss Cheese | Rush Hour | Dragon’s Spine |
| :---: | :---: | :---: |
| [![A red train cuts across the alpine road](docs/media/train-v06.jpg)](docs/media/train-v06.jpg) | [![Three taxis cross the elevated Jakarta circuit](docs/media/crossing-v06.jpg)](docs/media/crossing-v06.jpg) | [![A boulder crashes across the cliff road](docs/media/rocks-v06.jpg)](docs/media/rocks-v06.jpg) |
| Wait for the third carriage. | Find a gap in the taxis. | Dodge the rockslide. |
| **Kitchen Disaster** | **Port Panic** | **Spaghetti Junction** |
| [![Whisks swing across a checkered kitchen floor](docs/media/mixer-v06.jpg)](docs/media/mixer-v06.jpg) | [![The cargo bridge lifts over the harbor](docs/media/crane-v06.jpg)](docs/media/crane-v06.jpg) | [![A giant pinball mallet swings over the road](docs/media/mallet-v06.jpg)](docs/media/mallet-v06.jpg) |
| Stay clear of the whisks. | Jump the drawbridge. | Look both ways at the X. |

All **18 circuits** have a reverse route with rebuilt jumps, plus an
original song. Listen for the accordion on Seine Sprint, the drums on
Sakura Ridge and the kitchen percussion in *Whisk Taker*.

<details>
<summary><strong>Watch all 18 circuits with music (1m 50s)</strong></summary>

https://github.com/user-attachments/assets/fb864a72-bd44-4fd4-bbd1-85938cdec085

</details>

[Explore all 36 routes](docs/circuits.md) ·
[Listen to the full tracks](docs/circuits.md#music-and-scenery) ·
[Download the soundtrack sampler (M4A)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/Soundtrack-v0.6.0.m4a)

## Build a track or plan a championship

| **Track workshop** · Draw a loop | **Plan GP** · Pick the order |
| :---: | :---: |
| [![A canyon loop with checkpoints and three jumps in the track editor](docs/media/workshop-v06.jpg)](docs/circuits.md#track-workshop) | [![The championship creator shows Port Panic as the third of five rounds](docs/media/planner-v06.jpg)](docs/play.md#run-a-grand-prix) |

Drag a bend, raise a hill and cut a hole in the road. Finish a test lap,
then pass around a short **track code** or choose the circuit in your
room. Only the host needs a copy. [Drive the loop from the trailer](docs/circuits.md#drive-the-trailer-circuit).

For a **Grand Prix**, pick 3, 5 or 10 rounds from the built-in tracks.
Save up to three schedules for solo, couch or online play. Friends can
[vote on the next circuit](docs/play.md#choose-the-next-track-together).
Late arrivals can spectate and join the next grid.

## Meet the garage

[![All ten new cars with their names and top speeds](docs/media/cars-v06.jpg)](docs/garage.md#all-24-cars)

The **Lamborkini Huracan't** does 117 km/h. **Skool Bas** weighs more than
three office chairs. **Forky Lift** can get its forks under another car.
Each of the 24 rides has its own engine and horn. Use headphones to hear
which side a rival is passing on.

| **Slipstream** · Tuck in for speed | **Crash cam** · Mind the trolley |
| :---: | :---: |
| [![Carty McCart picks up speed behind an ice cream van](docs/media/slip-v06.jpg)](docs/garage.md) | [![A shopping cart lands sideways at the first corner of Kitchen Disaster](docs/media/cart-v06.jpg)](docs/media/cart-v06.jpg) |

Run wide and the tires stay slippery for another 2.5 seconds on pavement.
Hit hard enough and doors swing open, panels fly off and the slime
passenger goes for a trip. Keep racing as the pieces land.

[Compare all 24 cars and hear their engines and horns](docs/garage.md#all-24-cars) ·
[Customize paint, smoke, decals and outfits](docs/garage.md#customize-your-ride)

| **License** · Choose a title | **Garage** · Dress the co-driver |
| :---: | :---: |
| [![A Licensed menace card with race wins and rams](docs/media/license-v06.jpg)](docs/garage.md#show-your-racing-license) | [![An assortment of slime outfits in the garage](docs/media/garage-slime-v05.jpg)](docs/garage.md#customize-your-ride) |

**Career** tracks your last 40 races and 12 cosmetic unlocks on this
device. Win a race against a rival to earn the crown. Turn on **Show in
rooms** to share your title, races, wins and rams.

## Pick the rules

Mix [16 modifiers](docs/play.md#set-up-the-grid) across the **Classic**
and **No Insurance** tabs. Try **Black Ice** with **No Brakes**. Add
**Growing Cars** to a **Tiny Trouble** race and hit someone to grow back.
For extra trouble, try **Random Steering** on **One Wheel Missing**.

| **Random Steering** · Left is right | **Big air** · Find a landing spot |
| :---: | :---: |
| [![The steering reversal countdown at Port Panic](docs/media/flips-v06.jpg)](docs/play.md#set-up-the-grid) | [![A school bus and a forklift share the air over the mountain road](docs/media/jump-v06.jpg)](docs/media/jump-v06.jpg) |

With **Adaptive** on, a runaway leader loses a little speed, grip and
steering while stragglers get a hand. Time trials keep fixed handling
and their own records.

## Cross-play and controls

**One room, different devices.** Race together on Windows, macOS, Linux,
Android and the web. A signed iOS build can join the same room too.
Everyone needs the same version and a matching room server.

| **Gamepad** · Steer with the left stick | **Mobile** · Steer and accelerate with one thumb |
| :---: | :---: |
| [![Gamepad controls with RT for gas, LT for brake and A for drift](docs/media/gamepad.jpg)](docs/play.md#controls) | [![The 360° touch joystick in a race on Sakura Ridge](docs/media/sakura-touch.jpg)](docs/play.md#controls) |

- **Gamepad** — Use the analog stick or D-pad, squeeze **RT** for gas and
  **LT** to brake. Press **A** to drift and **LB** to honk.
- **Keyboard** — Use **WASD** or the arrow keys. Hold **Space** to drift.
  Remap the keys in **Settings → Controls**.
- **Phone or tablet** — Pick the **360° joystick**, buttons, steering wheel,
  slider or gyro in **Settings → Mobile**. Push the joystick up for gas or
  down to brake. Drag buttons away from the edges and resize
  them from 70% to 140% in **Edit positions & sizes**.

| **Touch** · Move the pedals within reach | **Gamepad** · Adjust vibration and deadzone |
| :---: | :---: |
| [![Drag the Gas button and adjust its size on a phone](docs/media/touch-v06.jpg)](docs/play.md#mobile-controls) | [![The gamepad bindings and vibration slider](docs/media/pad-v06.jpg)](docs/play.md#controls) |

Tune shadows, reflections, particles, mirror detail, color assistance and
the FPS limit in [Settings](docs/play.md#tune-the-view-and-sound).

<details>
<summary><strong>Watch the platforms and controls demo (40s)</strong></summary>

https://github.com/user-attachments/assets/cfd877b3-9a11-4990-b6d5-edd8916a6e1e

</details>

## One more lap?

<p align="center">
  <a href="#watch-the-trailer"><img src="docs/media/sakura.gif" width="608" alt="A blue coupe slides into an orange sports car on Sakura Ridge, tossing the slime co-drivers into the air"></a>
  <br>
  <em>Somebody called the inside line a little late.</em>
</p>

Pass the rings in order. **First across the final line wins.** Recovering
costs only the time it takes to get back on the road. Bumps and drift points
earn bragging rights. In a time trial you can chase your own best ghost.

| **Spectate** · Switch to anyone still racing | **Results** · Compare times, bumps and drift points |
| :---: | :---: |
| [![After placing second, Lotus watches Sprout approach the line](docs/media/spectate.jpg)](docs/media/spectate.jpg) | [![The ten finishers, with the local driver highlighted in gold](docs/media/results.jpg)](docs/media/results.jpg) |

Finish early and **spectate** the drivers still racing. Watch the best
shunt, jump, fall or photo finish in the **Highlights** reel. **Podium &
bill** tells you who kept hitting you across rematches. The damage
estimate is for laughs.

| **Photo finish** · 183 ms apart | **Claim denied** · The bill still arrives |
| :---: | :---: |
| [![An overhead replay catches two drivers crossing together on Swiss Cheese](docs/media/photo-v06.jpg)](docs/play.md#read-the-results) | [![Slime podium and an itemized crash bill](docs/media/receipt-v06.jpg)](docs/play.md#read-the-results) |

The host chooses **Back to room** to keep the same friends and invite code.
Swap cars, choose another circuit and ready up again.

## Ghost challenge

**Can you beat an office chair down an Alpine pass?**

| **Bean · Chairman GT** | **Nia · Nassin GRT** |
| :---: | :---: |
| [![An office chair clears an Alpine gap in the Swiss Cheese replay](docs/media/bean-v06.jpg)](docs/sharing.md) | [![A green ghost and an orange MacLarin clear a gap by the fjord](docs/media/nia-v05.jpg)](docs/sharing.md) |
| [Download Swiss Cheese · 4:18.698](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/Bean-Swiss-Cheese-v0.6.0.sdr) | [Download Aurora Fjord · 4:16.267](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/Nia-Aurora-Fjord-v0.6.0.sdr) |

Open **Replays → Import → Choose .sdr file**. Pick **Ghost race**, choose
a car, then press **Race ghost**. Both laps were recorded with the game’s
autopilot. Both cleared all five gaps without a recovery.

Choose **Save replay** at the finish to [send your own lap to a
friend](docs/sharing.md). You can race each other offline, change cameras
or slow down the corner where everybody piled up.
Recordings include driver names and any custom course. Voice stays out.

## Full trailer

**9 minutes 18 seconds · 144 chapters in the 900p download.** Every
scene from the original trailer and *Friendship Destroyer* plays in order.
Scrub to **6:40** for *No Insurance*.

https://github.com/user-attachments/assets/1325e232-c734-4ad5-ac5e-c92becb20707

| In the player | What to look for |
| --- | --- |
| 0:00 | The original trailer, including the hatchback’s shortcut to the sea |
| 0:48 | Rusty sends Dash over the edge in Monaco |
| 0:51 | Invite friends, split a car and trade controls |
| 1:23 | Meet 14 cars and the first ten circuits |
| 1:54 | Ten cars clear the same jump in Bali |
| 2:07 | Pick your paint, challenge rivals and chase a ghost |
| 2:57 | Try a gamepad, keyboard, touch joystick or gyro |
| 3:37 | Drift on ice, climb hills and miss a landing |
| 4:30 | Spectate, compare results and run it back |
| 4:50 | Meet Aurora Fjord and Caldera Run |
| 5:06 | Vote, build a Grand Prix grid and see the live garage |
| 5:21 | Try four-way split screen, Hot Swap and crew radio |
| 5:32 | Dress the slime, paint a car and earn a crown |
| 5:50 | Reverse the course and survive the weather |
| 6:11 | Catch a shunt in slow motion, then check the awards |
| 6:22 | Save a replay and chase Nia’s ghost |
| 6:40 | A shopping cart, a van and a very long drop |
| 6:47 | Trains, taxis, boulders, kitchen whisks, a drawbridge and a mallet |
| 7:09 | Ten new rides with their own engines and horns |
| 7:24 | All eight new rules, followed by slipstreams and dirty tires |
| 8:03 | Build a circuit, test a lap and plan a championship |
| 8:17 | License cards, everyone's ping, practice and nearby voices |
| 8:37 | Move touch buttons, tune graphics, adjust rumble and transfer a save |
| 8:55 | A long fall, big air, a photo finish and a claim |
| 9:09 | Chase Bean over Swiss Cheese |

[Watch individual chapters in higher resolution](docs/trailer.md) ·
[Download the complete 900p trailer (MP4, 703 MB)](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/Trailer-v0.6.0.mp4) ·
[Watch the circuit tour](docs/circuits.md#watch-the-circuit-tour)

## Build and host

[![Game and server checks](https://github.com/slimmy-drift/slimy-drift/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/slimmy-drift/slimy-drift/actions/workflows/ci.yml)

Open [project.godot](project.godot) in standard **Godot 4.7.2** and press
**F5**. For local multiplayer, run the room server with **Go 1.26+**.

```sh
go -C server run .
```

Open two clients, choose **Play online**, enter `localhost` and share the
room code. To host elsewhere, use the [deployment guide](docs/deployment.md)
and the matching Linux server for
[x86-64](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/SlimmyDrift-v0.6.0-server-linux-x86_64.tar.gz)
or [ARM64](https://github.com/slimmy-drift/slimy-drift/releases/download/v0.6.0/SlimmyDrift-v0.6.0-server-linux-arm64.tar.gz).
Version 0.6.0 uses [protocol v6](docs/protocol.md).

- Read the [player guide](docs/play.md) for racing tips, controls and rematches.
- Run `python tools/project.py check` or see the [build guide](docs/builds.md)
  for platform exports and GitHub Releases.
- Set up [Godot AI and Godogen](docs/tooling.md) for the editor.
- Check [project conventions](AGENTS.md) to find which files own each feature.

The cars, slime passengers, scenery and music are original. The trailer
mixes gameplay, replays of server-simulated crashes and staged shots.
Some races use scripted inputs, including the two ghost laps. Lobby and career
examples use sample profiles. The voice demo uses generated sound.
[Godot](client/GODOT_LICENSE.txt) powers the client. The
[Nunito font](client/ui/fonts/OFL.txt) is distributed under the SIL Open Font License.
