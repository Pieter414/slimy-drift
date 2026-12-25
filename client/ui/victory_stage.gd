extends Control
## The camera fits each model to its step in screen space. The simulation and the
## racetrack are never touched. A hidden page has no rendering or animation work.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Vehicle := preload("res://client/vehicles/vehicle.gd")
const METALS := [UI.HONEY, Color("c5dcff"), Color("ff9972")]
const CENTERS := [.50, .18, .82]
const RISE := [1., .47, 0.]
const VIEW_WIDTH := 18.
const GLOW := Color("51329a")
const STAND := Color("31254e")
const SOLE := Color("150f2b")

var rows := []
var clock := 0.
var title := "PODIUM"
var compact := false
var celebrating := false
var _view: SubViewport
var _holder: SubViewportContainer
var _camera: Camera3D
var _cars: Array[Vehicle] = []
var _steps: Array[Node3D] = []
var _feet: Array[Vector2] = []
var _labels := {}
var _background := UI.shape(UI.NIGHT, 17)
var _plinths := [UI.shape(METALS[0], 10), UI.shape(METALS[1], 10), UI.shape(METALS[2], 10)]
var _font := UI.STYLE.get_font("font", "Heading")
var _trophy := UI.icon("trophy")


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	accessibility_name = title
	for row in rows:
		accessibility_name += "   %s   %s" % [row.name, Data.format_time(row.time_ms)]
	resized.connect(_layout)
	visibility_changed.connect(_visibility)
	_visibility()


func _visibility() -> void:
	var active := is_visible_in_tree() and not rows.is_empty()
	set_process(active and (not _view or not Profile.reduced_motion))
	if _view:
		if not active:
			_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		else:
			_view.render_target_update_mode = SubViewport.UPDATE_ONCE if Profile.reduced_motion else SubViewport.UPDATE_WHEN_VISIBLE
	if active:
		queue_redraw()


func _build() -> void:
	_holder = SubViewportContainer.new()
	_holder.stretch = true
	_holder.mouse_filter = MOUSE_FILTER_IGNORE
	_holder.texture_filter = TEXTURE_FILTER_LINEAR
	add_child(_holder)
	_view = SubViewport.new()
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.gui_disable_input = true
	_holder.add_child(_view)
	var world := Node3D.new()
	world.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_view.add_child(world)
	_camera = Camera3D.new()
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = VIEW_WIDTH
	_camera.position = Vector3(0, 4.75, 16)
	_camera.environment = Environment.new()
	_camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_camera.environment.ambient_light_color = Color("fff0ff")
	_camera.environment.ambient_light_energy = .64
	_camera.environment.background_mode = Environment.BG_COLOR
	_camera.environment.background_color = Color.TRANSPARENT
	_camera.environment = preload("res://client/render/lighting.gd").studio(_camera.environment, Profile)
	world.add_child(_camera)
	_camera.look_at(Vector3.ZERO)
	for side in [-1, 1]:
		var lamp := DirectionalLight3D.new()
		lamp.light_color = Color("fff2d8") if side < 0 else Color("c1c4ff")
		lamp.light_energy = .76 if side < 0 else .55
		lamp.rotation_degrees = Vector3(-52, 56, 0) if side < 0 else Vector3(-30, -134, 0)
		world.add_child(lamp)
	for i in rows.size():
		var row: Dictionary = rows[i]
		var step := Node3D.new()
		_steps.append(step)
		world.add_child(step)
		_disc(step, 1., -.095, .06, SOLE)
		_disc(step, 1., -.05, .046, METALS[i])
		_disc(step, .99, -.02, .033, STAND)
		_disc(step, .94, -.005, .011, GLOW)
		_disc(step, .90, .002, .009, STAND)
		var car := Vehicle.new()
		step.add_child(car)
		_cars.append(car)
		car.setup(row.car, Data.PAINTS[row.paint], true, row.style)
		car._paint.set_shader_parameter("reflection_quality", Profile.reflection_level())
		preload("res://client/world/surface_finish.gd").apply(step, Profile.realistic(), Profile.reflection_level())
	_layout()
	_pose(0.)
	_visibility()


func _disc(step: Node3D, radius: float, y: float, height: float, tint: Color) -> void:
	var plate := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.radial_segments = 40
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = height
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint
	disc.material = material
	plate.mesh = disc
	plate.position.y = y
	step.add_child(plate)


func _layout() -> void:
	if not _view or size.x < 1. or size.y < 1.:
		return
	# SubViewportContainer uses logical pixels. Downsample a sharper stage
	# on desktops while keeping the mobile and low quality buffers small.
	var density := 1. if Profile.handheld or Profile.quality == 0 else 2.
	_holder.size = size * density
	_holder.scale = Vector2.ONE / density
	var units := VIEW_WIDTH / size.x
	var radius := minf(size.x * (.42 if rows.size() == 1 else .149), (size.y - 106.) * .485)
	radius = maxf(1., radius)
	var floor_y := size.y - 86. - radius * .41
	if rows.size() == 1:
		floor_y = minf(floor_y, size.y * .58)
	_feet.clear()
	for i in _cars.size():
		var car := _cars[i]
		var x: float = size.x * (CENTERS[i] if rows.size() != 2 else (.71 if not i else .29))
		var y := floor_y - (float(RISE[i]) * size.y * .14 if rows.size() > 1 else 0.)
		_feet.append(Vector2(x, y + radius * .36))
		var slot := _steps[i]
		slot.position = _camera.basis * (Vector3(x - size.x * .5, size.y * .5 - y, 0.) * units)
		slot.scale = Vector3.ONE * (radius * units)
		var spec := car.car_spec()
		var half := maxf(-spec.nose, spec.tail)
		var height := maxf(car.tag_height(), car._body.mesh.get_aabb().end.y)
		var envelope := sqrt(half * half + .96)
		var clearance := (y - 29.) / (radius * (height + .35 * half + .22))
		car.scale = Vector3.ONE * maxf(.05, minf(1.05 / envelope, clearance))
	if Profile.reduced_motion and is_visible_in_tree():
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _process(dt: float) -> void:
	if not _view:
		_build()
	if Profile.reduced_motion:
		return
	clock += dt
	_pose(dt)
	queue_redraw()


func _pose(dt: float) -> void:
	for i in _cars.size():
		var car := _cars[i]
		var side := -1. if i != 1 else 1.
		car.rotation.y = PI + side * (.72 + .18 * sin(clock * 1.2 + i * 2.))
		var phase := fposmod(clock + i * .28, 3.15)
		var hop := clampf((phase - .31) * 2.8, 0., 1.)
		var height := 4. * hop * (1. - hop) * (.11 if not i else .047)
		if height == 0. and car.position.y > .01:
			car.landing(.56 if not i else .32)
		car.position.y = .01 + height
		car.animate(dt, 0., .2 * sin(clock * 2.2), .12 * sin(clock * 3. + i), -height, false)


func _text(pos: Vector2, value: String, width: float, px: int, color: Color) -> void:
	# Fit a caption on resize only. A pair or trio can have three long names.
	var cache_key := value + str(px)
	if cache_key not in _labels or _labels[cache_key].width != width:
		var caption := value
		while px > 14 and _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			px -= 1
		while caption.length() > 2 and _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			caption = caption.left(-2) + "…"
		_labels[cache_key] = {"text": caption, "size_px": px, "width": width}
	var label: Dictionary = _labels[cache_key]
	draw_string(_font, pos - Vector2(width * .5, 0), label.text, HORIZONTAL_ALIGNMENT_CENTER, width, label.size_px, color)


func _draw() -> void:
	if size.x < 60. or size.y < 100.:
		return
	draw_style_box(_background, Rect2(Vector2.ZERO, size))
	var center := Vector2(size.x * .5, size.y * .48)
	if rows.is_empty():
		_text(center, "NO FINISHERS", size.x - 20., 22, UI.HONEY)
		return
	for sign_x in [-1., 1.]:
		var origin := Vector2(center.x + sign_x * size.x * .42, 4.)
		var beam := Vector2(-sign_x * size.x * .35, size.y * .82)
		draw_colored_polygon(PackedVector2Array([origin, origin + beam + Vector2(53, 0), origin + beam - Vector2(53, 0)]), Color(GLOW, .27))
		for column in 3:
			for y in 2:
				var pos := Vector2(16 + column * 9., 15. + y * 9.)
				if sign_x > 0:
					pos.x = size.x - pos.x - 7.
				draw_rect(Rect2(pos, Vector2(7., 7.)), UI.MINT if (column + y) % 2 else UI.PURPLE)
	if Profile.effects and not Profile.reduced_motion:
		_confetti(size.y - 66.)
	_text(Vector2(center.x, 30.), title, size.x - 94., 17, UI.MINT if not celebrating else UI.HONEY)
	for i in _feet.size():
		var foot := _feet[i]
		var seat: Dictionary = rows[i]
		var width := size.x * (.85 if rows.size() == 1 else (.38 if rows.size() == 2 else .29))
		var top := foot.y + 8.
		var bottom := size.y - 12.
		# Keep the plate on the front of the plinth, even on squat viewports.
		if rows.size() == 1:
			top = minf(top, size.y - 82.)
		draw_style_box(_plinths[i], Rect2(foot.x - .5 * width, top, width, bottom - top))
		var mid := (top + bottom) * .5
		var show_time := bottom - top >= 65.
		var line := 22. if bottom - top >= 85. else 19.
		var base := mid + 6. - (0. if show_time else line * .5)
		if not i and show_time:
			draw_texture_rect(_trophy, Rect2(foot.x - 9., base - line - 14., 18., 18.), false, UI.INK)
		else:
			_text(Vector2(foot.x, base + (line if not show_time else 0.) - line), "#%d" % (i + 1), 58., 17, UI.INK)
		_text(Vector2(foot.x, base + (0. if show_time else line)), seat.name, width - 8., 18, UI.INK)
		if show_time:
			_text(Vector2(foot.x, base + line), Data.format_time(seat.time_ms), width - 8., 16, UI.INK)


func _confetti(base: float) -> void:
	for i in (24 if compact else 46):
		var point := Vector2(fposmod(i * 173. + sin(i + clock) * 11., size.x - 30.) + 15.,
			fposmod(i * 109. + clock * (26 + i % 44), base - 33.) + 36.)
		var line := Vector2(3., 5.).rotated(i + clock * 3.)
		draw_line(point, point + line, Data.PAINTS[i % Data.PAINTS.size()], 3., true)
	for side in [-1., 1.]:
		var phase := fposmod(clock * .73 + side * .25, 1.)
		var center := Vector2(size.x * (.5 + side * .32), (base - 95.) * .4)
		var radius := 32. * (1. - (1. - phase) ** 2)
		for ray in 9:
			var direction := Vector2.RIGHT.rotated(ray * TAU / 9 + side * .12)
			var at := center + Vector2(0., 29. * phase * phase) + direction * radius
			var color := Color(UI.MINT if ray % 2 else UI.HONEY, 1. - phase)
			draw_line(at - direction * (2. + 6. * sin(phase * PI)), at, color, 2.8, true)
