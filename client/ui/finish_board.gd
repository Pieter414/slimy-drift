extends VBoxContainer
## The results screen and the room's Last race card read the same immutable
## finish snapshot. Keep only display data, never a connection or a credential.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Road := preload("res://client/driving/road_events.gd")
# Only an elapsed-time race has a meaningful gap. Never turn score, last
# survivor or team placement into a fictitious time advantage.
const CLOCK_EVENTS := ["", "wrong_way", "delivery", "relay", "teams", "haunted", "sabotage", "double", "journey"]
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
			"car": p.car, "style": int(p.get("style", 0)),
			"drift": int(s.drift), "hits": int(s.hits), "time_ms": int(s.finish_ms),
			"stat_name": STATS.get(event, "Drift"), "stat": _stat(event, s),
		})
	rows.sort_custom(func(a, b): return a.place < b.place)
	if rows.size() > 1 and event in CLOCK_EVENTS and rows[0].time_ms > 0:
		for row in rows:
			var delta := int(row.time_ms) - int(rows[0].time_ms)
			if row.time_ms > 0 and delta >= 0:
				row.gap_ms = delta
	return rows


func display(rows: Array[Dictionary]) -> void:
	name = "Standings"
	add_theme_constant_override("separation", 4)
	var gap := not rows.is_empty() and rows[0].has("gap_ms")
	var header := _line(UI.NIGHT)
	_field(header, "#", 26, true)
	_field(header, "Driver / Crew", 0, true)
	_field(header, "Car", 143, true)
	_field(header, "Bumps", 57, true)
	_field(header, rows[0].get("stat_name", "Drift") if rows else "Drift", 69, true)
	_field(header, "Time", 97, true)
	if gap:
		_field(header, "Gap", 83, true)
	for r in rows:
		var finished: bool = r.time_ms > 0
		var fill := UI.HONEY if r.mine else (Color("c1f8df") if r.place == 1 and finished else UI.SOFT)
		var line := _line(fill)
		# Give the table room to breathe on short grids. A full ten-car field
		# keeps all rows on screen without scrolling.
		line.custom_minimum_size.y = clampf(295. / rows.size() - 12., 23., 54.)
		_field(line, str(r.place) if finished else "–", 26, false, true)
		var who := UI.row(6)
		line.add_child(UI.expand(who))
		var paint := Panel.new()
		paint.custom_minimum_size = Vector2(16, 16)
		paint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		paint.add_theme_stylebox_override("panel", UI.shape(Data.PAINTS[r.paint], 8, 2))
		who.add_child(paint)
		if r.mine and r.name != "You":
			var seat := UI.label("YOU", 12, true, UI.HONEY)
			seat.add_theme_stylebox_override("normal", UI.shape(UI.INK, 6, 0, 3))
			seat.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			who.add_child(seat)
		var person := _field(who, r.name, 0, false, true)
		person.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		if r.name.length() > 14:
			person.add_theme_font_size_override("font_size", 15)
		var model := _field(line, r.model, 143)
		if r.model.length() > 14:
			model.add_theme_font_size_override("font_size", 14)
		_field(line, str(r.hits), 57)
		_field(line, r.get("stat", str(r.drift)), 69)
		_field(line, Data.format_time(r.time_ms), 97, false, true)
		if gap:
			var difference := "—"
			if r.place != 1 and r.has("gap_ms"):
				difference = "+%.3f" % (float(r.gap_ms) * .001)
			var field := _field(line, difference, 83)
			field.add_theme_font_size_override("font_size", 15)
			if not r.mine:
				field.add_theme_color_override("font_color", UI.SUBTLE)


func _line(fill: Color) -> HBoxContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UI.shape(fill, 9, 0, 4))
	add_child(bar)
	var line := UI.row(7)
	bar.add_child(line)
	return line


func _field(parent: Control, text: String, width: int, caption := false, bold := false) -> Label:
	var label := UI.label(text, 15 if caption else 17, caption or bold, UI.PAPER if caption else UI.INK)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	label.tooltip_text = text
	if width > 0:
		label.custom_minimum_size.x = width
		if width != 143:
			UI.centered(label)
	else:
		UI.expand(label)
	parent.add_child(label)
	return label
