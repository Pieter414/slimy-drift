extends RefCounted
## The same definitions are compiled into the room server.
const Blueprint := preload("res://client/game/blueprint.gd")
const TwoWay := preload("res://client/game/two_way.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Crossing := preload("res://client/driving/crossing.gd")
const Surface := preload("res://client/driving/surface.gd")
const Tunnels := preload("res://client/world/tunnels.gd")
const HANDLING_REVISION := "rear-lock-1"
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
	"rsr": "Rally special", "bull": "Supercar", "soup": "Drift racer", "brick": "Station wagon",
	"peel": "Three-wheeler", "cart": "Shopping cart", "bus": "School bus", "fork": "Forklift",
	"sundae": "Ice cream van", "chair": "Office chair",
	"civic": "Club hatch", "rotary": "Rotary coupe", "rally": "Boxer rally",
	"evo": "Rally sedan", "bug": "Quad turbo", "firenza": "Mid-engine V8",
	"banso": "Family MPV", "safari": "Trail crawler", "bajaj": "Jakarta bajaj",
	"medic": "Paramedic van", "loo": "Porcelain throne", "fridge": "Double freezer",
	"trans": "City BRT", "metro": "Low-floor bus", "angkot": "Angkot",
	"flint": "Stone Age cart",
	"avanzo": "Weekend MPV", "xania": "Mini MPV", "innoy": "Touring MPV",
	"paje": "Dakar SUV", "fort": "Street SUV", "brio": "Pocket hatch",
	"panther": "Diesel wagon", "oleng": "Cargo truck", "odong": "Toy train",
	"becak": "Cycle rickshaw", "cyber": "Electric pickup", "egg": "Hypercar",
	"rice": "Limousine", "rover": "Expedition 4x4", "fit": "Sport compact",
	"plow": "Tractor", "digger": "Excavator", "carpet": "Flying rug",
	"coffin": "Spooky sleeper", "desk": "Workstation",
}
const ROUTES := {
	"tide": "Harbor bends", "mesa": "Canyon esses", "grove": "Alpine hairpins",
	"neon": "Tokyo expressway", "sakura": "Blossom switchbacks", "paris": "Paris riverbanks",
	"fuji": "Snowbound shrines", "bali": "Temple beaches", "monaco": "Marina hairpins",
	"amalfi": "Cliffside villages", "aurora": "Arctic fishing ports",
	"caldera": "Volcano switchbacks", "swiss": "Alpine passes", "jakarta": "Jakarta traffic",
	"dragon": "Chinese mountains", "kitchen": "Giant tabletop", "port": "Cargo harbor",
	"junction": "Elevated crossroads",
	"himalaya": "Avalanche pass", "shibuya": "Neon crossings", "bath": "Giant bathroom",
	"airport": "Runway traffic", "wall": "Mountain battlements", "build": "Skyscraper cranes",
	"bedroom": "Giant toybox", "orbit": "Space station", "stone": "Mammoth valley",
	"dino": "Prehistoric jungle",
	"puncak": "Misty tea gardens", "banjir": "Flooded boulevards", "kelok": "Stacked bridges",
	"pasar": "Night market", "bromo": "Sea of sand", "mudik": "Holiday traffic",
	"bolivia": "Clifftop ledges", "venice": "Grand canal", "antarctic": "Breaking ice",
	"volcano": "Magma chamber", "grocery": "Giant shopping aisles", "stomach": "Twisting tunnels",
}
static var _custom := {} # Bounded independently of the shipped routes.
static var _paired := {}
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
	if id in tracks:
		return reversed[id] if reverse else tracks[id]
	if not _custom.has(id):
		var plan := Blueprint.new()
		if not plan.read(id):
			return {}
		var pair := plan.build()
		if pair.is_empty():
			return {}
		for course in pair:
			_prepare(course)
		if _custom.size() >= 12:
			_custom.erase(_custom.keys()[0])
		_custom[id] = pair
	return _custom[id][int(reverse)]


## Keep only a few pairs warm for rematches and late joins. Workshop
## submissions shouldn't retain an unbounded number of derived layouts.
static func two_way(id: String, reverse := false) -> Dictionary:
	if not _paired.has(id):
		var original := route(id)
		if original.is_empty():
			return {}
		var pair := TwoWay.pair(original)
		for course in pair:
			_prepare(course)
		if _paired.size() >= 4:
			_paired.erase(_paired.keys()[0])
		_paired[id] = pair
	return _paired[id][int(reverse)]


static func trim_derived() -> void:
	_custom.clear()
	_paired.clear()


## Keep SD8's complete blueprint on the wire and in Tape, but only a bounded
## identifier in ghost paths, replay filenames and record keys.
static func storage_key(id: String) -> String:
	return "ws8_" + id.sha256_text().left(32) if id.begins_with("SD8") else id


static func valid_route(id: Variant) -> bool:
	return id is String and (id in tracks or not route(id).is_empty())


static func preview(id: String) -> Texture2D:
	var course := route(id)
	return load("res://client/world/previews/%s.png" % course.get("theme", id))


static func _load_routes(kind: String, target: Dictionary, reverse: bool) -> void:
	for track in _definitions(kind):
		track.reverse = reverse
		_prepare(track)
		target[track.id] = track


static func _prepare(track: Dictionary) -> void:
	var path := PackedVector2Array()
	var heights := PackedFloat32Array()
	for p in track.points:
		path.append(Vector2(p[0], p[2]))
		heights.append(p[1])
	var distance := 0.0
	var road_accel := PackedFloat32Array()
	var slopes := PackedFloat32Array()
	# Subtract the original double-precision coordinates before rounding
	# the slope. Subtracting two distant Vector2s can lose significant
	# precision on steep, short segments (e.g. Himalayan Divorce in reverse).
	for i in path.size():
		var j := (i + 1) % path.size()
		var a: Array = track.points[i]
		var b: Array = track.points[j]
		var dx: float = b[0] - a[0]
		var dz: float = b[2] - a[2]
		var length := sqrt(dx * dx + dz * dz)
		var slope: float = (b[1] - a[1]) / length
		distance += length
		slopes.append(slope)
		road_accel.append(Drive.grade_acceleration(slope))
	# The raised lip and the invisible guide across the gap are artificial.
	# Keep their real heights for pitch, camera tracking and takeoff.
	for k in track.ramps.size():
		var end := int(track.landings[k]) + (TwoWay.RUN if track.get("two_way", false) else 0)
		for i in range(int(track.ramp_starts[k]), end):
			road_accel[i] = 0.0
	track.path = path
	track.patches = Surface.prepare(track)
	track.incident_spans = Crossing.prepare(track)
	track.tunnels = Tunnels.prepare(track)
	track.heights = heights
	track.slopes = slopes
	track.road_accel = road_accel
	track.distance = distance
	# Tapes store poses and remain compatible with the original v8 layout.
	# Lap times and best ghosts also depend on the handbrake model.
	var layout := [track.points, track.half_width, track.ramp_starts, track.ramps, track.landings,
		track.get("hazards", []), track.get("shortcuts", []), cars]
	var prefix := storage_key(track.id) + "_ice8_"
	track.layout_id = prefix + "%08x" % hash(layout)
	track.record_id = prefix + "%08x" % hash([track.layout_id, HANDLING_REVISION])


static func _definitions(kind: String) -> Array:
	var filename := "res://server/data/%s.json" % kind
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
	if data is Array and data.size() > 0:
		return data
	push_error("Missing game definitions in " + filename)
	return []


static func jump_count(route_info: Dictionary) -> String:
	var count: int = route_info.ramps.size()
	return "1 jump" if count == 1 else "%d jumps" % count


static func format_time(ms: int) -> String:
	if ms < 0:
		return "DNF"
	return "%d:%02d.%03d" % [floori(ms / 60000.0), floori(ms / 1000.0) % 60, ms % 1000]


static func next_key(collection: Dictionary, key: String, direction: int) -> String:
	var keys := collection.keys()
	return keys[posmod(keys.find(key) + direction, keys.size())]
