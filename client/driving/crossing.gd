extends RefCounted
## See server/crossing.go. Discovery is shared by the visuals, bot lookahead,
## local cars and network prediction. Store only spans, never scene nodes.
const Rules := preload("res://client/game/rules.gd")
const MASK := Rules.BREAKAWAY | Rules.BRIDGE_FORCE | Rules.HERD_FORCE | Rules.TRAFFIC_FORCE | Rules.FRIDGE_FORCE


static func prepare(track: Dictionary) -> Dictionary:
	var zones: PackedByteArray = track.patches
	var spans := {}
	var i := 0
	var backwards := bool(track.get("two_way", false)) and bool(track.get("reverse", false))
	while i < zones.size():
		var zone := int(zones[i])
		if zone == 0:
			i += 1
			continue
		var end := i + 1
		while end < zones.size() and zones[end] == zone:
			end += 1
		var mid := (i + end + int(backwards)) / 2
		var item := Vector2i(mid, zone)
		for k in range(mid - 2, mid + 2):
			spans[k] = item
		i = end
	return spans


static func broken(zone: int, elapsed: int, mods: int) -> bool:
	return bool(mods & Rules.BRIDGE_FORCE) or (mods & Rules.BREAKAWAY and elapsed >= 300 and (elapsed + zone * 139) % 900 >= 750)


static func direction(zone: int) -> float:
	return -1.0 if zone % 2 == 0 else 1.0


static func offset(age: int, i: int, mods: int) -> float:
	if mods & Rules.FRIDGE_FORCE:
		return 1.8
	var phase := age / 180.0
	if mods & Rules.HERD_FORCE:
		return (phase - .5) * 40.0 + 3.0 - i * 6.0
	return (phase - .5) * 46.0 + 6.0 - i * 6.0


static func shove(s: Dictionary, track: Dictionary, span: Vector2i, scale: float) -> Vector2:
	var mods := int(s._mods)
	if s.protect > 0 or s.air > 0 or s.stun > 0 or not mods & (Rules.HERD_FORCE | Rules.FRIDGE_FORCE | Rules.TRAFFIC_FORCE):
		return Vector2.ZERO
	var path: PackedVector2Array = track.path
	var back := bool(track.get("two_way", false)) and bool(track.get("reverse", false))
	var tangent := (path[span.x + (-1 if back else 1)] - path[span.x]).normalized()
	var right := Vector2(-tangent.y, tangent.x)
	var rel := Vector2(s.x, s.z) - path[span.x]
	if absf(rel.dot(tangent)) > 2.8:
		return Vector2.ZERO
	var age := (int(s._elapsed) + 37 * span.y) % 180
	var fridge := bool(mods & Rules.FRIDGE_FORCE)
	if fridge and (age < 66 or age >= 145):
		return Vector2.ZERO
	var count := 1 if fridge else (2 if mods & Rules.HERD_FORCE else 3)
	var side := direction(span.y)
	var radius := 1.65 if fridge else 2.1
	for i in count:
		var gap := rel.dot(right) - side * offset(age, i, mods)
		if absf(gap) >= radius + .7 * (scale - 1.0):
			continue
		if fridge:
			side = 1.0 if gap >= 0.0 else -1.0
			s.air = 1.0 / 60.0
			s.vy = 5.8
		s.vx = s.vx * .55 + right.x * side * 9.0
		s.vz = s.vz * .55 + right.y * side * 9.0
		return Vector2(.76, -side * 3.2)
	return Vector2.ZERO
