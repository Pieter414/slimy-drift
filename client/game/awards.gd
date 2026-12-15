extends RefCounted
## Awards are derived only from the final ranked states. No local input or
## predicted contacts, so every viewer sees the same winners.
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const CATEGORIES := [
	["Insurance Nightmare", "contacts", "contact"],
	["Frequent Flyer", "airtime_ms", "in the air"],
	["Professional Victim", "victims", "knockout"],
	["Geographically Challenged", "recoveries", "recovery"],
	["Horn Addict", "honks", "honk"],
	["Drift King", "drift_ms", "in one slide"],
	["Plot Armor", "comeback", "place gained"],
]


static func tally(cars: Array, roster: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if cars.is_empty():
		return result
	var ordered := cars.duplicate()
	ordered.sort_custom(func(a, b): return a.place < b.place)
	var names := Crew.display_names(roster.values())
	for category in CATEGORIES:
		var score := 0
		var driver := 0
		for car in ordered:
			if category[1] == "comeback" and car.finish_ms <= 0:
				continue
			var value := int(car.get(category[1], 0))
			if value > score:
				driver = car.id
				score = value
		if not score:
			continue
		var unit: String = category[2]
		var detail := ""
		if category[1].ends_with("_ms"):
			detail = "%.2f s %s" % [score * 0.001, unit]
		else:
			if score != 1:
				unit = {"recovery": "recoveries", "place gained": "places gained"}.get(unit, unit + "s")
			detail = "%d %s" % [score, unit]
		result.append({"title": category[0], "name": names[driver], "detail": detail})
	var winner: Dictionary = ordered.front()
	if winner.finish_ms <= 0 or ordered.size() == 1:
		return result
	var speed: float = Data.cars[roster[winner.id].car].speed
	var faster := false
	for car in ordered:
		var other: float = Data.cars[roster[car.id].car].speed
		if other < speed:
			return result
		faster = faster or other > speed
	if faster:
		result.append({"title": "Against All Odds", "name": names[winner.id], "detail": "Won in the slowest car"})
	return result
