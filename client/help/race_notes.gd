extends RefCounted
## Preview copy shares the picker IDs and live rule descriptions. The short
## line states the objective. The second line explains a decision you can make.
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const EVENT := {
	"": ["Race", "1–10 cars", "Brake before you turn and keep your speed up for ramps. Recover at the last ring if you fall."],
	"wrong_way": ["Head-on", "2+ cars", "Approach the crest to one side of the middle. Check the far end of the jump for oncoming cars."],
	"potato": ["Tag", "2+ cars", "Check the timer, then hit a rival. You have 1.5 seconds to pull clear before a rival can pass it back."],
	"cops": ["Chase", "2+ cars", "Police can hold a runner below 18 km/h to build an arrest. Getaway drivers should break contact and keep moving."],
	"arena": ["Survival", "2+ cars  ·  Arena", "Aim for the inside of a rival’s turn. Leave room to brake before the edge. There’s no recovery on the disc."],
	"infection": ["Tag", "2+ cars", "Watch the colors. Once infected, cut across a rival’s line to tag them. Your new teammates can help corner the last clean car."],
	"delivery": ["Cargo", "1–10 cars", "A hard hit costs 25% and a recovery 40%. Take a wider line to protect your load. Check its health after landing."],
	"tandem": ["Drift", "2+ cars", "Find your group number on the HUD. Start your slide alongside a partner. Closer drifts earn more points."],
	"relay": ["Crew", "Shared car", "Watch the handoff countdown. Let go of your pedals as the next driver takes over. Everyone can still honk."],
	"lava": ["Survival", "1–10 cars", "The HUD measures your lead over the lava in seconds. Recover early if your last safe checkpoint is about to go under."],
	"seek": ["Tag", "2+ cars  ·  Private views", "Keep a drum between you and the seeker. As seeker, round a drum closely to catch a hider on its far side."],
	"teams": ["Teams", "2+ cars", "Help teammates through the pack. First earns 25 points, second 18 and third 15. A second and third together can beat a lone winner."],
	"chained": ["Co-op", "2+ cars", "Jump side by side. Beyond 8 m the link pulls tight. Beyond 44 m the chain regroups at the last ring everyone cleared."],
	"kiri": ["Transit", "1–10 cars  ·  Angkot", "Cross each stop at 32 km/h or slower. A commuter on the roof means you have a fare aboard. Finish time breaks a tie."],
	"haunted": ["Race", "2+ laps", "Try a new line through your old braking spot. Your previous car can knock you off track just like a rival can."],
	"sabotage": ["Traps", "2+ laps", "Honk again to move your choice. Purple arrows show which way a trap will push. It can hit its owner too."],
	"double": ["Crew", "2 drivers per car", "Steer opposite ways to tighten a turn. Steer the same way to slide sideways. Brake wins a disagreement on the pedals."],
	"crown": ["Chase", "2+ cars", "Bump the holder hard to steal the crown. Stay above 10.8 km/h to score. Stall for three seconds and you lose it."],
	"convoy": ["Teams", "2+ cars", "Car one is the truck and car two is a raider. Add a third car for an escort. Drive within 12 m of the moving truck to repair it."],
	"bounty": ["Chase", "2+ cars", "Find the gold target on your minimap. A hit on the grass won’t count. Check your next assignment after a claim."],
	"boss": ["Co-op", "1–10 cars", "Every ring buys time. When the whole grid clears one ring, the combined delay is three seconds. A catch costs one life."],
	"journey": ["Endurance", "3, 5 or 10 stages", "Stop on a mint pad beside a ring for two seconds to repair. Recover keeps damage. Win the championship on points."],
}

# Indexed by display order. Bits 26 and 27 of the wire mask encode damage.
const MODIFIER := [
	"Grip falls even further. Brake in a straight line, release, then make small corrections as you cross the apex.",
	"Longer airtime helps you clear gaps but can send you past the landing. Leave a little speed in reserve.",
	"A solid hit has triple the shove. Aim for the back corner of a rival and avoid running parallel to the edge.",
	"The body and collision shape both shrink. Squeeze through gaps or use the extra room to dodge oncoming cars.",
	"Each driver gets a random model when the grid forms. Your selected garage car returns after the event.",
	"Every 30 seconds the last active car is eliminated. Getting across the finish line stops the elimination clock.",
	"Drive the course in the other direction. Rings and ramps are rebuilt for this route. Like other modifiers, Reverse Circuit turns off personal records.",
	"Rain, fog, snow and gusts change on the same race clock for everyone. Watch the forecast and leave more space in a storm.",
	"You lose the brake and handbrake. Release the gas early to coast into a corner. Split crews need their brake controls.",
	"Cars are linked in pairs. The farther you separate, the harder the tether pulls. Match speeds when you reach a gap.",
	"Each impact grows your car by 10% up to 50%. A narrow shortcut that worked last lap may now be too tight.",
	"Watch the countdown. Left and right swap for three seconds, then switch back. Straighten the car before the flip.",
	"Honk to pulse within 14 m every five seconds. Crews share the timer. Starting or releasing a tow takes priority.",
	"The person assigned Left loses their view. Other crew members still have their usual controls and can call out turns.",
	"You inherit the next car in the starting order each lap. Expect different acceleration, steering and weight at the line.",
	"You start without a rear wheel. Expect a pull to the right and leave more room to stop before a drop.",
	"The road shakes every 20 seconds. Use the countdown to clear an exposed bridge or slow down before the shaking starts.",
	"Nearby cars pull together. Use a passing rival to slingshot forward, then steer away before the bodies meet.",
	"Cars push one another away before touching. With Magnet Cars, you attract at a distance and repel up close.",
	"Rivals disappear for three seconds in every twelve. Listen for stereo engine sounds and leave room for an unseen pass.",
	"Cars draw slick trails behind them. Move off a rival’s line or wait until the patch clears before you commit to a turn.",
	"Landings kick you up again. Aim for a long straight landing. Stiff suspension makes the rebound stronger.",
	"The usable road narrows each lap. Save a wider line for the later laps and keep away from the shoulders.",
	"The far road disappears into mist. Brake at familiar landmarks and use the minimap to anticipate bends.",
	"Crates drop into the road. The first car to clip a crate loses speed. Follow a little to the side to see what’s coming.",
	"Every lap turns you back toward the field. Follow the newly lit rings even if the car ahead is going the other way.",
	"Patches of standing water can make a fast car skim across the road. Brake before the puddle and keep the wheels straight.",
	"Your tires sink into soft ground. Approach with some momentum and ease off the steering until you get clear.",
	"Loose sand adds drag and changes how the car slides. Stay on the firmer line or use the sand to slow before a bend.",
	"Side gusts push lighter cars farther than buses. Steer gently into the wind and leave space on the downwind side.",
	"Watch for a cracking strip of road. Get across before the deck drops, or wait on solid ground for the span to return.",
	"Throttle consumes fuel. Stop on a mint shoulder beside a ring for two seconds to refill. If you run dry, reserve power lets you crawl to the next pad.",
	"Honk within 14 m of a stranded car on your level. Tow wins over Explosive Horn. The other driver can honk to release the line before four seconds pass.",
	"Sliding for two seconds at 75% of top speed can burst a rear tire. Lift when you see the warning. Stop on a mint pad to repair it.",
	"Night falls on the circuit. Read the headlights, brake lights and glowing rings. Allow more time to spot traffic.",
	"The six driving actions move between crew members every 15 seconds. Read the countdown, release the old controls and check your new job.",
	"Use three people per car. Only the navigator sees the route. The messenger repeats their Left, Right, Go and Brake calls to the blind driver.",
	"Enable Arcade or Hardcore damage. The captain drives. Teammates shift gears, cool the engine every 8 seconds and repair a wheel every 20 seconds with crew calls.",
	"One teammate aims the driver’s camera. Look into the next turn, then center the view before a ramp or narrow bridge.",
	"A spectator or the automatic director spends points on temporary hazards. Drivers get four seconds of warning. Check the Director section for each hazard and how to avoid it.",
]


static func event_entry(id: String) -> Dictionary:
	var row: Array = EVENT[id]
	return {"key": "event/" + id, "title": Events.title(id), "brief": Events.tip(id),
		"tip": row[2], "badge": row[0] + "    /    " + row[1], "group": "Events", "demo": id}


static func rule_entry(index: int) -> Dictionary:
	var bit := Rules.flag(index)
	var badge := "Race modifier"
	if bit & Rules.RIVAL_MODS:
		badge = "Needs two cars"
	if bit & (Rules.DOUBLE_BACK | Rules.MUSICAL_CARS | Rules.SHRINKING):
		badge = "Needs two laps"
	if bit & (Rules.CREW_EXTRAS | Rules.BLIND_DRIVER):
		badge = "Online crew"
	if bit == Rules.TELEPHONE:
		badge = "Blind trios"
	return {"key": "rule/%d" % index, "title": Rules.TITLES[index], "brief": badge,
		"tip": MODIFIER[index], "badge": "Rule %02d    /    %s" % [index + 1, badge],
		"group": "Rules", "demo": "rule/%d" % index}
