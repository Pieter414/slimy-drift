extends RefCounted
## A circuit instance owns the lit environment. Never mutate the packed
## scene, another viewport's sky or the simulation's visibility distances.
const Pipeline := preload("res://client/render/pipeline.gd")
const PANORAMAS := "res://client/render/sky/%s.hdr"
const CITY := ["neon", "shibuya", "junction", "pasar"]
const FIRE := ["volcano", "caldera", "bromo"]
const SNOW := ["fuji", "swiss", "antarctic"]
const INDOOR := ["kitchen", "bedroom", "bath", "grocery"]
static var _pending: Array[Sky] = []
var _base: Environment
var _key: Transform3D
var _color: Color
var _power: float
var _specular: float
var _options := []
var _lit_sky: Sky
var _sky_level := -1


func _init(original: Environment, sun: DirectionalLight3D) -> void:
	_base = original
	_key = sun.transform
	_color = sun.light_color
	_power = sun.light_energy
	_specular = sun.light_specular


static func probe(id: String, night: bool) -> String:
	if id == "orbit":
		return "space"
	if id in FIRE:
		return "lava"
	if id in CITY:
		return "city"
	if id in INDOOR:
		return "studio"
	return "moon" if night else "day"


static func _grade(air: Environment, exposure: float, bloom: bool, night: bool) -> void:
	var linear := Pipeline.forward()
	air.tonemap_mode = Environment.TONE_MAPPER_AGX if linear else Environment.TONE_MAPPER_FILMIC
	air.tonemap_exposure = exposure if linear else 1.04
	air.tonemap_white = 3.8 if linear else 1.33
	air.tonemap_agx_contrast = 1.29
	air.glow_enabled = bloom
	air.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	air.glow_intensity = (.23 if night else .16) if linear else .13
	air.glow_hdr_threshold = (1.03 if night else 1.22) if linear else .91
	air.glow_hdr_scale = 1.15
	air.glow_hdr_luminance_cap = 5.
	air.glow_bloom = .0
	air.adjustment_enabled = true
	air.adjustment_saturation = 1.12 if linear else 1.04


static func _indirect(air: Environment, shadows: int, reflections: int, advanced: bool, studio := false) -> void:
	air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	air.ambient_light_sky_contribution = .48 if studio else .67
	air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if reflections else Environment.REFLECTION_SOURCE_DISABLED
	if not advanced:
		return
	# Tight ambient shadows for tyres and props. Reflected detail beyond
	# the screen comes from the convolved panorama, even with SSR off.
	air.ssao_enabled = shadows > 0
	air.ssao_radius = .64 if studio else 1.03
	air.ssao_intensity = 2.05 if shadows == 2 else 1.52
	air.ssao_power = 1.54
	air.ssao_detail = .71
	air.ssao_light_affect = .22
	air.ssao_sharpness = .93
	air.ssr_enabled = reflections == 2 and not studio
	air.ssr_max_steps = 44
	air.ssr_depth_tolerance = .22
	air.ssr_fade_in = .23
	air.ssr_fade_out = 2.35


static func _radiance(sky: Sky, level: int) -> void:
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = [Sky.RADIANCE_SIZE_64, Sky.RADIANCE_SIZE_128, Sky.RADIANCE_SIZE_256][level]
	keep_until_draw(sky)


static func keep_until_draw(sky: Sky) -> void:
	# GLES3 queues newly configured skies until the next draw. Cancelling a
	# load or toggling the style twice before that draw can orphan both GL
	# radiance textures. Hold the resource only until the queue is drained.
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	if _pending.is_empty():
		RenderingServer.frame_post_draw.connect(_release_skies, CONNECT_ONE_SHOT)
	_pending.append(sky)


static func _release_skies() -> void:
	_pending.clear()


static func studio(base: Environment, profile: Node) -> Environment:
	if not profile.realistic():
		return base
	var air := base.duplicate() as Environment
	var panels := PanoramaSkyMaterial.new()
	panels.panorama = load(PANORAMAS % "studio")
	air.sky = Sky.new()
	air.sky.sky_material = panels
	_radiance(air.sky, mini(1, profile.quality))
	_indirect(air, profile.render_level(profile.shadows), profile.reflection_level(), Pipeline.advanced(profile), true)
	# Transparent turntables are composited onto the menus. Keep a clean
	# alpha edge, without the halo from a full-screen glow pass.
	_grade(air, 1.64, false, false)
	return air


func apply(node: WorldEnvironment, sun: DirectionalLight3D, id: String, profile: Node,
		level: int, shadows: int, reflections: int) -> bool:
	var options := [level, shadows, reflections, profile.bloom, profile.advanced_renderer] if profile.realistic() else [false]
	if _options == options:
		return false
	_options = options
	sun.transform = _key
	sun.light_color = _color
	sun.light_energy = _power
	sun.light_specular = _specular
	if not profile.realistic():
		node.environment = _base
		_lit_sky = null
		return true
	var air := _base.duplicate() as Environment
	var sky := _base.sky.sky_material as ShaderMaterial
	var night := bool(sky.get_shader_parameter("night"))
	var kind := probe(id, night)
	# The course and its palette are fixed for the life of this view. Keep
	# the filtered sky when only shadows, bloom or screen effects change.
	var tier := 2 if reflections == 2 else level
	if not _lit_sky or _sky_level != tier:
		_sky_level = tier
		_lit_sky = _base.sky.duplicate()
		var material := sky.duplicate() as ShaderMaterial
		material.set_shader_parameter("light_probe", load(PANORAMAS % kind))
		material.set_shader_parameter("image_lighting", true)
		material.set_shader_parameter("outdoors", kind in ["day", "moon", "lava"])
		_lit_sky.sky_material = material
		_radiance(_lit_sky, tier)
	air.sky = _lit_sky
	_indirect(air, shadows, reflections, Pipeline.advanced(profile))
	var exposure := 1.62 if night else 1.48
	if id in SNOW:
		exposure = 1.31
	if id in FIRE:
		exposure = 1.39
	_grade(air, exposure, profile.bloom, night)
	# Keep the authored tint. The sun, horizon glow and their specular
	# reflections share one bearing even in a reversed Workshop race.
	if kind != "studio":
		var direction: Vector3 = sky.get_shader_parameter("direction")
		sun.basis = Basis.looking_at(-direction, Vector3.UP)
	if night and not Pipeline.forward():
		# The LDR path clips the very bright parts of the skyline. Retain
		# enough of the authored fill to read a car facing away from the moon.
		air.ambient_light_sky_contribution = .48
		air.ambient_light_energy *= 1.47
	else:
		air.ambient_light_energy *= 1.55 if Pipeline.forward() else 1.29
	sun.light_energy *= 2.42 if Pipeline.forward() else 1.18
	sun.light_specular *= .4 if night else .75
	air.fog_aerial_perspective = .12 if night else .25
	air.fog_sun_scatter = .024 if night else .07
	node.environment = air
	return true
