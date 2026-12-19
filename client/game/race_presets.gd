extends RefCounted
## A preset describes a race, never a room, a driver or a seat. The same
## allowlist and validation apply to local saves, backups and share codes.
const Social := preload("res://client/network/social.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Plan := preload("res://client/game/cup_plan.gd")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const LIMIT := 24
const NAME_LIMIT := 24
const CODE_LIMIT := 1536
const OPTIONAL := ["playlist", "knockout", "start_rules"]
const PREFIX := "SR1."
const LEVELS := ["Chill", "Quick", "Wild"]
const STARTERS := [
	{
		"id": "sunday", "name": "Sunday Drive", "difficulty": "Easy",
		"tip": "Learn the rings with three chill rivals. Scratches are cosmetic.",
		"track": "tide", "bots": 3, "level": 0,
	},
	{
		"id": "midnight", "name": "Midnight Run", "difficulty": "Medium",
		"tip": "Read each bend in your headlights and beat five quick rivals down the mountain.",
		"track": "fuji", "mods": Rules.NIGHT, "bots": 5,
	},
	{
		"id": "tokyo", "name": "Tokyo Drift", "difficulty": "Hard",
		"tip": "Black ice under the blossoms. Start turning early to hold the hairpins.",
		"track": "sakura", "mods": Rules.ICE | Rules.NIGHT, "bots": 5, "level": 2,
	},
	{
		"id": "jakarta", "name": "Jakarta Rush Hour", "difficulty": "Hard",
		"tip": "Drive an angkot through the flood. Pick up at rings 1 and 5, drop off at 3 and 7.",
		"track": "banjir", "event": "kiri", "mods": Rules.FLOOD, "bots": 9,
	},
	{
		"id": "friendship", "name": "Friendship Destroyer", "difficulty": "Chaos",
		"tip": "Bump your friends clear of the road. Save your horn for the biggest car.",
		"track": "junction", "mods": Rules.BUMPER | Rules.EXPLOSIVE_HORN | Rules.GROWING, "bots": 7,
	},
	{
		"id": "final", "name": "Final Destination", "difficulty": "Extreme",
		"tip": "Cross collapsing sections before they drop. Last place gets cut every 30 seconds.",
		"track": "bolivia", "mods": Rules.DEATH | Rules.SHRINKING | Rules.BREAKAWAY,
		"bots": 6, "level": 2, "laps": 3, "adaptive": false,
	},
	{
		"id": "gravity", "name": "Zero Gravity", "difficulty": "Medium",
		"tip": "Tiny cars, huge airtime. Line up before the jump or bounce right off the station.",
		"track": "orbit", "mods": Rules.GRAVITY | Rules.BOUNCY | Rules.TINY, "bots": 4,
	},
	{
		"id": "survival", "name": "Survival of the Fittest", "difficulty": "Extreme",
		"tip": "Protect your tires and refuel. Damage follows you through all three rounds.",
		"track": "kelok", "event": "journey", "mods": Rules.HARDCORE | Rules.FUEL,
		"bots": 5, "level": 2, "schedule": ["kelok", "dragon", "volcano"], "adaptive": false,
	},
	{
		"id": "couples", "name": "Couples Therapy", "difficulty": "Chaos",
		"tip": "Share one car online. Call out the weather and swap controls every 15 seconds.",
		"track": "bali", "mode": "pairs", "mods": Rules.WEATHER | Rules.TRUST, "bots": 3,
	},
	{
		"id": "cinema", "name": "Absolute Cinema", "difficulty": "Insane",
		"tip": "Get a random ride, dodge quakes and blast rivals. Online spectators can call hazards.",
		"track": "shibuya", "mods": Rules.GARAGE | Rules.EARTHQUAKE | Rules.EXPLOSIVE_HORN | Rules.DIRECTOR,
		"bots": 9, "level": 2,
	},
]


static func starters() -> Array:
	var result := []
	for entry in STARTERS:
		var data := {"mode": "classic", "event": "", "mods": 0, "swap": false, "adaptive": true,
			"level": 1, "laps": 1, "rounds": 1, "schedule": []}
		data.merge(entry, true)
		data.rounds = maxi(1, data.schedule.size())
		result.append({"name": entry.name, "id": entry.id, "difficulty": entry.difficulty,
			"tip": entry.tip, "options": Social.sanitize(data).duplicate(true)})
	return result


static func valid_name(value: Variant) -> bool:
	if value is not String or value.is_empty() or value.length() > NAME_LIMIT or value != value.strip_edges():
		return false
	for i in value.length():
		var point: int = value.unicode_at(i)
		if point < 32 or (point >= 127 and point <= 160) or (point >= 0x2000 and point <= 0x200f) \
				or (point >= 0x2028 and point <= 0x202f) or (point >= 0x2060 and point <= 0x206f) \
				or point in [0xad, 0x61c, 0x1680, 0x205f, 0x3000, 0xfeff]:
			return false
	return true


static func checked(source: Variant) -> Dictionary:
	if source is not Dictionary or source.size() > Social.FIELDS.size() + OPTIONAL.size():
		return {}
	for key in source:
		if key not in Social.FIELDS and key not in OPTIONAL:
			return {}
	if source.get("track") is not String or source.track.length() > Data.Blueprint.MAX_CODE:
		return {}
	var data := Social.sanitize(source)
	if data.is_empty() or data.laps < Rules.minimum_laps(data):
		return {}
	return data.duplicate(true)


static func _item(value: Variant) -> Dictionary:
	if value is not Dictionary or value.size() != 2 or not valid_name(value.get("name")):
		return {}
	var options := checked(value.get("options"))
	return {} if options.is_empty() else {"name": value.name, "options": options}


static func key(title: String) -> String:
	return "mine/" + title.to_lower()


static func sanitize(raw: Variant) -> Dictionary:
	if raw is not Dictionary or raw.size() != 2 or raw.get("items") is not Array or raw.get("stars") is not Array:
		return {}
	if raw.items.size() > LIMIT or raw.stars.size() > STARTERS.size() + LIMIT:
		return {}
	var ids := {}
	for row in STARTERS:
		ids[row.id] = true
	var items := []
	for value in raw.items:
		var item := _item(value)
		if item.is_empty() or ids.has(key(item.name)):
			return {}
		ids[key(item.name)] = true
		items.append(item)
	var stars := []
	for id in raw.stars:
		if id is not String or not ids.has(id) or id in stars:
			return {}
		stars.append(id)
	return {} if items.is_empty() and stars.is_empty() else {"items": items, "stars": stars}


static func index_of(library: Dictionary, title: String) -> int:
	for i in library.get("items", []).size():
		if key(library.items[i].name) == key(title):
			return i
	return -1


static func put(library: Dictionary, title: String, options: Dictionary, replace := false) -> bool:
	var item := _item({"name": title, "options": options})
	if item.is_empty():
		return false
	var index := index_of(library, title)
	if index >= 0:
		if not replace:
			return false
		library.items[index] = item
	else:
		if library.get("items", []).size() >= LIMIT:
			return false
		library.merge({"items": [], "stars": []})
		library.items.push_front(item)
	return true


static func rename(library: Dictionary, old: String, title: String) -> bool:
	var index := index_of(library, old)
	if index < 0 or not valid_name(title) or index_of(library, title) not in [-1, index]:
		return false
	library.items[index].name = title
	var star: int = library.stars.find(key(old))
	if star >= 0:
		library.stars[star] = key(title)
	return true


static func remove(library: Dictionary, title: String) -> void:
	var index := index_of(library, title)
	if index >= 0:
		library.items.remove_at(index)
		library.stars.erase(key(title))
		_compact(library)


static func toggle_star(library: Dictionary, id: String) -> void:
	library.merge({"items": [], "stars": []})
	if id in library.stars:
		library.stars.erase(id)
	else:
		library.stars.append(id)
	_compact(library)


static func _compact(library: Dictionary) -> void:
	if library.items.is_empty() and library.stars.is_empty():
		library.clear()


## A checksum catches damaged copies. The decoded JSON is untrusted data
## and is checked independently, even when the checksum matches.
static func export_code(title: String, options: Dictionary) -> String:
	var item := _item({"name": title, "options": options})
	if item.is_empty():
		return ""
	var body := Marshalls.utf8_to_base64(JSON.stringify(item)).replace("+", "-").replace("/", "_").rstrip("=")
	var text := PREFIX + body + "." + body.sha256_text().left(8)
	return text if text.length() <= CODE_LIMIT else ""


static func import_code(text: String) -> Dictionary:
	if text.length() > CODE_LIMIT:
		return {}
	var code := text.strip_edges()
	if not code.begins_with(PREFIX):
		return {}
	var parts := code.trim_prefix(PREFIX).split(".", true, 2)
	if parts.size() != 2 or parts[0].is_empty() or parts[0].sha256_text().left(8) != parts[1]:
		return {}
	if parts[0].length() % 4 == 1:
		return {}
	for ch in parts[0]:
		if ch not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_":
			return {}
	var body := parts[0].replace("-", "+").replace("_", "/")
	body += "=".repeat((4 - body.length() % 4) % 4)
	var raw := Marshalls.base64_to_raw(body)
	var payload := raw.get_string_from_utf8()
	if payload.to_utf8_buffer() != raw:
		return {}
	var json := JSON.new()
	return _item(json.data) if json.parse(payload) == OK else {}
