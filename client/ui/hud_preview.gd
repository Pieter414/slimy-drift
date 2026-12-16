extends TextureRect
## Use the actual dashboard with a private sample frame. The preview never
## starts the simulation, connects to a room, or claims any driving inputs.
const Dashboard := preload("res://client/ui/race_hud.gd")
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const NAMES := ["Rina", "Boba", "You", "Sari", "Nia", "Frosty"]
const PAINT := [3, 4, 1, 2, 5, 8]
const SAMPLE := "sakura"
var dash := Dashboard.new()
var _time := 0.


func _ready() -> void:
	name = "DashboardPreview"
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	custom_minimum_size.y = 244
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_COVERED
	texture = Data.preview(SAMPLE)
	var track := Data.route(SAMPLE)
	var players: Array[Dictionary] = []
	var cars: Array[Dictionary] = []
	for i in NAMES.size():
		var at: Vector2 = track.path[floori(track.path.size() * (.40 - i * .07))]
		players.append({"id": i + 1, "name": NAMES[i], "car": "grt", "paint": PAINT[i]})
		cars.append({"id": i + 1, "place": i + 1, "x": at.x, "z": at.y, "finish_ms": 0})
	dash.preview = true
	dash.online = true
	dash.mods = Rules.FUEL | Rules.ARCADE
	dash.local_id = 3
	dash.driver = cars[2]
	dash.driver.merge({"yaw": -.7, "vx": 7., "vz": -16., "gate": 3, "lap": 1, "hits": 2, "assist": -.3,
		"air": 0., "fall": 0., "progress": .25, "drifting": 0., "fuel": 68., "heat": 36., "wear": 21.})
	dash.frame = {"cars": cars, "phase": "racing", "tick": 2900, "remaining_ms": 189000, "time_ms": 39333,
		"net": {"jitter_ms": 2, "age_ms": 18, "pending": 1, "stalled": false, "gap_percent": 0, "correction_m": .12}}
	dash.mirror = texture
	dash.ping_ms = 36
	dash.distance = 144
	dash.gear = 4
	add_child(dash)
	dash.setup(track, 2, players)
	dash._to_lip = 32
	dash._target_speed = 57
	dash._on_pace = true
	resized.connect(_layout)
	Profile.changed.connect(_refresh)
	_refresh()
	_layout()


func _layout() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var factor := size.y / 720.
	dash.scale = Vector2.ONE * factor
	dash.size = size / factor
	if not dash.is_processing():
		dash._process(0.)


func _refresh() -> void:
	dash.show_mirror = Profile.mirror
	set_process(not Profile.reduced_motion)
	dash.set_process(not Profile.reduced_motion)
	_process(0.)
	if Profile.reduced_motion:
		dash._process(0.)


func _process(dt: float) -> void:
	_time += dt
	dash.frame.time_ms = 39333 + roundi(_time * 1000.)
	dash.speed = roundi(67 + 7. * sin(_time * 1.6))
	dash._jump_margin = dash.speed - dash._target_speed
	dash.distance = 144 - roundi(fmod(_time * 12., 100.))
	dash.queue_redraw()
