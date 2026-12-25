extends Node
## Settings, garage and best times are local to a device. Never save network credentials.
signal changed

const Data := preload("res://client/game/catalog.gd")
const Career := preload("res://client/game/career.gd")
const Scaler := preload("res://client/game/resolution_scaler.gd")
const Pipeline := preload("res://client/render/pipeline.gd")
const Crew := preload("res://client/game/crew.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const TouchLayout := preload("res://client/driving/touch_layout.gd")
const PadInput := preload("res://client/driving/pad_input.gd")
const PATH := "user://driver.cfg"
const FPS_LIMITS := [30, 60, 90, 120, 0]
const RESOLUTIONS := [0.65, 0.80, 1.0]
const DEFAULT_KEYS := {
	"gas": KEY_W, "brake": KEY_S, "left": KEY_A, "right": KEY_D,
	"drift": KEY_SPACE, "reset": KEY_R, "camera": KEY_C, "rear": KEY_Q, "horn": KEY_H, "talk": KEY_V,
	"shift_up": KEY_E, "shift_down": KEY_Z,
}
const ACTIONS := {
	"gas": "Accelerate", "brake": "Brake / reverse", "left": "Steer left", "right": "Steer right",
	"drift": "Handbrake", "reset": "Recover car", "camera": "Camera", "rear": "Look back", "horn": "Horn", "talk": "Push to talk",
	"shift_up": "Shift up", "shift_down": "Shift down",
}

var driver_name := ""
var license_title := 0
var license_color := 0
var share_license := false
var model := "grt"
var paint := 0
var career := Career.new()
var crews := preload("res://client/game/crew_book.gd").new()
var garage_scene := 0
var _styles: Dictionary[String, int] = {}
var style: int:
	get:
		return style_for(model)
	set(value):
		_styles[model] = career.wearable(value, model)
var track := "tide"
var circuits: Array[String] = []
var favorite_cars: Array[String] = []
var favorite_tracks: Array[String] = []
var quick_race := {}
var story: Dictionary = {}
var race_presets: Dictionary = {}
var last_save_ok := true
var hud_preset := 1
var reduced_motion := false
var defaults := {}
var draft := ""
var championships := {}
var cup_events := {}
var certified := ""
var laps := 3
var rivals := 3
var difficulty := 1
var graphics_style := 0
var advanced_renderer := true
var bloom := true
var temporal_aa := true
var motion_blur := true
var quality := 1
var shadows := 0
var reflections := 0
var particles := 0
var mirror_quality := 0
var rumble := 65
var handheld_rumble := 65
var handheld := detect_handheld()
var palette := 0
var resolution := 2
var auto_resolution := OS.has_feature("mobile") or OS.has_feature("web")
var frame_limit := 1
var vsync := true
var fullscreen := false
var show_fps := false
var diagnostics := false
var voice_mode := 0
var voice_level := 70
var effects := true
var camera := 0
var mirror := true
var tutorial_seen := false
var adaptive := true
var shake := true
var touch := 0
var mobile_control := 0
var touch_inset := 50
var touch_layouts := {}
var gyro_lock := 28
# Recenter for the current hold. A new session starts level again.
var gyro_center := 0.0
var sensitivity := 100
var transmission := 0
var countersteer := 0
var suspension := 0
var deadzone := PadInput.DEFAULT_STICK
var pad := PadInput.new()
var master := 80
var music := 45
var sfx := 75
var engine := 65
var show_ghost := true
var check_updates := false
var skipped_release := ""
var keys := DEFAULT_KEYS.duplicate()
var persistent := DisplayServer.get_name() != "headless"
var _saved := ConfigFile.new()
var _timer: Timer
var _applying := false
var _shadow_quality := -1
var _saved_renderer := -1
var _scaler := Scaler.new()
var _sample_time := 0

# Bounds also describe the on-disk settings schema. Unknown entries survive upgrades.
const LIMITS := {
	"graphics_style": [0, 1],
	"garage_scene": [0, 3], "hud_preset": [0, 2],
	"license_title": [0, 7], "license_color": [0, 4], "paint": [0, 8], "laps": [1, 5], "rivals": [0, Crew.MAX_CARS - 1], "difficulty": [0, 2],
	"shadows": [0, 3], "reflections": [0, 3], "particles": [0, 3], "mirror_quality": [0, 3],
	"rumble": [0, 100], "handheld_rumble": [0, 100], "palette": [0, 4], "quality": [0, 2], "resolution": [0, 2], "frame_limit": [0, 4],
	"camera": [0, 3], "touch": [0, 2], "sensitivity": [50, 150], "deadzone": [0, 45],
	"mobile_control": [0, 4], "touch_inset": [0, 100], "gyro_lock": [12, 50],
	"transmission": [0, 1], "countersteer": [0, 2], "suspension": [0, 2],
	"voice_mode": [0, 2], "voice_level": [0, 100], "master": [0, 100], "music": [0, 100], "sfx": [0, 100], "engine": [0, 100],
}
const TOGGLES := [
	"advanced_renderer", "bloom", "temporal_aa", "motion_blur",
	"vsync", "fullscreen", "show_fps", "effects", "shake", "show_ghost", "mirror", "adaptive",
	"diagnostics", "reduced_motion", "share_license", "tutorial_seen", "auto_resolution", "check_updates",
]


func license_card() -> Dictionary:
	var races := mini(career.totals.races, 9999999)
	return {"title": license_title, "color": license_color, "races": races,
		"wins": mini(races, career.totals.wins), "rams": mini(career.totals.hits, 9999999)}


func style_for(id: String) -> int:
	return _styles.get(id, 0)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("mobile") or OS.has_feature("web"):
		resolution = 1
		quality = 0
	for key in LIMITS.keys() + TOGGLES:
		defaults[key] = get(key)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(save)
	add_child(_timer)
	if persistent:
		_saved.load(PATH)
	for id in LIMITS:
		var number: Variant = _saved.get_value("settings", id, get(id))
		if number is int:
			# An unknown future voice mode must never clamp to microphone access.
			if id == "voice_mode" and number > LIMITS[id][1]:
				continue
			set(id, clampi(number, LIMITS[id][0], LIMITS[id][1]))
	for id in TOGGLES:
		var enabled: Variant = _saved.get_value("settings", id, get(id))
		if enabled is bool:
			set(id, enabled)
	touch_layouts = TouchLayout.clean_layouts(_saved.get_value("settings", "touch_layouts", {}))
	pad.load_settings(_saved.get_value("gamepad", "buttons", {}),
		_saved.get_value("gamepad", "calibration", {}), _saved.get_value("gamepad", "trigger_zone", PadInput.DEFAULT_TRIGGER))
	Input.joy_connection_changed.connect(pad.forget)
	_load_keys()
	driver_name = str(_saved.get_value("driver", "name", "")).strip_edges().left(16)
	skipped_release = str(_saved.get_value("driver", "skipped_release", "")).left(32)
	if not OS.has_feature("web"):
		var server := str(_saved.get_value("driver", "server", ""))
		Endpoint.preferred = Endpoint.from_field(server, OS.is_debug_build())
	model = str(_saved.get_value("driver", "model", model))
	track = str(_saved.get_value("driver", "track", track))
	if not Data.cars.has(model):
		model = "grt"
	var events: Variant = _saved.get_value("workshop", "championships", {})
	if events is Dictionary:
		for i in 3:
			var order: Variant = events.get(i, [])
			if order is Array and order.size() in [3, 5, 10] and order.all(func(id): return id is String and id in Data.tracks):
				championships[i] = order
				var plans: Variant = _saved.get_value("workshop", "cup_events", {})
				if plans is Dictionary and preload("res://client/game/cup_plan.gd").valid_saved(plans.get(i), order.size()):
					cup_events[i] = plans[i]
	draft = str(_saved.get_value("workshop", "draft", "")).left(Data.Blueprint.MAX_CODE)
	certified = str(_saved.get_value("workshop", "lap", "")).left(Data.Blueprint.MAX_CODE)
	var custom: Variant = _saved.get_value("workshop", "circuits", [])
	if custom is Array:
		for id in custom.slice(0, 12):
			if id is String and Data.Blueprint.custom(id) and Data.valid_route(id) and not id in circuits:
				circuits.append(id)
	if track not in circuits and not Data.tracks.has(track):
		track = "tide"
	favorite_cars = clean_favorites(_saved.get_value("driver", "favorite_cars", []), true, circuits)
	favorite_tracks = clean_favorites(_saved.get_value("driver", "favorite_tracks", []), false, circuits)
	quick_race = preload("res://client/game/quick_race.gd").read(_saved.get_value("driver", "quick", {}), circuits)
	story = preload("res://client/story/road_trip.gd").sanitize(_saved.get_value("driver", "story", {}))
	race_presets = preload("res://client/game/race_presets.gd").sanitize(_saved.get_value("driver", "race_presets", {}))
	career.load_from(_saved)
	crews.read(_saved.get_value("career", "crews", []))
	for car: String in Data.cars:
		var choice: Variant = _saved.get_value("styles", car, 0)
		if choice is int and choice:
			_styles[car] = career.wearable(choice, car)
	get_tree().node_added.connect(_configure_view)
	apply_graphics()


func realistic() -> bool:
	return graphics_style == 1


func render_level(option: int) -> int:
	return quality if option == 0 else option - 1


func reflection_level(tier := -1) -> int:
	if reflections:
		return reflections - 1
	var level := quality if tier < 0 else tier
	# Even on the phone preset the sky supplies the clear coat and glass.
	# Explicit Off still suppresses specular reflections everywhere.
	return maxi(1, level) if realistic() else level


func particle_level() -> int:
	return quality + 1 if particles == 0 else [0, 0, 1, 3][particles]


func apply_graphics() -> void:
	if _applying:
		return
	_applying = true
	RenderingServer.global_shader_parameter_set(&"realistic_rendering", realistic())
	Engine.max_fps = FPS_LIMITS[frame_limit]
	var viewport := get_viewport()
	_scaler.reset(RESOLUTIONS[resolution], FPS_LIMITS[frame_limit], handheld)
	_sample_time = 0
	_apply_scale()
	set_process(auto_resolution and DisplayServer.get_name() != "headless")
	Pipeline.viewport(viewport, self)
	var lighting := render_level(shadows)
	if _shadow_quality != lighting:
		_shadow_quality = lighting
		# This atlas is global, including the rear camera. Avoid reallocating
		# it on volume, resolution or FPS changes.
		RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][lighting], false)
		RenderingServer.directional_soft_shadow_filter_set_quality([
			RenderingServer.SHADOW_QUALITY_HARD,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		][lighting])
	if DisplayServer.get_name() != "headless" and OS.has_feature("pc"):
		var mode := DisplayServer.window_get_mode()
		if (mode == DisplayServer.WINDOW_MODE_FULLSCREEN) != fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	_applying = false


func _configure_view(node: Node) -> void:
	if node is SubViewport and node.is_in_group("race_resolution"):
		node.scaling_3d_scale = _scaler.scale


func _apply_scale() -> void:
	get_viewport().scaling_3d_scale = _scaler.scale
	get_tree().set_group(&"race_resolution", &"scaling_3d_scale", _scaler.scale)
	get_tree().call_group(&"adaptive_mirror", &"resize_mirror")


func mobile_scale() -> float:
	if handheld and auto_resolution:
		return clampf(_scaler.scale / RESOLUTIONS[resolution], .5, 1.)
	return 1.


func _process(_delta: float) -> void:
	# Ignore the menu's small showroom and the loading screen. The driving
	# camera renders into the main viewport or the local split views.
	if not get_viewport().get_camera_3d() and not get_tree().has_group(&"race_resolution"):
		if _sample_time != 0:
			_scaler.reset(RESOLUTIONS[resolution], FPS_LIMITS[frame_limit], handheld)
			_sample_time = 0
			_apply_scale()
		return
	var now := Time.get_ticks_usec()
	if _sample_time and _scaler.sample((now - _sample_time) / 1e6):
		_apply_scale()
	_sample_time = now


# Keep desktop touchscreen laptops eligible. A paired keyboard or an
# imported touch preference must never turn a phone into a couch host.
static func detect_handheld() -> bool:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("""/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent) ||
			(navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1) ||
			navigator.userAgentData?.mobile === true""", true))
	return false


func has_touch_controls() -> bool:
	return touch == 1 or (touch == 0 and (handheld or DisplayServer.is_touchscreen_available()))


## The physical display's safe area is in pixels. Convert it once per layout
## change to canvas units. Symmetric gutters also cover a 180 degree rotation
## where a notch moves from left to right without resizing the window.
func safe_insets(control: Control) -> Vector4:
	var base := Vector4(28, 22, 28, 22)
	# A scene can receive one last profile or room signal between removal
	# and deferred deletion. It no longer has a viewport to measure.
	if not OS.has_feature("mobile") or not control.is_inside_tree():
		return base
	var display := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if not safe.has_area() or display.x <= 0 or display.y <= 0:
		return base
	var canvas := control.get_viewport_rect().size
	var horizontal := maxf(0, maxi(safe.position.x, display.x - safe.end.x) * canvas.x / display.x)
	var vertical := maxf(0, maxi(safe.position.y, display.y - safe.end.y) * canvas.y / display.y)
	return base + Vector4(horizontal, vertical, horizontal, vertical).ceil()


## Use the same rules for live rebinding, disk settings and imported profiles.
## Arrow keys always drive, Escape pauses. Store bare keys without modifier masks.
func can_bind(key: int) -> bool:
	if key in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		return false
	if key < KEY_SPECIAL:
		return (key >= KEY_SPACE and key < 127) or (key >= 160 and key <= 0x10ffff and (key < 0xd800 or key > 0xdfff))
	return (key >= KEY_TAB and key <= KEY_F35) or key in [KEY_MENU, KEY_HYPER, KEY_HELP] \
		or (key >= KEY_BACK and key <= KEY_VOLUMEUP) or (key >= KEY_MEDIAPLAY and key <= KEY_JIS_KANA) \
		or (key >= KEY_KP_MULTIPLY and key <= KEY_KP_9)


func _load_keys() -> void:
	var loaded := {}
	var missing: Array[String] = []
	# Driving actions take priority over Talk. A pre-voice layout may already use V.
	for action in DEFAULT_KEYS:
		var key: Variant = _saved.get_value("keys", action, KEY_NONE if action == "talk" else DEFAULT_KEYS[action])
		if key is int and can_bind(key) and key not in loaded.values():
			loaded[action] = key
		else:
			missing.append(action)
	# Reserve all valid choices before filling missing or conflicting entries.
	for action in missing:
		for candidate in [DEFAULT_KEYS[action], KEY_T, KEY_B, KEY_M, KEY_J, KEY_K, KEY_Y, KEY_G, KEY_F, KEY_X, KEY_I, KEY_O, KEY_L]:
			if candidate not in loaded.values():
				loaded[action] = candidate
				break
	if "talk" in missing and voice_mode == 2:
		voice_mode = 1
	keys = loaded


func set_bindings(layout: Dictionary, talk_confirmed := false) -> void:
	# A restore, reset or key swap must not silently arm a different key.
	if not talk_confirmed and voice_mode == 2 and keys.talk != layout.talk:
		voice_mode = 1
	keys = layout


func bind(action: String, key: int) -> void:
	if action not in keys or not can_bind(key):
		return
	var layout := keys.duplicate()
	for other in layout:
		if layout[other] == key:
			layout[other] = layout[action]
			break
	layout[action] = key
	set_bindings(layout, action == "talk")
	update()


func update() -> void:
	changed.emit()
	_timer.start(0.35)


func save() -> bool:
	last_save_ok = true
	if not persistent:
		return true
	for id in LIMITS:
		_saved.set_value("settings", id, get(id))
	for id in TOGGLES:
		_saved.set_value("settings", id, get(id))
	for action in keys:
		_saved.set_value("keys", action, keys[action])
	_saved.set_value("settings", "touch_layouts", touch_layouts)
	_saved.set_value("gamepad", "buttons", pad.buttons)
	_saved.set_value("gamepad", "trigger_zone", pad.trigger_zone)
	_saved.set_value("gamepad", "calibration", pad.calibration)
	_saved.set_value("driver", "name", driver_name)
	_saved.set_value("driver", "skipped_release", skipped_release)
	_saved.set_value("driver", "server", Endpoint.preferred)
	_saved.set_value("driver", "model", model)
	_saved.set_value("driver", "track", track)
	_saved.set_value("driver", "favorite_cars", favorite_cars)
	_saved.set_value("driver", "favorite_tracks", favorite_tracks)
	_saved.set_value("driver", "quick", quick_race)
	_saved.set_value("driver", "story", story)
	_saved.set_value("driver", "race_presets", race_presets)
	_saved.set_value("workshop", "circuits", circuits)
	_saved.set_value("workshop", "draft", draft)
	_saved.set_value("workshop", "championships", championships)
	_saved.set_value("workshop", "cup_events", cup_events)
	_saved.set_value("workshop", "lap", certified)
	for car in _styles:
		_saved.set_value("styles", car, _styles[car])
	career.save_to(_saved)
	_saved.set_value("career", "crews", crews.rows)
	if _saved.save(PATH) != OK:
		last_save_ok = false
		push_warning("Could not save driver settings")
		return false
	var enhanced := realistic() and advanced_renderer
	if _saved_renderer != int(enhanced):
		if Pipeline.save_renderer(enhanced) != OK:
			last_save_ok = false
			push_warning("Could not save the desktop renderer choice")
			return false
		_saved_renderer = int(enhanced)
	return true


static func clean_favorites(source: Variant, car: bool, custom: Array) -> Array[String]:
	var result: Array[String] = []
	var known := Data.cars if car else Data.tracks
	if source is Array and source.size() <= known.size() + (0 if car else custom.size()):
		for id in source:
			if id is String and (id in known or (not car and id in custom)) and id not in result:
				result.append(id)
	return result


func toggle_favorite(id: String, car: bool) -> void:
	var list := favorite_cars if car else favorite_tracks
	if id in list:
		list.erase(id)
	elif not clean_favorites([id], car, circuits).is_empty():
		list.append(id)
	else:
		return
	# Starring a preview never commits an unconfirmed race selection.
	_timer.start(0.35)


func add_circuit(id: String) -> bool:
	if id in circuits:
		return true
	if circuits.size() >= 12 or not Data.Blueprint.custom(id) or not Data.valid_route(id):
		return false
	circuits.append(id)
	save()
	return true


func log_race(
	circuit: String, count: int, driver: Dictionary, player: Dictionary, grid: int,
	online: bool, mode := ""
) -> PackedStringArray:
	var unlocked := career.record(circuit, count, driver, player, grid, online, mode)
	if player.get("member_names", []).size() > 1:
		unlocked.append_array(crews.record(Array(player.member_names), driver, grid))
	save()
	return unlocked


## Even with catch-up disabled, opponents provide a slipstream, collisions
## and moving hazards. Keep those finishes out of clean time trials.
static func _record_section(assisted: bool, rivals_present: bool) -> String:
	if assisted:
		return "adaptive_records"
	return "rivals_records" if rivals_present else "records"


func best_time(circuit: String, count: int, assisted := false, rivals_present := false) -> int:
	var section := _record_section(assisted, rivals_present)
	return int(_saved.get_value(section, "%s_%d" % [Data.route(circuit).record_id, count], 0))


func record_result(circuit: String, count: int, time: int, assisted := false, rivals_present := false) -> bool:
	if time <= 0:
		return false
	var previous := best_time(circuit, count, assisted, rivals_present)
	if previous > 0 and previous <= time:
		return false
	var section := _record_section(assisted, rivals_present)
	_saved.set_value(section, "%s_%d" % [Data.route(circuit).record_id, count], time)
	save()
	return true


func _exit_tree() -> void:
	if _timer and not _timer.is_stopped():
		save()
