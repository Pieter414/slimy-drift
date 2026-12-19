extends RefCounted
## Mirrors server/tournament.go. A wildcard can still win an individual
## race but can never take a place in a duel from a qualifying driver.
const Events := preload("res://client/driving/events.gd")
const Crew := preload("res://client/game/crew.gd")
const StartRules := preload("res://client/game/start_rules.gd")


static func available(event: String, mode: String, shared_screen: bool, knockout: bool) -> bool:
	if knockout and (mode != "classic" or event in ["teams", "journey"]):
		return false
	match event:
		"seek": return not shared_screen
		"relay": return mode in ["pairs", "trios"]
		"double": return mode == "pairs"
	return event in Events.IDS


static func valid_saved(plan: Variant, rounds: int) -> bool:
	if plan is not Dictionary or plan.size() != 2 or plan.get("knockout") is not bool:
		return false
	var ids: Variant = plan.get("playlist")
	if ids is not Array or ids.size() != rounds:
		return false
	for id in ids:
		if id is not String or id not in Events.IDS or (id == "journey" and ids.count(id) != rounds):
			return false
		if plan.knockout and not available(id, "classic", false, true):
			return false
	return true


static func normalize(options: Dictionary) -> void:
	if options.get("playlist", []).size() != options.rounds:
		options.erase("playlist")
	if options.rounds <= 1 or options.get("event", "") in ["teams", "journey"]:
		options.erase("knockout")
	if options.has("start_rules"):
		StartRules.copy_into(options, options.start_rules)


## The grid may change between rounds. A completed event no longer blocks
## adding a local player, changing the crew count or dropping a rival.
static func includes_event(options: Dictionary, id: String, first_round := 1) -> bool:
	return (options.get("event", "") == id
		or (options.has("playlist") and options.playlist.find(id, maxi(0, first_round - 1)) >= 0))


static func needs_rival(options: Dictionary, first_round := 1) -> String:
	if options.get("knockout", false):
		return "Knockout"
	var legs: Array = options.get("playlist", [])
	for i in range(maxi(0, first_round - 1), legs.size()):
		if Events.needs_rivals(legs[i]):
			return Events.title(legs[i])
	return Events.rival_requirement(options.get("event", ""), options.mods)


static func empty_bracket() -> Dictionary:
	return {"semis": [0, 0, 0, 0], "final": [0, 0], "winner": 0}


static func _win(places: Dictionary, a: int, b: int) -> int:
	if a not in places:
		return b if b in places else 0
	return a if b not in places or places[a] < places[b] else b


static func score(bracket: Dictionary, remaining: int, table: Array, cars: Array) -> void:
	var places := {}
	for car in cars:
		places[car.id] = car.place
	match remaining:
		2:
			var seed := 0
			for row in table:
				if row.id in places:
					bracket.semis[[0, 2, 3, 1][seed]] = row.id
					seed += 1
					if seed == 4:
						break
		1:
			var semis: Array = bracket.semis
			bracket.final = [_win(places, semis[0], semis[1]), _win(places, semis[2], semis[3])]
		0:
			bracket.winner = _win(places, bracket.final[0], bracket.final[1])


static func status(cup: Dictionary) -> String:
	var bracket: Dictionary = cup.get("bracket", {})
	if bracket.is_empty():
		return ""
	var names := {}
	for row in cup.standings:
		names[row.id] = row.name
	names = Crew.distinct_names(names)
	names[0] = "Bye"
	if int(bracket.winner) != 0:
		return "Knockout champion   ·   " + str(names.get(int(bracket.winner), "Winner"))
	if cup.round == cup.rounds and cup.get("played", []).size() == cup.rounds:
		return "No finalist left on the grid"
	var pair: Array = bracket.final
	if pair != [0, 0]:
		return "Final    %s  vs  %s" % [names.get(int(pair[0]), "Bye"), names.get(int(pair[1]), "Bye")]
	var semis: Array = bracket.semis
	if semis != [0, 0, 0, 0]:
		var labels := []
		for id in semis:
			labels.append(str(names.get(int(id), "Bye")).left(12))
		return "Semis    %s vs %s     /     %s vs %s" % labels
	return "Qualifying   ·   Top four advance to the semifinals"
