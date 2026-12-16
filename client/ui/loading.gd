extends Control
## Each step is tied to completed work. A slow device keeps seeing the
## current stage if a shader compile or a resource upload blocks a frame.
signal cancel_requested

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const SLIME := preload("res://client/ui/art/mascot.svg")
const BOOT := preload("res://client/boot.png")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const TIPS := [
	"Tap the handbrake to slide. Hold it with a turn to spin.",
	"Countersteer to catch a slide. Letting go won’t stop it.",
	"Missed the road? Recover at the last ring. The clock keeps running.",
	"Each car has its own horn. Try them in the Garage.",
	"Your co-driver would like to point out that the cliff is not a shortcut.",
	"There are no guardrails. That complaint has been forwarded to the ocean.",
]
const MOD_TIPS := {
	Rules.FUEL: "Fuel low? Stop on mint beside a ring and hold the handbrake for two seconds.",
	Rules.TOW: "Tap your horn to rescue a stranded car. Honk again to let go.",
	Rules.BLOWOUT: "A damaged tire can burst at speed. Slow down and look for a pit.",
	Rules.WIND: "Watch the wind direction. Leave extra room on the downwind side.",
	Rules.BREAKAWAY: "Keep moving over a cracked road. The next car might need a different line.",
}
var _course: Dictionary
var _image: Texture2D
var _booting := false
var _event := ""
var _description := ""
var _tip := ""
var _progress := 0.0
var _stage := ""
var _time := 0.0
var _track := UI.shape(Color("524576"), 10)
var _fill := UI.shape(UI.HONEY, 10)
var _tag := UI.shape(UI.MINT, 10)
var _cancel: Button
var _safe := Vector4.ZERO
var _help := UI.icon("help")
var _title := UI.STYLE.get_font("font", "Heading")


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	focus_mode = FOCUS_ALL
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cancel = UI.button("Cancel", cancel_requested.emit, "Quiet", 54)
	_cancel.name = "Cancel"
	_cancel.theme = UI.STYLE
	_cancel.size = Vector2(116, 54)
	_cancel.hide()
	add_child(_cancel)
	resized.connect(_layout)
	_layout()
	hide()


func _layout() -> void:
	_safe = Profile.safe_insets(self)
	_cancel.position = Vector2(size.x - _safe.z - 152, _safe.y + 31)
	queue_redraw()


func warm_menu(caption := "") -> void:
	# Keep the launch art over the first renders of the garage's SubViewport.
	# A cold mobile renderer can otherwise show the menu with an empty stand.
	if DisplayServer.get_name() == "headless":
		return
	_booting = true
	_stage = caption
	show()
	for i in 3:
		await get_tree().process_frame
		if not _booting:
			return
	_booting = false
	hide()


func begin(id: String, laps: int, model: String, allow_cancel := true, event := "", mods := 0) -> void:
	_booting = false
	_cancel.visible = allow_cancel
	_course = Data.route(id, bool(mods & Rules.REVERSE))
	_image = Data.preview(id)
	_event = Events.title(event)
	_description = "%.2f km    /    %d %s    /    %s" % [
		_course.distance * .001, laps, "lap" if laps == 1 else "laps", Data.cars[model].name]
	if Events.platform(event):
		_description = "Arena    /    %s" % Data.cars[model].name
	elif mods & Rules.REVERSE:
		_description = "Reverse    /    " + _description
	_tip = _driving_tip(event, mods)
	_time = 0.0
	_progress = 0.0
	modulate.a = 1.0
	show()
	_layout()
	grab_focus()
	advance("Loading circuit", .03)


func _driving_tip(event: String, mods: int) -> String:
	if event:
		return Events.tip(event)
	var tips := []
	for bit: int in MOD_TIPS:
		if mods & bit:
			tips.append(MOD_TIPS[bit])
	if tips:
		return tips.pick_random()
	tips = TIPS.duplicate()
	if not _course.ramps.is_empty():
		tips.append("Line up straight. Reach the target speed before the gap.")
		tips.append("Heavy cars get an extra push at the ramp.")
		tips.append("The jump sign turns green when you’re fast enough.")
	if not mods & Rules.NO_BRAKES:
		tips.append("Brake before the corner. On ice, lifting off barely slows you.")
	return tips.pick_random()


func lock_in(ready := true) -> void:
	# Once the grid takes over, the normal race menu handles leaving.
	_cancel.hide()
	if ready:
		advance("Lining up the cars", 0.96)


func advance(message: String, fraction: float) -> void:
	_stage = message
	_progress = clampf(fraction, _progress, 1.0)
	queue_redraw()


func _process(dt: float) -> void:
	if visible and not _booting and not Profile.reduced_motion:
		_time += dt
		queue_redraw()


func _line(value: String, at: Vector2, px: int, color: Color, width: float,
		align := HORIZONTAL_ALIGNMENT_LEFT, bold := true) -> void:
	var font := _title if bold else UI.STYLE.default_font
	var w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var fit := mini(px, floori(px * width / maxf(1., w)))
	draw_string(font, at.round(), value, align, width, maxi(1, fit), color)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.NIGHT)
	if _booting:
		var span := Vector2.ONE * minf(size.x, size.y)
		draw_texture_rect(BOOT, Rect2((size - span) * .5, span), false)
		if not _stage.is_empty():
			_line(_stage, Vector2(0, size.y * .91), 25, UI.HONEY, size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	if not _image:
		return
	# Cover the full bleed without stretching a course on a tablet or ultrawide.
	var bottom := size.y - _safe.w - 211.
	var cover := Rect2(0., 0., size.x, bottom + 27.)
	var image_size := _image.get_size()
	var crop := cover.size / maxf(cover.size.x / image_size.x, cover.size.y / image_size.y)
	draw_texture_rect_region(_image, cover, Rect2((image_size - crop) * .5, crop))
	var top := maxf(30., bottom - 277.)
	var shade := PackedVector2Array([Vector2(0, top), Vector2(size.x, top), cover.end, Vector2(0, cover.end.y)])
	draw_polygon(shade, PackedColorArray([Color(UI.NIGHT, 0.), Color(UI.NIGHT, 0.), UI.NIGHT, UI.NIGHT]))
	draw_colored_polygon(PackedVector2Array([Vector2(0, bottom+22), Vector2(size.x, bottom-20),
		size, Vector2(0, size.y)]), UI.NIGHT)
	draw_line(Vector2(0, bottom + 22), Vector2(size.x, bottom - 20), UI.HONEY, 6., true)
	var room := size.x - _safe.x - _safe.z
	var width := minf(1320., room - 112.)
	var x := _safe.x + (room - width) * .5
	var event_width := 36. + _title.get_string_size(_event, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	var tag := Vector2(x, bottom - 174)
	draw_style_box(_tag, Rect2(tag, Vector2(event_width, 36.)))
	_line(_event, tag + Vector2(0, 25), 21, UI.NIGHT, event_width, HORIZONTAL_ALIGNMENT_CENTER)
	var title_pos := Vector2(x - 2., bottom - 65)
	_line(_course.name, title_pos + Vector2(0, 5), 72, UI.NIGHT, width)
	_line(_course.name, title_pos, 72, UI.PAPER, width)
	_line(_description, Vector2(x, bottom - 28), 23, UI.PAPER, width)
	# Match the driver's real progress. Only the mascot moves while a stage waits.
	var y := bottom + 82.
	draw_style_box(_track, Rect2(x, y, width, 15))
	draw_style_box(_fill, Rect2(x, y, width * _progress, 15))
	var bounce := absf(sin(_time * 3.6))
	var spin := smoothstep(.55, 1., fmod(_time * .62, 1.))
	draw_set_transform(Vector2(x + width * _progress, y - bounce * 13.), TAU * spin)
	draw_texture_rect(SLIME, Rect2(-40, -26, 80, 46), false)
	draw_set_transform(Vector2.ZERO)
	_line(_stage, Vector2(x, y + 56), 25, UI.PAPER, width - 115.)
	_line("%d%%" % roundi(_progress * 100.), Vector2(x, y + 56), 27, UI.HONEY, width, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_texture_rect(_help, Rect2(x, y+75., 25., 25.), false, UI.MINT)
	draw_multiline_string(UI.STYLE.default_font, Vector2(x + 35, y + 95), _tip,
		HORIZONTAL_ALIGNMENT_LEFT, width - 35., 20, 2, Color("e9e0fd"))
