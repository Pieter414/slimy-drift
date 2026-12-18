extends Control
## Private directions stay on the crew channel. Reactions go to the room.
## The server announces the handoff before it changes action ownership.
const UI := preload("res://client/ui/widgets.gd")
const Rules := preload("res://client/game/rules.gd")
const Crew := preload("res://client/game/crew.gd")
const Session := preload("res://client/network/game_session.gd")
const Layout := preload("res://client/driving/touch_layout.gd")
const WORDS := ["left", "go", "brake", "right"]
const EMOTES := ["laugh", "nice", "sorry", "foul"]
const LABELS := ["Haha", "Nice!", "Sorry", "Ref!"]
const TITLES := ["Left!", "Go!", "Brake!", "Right!"]
const ARROW := preload("res://client/ui/art/arrow.svg")
const STICK_ANGLES := [180.0, -90.0, 90.0, 0.0]
const SHORTCUTS := [
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, # Reserve both split keyboard layouts, including manual gear changes.
	# Even after twelve custom bindings there are always five free keys.
	KEY_I, KEY_J, KEY_O, KEY_P, KEY_U, KEY_T, KEY_Y, KEY_F, KEY_G, KEY_X, KEY_B,
]
const DARK := Color(0.11, 0.075, 0.23, 0.92)
const TINTS := [UI.HONEY, UI.MINT, Color("ff907f"), UI.HONEY]
var _keys: Array[int] = []
var _switcher: Button
const MECHANIC := ["Gear −", "Cool", "Fix", "Gear +"]
const CAMERA := ["Left", "Front", "Rear", "Right"]
var _role := ""
var _cool := 0
var _repair := 0
var _reactions := false
var _can_toggle := false
var _names := {}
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
	_switcher = UI.button("", _toggle, "Quiet", 0)
	_switcher.focus_mode = Control.FOCUS_NONE
	_switcher.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_switcher.accessibility_name = "Switch between private directions and public reactions"
	_switcher.add_theme_font_size_override("font_size", 14)
	_switcher.hide()
	add_child(_switcher)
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
		_session.reaction_received.disconnect(_reaction)
		_session.state_changed.disconnect(_roles)
	_session = session if session else GameSession
	_session.callout_received.connect(_receive)
	_session.reaction_received.connect(_reaction)
	_session.state_changed.connect(_roles)
	_roles()


func _roles() -> void:
	_team.clear()
	_role = _session.role()
	var team := _session.team_id()
	var seats := []
	for member in _session.players:
		if member.get("team", member.id) == team:
			_team[member.id] = member.name
			seats.append(member.duplicate())
	_team = Crew.distinct_names(_team)
	_names.clear()
	for player in _session.players:
		_names[player.id] = player.name
	_names = Crew.distinct_names(_names)
	# Another car passing a checkpoint also refreshes the room roster.
	# Preserve the chosen channel while the same buttons remain available.
	if not _can_toggle or _session.mode == "classic":
		_can_toggle = _session.mode != "classic"
		_reactions = not _can_toggle
	_layout()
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
	if not is_inside_tree() or _buttons.is_empty():
		return
	_keys.clear()
	for key in SHORTCUTS:
		if not Profile.keys.values().has(key):
			_keys.append(key)
			if _keys.size() == WORDS.size() + 1:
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
	var toggle_width := 60 if _touch else 72
	var w := (width - (toggle_width + 8 if _can_toggle else 0) - 24) / 4
	_switcher.position = Vector2((left + right + width) * 0.5 - toggle_width, bottom - h).round()
	_switcher.size = Vector2(toggle_width, h)
	_switcher.visible = _mic and _can_toggle
	for i in _buttons.size():
		var button := _buttons[i]
		button.add_theme_font_size_override("font_size", 14 if w < 78 else 15)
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
	_switcher.text = "Guide" if _reactions else "React"
	if _reactions and _role in ["Mechanic", "Camera"]:
		_switcher.text = "Pit" if _role == "Mechanic" else "View"
	_switcher.tooltip_text = "Back on a pad or " + OS.get_keycode_string(_keys[4]) if _keys.size() >= 5 else "Back on a pad"
	for i in _buttons.size():
		var title_text: String = LABELS[i] if _reactions else TITLES[i]
		if not _reactions:
			if _role == "Mechanic":
				title_text = MECHANIC[i]
				if i == 1 and _cool > 0:
					title_text = "%ds" % _cool
				if i == 2 and _repair > 0:
					title_text = "%ds" % _repair
			if _role == "Camera":
				title_text = CAMERA[i]
		var button := _buttons[i]
		button.accessibility_name = title_text
		var active := _called == i
		var arrow: Sprite2D = button.get_node("Direction")
		arrow.visible = _on_pad and not _touch
		if arrow.visible:
			button.text = "RS      " + title_text
			var font := button.get_theme_font("font")
			var pixels := button.get_theme_font_size("font_size")
			var rs := font.get_string_size("RS", HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
			var title := font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
			arrow.position = ((button.size + Vector2(rs - title, 0)) * 0.5).round()
			arrow.modulate = UI.INK if active else TINTS[i]
		else:
			button.text = ("" if _touch or i >= _keys.size() else OS.get_keycode_string(_keys[i]) + "   ") + title_text
		button.add_theme_stylebox_override("normal", UI.shape(TINTS[i] if active else DARK, 14))
		button.add_theme_color_override("font_color", UI.INK if active else TINTS[i])


func _show_controls(active: bool) -> void:
	if active == _mic:
		return
	_mic = active
	_switcher.visible = active and _can_toggle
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
		and _session.state == "in_room" and not _session.spectating and (_team.size() > 1 or _session.mode == "classic")
	)
	_show_controls(live)
	visible = live
	if not live:
		_clear_swap()
		return
	if _role == "Mechanic":
		var cool := ceili(float(driver.get("cool", 0)) / 60.0)
		var service := ceili(float(driver.get("service", 0)) / 60.0)
		if _cool != cool or _repair != service:
			_cool = cool
			_repair = service
			_style_buttons()
	var count := _seconds(driver, frame)
	if count > 0 and count != _swap_count:
		if _session.options.mods & Rules.TRUST:
			_announce(count, ["New controls"])
			return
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
	if _session and _session.options.mods & Rules.TRUST:
		heading = "Trust Fall  %ds" % count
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
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and _session.local_party:
		# Reactions on this toolbar belong to P1's socket. A guest's right
		# stick must never start or release P1's radio gesture.
		if not _session.local_party.primary_pad(event.device):
			return
	var index := -1
	if event is InputEventKey and event.pressed and not event.echo:
		_use_pad(false)
		if not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
			index = _keys.find(event.keycode)
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_BACK and event.pressed:
		index = 4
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
		if _can_toggle and _switcher.get_rect().has_point(point):
			index = 4
		for i in _buttons.size():
			if _buttons[i].get_rect().has_point(point):
				index = i
				break
	if index == 4 and _can_toggle:
		get_viewport().set_input_as_handled()
		_toggle()
	elif index >= 0 and index < 4:
		get_viewport().set_input_as_handled()
		_send(index)


func _use_pad(enabled: bool) -> void:
	if _on_pad != enabled:
		_on_pad = enabled
		_style_buttons()


func _toggle() -> void:
	if _mic and _can_toggle:
		_reactions = not _reactions
		_style_buttons()


func _send(index: int) -> void:
	if not _mic:
		return
	if _reactions:
		_session.react(EMOTES[index])
		if _can_toggle:
			_toggle()
	else:
		if _role == "Mechanic" and ((index == 1 and _cool) or (index == 2 and _repair)):
			return
		_session.callout(WORDS[index])


func _reaction(id: int, cue: String) -> void:
	# A room reaction must never obscure a navigator's active directions.
	if not _mic or not _names.has(id) or cue not in EMOTES or _banner.visible:
		return
	_pop(id, _names, EMOTES.find(cue), Session.Protocol.REACTIONS[cue], true)


func _receive(id: int, word: String) -> void:
	if not _mic or not _team.has(id) or word not in WORDS:
		return
	var index := WORDS.find(word)
	var label: String = TITLES[index]
	if id != Session.support_driver(_session.players, _session.team_id()):
		if _session.options.mods & Rules.MECHANIC:
			label = MECHANIC[index]
		if _session.options.mods & Rules.BACKSEAT:
			label = CAMERA[index]
	_pop(id, _team, index, label.to_upper(), false)


func _pop(id: int, names: Dictionary, slot: int, text: String, public: bool) -> void:
	if _flash:
		_flash.kill()
	_called = -1 if public and _can_toggle else slot
	_style_buttons()
	var who: String = "You" if id == _session.player_id else names[id]
	_banner.text = "%s   ·   %s" % [who.left(13), text]
	_banner.add_theme_stylebox_override("normal", UI.shape(UI.MINT if public else TINTS[slot], 14, 3))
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
