# Playing Slimmy Drift

[Overview](../README.md) · [Solo](#solo-race) · [Events](#choose-an-event) · [Local play](#local-play) · [Online](#host-a-room) · [Blind crews](#blind-pairs-and-trios) · [Voice](#talk-to-nearby-drivers) · [Controls](#controls) · [Replays](#save-and-share-a-replay) · [Cloud](#cloud-saves-and-friends)

## Start playing

**[Download Slimmy Drift](https://github.com/slimmy-drift/slimy-drift/releases/latest)**
and open **Assets** for your platform. This guide covers **0.8.0** in the
source tree. If your download is an earlier version, use the guide at its
tag. To play online, everyone needs the same release and a matching server.
Solo works offline on every platform. Local multiplayer needs a desktop.

| Platform | Get on the grid |
| --- | --- |
| Windows | Extract the entire ZIP. Run `SlimmyDrift.exe` with `SlimmyDrift.pck` beside it. |
| Linux | Extract the archive and launch `SlimmyDrift.x86_64` alongside its PCK. If needed, run `chmod +x SlimmyDrift.x86_64`. |
| macOS | Extract the universal app. The release build is unsigned. |
| Android | Install the APK for your release. [Back up your profile](#move-your-save) and export any replays before replacing an older installation. |
| Web | Serve the extracted Web folder over HTTP locally or HTTPS online. See [Browser preview](#browser-preview). |
| iOS | Open your group's Web version in a browser or [export and sign a native build](builds.md#ios) on a Mac with Xcode. |

The official v0.8.0 APK introduces [release signing](builds.md#android).
If you have a previous debug version, make a [profile backup](#move-your-save)
and save individual replays **outside the app** before uninstalling. Removing
the app erases local progress, including personal-best ghosts. Install the
new APK and import your backup. Future updates signed with the same key
can install over it. Profile backups start with v0.6.0. On v0.5.0, export
any replays you want to keep before uninstalling.

To play from
source, open `project.godot` in Godot 4.7.2 and press **F5**. A fresh
checkout can generate scenery on demand.

| Android home | Touch tutorial |
| :---: | :---: |
| [![Solo race and Play online on a landscape phone](media/android-startscreen-v08.png)](media/android-startscreen-v08.png) | [![The tutorial shows which buttons to press](media/android-tutorial-v08.png)](media/android-tutorial-v08.png) |

The three first-launch lessons cover steering, jumps and the race HUD.
Skip them or open **How to play** from the home screen anytime.
Use **Field guide · Events & rules** for a specific question. Search for
an event, control or setting, then open its card to see what changes,
how to use it and related choices. Press **F1** in setup for help.

| First race preview | Search for an event |
| :---: | :---: |
| [![A Field guide card shows the first glowing ring](media/android-fieldguide-v08.png)](media/android-fieldguide-v08.png) | [![Searching for boss finds the Boss Race guide](media/guide-search-v08.png)](media/guide-search-v08.png) |

### Get updates

Release builds check GitHub for a newer stable release at launch. A notice
waits for the home screen. **Update via GitHub** opens the release page,
where you choose the download and install it yourself. **Remind me later**
dismisses the notice for this session. **Skip this version** hides it for
that release. Open **Settings → Display** to turn off **Check at launch**
or use **Check for updates** manually. You can still race offline.

### Move your save

![Export, import and clipboard choices in Settings](media/saves-v06.jpg)

From the main menu open **Settings → Saves**. Use **Export .sdsave** to
save a backup to a file or **Copy backup** to transfer the full code,
depending on the device. Keep it private. It includes your driver name,
career, garage, times, controls, settings, workshop and GP presets.
Your gamepad bindings and deadzones travel with the save. Each controller's
calibration and your best-time ghosts stay on the device.
[Export replays separately](#save-and-share-a-replay).

On the other device choose **Import .sdsave** or **Paste backup**.
Check the driver, car and totals before choosing **Replace profile**.
Your previous progress stays available under **Restore previous profile**.
The server address, voice settings and license sharing stay on each device.
If a backup changes the talk key, **Hold to talk** switches to **Listen**
until you turn speaking back on.

### Cloud saves and friends

**Settings → Saves → Cloud** uses the selected game server. Its operator
can read your backup, so choose a server you trust. Sync is optional.
If your server has it [disabled](deployment.md#configuration), use **Files**
for backups instead.

1. Choose **Create cloud save** and confirm. Copy the private `S-` key
   somewhere safe. Anyone who knows it can fetch, change or delete your
   save. The game forgets it when you lock the save or quit.
2. After playing, use **Upload changes**. On a second device, enter the
   key on the same server, **Fetch cloud save**, then **Review download**.
   Compare the profiles before replacing anything. Profiles are transferred
   as a whole. Replays, best-time ghosts and private keys stay out.
3. If another device has already changed the save, the server refuses the
   stale upload. Export a local backup, use **Fetch latest** and decide
   which profile to keep. **Delete cloud save** removes the remote copy.

For a private leaderboard, unlock your cloud save, go to **Friends** and
choose **New board**. Share only the **`B-` invite**. Friends can enter it,
press **Open** and choose **Post times** to share a display name and standard
solo records. Recoveries count. The board keeps your fastest posted time
for each course and lap count. Use the course and lap arrows to compare runs. These boards
take players at their word. They are for friends, with no prize or global
rank. A board holds up to 20 members. A save can belong to eight boards.
Keep the board invite so you can find it again after quitting. Guests can
remove their entry and the owner can disband the board.

## Garage and career

Pick one of [60 cars](garage.md#all-60-cars) in **Garage**. Drag the car to spin it,
try a paint color, then use **Rev engine** and **Test horn**. The Nassin
GRT is a good first car. Try the Skool Bas for a heavier shove or the
Chairman GT if you’ve always wanted to drift an office chair.
Open **Browse** to sort the garage by name, release or stats. Try the
Truk Oleng with its shifting cargo or the duck-covered Odong Odong GT.
Switch to [Cockpit](garage.md#ride-with-your-co-driver) on the road to
see the shift lights and the co-driver hanging on through every bend.

Open **Customize** to pick a livery, decal and race number under **Body**.
Dress the co-driver under **Slime**. **Effects** changes tire smoke, skid
marks and the horn. **Trim**, **Plate** and **Stickers** add kits, wheels,
initials and decals you can drag into place. Preview locked items or choose **Save style**
to keep the outfit for that car. Cosmetics leave its handling unchanged.

**Garage → Career** shows **Stats**, **Unlocks** and the last 40 races in
**History**. Finish once to earn the sailor hat, or win against a rival
to get the crown. Progress lives on this device. In local play the game
records P1's result for the device profile. Check [Goals](garage.md#earn-your-crown)
for XP, challenges, achievements and mastery of the current car.

On the third page of **Stats**, open the **Crew Book** to see the last 24
pairs and trios you drove with. Keep the same display names to count
races together. Finish five for **In sync**, win three for **Crew chief**
or manage three finishes without a hit or recovery for **No deductible**.
Spend 30 seconds in the air together to earn **Frequent fliers**.

**Garage → License** lets you choose a title and color. Turn on **Show
in rooms** if you want other drivers to see your career totals for races,
wins and rams. [See the license and car specs](garage.md#show-your-racing-license).

## Solo race

For your first run, choose **Solo race → Tidepool Bay**, one lap and
**Rivals → Time trial**. Cross the line, aim for the glowing rings and
brake before every sharp bend. When you're ready for traffic, add up to
nine rivals and choose **Chill**, **Quick** or **Wild**.

- **Personal bests** use the circuit and lap count. Time trials, fixed
  races against bots and adaptive races each have their own times.
  Other events, non-cosmetic damage, modifiers, drills, local play and ghost challenges leave
  these records alone.
- **Best-time ghost** in **Settings → Driving** shows your fastest time
  trial when you race alone on the same layout. Older handling versions
  keep separate records. To chase someone else's run,
  [try the two trailer laps](sharing.md#try-the-trailer-lap).
- Open **Rules** to mix [modifiers](#set-up-the-grid) or choose **Plan GP**
  to build a [Grand Prix](#run-a-grand-prix). For a new route, try your
  own jumps in the [Track workshop](circuits.md#track-workshop).

### Practice one corner

Choose a circuit under **Solo race** and press **Practice**. Pick a
starting ring, a section one to seven rings long and a rolling speed of
0, 30, 60 or 90 km/h. Follow the mint route. Finishing the section starts
another attempt. **Recover** discards the attempt and puts you back at
the chosen entry speed. The session shows your last and best times
without changing career results, replays or solo records.

![The drill picker highlights the section you will repeat](media/drills-v07.jpg)

## Choose an event

Select the event name in solo setup or the room. **Circuit** is the
standard race. The host can change events between games. Try **Wrong Way**
on Shibuya Meltdown with two teams of friends, or take a tiny car to
Bedroom Grand Prix for **Hide and Seek**.

Tap any event to watch its animated example. **Pause preview** freezes
the action. Only **Select** changes your setup. Guests can explore every
event while the host picks the next race.

| Kiri Bang! | Road Sabotage |
| :---: | :---: |
| [![The first passenger waits at ring one](media/guide-kiri-v08.png)](media/guide-kiri-v08.png) | [![A marked lane turns into a trap on lap two](media/guide-sabotage-v08.png)](media/guide-sabotage-v08.png) |

All 22 events are listed below. For the ten new events, follow the title
to see the HUD, exact win conditions and a driving tip.

| Event | How to win |
| --- | --- |
| Circuit | Take every ring in order. Cross the final line first. |
| Wrong Way | Alternate grid spots race opposite directions on the same road. Follow your rings, even when traffic disagrees. |
| Hot Potato | Hit someone to pass the potato before the 18-second fuse expires. Finish first or be the last survivor. |
| Cops & Robbers | Get a getaway car across the finish. Police win by catching the whole group. Hit a runner and pin them at low speed to fill the arrest meter. |
| Last Car Standing | Stay on the shrinking disc. If several cars survive 90 seconds, the one closest to the center wins. |
| Infection | Infected drivers spread slime by contact. Stay clean for two minutes or finish before everybody turns. |
| Delivery Disaster | Finish with your cargo. Impacts and falls damage it. A broken load stops the car for a replacement. |
| Tandem Drift | Slide alongside a teammate within 16 m. Closer slides score more. The first finish or 150 seconds ends scoring. |
| Relay Race | Share one car. After every two rings the next teammate takes all controls. Use Pairs, Trios or desktop **Share one car**. |
| The Floor Is Lava | Build a lead before the lava starts moving at 16 seconds. Recovering behind it can end your race. |
| Hide and Seek | Hide among the giant drums in a tiny car. The seeker waits 20 seconds and then has 90 seconds to tag everyone. Use separate screens or solo. |
| Team Racing | Mint and Cherry score by finishing position. Every car contributes, including in a Grand Prix. |
| [Chained Together](events8.md#chained-together) | Elastic links join neighboring cars. Ease off over jumps and get the whole chain across the line first. |
| [Kiri Bang!](events8.md#kiri-bang) | Slow to 32 km/h or less at rings 1, 3, 5 and 7 to pick up or drop off passengers. Finish with the most paid fares. |
| [Haunted Lap](events8.md#haunted-lap) | Race against solid copies of earlier laps. Choose at least two laps and watch your old braking line. |
| [Road Sabotage](events8.md#road-sabotage) | Honk to mark one side of your next ring. A sideways trap appears there next lap. Avoid your own and finish first. |
| [Double Trouble](events8.md#double-trouble) | Two drivers steer separate axles of one car. Use Pairs or desktop **Share one car**. Agree on a line through each bend. |
| [King of the Hill](events8.md#king-of-the-hill) | Steal the crown with a hard bump. Stay above 10.8 km/h to earn time. Longest moving reign wins. |
| [Truck Convoy](events8.md#truck-convoy) | Deliver the truck's cargo. Escorts repair it by driving alongside. Raiders try to smash it before the finish. |
| [Bounty Hunter](events8.md#bounty-hunter) | Ram your marked rival off the road within four seconds of contact. Claim the most bounties. |
| [Boss Race](events8.md#boss-race) | Outrun a giant slime, dinosaur or train together. Clear rings as a group to slow it down and get every driver home. |
| [Impossible Journey](events8.md#impossible-journey) | Damage follows you from stage to stage in a Grand Prix. Repair at rings and win on championship points. |

On the disc and in the hiding area there's no route to recover to.
Keep moving and watch the timer. In track events the order of the rings
still matters. The setup screen flags combinations that need a rival,
more laps, a championship or a shared car.

| Wrong Way | Delivery Disaster | Relay Race |
| :---: | :---: | :---: |
| [![Oncoming cars squeeze past the starting ring at Shibuya Meltdown](media/wrong-way-v07.jpg)](media/wrong-way-v07.jpg) | [![An angkot hits a rival with half its cargo intact](media/delivery-v07.jpg)](media/delivery-v07.jpg) | [![Player two takes the wheel as a second car slides past](media/relay-v07.jpg)](media/relay-v07.jpg) |

## Local play

Desktop builds and desktop browsers offer local play. On phones and
tablets choose **Solo race** or **Play online**. Each mobile player needs
their own screen, even with a gamepad. Mobile players can join a room
with friends sharing a desktop.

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
sees the same road and can use the horn or move the camera. Two players
can steer a separate axle each in **Double Trouble**. With two or three
players, **Relay Race** hands over the whole car every two rings.

![Four players approach a Sakura Ridge jump with three bots and three seconds left until the next elimination](media/split-v05.jpg)

Each split-screen driver can change their camera independently. Hold **Look back** to check behind you. Split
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
| Manual shift up / down | E / Z | L / K | Click R3 / L3 |

The keyboard halves use fixed keys. The pad column shows the defaults.
[Changing a button](controls.md#driving-buttons) changes it on every local pad.
**Esc** or **Start** pauses everyone.
If an assigned pad disconnects, reconnect it before resuming.

### Split screen online

On desktop, two to four people can race from the same computer alongside
friends on other devices. Each local driver takes one of the ten seats in
a **Classic** room. A phone or tablet can join as an individual racer.

1. Choose **Play online** and create or join a Classic room. Open **Split
   screen** beside **Adaptive**. If the room is full, wait for a free seat.
2. Set the driver count. The [local layouts](#local-play) work here too.
   Two people can share a keyboard. Each additional driver needs a gamepad.
3. Choose a guest name, car and paint for each extra seat. P1 keeps the
   saved profile and changes cars through **Garage**. Choose **Add drivers**.
4. Wait for all local seats to connect, then press **Ready all**. The
   circuit loads once for the group. The host starts the race as usual.

![Two friends share a screen in the same online race on Orbital Mistake](media/hybrid-v07.jpg)

Each player gets a camera, controls, ping, race position and controller
feedback. A finished player can watch the leader while the others race.
In Bounty Hunter and Road Sabotage each driver gets their own objective
panel and map marker. Everyone looking at the screen can see all the tiles.
P1 hears the stereo mix and owns the microphone and reaction controls. Guest seats do
not publish P1’s license or earn progress on P1’s profile. **P1 practice**
lets the first driver warm up while the others wait in the room.

Opening the menu stops input from this computer while the online race
continues. If a pad disconnects, plug it back in to regain control. Other
drivers can continue. The game reconnects each network seat separately.
If the host role moves to a guest, the same room controls remain available.

After a rematch, open **Local** to change assignments or **Remove guests**
to go back to one driver. Changing to a shared-car mode or **Hide and Seek**
releases guests. Use separate screens for these modes. **Leave**
exits the room for the whole computer.

## Host a room

Everyone needs the same server and **v0.8.0** clients (protocol 8). Share the hostname
with friends alongside the room code. A six-character code works only on
the server that issued it. Native clients take the hostname in **Play
online**. Browser players use the site hosting the game.

On a phone, tap **Done** after typing your name to close the keyboard.
If an invitation already filled in the code, **Done** joins that room.
With an empty code, you can **Create room**, **Find a room** or type a code.

To try an online room on one computer, run this from the repository root
with Go 1.26 or later. Open two clients or add a bot for a practice race.

```sh
go -C server run .
```

1. Open **Play online** and enter `localhost` for this local test. The
   editor defaults to this address. Enter a name and choose **Create room**.
2. Share the code. Other drivers enter a name and the code, then select
   **Join**. **Classic** fits ten drivers. Switch to **Pairs** or **Trios**
   or one of the [blind crew modes](#blind-pairs-and-trios) before inviting an
   eleventh person. Shared rooms fit twenty people.
3. Choose a circuit and 1–5 laps. Open **Race rules** to add bots, choose
   a series and combine modifiers. Guests can inspect these settings.
   To race on your own layout, pick a saved [Workshop](circuits.md#track-workshop)
   circuit after the 40 built-in tracks. The room sends it to everyone.
   To edit a draft together, open **Workshop** in the room and
   [invite friends to build and test](circuits.md#build-together).
4. Use **Garage** for your own car. **Live garage** shows everyone's
   selections as they change, including bots. Select a driver, drag to
   spin their car, then try **Rev engine** or **Try horn**. Select
   **License** to see a driver’s card if they shared it.
5. Ask everyone, including the host, to press **Ready**. Each client loads
   its course, cars, flyover views and the selected weather effects.
   Look for **Loading** in the player list while a
   friend prepares the track. Once every row says **Ready**, the host can
   start. If the setup changes, check your row and ready up again.

Check the **bars and milliseconds** under each person's status before
starting. Each row measures one player's round trip to the room server.
Four bars means up to 80 ms, three up to 150, two up to 250 and one
above 250. Values refresh about every two seconds. An empty meter with
**— ms** is waiting for a sample. **Lost** means the connection dropped.
Your own **Ping** at the top includes the game processing the reply,
so it can differ slightly from your row.

![A six-person Blind Trios room with each driver’s ping](media/room-v07.jpg)

### Friends, clubs and chat

Join by room code without an account. For a friends list, choose
**Play online → Friends & clubs** and create a profile on the same server.

- Keep the private **F-** key to yourself. Give a friend your public **D**
  code. They send a request and you accept it. Once you're in a room, open
  **Friends → Invite**. They have five minutes to choose **Join**.
- For a group, open **Party** and **Follow** a friend for this session.
  The leader can choose **Invite my party** from a new room. Refresh to
  see invitations. They don't reserve seats or interrupt a race.
- Under **Club**, choose a name, emblem and color. Share your **C-** invite
  with people you want in the group. Each player can belong to one club of
  up to 20. The owner can remove a member or change the invitation code.
- In the room, use **Chat** before the race. **Mute** hides a player's
  messages, reactions and voice for you. The host can pause someone's
  chat for the room. **Block** in Friends stops requests and invitations.
  Keep personal details and private keys out of chat.

Friend accounts, [cloud backups](#cloud-saves-and-friends) and room codes
are separate. Keep a copy of each private key you intend to use again.

| **Friends** · Join an invitation | **Lobby** · Check each connection |
| :---: | :---: |
| ![A sample friends list with a room invitation and public ID](media/friends-v08.png) | ![Five drivers in the lobby with individual ping readings](media/room-v08.png) |

### Invites, public rooms and presets

- Rooms start private. Under **Invite**, show the QR to a friend. With a
  short public HTTPS address and the Web game at the site root, it opens
  the site with the code filled in. A local address, long address or custom socket path produces a
  code-only QR. For server-only hosting, copy the printed code instead. Enter that code on the same server.
- A host can choose **List publicly so anyone can join**. Players on that
  server can open **Play online → Find a room** to see open listings,
  rules, occupancy, region and their round trip to that server. **Unlist**
  hides your listing. Anyone with the code can still join.
- **Invite** has four local preset slots. Save a course, lap count, mode,
  event, rules and schedule together. Loading a preset as host resets the
  cup and clears readiness. It does not save the room's invite code or
  player list.

![A private room with a sample invitation and four preset slots](media/room-tools-v07.jpg)

![Live garage showing Lotus's checkered MacLarin 756 and the crew's current choices](media/room-garage-v05.jpg)

### Practice while you wait

Choose **Practice** before you ready up. Up to ten people can drive the
selected circuit together. Everyone gets a car and all six controls, even
in Pairs or Trios. **Reverse Circuit** carries over. There are no bots,
other modifiers, points, recordings or time limits. Already ready?
Press **Unready** first.

Open the race menu and choose **Back to room** to change cars or press
**Ready**. Changing the circuit or its direction brings everyone back.

![Free driving on the room’s circuit before the race](media/practice-v06.jpg)

### Talk to nearby drivers

In **Settings → Audio**, change **Proximity chat** from **Off** to
**Listen** or **Hold to talk**. While practicing, counting down or racing,
hold **V**, **D-pad up** or the **Hold to talk** button. Allow microphone
access if prompted, then hold again. Release to stop. Use **Voice level**
to set the volume or **Mute** beside a driver's name to silence them.

Listeners within 60 m can hear you, including rivals. In
[Broken Telephone](#crew-challenges), the driver and navigator have to
go through the messenger to talk to each other. Voices move
with the cars in stereo. The room server relays the sound and the game
keeps it out of replays. Other people may record you. For private cues
without a microphone use the [crew radio](#share-a-car).

![Audio settings with Hold to talk and the voice volume slider](media/sound-v06.jpg)

### Choose the next track together

Open **Vote for map** or **Map votes**. Tap a built-in track to vote,
pick a different one to change your mind or use **Withdraw vote**. The badge on each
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
- Mix **40 modifiers** across **Classic**, **Risk**, **Chaos**, **Road**
  and **Crew**. Choose **?** on a rule for the details or **Randomize**
  to preview a selection.
  Toggle cards or choose **Clear modifiers** to start over. **Apply** commits
  the selection. Only the host can change the room's rules.
- **Damage** starts on **Cosmetic**. **Arcade** adds tire wear, heat, bent
  steering, punctures and rolls. **Hardcore** can rip off a wheel. Park
  beside a checkpoint on a mint pad for two seconds to repair the car.
  Read the [handling and pit guide](mechanics.md) for driving tips.

![The Chaos tab with Magnet Cars, Slippery Slime, Bouncy Suspension and Shrinking Road selected](media/chaos-v07.jpg)

### Does everyone get the same weather?

**Yes.** Enable **Unstable Weather** for changing conditions. The server
uses the race clock for grip and wind. Every client uses that same tick
for the weather phase, including after a reconnect or when spectating.
Clients can render different numbers of particles. Network delay may put
their pictures a few frames apart. **Fog of War** adds permanent fog. [See the weather cycle](mechanics.md#what-everyone-sees).

### Modifier guide

| Classic | What to expect |
| --- | --- |
| Black Ice | Even longer slides. Start braking before the bend. |
| Low Gravity | Longer jumps and more hang time. |
| Bumper Cars | Hard collisions deliver triple the normal shove. |
| Tiny Trouble | Smaller cars with matching collision shapes. |
| Random Garage | Everyone draws a car on the grid. Lobby choices return after the race. |
| Sudden Death | Every 30 seconds the last active car drops out. The sole survivor wins. If a car crosses the finish first, eliminations stop. |
| Reverse Circuit | Race the other direction on a route with rebuilt jumps and checkpoint order. |
| Unstable Weather | Conditions change every 15 seconds and blend over five. Rain and snow cost grip, fog cuts visibility and gusts push cars sideways. |

| Risk | What to expect |
| --- | --- |
| No Brakes | Coast to slow down. The handbrake is disabled. You can still reverse from a stop. Split controls exclude this rule so each person keeps a job. |
| Shared Fate | A springy tether links neighboring cars on the grid. With an odd grid, the last three form a chain. |
| Growing Cars | Land a hard hit to grow 10%, up to 50% bigger. Combine with Tiny Trouble to start small. |
| Random Steering | Watch the countdown. Everyone’s left and right swap for three seconds in each 18-second stretch. |
| Explosive Horn | Honk to push rivals within 14 m. The pulse recharges every five seconds per car, even in a crew. |
| Blind Driver | In an online crew, the driver assigned Left loses their road view. Teammates call the turns. |
| Musical Cars | Each new lap gives you the next car from the starting grid. Keep your paint, style and crew. |
| One Wheel Missing | A rear wheel comes off. Expect less rear grip and a pull to the right under power. |

| Chaos | What to expect |
| --- | --- |
| Earthquake | Watch the warning and brace for a 2.5-second shake every 20 seconds. |
| Magnet Cars | Cars moving within 18 m pull toward one another. |
| Repulsion | Push nearby cars away within 9 m. Combine with Magnet Cars for a close-range shove and a longer-range pull. |
| Invisible Rivals | Rivals vanish for three seconds out of every 12. Listen for engines and horns. |
| Slippery Slime | Avoid slicks left by the car ahead. A hit costs grip for up to 2.5 seconds. |
| Bouncy Suspension | A hard landing sends you back into the air. |
| Shrinking Road | Each new lap by the leader turns more of the road into a striped shoulder for everyone. |
| Fog of War | Thick fog cuts the view to 32 m, even during clear weather. |

| Road | What to expect |
| --- | --- |
| Loose Cargo | Cars shed crates into the racing line. The first rival to clip one loses speed. |
| Double Back | On a race with two or more laps, crossing the line turns your car around at speed. Watch for oncoming traffic. |
| Flooded Lanes | Ease off before the standing water. Turning hard on a flooded patch can send you sliding. |
| Mud Bath | Pick a dry line. Soft ground slows the tires. |
| Sand Trap | Loose sand pulls the car sideways. Leave a little room beside you. |
| Crosswinds | Watch for gusts on exposed stretches. Light cars move farther in the wind. |
| Breakaway Road | Drive clear of cracking sections before they drop away. |
| Fuel Stops | Coast to stretch your tank and stop on a mint pad to refill it. Running dry limits your speed. |

| Crew | What to expect |
| --- | --- |
| Tow Rescue | Honk beside a stranded car to tow it. Watch for the line between the two cars. |
| Blowouts | Prolonged slides at speed can burst a tire. Lift when you see the warning. |
| Night Shift | Use the headlights and checkpoint rings to judge the road ahead. |
| [Trust Fall](#crew-challenges) | Share controls in Pairs or Trios. Your assignments change every 15 seconds. |
| [Broken Telephone](#crew-challenges) | In Blind Trios, a messenger relays the navigator's directions to the driver. |
| [Remote Mechanic](#crew-challenges) | A teammate shifts gears, cools the engine and repairs damage for the driver. |
| [Backseat Camera](#crew-challenges) | Give the camera controls to a friend while you drive. |
| [Race Director](#spectator-picks-and-race-director) | A spectator or the game calls disasters. Everyone gets a warning before they hit. |

Try **Shared Fate** with **Explosive Horn** if you want to know how far
you can shove a friend before they pull you off the same cliff.

### Run a Grand Prix

In **Race rules → Series**, choose **3**, **5** or **10** races. To
pick the exact order, open **Plan GP** in solo, local play or the host's
room. During an online series, open the **GP** table to find **Plan GP**.

1. Set the round count. Select a round, then use the arrows under the
   preview to choose a built-in track and event. You can repeat favorites.
   The event list follows the current mode and rules. For **Impossible
   Journey**, select it in setup and keep it for the entire championship.
2. **Save order** keeps a preset in one of three slots. **Load** brings
   it back when your crew and rules are compatible. Choose **Use schedule** to start with that order,
   or **Random order** for a draw. Set the laps and rules in race setup.
3. Offline, choose **Next race** to continue and **New series** after
   the final round. **Race setup** ends the series. For a random order
   your chosen circuit comes first, followed by fresh draws.

![The championship creator with circuit previews and preset slots](media/planner-v06.jpg)

Online, the **GP** table shows points, wins, previous circuits and the
next stop. Each crew member earns the car's points. Switching jobs or
changing cars preserves your score. Giving up your seat loses it.

Before each start, the room checks every remaining round. **Double Trouble**
needs an even number of people in Pairs. **Relay Race** needs at least
two people sharing a car. Bots can fill rival slots in other events.
If someone leaves, invite a replacement or edit the plan. A round of
**Hide and Seek** requires separate screens until that round is over.

| Place | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | DNF |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Points | 25 | 18 | 15 | 12 | 10 | 8 | 6 | 4 | 2 | 1 | 0 |

In a **Points GP**, the highest score wins. Race wins break ties. After each round the host
chooses **Back to room**. The next stop follows the schedule or comes
from the unplayed tracks. The host can replace just that round by choosing
a circuit or applying a vote. **Changing the schedule or series length
resets points.** So does confirming **Restart series** or returning to
the room after the final round.

For **Knockout**, start with at least two cars in Classic. Tap **Points GP**
in the planner to change the format. Points seed up to four cars for the
last two rounds. First faces fourth and second faces third in the semis.
Finish ahead of your opponent to advance. An empty slot gives a bye.
The two winners race for the championship. Other cars can still win
the round as wildcards. Team Racing and Impossible Journey use points.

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

For **Blind Driver**, give the steering seat both turns and let the
other seats call bends a second early. The blindfold follows the **Left**
action when you swap jobs. A teammate covering all six controls during
a disconnect keeps the road in view.

### Blind Pairs and Trios

For a full navigator game, the host picks **Blind pairs** or **Blind trios**
in **Mode**. Open **Edit crews** and swap names to choose who drives.
The captain owns **all six actions**. The driver sees a small opening onto
the road, with no minimap or mirror. One or two navigators see the course,
mirror and minimap, but cannot move, recover or change gears for the car.
Everybody can honk and send calls. This split stays fixed for the race.
When the driver loses connection, the guides wait for the driver to return.

| Driver | Navigator |
| :---: | :---: |
| ![The driver sees a sliver of road and hears a call for left](media/blind-driver-v07.jpg) | ![A guide has a clear view of the same course and the minimap](media/blind-guide-v07.jpg) |

Try giving one guide the turns and the other the jumps. Call **Brake!**
before the bend and **Go!** as soon as the driver has the ramp lined up.

![Blind driver on a phone with a call to turn left and all six touch controls](media/blind-mobile-v07.jpg)

### Crew challenges

Open **Race rules → Crew** online. Pick one challenge for your shared
car. Each replaces Hot Swap and the Blind Driver modifier. For a handoff
every two gates or separate front and rear steering, choose the **Relay
Race** or [Double Trouble](events8.md#double-trouble) event instead.

**Trust Fall** works in Pairs or Trios. Every 15 seconds the server deals
another even split of the six actions. Read the countdown, release your
old buttons and press the new ones. A driver covering a disconnected
friend can temporarily have extra jobs.

**Remote Mechanic** and **Backseat Camera** give the captain all six
driving actions. Helpers use the four crew radio slots below. If the captain
disconnects, a helper takes over the car until they return.

| Helper | 1 or ← | 2 or ↑ | 3 or ↓ | 4 or → |
| --- | --- | --- | --- | --- |
| Remote Mechanic | Shift down | Cool engine and tires | Fix wheels and steering | Shift up |
| Backseat Camera | Look left | Look forward | Look behind | Look right |

Arrows here mean the **right stick**. Touch players can tap the matching
actions. The mechanic needs Arcade or Hardcore damage. **Cool** recharges
in eight seconds and **Fix** in twenty. Both helpers in a trio share
these timers. A side or rear camera returns to the front after four seconds.

| Trust Fall | Remote Mechanic | Backseat Camera |
| :---: | :---: | :---: |
| [![Countdown before a new split](media/crew-trust-v08.jpg)](media/crew-trust-v08.jpg) | [![A helper cools the car](media/crew-mechanic-v08.jpg)](media/crew-mechanic-v08.jpg) | [![A teammate turns the camera](media/crew-backseat-v08.jpg)](media/crew-backseat-v08.jpg) |

**Broken Telephone** needs Blind Trios with three people per car. The
navigator sees the road. The messenger has limited visibility and passes
calls between the navigator and the blind driver. The driver alone can
steer, accelerate, brake, drift or recover. Try the sequence below.

| Navigator | Messenger | Driver |
| :---: | :---: | :---: |
| [![A navigator sees the bend and calls Right](media/crew-navigator-v08.jpg)](media/crew-navigator-v08.jpg) | [![The messenger sees the navigator’s message](media/crew-messenger-v08.jpg)](media/crew-messenger-v08.jpg) | [![The driver reads the messenger’s call](media/crew-driver-v08.jpg)](media/crew-driver-v08.jpg) |
| Spot the bend. Tap **Right!** | Read the call. Repeat **Right!** | Turn right when you receive it. |

Only the messenger can talk directly to both others in the game. That
restriction covers crew calls, reactions, horns and proximity chat. Each
player can still honk. Rivals can still hear you. If the messenger drops,
the other two cannot bypass the relay.

### React to other cars

Send **Haha**, **Nice!**, **Sorry** or **Ref!** to the room. In a crew,
choose **React** first. Use the on-screen shortcuts, flick the right stick
or press the displayed keys. **Back / Select** on a pad switches between
radio calls and reactions. Calls stay with your crew. Sending one reaction
returns to crew calls.

## Join late or reconnect

Use **Join** with the usual code during a race. If there's a spare human
seat, you enter as a spectator. Switch cars with the arrows, left/right
keys, D-pad or **LB / RB**. The sound follows your camera. Spectators
can watch the race and its replay without steering, sending calls or
earning race points. When the host returns everyone to the room, choose your
car and press **Ready** to race. Use **Auto** (Tab or Y) to follow nearby battles,
overtakes and impacts. Picking a driver yourself switches to **Manual**.

### Spectator picks and Race Director

| **Make a pick** | **Call a disaster** |
| :---: | :---: |
| ![A spectator chooses ten play points for Mochi](media/prediction-v08.jpg) | ![Race Director controls above the spectator strip](media/director-v08.jpg) |

As a late spectator in a race with two or more cars, follow the driver
you think will win. Pick **10**, **25** or **50** play points before
the first minute ends or anyone finishes. Use the on-screen arrows or
**Up / Down**, then **Enter** or **A**. You get one prediction. Making
a pick rules you out as Race Director.
The room pays twice the stake for a correct pick, returns it if nobody
finishes and keeps it on a wrong pick. Play points have no cash value.

If **Race Director** is on, the first eligible spectator can call a
disaster. Without an eligible spectator, the game makes the calls.
Choose with the arrows, then tap **Call** or press **Enter / A**. The
budget starts at 50, gains one point per racing second and caps at 100.
Everyone gets four seconds of warning. After a disaster ends, wait ten
seconds to call another. If the director leaves, the balance, warning
and cooldown stay with the room. Prediction points are separate.

| Disaster | Cost | Duration | What drivers can do |
| --- | ---: | ---: | --- |
| Thunderstorm | 25 | 15 s | Brake before turning. |
| Dino herd | 35 | 10 s | Leave room to pass between dinosaurs. |
| Fridge fall | 20 | 8 s | Get clear of red targets. |
| Low gravity | 30 | 12 s | Lift before the ramp. |
| Traffic jam | 30 | 10 s | Pick an open lane early. |
| Bridge out | 40 | 10 s | Brake or take the shoulder. |
| Blackout | 20 | 12 s | Follow the glowing rings. |
| Earthquake | 55 | 30 s | Stay well away from the road edge. |

### Connection and recovery

The lobby shows each driver's round-trip ping to the server. The race HUD
shows yours. Turn on **Settings → Display → Network details** for jitter
(uneven updates), the age of the last update, queued input ticks and
**Corr**, the remaining correction to your car's position in metres.
**Gaps** estimates the share of scheduled 20 Hz snapshots skipped over
the last five seconds. The server or client may replace an older update
with a newer one. This figure cannot measure packet loss over WebSockets.
On an uneven link the game briefly keeps more history for rival movement
and eases back to a 50 ms buffer when delivery settles.

If the link drops, leave the game open. The client retries for up to 25 seconds
and the server reserves your seat for 30 seconds. The race continues.
In ordinary Pairs and Trios, teammates take over missing actions until you
reconnect. In Relay, the next connected driver takes over. In blind crews,
the driver's controls stay with the driver. Closing the app
or choosing **Leave room** ends automatic recovery. If the host disconnects,
another connected driver takes over. Check the **Host** label when you return.

If everyone in a car disconnects during a road race, a temporary bot
can take over after one second. It gives control back on reconnect and
stops at the last ring. You must drive the finish yourself. Practice,
blind challenges, Last Car Standing and Hide and Seek have no stand-in.

## Read the results

After a big hit or a close finish, **Skip** takes you past the slow-motion
reel. **Highlights** can show a crash, a long jump, a fall and a photo
finish with the gap in milliseconds. Use **LB / RB** or select tabs for
**Standings**, **Awards**, **Grand Prix**, **Unlocked** and **Podium & bill**
when available. Save your replay before moving on.

**Podium & bill** puts the top three finishers on stage. Use the arrows
beside the name to compare rams, recoveries, airborne distance and longest
fall. **Most contact** shows who bumped you most this race. **Session rival**
counts contacts across rematches. The damage estimate is a joke. Nobody
owes money or loses points.

Use **Friendship** after the race or **Last race → Friendship report** in
the room to compare wins, crashes, jumps, speed, horns and the imaginary
repair bill in rupiah. Check everyone’s names and scores before sharing
the picture.

| **Podium & bill** | **Race awards** |
| :---: | :---: |
| [![The slime podium and a driver’s insurance bill](media/receipt-v06.jpg)](media/receipt-v06.jpg) | [![Awards for contacts, airtime and drifting](media/awards-v05.jpg)](media/awards-v05.jpg) |

| **Compare the session** | **Revisit your crew** |
| :---: | :---: |
| ![A four-race friendship report with honks, bumps and a Save PNG button](media/recap-v08.png) | ![Two returning teammates see their progress toward four crew badges](media/duo-v08.png) |

### Crew Book

In **Career → Stats**, page past your personal totals to see up to 24
recent pairs or trios. The game groups shared rides by display names on
this profile. Switching seats keeps your history. A new name starts a new
entry and two crews with the same names will share an entry. Press **Forget
this crew** twice to clear one record.

The in-sync score gives you credit for finishing, keeping a clean car,
making the podium and winning. Try to earn these four badges together.

| Badge | Goal |
| --- | --- |
| In sync | Finish five races. |
| No deductible | Finish three races without a hit or recovery. |
| Crew chief | Win three races against other cars. |
| Frequent fliers | Spend 30 seconds in the air together. |

### Crash Court

After a multiplayer collision the **Crash Court** tab can put two drivers
up for a vote. Watch the impact when your recording covers it, then pick a
driver or **Racing incident**. Each racing seat can vote once. On a shared
desktop use **P1 ›** to switch voters. Spectators can watch. Votes never
change the finishing order, points or the next grid.

![A split decision in Crash Court after an arena collision](media/court-v07.jpg)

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
speed to 4×. Open [Replay Studio](replays.md#replay-studio) for frame stepping,
custom camera paths, a crash compilation, photo lighting and desktop movie
export with optional stereo game audio. Try **Hits → What If?** to rewind
five seconds and drive, or **Compare** to follow two drivers. Choose
widescreen, vertical 9:16 or **Auto vertical clip** for a highlight edit.
The [impact view](replays.md#inspect-a-hit) helps you read the approach
speed, estimated hit direction and impact strength in the game. **What If?** is private practice.
It cannot change the result or earn rewards.

1. Choose **Save replay** on the results screen. From the home screen
   open **Replays**, select the recording and choose **Export**.
2. Share the `.sdr` file or the complete replay code. Recordings include
   driver names, outfits, horn events and the track code for Workshop
   races. Voice, crew calls, licenses and room codes stay out.
3. Your friend chooses **Replays → Import**, opens the recording, then
   chooses **Ghost race**. Pick a finisher and a car, then **Race ghost**.
   The recorded car drives its original line and can't hit you.

Ghost challenges require a recording that includes the start and a
finisher. Partial recordings, **Sudden Death** and **Random Garage**
remain watchable. See the [sharing guide](sharing.md) for transfer
options and the [replay guide](replays.md) for storage and compatibility.

## Pick a circuit

All [40 built-in circuits](circuits.md) have original music. **Reverse
Circuit** rebuilds the jumps and checkpoint order, giving you **80 routes**.

- **Learn the ice** on Tidepool Bay, Soda Mesa and Moonlight Pines. The
  roads are wider and there are two or three jumps per lap.
- **Try four jumps** at Midnight Bayshore, Sakura Ridge, Seine Sprint,
  Fuji Frost, Bali Breakers, Monaco Rush or Amalfi Dive.
- **Take on five jumps** at Aurora Fjord or Caldera Run. Look for Arctic
  fishing ports on the fjord and 117 m of relief around the volcano.
- **Dodge moving obstacles** on [six five-jump circuits](circuits.md#the-six-hazard-circuits-from-v06).
  Swiss Cheese, Rush Hour, Dragon's Spine, Kitchen Disaster, Port Panic
  and Spaghetti Junction each have two narrow shortcuts. The hazards
  wake up when at least two cars race, including bots.
- **Survive six jumps** on [ten expert circuits](circuits.md#ten-expert-circuits).
  Dodge crossing mammoths at Stone Age Shakeup or thread a dinosaur herd
  at Dino Stampede. Check the route guide for hazards and shortcuts.
- **Try seven jumps** on [twelve master circuits](circuits.md#twelve-master-circuits).
  Aim between delivery boats on Jakarta Banjir, cross a volcano at Bromo
  Breakdown or fight for a dry line on Venice Disaster.
- **Build a circuit** from the home screen in [Track workshop](circuits.md#track-workshop).
  Test it, save it for your next race or send a friend the track code.
  Open **Share → Community circuits** to [find or publish a track](circuits.md#find-and-publish-circuits).

![Sakura Ridge, with a cable car over the cherry trees](../client/world/previews/sakura.png)
![A sunset jump over the river in Seine Sprint](../client/world/previews/paris.png)

## Race rules

These are the standard Circuit rules. [Other events](#choose-an-event)
can use different objectives, timers or arenas.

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
- **Slipstream** builds when you follow a moving rival closely on the
  pavement. Line up behind them within 22 m and keep the gas down. Watch
  the percentage climb, then pull out to pass while the extra thrust lasts.
- **Dirty tires** cost grip when you come back from grass at speed.
  Give them 2.5 seconds on pavement to clear. Both dirt and slipstream
  work with all modifiers off.
- Offline rivals match P1's base speed and acceleration except in Musical Cars.
  They keep their own mass, steering and grip. **Chill** leaves room,
  **Quick** fights for a passing lane and **Wild** aims for your bumper.
  Rivals have to brake before jumps and recover at the same rings as you.
- Online, each car starts with its [garage specs](garage.md). The light
  Matsa Comet picks up speed quickly. The Toyoda 86B has the least grip.
- A hard hit can swing a door open or send bodywork flying. **Cosmetic**
  damage leaves performance intact. In **Arcade** and **Hardcore**, [stop on a
  mint pad](mechanics.md#damage-and-pit-stops) for repairs. **Recover**
  puts you back at the checkpoint with mechanical damage intact.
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
| Manual shift up / down | E / Z | Click R3 / L3 |
| Horn | H | LB |
| Online crew radio | 1 / 2 / 3 / 4 | Right stick ← / ↑ / ↓ / → |
| [Hold to talk online](#talk-to-nearby-drivers) | V | D-pad ↑ |
| Recover | R | Y |
| Change camera / look back | C / Q | X / RB |
| Race menu | Esc | Start |

Use the D-pad or left stick in menus, **A** to select and **B** to go back.
Use **LB / RB** to cycle cars or switch settings tabs. Select a text field
to enter a name or room code with the controller. **X** deletes a character,
**Y** switches case and **Start** saves your entry.

In **Settings → Controls**, select a keyboard action and press a new key.
Choosing a key that already has a job swaps the two actions. **Esc**
cancels. The arrow keys always drive. If your gamepad turns the car when
you let go of the stick, raise **Stick deadzone** a little.

Open **Controller setup** to remap the 11 driving actions. Choose the
action, press a button or trigger and check the swap before saving. Try
**Button pedals** for A to accelerate, X to brake and RB to drift. The
**Calibration** tab shows your raw input next to the corrected values.
See [controller calibration and touch setup](controls.md).

**Gamepad vibration** adjusts the buzz from a slide or rough shoulder and
the stronger jolt when you get hit or land a jump. Split-screen pads follow
their own cars. Everyone sharing one car feels its impacts. Pausing, losing
focus, disconnecting a local seat or finishing stops that seat's motor.

### Mobile controls

Hold the screen horizontally. In **Settings → Mobile**, choose **Buttons**,
**360° joystick**, **Steering wheel**, **Slide** or **Gyro**. Use the live
preview to test the layout. Raise **Edge spacing** to bring both hands inward.
On the joystick, push up for gas and down to brake or reverse. Use **Drift**
above the brake or hold the clear road between the two control groups.
All layouts support multiple fingers. In an online crew you see your own
driving actions, the horn and the crew radio. A Blind navigator keeps the
horn and radio, with the driving controls hidden.
In **Manual** transmission, swipe up or down on the gas pedal to shift
while accelerating. Bring your thumb back to the starting point before
the next shift. In ordinary crews the teammate responsible for gas
controls the gears. In **Remote Mechanic**, helpers do the shifting.

**Settings → Mobile → Impact vibration** controls phone feedback separately
from your gamepad. Set either slider to zero to turn that feedback off.
Phone pulses are short and limited to impacts and landings. Browser and
device support varies. See [Godot's handheld vibration notes](https://docs.godotengine.org/en/stable/classes/class_input.html#class-input-method-vibrate-handheld).

Choose **Edit & try controls** to drag a control, nudge it with the
arrows or **Swap sides** for the whole layout. Use **−** and **+** to
resize a control from 70% to 140%. Tap **Try controls** to test with
both thumbs, then **Back to edit**. **Undo** and **Redo** cover up to
32 edits. **Reset control** restores one button and **Reset layout**
restores the whole set for that steering style. Choose **Save** to keep it.

![The touch layout editor with the joystick on the right and gas resized to 110%](media/touch-v08.png)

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

![Display settings with independent effects and connection details](media/display-v06.jpg)

- **Driving** sets the camera distance, steering sensitivity, shake and
  rear-view mirror. Choose the [transmission, suspension and countersteer
  assist](mechanics.md#catch-a-slide) here. The mirror starts on and refreshes every rendered
  frame in single-view races. Lower **Mirror detail** to save rendering time.
- **Display** controls graphics, tire effects, the FPS counter and limits
  of 30, 60, 90 or 120 FPS. Choose **Off** to remove the game cap.
  For smoother split-screen racing, try **Auto resolution**. It can lower
  the 3D resolution while keeping the instruments sharp.
  On phones, Auto reacts faster to slow frames and simplifies distant
  suspension movement. **Auto** mirror detail can reduce its pixel count
  while still drawing every frame. Pick a fixed mirror tier to override it.
  Set **Shadows**, **Reflections** and **Particles** individually or use
  **Auto** to follow the graphics preset. **Color assist** offers Protan,
  Deutan, Tritan and Contrast modes.
- **Audio** has separate sliders for master volume, music, engines and
  effects, plus [nearby voices](#talk-to-nearby-drivers). Lower music if
  you want to hear a passing car sooner.

Opening the race menu pauses solo and local play. **Online races keep
running** while you adjust settings.

![Track preview and race loading progress](media/loading.png)

While you pick a car or wait in the lobby, the game prepares stock cars
between inputs. Native builds also preload the selected circuit. Workshop
and two-way routes build their terrain, road and landmarks in stages behind
the loading screen. Changing course replaces the previous selection.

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
