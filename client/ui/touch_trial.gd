extends Control
## Route touches through the driving controller in a private test. This
## deliberately has no simulation, room, sound, recording or score hooks.
signal closed

const UI := preload("res://client/ui/widgets.gd")
const Controller := preload("res://client/driving/controller.gd")
const INK := Color("180f30")
const STOP := Color("ff8c77")
const CHASSIS := [
	Vector2(-32, -70), Vector2(32, -70), Vector2(42, -55),
	Vector2(42, 48), Vector2(32, 64), Vector2(-32, 64),
	Vector2(-42, 48), Vector2(-42, -55),
]
var pad := Controller.new()
var _top := PanelContainer.new()
var _readings := PanelContainer.new()
var _steer: Label
var _pedals: Label
var _drift: Label
var _gear: Label
var _feedback := UI.centered(UI.label("", 23, true, UI.HONEY))
var _flash := 0.
var _notice := ""
var _roll := 0.
var _position := Vector2.ZERO
var _focus: Button


func _ready() -> void:
	name = "TouchTrial"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	pad.rehearsal = true
	pad.honk.connect(_signal_action.bind("Honk!"))
	pad.recover.connect(_signal_action.bind("Recover"))
	add_child(pad)
	pad.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_top)
	_top.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 22, 0, 16))
	var bar := UI.row(12)
	_top.add_child(bar)
	var title := UI.column(2)
	bar.add_child(UI.expand(title))
	title.add_child(UI.label("Try your controls", 25, true))
	var hint := "Press several controls together. Hold the open road to drift."
	if not Profile.has_touch_controls():
		hint = "Touch is off in races. Set Touch controls to On in Mobile to use this layout."
	title.add_child(UI.label(hint, 17, false, UI.SUBTLE))
	_focus = UI.button("Back to edit", close, "Primary", 56)
	_focus.custom_minimum_size.x = 170
	_focus.name = "BackToEdit"
	bar.add_child(_focus)
	_readings.add_theme_stylebox_override("panel", UI.shape(INK, 18, 0, 12))
	add_child(_readings)
	var row := UI.row(8)
	_readings.add_child(row)
	_steer = _meter(row, UI.MINT)
	_pedals = _meter(row, UI.HONEY)
	_drift = _meter(row, UI.PAPER)
	_gear = _meter(row, UI.PAPER)
	_gear.visible = Profile.transmission != 0
	add_child(_feedback)
	_feedback.mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()
	_focus.grab_focus()


func _meter(row: HBoxContainer, tint: Color) -> Label:
	var label := UI.centered(UI.label("", 20, true, tint))
	label.custom_minimum_size.x = 166
	row.add_child(UI.expand(label))
	return label


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	_top.size = Vector2(minf(size.x - safe.x - safe.z, 1120), 94)
	_top.position = Vector2((size.x - _top.size.x) * .5, safe.y)
	_readings.size = Vector2(736 if Profile.transmission else 560, 54)
	_readings.position = Vector2((size.x - _readings.size.x) * .5, _top.position.y + _top.size.y + 16)
	_position = Vector2(size.x * .5, size.y * .57)
	_feedback.size = Vector2(292, 45)
	_feedback.position = _position + Vector2(-146, 112)
	queue_redraw()


func _signal_action(text: String) -> void:
	_notice = text
	_flash = .85


func _physics_process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	var previous := pad.axes
	var handbrake := pad.drifting
	pad.poll()
	_flash = maxf(_flash - dt, 0.)
	var count := pad._touches.size()
	var active := "" if count == 0 else ("1 touch" if count == 1 else "%d touches" % count)
	_feedback.text = _notice if _flash > 0 else active
	var steer := roundi(pad.axes.x * 100)
	var pedal := roundi(pad.axes.y * 100)
	_steer.text = "Straight" if not steer else "%s %d%%" % ["Left" if steer < 0 else "Right", absi(steer)]
	_pedals.text = "Coasting" if not pedal else "%s %d%%" % ["Brake" if pedal < 0 else "Gas", absi(pedal)]
	_drift.text = "Drift ON" if pad.drifting else "Drift off"
	_gear.text = "Gear %d / 5" % pad._gear
	if absf(pad.axes.y) > 0 or previous != pad.axes or handbrake != pad.drifting:
		_roll = fposmod(_roll + dt * pad.axes.y * 185., 72.)
		queue_redraw()


func _draw() -> void:
	var place := _position + Vector2(pad.axes.x * 48, 0)
	var turn := pad.axes.x * (.56 if pad.drifting else .22)
	for sign_x in [-1, 1]:
		for i in 5:
			var mark := _position + Vector2(sign_x * 139, (i - 2) * 72. + _roll - 36.)
			draw_line(mark, mark + Vector2(0, 28), Color(UI.MINT, .46), 5)
	draw_set_transform(place, turn)
	if pad.drifting:
		for x in [-37, 37]:
			draw_line(Vector2(x, 32), Vector2(x + pad.axes.x * 68, 135), Color(INK, .78), 15, true)
	draw_circle(Vector2(2, 8), 66, Color(INK, .75))
	for x in [-39, 39]:
		draw_rect(Rect2(x - 9, 22, 18, 35), INK)
		draw_set_transform(place + Vector2(x, -40).rotated(turn), turn + pad.axes.x * .55)
		draw_rect(Rect2(-9, -18, 18, 36), INK)
		draw_set_transform(place, turn)
	draw_colored_polygon(PackedVector2Array(CHASSIS), UI.HONEY)
	draw_rect(Rect2(-9, -70, 18, 134), UI.PAPER)
	draw_rect(Rect2(-32, -35, 64, 61), UI.INK)
	draw_rect(Rect2(-28, -31, 56, 18), Color("93ddfd"))
	draw_rect(Rect2(-44, 44, 88, 10), INK)
	for x in [-23, 23]:
		draw_rect(Rect2(x - 9, -65, 18, 10), UI.PAPER)
		draw_rect(Rect2(x - 9, 55, 18, 8), STOP if pad.axes.y < 0 else Color("bf4873"))
	draw_circle(Vector2(0, 2), 24, INK)
	draw_circle(Vector2(0, 0), 21, UI.MINT)
	draw_circle(Vector2(-8, -3), 3, UI.INK)
	draw_circle(Vector2(8, -3), 3, UI.INK)
	draw_arc(Vector2(0, 2), 8, .35, PI - .35, 12, UI.INK, 3, true)
	draw_set_transform(Vector2.ZERO)


func close() -> void:
	if is_queued_for_deletion():
		return
	pad.enable(false)
	hide()
	queue_free()
	closed.emit()
