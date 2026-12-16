extends Control
## Each step is tied to completed work. A slow device keeps seeing the
## current stage if a shader compile or a resource upload blocks a frame.
signal cancel_requested

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const SLIME := preload("res://client/ui/art/mascot.svg")
const STARS := preload("res://client/ui/art/lagoon.svg")
const BOOT := preload("res://client/boot.png")
const TIPS := [
	"Tap the handbrake to slide. Hold it with a turn to spin.",
	"Countersteer to catch a slide. Letting go won’t stop it.",
	"Solo rivals match your top speed and acceleration.",
	"Missed the road? Recover at the last ring. The clock keeps running.",
	"Line up straight. Reach the target speed before the gap.",
	"Heavy cars get an extra push at the ramp.",
	"The jump sign turns green when you’re fast enough.",
	"Each car has its own horn. Try them in the Garage.",
	"A heavy car can shove a lighter rival off the road.",
	"Brake before the corner. On ice, lifting off barely slows you.",
	"Trust Fall swaps your jobs every 15 seconds. Let go before the countdown hits zero.",
	"A red jump sign means your suspension is about to meet the scenery.",
	"Fuel low? Stop on mint beside a ring. Hold the handbrake for two seconds.",
	"The horn is a rescue tool with Tow Rescue on. Honk again to let go.",
	"There are no guardrails. That complaint has been forwarded to the ocean.",
	"Try a different answer to a crash in Replay Studio’s What If?",
	"Your co-driver wants you to know that the cliff was not a shortcut.",
	"Lost the steering? In a shared car, check which buttons have your color.",
	"Open the Field Guide to see a rule in motion before you choose it.",
]
var _image: Texture2D
var _booting := false
var _name := ""
var _description := ""
var _tip := ""
var _progress := 0.0
var _stage := ""
var _time := 0.0
var _panel := UI.shape(UI.INK, 26, 4)
var _track := UI.shape(Color("574384"), 10)
var _fill := UI.shape(UI.HONEY, 10)
var _cancel: Button


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	_panel.border_color = Color("9372df")
	focus_mode = FOCUS_ALL
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cancel = UI.button("Cancel", cancel_requested.emit, "Quiet", 54)
	_cancel.name = "Cancel"
	_cancel.theme = UI.STYLE
	_cancel.size = Vector2(116, 54)
	_cancel.hide()
	add_child(_cancel)
	_cancel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 46)
	hide()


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


func begin(id: String, laps: int, model: String, allow_cancel := true) -> void:
	_booting = false
	_cancel.visible = allow_cancel
	var course: Dictionary = Data.route(id)
	_image = Data.preview(id)
	_name = course.name
	_description = "%.2f km   ·   %d %s   ·   %s" % [
		course.distance * 0.001, laps, "lap" if laps == 1 else "laps", Data.cars[model].name]
	_tip = TIPS.pick_random()
	_time = 0.0
	modulate.a = 1.0
	show()
	grab_focus()
	advance("Loading circuit", 0.09)


func lock_in() -> void:
	# Once the grid takes over, the normal race menu handles leaving.
	_cancel.hide()
	advance("Lining up the cars", 0.89)


func advance(message: String, fraction: float) -> void:
	_stage = message
	_progress = clampf(fraction, 0.0, 1.0)
	queue_redraw()


func _process(dt: float) -> void:
	if visible:
		_time += dt
		queue_redraw()


func _text(value: String, y: float, px: int, color: Color, bold := true) -> void:
	var font := UI.STYLE.get_font("font", "Heading") if bold else UI.STYLE.default_font
	var width := size.x - 46
	var actual := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if actual > width:
		px = floori(px * width / actual)
	draw_string(font, Vector2(23, y + px * 0.34), value, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)


func _draw() -> void:
	if _booting:
		draw_rect(Rect2(Vector2.ZERO, size), Color("241b48"))
		var span := Vector2.ONE * minf(size.x, size.y)
		draw_texture_rect(BOOT, Rect2((size - span) * 0.5, span), false)
		if not _stage.is_empty():
			_text(_stage, size.y * .91, 25, UI.HONEY)
		return
	if not _image:
		return
	var portrait := size.y > size.x
	var mid := size * 0.5
	var w := minf(656, size.x - 86)
	var h := w * 0.45
	var top := mid.y - h * 0.5 - 55
	var left := mid.x - w * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), Color("241b48"))
	draw_texture_rect(STARS, Rect2(Vector2.ZERO, size), false, Color(0.85, 0.8, 1, 0.26))
	for edge in [0, 1]:
		for i in range(-2, ceili(size.x / 36.0) + 2):
			var offset := fmod(_time * 24, 72) * (1 if edge == 0 else -1)
			var y := -14.0 if edge == 0 else size.y - 58
			draw_rect(Rect2(i * 36 + offset, y + 36 * posmod(i, 2), 36, 36), Color(1, 1, 1, 0.06))
	_text(_name, top - 57, 42 if portrait else 48, UI.PAPER)
	var image_rect := Rect2(left, top, w, h)
	draw_style_box(_panel, image_rect.grow(14))
	var crop := Rect2(0, 18, 720, 324)
	draw_texture_rect_region(_image, image_rect, crop)
	var bottom := top + h
	_text(_description, bottom + 46, 20 if portrait else 23, UI.PAPER)
	var y := bottom + 97
	draw_style_box(_track, Rect2(left, y, w, 15))
	draw_style_box(_fill, Rect2(left, y, w * _progress, 15))
	var axle := Vector2(left + w * _progress, y + 6 + sin(_time * 9) * 3)
	draw_texture_rect(SLIME, Rect2(axle - Vector2(38, 24), Vector2(76, 44)), false)
	_text(_stage + ".".repeat(1 + int(_time * 3) % 3), y + 53, 25, UI.HONEY)
	_text(_tip, y + 93, 19, UI.PAPER, false)
