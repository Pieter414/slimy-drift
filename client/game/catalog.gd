extends RefCounted
## The same definitions are compiled into the room server.
const Drive := preload("res://client/driving/drive_model.gd")
const PAINTS := [
	Color("2487f3"), Color("ffdc42"), Color("ef4358"), Color("15ce9d"),
	Color("ff8038"), Color("9c65ef"), Color("fff5e2"), Color("ff70af"), Color("b3e640"),
]
const PAINT_NAMES := ["Lagoon", "Lemon", "Cherry", "Mint", "Mango", "Ube", "Milk", "Guava", "Lime"]
const TYPES := {
	"grt": "All-rounder", "sprint": "Hot hatch", "tofu": "Drift coupe",
	"comet": "Roadster", "bison": "Heavyweight", "rocket": "Speedster",
	"papaya": "Longtail", "zed": "Fastback", "pony": "Pony car", "derby": "Stock car",
	"winch": "Tow truck", "pip": "City car", "skiff": "Amphibian", "sting": "Muscle car",
}
const ROUTES := {
	"tide": "Harbor bends", "mesa": "Canyon esses", "grove": "Alpine hairpins",
	"neon": "Tokyo expressway", "sakura": "Blossom switchbacks", "paris": "Paris riverbanks",
	"fuji": "Snowbound shrines", "bali": "Temple beaches", "monaco": "Marina hairpins",
	"amalfi": "Cliffside villages", "aurora": "Arctic fishing ports",
	"caldera": "Volcano switchbacks",
}
static var cars: Dictionary = {}
static var maxima: Dictionary = {}
static var tracks: Dictionary = {}
static var reversed: Dictionary = {}


static func _static_init() -> void:
	for car in _definitions("cars"):
		cars[car.id] = car
		for key in ["speed", "accel", "turn", "grip", "mass"]:
			maxima[key] = maxf(maxima.get(key, 0.0), car[key])
	_load_routes("tracks", tracks, false)
	_load_routes("reverse", reversed, true)


static func route(id: String, reverse := false) -> Dictionary:
	return reversed[id] if reverse else tracks[id]


static func _load_routes(kind: String, target: Dictionary, reverse: bool) -> void:
	for track in _definitions(kind):
		track.reverse = reverse
		var path := PackedVector2Array()
		var heights := PackedFloat32Array()
		for p in track.points:
			path.append(Vector2(p[0], p[2]))
			heights.append(p[1])
		var distance := 0.0
		var road_accel := PackedFloat32Array()
		for i in path.size():
			var j := (i + 1) % path.size()
			var length := path[i].distance_to(path[j])
			distance += length
			road_accel.append(Drive.grade_acceleration((heights[j] - heights[i]) / length))
		# The raised lip and the invisible guide across the gap are artificial.
		# Keep their real heights for pitch, camera tracking and takeoff.
		for k in track.ramps.size():
			for i in range(int(track.ramp_starts[k]), int(track.landings[k])):
				road_accel[i] = 0.0
		track.path = path
		track.heights = heights
		track.road_accel = road_accel
		track.distance = distance
		# Separate records when the rules, course or playable engines change.
		var layout := [track.points, track.half_width, track.ramp_starts, track.ramps, track.landings, cars]
		track.record_id = "%s_ice5_%08x" % [track.id, hash(layout)]
		target[track.id] = track


static func _definitions(kind: String) -> Array:
	var filename := "res://server/data/%s.json" % kind
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
	if data is Array and data.size() > 0:
		return data
	push_error("Missing game definitions in " + filename)
	return []


static func format_time(ms: int) -> String:
	if ms < 0:
		return "DNF"
	return "%d:%02d.%03d" % [floori(ms / 60000.0), floori(ms / 1000.0) % 60, ms % 1000]


static func next_key(collection: Dictionary, key: String, direction: int) -> String:
	var keys := collection.keys()
	return keys[posmod(keys.find(key) + direction, keys.size())]
