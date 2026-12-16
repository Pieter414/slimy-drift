extends RefCounted
## Time and atmosphere shared by the whole fleet. Replay seeks and late
## joins see the same precipitation, indicator phase and director events.
const Drive := preload("res://client/driving/drive_model.gd")
const Rules := preload("res://client/game/rules.gd")
const Disasters := preload("res://client/game/disasters.gd")

var tick := 0
var night := false
var precipitation := 0.
var mist := 0.
var lightning := false
var _dark_track := false
var _timeline := 0
var _focus := 0
var _near := 0
var _second := 0


func setup(circuit: Node3D) -> void:
	_timeline = int(circuit.get_meta(&"timeline", 0)) if circuit else 0
	var sky: WorldEnvironment = circuit.get_node_or_null("Scenery/Sky") if circuit else null
	var env := sky.environment if sky else null
	var sky_mat := env.sky.sky_material if env and env.sky else null
	_dark_track = sky_mat is ShaderMaterial and bool(sky_mat.get_shader_parameter("night"))


func sync(frame: Dictionary, mods: int, focus_id: int, budget: int) -> void:
	tick = int(frame.get("render_tick", frame.tick)) - Disasters.GREEN
	var active := Disasters.effects(frame, mods)
	night = _dark_track or bool(active & Rules.NIGHT)
	lightning = bool(mods & Rules.DIRECTOR) and Disasters.active(frame) == "storm"
	if lightning:
		precipitation = 1.
		mist = .63
	elif active & Rules.WEATHER or _timeline:
		var phase := Drive.weather(tick, _timeline)
		var previous := Drive.previous_weather(tick, _timeline)
		var blend := Drive.weather_blend(tick)
		precipitation = lerpf(_wet(previous), _wet(phase), blend)
		mist = lerpf(float(previous == 3), float(phase == 3), blend)
	else:
		precipitation = 0.
		mist = 0.
	if active & Rules.FOG:
		mist = 1.
	_focus = focus_id
	_near = 0
	_second = 0
	# Keep one real beam for the driver's road. On large screens, let the
	# closest rivals spill light across it too. Every car retains its bulbs.
	if budget <= 1 or frame.get("cars", []).size() < 2:
		return
	var viewer := Vector2.ZERO
	for s: Dictionary in frame.cars:
		if s.id == _focus:
			viewer = Vector2(s.get("x", 0.), s.get("z", 0.))
			break
	var best := 35. * 35.
	var runner_up := best
	for s: Dictionary in frame.cars:
		if s.id == _focus or s.get("finish_ms", 0) or s.get("fall", 0.) > 0.:
			continue
		var distance := viewer.distance_squared_to(Vector2(s.get("x", 0.), s.get("z", 0.)))
		if distance < best:
			_second = _near
			runner_up = best
			_near = s.id
			best = distance
		elif distance < runner_up:
			_second = s.id
			runner_up = distance
	if budget < 3:
		_second = 0


func beam(id: int) -> bool:
	return id == _focus or id == _near or id == _second


func _wet(phase: int) -> float:
	return 1. if phase == 1 else .623 if phase == 2 else 0.
