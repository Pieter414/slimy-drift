extends RefCounted
## Source of truth for the searchable handbook. Data-driven lists keep the
## picker, read-only guest view, search results and explanations in step.
const Notes := preload("res://client/help/race_notes.gd")
const Preferences := preload("res://client/help/settings_notes.gd")
const Data := preload("res://client/game/catalog.gd")
const Courses := preload("res://client/help/course_tips.gd")
const Garage := preload("res://client/game/garage_guide.gd")
const Disasters := preload("res://client/game/disasters.gd")
const CHAPTERS := {
	"Start": {
		"first": ["Your first race", "Choose Race, then Circuit, Tidepool Bay and one lap.", "Leave the modifiers off. Aim through each glowing ring and cross the checkered line. A fall costs race time. Recover puts you back at the last valid ring with no extra time penalty.", ""],
		"navigation": ["Find your way around", "Open Race for solo, practice, championships or desktop Local play.", "Multiplayer opens online rooms. Your career and Friends sit above Race. Open Studio to watch a replay, edit a highlight or build a track. Press F1 on a keyboard to open this guide.", "navigation"],
		"bot_lab": ["Bot Lab", "Race or watch Stage 2 and the original Quick Pro for one lap.", "Import a .sdbot file to replace the untrained teacher. Speed Demon is a selected learned driver. Match cars and swap lanes to compare solo pace. Contact adds traffic and moving hazards. Home clears the setup and driver.", "bot_lab"],
		"lab_watch": ["Watch bots", "Use the arrows to follow a car. Tab turns automatic camera changes on or off.", "Space toggles Fast finish. On a controller use the shoulder buttons to switch cars, Y for automatic changes and A for speed. The first sector starts at green. Mint marks the fastest times in each column.", "bot_lab"],
		"lab_inputs": ["Bot controls", "Watch the line below the driver’s name. Stock plan means no change to the base pilot.", "Target is the requested change to corner speed before the cap. Line shifts the lane target in meters. Positive values move right. Direct drivers show steering, gas or brake, and Drift for the handbrake.", "bot_lab"],
		"lab_lanes": ["Compare both lanes", "Choose Watch bots, Solo pace and Match cars.", "After both bots finish without resets and clear all jumps, choose Swap & race. Each bot now starts in the other lane. Compare their left and right times and the sum of both runs. Race again starts a fresh comparison.", "bot_lab"],
		"road_trip": ["Story Mode", "Bloop found a shortcut to Bali. Start with the Henda Sprint at Tidepool Bay.", "Clear 40 main missions to reach 100%. Take optional detours for more cars and stars. Mission rules are fixed. The garage and circuits you unlock here only limit Story Mode. Other races still have all 60 cars and 40 tracks.", "track/tide"],
		"story_stars": ["Road trip stars", "Meet the main goal first. Go back for the two bonus stars whenever you like.", "Pause to check your goal. After two misses, some stops offer Get help for a one-star challenge. Practice and playing the rules with friends leave your trip unchanged.", "quick"],
		"race_presets": ["Race presets", "Open Presets in Race, Local play or a room to pick a ready-made setup.", "Review the track, event and rules before applying. Keep the track or shuffle it. Save your own setup in My races. Use Copy code to share a named setup. Only the host can apply one in a room.", "navigation"],
		"preset_codes": ["Share a race", "Copy a preset code and send it to a friend. Use Import to preview a code before saving.", "Anyone with the code can read the preset name, rules and track, including a Workshop layout. The code contains no room invitation or player details. Check crew and rival requirements before you race.", "quick"],
		"quick": ["Quick Race", "Start your last compatible solo setup using your current car.", "The button shows the opening circuit. It remembers rivals, laps, event, rules and series. Story Mode, practice, local play, Workshop tests, Bot Lab and replays leave the shortcut alone. With no saved setup, start a Circuit race.", "quick"],
		"favorites": ["Favorite cars and circuits", "Tap the star to save a car or circuit.", "Open Garage, then Browse, or tap the circuit photo in Race. Select Favorites to show your saved choices. Removing a star keeps your records and customizations.", "favorites"],
		"compare_cars": ["Compare cars", "In Garage → Browse, pin one car and select another.", "Compare their stats on the same scale. A longer bar means a higher value. Extra mass helps in a collision, but it can hurt acceleration. Choose car confirms your selection.", "compare_cars"],
		"route_gallery": ["Browse circuits", "Tap the circuit photo in Race to search the route library.", "Preview its jumps, hazards, scenery and music. Switch direction to check the reverse route. Apply the selection before you start. Events on a platform cannot reverse.", "track/sakura"],
		"slide": ["Drifting on ice", "Drift is your handbrake. Holding it slows the car even with Gas down.", "Brake on the straight. Turn and tap Drift to swing the tail out. Release it, steer into the slide and accelerate toward the exit. Watch the angle and combo meter.", "slide"],
		"gaps": ["Jumping a gap", "Straighten up and get the speed cue into the green.", "Start accelerating on the approach. Uphill roads slow you down and downhill roads add speed. If you miss the landing, recover and try taking a wider line.", "rule/1"],
		"hud": ["Read the HUD", "Your gold marker shows your car. The lit ring is your next target.", "Position and lap appear near the top. Check the running order for names and the mirror for traffic. Watch the jump cue, drift angle, gear and speed near the driving display."],
		"draft": ["Slipstream and grip", "Follow a moving car closely to build slipstream.", "Use the extra speed to pull alongside before the corner. Grass and loose shoulders can leave dirt on your tires and reduce grip for a moment. Look for the status message."],
		"laps": ["Tracks, laps and shortcuts", "Tap the photo to choose a circuit. Use the arrows below it for laps.", "A mint edge and white arrows mark shortcuts. Take all the required rings even on a shortcut. Lap-based rules can increase the minimum to two. Arena events use a clock instead."],
		"trial": ["Time trial", "In Solo race, pick Circuit, turn off rivals and clear extra rules.", "Beat your best time without catch-up help. Recoveries are allowed. Practice, replays and any modifier, including Reverse Circuit, do not set personal records."],
		"practice": ["Practice a bend", "In solo setup choose Practice, two rings and a starting speed.", "Repeat one difficult stretch without affecting your career or best times. Change the entry speed to find the slowest reliable takeoff for a heavy car."],
		"bots": ["Bots and style", "Add computer rivals in their own cars. Ten cars fit on a grid.", "Add three for a rookie, a midfield driver and a pro. Rookies lift early and gain confidence each lap. Chill leaves room, Quick fights for a passing lane and Wild aims for contact."],
		"grid_timers": ["Grid & timers", "In Race rules, swap two cars, shuffle once or draw a new grid every race.", "Reverse last finish starts the previous winner last in a GP. Grid changes keep crews and event roles together. Select a time to enter seconds. Race limits cover all laps. Timed events have their own clock. After first finish can shorten the time left, never extend it."],
		"damage": ["Damage and repairs", "Cosmetic keeps performance intact. Arcade adds wear, heat, punctures and bent steering.", "Hardcore can tear a wheel off. Stop for two seconds on a mint service pad near a checkpoint. Recovery moves the car without repairing it. Arenas have no pads."],
		"gp": ["Grand Prix", "In Race rules, select 3, 5 or 10 rounds, then Plan GP.", "Pick a circuit for each leg. Every finisher scores, from 25 points for first to 1 for tenth. Most points wins, then most wins. Check before changing a series in progress. Some changes clear the standings."],
		"bracket": ["Tournament bracket", "Choose Knockout for a Classic Grand Prix with at least two cars.", "Points seed the last two rounds. First faces fourth, second faces third. Beat your opponent’s place to advance. A bye advances automatically. Semifinal winners duel for the title. Everyone else can still win the race."],
		"intro": ["Loading and flyover", "Fly over the circuit to see the next bends and hazards.", "Press Skip, Enter, Space or gamepad A offline. Online, everyone shares the countdown. Cancel during preparation to go back before the race starts."],
		"mixed": ["Mixed events", "Try Circuit, King of the Hill and a final Chained Together race.", "Change the event on each row of Plan GP. Include enough cars for every round. Mixed events score each driver separately. Impossible Journey needs a whole series because the cars keep their damage."],
		"contact": ["Crashes and shoves", "Hit the rear corner to spin a rival, or push them wide as they turn.", "A heavy car transfers more momentum. Check the mirror before slowing for a jump. A hard landing can launch the slime and bend the bodywork. Only physical damage rules affect your handling after a hit.", "rule/2"],
		"effects": ["Crash details", "Try clipping a sign or a stall on a crowded course.", "Roadside pieces scatter, brake discs glow and a missing wheel throws sparks. Watch the co-driver brace in Cockpit. Horns echo in tunnels and passing engines move between your headphones."],
		"pit": ["Finding service pads", "With fuel, blowouts or physical damage, look for mint shoulders by a ring.", "Stop within six metres of the ring on either shoulder. Release Gas and hold Drift to stay still for two seconds. Service repairs the wheels, cools the car and fills the tank. If the gauge hits zero you can crawl to the next pad.", "rule/31"],
		"forecast": ["Weather and surfaces", "Watch the spray, sky and wipers, especially on a mixed forecast.", "The race clock keeps the weather in sync. A Workshop forecast replaces the room forecast. With rivals, some roads have natural patches. A surface rule overrides those patches. Multiple surface rules alternate.", "rule/7"],
		"decisions": ["Incompatible options", "A dimmed option needs a different setup. Check its explanation before changing the grid.", "Add a rival for contact games or a lap for swaps. Crews need the matching seats. A team rule can affect more than one GP leg. Press a ? button to see a rule without enabling it."],
		"grid": ["Time and finish order", "In Circuit, the first driver through every ring and across the final line wins.", "Your time locks at the line. Recoveries add no penalty. Roll clear, then watch the others. The final summary counts cars that did not finish (DNF) before highlights and standings. Other events can use score or survival time.", ""],
	},
	"Crews": {
		"classic": ["Classic and local play", "Classic gives each driver a separate car. Up to ten fit in one room.", "On desktop, Local play lets two to four friends share a screen. In an online Classic room, add local players with individual controls. Phones and tablets join separately by code."],
		"pairs": ["Pairs", "Share one car. Each driver gets three of its six actions.", "Try Gas, Brake and Drift for one driver. Give the other Left, Right and Recover. The host adjusts assignments with Edit crews. Horn and camera stay available to both.", "crew"],
		"trios": ["Trios", "Three people get two actions each. A room fits up to 20 people.", "Read your assignment before Ready. Try Left and Right, Gas and Recover, then Brake and Drift. Mix pairs and trios when an odd number of friends joins."],
		"blind": ["Blind pairs and trios", "Pass the wheel and blindfold to the next teammate at every checkpoint.", "The captain starts with all six controls, a tiny view and no map or mirror. Guides call Left, Right, Brake or Go. Call the next bend before the ring so the new driver is ready.", "rule/13"],
		"swap": ["Hot Swap", "Trade equal shares of the controls after each lap.", "Watch the handover notice, then let go of your old controls. A shared car needs at least two laps for this. Relay Race passes the entire car every two rings instead.", "hot_swap"],
		"radio": ["Crew radio", "Send a direction only to the people in your car.", "Use quick calls to guide a teammate through a blind bend. A quick reaction like Nice! or Sorry is meant for the room. Proximity voice can also be heard by nearby rivals."],
		"crew_stats": ["Crew records", "Open Garage → Career → Stats to find your regular partners.", "Your device remembers the latest 24 pairs or trios by display name. Use the same names to keep building a score. Finishing, clean runs, podiums and wins raise compatibility. It’s a joke score, independent of accounts."],
		"crew_badges": ["Crew achievements", "Four badges reward a pair or trio for driving together.", "Finish five races for In sync. Complete three without a hit or recovery for No deductible. Win three for Crew chief. Spend 30 seconds airborne together for Frequent fliers."],
		"roles": ["Edit crews", "The host can swap two names between seats or two actions in a car.", "The captain chooses the car. Ordinary teams always divide six controls evenly. Hot Swap and Trust Fall change assignments mid-race. Blind, Relay, Double Trouble and helper roles replace the normal split."],
		"trust": ["Trust Fall handover", "In Pairs or Trios, select Trust Fall instead of Hot Swap.", "Every 15 seconds the server deals a new equal set of actions. Count down together. When you see the new labels, release your old buttons and press only the ones you now own.", "rule/35"],
		"telephone": ["Telephone relay", "Pick Blind Trios with three people per car, then Broken Telephone.", "Only the navigator sees the route. Calls and voice must go through the messenger. At each checkpoint, the messenger drives, the navigator relays calls and the old driver reads the road.", "rule/36"],
		"mechanic": ["Mechanic controls", "Use Remote Mechanic in Pairs or Trios with Arcade or Hardcore damage.", "The captain drives. Use the four radio slots to shift down, cool the engine, fix a wheel or shift up. Cool recharges in 8 seconds, Fix in 20. Assistants share these timers.", "rule/37"],
		"camera_crew": ["Camera controls", "Pick Backseat Camera in Pairs or Trios. The captain drives.", "Use the four crew call slots to look left, forward, back or right. A side or rear view returns to the front after four seconds. Look forward before your driver reaches a jump.", "rule/38"],
		"missing": ["If a crew member drops", "Ordinary shared cars divide missing controls between the remaining seats.", "A helper can drive if the captain drops. A Blind crew must wait for its driver. Returning drivers reclaim their actions. Check the current assignment before pressing an old button."],
	},
	"Online": {
		"join": ["Host and join", "Choose Multiplayer. Friends use the same server and game version.", "Create room starts private. Share the six-character code with friends or choose Make public under the code to invite anyone. Pick a car and press Ready. The host starts the race."],
		"browse": ["Find a room", "Browse public lobbies with free seats on your server.", "Filter by region, track, event or crew. Ping shows your round trip to the server. Hosts can use Make private to hide a listing. Anyone who saved the invite code can still use it."],
		"ready": ["Ready and rematch", "Ready loads the circuit and vehicles in advance.", "The host can change rules before starting. Check your Ready status again after a change. At the finish the host can return everyone to setup with the same invite code."],
		"practice_room": ["Practice while waiting", "Drive together in the room before everyone is ready.", "Each player gets an individual practice car. No points or records are awarded. Leave practice and ready up to join the actual race."],
		"presets": ["Votes and presets", "Vote for the next circuit or save a setup for another night.", "Each local driver can vote. The host counts the votes, confirms the next track and can save up to four room presets. Review the rules before applying a preset."],
		"lag": ["Ping and reconnect", "Lower ping means quicker replies from the server.", "Check everyone’s bars in the room. Lost means the server has stopped hearing from that player. Leave the app open during a brief outage so it can try to reclaim the seat."],
		"spectate": ["Watch the race", "Join late or finish early to follow other drivers.", "Use the arrows, D-pad or bumpers to switch drivers. Select Auto for passes and crashes. Watching does not take over a car or change its place."],
		"court": ["Crash Court", "Watch the biggest recorded incident and vote on who started it.", "Choose a driver or a verdict after a race. Each local player has a say. The vote is just for laughs and leaves the finishing order and points alone."],
		"report": ["Friendship report", "Open Friendship after a race, or Last Race after an online rematch.", "Check session wins, crashes, speed, jumps, horns and the imaginary repair bill in rupiah. Save a picture to share. The card includes driver names and scores. Check the names first."],
		"friends": ["Friends and invitations", "Choose Friends on the home screen or open Friends & clubs in Multiplayer.", "Create a profile and save the private F- key. Share your public D code with a friend. They send a request, you accept it. From a room select Invite. A friend can choose Join within five minutes."],
		"clubs": ["Private clubs", "Choose Club to create a group with a name, emblem and color.", "Share the C- invitation only with intended members. Up to 20 people can join. The owner can remove a member or replace the code. Leave your current club before joining another."],
		"moderation": ["Room chat", "Use the chat panel while setting up. The host can pause a player’s chat for everyone in the room.", "Mute someone to hide their messages, reactions and voice for yourself. Block a friend in Friends to stop requests and invites. Voice has a separate mute in Audio. Keep codes, passwords and personal information out of messages."],
		"predictions": ["Spectator predictions", "As a late spectator, follow a car and pick 10, 25 or 50 play points.", "Pick once, in the first minute and before the first finisher. Use the on-screen arrows or Up and Down, then Enter or A. The race needs two cars. A spectator with a pick can’t act as Race Director."],
		"identity": ["Profile and sign-in key", "Your private F- key signs you in to one server. Keep it somewhere safe.", "Sign out forgets the key. Temporary servers lose profiles on restart. Friends → Account → Delete Friends profile permanently removes social data and published courses. Cloud saves stay separate."],
		"party": ["Party travel", "Choose Party and Follow an accepted friend for the session.", "In each room the leader chooses Invite my party. Refresh to see invitations, then choose Join or confirm Switch rooms. Invitations expire after five minutes. They do not reserve seats or move anyone out of a race."],
		"prediction": ["Prediction rewards", "The room settles the pick on the final board.", "A correct pick returns twice the play points chosen. If nobody finishes, you get the points back. A wrong pick loses those points. Play points stay in this room and have no cash value."],
		"migration": ["Host changes", "The room can choose a new host when the current host leaves.", "Check the host marker before changing rules or returning to setup. The room and invite code stay together. Stay connected while someone else takes over."],
		"standin": ["Temporary AI driver", "If an entire car drops offline for a second, an AI may take the wheel.", "Watch for the AI tag. It can drive and collide, then waits before the finish. Reconnecting hands back your seat. Practice, arenas and blind driving stay under human control."],
		"copilot": ["Choosing your first room", "Try two friends in Classic with one lap, no extra rules and one bot.", "Next, try Pairs and split the pedals and steering. For a surprise, turn on Trust Fall. To test a route outside a race, use Practice in the room. No profile or social account is needed to play."],
	},
	"Director": {
		"director": ["Calling disasters", "With Race Director on, a late spectator can spend points to change the race.", "The first eligible watcher takes charge. With no watcher, the game calls disasters. Use Up and Down or tap the arrows to choose one, then Enter, A or Call. Drivers get four seconds of warning.", "rule/39"],
		"budget": ["Points and cooldown", "Start at 50, earn one point each racing second and hold up to 100.", "Each disaster costs points. Wait ten seconds after it ends to call another. Switching the director keeps the balance and the countdown. Race Director points are separate from prediction points."],
	},
	"Garage": {
		"stats": ["Choosing a car", "Check speed, acceleration, steering, grip and mass.", "Acceleration helps on a short run-up. Grip changes how long you slide. Steering turns the nose. A heavy bus can shove a rival, while a small car changes direction faster."],
		"style": ["Paint, kits and trim", "Choose a color, livery, kit, wing and wheels.", "Drag the car to check both sides. Use the plate for initials and a race number. Drag a sticker into place. Save your changes when you like the result. Cosmetic changes preserve performance."],
		"slime": ["Slime and effects", "Dress your slime with a hat, face and glasses.", "Choose tire smoke, skid colors and a horn. Each model starts with its own voice and remembers its own outfit. Preview locked styles before working toward them."],
		"goals": ["Progress and mastery", "Check Goals for daily and weekly challenges.", "Complete races to earn XP and unlock cosmetics. Return to one car to build mastery. Stats and History show your local progress. Spectating and playback do not award credit."],
		"license": ["Driver license", "Add a title and color to your driver card.", "You can share a summary of your racing history with a room. Leave sharing off if you prefer to keep those totals on this device."],
		"boards": ["Friend time boards", "Compare eligible times on an invite-only board.", "Share the board invite with friends on the same server. Keep the key to your save private. Compare the same circuit and lap count in a standard solo time trial."],
		"browse_cars": ["Browse and compare", "In the Garage, choose Browse. Select the stat that matters most.", "Quickest launch helps after a stop. Most grip makes a slide easier to catch. A lighter chassis reacts faster to gusts. Open the Cars section of this guide for turning models, advice and exact stats."],
		"drive": ["Front, rear or all wheels", "Check the drivetrain above each car’s driving tip.", "Front-wheel drive can run wide if you turn and accelerate together. Rear-wheel drive helps the tail break loose. All-wheel drive shares power across both axles. Try the same corner with all three.", "slide"],
		"badges": ["Matching your record", "Choose the same circuit and lap count with modifiers off.", "A solo time trial, a race with fixed rivals and a race with adaptive rivals save separate bests. Cars with a new handling model start a new set of records. Older saves keep their original times."],
	},
	"Workshop": {
		"draw": ["Draw a circuit", "Start at Track workshop → Examples. Pick Storm train, then Road.", "Drag 4–18 pins or nudge with arrows. Leave 32 m between pins and keep your loop between 350 m and 2.1 km. Adjust Height and Next span for hills and jumps. Read the note under the map if Test dims."],
		"test": ["Test and share", "Finish a private test lap through every ring before sharing.", "Use Share to save one of 12 tracks or copy a code. Paste a full SD6 or SD8 code to import. An edit needs a fresh test lap. A guest can join a race without saving a copy."],
		"edit": ["Road pieces", "On Pieces, select From pin. Changes cover the span to the next pin.", "Try a tunnel with trees alongside, or a bridge. For a level figure eight, choose Crossroads and a wide crossing angle. To separate lanes, use Bridge on the upper one and leave at least 14 m of clearance."],
		"community": ["Build with friends", "In the room, the host opens Workshop. Guests choose Edit map.", "Room → Use my draft shares a private layout. Separate edits combine. When two people change the same piece, the first edit wins. Keep recovered copy instead saves your private version after a conflict or interrupted change."],
		"world": ["Terrain and weather", "Use World to pick the scenery, terrain, road width and ring offsets.", "Move intermediate rings by up to 8 m. Room uses race weather. Custom repeats five 15-second stages, including a five-second transition. All drivers share the same changes.", "rule/7"],
		"obstacles": ["Obstacle timing", "Pick a boulder, rotor, traffic, train, crumbling road or drawbridge.", "Placement moves the danger along the span. Cycle sets 3–10 seconds between crossings. Starts at shifts the first crossing within a cycle. Check each approach with the 3D preview."],
		"fly": ["3D preview", "Visit the corners before loading a race.", "Next spot moves to a bridge, obstacle, tunnel or landmark. Pause to check clearance, speed up to 4× to watch traffic, or use +15 seconds to see the next weather stage."],
		"joint": ["Test together", "The host picks Test together after the group agrees on a design.", "Enable Join shared tests to enter Practice together. Ten players can each drive their own car. Return before changing the map. Keep as draft saves a private copy before the room closes."],
		"publish": ["Community circuits", "Choose Share → Community circuits to find the weekly pick.", "Search by name or author, then inspect a track in 3D. Add & open saves a copy. Sign in under Friends & clubs to save favorites, rate another author or publish your own test lap. The server checks both directions."],
	},
	"Replays": {
		"watch": ["Save and watch", "At the results screen save a replay before leaving for the next race.", "Open Studio, then Replays. Pick a driver, adjust the speed or jump to a highlight. A late spectator sees only the part captured after joining."],
		"ghost": ["Race a friend’s ghost", "Export a recorded run, then import the file or full replay code.", "Choose a complete, eligible run with a finisher. The ghost follows its old line and passes through cars. Haunted Lap is a different event with solid past laps.", "ghost"],
		"studio": ["Replay Studio", "Pause at a moment you like. Place the free camera and add a keyframe.", "Move forward, reframe and add another keyframe. Play the camera path to connect the shots. Use frame steps, lighting and focus to refine the result."],
		"takeover": ["What If?", "Take control of a recorded car before a mistake.", "Choose the driver and moment, then try a different input from five seconds earlier. This isolated drive cannot rewrite the original race or award a new record."],
		"capture": ["Clip and screenshot", "Frame a landscape or portrait highlight on desktop.", "Use a short range around a pass, landing or impact. Save the result locally, then review it before sharing. Room voice is never part of the recording."],
		"analysis": ["Review a collision", "In Hits select Previous or Next moment, then Data.", "Compare the approach, direction and estimated impact. Watch cut plays a short edited sequence. Save card exports a snapshot of the incident. A replay estimate never changes the race result."],
		"compare": ["Compare two drivers", "In Hits turn on Compare. Choose the second subject with Other car.", "Both views follow the same replay clock. Slow down and watch where the bumpers meet. A landscape export puts the drivers side by side. Portrait stacks them."],
		"clips": ["Auto vertical clip", "On desktop, open Save and choose Auto vertical clip.", "The camera follows the highlight in portrait. Choose Audio to include engines, skids, horns and impacts. Leave it off for silent footage. This automatic cut uses one camera."],
		"camera_path": ["Camera path", "Start with two keyframes several seconds apart.", "Place one camera behind a landing zone and a second near the next bend. Play back the transition, then step through and move the keyframes if the road leaves the frame."],
	},
}


const HAZARD_ADVICE := [
	"Rain reduces grip and a gust pushes the car sideways. Take a shallower line through the next bend.",
	"Two dinosaurs can cross close together. Wait for the second one before you set off.",
	"A fridge drops onto a red target. Move to the open side. Hitting the fridge can bounce your car into the air.",
	"Long flights can carry you over the landing. Ease off the gas before the ramp while keeping the speed cue green.",
	"Three cars sweep a crossing. Leave a gap and brake early so a rival behind you has time to stop.",
	"A stretch of road drops away. Wait on the approach or pick your way along the shoulder. The lane returns when the call ends.",
	"Headlights and rings show the road. Keep the next ring in sight and watch tail lights for an early braking cue.",
	"Repeated jolts can push you off line. Stay near the middle. Switching off camera shake steadies the view but the car still reacts.",
]
const HAZARD_DEMOS := ["rule/39", "herd", "fridge", "rule/1", "traffic", "rule/30", "rule/34", "rule/16"]


static func entry(key: String, group: String, row: Array, badge: String = "") -> Dictionary:
	return {"key": key, "group": group, "title": row[0], "brief": row[1], "tip": row[2],
		"badge": badge if badge != "" else group, "demo": row[3] if row.size() > 3 else null}


static func all() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for group in CHAPTERS:
		if group == "Crews":
			for id in Notes.Events.IDS:
				items.append(Notes.event_entry(id))
			for i in Notes.Rules.TITLES.size():
				items.append(Notes.rule_entry(i))
		for key in CHAPTERS[group]:
			items.append(entry(key, group, CHAPTERS[group][key]))
		if group == "Director":
			for i in Disasters.IDS.size():
				var row := [Disasters.NAMES[i], Disasters.AVOID[i] + ".", HAZARD_ADVICE[i], HAZARD_DEMOS[i]]
				var cost := "%d points    /    %d seconds" % [Disasters.COST[i], Disasters.SECONDS[i]]
				items.append(entry("director/" + Disasters.IDS[i], group, row, cost))
	for id in Data.tracks:
		if id not in Courses.TIPS:
			continue
		var course: Dictionary = Data.tracks[id]
		var stats := "%.2f km   ·   %.1f m wide   ·   %d jumps" % [course.distance / 1000., course.half_width * 2., course.ramps.size()]
		if course.get("hazards", []):
			stats += "   ·   %d hazards" % course.hazards.size()
		items.append(entry("track/" + id, "Circuits", [course.name, stats, Courses.TIPS[id], "track/" + id],
			Data.ROUTES[id]))
	for id in Data.cars:
		var spec: Dictionary = Data.cars[id]
		var axle: String = ["Rear", "Front", "All"][int(spec.layout)]
		var stats := "%s-wheel drive   ·   %s paint" % [axle, Data.PAINT_NAMES[int(spec.paint)]]
		items.append(entry("car/" + id, "Cars", [spec.name, stats, Garage.TIPS[id], "car/" + id], Data.TYPES[id]))
	for page in Preferences.PAGES:
		for key in Preferences.PAGES[page]:
			items.append(entry("setting/" + key, "Settings", Preferences.PAGES[page][key], "Settings    /    " + page))
	return items
