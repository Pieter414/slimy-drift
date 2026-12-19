extends RefCounted
## Slots are indices into the current car roster, never seat or driver IDs.
const Events := preload("res://client/driving/events.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const ORDERS := {
	"": "Humans first",
	"random": "Random each race",
	"humans_last": "Humans last",
	"reverse": "Reverse last finish",
	"custom": "Custom",
}
const RANGES := {
	"limit": [30, 1800],
	"duration": [30, 1800],
	"grace": [5, 120],
	"interval": [5, 120],
	"countdown": [1, 5],
}
const LAP_SECONDS := 360
const DEFAULT_COUNTDOWN := 3
const DEFAULT_INTERVAL := 30
const DEFAULTS := {"limit": 0, "duration": 0, "grace": 0, "interval": DEFAULT_INTERVAL, "countdown": DEFAULT_COUNTDOWN}
const UNSUPPORTED := "This server needs an update to use custom grids and timers."


static func valid(settings: Variant) -> bool:
	if settings is not Dictionary or settings.size() > RANGES.size() + 2:
		return false
	var order: Variant = settings.get("order", "")
	var slots: Variant = settings.get("slots", "")
	if order is not String or order not in ORDERS or slots is not String:
		return false
	if order == "custom":
		if slots.length() < 2 or slots.length() > Crew.MAX_CARS:
			return false
		for i in slots.length():
			if not slots.contains(str(i)):
				return false
	elif not slots.is_empty():
		return false
	for key in settings:
		if key in ["order", "slots"]:
			continue
		var value: Variant = settings[key]
		if key not in RANGES or not (value is int or (value is float and is_finite(value))):
			return false
		if value == 0 or (key == "grace" and value == -1):
			continue
		if value < RANGES[key][0] or value > RANGES[key][1] or value != int(value):
			return false
		if key == "countdown" and int(value) not in [1, DEFAULT_COUNTDOWN, 5]:
			return false
	return true


## Called after validation. Drop defaults and normalize JSON numbers
## so an unchanged setup round-trips through both room and SR1 packets.
static func normalized(settings: Dictionary) -> Dictionary:
	var clean := {}
	for key in settings:
		if settings[key] and settings[key] != DEFAULTS.get(key):
			clean[key] = int(settings[key]) if key in RANGES else settings[key]
	return clean


static func events_for(options: Dictionary) -> Array:
	var events: Array = options.get("playlist", [])
	if events.size() == options.rounds:
		return events
	return [options.get("event", "")]


static func timer_available(key: String, events: Array, mods: int) -> bool:
	match key:
		"limit": return events.any(func(id): return id not in Events.DURATIONS)
		"duration": return events.any(func(id): return id in Events.DURATIONS)
		"grace": return events.any(allows_grace)
		"interval": return bool(mods & Rules.DEATH)
	return true


## A mixed cup can use both clocks. A rule that no longer applies to any
## leg shouldn't keep a hidden timer active or disqualify a time trial.
static func for_setup(options: Dictionary, settings: Dictionary) -> Dictionary:
	var clean := normalized(settings)
	if clean.is_empty():
		return clean
	var events := events_for(options)
	for key in RANGES:
		if clean.has(key) and not timer_available(key, events, options.mods):
			clean.erase(key)
	if options.rounds == 1 and clean.get("order") == "reverse":
		clean.erase("order")
	return clean


static func copy_into(target: Dictionary, settings: Dictionary) -> void:
	var clean := for_setup(target, settings)
	if clean.is_empty():
		target.erase("start_rules")
	else:
		target.start_rules = clean


static func lineup(settings: Dictionary, count: int, humans: int, previous: Array = []) -> Array:
	var grid := range(count)
	match settings.get("order", ""):
		"random":
			grid.shuffle()
		"humans_last":
			grid = grid.slice(humans) + grid.slice(0, humans)
		"reverse":
			if previous.size() == count:
				grid = previous.duplicate()
				grid.reverse()
		"custom":
			grid.clear()
			for digit in settings.slots:
				if int(digit) < count:
					grid.append(int(digit))
			grid.append_array(range(settings.slots.length(), count))
	return grid


static func seconds(settings: Dictionary, event: String, laps: int) -> int:
	var override: int = settings.get("duration" if event in Events.DURATIONS else "limit", 0)
	return override if override else Events.DURATIONS.get(event, laps * LAP_SECONDS)


static func allows_grace(event: String) -> bool:
	return event not in Events.DURATIONS and event not in ["boss", "journey", "convoy", "cops"]


static func setup_clock(frame: Dictionary, settings: Dictionary, event: String) -> void:
	frame.countdown = settings.get("countdown", DEFAULT_COUNTDOWN)
	frame.interval = settings.get("interval", DEFAULT_INTERVAL)
	frame.custom_limit = event not in Events.DURATIONS and settings.has("limit")
	frame.grace = settings.get("grace", 0) if allows_grace(event) else 0


static func show_deadline(frame: Dictionary) -> bool:
	if frame.phase != "racing":
		return false
	if frame.get("custom_limit", false):
		return true
	return frame.get("grace", 0) > 0 and frame.remaining_ms <= frame.grace * 1000 \
		and frame.cars.any(func(s): return s.finish_ms > 0)


static func elimination_left(frame: Dictionary) -> int:
	var interval := int(frame.get("interval", DEFAULT_INTERVAL))
	return interval - maxi(0, int(frame.time_ms)) / 1000 % interval


static func clock(seconds_left: int) -> String:
	return "%d:%02d" % [seconds_left / 60, seconds_left % 60]


static func summary(settings: Dictionary) -> PackedStringArray:
	var labels := PackedStringArray()
	if settings.has("order"):
		labels.append("Custom grid" if settings.order == "custom" else ORDERS[settings.order])
	if settings.has("limit"):
		labels.append("Race " + clock(settings.limit))
	if settings.has("duration"):
		labels.append("Timed events " + clock(settings.duration))
	if settings.has("grace"):
		labels.append("Full clock after first" if settings.grace < 0 else "%ds after first" % settings.grace)
	if settings.has("interval"):
		labels.append("Sudden Death %ds" % settings.interval)
	if settings.has("countdown"):
		labels.append("%ds countdown" % settings.countdown)
	return labels
