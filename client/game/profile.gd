extends Node
## Settings, garage and best times are local to a device. Never save network credentials.
signal changed

const Data := preload("res://client/game/catalog.gd")
const Career := preload("res://client/game/career.gd")
const Scaler := preload("res://client/game/resolution_scaler.gd")
const Crew := preload("res://client/game/crew.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const PATH := "user://driver.cfg"
const FPS_LIMITS := [30, 60, 90, 120, 0]
const RESOLUTIONS := [0.65, 0.80, 1.0]
const DEFAULT_KEYS := {
	"gas": KEY_W, "brake": KEY_S, "left": KEY_A, "right": KEY_D,
	"drift": KEY_SPACE, "reset": KEY_R, "camera": KEY_C, "rear": KEY_Q, "horn": KEY_H,
}
const ACTIONS := {
	"gas": "Accelerate", "brake": "Brake / reverse", "left": "Steer left", "right": "Steer right",
	"drift": "Handbrake", "reset": "Recover car", "camera": "Camera", "rear": "Look back", "horn": "Horn",
}

var driver_name := ""
var model := "grt"
var paint := 0
var career := Career.new()
var _styles: Dictionary[String, int] = {}
var style: int:
	get:
		return style_for(model)
	set(value):
		_styles[model] = career.wearable(value)
var track := "tide"
var laps := 3
var rivals := 3
var difficulty := 1
var quality := 1
var resolution := 2
var auto_resolution := OS.has_feature("mobile") or OS.has_feature("web")
var frame_limit := 1
var vsync := true
var fullscreen := false
var show_fps := false
var effects := true
var camera := 0
var mirror := true
var tutorial_seen := false
var adaptive := true
var shake := true
var touch := 0
var mobile_control := 0
var touch_inset := 50
var gyro_lock := 28
# Recenter for the current hold. A new session starts level again.
var gyro_center := 0.0
var sensitivity := 100
var deadzone := 13
var master := 80
var music := 45
var sfx := 75
var engine := 65
var show_ghost := true
var check_updates := true
var skipped_release := ""
var keys := DEFAULT_KEYS.duplicate()
var persistent := DisplayServer.get_name() != "headless"
var _saved := ConfigFile.new()
var _timer: Timer
var _applying := false
var _shadow_quality := -1
var _scaler := Scaler.new()
var _sample_time := 0

# Bounds also describe the on-disk settings schema. Unknown entries survive upgrades.
const LIMITS := {
	"paint": [0, 8], "laps": [1, 5], "rivals": [0, Crew.MAX_CARS - 1], "difficulty": [0, 2],
	"quality": [0, 2], "resolution": [0, 2], "frame_limit": [0, 4],
	"camera": [0, 2], "touch": [0, 2], "sensitivity": [50, 150], "deadzone": [0, 45],
	"mobile_control": [0, 4], "touch_inset": [0, 100], "gyro_lock": [12, 50],
	"master": [0, 100], "music": [0, 100], "sfx": [0, 100], "engine": [0, 100],
}
const TOGGLES := [
	"vsync", "fullscreen", "show_fps", "effects", "shake", "show_ghost", "mirror", "adaptive",
	"tutorial_seen", "auto_resolution", "check_updates",
]


func style_for(id: String) -> int:
	return _styles.get(id, 0)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("mobile") or OS.has_feature("web"):
		resolution = 1
		quality = 0
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(save)
	add_child(_timer)
	if persistent:
		_saved.load(PATH)
	for id in LIMITS:
		var number: Variant = _saved.get_value("settings", id, get(id))
		if number is int:
			set(id, clampi(number, LIMITS[id][0], LIMITS[id][1]))
	for id in TOGGLES:
		var enabled: Variant = _saved.get_value("settings", id, get(id))
		if enabled is bool:
			set(id, enabled)
	for action in keys:
		var key: Variant = _saved.get_value("keys", action, keys[action])
		if key is int and key > 0 and key < 0x2000000:
			keys[action] = key
	driver_name = str(_saved.get_value("driver", "name", "")).strip_edges().left(16)
	skipped_release = str(_saved.get_value("driver", "skipped_release", "")).left(32)
	if not OS.has_feature("web"):
		var server := str(_saved.get_value("driver", "server", ""))
		Endpoint.preferred = Endpoint.from_field(server, OS.is_debug_build())
	model = str(_saved.get_value("driver", "model", model))
	track = str(_saved.get_value("driver", "track", track))
	if not Data.cars.has(model):
		model = "grt"
	if not Data.tracks.has(track):
		track = "tide"
	career.load_from(_saved)
	for car: String in Data.cars:
		var choice: Variant = _saved.get_value("styles", car, 0)
		if choice is int and choice:
			_styles[car] = career.wearable(choice)
	get_tree().node_added.connect(_configure_view)
	apply_graphics()


func apply_graphics() -> void:
	if _applying:
		return
	_applying = true
	Engine.max_fps = FPS_LIMITS[frame_limit]
	var viewport := get_viewport()
	_scaler.reset(RESOLUTIONS[resolution], FPS_LIMITS[frame_limit])
	_sample_time = 0
	_apply_scale()
	set_process(auto_resolution and DisplayServer.get_name() != "headless")
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	if _shadow_quality != quality:
		_shadow_quality = quality
		# This atlas is global, including the rear camera. Avoid reallocating
		# it on volume, resolution or FPS changes.
		RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][quality], false)
		RenderingServer.directional_soft_shadow_filter_set_quality([
			RenderingServer.SHADOW_QUALITY_HARD,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		][quality])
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


func _process(_delta: float) -> void:
	# Ignore the menu's small showroom and the loading screen. The driving
	# camera renders into the main viewport or the local split views.
	if not get_viewport().get_camera_3d() and not get_tree().has_group(&"race_resolution"):
		if _sample_time != 0:
			_scaler.reset(RESOLUTIONS[resolution], FPS_LIMITS[frame_limit])
			_sample_time = 0
			_apply_scale()
		return
	var now := Time.get_ticks_usec()
	if _sample_time and _scaler.sample((now - _sample_time) / 1e6):
		_apply_scale()
	_sample_time = now


func has_touch_controls() -> bool:
	return touch == 1 or (touch == 0 and (OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()))


## The physical display's safe area is in pixels. Convert it once per layout
## change to canvas units. Symmetric gutters also cover a 180 degree rotation
## where a notch moves from left to right without resizing the window.
func safe_insets(control: Control) -> Vector4:
	var base := Vector4(28, 22, 28, 22)
	if not OS.has_feature("mobile"):
		return base
	var display := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if not safe.has_area() or display.x <= 0 or display.y <= 0:
		return base
	var canvas := control.get_viewport_rect().size
	var horizontal := maxf(0, maxi(safe.position.x, display.x - safe.end.x) * canvas.x / display.x)
	var vertical := maxf(0, maxi(safe.position.y, display.y - safe.end.y) * canvas.y / display.y)
	return base + Vector4(horizontal, vertical, horizontal, vertical).ceil()


func bind(action: String, key: int) -> void:
	for other in keys:
		if keys[other] == key:
			keys[other] = keys[action]
			break
	keys[action] = key
	update()


func update() -> void:
	changed.emit()
	_timer.start(0.35)


func save() -> void:
	if not persistent:
		return
	for id in LIMITS:
		_saved.set_value("settings", id, get(id))
	for id in TOGGLES:
		_saved.set_value("settings", id, get(id))
	for action in keys:
		_saved.set_value("keys", action, keys[action])
	_saved.set_value("driver", "name", driver_name)
	_saved.set_value("driver", "skipped_release", skipped_release)
	_saved.set_value("driver", "server", Endpoint.preferred)
	_saved.set_value("driver", "model", model)
	_saved.set_value("driver", "track", track)
	for car in _styles:
		_saved.set_value("styles", car, _styles[car])
	career.save_to(_saved)
	if _saved.save(PATH) != OK:
		push_warning("Could not save driver settings")


func log_race(
	circuit: String, count: int, driver: Dictionary, player: Dictionary, grid: int,
	online: bool, mode := ""
) -> PackedStringArray:
	var unlocked := career.record(circuit, count, driver, player, grid, online, mode)
	save()
	return unlocked


func best_time(circuit: String, count: int, assisted := false) -> int:
	var section := "adaptive_records" if assisted else "records"
	return int(_saved.get_value(section, "%s_%d" % [Data.tracks[circuit].record_id, count], 0))


func record_result(circuit: String, count: int, time: int, assisted := false) -> bool:
	if time <= 0:
		return false
	var previous := best_time(circuit, count, assisted)
	if previous > 0 and previous <= time:
		return false
	var section := "adaptive_records" if assisted else "records"
	_saved.set_value(section, "%s_%d" % [Data.tracks[circuit].record_id, count], time)
	save()
	return true


func _exit_tree() -> void:
	if _timer and not _timer.is_stopped():
		save()
