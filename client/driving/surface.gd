extends RefCounted
## See server/surface.go. The same patches drive handling, spray, ground
## tracks, replay playback and a late spectator's view of the rising water.
const Rules := preload("res://client/game/rules.gd")
const DRY := 0
const WATER := 1
const MUD := 2
const SAND := 3
const FLAGS := [Rules.FLOOD, Rules.MUD, Rules.SAND]
const NATIVE := ["banjir", "venice", "grocery", "stomach", "puncak", "bolivia", "bromo"]


static func prepare(track: Dictionary) -> PackedByteArray:
	var n: int = track.path.size()
	var blocked := PackedByteArray()
	blocked.resize(n)
	var two_way := bool(track.get("two_way", false))
	var reverse := two_way and bool(track.get("reverse", false))
	var margin := 27 if two_way else 21
	for k in track.ramp_starts.size():
		var start := maxi(0, int(track.ramp_starts[k]) - 21)
		var end := mini(n, int(track.landings[k]) + margin)
		for i in range(start, end):
			blocked[i] = 1
	for h: Dictionary in track.get("hazards", []):
		var start := maxi(0, int(h.index) - (12 if two_way else 8))
		var end := mini(n, int(h.index) + 12)
		for i in range(start, end):
			blocked[i] = 1
	var result := PackedByteArray()
	result.resize(n)
	var stride := n / 8
	var zone := 0
	for leg in 8:
		var begin := 0
		var length := 0
		var run := 0
		for j in range(leg * stride + 6, (leg + 1) * stride - 6):
			var i := n - 1 - j if reverse else j
			if blocked[i]:
				run = 0
				continue
			run += 1
			if run > length:
				begin = j + 1 - run
				length = run
		if length < 6:
			continue
		zone += 1
		var take := mini(26, length)
		begin += (length - take) / 2
		for j in range(begin, begin + take):
			result[n - 1 - j if reverse else j] = zone
	return result


static func patch(track: Dictionary, index: int, mods: int, hazards: bool) -> int:
	if not track.has("patches") or index < 0 or index >= track.patches.size():
		return DRY
	if mods & (Rules.BREAKAWAY | Rules.DIRECTOR) and track.get("incident_spans", {}).has(index):
		return DRY
	var zone := int(track.patches[index])
	if zone == 0:
		return DRY
	var mask := mods & Rules.SURFACES
	if mask == 0:
		if not hazards:
			return DRY
		match track.id:
			"banjir": return WATER
			"venice", "grocery", "stomach": return WATER if zone % 2 else DRY
			"puncak", "bolivia": return MUD if zone % 2 == 0 else DRY
			"bromo": return SAND if zone % 2 == 0 else DRY
		return DRY
	var count := int(bool(mask & Rules.FLOOD)) + int(bool(mask & Rules.MUD)) + int(bool(mask & Rules.SAND))
	var choice := (zone - 1) % count
	for i in FLAGS.size():
		if mask & FLAGS[i]:
			if choice == 0:
				return i + 1
			choice -= 1
	return DRY


static func flood_level(tick: int) -> float:
	return .5 - .5 * cos((maxi(0, tick) % 1200) * (TAU / 1200.))


## x is rolling resistance per second, y the fraction of grip lost.
static func resistance(kind: int, tick: int, mass: float, speed: float) -> Vector2:
	match kind:
		WATER:
			var depth := flood_level(tick)
			var lift := clampf((speed - 6.) / 13., 0., 1.) * (.30 + .56 * depth)
			return Vector2(.022 + .045 * depth, minf(.91, lift / maxf(.7, mass)))
		MUD:
			return Vector2(.13, .34 * clampf(speed / 10., 0., 1.))
		SAND:
			return Vector2(.085, .12 * clampf(speed / 12., 0., 1.))
	return Vector2.ZERO
