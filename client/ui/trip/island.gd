extends Control
## A five-stop road forks at 1 and rejoins at 4. Optional detours are signed
## with letters and dashed roads. Update the single static layer per chapter.
signal selected(id: String)
signal enter_ticket
const UI := preload("res://client/ui/widgets.gd")
const Layout := preload("res://client/ui/trip/trip_layout.gd")
const Landmark := preload("res://client/ui/trip/landmark.gd")
const Trip := preload("res://client/story/road_trip.gd")
const MAIN := [Vector2(77, 165), Vector2(213, 85), Vector2(223, 268), Vector2(394, 175), Vector2(526, 106)]
const TWO := [Vector2(75, 281), Vector2(494, 275)]
const THREE := [Vector2(75, 281), Vector2(354, 52), Vector2(376, 301)]
const COLORS := [
	["ace676", "62c985"], ["ffc5d1", "f397ba"], ["ffdd83", "ffa061"], ["8de9b7", "43c884"],
	["ffc186", "f78a66"], ["a1dd7c", "6bc281"], ["cfc2ff", "9988d5"], ["9aef99", "4fcea2"]
]
const SHORE := [
	Vector2(30, 129), Vector2(78, 110), Vector2(114, 52), Vector2(164, 48), Vector2(191, 17),
	Vector2(249, 17), Vector2(293, 47), Vector2(339, 10), Vector2(381, 18), Vector2(416, 64),
	Vector2(460, 48), Vector2(518, 54), Vector2(563, 84), Vector2(578, 138), Vector2(537, 175),
	Vector2(482, 166), Vector2(467, 203), Vector2(534, 229), Vector2(549, 289), Vector2(511, 321),
	Vector2(473, 319), Vector2(396, 344), Vector2(360, 338), Vector2(310, 292), Vector2(274, 300),
	Vector2(223, 335), Vector2(176, 309), Vector2(124, 297), Vector2(93, 322), Vector2(45, 304),
	Vector2(30, 275), Vector2(48, 221), Vector2(25, 192),
]
var stops: Array[Button] = []
var _rows: Array = []
var _chapter := 0
var _nodes: Array = []
var _ready_stops: Array[bool] = []
var _finished: Array[bool] = []


func set_map(state: Dictionary, chapter: int) -> void:
	UI.clear(self)
	_chapter = chapter
	_rows = Trip.missions(_chapter)
	_nodes = MAIN + (THREE if _rows.size() == 8 else TWO)
	_ready_stops.clear()
	_finished.clear()
	stops.clear()
	var landmark := Landmark.new(chapter)
	Layout.place(self, landmark, Rect2(246, 119, 95, 95))
	for i in _rows.size():
		var stop: Dictionary = _rows[i]
		var allowed := Trip.available(state, stop.id)
		_ready_stops.append(allowed)
		var won := Trip.stars(state, stop.id)
		_finished.append(won != 0)
		var token := Pin.new(stop, i, allowed, won)
		token.position = _nodes[i] - token.size * .5
		token.focus_entered.connect(_select.bind(stop.id))
		token.pressed.connect(_click.bind(stop.id, token))
		add_child(token)
		stops.append(token)
	_directions()
	queue_redraw()


func _directions() -> void:
	# Link the two branches explicitly. A geometric search from the fork
	# can otherwise miss stop 3 or the short detour above stop 4.
	var extra := stops.size() == 8
	_connect_path(0, 1, SIDE_RIGHT)
	_connect_path(0, 5, SIDE_BOTTOM)
	_connect_path(1, 2, SIDE_BOTTOM)
	_connect_path(2, 3, SIDE_RIGHT)
	_connect_path(3, 4, SIDE_RIGHT)
	_connect_path(3, 7 if extra else 6, SIDE_BOTTOM)
	_connect_path(5, 2, SIDE_RIGHT)
	if extra:
		_connect_path(1, 6, SIDE_RIGHT)
		_connect_path(6, 3, SIDE_BOTTOM)
		stops[6].focus_neighbor_right = stops[6].get_path_to(stops[4])
		stops[7].focus_neighbor_right = stops[7].get_path_to(stops[4])
	else:
		stops[1].focus_neighbor_right = stops[1].get_path_to(stops[3])
	stops[4].focus_neighbor_bottom = stops[4].get_path_to(stops[-1])
	stops[-1].focus_neighbor_left = stops[-1].get_path_to(stops[2])


func _connect_path(from: int, to: int, direction: Side) -> void:
	var start := stops[from]
	var end := stops[to]
	start.set_focus_neighbor(direction, start.get_path_to(end))
	end.set_focus_neighbor(SIDE_TOP if direction == SIDE_BOTTOM else SIDE_LEFT, end.get_path_to(start))


func mark(id: String) -> void:
	for token: Pin in stops:
		token.selected(token.name == id)


func _select(id: String) -> void:
	selected.emit(id)


func _click(id: String, token: Pin) -> void:
	selected.emit(id)
	if not token.pointer:
		enter_ticket.emit()


func _draw() -> void:
	if not _rows:
		return
	var grass := Color(COLORS[_chapter][0])
	var shade := Color(COLORS[_chapter][1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 980 + _chapter
	var land := PackedVector2Array()
	for point: Vector2 in SHORE:
		land.append(point + Vector2(rng.randf_range(-9, 9), rng.randf_range(-8, 8)))
	# Layers of foam, sand and grass imply depth without a second 3D world.
	for layer in [[.072, 16, Color(UI.PAPER, .24)], [.042, 13, Color(UI.PAPER, .58)],
			[.03, 11, Color("3090a2")], [.03, 7, Color("e4a36a")], [.03, 0, Color("ffeeaf")],
			[0., 1, shade], [0., -6, grass]]:
		var shape := PackedVector2Array()
		for point in land:
			shape.append(point + (point - Vector2(300, 174)) * float(layer[0]) + Vector2(0, layer[1]))
		draw_colored_polygon(shape, layer[2])
	for p: Vector2 in [Vector2(126, 106), Vector2(182, 185), Vector2(360, 98), Vector2(411, 255),
			Vector2(220, 237), Vector2(507, 118), Vector2(88, 258)]:
		var plane := PackedVector2Array()
		for i in 7:
			plane.append(p + Vector2.from_angle(TAU * i / 7.) * Vector2(41, 36) * rng.randf_range(.7, 1.35))
		draw_colored_polygon(plane, Color(shade, .34))
	for i in 118:
		var point := Vector2(rng.randi_range(32, 560), rng.randi_range(29, 321))
		if Geometry2D.is_point_in_polygon(point, land):
			draw_line(point, point + Vector2(7, -2), Color(UI.PAPER, .37), 3., true)
	# Render a real join for each dependency, including both branches of 4.
	for i in range(1, _rows.size()):
		for from in range(5):
			if _rows[from].id in _rows[i].requires:
				_connect_stops(from, i)
	draw_colored_polygon([Vector2(250, 202), Vector2(293, 189), Vector2(338, 202), Vector2(304, 214)], Color(UI.INK, .16))
	for point: Vector2 in [Vector2(151, 68), Vector2(177, 201), Vector2(465, 82), Vector2(523, 255)]:
		_tree(point, .87, shade)
		_tree(point + Vector2(-23, -7), .6, shade)
	if _rows.size() < 8:
		_tree(Vector2(351, 68), .8, shade)
		_tree(Vector2(378, 77), 1., shade)
	_boat(Vector2(554, 210))
	_boat(Vector2(139, 351))


func _connect_stops(from: int, to: int) -> void:
	var start: Vector2 = _nodes[from]
	var end: Vector2 = _nodes[to]
	var bend := Vector2(0, (end.y - start.y) * .92)
	var edge := Vector2((end.x - start.x) * .62, 0)
	var route := PackedVector2Array()
	var side: bool = _rows[to].side
	var a := start + (edge if from in [1, 2] else bend)
	var b := end - (bend if from in [1, 2] else edge)
	if side:
		a = start.lerp(end, .28) + Vector2(-35, 12)
		b = start.lerp(end, .67) + Vector2(0, -24)
	for i in 37:
		route.append(start.bezier_interpolate(a, b, end, float(i) / 36.))
	if side:
		for i in range(3, 34, 5):
			draw_line(route[i], route[i + 2], Layout.PLUM, 7., true)
		return
	draw_polyline(route, UI.PAPER, 28., true)
	draw_polyline(route, Color("544577"), 20., true)
	var ink := UI.HONEY if _finished[from] else UI.PAPER
	for i in range(2, 34, 5):
		draw_polyline(route.slice(i, i + 3), ink, 3., true)


func _tree(at: Vector2, ratio: float, tone: Color) -> void:
	draw_set_transform(at, 0., Vector2.ONE * ratio)
	draw_line(Vector2(-2, -2), Vector2(25, 6), Color(UI.INK, .19), 10., true)
	draw_line(Vector2.ZERO, Vector2(6, -33), Color("83546b"), 7., true)
	var leaf := [Color("165f67"), Color("39a56d")]
	if _chapter in [1, 2, 6]:
		leaf = [tone.darkened(.18), tone.lightened(.34)]
		draw_colored_polygon([Vector2(-17, -15), Vector2(5, -63), Vector2(25, -15)], leaf[0])
		draw_colored_polygon([Vector2(-17, -15), Vector2(5, -63), Vector2(4, -15)], leaf[1])
	else:
		for i in 5:
			var p := Vector2(5, -30)
			var v := Vector2.from_angle(TAU * i / 5. + .27) * 32.
			var mid := p + v * .55 + Vector2(0, -10)
			draw_colored_polygon([p, mid - v.orthogonal() * .31, p + v, mid + v.orthogonal() * .31], leaf[0])
			draw_colored_polygon([p, mid - v.orthogonal() * .31, p + v, mid], leaf[1])
	draw_set_transform(Vector2.ZERO)


func _boat(at: Vector2) -> void:
	draw_set_transform(at)
	draw_line(Vector2(-28, 6), Vector2(20, 6), Color(UI.PAPER, .69), 3.)
	draw_colored_polygon([Vector2(-18, -4), Vector2(18, -4), Vector2(10, 4), Vector2(-12, 4)], UI.PURPLE)
	draw_colored_polygon([Vector2(-2, -31), Vector2(-2, -7), Vector2(-17, -7)], UI.PAPER)
	draw_colored_polygon([Vector2(1, -25), Vector2(1, -7), Vector2(16, -7)], UI.CORAL)
	draw_set_transform(Vector2.ZERO)


class Pin extends Button:
	var pointer := false
	var _caption: String
	var _available: bool
	var _detour: bool
	var _count: int
	var _active := false
	var _offset := 0.
	var _spring: Tween
	var _rival: Control
	var _icon := UI.icon("lock")
	var _star := UI.icon("star_fill")
	var _label := UI.STYLE.get_font("font", "Heading")


	func _init(stop: Dictionary, i: int, enabled: bool, score: int) -> void:
		name = stop.id
		_available = enabled
		_detour = stop.side
		_count = score
		_caption = "ABC"[i - 5] if _detour else str(i + 1)
		size = Vector2(76, 76)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		flat = true
		var kind := "Optional shortcut" if _detour else "Stop"
		accessibility_name = "%s %s, %s" % [kind, _caption, stop.title]
		accessibility_description = "%d of 3 stars" % _count if enabled else "Locked"
		for key in ["focus", "normal", "hover", "hover_pressed", "pressed"]:
			add_theme_stylebox_override(key, StyleBoxEmpty.new())
		if stop.rival:
			_rival = Layout.portrait(self, Rect2(12, 8, 52, 52), stop.rival, stop.chapter)


	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton or event is InputEventScreenTouch:
			pointer = true
			set_deferred("pointer", false)


	func selected(on: bool) -> void:
		if _active == on:
			return
		_active = on
		if _spring:
			_spring.kill()
		if on and not Profile.reduced_motion:
			_spring = create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			_spring.tween_method(_move_arrow, -12., 0., .37)
		else:
			_offset = 0.
		queue_redraw()


	func _move_arrow(value: float) -> void:
		_offset = value
		queue_redraw()


	func _pin(at: Vector2, radius: float, tone: Color) -> void:
		if _detour:
			draw_set_transform(at, PI * .25)
			draw_style_box(UI.shape(tone, 10), Rect2(-Vector2.ONE * radius * .77, Vector2.ONE * radius * 1.54))
			draw_set_transform(Vector2.ZERO)
		else:
			draw_circle(at, radius, tone, true, -1., true)


	func _draw() -> void:
		var spot := Vector2(38, 38)
		var shade := Color("ded9ef") if not _available else (UI.MINT if _count else UI.PAPER)
		if _detour:
			shade = UI.PURPLE if _available else Color("8271ab")
		if has_focus() or is_hovered():
			_pin(spot, 43, UI.PAPER)
			_pin(spot, 40, Color("00698e"))
		if _active:
			_pin(spot, 36, UI.HONEY)
			draw_set_transform(Vector2(0, _offset))
			draw_colored_polygon([Vector2(24, -14), Vector2(52, -14), Vector2(38, 3)], UI.INK)
			draw_colored_polygon([Vector2(29, -12), Vector2(47, -12), Vector2(38, -2)], UI.HONEY)
			draw_set_transform(Vector2.ZERO)
			shade = UI.HONEY
		_pin(spot + Vector2(0, 4), 30, UI.INK)
		_pin(spot, 30, UI.INK)
		_pin(spot, 26, shade)
		if not _rival:
			var tint := UI.PAPER if _detour and not _active else UI.INK
			draw_string(_label, Vector2(0, 47), _caption, HORIZONTAL_ALIGNMENT_CENTER, 76, 28, tint)
		if not _available:
			draw_circle(Vector2(60, 58), 13., UI.INK, true, -1., true)
			draw_texture_rect(_icon, Rect2(51, 49, 18, 18), false, UI.PAPER)
		elif _count:
			draw_style_box(UI.shape(UI.INK, 9), Rect2(9, 55, 58, 22))
			for star in 3:
				draw_texture_rect(_star, Rect2(12 + star * 17, 57, 18, 18), false,
					UI.HONEY if star < _count else Color("6d5c8d"))
