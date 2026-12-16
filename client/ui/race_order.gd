extends Node2D
## All ten positions fit on the driving screen. On a phone, wrap the list
## above the pedals and leave the middle of the road clear.
const UI := preload("res://client/ui/widgets.gd")
const Crew := preload("res://client/game/crew.gd")
const BG := Color(UI.NIGHT, .88)
const FINISHED := Color("9dfbdd")
var bounds := Rect2()
var _names := {}
var _colors := {}
var _entries := 0
var _rows := 0
var _row_height := 25.0
var _pixels := 17
var _column_width := 182.0
var _order := PackedInt32Array()
var _mine := 0
var _view := 0
var _card := UI.shape(BG, 14)
var _selected := UI.shape(UI.HONEY, 8)
var _watch := UI.shape(UI.MINT, 8)
var _font := UI.STYLE.get_font("font", "Heading")


func layout(area: Rect2, names: Dictionary, colors: Dictionary, minimal := false) -> void:
	_names = {}
	_colors = colors
	visible = names.size() > 1
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	if not visible:
		bounds = Rect2()
		return
	_entries = mini(3, names.size()) if minimal else names.size()
	var compact := area.size.y < _entries * 22 + 14
	_rows = ceili(_entries / 2.0) if compact else _entries
	_column_width = 152.0 if compact else (161.0 if minimal else 192.0)
	_row_height = clampf(floorf((area.size.y - 12.0) / _rows), 17, 28)
	var extent := Vector2(_column_width * (2 if compact else 1) + 12, _row_height * _rows + 12)
	position = Vector2(area.end.x - extent.x, area.position.y).round()
	bounds = Rect2(position, extent)
	# Clip once per layout. Preserve distinct names even when their final
	# letters are the only difference and the two-column view hides them.
	_pixels = clampi(int(_row_height) - 4, 14, 17)
	for id in names:
		_names[id] = _fit(names[id])
	_names = Crew.distinct_names(_names)
	for id in _names:
		_names[id] = _fit(_names[id])
	_order.resize(names.size())
	_order.fill(0)
	queue_redraw()


func _fit(title: String) -> String:
	var limit := _column_width - 66.0
	while title.length() > 2 and _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, _pixels).x > limit:
		title = title.left(title.length() - 2) + "…"
	return title


func sync(cars: Array, mine: int, view: int) -> void:
	if not visible:
		return
	var changed := _mine != mine or _view != view
	_mine = mine
	_view = view
	for car in cars:
		var i := int(car.place) - 1
		# A negative ID flags a finished driver. Seats always start at 1.
		var entry := int(car.id) * (-1 if car.finish_ms > 0 else 1)
		if i >= 0 and i < _order.size() and _order[i] != entry:
			_order[i] = entry
			changed = true
	if changed:
		queue_redraw()


## Minimal keeps the winner in view alongside the next car to pass.
## Work from the watched driver's position if the local seat has finished.
func _ranks() -> PackedInt32Array:
	if _entries == _order.size():
		return PackedInt32Array(range(_entries))
	var index := maxi(_order.find(_view), _order.find(-_view))
	return PackedInt32Array([0, maxi(index - 1, 1), maxi(index, 2)])


func _draw() -> void:
	if not _rows:
		return
	draw_style_box(_card, Rect2(Vector2.ZERO, bounds.size))
	var px := _pixels
	var ranks := _ranks()
	for row in ranks.size():
		var i := ranks[row]
		var id := absi(_order[i])
		if not _names.has(id):
			continue
		var origin := Vector2(6 + (row / _rows) * _column_width, 6 + (row % _rows) * _row_height)
		var mine := id == _mine
		var watched := id == _view
		var ink := UI.INK if mine or watched else UI.PAPER
		if mine or watched:
			draw_style_box(_selected if mine else _watch, Rect2(origin, Vector2(_column_width, _row_height)))
		var mid := origin + Vector2(0, _row_height * 0.5)
		var baseline := (mid + Vector2(0, px * 0.34)).round()
		var rank := UI.HONEY if i == 0 and not (mine or watched) else ink
		if not (mine or watched) and row % _rows > 0:
			draw_line(origin + Vector2(5, 0), origin + Vector2(_column_width - 5, 0), Color(UI.PAPER, .12), 1.)
		draw_string(_font, baseline + Vector2(4, 0), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 23, px, rank)
		draw_circle(mid + Vector2(36, 0), 6, UI.INK, true, -1, true)
		draw_circle(mid + Vector2(36, 0), 4.5, _colors[id], true, -1, true)
		draw_string(_font, baseline + Vector2(48, 0), _names[id], HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
		if _order[i] < 0:
			var at := mid + Vector2(_column_width - 13, 0)
			draw_polyline(PackedVector2Array([at + Vector2(-5, -1), at + Vector2(-1, 3), at + Vector2(5, -4)]),
				UI.INK if mine or watched else FINISHED, 2.5, true)
