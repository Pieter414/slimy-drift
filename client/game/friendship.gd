extends RefCounted
## The room recap is transient. Only a driver's own shared-car results
## can reach the separate local Crew Book. Never include invite codes.
const Crew := preload("res://client/game/crew.gd")
const Claims := preload("res://client/game/claims.gd")
const CrewBook := preload("res://client/game/crew_book.gd")
const FIELDS := [
	["Most wins", "wins", "wins"], ["Bumper buddies", "contacts", "hits"],
	["Top average", "speed", "km/h"], ["Most airborne", "airtime_ms", "s"],
	["Horn section", "honks", "honks"], ["Wrecking crew", "victims", "KOs"]
]
var _entries := {}
var _races := 0
var _damage := 0
var _contacts := 0
var _starts := 0
var _knockouts := 0
var _shared := 0
var _champions := 0
var current := {}


func clear() -> void:
	_entries.clear()
	_races = 0
	_damage = 0
	_contacts = 0
	_starts = 0
	_knockouts = 0
	_shared = 0
	_champions = 0
	current = {}


func add(cars: Array, roster: Dictionary, location: String) -> void:
	if cars.is_empty():
		return
	_races += 1
	var names := Crew.display_names(roster.values(), true)
	_starts += cars.size()
	for car in cars:
		var driver: Dictionary = roster[car.id]
		var pair: bool = driver.get("member_names", []).size() > 1
		var key := "%d/%s" % [car.id, driver.name]
		if key not in _entries:
			if _entries.size() >= 64:
				_entries.erase(_entries.keys()[0])
			_entries[key] = {"name": names[car.id], "races": 0, "wins": 0, "contacts": 0, "speed": 0.0,
				"airtime_ms": 0, "honks": 0, "victims": 0, "distance_m": 0, "race_ms": 0, "clean": 0,
				"finishes": 0, "podiums": 0, "pair": pair}
		var entry: Dictionary = _entries[key]
		entry.races += 1
		entry.name = names[car.id]
		entry.pair = pair
		for field in ["contacts", "airtime_ms", "honks", "victims"]:
			entry[field] += int(car.get(field, 0))
		# Some replays store a finish time and distance without race ticks.
		# Never count the distance of a run whose duration is unknown.
		var elapsed := int(car.get("race_ms", 0))
		if elapsed <= 0:
			elapsed = car.finish_ms
		if elapsed > 0 and car.has("distance_m"):
			entry.distance_m += int(car.distance_m)
			entry.race_ms += elapsed
			entry.speed = entry.distance_m * 3600.0 / entry.race_ms
		if car.finish_ms > 0:
			entry.finishes += 1
			entry.clean += int(car.get("hits", 0) == 0 and car.get("recoveries", 0) == 0)
			entry.podiums += int(car.place <= 3 and cars.size() > 1)
			entry.wins += int(car.place == 1 and cars.size() > 1)
		if pair:
			_shared += 1
			_champions += int(car.finish_ms > 0)
		_damage += Claims.bill(car)
		_contacts += int(car.get("contacts", 0))
		_knockouts += int(car.get("victims", 0))
	var awards := []
	for field in FIELDS:
		var winner := ""
		var best := 0.0
		for row in _entries.values():
			if row[field[1]] > best:
				winner = row.name
				best = float(row[field[1]])
		var amount := "%d %s" % [int(best), field[2]]
		if field[1] == "airtime_ms":
			amount = "%.1f s" % (best * .001)
		elif field[1] == "speed":
			amount = "%.1f km/h" % best
		elif int(best) == 1:
			amount = "1 " + str(field[2]).trim_suffix("s")
		awards.append([field[0], winner if winner else "No takers", amount if winner else "—"])
	var best_pair := ""
	var best_rating := -1
	for entry in _entries.values():
		if entry.pair and CrewBook.rating(entry) > best_rating:
			best_pair = entry.name
			best_rating = CrewBook.rating(entry)
	var trust := 100 - roundi((4.0 * _contacts + 15.0 * _knockouts) / _starts)
	current = {"awards": awards, "friendship": clampi(trust, 0, 100), "damage": _damage, "races": _races,
		"location": location, "crew": best_pair, "rating": best_rating, "shared": _shared, "finished": _champions}


static func money(value: int) -> String:
	var price := str(value)
	var left := price.length() - 3
	while left > 0:
		price = price.insert(left, ".")
		left -= 3
	return "Rp " + price
