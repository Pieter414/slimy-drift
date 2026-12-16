extends RefCounted
## Pure presentation. Every page reads the completed race's snapshot, so
## returning from a highlight never awards points or unlocks anything twice.
const CupPlan := preload("res://client/game/cup_plan.gd")
const UI := preload("res://client/ui/widgets.gd")
const Crew := preload("res://client/game/crew.gd")
const Career := preload("res://client/game/career.gd")
const Style := preload("res://client/game/driver_style.gd")
const TINTS := [UI.HONEY, UI.MINT, Color("ffacbd"), Color("a2d9ff"), Color("feb683"), Color("cdb6ff")]


class Experience extends HBoxContainer:
	const STEP := Career.Progression.LEVEL_XP
	var _from: int
	var _to: int
	var _total := UI.label("", 16, true, UI.PURPLE)
	var _level := UI.label("", 16, true)
	var _bar := ProgressBar.new()
	var _anim: Tween

	func _init(reward: Dictionary) -> void:
		name = "Experience"
		_from = reward.before
		_to = reward.after
		add_theme_constant_override("separation", 8)
		_total.custom_minimum_size.x = 86
		_level.custom_minimum_size.x = 55
		add_child(_total)
		add_child(_level)
		_bar.custom_minimum_size = Vector2(121, 11)
		_bar.size_flags_vertical = SIZE_SHRINK_CENTER
		_bar.max_value = STEP
		_bar.show_percentage = false
		_bar.add_theme_stylebox_override("background", UI.shape(Color("d8cef3"), 5))
		_bar.add_theme_stylebox_override("fill", UI.shape(UI.PURPLE, 5))
		add_child(_bar)
		tooltip_text = "%d XP   ·   %d XP to level %d" % [_to, STEP - _to % STEP, _number(_to) + 1]
		accessibility_name = "Earned %d XP. %s" % [_to - _from, tooltip_text]
		_bar.tooltip_text = tooltip_text

	func _ready() -> void:
		if get_node("/root/Profile").reduced_motion:
			_set_xp(_to)
		else:
			_set_xp(_from)
			_anim = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_anim.tween_method(_set_xp, _from, _to, .9)
			visibility_changed.connect(_visible)

	func _visible() -> void:
		# The game may open a highlight immediately after the finish.
		if not _anim or not _anim.is_valid():
			return
		if is_visible_in_tree():
			_anim.play()
		else:
			_anim.pause()

	func _number(amount: int) -> int:
		return 1 + floori(float(amount) / STEP)

	func _set_xp(amount: int) -> void:
		_total.text = "+%d XP" % (amount - _from)
		_level.text = "Lv %d" % _number(amount)
		if _number(amount) > _number(_from):
			_level.add_theme_color_override("font_color", Color("087554"))
		_bar.value = amount % STEP


class Medal extends Control:
	var _tint: Color
	var _kind: String
	var _spark := 0.
	var _played := false

	func _init(tint: Color, kind: String) -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(48, 48)
		size_flags_vertical = SIZE_SHRINK_CENTER
		_tint = tint
		_kind = kind

	func _ready() -> void:
		if _kind == "unlock":
			visibility_changed.connect(_celebrate)
			_celebrate.call_deferred()

	func _celebrate() -> void:
		if _played or not is_visible_in_tree():
			return
		var profile := get_node("/root/Profile")
		if profile.reduced_motion or not profile.effects:
			return
		_played = true
		var animation := create_tween()
		animation.tween_method(func(value: float):
			_spark = value
			queue_redraw()
		, 0., 1., .78)

	func _draw() -> void:
		var t := _spark
		if t > 0. and t < 1.:
			for i in 8:
				var ray := Vector2.UP.rotated(TAU * float(i) / 8.)
				var offset := ray * (22. + 22. * t) + Vector2.DOWN * (t * t * 31. - 19. * t)
				draw_set_transform(size * .5 + offset, i * .65 + TAU * t)
				draw_rect(Rect2(-2., -4., 4., 8.), Color(TINTS[i % TINTS.size()], 1. - t))
		draw_set_transform(size * 0.5, 0., Vector2.ONE * (1. + sin(t * PI) * .1))
		draw_circle(Vector2.ZERO, 23, UI.INK, true, -1, true)
		draw_circle(Vector2.ZERO, 20.5, _tint, true, -1, true)
		match _kind:
			"unlock":
				draw_arc(Vector2(4, -5), 8, PI, TAU, 20, UI.INK, 3.5, true)
				draw_style_box(UI.shape(UI.INK, 4), Rect2(-10, -5, 20, 17))
				draw_circle(Vector2(0, 3), 3, _tint, true, -1, true)
			"Public Enemy":
				_burst(8, 9)
				draw_circle(Vector2.ZERO, 3, _tint, true, -1, true)
			"Most Airborne":
				_shape([-15, -3, 13, -12, 6, 13, -2, 5, 7, -7, -6, 2])
			"Insurance Fraud":
				for radius in [13, 9, 5]:
					draw_circle(Vector2.ZERO, radius, _tint if radius == 9 else UI.INK, true, -1, true)
			"Worst Driver":
				draw_circle(Vector2(0, -4), 10, UI.INK, true, -1, true)
				_shape([-9, 0, 9, 0, 0, 15])
				draw_circle(Vector2(0, -4), 4, _tint, true, -1, true)
			"Horn Addict":
				_shape([-13, 4, -13, -4, -8, -4, 4, -11, 4, 11, -8, 4])
				for radius in [11, 16]:
					draw_arc(Vector2(-2, 0), radius, -0.56, 0.56, 15, UI.INK, 2.5, true)
			"Drift King":
				_shape([-14, -8, -6, -1, 0, -12, 6, -1, 14, -8, 10, 7, -10, 7])
				draw_rect(Rect2(-10, 9, 20, 3), UI.INK)
			"Plot Armor":
				_shape([0, -14, 12, -9, 10, 6, 0, 15, -10, 6, -12, -9])
				_shape([0, -9, 8, -6, 6, 4, 0, 10], _tint)
			_:
				_burst(5, 7.5)

	func _shape(xy: Array, tint := UI.INK) -> void:
		var points := PackedVector2Array()
		for i in range(0, xy.size(), 2):
			points.append(Vector2(xy[i], xy[i+1]))
		draw_colored_polygon(points, tint)

	func _burst(point_count: int, inner: float) -> void:
		var points := PackedVector2Array()
		for i in point_count * 2:
			var ray := Vector2.UP.rotated(i * PI / point_count)
			points.append(ray * (15 if i % 2 == 0 else inner))
		draw_colored_polygon(points, UI.INK)


static func awards(rows: Array) -> Control:
	return _tiles(rows, false)


static func unlocks(titles: PackedStringArray) -> Control:
	var rows := []
	for title in titles:
		var item := {"title": title, "name": "New cosmetic", "detail": "Available in the garage"}
		if title == Career.MASTERY_TITLE:
			item.name = "Wheels   ·   " + Style.CHOICES.rim[3]
			item.detail = "+%d XP for mastering this car" % Career.Progression.MASTERY_XP
		for reward in Career.REWARDS:
			if reward.title == title:
				var slot: String = reward.slot
				item.name = "%s   ·   %s" % [Style.CAPTIONS[slot], Style.CHOICES[slot][reward.item]]
				item.detail = reward.goal
				break
		rows.append(item)
	return _tiles(rows, true)


static func _tiles(rows: Array, unlock: bool) -> Control:
	var grid := UI.column(5 if rows.size() > 15 else 8)
	grid.name = "Rewards" if unlock else "Awards"
	var columns := 4 if rows.size() > 15 else (3 if rows.size() > 8 else 2)
	var dense := rows.size() > columns * 3
	var band: HBoxContainer
	for i in rows.size():
		if i % columns == 0:
			band = UI.row(10)
			band.size_flags_vertical = Control.SIZE_EXPAND_FILL
			grid.add_child(band)
		var item: Dictionary = rows[i]
		var tile := PanelContainer.new()
		tile.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 16, 0, 6 if dense else 12))
		tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var row := UI.row(9)
		row.add_child(Medal.new(TINTS[i % TINTS.size()], "unlock" if unlock else item.title))
		var text := UI.column(0 if dense else 3)
		text.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(UI.expand(text))
		var small := dense or columns >= 3
		text.add_child(_line(item.title, 15 if small else 18, UI.PURPLE))
		text.add_child(_line(item.name, 17 if small else 22, UI.INK))
		text.add_child(_line(item.detail, 14 if small else 17, UI.SUBTLE, false))
		tile.add_child(row)
		band.add_child(UI.expand(tile))
	return grid


static func _line(text: String, pixels: int, tint: Color, bold := true) -> Label:
	var label := UI.label(text, pixels, bold, tint)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = text
	return label


static func cup(series: Dictionary, seat_id: int) -> Control:
	var block := UI.column(10)
	block.name = "CupTable"
	var table: Array = series.standings
	var final: bool = series.round >= series.rounds
	var caption := "Final points" if final else "Points after round %d of %d" % [series.round, series.rounds]
	var teams: Array = series.get("team_scores", [])
	if teams.size() == 2:
		caption += "     ·     Mint  %d     Cherry  %d" % [teams[0], teams[1]]
	caption = CupPlan.status(series) if series.get("bracket", {}) else caption + "    ·    Wins break ties"
	var title := _line(caption, 19, UI.PURPLE)
	block.add_child(UI.centered(title))
	var names := {}
	for score in table:
		names[score.id] = score.name
	names = Crew.distinct_names(names)
	# One row per reservation. Twenty shared seats and nine possible
	# returning bots fit in three columns, with no scrolling on a pad.
	var columns := UI.row(16)
	block.add_child(columns)
	var count := maxi(1, ceili(table.size() / 10.0))
	var length := ceili(float(table.size()) / count)
	for col in count:
		var list := UI.column(4)
		columns.add_child(UI.expand(list))
		list.add_child(_score("#", "Driver", "Wins", "Pts", Color.TRANSPARENT))
		for i in range(col * length, mini((col + 1) * length, table.size())):
			var entry: Dictionary = table[i]
			var name: String = names[entry.id]
			if entry.id > Crew.MAX_PLAYERS:
				name += "   ·   Bot"
			var fill := UI.HONEY if entry.id == seat_id else UI.SOFT
			var top: bool = i == 0 and entry.points > 0
			if series.get("bracket", {}) and final:
				top = entry.id == series.bracket.winner
			if top and entry.id != seat_id:
				fill = UI.MINT
			list.add_child(_score(str(i + 1), name, str(entry.wins), str(entry.points), fill))
	return block


static func _score(rank: String, who: String, wins: String, points: String, fill: Color) -> Control:
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override("panel", UI.shape(fill, 9, 0, 3))
	var row := UI.row(7)
	tile.add_child(row)
	for item in [[rank, 33], [who, 0], [wins, 52], [points, 47]]:
		var text := _line(item[0], 16, UI.INK)
		if item[1] > 0:
			text.custom_minimum_size.x = item[1]
			UI.centered(text)
		else:
			UI.expand(text)
		row.add_child(text)
	return tile
