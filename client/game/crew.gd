extends RefCounted
## Seats own buttons. Cars are keyed by the captain's seat throughout a race.
const GAS := 1
const BRAKE := 2
const LEFT := 4
const RIGHT := 8
const DRIFT := 16
const RECOVER := 32
const ALL := GAS | BRAKE | LEFT | RIGHT | DRIFT | RECOVER
const FRONT_AXLE := ALL & ~DRIFT
const REAR_AXLE := ALL & ~RECOVER
const BITS := [GAS, BRAKE, LEFT, RIGHT, DRIFT, RECOVER]
const LABELS := ["Gas", "Brake", "Left", "Right", "Drift", "Recover"]
const MODES := ["classic", "pairs", "trios", "guided", "guided3"]
const MAX_CARS := 10
const MAX_PLAYERS := MAX_CARS * 2


static func guided(mode: String) -> bool:
	return mode in ["guided", "guided3"]


static func mode_name(mode: String) -> String:
	if guided(mode):
		return "Blind pairs" if mode == "guided" else "Blind trios"
	return mode.capitalize()


static func label(mask: int) -> String:
	var parts := PackedStringArray()
	for i in BITS.size():
		if mask & BITS[i]:
			parts.append(LABELS[i])
	return " · ".join(parts)


static func capacity(mode: String) -> int:
	if mode not in MODES:
		return 0
	return MAX_CARS if mode == "classic" else MAX_PLAYERS


static func sizes(mode: String, count: int) -> Array:
	if count < 1 or count > capacity(mode):
		return []
	# Keep in step with nextGroup in server/crew.go. Avoid stranding a
	# driver alone by using a trio for the last three seats in Pairs.
	var groups := []
	while count > 0:
		var amount := 2
		if mode == "classic" or count == 1:
			amount = 1
		elif count == 3 or (mode in ["trios", "guided3"] and count % 3 == 0):
			amount = 3
		groups.append(amount)
		count -= amount
	return groups


static func valid(mode: String, assignments: Array) -> bool:
	var expected := sizes(mode, assignments.size())
	if expected.is_empty():
		return false
	var captains := {}
	var groups := {}
	for a in assignments:
		if (
			a is not Dictionary or a.get("id") is not int or a.get("team") is not int
			or a.get("controls") is not int or a.id < 1 or a.id > MAX_PLAYERS or a.id in captains
			or a.controls < 0 or a.controls > ALL
			or (guided(mode) and a.controls != (ALL if a.id == a.team else 0))
		):
			return false
		captains[a.id] = a.team
		if a.team not in groups:
			groups[a.team] = []
		groups[a.team].append(a.controls)
	for team in groups:
		var count: int = groups[team].size()
		if captains.get(team) != team or count not in expected:
			return false
		expected.erase(count)
		var assigned := 0
		for mask in groups[team]:
			if assigned & mask:
				return false
			var buttons := 0
			for bit in BITS:
				if mask & bit:
					buttons += 1
			if not guided(mode) and buttons * count != BITS.size():
				return false
			assigned |= mask
		if assigned != ALL:
			return false
	return expected.is_empty()


static func team_id(players: Array, seat: int) -> int:
	for p in players:
		if p.id == seat:
			return int(p.get("team", p.id))
	return 0


static func effective(players: Array, seat: int) -> int:
	# Restore the base split automatically when the missing seat reconnects.
	var team := team_id(players, seat)
	var active: Array[int] = []
	var missing := ALL
	var mask := 0
	for p in players:
		if p.get("team", p.id) != team or not p.online:
			continue
		var controls := int(p.get("controls", ALL))
		active.append(p.id)
		missing &= ~controls
		if p.id == seat:
			mask = controls
	if seat not in active:
		return 0
	# A zero-action navigator can call turns but never inherits the wheel.
	if mask == 0:
		return 0
	active.sort()
	var index := 0
	for bit in BITS:
		if missing & bit:
			if active[index % active.size()] == seat:
				mask |= bit
			index += 1
	return mask


static func axle_mask(players: Array, seat: int) -> int:
	var team := team_id(players, seat)
	var partner := false
	var online := false
	for person in players:
		if person.team == team and person.online:
			if person.id == seat:
				online = true
			else:
				partner = true
	if not online:
		return 0
	if not partner:
		return ALL
	return FRONT_AXLE if seat == team else REAR_AXLE


static func axle_label(mask: int) -> String:
	if mask == ALL:
		return "All controls"
	return "Front · pedals · recover" if mask == FRONT_AXLE else "Rear · pedals · drift"


static func cars(players: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seats := players.duplicate()
	seats.sort_custom(func(a, b): return a.id < b.id)
	for captain in seats:
		if captain.id != captain.get("team", captain.id):
			continue
		var car: Dictionary = captain.duplicate()
		var names := PackedStringArray()
		var members: Array[int] = []
		car.online = false
		for p in seats:
			if p.get("team", p.id) == captain.id:
				members.append(p.id)
				names.append(p.get("name", "Player %d" % p.id))
				car.online = car.online or p.online
		car.name = " + ".join(names)
		car.member_names = names
		car.members = members
		result.append(car)
	return result


## Key every label by the captain's stable seat, even after a pass or disconnect.
## Keep the individual names intact. A driver can type a plus sign themselves.
static func display_names(cars_in_race: Array, compact := false) -> Dictionary:
	var labels := {}
	for car in cars_in_race:
		var title: String = car.name
		if compact and car.has("member_names") and car.member_names.size() > 1:
			var parts: PackedStringArray = car.member_names.duplicate()
			for i in parts.size():
				parts[i] = parts[i].left(5 if parts.size() == 2 else 3)
			title = "+".join(parts)
		labels[car.id] = title
	return distinct_names(labels)


## Disambiguate after each display's shortening. Someone may have typed the
## exact label we just generated, e.g. "#1 Pip" alongside two players named Pip.
static func distinct_names(labels: Dictionary) -> Dictionary:
	var result := labels.duplicate()
	var used := {}
	var repeated := {}
	for title in labels.values():
		if used.has(title):
			repeated[title] = true
		used[title] = true
	if not repeated.is_empty():
		for id in labels:
			if repeated.has(labels[id]) or labels[id].begins_with("#"):
				result[id] = "#%d %s" % [id, labels[id]]
	return result


static func masked(axes: Vector2, mask: int) -> Vector2:
	var x := axes.x if mask & (LEFT if axes.x < 0 else RIGHT) else 0.0
	var y := axes.y if mask & (BRAKE if axes.y < 0 else GAS) else 0.0
	return Vector2(clampf(x, -1, 1), clampf(y, -1, 1))


static func partner_axes(mask: int, held: int, combined: Vector2, previous: Vector2) -> Vector2:
	var partner := held & ~mask
	var axes := masked(combined, partner)
	# The server reports which buttons are held even when opposing inputs
	# cancel. Keep the last visible analog value until the conflict resolves.
	if held & (LEFT | RIGHT) == (LEFT | RIGHT):
		match partner & (LEFT | RIGHT):
			LEFT:
				axes.x = previous.x if previous.x < 0 else -1.0
			RIGHT:
				axes.x = previous.x if previous.x > 0 else 1.0
	if partner & GAS and mask & BRAKE and held & BRAKE:
		axes.y = previous.y if previous.y > 0 else 1.0
	return axes


static func merge(own: Vector2, others: Vector2) -> Vector2:
	var steer := 0.0 if own.x * others.x < 0 else own.x + others.x
	var brake := minf(own.y, others.y)
	return Vector2(steer, brake if brake < 0 else maxf(own.y, others.y))
