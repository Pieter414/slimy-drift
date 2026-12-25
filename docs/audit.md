# Gameplay audit for 0.10.2

A driver should know what they can control, who can see their screen,
and what will count toward a result. These are the cases to recheck
when changing a mode, a room or a vehicle. See the [player guide](play.md)
for instructions and the [protocol](protocol.md) for server rules.

## Road Trip and presets

| Case | What to verify |
| --- | --- |
| [Progress](../tests/story.gd) | Start with the Sprint at Tidepool Bay. Try both fork orders. Clear all 40 main stops without detours for 100%. Collect 20 more cars on the optional routes. Run with `-- --tour` to drive the whole trip. |
| [Assist](../tests/story.gd) | Miss an eligible goal twice. Confirm the easier rule, one-star limit and normal prize. Revisit unassisted to collect both bonuses. Check the 1.8-second slide boundary and the one-hider challenge. |
| [Map and passport](../tests/travel_board.gd) | Check every ticket at phone width, including locks, required vehicles and reward details. Return from the garage and passport by touch, keyboard and controller. |
| [Results](../tests/trip_integration.gd) | Cancel loading, pause, practice, retry and return home. Verify the regular car and Quick Race remain intact. Award the final stamp only after all three GP rounds. Check profile preview, restore and undo. |
| [Challenge rooms](../tests/trip_online.gd) | Carry a ticket into a new private room. Joining an existing room and inheriting the host role must leave its settings alone. A room never earns trip stars. |
| [Presets](../tests/presets.gd) | Import a code, preview settings and apply only on request. Reject malformed codes. Retain a Solo GP across a Local play race. Verify the current room course and the saved cup opener separately. |
| [Room presets](../tests/lobby.gd) | Check host confirmation, guest browsing, crew regrouping, the ready reset and a shared series with two connected clients. |
| [Grid and timers](../tests/start_rules.gd) | Swap crews without changing their roles, reverse the previous GP result, and compare cutoffs with the [server](../server/start_rules_test.go). Check [five-second crew calls](../tests/crew_play.gd) and [one-second split-screen voice](../tests/hybrid.gd) at the end of the flyover. |

## Handbrake and finish checks

| Case | What to verify |
| --- | --- |
| [Gas with Drift](../server/drive_test.go) | From 72 km/h, hold both on a straight. All 60 cars should lose speed. Release Drift to accelerate again. Check both spin directions, a stop, jumps, service and No Brakes. |
| [Rivals](../server/pilot_test.go) | Compare a rookie, midfield driver and pro on the same line. Keep their engine stats identical. Check contact and difficult modifiers on full grids. |
| [Finish](../tests/finish.gd) | The time freezes while the car rolls clear. It cannot block others or disappear immediately. Test split view, reverse, late join, replay seeking, reduced motion and a jump near the line. |
| [Race summary](../tests/spectate_online.gd) | Finish first and watch the last driver run out of time. Keep the winner's own place, count DNFs, then show any automatic highlights before standings. Test an all-DNF grid, touch, controller and shared results. Check that records and replays stop at the official finish. |
| [Public rooms](../tests/lobby.gd) | Only the host can publish. Cancel before confirming. Verify that unlisting hides the code in the directory while the invite still works. |
| [Privacy and terms](../tests/legal.gd) | Both documents open offline. Page through to the end, return to the invoking button and repeat while transfers are unavailable. |
| [Delete a Friends profile](../server/delete_profile_test.go) | Use a disposable server only. Check a mismatched code, failed write, simultaneous publication and restart. The separate save, time boards and active room survive. |

## What should survive a menu change?

| Starting point | What to check |
| --- | --- |
| [Home](../tests/glow_up.gd) | Quick Race recalls the last compatible solo setup with the current garage car. A deleted custom course falls back to a valid route. A drill, ghost, room or split-screen session cannot take over the shortcut. |
| [Showroom and circuits](../tests/galleries.gd) | A pinned comparison stays on the same scale. Clear the search after an empty result. Removing a favorite leaves the car or circuit available. Close a flyover and check that its music stops. |
| [Keyboard and controller](../tests/gamepad.gd) | Open help with F1. Tab stays in the guide. Close it to return to the invoking control. Try binding Page Down, cancel a text edit and open a public-room filter with A. |
| [Room and podium](../tests/paddock_ui.gd) | Fit 20 seats, check ping and role updates, transfer host, vote and read the winner’s result. Reopening the room must keep the invite code. |
| [Dashboard](../tests/dashboard.gd) | Compare the three layouts with the preview. Check jump warnings and the rear mirror in landscape. Verify the Blind driver still cannot see private guidance. |
| [Settings](play.md#tune-the-view-and-sound) | Enable Reduced motion, leave and return. A page reset needs confirmation and must leave other categories and progress alone. |
| [Studio](../tests/festival.gd) | Watch a replay, try a ghost, go back once to the library and once to Studio. Try Back while a long recording is loading. The replay must never count as another finish. |

## Can I check a setup before I race?

Open **Field guide** on the home screen. Search for part of a feature name
or browse by section. Every vehicle has a turntable, every track has a route
preview and each event and modifier has an example. A topic explains the
goal, required seats and a driving tip where they apply. **?** buttons lead
to specific settings. Closing help returns to the page that opened it.
The [guide test](../tests/field_guide.gd) checks coverage and navigation.

## Which setups work?

| Setup | Desktop and desktop Web | Phone and tablet, including Web | Seats |
| --- | --- | --- | --- |
| Solo, drills and ghosts | Yes | Yes | One player, up to nine rivals in a normal race |
| Offline split screen | Yes | No | Two to four on one desktop |
| Offline shared car | Yes | No | Two or three on one desktop |
| Classic online | Yes | Yes | Up to ten drivers |
| Classic online with local guests | Yes | Join individually | Two to four from one desktop, each counted in the room limit |
| Pairs and Trios online | One per screen | One per screen | Up to twenty, with six actions divided evenly in each crew |
| Blind pairs and Blind trios | One per screen | One per screen | Up to twenty, with one driver per car |

Mobile detection is independent of the saved control layout. A phone
with a gamepad, an iPad reporting a desktop browser or a player who has
hidden touch controls still gets one seat. The menu omits **Local play**.
Setup, launch and online guest registration also check the device.
Desktop touchscreens retain desktop controls. Online guests leave the
local group when the room switches to a shared-car mode.

[Phone and event tests](../tests/events.gd) · [Online split screen](../tests/hybrid.gd) ·
[Touch](../tests/touch.gd) · [Rotation and gyro](../tests/web_motion.mjs)

## Who owns the wheel?

| Situation | Expected behavior |
| --- | --- |
| Blind navigator pushes a pedal, shifts, steers or tries to recover | The server gives the navigator zero driving actions. The navigator can still call a turn, react or honk. |
| A Blind crew clears a checkpoint | Pass the wheel and blindfold to the next connected teammate. Clear old inputs and tuning. Keep the car and captain. Swap between laps. Skip the start, recoveries and the finish. |
| The current Blind driver disconnects | Release input. Keep the wheel reserved while they reconnect. A permanent departure retires the car. |
| A navigator or a waiting relay driver opens the race menu | Connected seats show their roles. A relay handoff updates all three screens, including the teammate waiting for the next turn. |
| Ordinary crew member disconnects | The remaining players cover missing actions. Returning players get their original share. |
| Relay or Hot Swap changes drivers | Clear the departing driver's held input and tuning. Relay changes every two gates. Hot Swap announces a change at a lap boundary. |
| Broken Telephone | The navigator calls the messenger, who repeats it to the driver. Rotate the call path with the roles at checkpoints. Rejoining cannot reveal the route. An absent messenger leaves the two endpoints separated. |
| Trust Fall | Every driver gets a changed, equal assignment after the warning. The room remembers the original split for rematches. |
| Backseat Camera or Remote Mechanic | Assistants can move the camera or use the mechanic’s controls only. The next connected driver covers a missing captain. |
| Every seat in a road car drops | A temporary pilot can take over after a second. It stops before the final sector and yields immediately on return. Blind crews and practice are excluded. |
| One seat loses its controller | Offline play pauses for reconnection. Online, that seat stops driving while the others continue. |
| A player finishes or starts watching a replay | Camera changes cannot send steering, earn results or route rumble to the spectator. |

The blind view is a presentation rule enforced by the standard client.
The server enforces seat authority. The server sends game state to the
whole room, so this is a game for friends, without a guarantee against
a modified client or screen sharing.

[Guided game over WebSockets](../tests/guided_online.gd) ·
[Crew logic](../server/crew_test.go) ·
[Gamepad and vibration](../tests/gamepad.gd)

## What combinations need a guard?

- **Seat count and car count differ.** A two-person car is one competitor.
  Add a rival for contact-based events, slipstream fights or rules like
  Explosive Horn. A bot can be a rival. Blind crews and Relay still need
  a second person.
- **Split controls need useful jobs.** No Brakes would take both jobs
  away from a braking and drifting teammate. It stays out of split-control
  races. The original Blind Driver modifier is for online split controls.
  Blind pairs and trios pass all six actions and the blindfold together.
- **Lap effects need another lap.** Check Hot Swap, Shrinking Road,
  Musical Cars and Double Back when shortening a schedule. Arena and Hide
  and Seek replace the road. They have no manual checkpoint recovery.
- **A hiding spot needs privacy.** Hide and Seek excludes shared-screen
  setups. The seeker starts behind a solid blindfold. The hiding period
  ends after 20 seconds, even if the room uses a blind crew.
- **Finish conditions depend on the event.** Last Car Standing resolves
  a timeout by distance from the center. An empty delivery cannot finish.
  A last survivor cannot claim a win ahead of an earlier finisher.
  Team scores count cars. Crash Court counts votes from racing seats.
  A verdict cannot change a finish or a championship score.

[Room options](../server/options_test.go) · [Event outcomes](../server/events_test.go) ·
[Modifier interactions](../tests/chaos.gd) · [Crash Court](../tests/court_online.gd)

- **Series rules apply to future rounds.** A mixed playlist has one event
  per round. The host chooses compatible rules for the entire playlist.
  Impossible Journey uses its own damage-carrying series. A Knockout uses
  individual Classic cars. Wildcards may still win a race.
- **A spectator has a single role.** A Director cannot also make a
  prediction. Rejoining cannot refresh a disaster cooldown. Only the seat
  that made a pick can see its prediction balance.
- **Two editors can change the same course.** A shared test must use the
  current Workshop revision. If another editor moved a pin, get the latest
  layout and retry. A lost connection preserves one unsent draft locally.

[Crew challenges](../tests/control_room.gd) · [Tournament](../tests/tournament.gd) ·
[Director and predictions](../tests/director_online.gd) · [Workshop](../tests/co_build.gd)

## Does the whole room see the same race?

**Yes for simulation and weather.** The server advances at 60 Hz. Grip,
wind, fog, weather phases and moving hazards follow race time. Clients
can show slightly different frames because of network delay, and low
graphics settings can draw fewer flakes or drops. Reconnecting uses the
current phase. The [weather guide](mechanics.md#what-everyone-sees) covers
the cycle.

- **Loading and reconnects.** A slow first draw can interrupt a heartbeat.
  The loader draws the aerial camera cuts and selected weather behind
  the loading card before Ready. Cancelling the preview frees its effects.
  On success the original road material and environment return before
  the live race clock takes control. See [the weather tests](../tests/weather.gd).
  The roster distinguishes **Loading** from **Ready**. The server allows
  up to 45 seconds for a pong during a declared lobby load. Race heartbeats
  retain their eight-second limit. Each local seat reports its own state.
  If the socket drops during loading, the client keeps preparing the grid
  and waits for the room to confirm the same track, lap count and rules.
  Cancel still works. Changing the setup invalidates the request. See the
  [room scene tests](../tests/room_play.gd).
- **Pings** belong to individual seats. A disconnected player loses their
  reading. The room browser shows the round trip to that server.
- **Gaps** count recent skipped snapshot intervals. Replaced snapshots,
  delays and server load can all contribute. WebSocket gaps cannot measure
  raw packet loss.
- **Corrections** keep the local car responsive while smoothing differences
  from the server. The display follows the rendered pose of each rival.
  Mirror resolution can scale independently of the frame rate.
- **Feedback** goes to the driver’s own car. Phone and controller strengths
  have separate settings. Focus loss, pause and a finished seat release
  motors. Short pulses limit repeat impacts.

[Weather](../tests/weather.gd) · [Prediction and buffering](../tests/net_motion.gd) ·
[Server and client handling](../server/parity_test.go) · [Visibility and loading](../tests/performance.gd)

## What survives a race?

- **Progress.** Drills, warm-ups, imported ghosts, spectators and replays
  cannot create a personal best. Standard, adaptive and time-trial
  records stay separate. Local guests do not inherit the owner's license.
  A repeated final frame cannot award a second finish.
- **Privacy.** Listing a room is optional. A saved preset omits the code
  and player roster. Voice is off by default and stays out of replays.
  Private crew calls and public reactions have separate audiences.
- **Saves.** A cloud operation survives closing its settings panel. Revision
  checks protect a newer upload. A board invite can never unlock a save.
  Reposting a slower lap keeps the faster submitted time for that layout.
  A board trusts its members' submitted records.
- **Friends and clubs.** Invite codes expire. Follow choices are temporary.
  The identity key stays in memory until sign-out or closing the game. Save
  it separately. Friends, clubs and community courses survive a restart
  when the server has a persistent storage directory.
- **Crew records.** The local book uses display names for up to 24 groups.
  Two groups with the same names share a score. The session friendship
  report is a joke and saving its picture is optional.
- **Hosting.** A server restart ends live rooms. Optional saves survive
  when the same persistent directory is mounted again. Keep an offline
  backup and a private copy of the save key.

[Archive and restore](../tests/archive.gd) · [Cloud client](../tests/cloud.gd) ·
[Storage and invitations](../server/cloud_test.go) · [Replay format](replays.md)

## Repeat the checks

Use [the build guide](builds.md#tests) for local and CI commands.
The driving tests cover all **2,400** car and track combinations, plus
full grids. The separate server bot suite exercises reverse routes and
modifiers. The [road checks](../tests/road_clearance.gd) cover both
directions. For manual testing, try the last jump on Dino Stampede with
Rock & Roller and the reverse descent on Himalayan Divorce.

For Android emulator checks use hardware graphics. On an Android 15
x86_64 emulator with SwiftShader 4.0.0.1, the engine failed to link
both canvas and scene shaders before the menu loaded. Reducing the light
budget did not resolve it. See [Godot issue #109550](https://github.com/godotengine/godot/issues/109550).
The same Android system image ran races with host GPU acceleration.

Before publishing a build, use real devices to check vibration strength,
controller hotplug, iOS signing and installation, landscape cutouts,
gyro steering in both orientations, microphone permissions and sustained
frame rate. Repeat a rematch over different networks. Scripted inputs,
simulated touch, local sockets and recorded motor commands cannot establish
how these feel on a particular phone, controller or internet connection.
