extends RefCounted
## Race Director choices. The clock, point balance and pending warning come
## from the simulation. Reconnecting and spectating reuse the same timeline.
const Rules := preload("res://client/game/rules.gd")
const IDS := ["storm", "herd", "fridge", "float", "traffic", "bridge", "night", "quake"]
const NAMES := ["Thunderstorm", "Dino herd", "Fridge fall", "Low gravity", "Traffic jam", "Bridge out", "Blackout", "Earthquake"]
const COST := [25, 35, 20, 30, 30, 40, 20, 55]
const SECONDS := [15, 10, 8, 12, 10, 10, 12, 30]
const AVOID := ["Ease off before turning", "Wait for a gap", "Avoid the red targets", "Lift before takeoff", "Look for an open lane", "Brake or take the shoulder", "Follow the glowing rings", "Keep clear of the edge"]
const EXTRA := [Rules.WEATHER, 0, 0, Rules.GRAVITY, 0, Rules.BREAKAWAY, Rules.NIGHT, Rules.EARTHQUAKE]
const WARNING := 240
const REST := 600
const GREEN := 540
const MAX_POINTS := 100


static func active(frame: Dictionary) -> String:
	var item: Dictionary = frame.get("director", {})
	var tick := int(frame.get("tick", 0))
	if tick >= item.get("start", 0) and tick < item.get("end", 0):
		return item.get("hazard", "")
	return ""


static func effects(frame: Dictionary, mods: int) -> int:
	if not (mods & Rules.DIRECTOR):
		return mods
	var index := IDS.find(active(frame))
	return mods | EXTRA[index] if index >= 0 else mods


static func start() -> Dictionary:
	return {"id": 0, "points": 50, "hazard": "", "start": 0, "end": 0, "ready": GREEN + 300}


static func valid(data: Variant, tick: int) -> bool:
	if data is not Dictionary:
		return false
	if data.is_empty():
		return true
	for key in ["id", "points", "start", "end", "ready"]:
		var v: Variant = data.get(key)
		var limit := 20 if key == "id" else (MAX_POINTS if key == "points" else tick + 3600)
		if (v is not int and v is not float) or not is_finite(v) or v < 0 or v > limit or v != int(v):
			return false
		data[key] = int(v)
	if data.get("hazard") == "":
		return data.start == 0 and data.end == 0
	var idx := IDS.find(data.get("hazard"))
	return (idx >= 0 and data.start >= GREEN and data.start <= tick + WARNING
		and data.end == data.start + SECONDS[idx] * 60 and data.end > tick and data.ready == data.end + REST)


static func auto_call(frame: Dictionary) -> void:
	var state: Dictionary = frame.director
	var tick := int(frame.tick)
	var elapsed := tick - GREEN
	if elapsed <= 0:
		return
	if elapsed % 60 == 0:
		state.points = mini(MAX_POINTS, state.points + 1)
	if tick >= state.end:
		state.hazard = ""
		state.start = 0
		state.end = 0
	if state.id or tick < state.ready + 180:
		return
	var idx := int(state.get("_next", 0))
	if state.points >= COST[idx]:
		state.points -= COST[idx]
		state.hazard = IDS[idx]
		state.start = tick + WARNING
		state.end = state.start + SECONDS[idx] * 60
		state.ready = state.end + REST
		state._next = (idx + 5) % IDS.size()


static func physics(frame: Dictionary, mods: int, tick: int) -> int:
	var state: Dictionary = frame.get("director", {})
	if state.is_empty() or tick < state.start or tick >= state.end:
		return mods
	match state.hazard:
		"storm": return mods | Rules.STORM_FORCE
		"quake": return mods | Rules.QUAKE_FORCE
		"bridge": return mods | Rules.BRIDGE_FORCE
		"herd": return mods | Rules.HERD_FORCE
		"traffic": return mods | Rules.TRAFFIC_FORCE
		"fridge": return mods | Rules.FRIDGE_FORCE
		"night": return mods | Rules.NIGHT
		"float": return mods | Rules.GRAVITY
	return mods


static func warning(frame: Dictionary) -> String:
	var state: Dictionary = frame.get("director", {})
	var i := IDS.find(state.get("hazard", ""))
	if i < 0:
		return ""
	var seconds := ceili((state.start - frame.tick) / 60.0)
	if seconds > 0:
		return "%s in %d  ·  %s" % [NAMES[i], seconds, AVOID[i]]
	if frame.tick < state.end:
		return "%s   %ds" % [NAMES[i], ceili((state.end - frame.tick) / 60.0)]
	return ""
