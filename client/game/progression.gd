extends RefCounted
## A local race log needs one counter per current challenge and three small
## values per car. No identity, server clock, timers or network are needed.
const Data := preload("res://client/game/catalog.gd")
const MAX_BONUS := 999999999
const LEVEL_XP := 500
const MASTERY := [3, 3000, 1] # Finishes, drift points and clean finishes.
const MASTERY_XP := 150
const DAILY := [
	["drift", 1400, "Drift points"],
	["laps", 2, "Laps completed"],
	["air", 1200, "Airtime in ms"],
	["clean", 1, "Clean finish"],
	["drift", 2300, "Drift points"],
	["finishes", 2, "Finishes"],
	["air", 2100, "Airtime in ms"],
	["laps", 3, "Laps completed"],
]
const WEEKLY := [
	["finishes", 7, "Finishes"],
	["clean", 3, "Clean finishes"],
	["drift", 12000, "Drift points"],
	["laps", 12, "Laps completed"],
	["air", 9000, "Airtime in ms"],
]
const BONUS := [100, 350]
var _bonus := 0
var _cars := {}
var _periods := [-1, -1]
var _counts := [0, 0]


static func utc_day() -> int:
	return floori(Time.get_unix_time_from_system() / 86400.)


static func _period(day: int, weekly: int) -> int:
	# Unix day zero was a Thursday. Monday changes both counters.
	return floori((day + 3) / 7.) if weekly else day


static func _target(index: int, period: int) -> Array:
	var tasks: Array = WEEKLY if index else DAILY
	return tasks[posmod(period, tasks.size())]


func task(index: int, day := utc_day()) -> Dictionary:
	var current := _period(day, index)
	var spec := _target(index, current)
	var count: int = _counts[index] if _periods[index] == current else 0
	return {"goal": spec[2], "target": spec[1], "progress": count, "bonus": BONUS[index]}


func mastery(model: String) -> Array:
	var row: Array = _cars.get(model, [0, 0, 0])
	return row.duplicate()


func mastered(model: String) -> bool:
	return _cars.get(model) == MASTERY


func completed() -> int:
	return _cars.values().count(MASTERY)


func xp(totals: Dictionary) -> int:
	# Base XP is derived from lifetime finishes so existing drivers keep
	# their progress even if the 40-entry recent history has rolled over.
	return (100 * totals.finishes + 50 * totals.clean + 75 * totals.wins
		+ 25 * totals.podiums + MASTERY_XP * completed() + _bonus)


func finish(model: String, result: Dictionary, laps: int, day := utc_day()) -> void:
	if model not in Data.cars or result.get("finish_ms", 0) <= 0:
		return
	var gains := {"finishes": 1, "laps": laps, "drift": maxi(0, result.get("drift", 0)),
		"air": maxi(0, result.get("airtime_ms", 0)), "clean": int(result.get("recoveries", 0) == 0)}
	var row := mastery(model)
	var fields := ["finishes", "drift", "clean"]
	for slot in fields.size():
		row[slot] = mini(MASTERY[slot], row[slot] + gains[fields[slot]])
	_cars[model] = row
	for index in 2:
		var current := _period(day, index)
		if current < _periods[index]:
			continue # Rewinding the device clock cannot award the same bonus twice.
		if _periods[index] != current:
			_periods[index] = current
			_counts[index] = 0
		var spec := _target(index, current)
		if _counts[index] < spec[1]:
			_counts[index] = mini(spec[1], _counts[index] + gains[spec[0]])
			if _counts[index] == spec[1]:
				_bonus = mini(MAX_BONUS, _bonus + BONUS[index])


func snapshot() -> Dictionary:
	return {"bonus": _bonus, "cars": _cars.duplicate(true),
		"periods": _periods.duplicate(), "counts": _counts.duplicate()}


func read(raw: Variant) -> bool:
	# JSON converts integers to floats. Validate the whole object first,
	# then copy only whitelisted fields into this instance.
	if raw is not Dictionary or raw.size() != 4 or not _integer(raw.get("bonus"), 0, MAX_BONUS):
		return false
	if raw.get("cars") is not Dictionary or raw.cars.size() > Data.cars.size():
		return false
	for field in ["periods", "counts"]:
		if raw.get(field) is not Array or raw[field].size() != 2:
			return false
	for index in 2:
		if not _integer(raw.periods[index], -1, 3652059):
			return false
		var period := int(raw.periods[index])
		var limit := int(_target(index, period)[1]) if period >= 0 else 0
		if not _integer(raw.counts[index], 0, limit):
			return false
	var safe := {}
	for model in raw.cars:
		if model not in Data.cars:
			return false
		var row: Variant = raw.cars[model]
		if row is not Array or row.size() != MASTERY.size():
			return false
		for slot in MASTERY.size():
			if not _integer(row[slot], 0, MASTERY[slot]):
				return false
		safe[model] = [int(row[0]), int(row[1]), int(row[2])]
	_bonus = int(raw.bonus)
	_cars = safe
	for index in 2:
		_periods[index] = int(raw.periods[index])
		_counts[index] = int(raw.counts[index])
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and int(value) == value
