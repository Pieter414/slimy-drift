extends RefCounted
## One ephemeral rivalry table per session. Never written to a save or
## reused on another room's grid. Use the original seat name, since
## a second player with the same name changes both display labels.
const Crew := preload("res://client/game/crew.gd")


static func bill(car: Dictionary) -> int:
	return (int(car.get("hits", 0)) * 75200 + int(car.get("recoveries", 0)) * 46500
		+ int(car.get("contacts", 0)) * 4400 + int(car.get("longest_fall", 0)) * 300)


static func compile(cars: Array, roster: Dictionary, history: Dictionary) -> Array[Dictionary]:
	var names := Crew.display_names(roster.values())
	var rows: Array[Dictionary] = []
	for s in cars:
		var key := "%d/%s" % [s.id, roster[s.id].name]
		var record: Dictionary = history.get(key, {})
		var collisions: Variant = s.get("impacts", [])
		var rival := "No rival yet"
		var most := 0
		var opponent := "Nobody"
		var contacts := 0
		for other in cars:
			if other.id == s.id:
				continue
			var rival_key := "%d/%s" % [other.id, roster[other.id].name]
			var hits := int(collisions[other.id]) if collisions.size() > other.id else 0
			if hits > contacts:
				contacts = hits
				opponent = names[other.id]
			record[rival_key] = record.get(rival_key, 0) + hits
			if record[rival_key] > most:
				most = record[rival_key]
				rival = names[other.id]
		# Bound history even when players continuously swap seats.
		while record.size() > 64:
			record.erase(record.keys()[0])
		history[key] = record
		if history.size() > 64:
			history.erase(history.keys()[0])
		var falls := int(s.get("recoveries", 0))
		var rams := int(s.get("hits", 0))
		var air := int(s.get("air_distance", 0))
		var drop := int(s.get("longest_fall", 0))
		var total := bill(s)
		rows.append({
			"id": s.id, "name": names[s.id], "place": int(s.place), "hits": rams,
			"recoveries": falls, "air": air, "drop": drop, "rival": rival, "most": most,
			"opponent": opponent, "contacts": contacts, "cost": total,
			"paint": int(roster[s.id].paint), "time": int(s.finish_ms),
		})
	rows.sort_custom(func(a, b): return a.place < b.place)
	return rows
