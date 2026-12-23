extends Control
## Build the real procedural circuit only on demand. Keep the render target
## bounded on phones. Time seeking drives weather and traffic from one tick.
signal canceled

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Path := preload("res://client/world/circuit_path.gd")
const Weather := preload("res://client/world/weather.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const NAMES := ["Clear", "Rain", "Snow", "Fog", "Wind"]
const GRIDS := ["Forward", "Reverse", "Wrong Way"]
const OBSTACLES := {"bridge": "Drawbridge", "crumble": "Crumble", "rock": "Boulder"}

var track: Dictionary
var _path: Path
var _camera := Camera3D.new()
var _circuit: Circuit
var _viewport := SubViewport.new()
var _grid_button: Button
var _grid := 0
var _center := Vector3.ZERO
var _radius := 1.
var _weather: Weather
var _shot := UI.label("", 20, true, UI.PAPER)
var _clock := UI.label("", 18, true, UI.MINT)
var _time := 0.
var _elapsed := 0.
var _speed := 1
var _speed_button: Button
var _next: Button
var _views: Array[Dictionary] = []
var _index := 0
var _loaded := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	theme = UI.STYLE
	var bg := ColorRect.new()
	bg.color = UI.INK
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(margin)
	var safe := Profile.safe_insets(self)
	for i in 4:
		margin.add_theme_constant_override("margin_" + ["left", "top", "right", "bottom"][i], int(safe[i]) + 8)
	var stack := UI.column(10)
	margin.add_child(stack)
	var top := UI.row(14)
	stack.add_child(top)
	top.add_child(UI.label("Track preview", 27, true, UI.PAPER))
	_shot.clip_text = true
	top.add_child(UI.expand(_shot))
	top.add_child(_clock)
	top.add_child(UI.button("Close", back, "Primary", 47))
	var screen := SubViewportContainer.new()
	screen.stretch = true
	screen.stretch_shrink = 2 if Profile.handheld or get_viewport_rect().size.x > 1920 else 1
	screen.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(screen)
	_viewport.own_world_3d = true
	if Profile.realistic():
		Profile.Pipeline.viewport(_viewport, Profile)
		Profile.Pipeline.camera(_camera, Profile)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.audio_listener_enable_3d = false
	_viewport.handle_input_locally = false
	screen.add_child(_viewport)
	_camera.far = 1600.
	_camera.near = .12
	_camera.fov = 61.
	_viewport.add_child(_camera)
	var actions := UI.row()
	stack.add_child(actions)
	var previous := UI.button("‹ Spot", gamepad_cycle.bind(-1), "Quiet", 49)
	_next = UI.button("Next spot ›", gamepad_cycle.bind(1), "Primary", 49)
	_speed_button = UI.button("Time ×1", _cycle_speed, "Quiet", 49)
	var skip := UI.button("+15 seconds", _advance, "Quiet", 49)
	_grid = 2 if track.get("two_way", false) else int(track.reverse)
	_grid_button = UI.button("", _switch_grid, "Quiet", 49)
	_grid_button.tooltip_text = "Switch grid to see reversed jumps or shared ramps for opposing traffic."
	for item: Button in [previous, _next, _grid_button, _speed_button, skip]:
		item.add_theme_font_size_override("font_size", 19)
		actions.add_child(UI.expand(item))
	_build()


func _switch_grid() -> void:
	if not _loaded:
		return
	_grid = (_grid + 1) % GRIDS.size()
	track = Data.two_way(track.id) if _grid == 2 else Data.route(track.id, _grid == 1)
	_build()


func _build() -> void:
	_loaded = false
	_grid_button.disabled = true
	_grid_button.text = "Grid  ·  " + GRIDS[_grid]
	_views.clear()
	_index = 0
	# Keep the same race clock, with only one procedural world in memory.
	if _weather:
		_weather.free()
		_weather = null
	if _circuit:
		_circuit.free()
	_circuit = Circuit.new()
	_viewport.add_child(_circuit)
	var progress := func(text: String, _fraction: float): _shot.text = text + "…"
	await _circuit.build_loading(track, mini(Profile.quality, 2), null, progress)
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_path = Path.new(track)
	var bounds := AABB(_path.points[0], Vector3.ZERO)
	for point in _path.points:
		bounds = bounds.expand(point)
	_center = bounds.get_center()
	_radius = maxf(bounds.size.x, bounds.size.z) * .92
	if track.get("timeline", 0):
		_weather = Weather.new()
		_viewport.add_child(_weather)
		_weather.setup(_circuit, 0)
	_views.append({"name": "Overview", "index": -1})
	for span: Array in _path.crossings:
		var a: int = span[0]
		var b: int = span[1]
		var tall := absf(_path.points[a].y - _path.points[b].y) > 2.
		_spot("Flyover" if tall else "Crossroads", a if _path.points[a].y > _path.points[b].y else b, 1)
	for span: Array in _path.bridges:
		_spot("Viaduct", (span[0] + span[1]) / 2, 1)
	for i in _path.tunnels.size():
		if _path.tunnels[i] and not _path.tunnels[i - 1]:
			_spot("Tunnel entrance", i, 0)
	for spec: Dictionary in _path.hazards:
		var title: String = OBSTACLES.get(spec.kind, str(spec.kind).capitalize())
		_spot("%s   ·   %d s cycle" % [title, int(spec.period) / 60], spec.index, 0)
	for i in _path.ramps:
		_spot("Jump", i, 2)
	for span: Array in _path.landmarks:
		_spot("Roadside scenery", (span[0] + span[1]) / 2, 2)
	if _views.size() < 4:
		for i in 7:
			_spot("Ring %d" % (i + 1), _path.gate(i + 1), 0)
	_grid_button.disabled = false
	_loaded = true
	gamepad_cycle(0)


func _spot(title: String, i: int, kind: int) -> void:
	_views.append({"name": title, "index": i, "kind": kind})


func gamepad_default() -> Control:
	return _next


func gamepad_cycle(direction: int) -> void:
	if not _loaded:
		return
	_elapsed = 0.
	_index = posmod(_index + direction, _views.size())
	_shot.text = "%02d / %02d    %s" % [_index + 1, _views.size(), _views[_index].name]
	_process(0.)
	_camera.reset_physics_interpolation()


func _cycle_speed() -> void:
	_speed = 4 if _speed == 1 else (0 if _speed == 4 else 1)
	_speed_button.text = "Paused" if _speed == 0 else "Time ×%d" % _speed


func _advance() -> void:
	_time += 15.


func _process(dt: float) -> void:
	if not _loaded:
		return
	_time += dt * _speed
	_elapsed += dt
	var tick := roundi(_time * 60.)
	_circuit.tick(tick, true)
	_clock.text = "0:%02d" % floori(_time) if _time < 60. else "%d:%02d" % [floori(_time / 60.), floori(_time) % 60]
	if _weather:
		_weather.tick(tick, dt)
		_clock.text += "   " + NAMES[Drive.weather(tick, track.timeline)]
	var view: Dictionary = _views[_index]
	var i: int = view.index
	var angle := _elapsed * .21
	if i < 0:
		_camera.position = _center + Vector3(sin(angle) * .64, 1., cos(angle) * .64) * _radius
		_camera.look_at(_center)
		return
	var target := _path.at(i, 0., 1.3)
	match view.kind:
		0:
			_camera.position = _path.at(i - 8, sin(angle) * 2., 5.6)
		1:
			_camera.position = target + Vector3(cos(angle), .87, sin(angle)) * 38.
			target.y -= 6.
		2:
			_camera.position = target + _path.right[i] * 15. - _path.forward(i) * 16. + Vector3.UP * (8. + sin(angle) * 2.)
	_camera.look_at(target)


func back() -> void:
	canceled.emit()
