extends PanelContainer
## A late arrival has no car input. The selected vehicle is always a camera
## target. Only the server can assign the director or accept a prediction.
const UI := preload("res://client/ui/widgets.gd")
const D := preload("res://client/game/disasters.gd")
const STAKES := [10, 25, 50]
var _director := false
var _index := 0
var _target := 0
var _title := UI.centered(UI.label("", 16, true, UI.MINT))
var _name := UI.centered(UI.label("", 18, true, UI.PAPER))
var _left: Button
var _right: Button
var _action: Button
var _wait := 0
var _locked_name := ""


func _ready() -> void:
	theme = UI.STYLE
	add_theme_stylebox_override("panel", UI.shape(Color(UI.NIGHT, .96), 18, 0, 8))
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	grow_vertical = GROW_DIRECTION_BEGIN
	grow_horizontal = GROW_DIRECTION_BOTH
	var strip := UI.row(8)
	add_child(strip)
	_left = _button(strip, "‹", _cycle.bind(-1), false)
	var center := UI.column(0)
	center.custom_minimum_size.x = 243
	strip.add_child(center)
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	center.add_child(_title)
	center.add_child(_name)
	_right = _button(strip, "›", _cycle.bind(1), false)
	_action = _button(strip, "Call", _choose, true)
	_action.custom_minimum_size.x = 125
	hide()


func _button(strip: Control, text: String, callback: Callable, primary: bool) -> Button:
	var b := UI.button(text, callback, "Primary" if primary else "Quiet", 48)
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size.x = 52
	b.add_theme_font_size_override("font_size", 18 if primary else 26)
	strip.add_child(b)
	return b


func _cycle(delta: int) -> void:
	if _left.visible:
		_index = posmod(_index + delta, D.IDS.size() if _director else STAKES.size())


func _choose() -> void:
	if not visible or _action.disabled or not _action.visible or Time.get_ticks_msec() < _wait:
		return
	_wait = Time.get_ticks_msec() + 700
	if _director:
		GameSession.direct(D.IDS[_index])
	else:
		_locked_name = _name.text
		GameSession.predict(_target, STAKES[_index])


func shortcut(event: InputEvent) -> bool:
	if not visible:
		return false
	var key: int = event.keycode if event is InputEventKey else -1
	var button: int = event.button_index if event is InputEventJoypadButton else -1
	if key == KEY_UP or button == JOY_BUTTON_DPAD_UP:
		_cycle(-1)
	elif key == KEY_DOWN or button == JOY_BUTTON_DPAD_DOWN:
		_cycle(1)
	elif key in [KEY_ENTER, KEY_SPACE] or button == JOY_BUTTON_A:
		_choose()
	else:
		return false
	return true


func sync(frame: Dictionary, watch: Control, target: int, driver_name: String) -> void:
	var data: Dictionary = frame.get("director", {})
	var pick := GameSession.prediction
	var owner: bool = data.get("id", 0) == GameSession.player_id
	if _director != owner:
		_director = owner
		_index = 0
		_wait = 0
	_target = target
	if not watch.visible or frame.phase != "racing" or GameSession.state != "in_room" or not GameSession.spectating:
		hide()
		return
	if not _director and pick.is_empty():
		if frame.time_ms >= 60_000 or frame.cars.size() < 2 or frame.cars.any(func(c): return c.finish_ms > 0):
			hide()
			return
	_left.visible = pick.is_empty()
	_right.visible = _left.visible
	_action.visible = _left.visible
	_action.disabled = Time.get_ticks_msec() < _wait
	var choice := "event" if _director else "stake"
	_left.accessibility_name = "Previous " + choice
	_right.accessibility_name = "Next " + choice
	if _director:
		var delay := maxi(0, ceili((data.ready - frame.tick) / 60.0))
		_title.text = "Race Director   ·   %d pts" % data.points
		_name.text = "%s  ·  %ds" % [D.NAMES[_index], D.SECONDS[_index]]
		_action.disabled = _action.disabled or delay > 0 or data.points < D.COST[_index]
		_action.text = "Wait %ds" % delay if delay else "Call · %d" % D.COST[_index]
		_action.tooltip_text = "Four seconds of warning. " + D.AVOID[_index] + "."
	elif not pick.is_empty():
		_title.text = "Picked " + _locked_name.left(15) if _locked_name else "Prediction locked"
		_name.text = "%d pts  ·  %d left" % [pick.stake, pick.points]
	else:
		_title.text = "Pick the winner   ·   %ds left" % ceili((60_000 - frame.time_ms) / 1000.0)
		_name.text = driver_name
		_action.text = "Pick · %d" % STAKES[_index]
		_action.tooltip_text = "Back this driver with your 100 room points. A win returns double. No cash value."
	show()
	var extent := get_combined_minimum_size()
	offset_bottom = watch.offset_top - 8
	offset_top = offset_bottom - extent.y
	offset_left = -extent.x * .5
	offset_right = extent.x * .5
