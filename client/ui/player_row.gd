extends HBoxContainer

const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")

var _wave: Tween
var _online := true


func display(player: Dictionary, car: Dictionary, number: int, host: bool) -> void:
	_online = player.online
	var model: String = Data.cars[car.car].name
	var paint: String = Data.PAINT_NAMES[car.paint]
	$Avatar.modulate = Data.PAINTS[car.paint] if player.online else Color("#bcb5cf")
	$Avatar.tooltip_text = "%s · %s" % [model, paint]
	%PlayerName.text = player.name
	%PlayerName.tooltip_text = player.name
	%You.visible = player.local
	var captain: bool = number > 0 and player.id == car.id
	%Host.visible = host or captain
	%Host.text = "Host · Captain" if host and captain else ("Host" if host else "Captain")
	%Detail.text = $Avatar.tooltip_text
	%Model.visible = number > 0
	if number > 0:
		var roles := "All controls" if player.controls == Crew.ALL else Crew.label(player.controls)
		%Detail.text = "Car %d · %s" % [number, roles]
		%Model.text = model
	%Presence.text = "Practice" if player.get("practice", false) else ("Ready" if player.ready else "Waiting")
	if not player.online:
		%Presence.text = "Retrying…"
	if player.online and player.ready:
		%Presence.add_theme_color_override("font_color", Color("#097553"))
	else:
		%Presence.remove_theme_color_override("font_color")


func connection(ms: int, connected: bool) -> void:
	%Link.display(ms, connected and _online)


func wave() -> void:
	if _wave:
		_wave.kill()
	$Wave.show()
	_wave = create_tween().set_trans(Tween.TRANS_SINE)
	_wave.tween_property($Avatar, "scale", Vector2(1.1, 1.16), 0.12)
	_wave.tween_property($Avatar, "scale", Vector2.ONE, 0.12)
	for _cycle in 3:
		_wave.tween_property($Wave, "rotation_degrees", -20.0, 0.15)
		_wave.tween_property($Wave, "rotation_degrees", 18.0, 0.15)
	_wave.tween_callback($Wave.hide)
