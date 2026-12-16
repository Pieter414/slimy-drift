extends HBoxContainer

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Rules := preload("res://client/game/rules.gd")
const Crew := preload("res://client/game/crew.gd")

var _wave: Tween
var _online := true
var _presence_anim: Tween
var _number := 0
var _first := false
var _last := false
var _mine := false
var _stripe := UI.PURPLE
var _row_box := UI.shape(UI.SOFT, 10)
var _state_box := UI.shape(UI.MINT, 8, 0, 3)


func _ready() -> void:
	var inset := Control.new()
	inset.custom_minimum_size.x = 3
	inset.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(inset)
	move_child(inset, 0)
	%Presence.add_theme_stylebox_override("normal", _state_box)
	%Presence.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	%Presence.add_theme_font_size_override("font_size", 16)
	%PlayerName.mouse_filter = MOUSE_FILTER_PASS
	%Detail.mouse_filter = MOUSE_FILTER_PASS
	%You.add_theme_stylebox_override("normal", UI.shape(UI.PURPLE, 6, 0, 3))
	%You.add_theme_color_override("font_color", UI.PAPER)
	%You.add_theme_font_size_override("font_size", 14)
	%Host.add_theme_color_override("font_color", UI.PURPLE)
	%Host.add_theme_font_size_override("font_size", 14)
	$State.add_theme_constant_override("separation", 1)


func _draw() -> void:
	draw_style_box(_row_box, Rect2(Vector2.ZERO, size))
	if _number > 0:
		var start := 10. if _first else -4.
		var end := size.y - 10. if _last else size.y
		draw_line(Vector2(4, start), Vector2(4, end), _stripe, 5.)


func display(player: Dictionary, car: Dictionary, number: int, host: bool) -> void:
	_online = player.online
	_mine = player.local
	_number = number
	_first = number == 0 or player.id == car.id
	_last = number == 0 or player.id == car.members.back()
	custom_minimum_size.y = 73 if number else 57
	_row_box.bg_color = Color("dff9ee") if _mine else (Color("efebfb") if number % 2 else Color("f3eefb"))
	_row_box.corner_radius_top_left = 11 if _first else 3
	_row_box.corner_radius_bottom_left = 11 if _last else 3
	_stripe = Data.PAINTS[car.paint].darkened(.15)
	queue_redraw()
	var model: String = Data.cars[car.car].name
	var paint: String = Data.PAINT_NAMES[car.paint]
	$Avatar.modulate = Data.PAINTS[car.paint] if player.online else Color("#bcb5cf")
	$Avatar.tooltip_text = "%s · %s" % [model, paint]
	%PlayerName.text = player.name
	%PlayerName.tooltip_text = player.name
	%You.visible = player.local
	%You.text = "You"
	var captain: bool = number > 0 and player.id == car.id
	%Host.visible = host or captain
	%Host.text = "Host · Captain" if host and captain else ("Host" if host else "Captain")
	%Detail.text = $Avatar.tooltip_text
	%Model.visible = number > 0
	if number > 0:
		var roles := "All controls" if player.controls == Crew.ALL else Crew.label(player.controls)
		if GameSession.options.get("event", "") == "relay":
			roles = "First driver" if captain else "Relay driver"
		elif GameSession.options.get("event", "") == "double":
			roles = Crew.axle_label(Crew.FRONT_AXLE if captain else Crew.REAR_AXLE)
		elif Crew.guided(GameSession.mode):
			roles = "Blind driver · all controls" if captain else "Navigator · call turns"
		var special := Rules.support_role(GameSession.options.get("mods", 0), player.id, car.id, car.get("members", []))
		if not special.is_empty():
			roles = special
		%Detail.text = "Car %d · %s" % [number, roles]
		%Model.text = model
	%Detail.tooltip_text = %Detail.text
	%Detail.add_theme_color_override("font_color", UI.INK if _mine else UI.SUBTLE)
	var previous: String = %Presence.text
	%Presence.text = "Practice" if player.get("practice", false) else ("Ready" if player.ready else "Waiting")
	if not player.online:
		%Presence.text = "Retrying…"
	elif player.get("loading", false):
		%Presence.text = "Loading"
	var is_ready: bool = %Presence.text == "Ready"
	_state_box.bg_color = UI.MINT if is_ready else Color("ffffff")
	if not player.online:
		_state_box.bg_color = Color("ffdce3")
	elif player.get("loading", false) or player.get("practice", false):
		_state_box.bg_color = UI.HONEY
	%Presence.add_theme_color_override("font_color", UI.INK)
	if not Profile.reduced_motion and not previous.is_empty() and previous != %Presence.text:
		if _presence_anim:
			_presence_anim.kill()
		%Presence.pivot_offset = %Presence.size / 2.
		%Presence.scale = Vector2.ONE
		_presence_anim = create_tween().set_trans(Tween.TRANS_QUAD)
		_presence_anim.tween_property(%Presence, "scale", Vector2(1.06, 1.1), .1)
		_presence_anim.tween_property(%Presence, "scale", Vector2.ONE, .16)


func mark_local(slot: int) -> void:
	%You.text = "P%d" % slot
	%You.show()


func connection(ms: int, connected: bool) -> void:
	%Link.display(ms, connected and _online)


func wave() -> void:
	if _wave:
		_wave.kill()
	$Wave.show()
	_wave = create_tween().set_trans(Tween.TRANS_SINE)
	if Profile.reduced_motion:
		$Avatar.scale = Vector2.ONE
		$Wave.rotation = 0.
		_wave.tween_interval(1.14)
		_wave.tween_callback($Wave.hide)
		return
	_wave.tween_property($Avatar, "scale", Vector2(1.1, 1.16), 0.12)
	_wave.tween_property($Avatar, "scale", Vector2.ONE, 0.12)
	for _cycle in 3:
		_wave.tween_property($Wave, "rotation_degrees", -20.0, 0.15)
		_wave.tween_property($Wave, "rotation_degrees", 18.0, 0.15)
	_wave.tween_callback($Wave.hide)
