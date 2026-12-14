# Slimmy Drift

A pocket-sized circuit racer for **2–8 friends**. Pick a miniature car, invite
your friends and try to hold an icy racing line while they try to shove you off it.

![A slime co-driver bouncing over the first jump at Tidepool Bay](docs/media/tidepool.png)

## Start playing

**[Download Slimmy Drift](https://github.com/slimmy-drift/slimy-drift/releases/latest)** from GitHub Releases.
On Windows, extract the entire ZIP, then run `SlimmyDrift.exe` next to
`SlimmyDrift.pck`. Linux, macOS, Android test builds, Web and the multiplayer
server are available under **Assets**. Private downloads require repository
access. To play from source, open `project.godot` in Godot 4.7.2 and press **F5**.

**Solo** — Pick a car in **Garage**, then **Solo race**. Each of the six cars
has its own engine and horn. Try **Rev engine** and **Test horn** before choosing.
Choose 1–5 laps and up to seven rivals.
Set **Rivals** to **Time trial** to chase a local best-time ghost. No server is
needed. A fresh checkout can generate the scenery on first use.

**Two players on this computer** — Run the following from the repository root
with Go 1.26 or later. Open two game windows using the editor or exported client.

```sh
go -C server run .
```

1. Open **Play online**. Use `localhost` in the server field for native builds.
   The editor already defaults to this address.
2. Enter a name and **Create room**. The other driver enters the six-character
   room code and chooses **Join**.
3. The host chooses the circuit, laps and mode. Everyone presses **Ready**. Each
   device loads the circuit and cars before it signals readiness.
4. The host presses **Start race**. After results, the host can take the
   group back to the lobby for another race.

**Browser preview** — With the matching Godot export templates, Python 3.10+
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
WSS. The [VPS guide](docs/deployment.md) covers that separate step.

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

![A two-player crew with steering and gas on Android, brake, drift and recovery in a browser](docs/media/crews.png)

The race HUD shows your actions and connection latency. Open the race menu
to check the rest of your crew. If a teammate drops out, their controls
pass to the remaining drivers until they reconnect. The server checks
ownership on every input. Use a v3 server with v3 clients.

## Race rules

- Drive through the **bright ring** in order. The minimap marks the next one.
  Seven gates and the lap line make eight scored crossings each lap.
- Tidepool Bay, Soda Mesa and Moonlight Pines have linked hairpins, steep
  hills and eight jumps between them. Aim straight at the ramp and watch the
  speed target turn green. The lip gives slower cars a small boost, with the
  biggest kick for the Bison. Approach too slowly or sideways and you can
  still drop into the gap.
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
- There are no guardrails. Grass slows you down. Go past it and you can
  cartwheel through a palm tree or bounce off the water. Falling or choosing
  **Recover** brings you back to the last valid checkpoint with two seconds added.
- Fastest adjusted time wins. Bumps and drift points are for bragging rights.
  Online, the first finisher leaves up to 30 seconds for the rest of the field.

While the track is loading, **Cancel** or **Esc** returns you to solo setup
or the online lobby. The race clock waits for preparation to finish.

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
On the joystick, push up for gas and down to brake or reverse. Hold a finger
on the open road between the controls to drift. All layouts support multiple
fingers. In a shared car you see only the controls you own.

**Gyro** lets you steer by lowering the left or right edge of your phone.
Watch the preview as you tilt. Hold your phone comfortably and tap **Center
gyro** to set straight ahead for this session. **Full turn** sets how far to
tilt for maximum steering, from 12° to 50° with a default of 28°. Use the
pedals to accelerate and brake. You can override tilt by dragging the slider
at any time. In a browser, tap **Enable gyro** if prompted. The slider still
works if motion access is blocked or unavailable.

The game uses landscape orientation. **Settings → Driving** switches the
rear-view mirror on or off. **Display** controls graphics, effects, FPS and
3D resolution. The race menu pauses solo play. Online racing continues while
the menu is open.

![Track preview and race loading progress](docs/media/loading.png)

## Development

- [Setup, exports and tests](docs/builds.md) for Windows, Linux, macOS, Web,
  Android and iOS. On Windows set `GODOT_BIN` to the Godot console executable
  if it is outside your PATH.
- [Godot AI and Godogen](docs/tooling.md) for optional local editor tools.
- [Multiplayer protocol](docs/protocol.md) for room ownership, driving input,
  prediction, reconnects, checkpoints and results.
- [AGENTS.md](AGENTS.md) for ownership boundaries and checks.

Run `python tools/project.py check` for the full local test suite. It imports
the client, builds the track cache, compares Godot and Go physics, checks all
six cars on three circuits and exercises classic, pairs and trios rooms on an
isolated server. GitHub Actions
tests the Web client behind a local proxy, builds the clients and servers on
main and [publishes tagged builds](docs/builds.md#github-releases).

The Godot client and Go server share [car tuning](server/data/cars.json)
and [track samples](server/data/tracks.json). Rooms and reconnect tokens live
in one server process. Restarting it ends active sessions. Settings, personal
bests and replay data stay on each device. The current ice handling uses
separate times and ghosts so pre-update runs remain on disk.

## Credits

The project generates the car bodies, slime characters, scenery and music
from its own source. [Godot](client/GODOT_LICENSE.txt) powers the client.
[Nunito](client/ui/fonts/OFL.txt) is distributed under the SIL Open Font License.
See [tooling](docs/tooling.md) for the editor dependencies and their licenses.
