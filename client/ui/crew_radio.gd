extends Control
## Shared crews only. Send four fixed calls on the private team channel.
## The server announces the handoff before it changes action ownership.
const UI := preload("res://client/ui/widgets.gd")
const Crew := preload("res://client/game/crew.gd")
const Session := preload("res://client/network/game_session.gd")
const Layout := preload("res://client/driving/touch_layout.gd")
const WORDS := ["left", "go", "brake", "right"]
const TITLES := ["Left!", "Go!", "Brake!", "Right!"]
const ARROW := preload("res://client/ui/art/arrow.svg")
const STICK_ANGLES := [180.0, -90.0, 90.0, 0.0]
const SHORTCUTS := [
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_I, KEY_J, KEY_K, KEY_L,
]
const DARK := Color(0.11, 0.075, 0.23, 0.92)
const TINTS := [UI.HONEY, UI.MINT, Color("ff907f"), UI.HONEY]
var _keys: Array[int] = []
var _session: Session
var _buttons: Array[Button] = []
var _banner := Label.new()
var _swap := Label.new()
var _mic := false
var _touch := false
var _on_pad := false
var _team := {}
var _next_mask := 0
var _swap_count := 0
var _stick := Vector2.ZERO
var _latched := false
var _called := -1
var _flash: Tween


func _ready() -> void:
	theme = UI.STYLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_on_pad = not Input.get_connected_joypads().is_empty()
	for i in WORDS.size():
		var button := UI.button("", _send.bind(i), "", 0)
		button.name = WORDS[i].capitalize()
		button.focus_mode = Control.FOCUS_NONE
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.accessibility_name = "Ask crew to " + WORDS[i]
		button.add_theme_stylebox_override("hover", UI.shape(UI.PURPLE, 14))
		button.add_theme_stylebox_override("pressed", UI.shape(UI.INK, 14))
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_color_override("font_pressed_color", Color.WHITE)
		# Web has no system font fallback for the four direction glyphs.
		var arrow := Sprite2D.new()
		arrow.name = "Direction"
		arrow.texture = ARROW
		arrow.scale = Vector2.ONE * 0.73
		arrow.rotation_degrees = STICK_ANGLES[i]
		button.add_child(arrow)
		button.hide()
		add_child(button)
		_buttons.append(button)
	for label in [_banner, _swap]:
		label.theme_type_variation = &"Heading"
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_constant_override("line_spacing", -2)
		label.add_theme_color_override("font_color", UI.INK)
		label.accessibility_live = AccessibilityServer.LIVE_POLITE
		label.clip_text = true
		label.hide()
		add_child(UI.centered(label))
	_swap.name = "Swap"
	_swap.add_theme_stylebox_override("normal", UI.shape(UI.HONEY, 14, 3))
	_banner.name = "Callout"
	Profile.changed.connect(_layout)
	resized.connect(_layout)
	_layout()
	hide()


func setup(session: Session = null) -> void:
	if _session:
		_session.callout_received.disconnect(_receive)
		_session.state_changed.disconnect(_roles)
	_session = session if session else GameSession
	_session.callout_received.connect(_receive)
	_session.state_changed.connect(_roles)
	_roles()


func _roles() -> void:
	_team.clear()
	var team := _session.team_id()
	var seats := []
	for member in _session.players:
		if member.get("team", member.id) == team:
			_team[member.id] = member.name
			seats.append(member.duplicate())
	_team = Crew.distinct_names(_team)
	# Match server/crew.go even with a disconnected team member. Rotate
	# the original masks first, then distribute the unclaimed controls.
	_next_mask = 0
	_swap_count = 0
	if seats.size() < 2:
		return
	seats.sort_custom(func(a, b): return a.id < b.id)
	var first: int = seats.front().controls
	for i in seats.size():
		seats[i].controls = seats[i + 1].controls if i + 1 < seats.size() else first
	_next_mask = Crew.effective(seats, _session.player_id)


func _layout() -> void:
	if _buttons.is_empty():
		return
	_keys.clear()
	for key in SHORTCUTS:
		if not Profile.keys.values().has(key):
			_keys.append(key)
			if _keys.size() == WORDS.size():
				break
	_touch = Profile.has_touch_controls()
	var safe := Profile.safe_insets(self)
	var left := safe.x
	var right := size.x - safe.z
	var bottom := size.y - safe.w - 17
	if _touch:
		var pads := Layout.touch_bounds(size, safe, Profile.mobile_control, Profile.touch_inset)
		left = pads[0].end.x + 9
		right = pads[1].position.x - 9
		bottom = pads[0].end.y
	var width := minf(right - left, 360 if _touch else 435)
	var h := 55 if _touch else 34
	var w := (width - 24) / 4
	for i in _buttons.size():
		var button := _buttons[i]
		button.add_theme_font_size_override("font_size", 17 if _touch else 15)
		button.position = Vector2((left + right - width) * 0.5 + i * (w + 8), bottom - h).round()
		button.size = Vector2(w, h).round()
	var space := clampf(size.x - safe.x - safe.z - 732, 260, 438)
	for label in [_swap, _banner]:
		label.add_theme_font_size_override("font_size", 17 if space < 350 else 19)
		label.size.x = space if label == _swap else minf(space, 308)
		label.position.x = (size.x - label.size.x) * 0.5
		label.position.y = safe.y + (122 if _touch else 114)
	_banner.size.y = 40
	if _swap.visible:
		_swap_count = 0
		_banner.position.y = _swap.position.y + _swap.size.y + 8
	_style_buttons()


func _style_buttons() -> void:
	for i in _buttons.size():
		var button := _buttons[i]
		var active := _called == i
		var arrow: Sprite2D = button.get_node("Direction")
		arrow.visible = _on_pad and not _touch
		if arrow.visible:
			button.text = "RS      " + TITLES[i]
			var font := button.get_theme_font("font")
			var pixels := button.get_theme_font_size("font_size")
			var rs := font.get_string_size("RS", HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
			var title := font.get_string_size(TITLES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
			arrow.position = ((button.size + Vector2(rs - title, 0)) * 0.5).round()
			arrow.modulate = UI.INK if active else TINTS[i]
		else:
			button.text = ("" if _touch else OS.get_keycode_string(_keys[i]) + "   ") + TITLES[i]
		button.add_theme_stylebox_override("normal", UI.shape(TINTS[i] if active else DARK, 14))
		button.add_theme_color_override("font_color", UI.INK if active else TINTS[i])


func _show_controls(active: bool) -> void:
	if active == _mic:
		return
	_mic = active
	for button in _buttons:
		button.visible = active
	if not active:
		_stick = Vector2.ZERO
		_latched = false
		if _flash:
			_flash.kill()
		_end_call()


func update_driver(driver: Dictionary, frame: Dictionary, enabled: bool) -> void:
	var live: bool = (
		enabled and driver.finish_ms == 0 and frame.phase in ["countdown", "racing"]
		and _session.state == "in_room" and not _session.spectating and _team.size() > 1
	)
	_show_controls(live)
	visible = live
	if not live:
		_clear_swap()
		return
	var count := _seconds(driver, frame)
	if count > 0 and count != _swap_count:
		_announce(count, ["Take " + ("all controls" if _next_mask == Crew.ALL else Crew.label(_next_mask))])
	elif not count and _swap.visible:
		_clear_swap()


func update_local(driver: Dictionary, frame: Dictionary, enabled: bool, labels: Array) -> void:
	_show_controls(false)
	var count := _seconds(driver, frame) if enabled else 0
	visible = count > 0 and not labels.is_empty()
	if not visible:
		_clear_swap()
		return
	if count != _swap_count:
		_announce(count, labels)


func _seconds(driver: Dictionary, frame: Dictionary) -> int:
	var switch_at := int(driver.get("swap_tick", 0))
	return maxi(0, ceili((switch_at - frame.tick) / 60.0))


func _announce(count: int, labels: Array) -> void:
	_swap_count = count
	var heading := "Hot Swap  %ds" % count
	var next := "\n".join(labels)
	var line := heading + "   ·   " + next
	var font := _swap.get_theme_font("font")
	var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, _swap.get_theme_font_size("font_size")).x
	if labels.size() == 1 and width < _swap.size.x - 14:
		_swap.text = line
		_swap.size.y = 41
	else:
		_swap.text = heading + "\n" + next
		_swap.size.y = 20 + (1 + labels.size()) * 23
	_swap.show()
	_banner.position.y = _swap.position.y + _swap.size.y + 8


func _clear_swap() -> void:
	_swap_count = 0
	_swap.hide()
	_banner.position.y = _swap.position.y


func _input(event: InputEvent) -> void:
	if not _mic or not is_visible_in_tree():
		return
	var index := -1
	if event is InputEventKey and event.pressed and not event.echo:
		_use_pad(false)
		if not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
			index = _keys.find(event.keycode)
	elif event is InputEventJoypadMotion:
		if event.axis not in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
			return
		var horizontal: bool = event.axis == JOY_AXIS_RIGHT_X
		if horizontal:
			_stick.x = event.axis_value
		else:
			_stick.y = event.axis_value
		if _latched:
			if _stick.length_squared() < 0.16:
				_latched = false
		elif absf(event.axis_value) > 0.73:
			_use_pad(true)
			_latched = true
			if horizontal:
				index = 0 if event.axis_value < 0 else 3
			else:
				index = 1 if event.axis_value < 0 else 2
	elif (
		(event is InputEventScreenTouch and event.pressed and not event.canceled)
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	):
		var point := make_canvas_position_local(event.position)
		for i in _buttons.size():
			if _buttons[i].get_rect().has_point(point):
				index = i
				break
	if index >= 0:
		get_viewport().set_input_as_handled()
		_send(index)


func _use_pad(enabled: bool) -> void:
	if _on_pad != enabled:
		_on_pad = enabled
		_style_buttons()


func _send(index: int) -> void:
	if _mic:
		_session.callout(WORDS[index])


func _receive(id: int, word: String) -> void:
	if not _mic or not _team.has(id) or word not in WORDS:
		return
	if _flash:
		_flash.kill()
	_called = WORDS.find(word)
	_style_buttons()
	var who: String = "You" if id == _session.player_id else _team[id]
	_banner.text = "%s   ·   %s" % [who.left(13), TITLES[_called].to_upper()]
	_banner.add_theme_stylebox_override("normal", UI.shape(TINTS[_called], 14, 3))
	_banner.modulate.a = 1.0
	_banner.show()
	_flash = create_tween()
	_flash.tween_interval(1.15)
	_flash.tween_property(_banner, "modulate:a", 0.0, 0.22)
	_flash.tween_callback(_end_call)


func _end_call() -> void:
	_called = -1
	_style_buttons()
	_banner.hide()
