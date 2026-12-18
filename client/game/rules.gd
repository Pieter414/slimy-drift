extends RefCounted
## Protocol v8. Options travel with a race, never with the car catalog.
const ICE := 1
const GRAVITY := 2
const BUMPER := 4
const TINY := 8
const GARAGE := 16
const DEATH := 32
const REVERSE := 64
const WEATHER := 128
const NO_BRAKES := 256
const SHARED_FATE := 512
const GROWING := 1024
const RANDOM_STEERING := 2048
const EXPLOSIVE_HORN := 4096
const BLIND_DRIVER := 8192
const MUSICAL_CARS := 16384
const MISSING_WHEEL := 32768
const EARTHQUAKE := 1 << 16
const MAGNET := 1 << 17
const REPULSION := 1 << 18
const INVISIBLE := 1 << 19
const SLIME := 1 << 20
const BOUNCY := 1 << 21
const SHRINKING := 1 << 22
const FOG := 1 << 23
const CARGO := 1 << 24
const DOUBLE_BACK := 1 << 25
const ARCADE := 1 << 26
const HARDCORE := 1 << 27
const DAMAGE_MASK := ARCADE | HARDCORE
const FLOOD := 1 << 28
const MUD := 1 << 29
const SAND := 1 << 30
const WIND := 1 << 31
const BREAKAWAY := 1 << 32
const FUEL := 1 << 33
const TOW := 1 << 34
const BLOWOUT := 1 << 35
const NIGHT := 1 << 36
const TRUST := 1 << 37
const TELEPHONE := 1 << 38
const MECHANIC := 1 << 39
const BACKSEAT := 1 << 40
const DIRECTOR := 1 << 41
const SUPPORT := MECHANIC | BACKSEAT
# Internal transient forces, deliberately outside MODIFIER_MASK.
const STORM_FORCE := 1 << 42
const QUAKE_FORCE := 1 << 43
const BRIDGE_FORCE := 1 << 44
const HERD_FORCE := 1 << 45
const TRAFFIC_FORCE := 1 << 46
const FRIDGE_FORCE := 1 << 47
const CREW_EXTRAS := TRUST | TELEPHONE | MECHANIC | BACKSEAT
const SURFACES := FLOOD | MUD | SAND
const MODIFIER_MASK := ((DIRECTOR << 1) - 1) & ~DAMAGE_MASK
const MAX_MODS := HARDCORE | MODIFIER_MASK
# Count vehicles after grouping shared seats. Keep in sync with server/options.go.
const RIVAL_MODS := (BUMPER | DEATH | SHARED_FATE | GROWING | EXPLOSIVE_HORN |
	MUSICAL_CARS | MAGNET | REPULSION | INVISIBLE | SLIME | CARGO | TOW)
const PADS := DAMAGE_MASK | FUEL | BLOWOUT
const DAMAGE_LEVELS := ["Cosmetic", "Arcade", "Hardcore"]
const CAR_LIMITS := {
	"burst": 120, "tow": 29, "towing": 240,
	"tune": 53, "flat": 4, "lost": 4, "pit": 120, "slime": 150, "streak": 1 << 30, "narrow": 4,
}
const CAR_FLOATS := {"fuel": 100.0, "roll": TAU, "pull": 0.18, "temp": 100.0, "wear": 100.0, "heat": 100.0}
const DIRT_TICKS := 150
const DRAFT_TICKS := 90
const BLAST_COOLDOWN := 300
const FLIP_CYCLE := 18 * 60
const FLIP_LENGTH := 3 * 60
const POINTS := [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
const DEFAULT := {"rounds": 1, "mods": 0, "bots": 0, "swap": false}
const TITLES := [
	"Black Ice", "Low Gravity", "Bumper Cars", "Tiny Trouble",
	"Random Garage", "Sudden Death", "Reverse Circuit", "Unstable Weather",
	"No Brakes", "Shared Fate", "Growing Cars", "Random Steering",
	"Explosive Horn", "Blind Driver", "Musical Cars", "One Wheel Missing",
	"Earthquake", "Magnet Cars", "Repulsion", "Invisible Rivals",
	"Slippery Slime", "Bouncy Suspension", "Shrinking Road", "Fog of War",
	"Loose Cargo", "Double Back",
	"Flooded Lanes", "Mud Bath", "Sand Trap", "Crosswinds",
	"Breakaway Road", "Fuel Stops", "Tow Rescue", "Blowouts",
	"Night Shift", "Trust Fall", "Broken Telephone", "Remote Mechanic",
	"Backseat Camera", "Race Director",
]


## Bits 26 and 27 belong to damage in earlier replays.
static func flag(index: int) -> int:
	return 1 << (index if index < 26 else index + 2)


static func valid_mods(mods: int) -> bool:
	return mods >= 0 and mods <= MAX_MODS and (mods & DAMAGE_MASK) != DAMAGE_MASK


static func minimum_laps(options: Dictionary) -> int:
	var playlist: Array = options.get("playlist", [])
	if options.get("event") in ["haunted", "sabotage"] or "haunted" in playlist or "sabotage" in playlist:
		return 2
	return 2 if options.get("swap", false) or (int(options.get("mods", 0)) & (MUSICAL_CARS | SHRINKING | DOUBLE_BACK)) else 1


static func crew_block(mode: String) -> int:
	match mode:
		"pairs", "trios": return TELEPHONE
		"guided3": return BLIND_DRIVER | (CREW_EXTRAS & ~TELEPHONE)
	return BLIND_DRIVER | CREW_EXTRAS


static func valid_roles(mods: int, swap: bool) -> bool:
	var role := mods & CREW_EXTRAS
	return not role or (not swap and not (role & (role - 1)) and not (mods & BLIND_DRIVER)
		and (role != MECHANIC or (mods & DAMAGE_MASK)))


static func support_role(mods: int, id: int, captain: int, members: Array, pilot := 0) -> String:
	if mods & SUPPORT:
		if id == captain:
			return "Driver"
		return "Mechanic" if mods & MECHANIC else "Camera"
	if mods & TELEPHONE:
		if not pilot:
			pilot = captain
		if id == pilot:
			return "Blind driver"
		# Match the server's captain-first order, including offline seats.
		var order := members.duplicate()
		order.erase(captain)
		order.sort()
		order.push_front(captain)
		return "Messenger" if id == order[(order.find(pilot) + 1) % order.size()] else "Navigator"
	return ""


static func needs_crew(options: Dictionary) -> bool:
	return options.get("swap", false) or bool(int(options.get("mods", 0)) & (BLIND_DRIVER | CREW_EXTRAS))


static func damage_level(mods: int) -> int:
	return clampi((mods & DAMAGE_MASK) / ARCADE, 0, 2)


static func tune(gear: int, assist: int, suspension: int) -> int:
	return clampi(gear, 0, 5) + 6 * clampi(assist, 0, 2) + 18 * clampi(suspension, 0, 2)


static func invisible(elapsed: int, mods: int) -> bool:
	return bool(mods & INVISIBLE) and maxi(0, elapsed) % 720 >= 540


static func lane_ratio(state: Dictionary) -> float:
	return 1.0 - 0.11 * int(state.get("narrow", 0))


static func combo(state: Dictionary) -> int:
	return 1 + mini(4, int(state.get("streak", 0)) / 90)


static func drift_label(state: Dictionary) -> String:
	var x: float = state.vx
	var z: float = state.vz
	var yaw: float = state.yaw
	var across := x * cos(yaw) - z * sin(yaw)
	var along := -x * sin(yaw) - z * cos(yaw)
	var angle := roundi(rad_to_deg(atan2(absf(across), absf(along))))
	return "DRIFT %d°  ×%d   %d" % [angle, combo(state), state.drift]


static func gear_label(state: Dictionary, gear: int) -> String:
	var manual := int(state.get("tune", 0)) % 6
	return "R" if gear < 0 else ("M%d" % manual if manual else str(gear))


static func names(mods: int) -> PackedStringArray:
	var result := PackedStringArray()
	for i in TITLES.size():
		if mods & flag(i):
			result.append(TITLES[i])
	if mods & DAMAGE_MASK:
		result.append(DAMAGE_LEVELS[damage_level(mods)] + " damage")
	return result


## Sparse wire fields default to idle. Keep the limits next to their rules,
## including the horn clock that persists through a recovery.
static func valid_state(car: Dictionary, tick: int) -> bool:
	for key in ["dirt", "draft", "blast_tick"]:
		var value: Variant = car.get(key, 0)
		var limit := DIRT_TICKS if key == "dirt" else (DRAFT_TICKS if key == "draft" else tick)
		if not (value is float or value is int) or not is_finite(value) or value < 0 or value > limit or value != int(value):
			return false
		car[key] = int(value)
	for key in ["view", "cool", "service"]:
		var value: Variant = car.get(key, 0)
		var limit: int = {"view": 2, "cool": 480, "service": 1200}[key]
		if not _number(value, -1 if key == "view" else 0, limit) or value != int(value):
			return false
		car[key] = int(value)
	for key in CAR_LIMITS:
		var value: Variant = car.get(key, 0)
		if not _number(value, 0, CAR_LIMITS[key]) or value != int(value):
			return false
		car[key] = int(value)
	for key in CAR_FLOATS:
		var value: Variant = car.get(key, 0.0)
		var limit: float = CAR_FLOATS[key]
		if not _number(value, -limit if key == "roll" or key == "pull" else 0.0, limit):
			return false
		car[key] = float(value)
	if (car.flat and car.lost) or not _valid_prop(car.get("debris", []), true) or not _valid_prop(car.get("trail", []), false):
		return false
	car.debris = car.get("debris", [])
	car.trail = car.get("trail", [])
	return true


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and value >= low and value <= high


static func _valid_prop(item: Variant, solid: bool) -> bool:
	if item is not Array:
		return false
	if item.is_empty():
		return true
	if item.size() != (5 if solid else 6):
		return false
	for value in item:
		if not _number(value, -10000.0, 10000.0):
			return false
	if item[-1] < 1 or item[-1] > (360 if solid else 108) or int(item[-1]) != item[-1]:
		return false
	if solid:
		return item[0] == 1 or item[0] == 2
	# Directions are normalized, then rounded to four decimal places.
	return absf(item[3] * item[3] + item[4] * item[4] - 1.0) < 0.0002


static func sync_vehicle(shown: Dictionary, car: Dictionary) -> void:
	for key in ["view", "cool", "service"]:
		shown[key] = int(car.get(key, 0))
	for key in CAR_LIMITS:
		shown[key] = int(car.get(key, 0))
	for key in CAR_FLOATS:
		shown[key] = float(car.get(key, 0.0))
	# Predictions replace these arrays. Don't mutate a saved history sample.
	shown.debris = car.get("debris", [])
	shown.trail = car.get("trail", [])


## All drivers get the same three-second switch at a different instant in
## each block. Negative means elapsed ticks since the last inversion.
static func steering_clock(elapsed: int) -> int:
	var block := maxi(0, elapsed) / FLIP_CYCLE
	var start := 8 * 60 + (block * block * 71 + block * 241 + 137) % 360
	return start - maxi(0, elapsed) % FLIP_CYCLE


static func inverted(elapsed: int) -> bool:
	var until := steering_clock(elapsed)
	return until <= 0 and until > -FLIP_LENGTH


static func scale_for(mods: int, hits: int) -> float:
	return 1.0 + 0.10 * clampi(hits, 0, 5) if mods & GROWING else 1.0


## Original team order and lap are available to late spectators and stored
## replays. Never mutate the starting lineup or a user's garage selection.
static func model_index(index: int, count: int, lap: int, mods: int) -> int:
	return posmod(index + maxi(0, lap - 1), count) if mods & MUSICAL_CARS else index


static func status(state: Dictionary, tick: int, mods: int, platform := false) -> String:
	if state.get("finish_ms", 0) != 0 or tick < 540:
		return ""
	var elapsed := tick - 540
	if mods & PADS and state.get("pit", 0) > 0:
		if mods & FUEL:
			return "Tank full!" if state.pit >= 120 else "Service  %.1fs" % ((120 - state.pit) / 60.0)
		return "Repaired!" if state.pit >= 120 else "Repairing  %.1fs" % ((120 - state.pit) / 60.0)
	if mods & RANDOM_STEERING:
		var until := steering_clock(tick - 540)
		if until > 0 and until <= 180:
			return "Steering flips in %d" % ceili(until / 60.0)
		if until <= 0 and until > -FLIP_LENGTH:
			return "Reversed!  %ds" % ceili((FLIP_LENGTH + until) / 60.0)
	if mods & EARTHQUAKE and elapsed % 1200 >= 930:
		var gap := 1050 - elapsed % 1200
		return "Quake in %d" % ceili(gap / 60.0) if gap > 0 else "Earthquake!"
	if invisible(elapsed, mods):
		return "Listen for rivals!"
	if state.get("slime", 0):
		return "Slime  %.1fs" % (state.slime / 60.0)
	if mods & FUEL and state.get("fuel", 100.0) <= 15.0 and elapsed % 240 < 110:
		return "Reserve! Stop at a pad" if state.fuel <= 0.0 else "Fuel low! Stop at a pad"
	if state.get("tow", 0):
		return "Tow line  %.1fs" % (state.towing / 60.0)
	if mods & BLOWOUT and 75 < state.get("burst", 0) and not state.get("flat", 0):
		return "Blowout risk! Lift off"
	if mods & (DAMAGE_MASK | BLOWOUT):
		if float(state.get("heat", 0.0)) >= 85.0:
			return "Too hot!  Lift off"
		if state.get("lost", 0) or state.get("flat", 0):
			if not platform and elapsed % 240 >= 120:
				return "Stop at a mint pad"
			return "Wheel lost!" if state.get("lost", 0) else "Puncture!"
		if float(state.get("wear", 0.0)) >= 78.0:
			return "Tire wear  %d%%" % roundi(state.wear)
		if absf(state.get("pull", 0.0)) > 0.03 and elapsed % 240 >= 120:
			return "Bent steering"
	if int(state.get("dirt", 0)) > 0:
		return "Dirty tires  %.1fs" % (state.dirt / 60.0)
	if int(state.get("draft", 0)) > 0:
		return "Slipstream  %d%%" % roundi(100.0 * state.draft / DRAFT_TICKS)
	if mods & EXPLOSIVE_HORN:
		var last := int(state.get("blast_tick", 0))
		var remaining := last + BLAST_COOLDOWN - tick
		return "Horn ready" if last == 0 or remaining <= 0 else "Horn  %ds" % ceili(remaining / 60.0)
	if mods & DAMAGE_MASK:
		return "Heat %d   Tire %d" % [roundi(state.get("heat", 0.0)), roundi(state.get("temp", 0.0))]
	if mods & SHRINKING and state.get("narrow", 0):
		return "Road  %d%%" % roundi(lane_ratio(state) * 100.0)
	return ""
