extends VBoxContainer
## The results screen and the room's Last race card read the same immutable
## finish snapshot. Keep only display data, never a connection or a credential.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Road := preload("res://client/driving/road_events.gd")
const STATS := {
	"kiri": "Fares", "chained": "Chain", "crown": "Held", "bounty": "Claims",
	"convoy": "Role", "tandem": "Points",
}


static func _stat(event: String, s: Dictionary) -> String:
	match event:
		"kiri", "bounty", "tandem":
			return str(int(s.get("meter", 0)))
		"chained":
			return str(int(s.get("job", 0)))
		"crown":
			return "%.2fs" % (int(s.get("meter", 0)) / 60.)
		"convoy":
			return Road.ROLES[clampi(int(s.get("job", 0)), 0, 3)]
	return str(int(s.drift))


static func capture(frame: Dictionary, roster: Dictionary, mine: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var names := Crew.display_names(roster.values())
	var event := str(frame.get("event", ""))
	for s in frame.cars:
		var p: Dictionary = roster[s.id]
		rows.append({
			"place": int(s.place), "name": names[s.id], "mine": s.id == mine,
			"paint": int(p.paint), "model": Data.cars[p.car].name,
			"drift": int(s.drift), "hits": int(s.hits), "time_ms": int(s.finish_ms),
			"stat_name": STATS.get(event, "Drift"), "stat": _stat(event, s),
		})
	rows.sort_custom(func(a, b): return a.place < b.place)
	return rows


func display(rows: Array[Dictionary]) -> void:
	name = "Standings"
	add_theme_constant_override("separation", 4)
	var header := _line(Color.TRANSPARENT)
	_field(header, "#", 34, true)
	_field(header, "Driver / Crew", 0, true)
	_field(header, "Car", 159, true)
	_field(header, "Bumps", 70, true)
	_field(header, rows[0].get("stat_name", "Drift") if rows else "Drift", 79, true)
	_field(header, "Time", 122, true)
	for r in rows:
		var fill := UI.HONEY if r.mine else (Color("c1f8df") if r.place == 1 and r.time_ms > 0 else UI.SOFT)
		var line := _line(fill)
		_field(line, str(r.place) if r.time_ms > 0 else "–", 34, false, true)
		var who := UI.row(7)
		line.add_child(UI.expand(who))
		var paint := Panel.new()
		paint.custom_minimum_size = Vector2(19, 19)
		paint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		paint.add_theme_stylebox_override("panel", UI.shape(Data.PAINTS[r.paint], 10, 2))
		who.add_child(paint)
		if r.mine and r.name != "You":
			who.add_child(UI.label("YOU", 13, true, UI.PURPLE))
		var person := _field(who, r.name, 0, false, r.mine)
		person.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		person.tooltip_text = r.name
		if r.name.length() > 19:
			person.add_theme_font_size_override("font_size", 15)
		_field(line, r.model, 159)
		_field(line, str(r.hits), 70)
		_field(line, r.get("stat", str(r.drift)), 79)
		_field(line, Data.format_time(r.time_ms), 122, false, true)


func _line(fill: Color) -> HBoxContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.shape(fill, 11, 0, 5))
	add_child(bar)
	var line := UI.row(8)
	bar.add_child(line)
	return line


func _field(parent: Control, text: String, width: int, caption := false, bold := false) -> Label:
	var label := UI.label(text, 16 if caption else 18, caption or bold, UI.SUBTLE if caption else UI.INK)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	if width > 0:
		label.custom_minimum_size.x = width
		if width != 159:
			UI.centered(label)
	else:
		UI.expand(label)
	parent.add_child(label)
	return label
