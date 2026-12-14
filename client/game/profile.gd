extends Node
## Settings, garage and best times are local to a device. Never save network credentials.
signal changed

const Data := preload("res://client/game/catalog.gd")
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
var track := "tide"
var laps := 3
var rivals := 3
var difficulty := 1
var quality := 1
var resolution := 2
var frame_limit := 1
var vsync := true
var fullscreen := false
var show_fps := false
var effects := true
var camera := 0
var shake := true
var touch := 0
var auto_gas := false
var sensitivity := 100
var deadzone := 13
var master := 80
var music := 45
var sfx := 75
var engine := 65
var show_ghost := true
var keys := DEFAULT_KEYS.duplicate()
var persistent := DisplayServer.get_name() != "headless"
var _saved := ConfigFile.new()
var _timer: Timer
var _applying := false

# Bounds also describe the on-disk settings schema. Unknown entries survive upgrades.
const LIMITS := {
	"paint": [0, 7], "laps": [1, 5], "rivals": [0, 7], "difficulty": [0, 2],
	"quality": [0, 2], "resolution": [0, 2], "frame_limit": [0, 4],
	"camera": [0, 2], "touch": [0, 2], "sensitivity": [50, 150], "deadzone": [0, 45],
	"master": [0, 100], "music": [0, 100], "sfx": [0, 100], "engine": [0, 100],
}
const TOGGLES := ["vsync", "fullscreen", "show_fps", "effects", "shake", "auto_gas", "show_ghost"]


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
	if not OS.has_feature("web"):
		var server := str(_saved.get_value("driver", "server", ""))
		Endpoint.preferred = Endpoint.from_field(server, OS.is_debug_build())
	model = str(_saved.get_value("driver", "model", model))
	track = str(_saved.get_value("driver", "track", track))
	if not Data.cars.has(model):
		model = "grt"
	if not Data.tracks.has(track):
		track = "tide"
	apply_graphics()


func apply_graphics() -> void:
	if _applying:
		return
	_applying = true
	Engine.max_fps = FPS_LIMITS[frame_limit]
	var viewport := get_viewport()
	viewport.scaling_3d_scale = RESOLUTIONS[resolution]
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	if DisplayServer.get_name() != "headless" and OS.has_feature("pc"):
		var mode := DisplayServer.window_get_mode()
		if (mode == DisplayServer.WINDOW_MODE_FULLSCREEN) != fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	_applying = false


func has_touch_controls() -> bool:
	return touch == 1 or (touch == 0 and (OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()))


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
	_saved.set_value("driver", "server", Endpoint.preferred)
	_saved.set_value("driver", "model", model)
	_saved.set_value("driver", "track", track)
	if _saved.save(PATH) != OK:
		push_warning("Could not save driver settings")


func best_time(circuit: String, count: int) -> int:
	return int(_saved.get_value("records", "%s_%d" % [Data.tracks[circuit].record_id, count], 0))


func record_result(circuit: String, count: int, time: int) -> bool:
	if time <= 0:
		return false
	var previous := best_time(circuit, count)
	if previous > 0 and previous <= time:
		return false
	_saved.set_value("records", "%s_%d" % [Data.tracks[circuit].record_id, count], time)
	save()
	return true


func _exit_tree() -> void:
	if _timer and not _timer.is_stopped():
		save()
