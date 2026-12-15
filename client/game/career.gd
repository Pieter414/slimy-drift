extends RefCounted
## Local, cosmetic-only progression. Store personal results, never the room
## roster, account information, invite code or reconnection token.
const Data := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const Progression := preload("res://client/game/progression.gd")
const HISTORY_LIMIT := 40
const MASTERY_TITLE := "Car mastery"
const COUNTERS := [
	"races", "finishes", "contests", "wins", "podiums", "online", "laps", "clean",
	"hits", "contacts", "drift", "recoveries", "honks", "airtime_ms", "drift_ms",
	"comeback", "time_ms", "tracks", "models"
]
const REWARDS := [
	{"title": "On the board", "goal": "Finish a race", "key": "finishes", "target": 1,
		"slot": "hat", "item": 2},
	{"title": "Keep it tidy", "goal": "Finish without recovering", "key": "clean", "target": 1,
		"slot": "decal", "item": 3},
	{"title": "Love at first slide", "goal": "Earn 1,000 drift points", "key": "drift", "target": 1000,
		"slot": "face", "item": 3},
	{"title": "The kitchen sink", "goal": "Finish in 3 different cars", "key": "models", "target": 3,
		"slot": "hat", "item": 5},
	{"title": "Bump test", "goal": "Ram rivals 5 times", "key": "hits", "target": 5,
		"slot": "hat", "item": 4},
	{"title": "Good company", "goal": "Finish an online race", "key": "online", "target": 1,
		"slot": "glasses", "item": 3},
	{"title": "One small leap", "goal": "Spend 10 seconds in the air", "key": "airtime_ms", "target": 10000,
		"slot": "hat", "item": 6},
	{"title": "Victory lap", "goal": "Win against a rival", "key": "wins", "target": 1,
		"slot": "hat", "item": 7},
	{"title": "Rubber stamp", "goal": "Complete 10 laps", "key": "laps", "target": 10,
		"slot": "skid", "item": 7},
	{"title": "Sundae driver", "goal": "Finish on 5 circuits", "key": "tracks", "target": 5,
		"slot": "smoke", "item": 7},
	{"title": "Slide show", "goal": "Earn 25,000 drift points", "key": "drift", "target": 25000,
		"slot": "livery", "item": 6},
	{"title": "Gold standard", "goal": "Win 5 races against rivals", "key": "wins", "target": 5,
		"slot": "livery", "item": 7},
	{"title": "Back roads", "goal": "Finish on 2 circuits", "key": "tracks", "target": 2,
		"slot": "kit", "item": 2},
	{"title": "Night shift", "goal": "Reach level 8", "key": "level", "target": 8,
		"slot": "kit", "item": 3},
	{"title": "Take flight", "goal": "Finish 3 races", "key": "finishes", "target": 3,
		"slot": "wing", "item": 2},
	{"title": "Two stories", "goal": "Finish 5 races cleanly", "key": "clean", "target": 5,
		"slot": "wing", "item": 3},
	{"title": "Solar flare", "goal": "Reach level 3", "key": "level", "target": 3,
		"slot": "rim", "item": 2},
]

var progress := Progression.new()
var totals := {}
var history: Array[Dictionary] = []
var _models := {}
var _tracks := {}


func _init() -> void:
	for key in COUNTERS:
		totals[key] = 0


func xp() -> int:
	return progress.xp(totals)


func level() -> int:
	return 1 + floori(float(xp()) / Progression.LEVEL_XP)


func count(reward: Dictionary) -> int:
	return level() if reward.key == "level" else totals[reward.key]


func earned(reward: Dictionary) -> bool:
	return count(reward) >= reward.target


func requirement(slot: String, index: int, model := "") -> Dictionary:
	if slot == "rim" and index == 3 and not progress.mastered(model):
		return {"slot": slot, "goal": "Master this car"}
	for reward in REWARDS:
		if reward.slot == slot and reward.item == index and not earned(reward):
			return reward
	return {}


## Discard locked slots in a local save. Guests can display their own rewards
## even if the local driver has never unlocked them.
func wearable(style: int, model := "") -> int:
	var allowed := 0
	for slot: String in Style.FIELDS:
		var choice := Style.read(style, slot)
		if choice != 0 and requirement(slot, choice, model).is_empty():
			allowed = Style.replace(allowed, slot, choice)
	return allowed


func record(
	circuit: String, laps: int, driver: Dictionary, player: Dictionary, grid: int,
	online: bool, mode := ""
) -> PackedStringArray:
	var unlocked := PackedStringArray()
	if circuit not in Data.tracks or player.get("car") not in Data.cars or not driver.get("finish_ms"):
		return unlocked
	var pending := REWARDS.filter(func(r): return not earned(r))
	var entry := {
		"track": circuit, "car": player.car, "laps": laps, "grid": grid, "online": online,
		"mode": mode.left(30), "date": Time.get_date_string_from_system(),
		"place": int(driver.place), "time_ms": int(driver.finish_ms),
		"drift": int(driver.drift), "hits": int(driver.hits), "recoveries": int(driver.recoveries),
	}
	history.push_front(entry)
	if history.size() > HISTORY_LIMIT:
		history.pop_back()
	totals.races += 1
	for field in ["drift", "hits", "contacts", "recoveries", "honks", "airtime_ms"]:
		totals[field] += int(driver.get(field, 0))
	totals.drift_ms = maxi(totals.drift_ms, driver.get("drift_ms", 0))
	# A Sudden Death survivor earns a win even if they never reach the
	# finish line. Only completed circuits count towards lap milestones.
	var crossed: bool = driver.finish_ms > 0 and driver.get("progress", laps) >= laps and driver.get("checkpoint", 0) == 0
	var completed := laps if crossed else clampi(int(driver.get("lap", 1)) - 1, 0, laps)
	totals.laps += completed
	if driver.finish_ms > 0:
		var was_mastered := progress.mastered(player.car)
		progress.finish(player.car, driver, completed)
		if not was_mastered and progress.mastered(player.car):
			unlocked.append(MASTERY_TITLE)
		_models[player.car] = true
		_tracks[circuit] = true
		totals.tracks = _tracks.size()
		totals.models = _models.size()
		totals.finishes += 1
		totals.time_ms += int(driver.finish_ms)
		totals.online += int(online)
		totals.clean += int(driver.recoveries == 0)
		if grid > 1:
			totals.contests += 1
			totals.wins += int(driver.place == 1)
			totals.podiums += int(driver.place <= 3)
			totals.comeback = maxi(totals.comeback, driver.get("comeback", 0))
	for reward in pending:
		if earned(reward):
			unlocked.append(reward.title)
	return unlocked


func save_to(config: ConfigFile) -> void:
	config.set_value("career", "progress", progress.snapshot())
	config.set_value("career", "totals", totals)
	config.set_value("career", "history", history)
	config.set_value("career", "models", _models.keys())
	config.set_value("career", "tracks", _tracks.keys())


func load_from(config: ConfigFile) -> void:
	progress = Progression.new()
	progress.read(config.get_value("career", "progress", {}))
	var counters: Variant = config.get_value("career", "totals", {})
	for field in COUNTERS:
		var value: Variant = counters.get(field, 0) if counters is Dictionary else 0
		totals[field] = maxi(value, 0) if value is int else 0
	_models = _known(config.get_value("career", "models", []), Data.cars)
	_tracks = _known(config.get_value("career", "tracks", []), Data.tracks)
	totals.tracks = _tracks.size()
	totals.models = _models.size()
	history.clear()
	var entries: Variant = config.get_value("career", "history", [])
	if entries is Array:
		for value: Variant in entries.slice(0, HISTORY_LIMIT):
			if value is Dictionary and _entry_valid(value):
				history.append(value)


func _known(saved: Variant, catalog: Dictionary) -> Dictionary:
	var seen := {}
	if saved is Array:
		for key in catalog:
			if key in saved:
				seen[key] = true
	return seen


func _entry_valid(entry: Dictionary) -> bool:
	if entry.get("track") not in Data.tracks or entry.get("car") not in Data.cars:
		return false
	for field in ["laps", "grid", "place", "time_ms", "drift", "hits", "recoveries"]:
		if entry.get(field) is not int:
			return false
	return (
		entry.get("date") is String and entry.get("mode") is String and entry.get("online") is bool
		and entry.place >= 1 and entry.place <= entry.grid and entry.grid <= 10
		and entry.laps >= 1 and entry.laps <= 5
	)
