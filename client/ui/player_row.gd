extends HBoxContainer

const COLORS := [
	Color("#78ef94"), Color("#ffa5ae"), Color("#7de1ff"), Color("#ffc741"),
	Color("#b494fc"), Color("#ffad73"), Color("#ee99f4"), Color("#60f6da"),
]

var _wave: Tween


func display(player: Dictionary, is_local: bool) -> void:
	$Avatar.modulate = COLORS[int(player.id) - 1] if player.online else Color("#bcb5cf")
	$PlayerName.text = player.name
	$PlayerName.tooltip_text = player.name
	$You.visible = is_local
	$Presence.text = "Ready" if player.ready else "Waiting"
	if not player.online:
		$Presence.text = "Offline"
	if player.online and player.ready:
		$Presence.add_theme_color_override("font_color", Color("#097553"))
	else:
		$Presence.remove_theme_color_override("font_color")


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
