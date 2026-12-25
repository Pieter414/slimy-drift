extends Control
## Race-only weather. Every camera, including the mirrors, sees the same
## particles from its own position. Simulation and grip stay in DriveModel.

const DriveModel := preload("res://client/driving/drive_model.gd")
const Rules := preload("res://client/game/rules.gd")
const Lighting := preload("res://client/render/lighting.gd")
const View := preload("res://client/world/track_view.gd")
const STORM := preload("res://client/world/storm.gdshader")
const VEIL := preload("res://client/world/cloud_cover.gdshader")
const COUNTS := [0, 900, 1650, 2400]
enum { CLEAR, RAIN, SNOW, FOG, WIND }

# Fog depth in metres, coverage of open sky and fractional key light.
const CLIMATE := [
	{},
	{"depth": 184., "cover": .70, "sun": .60, "day": Color("829cc5"), "night": Color("434773")},
	{"depth": 128., "cover": .79, "sun": .85, "day": Color("cae6fc"), "night": Color("8d9ac5")},
	{"depth": 74., "cover": .96, "sun": .62, "day": Color("ced9e6"), "night": Color("7c83aa")},
	{"depth": 350., "cover": .17, "sun": .94, "day": Color("ffcf97"), "night": Color("a98599")},
]

var _sky: WorldEnvironment
var _sun: DirectionalLight3D
var _clouds: MeshInstance3D
var _cover: ShaderMaterial
var _original_cover: Material
var _surface: MeshInstance3D
var _original_road: Material
var _road: ShaderMaterial
var _original: Environment
var _air: Environment
var _sun_color: Color
var _sun_energy: float
var _states: Array[Dictionary] = []
var _drops: MultiMeshInstance3D
var _storm: ShaderMaterial
var _last := -1
var _mix := -1.
var _mods := Rules.WEATHER
var _timeline := 0
var _blackout := false
var _sky_at_start: Sky
var _after_dark: Sky
var _view: View
var _before := CLEAR


func setup(circuit: Node3D, mods := Rules.WEATHER) -> void:
	_restore()
	_timeline = int(circuit.get_meta(&"timeline", 0))
	_mods = mods | (Rules.WEATHER if _timeline else 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky = circuit.get_node_or_null("Scenery/Sky")
	_sun = circuit.get_node_or_null("Scenery/KeyLight")
	_clouds = circuit.get_node_or_null("Scenery/Clouds/Skyline")
	_surface = circuit.get_node_or_null("Scenery/Surface")
	if _surface and _surface.get_active_material(0) is ShaderMaterial:
		_original_road = _surface.material_override
		_road = _surface.get_active_material(0).duplicate()
		_surface.material_override = _road
	if _sky and _sun and _sky.environment:
		_view = circuit.get_node("Scenery")
		_view.lighting_changed.connect(_lighting)
		_lighting()
		if _clouds:
			_original_cover = _clouds.material_override
			_cover = ShaderMaterial.new()
			_cover.shader = VEIL
			_clouds.material_override = _cover
	_build_storm(circuit)
	tick(-540, 0.)


## A live style change swaps the base lighting. Reapply the exact same
## blend and incident without moving the race clock or restarting particles.
func _lighting() -> void:
	_original = _sky.environment
	_sun_color = _sun.light_color
	_sun_energy = _sun.light_energy
	_air = _original.duplicate()
	_sky.environment = _air
	if _sky_at_start != _air.sky:
		_after_dark = null
	_sky_at_start = _air.sky
	if not _after_dark and _mods & (Rules.NIGHT | Rules.DIRECTOR) and _air.sky and _air.sky.sky_material is ShaderMaterial:
		_after_dark = _air.sky.duplicate()
		var sky_fx := _air.sky.sky_material.duplicate() as ShaderMaterial
		sky_fx.set_shader_parameter("night", true)
		sky_fx.set_shader_parameter("zenith", Color("161135"))
		sky_fx.set_shader_parameter("horizon", Color("564272"))
		sky_fx.set_shader_parameter("glow", Color("845780"))
		sky_fx.set_shader_parameter("disc", Color("c5ebff"))
		if sky_fx.get_shader_parameter("image_lighting"):
			var kind := Lighting.probe(_view.environment_id, true)
			sky_fx.set_shader_parameter("light_probe", load(Lighting.PANORAMAS % kind))
		_after_dark.sky_material = sky_fx
		Lighting.keep_until_draw(_after_dark)
	_states.clear()
	for phase in CLIMATE.size():
		_states.append(_climate(phase))
	if _last >= 0:
		_update_air(_before, _last, _mix)


func _climate(phase: int) -> Dictionary:
	if phase == CLEAR:
		return {
			"mist": _original.fog_light_color, "near": _original.fog_depth_begin,
			"far": _original.fog_depth_end, "cover": _original.fog_sky_affect,
			"fill": _original.ambient_light_color, "light": _sun_color, "energy": _sun_energy,
		}
	var row: Dictionary = CLIMATE[phase]
	var sky := _original.sky
	var night: bool = sky and sky.sky_material is ShaderMaterial and sky.sky_material.get_shader_parameter("night")
	var tint: Color = row.night if night else row.day
	return {
		"mist": _original.fog_light_color.lerp(tint, .84),
		"near": 5., "far": row.depth, "cover": row.cover,
		"fill": _original.ambient_light_color.lerp(tint, .27),
		"light": _sun_color.lerp(tint, .39), "energy": _sun_energy * row.sun,
	}


func _build_storm(circuit: Node3D) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = QuadMesh.new()
	batch.use_custom_data = true
	batch.instance_count = COUNTS.back()
	var rand := RandomNumberGenerator.new()
	rand.seed = 11251
	for i in batch.instance_count:
		var pos := Vector3(rand.randf() * 40., rand.randf() * 20., rand.randf() * 40.)
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
		batch.set_instance_custom_data(i, Color(rand.randf(), rand.randf(), rand.randf(), rand.randf()))
	_storm = ShaderMaterial.new()
	_storm.shader = STORM
	_drops = MultiMeshInstance3D.new()
	_drops.name = "Storm"
	_drops.multimesh = batch
	_drops.material_override = _storm
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Instances wrap around the eye in the vertex shader, including flyovers.
	_drops.custom_aabb = AABB(Vector3.ONE * -2000., Vector3.ONE * 4000.)
	circuit.add_child(_drops)


func tick(race_tick: int, _dt: float, incident := "") -> void:
	if not is_instance_valid(_drops):
		return
	# Match the grip curve exactly, including a cold start or replay seek.
	var phase := DriveModel.weather(race_tick, _timeline) if _mods & Rules.WEATHER else CLEAR
	var blend := DriveModel.weather_blend(race_tick) if _mods & Rules.WEATHER else 1.0
	if incident == "storm":
		phase = RAIN
		blend = 1.0
	var before := DriveModel.previous_weather(race_tick, _timeline)
	var dark := bool(_mods & Rules.NIGHT) or incident == "night"
	if phase != _last or before != _before or not is_equal_approx(blend, _mix) or _blackout != dark:
		_before = before
		_blackout = dark
		_last = phase
		_mix = blend
		_update_air(before, phase, blend)
		if _road:
			var wet := lerpf(float(before == RAIN), float(phase == RAIN), blend)
			var snow := lerpf(float(before == SNOW), float(phase == SNOW), blend)
			_road.set_shader_parameter("precipitation", Vector2(wet, snow))
		_storm.set_shader_parameter("previous", before)
		_storm.set_shader_parameter("phase", phase)
		_storm.set_shader_parameter("transition", blend)
	# Only the cosmetic emitters respond to the settings. Visibility and
	# grip still change with rain and fog for every driver in the room.
	var amount: int = COUNTS[Profile.particle_level()]
	_drops.visible = amount > 0 and (
		(blend > 0. and phase != CLEAR and phase != FOG)
		or (blend < 1. and before != CLEAR and before != FOG)
	)
	if _drops.multimesh.visible_instance_count != amount:
		_drops.multimesh.visible_instance_count = amount
	if not _drops.visible:
		return
	_storm.set_shader_parameter("seconds", race_tick / 60.)
	if phase == WIND or (before == WIND and blend < 1.):
		var wind := DriveModel.wind(race_tick)
		# Integrate DriveModel.wind analytically. Skipping to a replay frame
		# must not depend on how many render frames we have seen.
		var time := race_tick / 60.
		var shift := Vector2(-1.14 / 1.25 * cos(1.25 * time), .84 / .9 * sin(.9 * time)) * 8.
		_storm.set_shader_parameter("gust", Vector4(shift.x, shift.y, wind.x, wind.y))


func _update_air(before: int, phase: int, blend: float) -> void:
	if _states.is_empty() or not is_instance_valid(_sun):
		return
	var a := _states[before]
	var b := _states[phase]
	_air.fog_light_color = a.mist.lerp(b.mist, blend)
	_air.fog_depth_begin = lerpf(a.near, b.near, blend)
	_air.fog_depth_end = lerpf(a.far, b.far, blend)
	_air.fog_sky_affect = lerpf(a.cover, b.cover, blend)
	if _mods & Rules.FOG:
		_air.fog_depth_begin = 6.0
		_air.fog_depth_end = 32.0
		_air.fog_sky_affect = 0.97
	_air.sky = _after_dark if _blackout and _after_dark else _sky_at_start
	if _original.ambient_light_source == Environment.AMBIENT_SOURCE_SKY:
		# A heavy overcast softens reflections without regenerating the
		# radiance map on every frame. Leave race fog distances untouched.
		var cover := _air.fog_sky_affect
		_air.fog_aerial_perspective = _original.fog_aerial_perspective * (1. - cover)
		_air.fog_sun_scatter = _original.fog_sun_scatter * (1. - cover)
		_air.ambient_light_sky_contribution = _original.ambient_light_sky_contribution * (1. - .65 * cover)
		_air.ambient_light_energy = _original.ambient_light_energy * (.68 if _blackout else 1.) * (1. - .18 * cover)
	if _blackout:
		_air.fog_light_color = _air.fog_light_color.lerp(Color("332955"), .87)
	if _cover:
		_cover.set_shader_parameter("mist", Color(_air.fog_light_color, _air.fog_sky_affect))
	_air.ambient_light_color = a.fill.lerp(b.fill, blend)
	_sun.light_color = a.light.lerp(b.light, blend)
	_sun.light_energy = lerpf(a.energy, b.energy, blend)
	if _blackout:
		_air.ambient_light_color = _air.ambient_light_color.lerp(Color("606293"), .76)
		_sun.light_color = Color("90afff")
		_sun.light_energy *= .52


func _exit_tree() -> void:
	_restore()


func _restore() -> void:
	if is_instance_valid(_view):
		_view.lighting_changed.disconnect(_lighting)
		_view = null
	if is_instance_valid(_sky) and _air and _sky.environment == _air:
		_sky.environment = _original
		if is_instance_valid(_sun):
			_sun.light_color = _sun_color
			_sun.light_energy = _sun_energy
	if is_instance_valid(_drops):
		_drops.hide()
		_drops.queue_free()
	if is_instance_valid(_clouds) and _cover and _clouds.material_override == _cover:
		_clouds.material_override = _original_cover
	if is_instance_valid(_surface) and _road and _surface.material_override == _road:
		_surface.material_override = _original_road
	_road = null
	_original_road = null
	_states.clear()
	_cover = null
	_original_cover = null
	_air = null
	_sky_at_start = null
	_after_dark = null
	_blackout = false
	_original = null
	_last = -1
