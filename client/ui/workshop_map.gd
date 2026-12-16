extends Control
## A blueprint plane with one captured finger. The fixed start straight
## leaves enough room for a full grid in both directions.
const Plan := preload("res://client/game/blueprint.gd")
const UI := preload("res://client/ui/widgets.gd")
signal picked(index: int)
signal moved(x: int, z: int)
signal started

const DECK := [Color.TRANSPARENT, Color("#65dbff"), Color("#ffb265"), Color("#ff728e")]
const HAZARDS := {"train": "Train", "traffic": "Traffic", "rotor": "Rotor", "rock": "Rock", "bridge": "Lifting", "crumble": "Collapse"}

var readonly := false
var plan: Plan
var route := {}
var selected := 0
var ring := -1
var _pointer := -2
var _grab := Vector2.ZERO
var _center := Vector2.ZERO
var _zoom := 0.


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_ARROW if readonly else CURSOR_DRAG
	clip_contents = true
	resized.connect(queue_redraw)


func _unit() -> float:
	return _zoom if readonly and _zoom > 0. else minf(size.x, size.y) / 490.0


## In the editor the grid stays still while a pin is dragged. A published
## layout can fill the view, with space for the grid label and hazard badges.
func _frame_route() -> void:
	_center = Vector2.ZERO
	_zoom = 0.
	if not readonly or route.is_empty():
		return
	var bounds := Rect2()
	for point in route.points:
		bounds = bounds.expand(Vector2(point[0], point[2]))
	_center = bounds.get_center()
	_zoom = minf((size.x - 156.) / maxf(1., bounds.size.x), (size.y - 112.) / maxf(1., bounds.size.y))


func _screen(x: float, z: float) -> Vector2:
	return size * .5 + (Vector2(x, z) - _center) * _unit()


func _pin(i: int) -> Vector2:
	return _screen(plan.pins[i][0], plan.pins[i][2])


func _gui_input(event: InputEvent) -> void:
	if not plan or readonly:
		return
	if event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT:
		return
	var index := -1
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		index = event.index
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		if event.pressed and _pointer == -2:
			var distance := 35.0
			var nearest := -1
			for i in plan.pins.size():
				var d := _pin(i).distance_to(event.position)
				if d < distance:
					distance = d
					nearest = i
			if nearest >= 0:
				_pointer = index
				_grab = _pin(nearest) - event.position
				picked.emit(nearest)
				started.emit()
		elif not event.pressed and index == _pointer:
			_pointer = -2
	elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and _pointer == index:
		var pos: Vector2 = (event.position + _grab - size * .5) / _unit()
		moved.emit(clampi(roundi(pos.x / 4.), -55, 55) * 4, clampi(roundi(pos.y / 4.), -55, 55) * 4)
	else:
		return
	accept_event()


func _label(at: Vector2, value: String, tint: Color, pixels := 17) -> void:
	draw_string(UI.STYLE.get_font("font", "Heading"), at + Vector2(-25, pixels * 0.36),
		value, HORIZONTAL_ALIGNMENT_CENTER, 50, pixels, tint)


func _draw() -> void:
	if not plan:
		return
	_frame_route()
	draw_style_box(UI.shape(Color("272047"), 24), Rect2(Vector2.ZERO, size))
	var extent := 440 if readonly else 220
	for i in range(-extent, extent + 1, 20):
		var tint := Color(0.67, 0.63, 1., .19 if i % 100 == 0 else .09)
		draw_line(_screen(i, -extent), _screen(i, extent), tint, 1.)
		draw_line(_screen(-extent, i), _screen(extent, i), tint, 1.)
	var line := PackedVector2Array()
	if route.is_empty():
		for node in Plan.START + plan.pins + [Plan.END, Plan.START[0]]:
			line.append(_screen(node[0], node[2]))
		draw_polyline(line, Color("ff8494"), 5.0, true)
	else:
		for node in route.points:
			line.append(_screen(node[0], node[2]))
		line.append(line[0])
		var wide: float = Plan.WIDTHS[plan.width] * 2.0 * _unit()
		draw_polyline(line, Color("917ad9"), wide + 6., true)
		draw_polyline(line, Color("54478a"), wide, true)
		for row: Array in route.get("bridge_spans", []):
			draw_polyline(line.slice(row[0], row[1] + 1), DECK[2], wide + 3., true)
		for j in route.get("tunnels", []).size():
			if route.tunnels[j]:
				draw_line(line[j], line[j + 1], DECK[1], wide + 2., true)
		for i in range(1, route.points.size(), 4):
			draw_line(line[i - 1], line[mini(i + 1, line.size() - 1)], UI.PAPER, 1.5, true)
		for i in route.ramps.size():
			var lip: int = route.ramps[i]
			var end: int = route.landings[i]
			draw_line(line[lip - 6], line[lip], Color("ff9956"), wide + 3., true)
			draw_line(line[lip], line[end], UI.INK, wide + 6., true)
			draw_circle(line[end], wide * 0.45, UI.HONEY)
		for pair: Array in route.get("crossings", []):
			if absf(route.points[pair[0]][1] - route.points[pair[1]][1]) < 1.:
				var center := line[pair[0]].lerp(line[pair[1]], .5)
				draw_circle(center, 15., DECK[3])
				_label(center, "X", UI.INK, 16)
		for row: Array in route.get("landmarks", []):
			for j in range(row[0] + 2, row[1] - 1, 6):
				var normal := line[j].direction_to(line[j + 1]).orthogonal()
				for side in [-1, 1]:
					draw_circle(line[j] + normal * (wide * .5 + 7.) * side, 2.5, UI.MINT)
		for row: Dictionary in route.get("hazards", []):
			var j: int = row.index
			var point := line[j]
			var normal := line[j].direction_to(line[j + 1]).orthogonal()
			if normal.dot(point - size * .5) < 0.0:
				normal = -normal
			var badge := (point + normal * 44.).clamp(Vector2(33, 12), size - Vector2(33, 12))
			draw_line(point, badge, UI.HONEY, 2.)
			draw_circle(point, 8., UI.HONEY)
			draw_circle(point, 4., UI.INK)
			draw_style_box(UI.shape(UI.HONEY, 7), Rect2(badge - Vector2(31, 10), Vector2(62, 20)))
			_label(badge, HAZARDS[row.kind], UI.INK, 12)
		for i in range(1, 8):
			var pos := line[i * (line.size() - 1) / 8]
			draw_circle(pos, 10, UI.MINT)
			draw_circle(pos, 6, UI.INK)
			if i == ring:
				draw_circle(pos, 18, UI.HONEY, false, 3., true)
				_label(pos + Vector2(0, -28), "R%d" % i, UI.HONEY)
	var start := _screen(0, 0)
	draw_rect(Rect2(start - Vector2(14, 4), Vector2(28, 8)), UI.PAPER)
	for i in 7:
		draw_rect(Rect2(start + Vector2(-14 + 4 * i, -4 + 4 * (i % 2)), Vector2(4, 4)), UI.INK)
	_label(start + Vector2(-42, 0), "GRID", UI.PAPER, 15)
	draw_colored_polygon(PackedVector2Array([start + Vector2(-7, -15), start + Vector2(7, -15),
		start + Vector2(0, -25)]), UI.HONEY)
	if readonly:
		return
	for i in plan.pins.size():
		var pos := _pin(i)
		var active := i == selected
		draw_circle(pos, 18. if active else 15., UI.INK)
		draw_circle(pos, 15. if active else 12., UI.HONEY if active else UI.PAPER)
		_label(pos, str(i + 1), UI.INK, 16)
		if active:
			draw_circle(pos, 21., UI.HONEY, false, 2., true)
