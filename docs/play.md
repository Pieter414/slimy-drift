# Playing Slimmy Drift

[Game overview](../README.md) · [Solo](#solo-race) · [Local play](#local-play) · [Online](#host-a-room) · [Controls](#controls) · [Replays](#save-and-share-a-replay)

## Start playing

**[Download Slimmy Drift](https://github.com/slimmy-drift/slimy-drift/releases/latest)**
and open **Assets** for your platform. Solo and local play work offline.
For multiplayer, everyone needs a matching game and room server.

| Platform | Get on the grid |
| --- | --- |
| Windows | Extract the entire ZIP. Run `SlimmyDrift.exe` with `SlimmyDrift.pck` beside it. |
| Linux | Extract the archive and launch `SlimmyDrift.x86_64` alongside its PCK. If needed, run `chmod +x SlimmyDrift.x86_64`. |
| macOS | Extract the universal app. The release build is unsigned. |
| Android | Install the test APK. Export any replays you want to keep before replacing an older installation. |
| Web | Serve the extracted Web folder over HTTP locally or HTTPS online. See [Browser preview](#browser-preview). |
| iOS | Open your group's Web version in a browser or [export and sign a native build](builds.md#ios) on a Mac with Xcode. |

Android test builds use a fresh debug key. If Android rejects an upgrade,
uninstalling the previous app erases local settings, records, career
progress and replays. To play from source, open `project.godot` in Godot
4.7.2 and press **F5**. A fresh checkout can generate scenery on demand.

![The main menu with an orange MacLarin and a blue co-driver](media/home-v05.jpg)

The three first-launch lessons cover steering, jumps and the race HUD.
Skip them or open **How to play** from the home screen anytime.

![The first lesson shows where to steer and when to brake](media/how-to-play.jpg)

### Get updates

Release builds check GitHub for a newer stable release at launch. A notice
waits for the home screen. **Update via GitHub** opens the release page,
where you choose the download and install it yourself. **Remind me later**
dismisses the notice for this session. **Skip this version** hides it for
that release. Open **Settings → Display** to turn off **Check at launch**
or use **Check for updates** manually. You can still race offline.

## Garage and career

Pick one of [14 cars](garage.md) in **Garage**. Drag the car to spin it,
try a paint color, then use **Rev engine** and **Test horn**. The Nassin
GRT is a good first car. For a heavier shove try the Frod Bison.

Open **Customize** to pick a livery, decal and race number under **Body**.
Dress the co-driver under **Slime**. **Effects** changes tire smoke, skid
marks and the horn. You can preview locked items. Choose **Save style**
to keep the outfit for that car. Cosmetics leave its handling unchanged.

**Garage → Career** shows **Stats**, **Unlocks** and the last 40 races in
**History**. Finish once to earn the sailor hat, or win against a rival
to get the crown. Progress lives on this device. In local play the game
records P1's result for the device profile.

## Solo race

For your first run, choose **Solo race → Tidepool Bay**, one lap and
**Rivals → Time trial**. Cross the line, aim for the glowing rings and
brake before every sharp bend. When you're ready for traffic, add up to
nine rivals and choose **Chill**, **Quick** or **Wild**.

- **Personal bests** use the circuit and lap count. A faster finish in a
  standard solo race updates your best. Adaptive races have separate times.
  Modified races, local play and ghost challenges leave these records alone.
- **Best-time ghost** in **Settings → Driving** shows your fastest fixed
  run when you race alone on the same layout. To chase someone else's run,
  [import a replay](#save-and-share-a-replay).
- **Race rules** lets you combine [modifiers](#set-up-the-grid) or choose
  a [Grand Prix](#run-a-grand-prix). Offline, the track you pick comes
  first. The game draws the remaining rounds without repeats. Use **Next
  race** to keep the points going and **New series** after the final round.
  Returning to **Race setup** ends the current series.

## Local play

Two people can play at one keyboard. Add gamepads for more seats or
give everyone their own pad. Open **Local play**, choose the mode and
player count, then assign one entry under **Controls** to each seat.
The two keyboard layouts count as separate entries. Local play uses
physical controls, so connect enough devices to clear any **Missing** row.

| Mode | Players | What to choose |
| --- | --- | --- |
| **Split screen** | 2–4 | Pick each car separately. Every player gets their own view, standings, checkpoint ring and jump target. |
| **Share one car** | 2–3 | Pick the car on P1's row. Read the [crew assignments](#share-a-car) before starting. Turn on **Hot Swap** for a handoff each lap. |

Select **Choose circuit** to set laps, rivals and rules. The grid fits ten
cars, so four separate drivers can add six bots. In a shared car everyone
sees the same road and can use the horn or move the camera.

![Four players approach a Sakura Ridge jump with three bots and three seconds left until the next elimination](media/split-v05.jpg)

Each split-screen driver can switch between **Chase**, **Close** and
**Wide** independently. Hold **Look back** to check behind you. Split
screen leaves the mirror off and uses P1's perspective for stereo sound.
When you finish, your panel follows the leading active car. After all
local drivers finish, the remaining bots run on fast-forward.

| Action | WASD seat | Arrows seat | Gamepad |
| --- | --- | --- | --- |
| Gas / brake | W / S | ↑ / ↓ | RT / LT |
| Steer | A / D | ← / → | Left stick or D-pad |
| Drift | Space | Period | A |
| Recover | R | Slash | Y |
| Horn | H | Comma | LB |
| Camera / look back | C / Q | M / N | X / RB |

The keyboard halves use fixed keys. **Esc** or **Start** pauses everyone.
If an assigned pad disconnects, reconnect it before resuming.

## Host a room

Everyone needs the same server and **v0.5.0** clients. Share the hostname
with friends alongside the room code. A six-character code works only on
the server that issued it. Native clients take the hostname in **Play
online**. Browser players use the site hosting the game.

To try an online room on one computer, run this from the repository root
with Go 1.26 or later. Open two clients or add a bot for a practice race.

```sh
go -C server run .
```

1. Open **Play online** and enter `localhost` for this local test. The
   editor defaults to this address. Enter a name and choose **Create room**.
2. Share the code. Other drivers enter a name and the code, then select
   **Join**. **Classic** fits ten drivers. Switch to **Pairs** or **Trios**
   before inviting an eleventh person. Shared rooms fit twenty people.
3. Choose a circuit and 1–5 laps. Open **Race rules** to add bots, choose
   a series and combine modifiers. Guests can inspect these settings.
4. Use **Garage** for your own car. **Live garage** shows everyone's
   selections as they change, including bots. Select a driver, drag to
   spin their car, then try **Rev engine** or **Try horn**.
5. Ask everyone, including the host, to press **Ready**. Each client loads
   its course and cars. The host can start once all drivers have finished
   loading. If the setup changes, check your row and ready up again.

![Six drivers in pairs and two bots ready for round four on Aurora Fjord](media/room-v05.jpg)

![Live garage showing Lotus's checkered MacLarin 756 and the crew's current choices](media/room-garage-v05.jpg)

### Choose the next track together

Open **Vote for map** or **Map votes**. Tap a track to vote, tap a different
one to change your mind, or use **Withdraw vote**. The badge on each
preview counts votes from connected drivers. If **Random** wins, the game
draws an unplayed track when possible. The host picks **Use winning
circuit** to close the vote. A tie is a random draw among the top choices.
Voting leaves everyone ready. Applying the result clears the ballot and
requires everyone to press **Ready** again.

![The map ballot shows each track and its current vote count](media/vote-v05.jpg)

### Set up the grid

- **Bots** adds up to nine cars in free grid slots. The limit is ten cars,
  including human crews. A friend can take a seat even when bots fill the
  grid. Use **Style** to choose **Chill**, **Quick** or **Wild**.
- **Adaptive** starts on. Drivers who fall far behind gain grip, steering
  and top speed. A runaway leader loses a little of each. Close races and
  one-car practice runs keep their usual handling.
- **Randomize** previews two to four modifiers. Toggle individual cards,
  **Clear modifiers** to start over or **Apply** to commit the selection.
  Only the host can change the room's rules.

| Modifier | What to expect |
| --- | --- |
| Black Ice | Even longer slides. Start braking before the bend. |
| Low Gravity | Longer jumps and more hang time. |
| Bumper Cars | Hard collisions deliver triple the normal shove. |
| Tiny Trouble | Smaller cars with matching collision shapes. |
| Random Garage | Everyone draws a car on the grid. Lobby choices return after the race. |
| Sudden Death | Every 30 seconds the last active car drops out. The sole survivor wins. If a car crosses the finish first, eliminations stop. |
| Reverse Circuit | Race the other direction on a route with rebuilt jumps and checkpoint order. |
| Unstable Weather | Conditions change every 15 seconds. Watch for rain, snow, fog and wind. |

![The eight modifier cards in the host’s race rules panel](media/modifiers-v05.jpg)

### Run a Grand Prix

In **Race rules → Series**, choose **3**, **5** or **10** races. Open
**Grand Prix** in the room to see points, wins, past tracks and the next
round. Each crew member earns the car's points. Switching jobs or
changing cars preserves your score. Giving up your seat loses it.

| Place | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | DNF |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Points | 25 | 18 | 15 | 12 | 10 | 8 | 6 | 4 | 2 | 1 | 0 |

The highest score wins. Race wins break ties. After each round the host chooses
**Back to room**. The next circuit comes from the unplayed tracks. The
host can pick a different one or hold another vote. Returning after the
final round starts a fresh series. Changing the series length or confirming
**Restart series** also clears the points.

![The Grand Prix points table and circuit order before round four](media/gp-v05.jpg)

## Share a car

Choose **Classic** to race in separate cars. In **Pairs** or **Trios**, each
crew races one car. The host opens **Edit crews** and selects two names to
exchange seats or two actions on the same car to swap responsibilities.
Save the changes and check your row before pressing **Ready**.

| Mode | First seat | Second seat | Third seat |
| --- | --- | --- | --- |
| Pairs | Gas, Brake, Drift | Left, Right, Recover | — |
| Trios | Gas, Recover | Left, Right | Brake, Drift |

The **Captain** supplies the model, paint and custom kit. With an odd number
of players, **Pairs** makes one trio. **Trios** makes as many three-person
crews as possible without leaving anyone alone. Five people form a pair and
a trio. Two or three friends can also run a one-car co-op time
trial. Horn, camera and menus are available to everyone.

![Four cars and eight individual control assignments](media/crews-v04.png)

The strip marked **You** shows your current actions. Open the race menu
to check the rest of your crew. For a moving handoff, choose at least two
laps and enable **Hot Swap** under **Race rules**. After each completed
lap a three-second countdown shows your next job. Keep doing your current
job until the countdown ends. The original split returns for the rematch.

Use the **crew radio** to coordinate without a microphone. Flick the right
stick and let it return to center, press a number key or tap a call at the
bottom of the screen. Only teammates see the call. Each driver can send
one per second. If a number is already bound to another action, follow
the shortcuts printed on the buttons.

| Call | Left! | Go! | Brake! | Right! |
| --- | --- | --- | --- | --- |
| Keyboard | 1 | 2 | 3 | 4 |
| Right stick | ← | ↑ | ↓ | → |

![Sprout calls for a brake as the Hot Swap countdown shows the next controls](media/radio-v05.jpg)

## Join late or reconnect

Use **Join** with the usual code during a race. If there's a spare human
seat, you enter as a spectator. Switch cars with the arrows, left/right
keys, D-pad or **LB / RB**. The sound follows your camera. Spectators
can watch the race and its replay without steering, sending calls or
earning points. When the host returns everyone to the room, choose your
car and press **Ready** to race.

The HUD shows your connection and round-trip ping. If the link drops,
leave the game open. The client retries automatically for up to 25 seconds
and the server reserves your seat for 30 seconds. The race continues.
Teammates take over missing actions until you reconnect. Closing the app
or choosing **Leave room** ends automatic recovery. If the host disconnects,
another connected driver takes over. Check the **Host** label when you return.

## Read the results

After a big hit, **Skip** takes you from the slow-motion crash cam to
the results. Choose a tab or use **LB / RB** to switch between standings,
**Awards**, **Grand Prix** and **Unlocked** when available. **Highlights**
replays the impact. Save any replay you want to keep before advancing to
another race or returning to the room.

![Race awards for contacts, airtime, drifting and other feats](media/awards-v05.jpg)

Online, you stay in the room after the race. Only the host can choose **Back to
room** for the group. The invite code stays the same, and **Last race**
keeps the previous standings even if someone changes cars. To exit on
your own, choose **Leave room** and confirm.

## Save and share a replay

Choose **Watch replay** on the results screen. A late spectator gets
**Watch partial** starting when they joined. Drag the timeline, use
**J / L** to skip five seconds, or press **Space** to pause. Switch cars
with **LB / RB** or the on-screen arrows. The camera button cycles through
**Chase**, **Orbit** and **Drone**. Tap the speed to cycle from quarter
speed to 4×.

1. Choose **Save replay** on the results screen. From the home screen
   open **Replays**, select the recording and choose **Export**.
2. Share the `.sdr` file or the complete replay code. Recordings include
   driver names, outfits and horn events. Room codes and private calls
   stay out of the recording.
3. Your friend chooses **Replays → Import**, opens the recording, then
   chooses **Ghost race**. Pick a finisher and a car, then **Race ghost**.
   The recorded car drives its original line and can't hit you.

Ghost challenges require a recording that includes the start and a
finisher. Partial recordings, **Sudden Death** and **Random Garage**
remain watchable. See the [sharing guide](sharing.md) for transfer
options and the [replay guide](replays.md) for storage and compatibility.

## Pick a circuit

All [12 circuits](circuits.md) have original music. **Reverse Circuit**
rebuilds the jumps and checkpoint order, giving you **24 routes**.

- **Learn the ice** on Tidepool Bay, Soda Mesa and Moonlight Pines. The
  roads are wider and there are two or three jumps per lap.
- **Try four jumps** at Midnight Bayshore, Sakura Ridge, Seine Sprint,
  Fuji Frost, Bali Breakers, Monaco Rush or Amalfi Dive.
- **Take on five jumps** at Aurora Fjord or Caldera Run. Look for Arctic
  fishing ports on the fjord. The volcano has the narrowest road in the
  game and a 117 m elevation range.

![Sakura Ridge, with a cable car over the cherry trees](../client/world/previews/sakura.png)
![A sunset jump over the river in Seine Sprint](../client/world/previews/paris.png)

## Race rules

- A six-second drone tour shows the circuit before the three-second
  countdown. Press **Skip**, Enter, Space or gamepad A offline. In a room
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
- Offline rivals use P1's base top speed and acceleration.
  They keep their own mass, steering and grip. **Chill** leaves room,
  **Quick** fights for a passing lane and **Wild** aims for your bumper.
  Rivals have to brake before jumps and recover at the same rings as you.
- Online, each car starts with its [garage specs](garage.md). The light
  Matsa Comet picks up speed quickly. The Toyoda 86B has the least grip.
- **Adaptive racing** starts on when there's more than one car.
  Close battles keep regular handling. A big lead costs up to 7% top speed,
  9% grip and 5% steering. A driver far behind can gain up to 14%, 18% and
  10% respectively. The HUD shows the current top-speed change. The host can
  turn it off in the lobby. Offline, use **Settings → Driving → Adaptive rivals**.
  Solo time trials use fixed stats.
- There are no guardrails. Grass slows you down. Go past it and you can
  cartwheel through a palm tree or bounce off the water. A fall or
  **Recover** returns you to the last valid ring. The race clock keeps
  running. There is no added time penalty.
- **First across the final line wins.** Sub-millisecond crossings settle
  close finishes even if the displayed times match. Bumps and drift points
  are for bragging rights. The race budget is six minutes per lap. Online,
  the first finisher leaves at most 30 seconds for everyone else.
- After finishing in solo or online, watch any active car with the on-screen
  arrows, left and right keys, D-pad or **LB / RB**. The camera switches
  when the current driver finishes. In solo, **Fast finish**, Space or
  gamepad A speeds up the remaining bots.
- Use headphones to hear approaching engines and horns move across the
  stereo field. Spectating switches the sound to the car you’re following.

Use **Cancel** or **Esc** during preparation to return to race setup or
the lobby. Online, everyone loads before the host starts the race.

## Controls

These are the defaults for solo and online racing. See [Local play](#local-play)
for the two independent keyboard layouts.

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Accelerate / brake and reverse | W / S or ↑ / ↓ | RT / LT |
| Steer | A / D or ← / → | Left stick or D-pad |
| Handbrake | Space | A |
| Horn | H | LB |
| Online crew radio | 1 / 2 / 3 / 4 | Right stick ← / ↑ / ↓ / → |
| Recover | R | Y |
| Change camera / look back | C / Q | X / RB |
| Race menu | Esc | Start |

Use the D-pad or left stick in menus, **A** to select and **B** to go back.
Use **LB / RB** to cycle cars or switch settings tabs. Select a text field
to enter a name or room code with the controller. **X** deletes a character,
**Y** switches case and **Start** saves your entry.

In **Settings → Controls**, select a keyboard action and press a new key.
**Esc** cancels. The arrow keys always drive. If your gamepad turns the car
when you let go of the stick, raise **Stick deadzone** a little.

### Mobile controls

Hold the screen horizontally. In **Settings → Mobile**, choose **Buttons**,
**360° joystick**, **Steering wheel**, **Slide** or **Gyro**. Use the live
preview to test the layout. Raise **Edge spacing** to bring both hands inward.
On the joystick, push up for gas and down to brake or reverse. Use **Drift**
above the brake or hold the clear road between the two control groups.
All layouts support multiple fingers. In an online crew you see your own
driving actions, the horn and the crew radio.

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

### Tune the view and sound

- **Driving** sets the camera distance, steering sensitivity, shake and
  rear-view mirror. The mirror starts on and refreshes every rendered
  frame in single-view races.
- **Display** controls graphics, tire effects, the FPS counter and limits
  of 30, 60, 90 or 120 FPS. Choose **Off** to remove the game cap.
  For smoother split-screen racing, try **Auto resolution**. It can lower
  the 3D resolution while keeping the instruments sharp.
- **Audio** has separate sliders for master volume, music, engines and
  effects. Lower music if you want to hear a passing car sooner.

Opening the race menu pauses solo and local play. **Online races keep
running** while you adjust settings.

![Track preview and race loading progress](media/loading.png)

## Browser preview

For offline racing with the downloaded Web ZIP, extract the entire folder.
With Python 3 installed, run this command from the folder containing
`index.html`. Open [localhost:8080](http://localhost:8080) and press
**Ctrl+C** in the terminal when you're done.

```sh
python -m http.server 8080 --bind 127.0.0.1
```

For a **multiplayer** preview from source, use [Godot and its matching
export templates](builds.md), Python 3.10+ and Docker Compose. Free ports
8080 and 8787, run these commands from the repository root and open
[localhost:8080](http://localhost:8080) in two windows.

```sh
python tools/project.py export Web
docker compose --profile web up --build -d --wait
```

The preview includes the Go room server and listens only on this computer.
Use `docker compose --profile web down` to stop it. To invite friends on
other networks, host the Web files over HTTPS with the matching room server
at `/ws` over WSS. See the [VPS guide](deployment.md). Downloads include
no hosted public server.
