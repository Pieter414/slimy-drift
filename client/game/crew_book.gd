extends RefCounted
## Local memories for shared cars. The room exposes editable names, so
## group by the sorted names on the seat cards, never a token or room code.
const LIMIT := 24
const COUNTERS := ["races", "finishes", "wins", "clean", "podiums", "airtime_ms", "recoveries", "drift"]
const AWARDS := [
	["In sync", "Finish 5 races", "finishes", 5],
	["No deductible", "Finish 3 without a hit or reset", "clean", 3],
	["Crew chief", "Win 3 races", "wins", 3],
	["Frequent fliers", "Share 30 seconds of air", "airtime_ms", 30000],
]
var rows := []


static func valid(records: Variant) -> bool:
	if records is not Array or records.size() > LIMIT:
		return false
	var seen := {}
	for item in records:
		if item is not Dictionary or item.size() != COUNTERS.size() + 1 or item.get("names") is not Array or item.names.size() not in [2, 3]:
			return false
		var sorted: Array = item.names.duplicate()
		for handle in sorted:
			if handle is not String or handle.strip_edges().is_empty() or handle.length() > 16:
				return false
			for ch in handle:
				if ch.unicode_at(0) < 32 or ch.unicode_at(0) == 127:
					return false
		sorted.sort()
		var key := JSON.stringify(sorted)
		if sorted != item.names or key in seen:
			return false
		seen[key] = true
		for field in COUNTERS:
			var value: Variant = item.get(field)
			if (value is not float and value is not int) or value < 0 or value > 999999999999 or value != int(value):
				return false
		if item.races < 1 or item.finishes > item.races or item.podiums > item.finishes or item.wins > item.podiums or item.clean > item.finishes:
			return false
	return true


func read(records: Variant) -> void:
	if not valid(records):
		return
	rows = records.duplicate(true)
	for entry in rows:
		for key in COUNTERS:
			entry[key] = int(entry[key])


static func rating(entry: Dictionary) -> int:
	# A joke score, based only on in-game performance. A clean podium
	# is still worth 85 even when another crew wins.
	return roundi((50.0 * entry.finishes + 20.0 * entry.clean + 15.0 * entry.podiums + 15.0 * entry.wins) / maxi(1, entry.races))


func record(names: Array, car: Dictionary, grid: int) -> PackedStringArray:
	var sorted := names.duplicate()
	sorted.sort()
	var index := rows.find_custom(func(entry): return entry.names == sorted)
	var entry := {"names": sorted}
	for field in COUNTERS:
		entry[field] = 0
	if index >= 0:
		entry = rows[index].duplicate(true)
	var before := entry.duplicate()
	entry.races += 1
	if car.finish_ms > 0:
		entry.finishes += 1
		entry.clean += int(car.get("hits", 0) == 0 and car.get("recoveries", 0) == 0)
		entry.podiums += int(car.place <= 3 and grid > 1)
		entry.wins += int(car.place == 1 and grid > 1)
	for field in ["airtime_ms", "recoveries", "drift"]:
		entry[field] = mini(999999999999, entry[field] + maxi(0, int(car.get(field, 0))))
	var awarded := PackedStringArray()
	if not valid([entry]):
		return awarded
	if index >= 0:
		rows.remove_at(index)
	rows.push_front(entry)
	if rows.size() > LIMIT:
		rows.pop_back()
	for badge in AWARDS:
		if entry[badge[2]] >= badge[3] and before[badge[2]] < badge[3]:
			awarded.append("Crew  ·  " + badge[0])
	return awarded
