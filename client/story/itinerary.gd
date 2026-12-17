extends RefCounted
## Stable IDs are save keys. Each chapter has five main stops followed by
## optional jobs. A job's unlock is a prerequisite, never a cost.
const R := preload("res://client/game/rules.gd")
const G := preload("res://client/story/goals.gd")
const FRIENDS := ["Mochi", "Sprout", "Taffy", "Boba", "Miso", "Pudding", "Juju", "Waffle", "Bean"]
const CHAPTERS := [
	{
		"title": "Are We There Yet?", "stamp": "Ferry ticket", "rival": "Kez", "model": "civic",
		"summary": "Two days in Bali. One hatchback. What could go wrong?",
		"phone": [
			"Bloop: Got a GPS for the trip! 1.2 stars.",
			"You: Its only review says “Do not buy.”",
			"Bloop: We saved enough for a second beach towel.",
		],
	},
	{
		"title": "Wrong Exit", "stamp": "Tokyo toll", "rival": "Yuzu", "model": "soup",
		"summary": "Follow a courier through Tokyo and find a ferry going south.",
		"phone": [
			"Bloop: Welcome to Bali!",
			"You: That’s Tokyo Tower.",
			"Bloop: Bali has really developed.",
		],
	},
	{
		"title": "European Vacation", "stamp": "Pit pass", "rival": "Ludo", "model": "firenza",
		"summary": "One wrong turn in a pit lane puts you on the entry list.",
		"phone": [
			"Ludo: You two are late for qualifying.",
			"You: We came in to ask for directions.",
			"Ludo: Lovely. You’re in garage six.",
		],
	},
	{
		"title": "Mudik Simulator", "stamp": "Full fare", "rival": "Bang Udin", "model": "metro",
		"summary": "Indonesia at last! Pick up shifts to pay the ferry fare.",
		"phone": [
			"You: What happened to our ferry money?",
			"Bloop: That hotel charges by the night.",
			"Bang Udin: Someone here looking for work?",
		],
	},
	{
		"title": "The Shortcut", "stamp": "Tunnel permit", "rival": "Dr. Rini", "model": "plow",
		"summary": "A research team promises a tunnel straight to the beach.",
		"phone": [
			"Dr. Rini: The tunnel saves a truly enormous amount of time.",
			"You: How much?",
			"Dr. Rini: Still working out the sign.",
		],
	},
	{
		"title": "65 Million Years Early", "stamp": "Fossil print", "rival": "Grog", "model": "fridge",
		"summary": "The GPS has a calendar. Its first date has dinosaurs.",
		"phone": [
			"You: WHAT YEAR IS IT?",
			"Bloop: We’re 65 million years ahead of schedule.",
			"GPS: Your room will be ready at 3 pm.",
		],
	},
	{
		"title": "We Have a Problem", "stamp": "Orbit permit", "rival": "Fizz", "model": "desk",
		"summary": "Find the reset button before a giant slime has lunch.",
		"phone": [
			"Bloop: Good news. I fixed the date.",
			"You: Why can I see the entire planet?",
			"GPS: Elevation adjusted.",
		],
	},
	{
		"title": "Finally, Bali", "stamp": "Room key", "rival": "Nia", "model": "egg",
		"summary": "Get to the beach. Your new friends have a surprise.",
		"phone": [
			"Nia: You’re still coming, right? I’ve kept the key.",
			"You: Please tell me this hotel has parking.",
			"Nia: How many spaces do you need for a tractor?",
		],
	},
]
const ENDING := [
	"Nia: Welcome to Bali! Everyone squeeze in for a photo.",
	"You: It took us 73 days to get here.",
	"Bloop: Good thing we booked a two-day stay.",
	"Nia: The first night was 72 days ago.",
	"Bloop: Alright! Let’s go home.",
	"GPS: Recalculating…",
]


static func chapter(index: int) -> Array:
	match index:
		0: return _departure()
		1: return _tokyo()
		2: return _europe()
		3: return _mudik()
		4: return _shortcut()
		5: return _early()
		6: return _problem()
		7: return _bali()
	return []


static func _departure() -> Array:
	return [
		{
			"id": "first_day", "title": "Beach or bust", "track": "tide",
			"car": "sprint", "bots": 3, "reward": "comet",
			"checks": [G.FINISH, G.PODIUM, G.CLEAN],
			"phone": [
				"GPS: At the next roundabout, go all the way around.",
				"Bloop: Oh! A practice lap.",
			],
			"tip": "Aim for the mint rings. Brake before you turn, then build speed for the gaps.",
			"after": "Kez: Nice lap! Pick a job and I’ll get you onto a ferry.",
		},
		{
			"id": "ice_order", "title": "Keep it cool", "track": "mesa",
			"event": "delivery", "reward": "bison",
			"checks": [["delivery", 0], ["cargo", 60], ["time", 180]],
			"phone": [
				"Kez: The ferry needs six bags of ice.",
				"Bloop: I can fit four in the trunk and two in my mouth.",
			],
			"tip": "Falling costs cargo. A broken load reloads after a short stop.",
			"after": "Bloop: My tongue is stuck to the receipt.",
		},
		{
			"id": "wrong_lane", "title": "The scenic route", "track": "grove",
			"event": "wrong_way", "bots": 3, "reward": "pip",
			"checks": [G.FINISH, ["air_distance", 50], ["recoveries", 2]],
			"phone": [
				"Kez: Take the crew out for a scenic drive.",
				"You: They’re coming right at us!",
				"Bloop: Wave!",
			],
			"tip": "Half the grid runs the other way. Follow your own checkpoint rings.",
			"after": "Kez: Great photos. All four of you look terrified.",
		},
		{
			"id": "port_authority", "title": "Dock and roll", "track": "port",
			"bots": 2, "reward": "brick", "mods": R.BUMPER,
			"checks": [["drift", 1200], ["hits", 1], G.WIN],
			"phone": [
				"Kez: Tire marks on the quay? That means we can board.",
				"Bloop: We could make some ourselves.",
			],
			"tip": "Carry speed into a wide turn and tap Drift. Finish the lap to bank the points.",
			"after": "Bloop: We signed our names in rubber.",
		},
		{
			"id": "last_boarding", "title": "Last boarding", "track": "junction",
			"bots": 3, "level": 1, "reward": "civic",
			"checks": [G.PODIUM, G.WIN, ["recoveries", 2]],
			"phone": [
				"Kez: Three spaces left. I’ll race you for one!",
				"GPS: Ferry destination confirmed. Probably.",
			],
			"tip": "Leave a little room for cross traffic. A top-three finish gets you aboard.",
			"after": "Kez: Enjoy the trip! Say hi to my sister in Tokyo.",
		},
		{
			"id": "tow_path", "title": "Tow away zone", "track": "tide", "unlock": "first_day",
			"event": "chained", "car": "comet", "bots": 1, "reward": "winch",
			"checks": [["chain", 0], ["time", 190], G.CLEAN],
			"phone": [
				"Bloop: The discount ferry takes one car per ticket.",
				"You: Why is there a chain on our bumper?",
			],
			"tip": "Stay near the other car. Ease off before the jump so you launch together.",
			"after": "Kez: Nice try. That’s still two cars.",
		},
		{
			"id": "pier_pressure", "title": "Pier pressure", "track": "tide", "unlock": "port_authority",
			"bots": 2, "event": "crown", "reward": "skiff",
			"checks": [["crown", 5], ["crown", 25], ["hits", 2]],
			"phone": [
				"Bloop: That captain’s hat would look great on me.",
				"You: That’s a crown. It’s moving.",
			],
			"tip": "Try the Volvov. Grab the crown or ram the holder, then keep moving above 11 km/h.",
			"after": "Bloop: Permission to come aboard, your majesty?",
		},
	]


static func _tokyo() -> Array:
	return [
		{
			"id": "wrong_exit", "title": "A very tall palm tree", "track": "neon",
			"mods": R.NIGHT, "bots": 4, "reward": "tofu",
			"checks": [["place", 4], ["time", 210], G.WIN],
			"phone": [
				"Yuzu: Kez sent a photo. I’m looking for a yellow hatch.",
				"Bloop: Look for the one with a beach umbrella.",
			],
			"tip": "Headlights pick out the white edge paint. Lift as it curls into the dark.",
			"after": "Yuzu: I see you! Take my keys. I need two packages moved.",
		},
		{
			"id": "petal_post", "title": "Petal post", "track": "sakura",
			"car": "tofu", "reward": "zed",
			"checks": [["drift", 1600], ["drift_ms", 2500], ["time", 225]],
			"phone": [
				"Yuzu: The customer wants petals in a perfect arc.",
				"Bloop: We can do that with our back wheels.",
			],
			"tip": "Link the bends for a drift multiplier. A quick tap of Drift loosens the rear tires.",
			"after": "Yuzu: That’s the first bouquet I’ve delivered by tire.",
		},
		{
			"id": "frozen_mail", "title": "Return to sender", "track": "fuji",
			"mods": R.REVERSE | R.ICE, "event": "delivery", "reward": "rally",
			"checks": [["cargo", 20], ["cargo", 75], ["recoveries", 1]],
			"phone": [
				"Yuzu: Someone mailed a snowman to the beach.",
				"You: Return address?",
				"Bloop: Top of Mount Fuji.",
			],
			"tip": "This route runs backwards on Black Ice. Turn before the apex and coast through it.",
			"after": "Bloop: He waved. I think he’s happy to be home.",
		},
		{
			"id": "roaming_fee", "title": "International roaming", "track": "wall",
			"mods": R.WIND, "reward": "evo",
			"checks": [["air_distance", 95], ["time", 310], ["recoveries", 2]],
			"phone": [
				"GPS: Welcome to China.",
				"Yuzu: You missed the turn at the postbox.",
				"You: By how much?",
			],
			"tip": "Take the jumps straight. A heavier car moves less when the crosswind hits.",
			"after": "Bloop: My phone bill is longer than the wall.",
		},
		{
			"id": "crosswalk", "title": "Last train out", "track": "shibuya",
			"bots": 3, "level": 1, "event": "wrong_way", "mods": R.REVERSE, "reward": "soup",
			"checks": [["place", 2], G.WIN, ["time", 300]],
			"phone": [
				"Yuzu: Two tickets left! Race you to the platform.",
				"You: We’re facing different directions.",
				"Yuzu: That’s why we meet in the middle.",
			],
			"tip": "Move aside for oncoming headlights. Let the faster car take the first traffic gap.",
			"after": "Yuzu: Keep my Soupra. You’ll need it on the other end!",
		},
		{
			"id": "pair_delivery", "title": "Mirror delivery", "track": "neon", "unlock": "wrong_exit",
			"event": "tandem", "bots": 1, "car": "tofu", "reward": "rotary",
			"checks": [["tandem", 12], ["tandem", 60], ["drift_ms", 1400]],
			"phone": [
				"Yuzu: Two couriers, one photo. Can you slide together?",
				"Bloop: I packed the wide-angle lens.",
			],
			"tip": "Match your partner’s speed. Both cars must slide within 16 m of one another.",
			"after": "Bloop: You’re the cover of next year’s courier calendar!",
		},
		{
			"id": "night_replay", "title": "Déjà zoom", "track": "sakura", "unlock": "petal_post",
			"event": "haunted", "mods": R.NIGHT, "laps": 2, "reward": "grt",
			"checks": [["time", 570], ["drift", 1600], ["recoveries", 2]],
			"phone": [
				"Bloop: Our reflection just overtook us.",
				"You: That’s us on the last lap.",
			],
			"tip": "Your previous lap comes back with solid bumpers. Save a different line for lap two.",
			"after": "Bloop: I asked the other me for directions. Bad idea.",
		},
		{
			"id": "fast_thaw", "title": "Fast thaw", "track": "fuji", "unlock": "frozen_mail",
			"mods": R.WEATHER, "bots": 4, "level": 1, "event": "crown", "reward": "pony",
			"checks": [["crown", 3], ["crown", 25], ["drift", 1000]],
			"phone": [
				"Yuzu: First snowflake wins the winter crown.",
				"Bloop: Does hail count?",
			],
			"tip": "Hit the crowned car to steal its time in the spotlight. Stay above 11 km/h.",
			"after": "Bloop: I’m wearing it until it melts.",
		},
	]


static func _europe() -> Array:
	return [
		{
			"id": "pit_lane", "title": "Accidental entry", "track": "paris",
			"event": "teams", "bots": 5, "level": 1, "reward": "rocket",
			"checks": [G.TEAM, G.PODIUM, ["drift_ms", 1400]],
			"phone": [
				"Ludo: Welcome to the Mint team. All three cars score.",
				"Bloop: I already ate the mints.",
			],
			"tip": "Beat Cherry on points. Let a Mint teammate through if they have the better line.",
			"after": "Ludo: Your pit crew keeps asking for more sweets.",
		},
		{
			"id": "coast_to_coast", "title": "Coast to coast", "track": "amalfi",
			"mods": R.NO_BRAKES, "reward": "rsr",
			"checks": [["time", 325], ["recoveries", 4], ["time", 236]],
			"phone": [
				"Bloop: Who puts a brake pedal on the passenger side?",
				"You: That’s a footrest. Where did mine go?",
			],
			"tip": "You can’t brake or pull the handbrake. Let go of the gas long before a bend.",
			"after": "Bloop: Found it! It was under my towel.",
		},
		{
			"id": "wet_tyres", "title": "Water taxi", "track": "venice",
			"mods": R.FLOOD, "bots": 3, "level": 1, "reward": "papaya",
			"checks": [G.PODIUM, ["time", 285], G.WIN],
			"phone": [
				"You: Do these tires float?",
				"Bloop: The brochure says they’re full of air.",
			],
			"tip": "Brake on dry pavement and keep the wheels straight over water.",
			"after": "Ludo: That’s the fastest gondola I’ve seen this week.",
		},
		{
			"id": "cuckoo", "title": "Beat the cuckoo", "track": "swiss",
			"mods": R.ARCADE, "bots": 2, "reward": "bull",
			"checks": [["time", 320], ["recoveries", 3], G.WIN],
			"phone": [
				"Ludo: Make the cutoff before the clock strikes.",
				"Bloop: There’s a tiny wooden bird yelling at us.",
			],
			"tip": "Watch the train crossing. Park on a mint pad for two seconds to repair damage.",
			"after": "Bloop: We qualified. I’ve invited the bird.",
		},
		{
			"id": "pit_pass", "title": "Borrowed tuxedo", "track": "monaco",
			"bots": 1, "level": 1, "reward": "firenza",
			"checks": [G.WIN, ["drift", 900], G.CLEAN],
			"phone": [
				"Ludo: One lap around the marina. Winner gets my keys.",
				"Bloop: What’s the dress code for the podium?",
			],
			"tip": "A clean exit beats a wild entry. Draft behind Ludo, then use the next straight.",
			"after": "Ludo: Well driven. Your slime has my tuxedo, too.",
		},
		{
			"id": "croissant", "title": "Butter fingers", "track": "paris", "unlock": "pit_lane",
			"event": "potato", "bots": 1, "mods": R.BUMPER, "reward": "bug",
			"checks": [["potato", 0], ["hits", 1], G.CLEAN],
			"phone": [
				"Bloop: Fresh pastries! Careful, they’re hot.",
				"GPS: This pastry will explode in 18 seconds.",
			],
			"tip": "You start with the potato. Ram the other car before its 18-second fuse runs out, then get clear.",
			"after": "Bloop: I’ll stick to cold cereal.",
		},
		{
			"id": "black_tie", "title": "Black tie, black ice", "track": "swiss", "unlock": "cuckoo",
			"car": "bull", "mods": R.ICE | R.REVERSE, "reward": "rice",
			"checks": [["drift", 3100], ["drift_ms", 3000], ["time", 290]],
			"phone": [
				"Ludo: I left my bow tie back at the lodge.",
				"Bloop: Another turn on the ice? Say less.",
			],
			"tip": "Use small steering taps. Give yourself time to catch each slide before a jump.",
			"after": "Ludo: That’s a spaghetti noodle. I’ll take it.",
		},
	]


static func _mudik() -> Array:
	return [
		{
			"id": "first_shift", "title": "Shift happens", "track": "jakarta",
			"event": "delivery", "bots": 1, "reward": "angkot",
			"checks": [["cargo", 20], ["time", 305], ["cargo", 75]],
			"phone": [
				"Bang Udin: Deliver this box. Don’t open it.",
				"Bloop: It smells like somebody made a brave choice.",
				"Bang Udin: Durian.",
			],
			"tip": "Let the other courier go. Damage matters more than speed on this shift.",
			"after": "Bang Udin: Here are your keys. Leave the windows open.",
		},
		{
			"id": "kiri", "title": "Kiri, Bang!", "track": "pasar",
			"event": "kiri", "car": "angkot", "reward": "bajaj",
			"checks": [["fares", 1], ["fares", 2], ["time", 315]],
			"phone": [
				"Bang Udin: Two fares tonight. Slow down at their stops.",
				"Bloop: Which one’s getting on?",
				"You: The one already on our roof.",
			],
			"tip": "Cross rings 1 and 3 at 32 km/h or less. Rings 5 and 7 give you another chance.",
			"after": "Bloop: Our first tip! It says to slow down.",
		},
		{
			"id": "water_level", "title": "Knee-deep", "track": "banjir",
			"mods": R.FLOOD, "bots": 2, "reward": "oleng",
			"checks": [["recoveries", 8], ["time", 310], G.WIN],
			"phone": [
				"Bang Udin: The underpass is knee-deep. Take it easy.",
				"Bloop: I don’t have knees.",
			],
			"tip": "Pass the standing water in a straight line. Both falls and manual resets count.",
			"after": "Bang Udin: The truck is yours. Dry seats cost extra.",
		},
		{
			"id": "mudik", "title": "Three-wheel holiday", "track": "mudik",
			"car": "bajaj", "bots": 4, "mods": R.CARGO, "reward": "trans",
			"checks": [["place", 4], G.PODIUM, ["drift", 5500]],
			"phone": [
				"Bloop: Does everyone have to go home on the same day?",
				"Bang Udin: It’s mudik! Watch for flying luggage.",
			],
			"tip": "Watch for loose crates after every bump. Pass on the outside of the pack.",
			"after": "Bang Udin: Bus keys are in the glovebox. Don’t ask how.",
		},
		{
			"id": "last_bus", "title": "Last bus up", "track": "puncak",
			"bots": 1, "car": "trans", "level": 1, "reward": "metro",
			"checks": [G.WIN, ["recoveries", 3], ["time", 291]],
			"phone": [
				"Bang Udin: Last one up the hill buys supper.",
				"You: You have passengers!",
				"Bang Udin: Thirty-seven. They all voted to race.",
			],
			"tip": "Your bus takes time to accelerate. Straighten out early to make the uphill jumps.",
			"after": "Bang Udin: Keep the ferry money. I know a shortcut.",
		},
		{
			"id": "double_fare", "title": "Exact change", "track": "jakarta", "unlock": "first_shift",
			"event": "kiri", "car": "angkot", "bots": 1, "level": 1, "reward": "becak",
			"checks": [["fares", 2], G.WIN, ["recoveries", 2]],
			"phone": [
				"Bloop: Can we pay for breakfast in coins?",
				"Bang Udin: If you collect both fares.",
			],
			"tip": "Brake early for odd-numbered rings. Use the speedometer to stay below 32 km/h.",
			"after": "Bloop: One breakfast and a very heavy pocket.",
		},
		{
			"id": "parade", "title": "The tiny parade", "track": "pasar", "unlock": "kiri",
			"event": "cops", "car": "bajaj", "bots": 3, "level": 1, "mods": R.TINY, "reward": "odong",
			"checks": [["cops", 0], ["honks", 3], G.CLEAN],
			"phone": [
				"Bloop: Do we have a parade permit?",
				"You: If we make it to the other end, we’ll ask.",
			],
			"tip": "Stay moving if the police get close. Get either getaway driver home.",
			"after": "Bloop: We have a permit! It’s for last Wednesday.",
		},
		{
			"id": "night_movers", "title": "Night movers", "track": "banjir", "unlock": "water_level",
			"event": "convoy", "car": "oleng", "bots": 2, "level": 1, "reward": "innoy",
			"checks": [["delivery", 0], ["cargo", 50], ["time", 300]],
			"phone": [
				"Bang Udin: Last truck out. Watch out for the raider.",
				"Bloop: We’re moving a house?!",
			],
			"tip": "Keep the mint escort nearby to repair your load. Don’t let the red car ram you.",
			"after": "Bang Udin: You brought the whole house. Even the fish!",
		},
	]


static func _shortcut() -> Array:
	return [
		{
			"id": "sand_in_shoes", "title": "Sand in our shoes", "track": "bromo",
			"mods": R.SAND, "reward": "safari",
			"checks": [["time", 336], ["drift", 4800], ["recoveries", 2]],
			"phone": [
				"Bloop: Sand! We’re close to the sea.",
				"Dr. Rini: That’s the Sea of Sand. No water for miles.",
			],
			"tip": "Use small corrections on the loose surface. Leave room on both sides of your car.",
			"after": "Dr. Rini: Site vehicle unlocked. Help us test the approaches?",
		},
		{
			"id": "fault_line", "title": "One use only", "track": "kelok",
			"mods": R.BREAKAWAY, "bots": 2, "reward": "panther",
			"checks": [["recoveries", 7], ["air_distance", 120], G.WIN],
			"phone": [
				"You: Is this bridge safe?",
				"Dr. Rini: For one crossing, absolutely.",
				"Bloop: There are three of us.",
			],
			"tip": "Keep a steady line through the cracking pavement. Stopping gives it time to fall.",
			"after": "Dr. Rini: Well, now I know how many spares to order.",
		},
		{
			"id": "high_altitude", "title": "Thin air", "track": "himalaya",
			"mods": R.FUEL, "reward": "rover", "car": "safari",
			"checks": [["time", 344], ["recoveries", 4], ["time", 298]],
			"phone": [
				"GPS: Nearest fuel stop in 800 metres.",
				"You: Up?",
				"GPS: Up.",
			],
			"tip": "Ease off downhill. If you need fuel, stay still on a mint checkpoint pad for two seconds.",
			"after": "Bloop: I brought a little air back for the folks at home.",
		},
		{
			"id": "probe", "title": "Very warm reception", "track": "volcano",
			"mods": R.DIRECTOR, "bots": 1, "level": 1, "reward": "flint",
			"checks": [["air_distance", 100], ["recoveries", 4], G.WIN],
			"phone": [
				"Dr. Rini: I’m sending a few controlled test signals.",
				"You: The ground is shaking.",
				"Dr. Rini: Excellent reception!",
			],
			"tip": "Read each hazard warning before you launch. Stay central and keep speed for the gaps.",
			"after": "Bloop: A stone car came out of the tunnel. Is that normal?",
		},
		{
			"id": "tunnel_test", "title": "Tunnel vision", "track": "caldera",
			"bots": 3, "level": 1, "mods": R.NIGHT | R.SLIME, "reward": "plow",
			"checks": [["place", 2], ["time", 292], G.WIN],
			"phone": [
				"Dr. Rini: Race my tractor to the entrance. Two can fit.",
				"Bloop: Relax. I know a shortcut.",
			],
			"tip": "Avoid the slime behind the lead car. Take a wider line and pass when the tires bite.",
			"after": "GPS: Tunnel entered. Updating local time…",
		},
		{
			"id": "runoff", "title": "Lava lamp", "track": "mesa", "unlock": "sand_in_shoes",
			"event": "lava", "bots": 2, "level": 1, "reward": "paje",
			"checks": [G.FINISH, G.WIN, ["drift", 8000]],
			"phone": [
				"Dr. Rini: A little heat got into the old service road.",
				"Bloop: I thought those were brake lights.",
			],
			"tip": "Build a lead in the first 16 seconds. Beat the lava or survive longer than both rivals.",
			"after": "You: That explains the smell of toast.",
		},
		{
			"id": "hot_plate", "title": "Hot plate", "track": "volcano", "unlock": "probe",
			"event": "arena", "bots": 3, "mods": R.BUMPER | R.EXPLOSIVE_HORN, "reward": "fort",
			"checks": [["survive", 0], ["hits", 2], ["time", 60]],
			"phone": [
				"Bloop: They’ve built a round car park over the crater.",
				"You: It’s getting smaller.",
			],
			"tip": "Stay near the center. Use the horn when a rival is close to the edge.",
			"after": "Bloop: Great spot. The car is still here.",
		},
	]


static func _early() -> Array:
	return [
		{
			"id": "stone_wheels", "title": "Patent pending", "track": "stone",
			"car": "flint", "bots": 1, "reward": "digger",
			"checks": [["drift", 2100], ["air_distance", 112], G.WIN],
			"phone": [
				"Grog: Grog invent wheel. You try.",
				"Bloop: We already have four.",
				"Grog: Grog need lawyer.",
			],
			"tip": "Your stone car is heavy. Rotate early on the uphill bends and power out.",
			"after": "Grog: Sideways good. Grog invent sideways too.",
		},
		{
			"id": "nest", "title": "Which came first?", "track": "dino",
			"event": "delivery", "reward": "banso",
			"checks": [["cargo", 20], ["recoveries", 2], ["cargo", 100]],
			"phone": [
				"You: Why is that dinosaur chasing us?",
				"Bloop: My souvenir hatched.",
			],
			"tip": "Avoid the herds and get the baby home. If the cargo breaks, stop for a new crate.",
			"after": "Bloop: Its mum gave me a hug. My ribs are souvenirs now.",
		},
		{
			"id": "continental", "title": "Continental drift", "track": "bolivia",
			"mods": R.TINY, "reward": "coffin",
			"checks": [["recoveries", 9], ["drift_ms", 4000], ["time", 297]],
			"phone": [
				"GPS: Route changed. The continent has moved.",
				"You: How wide is that road?",
				"GPS: One point two cars.",
			],
			"tip": "Your car is tiny but it still slides. Approach the narrow bridges from the middle.",
			"after": "Bloop: Our tire tracks are going to be famous fossils.",
		},
		{
			"id": "tremors", "title": "Footsteps", "track": "dragon",
			"bots": 3, "level": 1, "mods": R.EARTHQUAKE, "reward": "sundae",
			"checks": [G.PODIUM, ["time", 280], G.WIN],
			"phone": [
				"Grog: Little lizard coming.",
				"You: Then why is the mountain moving?",
				"Grog: Big little lizard.",
			],
			"tip": "Look out for the shake warning. Ease off before an exposed ledge or narrow bend.",
			"after": "Grog: Lizard like ice cream. Grog have plan.",
		},
		{
			"id": "ice_age", "title": "The ice cream age", "track": "antarctic",
			"car": "sundae", "bots": 3, "level": 1, "mods": R.REVERSE, "reward": "fridge",
			"checks": [["place", 2], ["honks", 3], G.WIN],
			"phone": [
				"Grog: Grog invent fridge. Race ice cream van?",
				"Bloop: First two get the last cones.",
			],
			"tip": "Carry speed across the cracking ice. Your van needs a long run-up for the gaps.",
			"after": "Grog: Take fridge to future. Send postcard.",
		},
		{
			"id": "fetch", "title": "Don’t throw the stick", "track": "grove", "unlock": "stone_wheels",
			"event": "boss", "car": "flint", "reward": "bus",
			"checks": [["escape", 0], ["lives", 2], G.CLEAN],
			"phone": [
				"Bloop: I taught a dinosaur to fetch.",
				"You: What did you throw?",
				"Bloop: Our spare wheel.",
			],
			"tip": "Pass rings to slow the dinosaur. Keep at least one heart all the way to the finish.",
			"after": "Bloop: It came back with a school bus. Good boy!",
		},
		{
			"id": "cold", "title": "Prehistoric sneeze", "track": "dino", "unlock": "nest",
			"event": "infection", "bots": 1, "level": 1, "reward": "avanzo",
			"checks": [["infection", 0], ["time", 55], G.CLEAN],
			"phone": [
				"Bloop: A fern sneezed on me. Is that normal?",
				"Grog: Pass to other car. Fast.",
			],
			"tip": "You’re infected. Hit the other car hard within two minutes. Try a sideways swipe at the start.",
			"after": "You: That’s the last time we stop to smell the flowers.",
		},
		{
			"id": "cloud_forest", "title": "Above the clouds", "track": "bolivia", "unlock": "continental",
			"mods": R.FOG | R.REVERSE, "reward": "xania",
			"checks": [["time", 345], ["air_distance", 135], ["recoveries", 3]],
			"phone": [
				"GPS: Please return to the cloud.",
				"Bloop: I think it wants a backup.",
			],
			"tip": "Watch the minimap for the next bend. A ring may be just beyond the fog.",
			"after": "GPS: Backup complete. No signal for 65 million years.",
		},
	]


static func _problem() -> Array:
	return [
		{
			"id": "launch", "title": "Packing light", "track": "orbit",
			"mods": R.GRAVITY, "reward": "chair",
			"checks": [["air_distance", 130], ["time", 320], ["recoveries", 3]],
			"phone": [
				"Fizz: Welcome to orbit. Grab your luggage before it drifts.",
				"You: Our boarding pass says ‘ground floor’.",
			],
			"tip": "Low gravity stretches your jumps. Ease off before the lip to avoid overshooting the landing.",
			"after": "Fizz: Great landing. Borrow a chair and explore the station.",
		},
		{
			"id": "midnight_snack", "title": "Midnight snack", "track": "kitchen",
			"car": "fridge", "mods": R.TINY, "event": "delivery", "reward": "cart",
			"checks": [["delivery", 0], ["cargo", 60], ["recoveries", 2]],
			"phone": [
				"You: Are we very small, or is this a huge kitchen?",
				"Bloop: I’m willing to eat until we find out.",
			],
			"tip": "Time your run under the spinning obstacles. They can throw you right off the table.",
			"after": "Bloop: Found the reset button! It was a raisin.",
		},
		{
			"id": "spin_cycle", "title": "Spin cycle", "track": "bath",
			"car": "chair", "mods": R.BOUNCY, "bots": 2, "reward": "loo",
			"checks": [["drift_ms", 1800], ["air_distance", 120], G.WIN],
			"phone": [
				"Fizz: If you see bubbles, you’ve found the bathroom.",
				"Bloop: If you see me, throw a towel.",
			],
			"tip": "Keep one slide going through a long corner. Wait for the second bounce before turning.",
			"after": "Bloop: The beach towels have finally earned their keep.",
		},
		{
			"id": "lost_remote", "title": "Look under the bed", "track": "bedroom",
			"event": "seek", "bots": 2, "level": 1, "reward": "carpet",
			"checks": [["seek", 0], ["time", 90], ["recoveries", 1]],
			"phone": [
				"Fizz: Two toys ran off with the remote.",
				"You: The one with the reset button?",
				"Fizz: Ready or not…",
			],
			"tip": "After the head start, cut across the drums to catch the hiders. Watch the outer rim.",
			"after": "You: Got it! Wait. Who just turned out the lights?",
		},
		{
			"id": "indigestion", "title": "You ate the car?!", "track": "stomach",
			"mods": R.BUMPER | R.GROWING | R.REVERSE, "bots": 3, "level": 1, "reward": "desk",
			"checks": [["place", 2], ["hits", 2], G.WIN],
			"phone": [
				"Bloop: I think we’re inside a giant slime.",
				"Fizz: Race me to the exit before it gets the hiccups!",
			],
			"tip": "Big hits grow your car. Keep space beside the walls after a collision.",
			"after": "GPS: Reset successful. Please enjoy your descent.",
		},
		{
			"id": "moonwalk", "title": "Space walk", "track": "orbit", "unlock": "launch",
			"mods": R.REPULSION | R.EXPLOSIVE_HORN, "bots": 3, "event": "arena", "reward": "fork",
			"checks": [["survive", 0], ["time", 60], ["honks", 3]],
			"phone": [
				"Bloop: Is that an observation deck?",
				"Fizz: It is if you stay on it.",
			],
			"tip": "Repulsion pushes close cars apart. Point your nose back toward the middle before a bump.",
			"after": "Bloop: I can see our hotel from here!",
		},
		{
			"id": "undercover", "title": "Swept under the rug", "track": "bedroom", "unlock": "lost_remote",
			"car": "carpet", "mods": R.INVISIBLE, "bots": 3, "level": 1, "reward": "medic",
			"checks": [G.PODIUM, ["time", 303], G.WIN],
			"phone": [
				"Fizz: Some of the toys know how to disappear.",
				"Bloop: I think one just sat on me.",
			],
			"tip": "Listen for engines during the invisible phase. The missing cars can still hit you.",
			"after": "Bloop: Good news. I found the ambulance.",
		},
	]


static func _bali() -> Array:
	return [
		{
			"id": "north", "title": "North of the beach", "track": "aurora",
			"mods": R.WEATHER | R.NIGHT, "bots": 3, "level": 1, "reward": "cyber",
			"checks": [G.PODIUM, ["recoveries", 2], G.WIN],
			"phone": [
				"GPS: Welcome back to Earth.",
				"Bloop: Any chance we could land a bit closer to Bali?",
			],
			"tip": "When the weather shifts, settle the car first and let the new grip come to you.",
			"after": "Nia: The gang’s throwing you a party. Bring snacks!",
		},
		{
			"id": "shopping", "title": "One last errand", "track": "grocery",
			"mods": R.MAGNET | R.REPULSION, "car": "cart", "bots": 3, "level": 1, "reward": "fit",
			"checks": [["drift", 3000], ["recoveries", 4], G.WIN],
			"phone": [
				"Bloop: I put a coin in the cart and now it follows me.",
				"You: So do all the other carts!",
			],
			"tip": "A magnet pulls you in, then repulsion pushes you away. Use the swing to start a drift.",
			"after": "Bloop: I’ve packed a snack for every leg of the trip home.",
		},
		{
			"id": "renovation", "title": "Sea view pending", "track": "build",
			"event": "convoy", "car": "oleng", "bots": 2, "level": 1, "reward": "derby",
			"checks": [["cargo", 25], ["cargo", 75], ["time", 322]],
			"phone": [
				"Nia: Could you pick up some parts for the beach stage?",
				"Bloop: They’ve given us the entire stage.",
			],
			"tip": "Watch your mirrors. Let your escort catch up if a raider damages the stage.",
			"after": "Nia: Lovely. We’ll put the wheels under the dance floor.",
		},
		{
			"id": "gate_closed", "title": "Final call", "track": "airport",
			"event": "teams", "bots": 5, "level": 1, "reward": "egg",
			"cast": [2, 0, 3, 1, 4],
			"checks": [G.TEAM, ["time", 295], G.WIN],
			"phone": [
				"Kez: The whole Mint team’s on your flight.",
				"Yuzu: Make sure we all get to the gate!",
			],
			"tip": "Leave your teammates room on the runway. All three Mint finishing positions count.",
			"after": "Nia: You made it. One last surprise before check-in…",
		},
		{
			"id": "check_in", "title": "Check-in at sunset", "track": "tide",
			"bots": 8, "level": 1, "schedule": ["tide", "sakura", "bali"],
			"checks": [["gp", 5], ["gp", 3], ["gp", 1]],
			"phone": [
				"Nia: Three races with everyone you picked up on the way.",
				"You: And then we can go to the beach?",
				"Nia: Last finish line is right on it.",
			],
			"tip": "Earn points at Tidepool Bay and Sakura Ridge. Finish Bali Breakers in the top five overall.",
			"after": "Nia: Key for two? I believe you’ve earned it.",
		},
		{
			"id": "lost_luggage", "title": "Lost luggage", "track": "aurora", "unlock": "north",
			"event": "bounty", "bots": 3, "mods": R.BUMPER, "level": 1, "reward": "brio",
			"checks": [["bounty", 1], ["bounty", 2], ["hits", 3]],
			"phone": [
				"Kez: Someone took my suitcase!",
				"Bloop: I can see the tag from here.",
			],
			"tip": "Hit the marked car. You get a claim if it slides off the road within four seconds.",
			"after": "Kez: That’s mine! I’d know that dent anywhere.",
		},
		{
			"id": "coupon", "title": "Two for one", "track": "tide", "unlock": "shopping",
			"event": "sabotage", "laps": 2, "bots": 3, "level": 1, "reward": "sting",
			"checks": [["place", 2], ["honks", 1], G.WIN],
			"phone": [
				"Bloop: The store gave me a free trap with the snacks.",
				"You: Read the small print before you honk.",
			],
			"tip": "Honk on lap one to mark a side of the next ring. Your own trap can catch you on lap two.",
			"after": "Bloop: I’m returning this one. It works.",
		},
		{
			"id": "stage_dive", "title": "Stage dive", "track": "build", "unlock": "renovation",
			"car": "derby", "mods": R.GRAVITY | R.TINY, "reward": "peel",
			"checks": [["air_distance", 142], ["time", 307], ["recoveries", 2]],
			"phone": [
				"Nia: We need someone to test the stunt ramp.",
				"Bloop: I volunteer our luggage.",
			],
			"tip": "Set your line before takeoff. Too much speed takes you past the landing in low gravity.",
			"after": "Nia: The luggage is fine. One more space in the garage!",
		},
	]
