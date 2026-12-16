extends RefCounted
## Cosmetic car state shared by the exterior, dashboard and local mixer.
## No viewport is required for remote cars or a spectator's replay.
const RoadLight := preload("res://client/vehicles/road_light.gd")
const Surface := preload("res://client/driving/surface.gd")
const Spec := preload("res://client/vehicles/car_spec.gd")
const Lenses := preload("res://client/vehicles/lamp_mesh.gd")
const GLOW := preload("res://client/vehicles/lamps.gdshader")

var windshield := Vector4.ZERO # Wet, dirt, wiper stroke, seconds.
var lights := Vector3.ZERO # Headlamps, left indicator, right indicator.
var tunnel := false
var scraping := 0.
var corner := 0
var burst := false
var _lamp: SpotLight3D
var _lenses: MeshInstance3D
var _glow: ShaderMaterial
var _paint: ShaderMaterial
var _turn := 0.
var _hazard := 0.
var _water := 0.
var _dust := 0.


func setup(spec: Spec, paint: ShaderMaterial, chassis: MeshInstance3D) -> void:
	_paint = paint
	_glow = ShaderMaterial.new()
	_glow.shader = GLOW
	_glow.set_shader_parameter("shell_size", Vector4(spec.track, -spec.nose, spec.tail, spec.roof_y))
	_lenses = MeshInstance3D.new()
	_lenses.name = "Lens glow"
	_lenses.mesh = Lenses.prepare(spec.id, chassis.mesh)
	_lenses.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lenses.extra_cull_margin = .81
	_lenses.material_override = _glow
	_lenses.hide()
	chassis.add_child(_lenses)
	_lamp = SpotLight3D.new()
	_lamp.name = "Headlights"
	_lamp.visible = false
	_lamp.light_color = Color("#fff2ce")
	_lamp.light_energy = 5.21
	_lamp.light_specular = .17
	_lamp.spot_angle = 27.
	_lamp.spot_range = 29.
	_lamp.spot_attenuation = .38
	_lamp.spot_angle_attenuation = 1.58
	_lamp.position = Vector3(0., maxf(.733, spec.at(spec.nose).z * .86), spec.nose + .321)
	_lamp.rotation.x = -.112
	# No extra shadow map. A single soft beam is shared by the two lamps.
	_lamp.shadow_enabled = false
	chassis.add_child(_lamp)
	var sill := spec.at(spec.cabin.x).z
	var window := Vector4(maxf(.42, spec.roof_width), sill, maxf(.23, spec.roof_y - sill),
		spec.cabin.y + .041)
	_paint.set_shader_parameter("window", window)


func clear() -> void:
	_hazard = 0.
	_turn = 0.
	_water = 0.
	_dust = 0.
	windshield = Vector4.ZERO
	tunnel = false
	burst = false
	corner = 0
	scraping = 0.
	lights = Vector3.ZERO
	if _lamp:
		_lenses.hide()
		_lamp.hide()
		_paint.set_shader_parameter("signals", lights)
		_glow.set_shader_parameter("signals", lights)
		_glow.set_shader_parameter("crumple", Vector4.ZERO)
		_glow.set_shader_parameter("roof_drop", 0.)
		_paint.set_shader_parameter("windshield", windshield)


func impact(power: float, crumple: Vector4, drop: float) -> void:
	if power >= .35:
		_hazard = maxf(_hazard, 1.13 + 1.11 * power)
		_glow.set_shader_parameter("crumple", crumple)
		_glow.set_shader_parameter("roof_drop", drop)


func apply(
	sky: RoadLight, state: Dictionary, delta: float, visible: bool, particles: bool, missing: bool
) -> void:
	tunnel = bool(state.get("_tunnel", false))
	var speed := Vector2(state.vx, state.vz).length()
	var dt := clampf(delta, 0., .1)
	# Warn when a tyre is flat or gone, even in rooms without full damage.
	var flat := int(state.get("flat", 0))
	var lost := int(state.get("lost", 0))
	burst = flat > 0 and int(state.get("burst", 0)) >= 120
	corner = lost if lost else (4 if missing else flat)
	var on_road: bool = state.get("air", 0.) <= 0. and state.get("fall", 0.) <= 0.
	scraping = smoothstep(5., 22., speed) if on_road and corner else 0.
	if not lost and not missing:
		scraping *= .82 if burst else .48
	_hazard = maxf(_hazard - dt, 0.)
	var steer := float(state.get("steer", 0.))
	var target := signf(steer) if absf(steer) > .46 else 0.
	_turn = move_toward(_turn, target, dt * (4.8 if target else 8.))
	var hazard: bool = _hazard > 0. or lost > 0 or flat > 0 or state.get("pit", 0) > 0
	var flash := posmod(sky.tick, 39) < 21
	var beams := sky.night or tunnel or sky.mist > .31 or sky.precipitation > .48
	var previous := lights
	lights = Vector3(float(beams), float(flash and (hazard or _turn < -.82)),
		float(flash and (hazard or _turn > .82)))
	if previous != lights:
		_paint.set_shader_parameter("signals", lights)
		_glow.set_shader_parameter("signals", lights)
	var braking := bool(state.get("braking", false))
	_lenses.visible = particles and (lights != Vector3.ZERO or braking)
	if _lenses.visible:
		_glow.set_shader_parameter("braking", float(braking))
	# Return last frame's cockpit beam to its car before the cameras pick
	# targets. A spectator may now be watching someone else.
	if _lamp.layers != _lenses.layers:
		_lamp.layers = _lenses.layers
	_lamp.visible = beams and visible and sky.beam(state.id) and state.get("fall", 0.) <= 0.
	_glass(sky, state, speed, dt, particles)


func light_road() -> void:
	# A cockpit hides the driver's own layer but still needs its road light.
	if _lamp and _lamp.visible:
		_lamp.layers = 1


func _glass(sky: RoadLight, state: Dictionary, speed: float, dt: float, particles: bool) -> void:
	var prev := windshield
	var ground := int(state.get("_surface", Surface.DRY))
	var splash := smoothstep(2., 12., speed)
	var wet := 0. if tunnel else sky.precipitation
	if ground == Surface.WATER:
		wet = maxf(wet, splash)
	_water = maxf(wet, _water - dt * .47)
	var dust := 0.
	if ground == Surface.MUD:
		dust = splash
	elif ground == Surface.SAND:
		dust = splash * .65
	_dust = move_toward(_dust, dust, dt * (3.9 if dust > _dust else .126 + .63 * wet))
	if not particles or (_water < .015 and _dust < .015):
		windshield = Vector4.ZERO
	else:
		# Dwell at the base between sweeps. Use race time so every lens sees
		# the same blade angle after a pause, reconnect or playback cut.
		var phase := posmod(sky.tick, 58) / 58.
		var stroke := .5 - .5 * cos(TAU * minf(phase / .852, 1.))
		windshield = Vector4(_water, _dust, stroke, posmod(sky.tick, 3600) / 60.)
	if prev != windshield:
		_paint.set_shader_parameter("windshield", windshield)
