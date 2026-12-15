# Playing Slimmy Drift

[Game overview](../README.md) · [Circuits](circuits.md) · [Garage](garage.md) · [Controls](#controls)

## Start playing

**[Download Slimmy Drift](https://github.com/slimmy-drift/slimy-drift/releases/latest)** from GitHub Releases.
On Windows, extract the entire ZIP, then run `SlimmyDrift.exe` next to
`SlimmyDrift.pck`. Linux, unsigned macOS, Android test builds, Web and the multiplayer
server are available under **Assets**. To play from source, open
`project.godot` in Godot 4.7.2 and press **F5**.

The test APK uses a new debug key for each release. If Android rejects an
upgrade, removing the old app clears its local records and settings. Keep
that in mind before uninstalling. The [build guide](builds.md#ios)
covers iOS exports on a Mac.

The three first-launch lessons cover steering, jumps and the race HUD. Skip
them or replay **How to play** from the home screen. Pick one of **14 cars**
in **Garage**. Use **Rev engine** and **Test horn** to hear its sound.

**Solo** — Pick a [circuit](circuits.md) and choose 1–5 laps with up to
nine rivals. Set **Rivals** to **Time trial** for a personal-best ghost.
The game runs offline and generates scenery on demand in a fresh checkout.

![The first lesson shows where to steer and when to brake](media/how-to-play.jpg)

## Host a room

For two players on this computer, run the following from the repository root
with Go 1.26 or later. Open two game windows using the editor or exported client.

```sh
go -C server run .
```

1. Open **Play online**. Use `localhost` in the server field for native builds.
   The editor already defaults to this address.
2. Enter a name and **Create room**. The other driver enters the six-character
   room code and chooses **Join**.
3. Choose a circuit, laps and mode. Choose **Pairs** or **Trios** before an
   eleventh player joins. Every driver presses **Ready** to load the course
   and cars, then the host presses **Start race**.
4. After the final standings, the host presses **Back to room**. Everyone
   keeps their seat and code. Swap cars, change the course and ready up
   again. **Last race** shows the previous results even after a car change.
   **Leave room** is a separate choice.

![Eight drivers ready to race in four pairs on Seine Sprint](media/lobby-v04.png)

## Browser preview

With the matching Godot export templates, Python 3.10+
and Docker Compose installed, run these commands and open
[localhost:8080](http://localhost:8080) in two windows.

```sh
python tools/project.py export Web
docker compose --profile web up --build -d --wait
```

The preview also runs the Go server. Stop a standalone server first if it
already uses port 8787. Shut down the preview with
`docker compose --profile web down`. The preview binds to loopback.
Friends on different networks need the same public hostname with HTTPS and
WSS. The [VPS guide](deployment.md) covers that separate step.
The download includes no hosted public server. Everyone should use the
same game and server version.

## Share a car

Choose **Classic** to race in separate cars. In **Pairs** or **Trios**, each
crew races one car. The host opens **Edit crews** and selects two names to
exchange seats or two actions on the same car to swap responsibilities.
Save the changes and check your row before pressing **Ready**.

| Mode | First seat | Second seat | Third seat |
| --- | --- | --- | --- |
| Pairs | Gas, Brake, Drift | Left, Right, Recover | — |
| Trios | Gas, Recover | Left, Right | Brake, Drift |

The first seat in each car supplies the model and paint. With an odd number
of players, **Pairs** makes one trio. **Trios** makes as many three-person
crews as possible without leaving anyone alone. Five people form a pair and
a trio. Two or three friends can also run a one-car co-op time
trial. Horn, camera and menus are available to everyone.

![Four cars and eight individual control assignments](media/crews-v04.png)

The race HUD shows your actions and connection latency. Open the race menu
to check the rest of your crew. If a teammate drops out, their controls
pass to the remaining drivers until they reconnect. The server checks
ownership on every input. This release uses protocol v4 on both ends.

![A car shared by Lotus and Kai passes the river jump with the pedal controls visible](media/shared-jump.jpg)

## Pick a circuit

All [ten circuits](circuits.md) have original music. Start on Tidepool
Bay, Soda Mesa or Moonlight Pines. Each of the seven harder circuits has
four jumps, steeper climbs, tighter turns and a narrower road. Try Sakura
Ridge for a run through the blossoms, Fuji Frost for the biggest climb or
Amalfi Dive for the narrowest road.

![Sakura Ridge, with a cable car over the cherry trees](../client/world/previews/sakura.png)
![A sunset jump over the river in Seine Sprint](../client/world/previews/paris.png)

## Race rules

- A six-second drone tour shows the circuit before the three-second
  countdown. Press **Skip**, Enter, Space or gamepad A in solo. In a room
  everyone sees the tour on the same clock.
- Collect the seven **lit rings** in order and cross the lap line. The map
  shows the next gate, jump gaps and colored cars. The running order lists
  the names, with your row in gold. Each rival has a tag over its roof.
- **Carry speed uphill and brake earlier downhill.** Gravity affects every
  circuit. On a long descent you can pick up speed with your foot off the
  gas. A stopped car stays put, even after recovering on a steep hill.
- Line up straight before a ramp and watch the speed target turn green.
  The lip gives slower cars a small boost. Approach too slowly or sideways
  and you can still drop into the gap.
- **Brake before the turn.** On ice, lifting off barely slows the car and
  the nose turns long before your momentum does. Steer in short taps and
  countersteer to catch a slide. Hold the handbrake and turn for a full spin.
- All solo rivals launch at green with your top speed and acceleration.
  They keep their own mass, steering and grip. **Chill** leaves room,
  **Quick** fights for a passing lane and **Wild** aims for your bumper.
  Rivals have to brake before jumps and recover at the same rings as you.
- Online, each car starts with its garage specs. The heavy Frod Bison is hard
  to move. The light Matsa Comet picks up speed quickly. The Toyoda 86B
  has the loosest rear end.
- **Adaptive racing** starts on in online rooms and solo races with rivals.
  Close battles keep regular handling. A big lead costs up to 7% top speed,
  9% grip and 5% steering. A distant trailer can gain up to 14%, 18% and
  10% respectively. The HUD shows the current top-speed change. The host can
  turn it off in the lobby. For solo, use **Settings → Driving → Adaptive rivals**.
  Solo time trials always use fixed stats. Assisted records are kept separately.
  Version 0.4.1 starts a new set of best times and ghosts for hill physics.
  Older records stay on disk.
- There are no guardrails. Grass slows you down. Go past it and you can
  cartwheel through a palm tree or bounce off the water. A fall or
  **Recover** returns you to the last valid ring. The race clock keeps
  running. There is no added time penalty.
- **First across the final line wins.** Sub-millisecond crossings settle
  close finishes even if the displayed times match. Bumps and drift points
  are for bragging rights. The race budget is six minutes per lap. Online,
  the first finisher leaves at most 30 seconds for everyone else.
- After finishing, watch any active car with the on-screen arrows, left and
  right keys, D-pad or **LB / RB**. The camera follows the next driver when
  the current one finishes. In solo, **Fast finish**, Space or gamepad A
  speeds up the remaining bots.
- Use headphones to hear approaching engines and horns move across the
  stereo field. Spectating switches the sound to the car you’re following.

[See all 14 cars, their stats and sounds](garage.md).

While the track is loading, **Cancel** or **Esc** returns you to solo setup
or the online lobby. The race clock waits for preparation to finish.

## Controls

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Accelerate / brake and reverse | W / S or ↑ / ↓ | RT / LT |
| Steer | A / D or ← / → | Left stick or D-pad |
| Handbrake | Space | A |
| Horn | H | LB |
| Recover | R | Y |
| Change camera / look back | C / Q | X / RB |
| Race menu | Esc | Start |

Use the D-pad or left stick in menus, **A** to select and **B** to go back.
Use **LB / RB** to cycle cars or switch settings tabs. Select a text field
to enter a name or room code with the controller.

**Settings → Mobile** offers buttons, a 360° joystick, a steering wheel,
a horizontal slider and Gyro. Adjust **Edge spacing** to bring both hands inward.
On the joystick, push up for gas and down to brake or reverse. Use **Drift**
above the brake or hold the clear road between the two control groups.
All layouts support multiple fingers. In a shared car you see only the
controls you own.

| **Steering wheel** · Set the spacing for your hands | **Joystick** · Move up and right to accelerate and turn |
| :---: | :---: |
| [![Wheel, throttle and drift controls in the mobile settings](media/wheel.jpg)](media/wheel.jpg) | [![A touch-controlled race on Sakura Ridge](media/sakura-touch.jpg)](media/sakura-touch.jpg) |

**Gyro** lets you steer by lowering the left or right edge of your phone.
Watch the preview as you tilt. Hold your phone comfortably and tap **Center
gyro** to set straight ahead for this session. **Full turn** sets how far to
tilt for maximum steering, from 12° to 50° with a default of 28°. Use the
pedals to accelerate and brake. You can override tilt by dragging the slider
at any time. In a browser, tap **Enable gyro** if prompted. The slider still
works if motion access is blocked or unavailable.

The game uses landscape orientation. **Settings → Driving** switches the
full-frame-rate rear-view mirror on or off. **Display** controls graphics, effects, FPS and
3D resolution. The race menu pauses solo play. Online racing continues while
the menu is open.

![Track preview and race loading progress](media/loading.png)
