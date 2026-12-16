extends VBoxContainer
## Comparison view. Previewing never changes a saved car or a room seat.

signal previewed(id: String)
signal picked(id: String)

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const SORTS := {
	"factory": "Garage order",
	"recent": "Newest first",
	"name": "Name A–Z",
	"speed": "Fastest first",
	"accel": "Quickest launch",
	"turn": "Sharpest steering",
	"grip": "Most grip",
	"mass": "Heaviest first",
}
const PER_PAGE := 8
const ROW_HEIGHT := 48
const ROW_GAP := 6

var _order := 0
var _page := 0
var _ids := []
var _sorting: HBoxContainer
var _paging: HBoxContainer
var _rows := UI.column(ROW_GAP)
var _hover := Timer.new()
var _candidate := ""
var _shown := ""


func open(id: String) -> void:
	_shown = id
	add_theme_constant_override("separation", 9)
	_sorting = UI.arrows("", _sort.bind(-1), _sort.bind(1), 20)
	add_child(_sorting)
	# Keep the page arrows under the thumb on a partially filled last page.
	_rows.custom_minimum_size.y = ROW_HEIGHT * PER_PAGE + ROW_GAP * (PER_PAGE - 1)
	add_child(_rows)
	_paging = UI.arrows("", page.bind(-1), page.bind(1), 20)
	add_child(_paging)
	_hover.one_shot = true
	_hover.timeout.connect(func(): _preview(_candidate))
	add_child(_hover)
	_sort(0)


func _sort(direction: int) -> void:
	_order = posmod(_order + direction, SORTS.size())
	var field: String = SORTS.keys()[_order]
	_sorting.get_node("Value").text = SORTS[field]
	_ids = Data.cars.keys()
	match field:
		"factory":
			pass
		"recent":
			_ids.reverse()
		"name":
			_ids.sort_custom(func(a, b): return Data.cars[a].name.naturalnocasecmp_to(Data.cars[b].name) < 0)
		_:
			_ids.sort_custom(func(a, b):
				if Data.cars[a][field] == Data.cars[b][field]:
					return Data.cars[a].name < Data.cars[b].name
				return Data.cars[a][field] > Data.cars[b][field])
	_page = floori(float(_ids.find(_shown)) / PER_PAGE) if direction == 0 else 0
	page(0)


func page(direction: int) -> void:
	_hover.stop()
	_candidate = ""
	var count := ceili(float(_ids.size()) / PER_PAGE)
	_page = posmod(_page + direction, count)
	var first := _page * PER_PAGE
	var last := mini(first + PER_PAGE, _ids.size())
	_paging.get_node("Value").text = "Cars %d–%d of %d" % [first + 1, last, _ids.size()]
	var focus := get_viewport().gui_get_focus_owner()
	var replace_focus := focus != null and _rows.is_ancestor_of(focus)
	UI.clear(_rows)
	var choice: Button
	for i in range(first, last):
		var id: String = _ids[i]
		var current := id == Profile.model
		var value := _value(Data.cars[id])
		var title: String = Data.cars[id].name
		var item := UI.button("", picked.emit.bind(id), "Primary" if current else "Quiet", ROW_HEIGHT)
		item.name = id
		item.accessibility_name = "%s, %s" % [title, value]
		var line := UI.row()
		item.add_child(line)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := UI.label(title, 19, true)
		label.clip_text = true
		line.add_child(UI.expand(label))
		line.add_child(UI.label(value, 17, false, UI.INK if current else UI.PURPLE))
		item.focus_entered.connect(_preview.bind(id))
		item.mouse_entered.connect(_hover_row.bind(id))
		item.mouse_exited.connect(_leave_row.bind(id))
		_rows.add_child(item)
		if current or not choice:
			choice = item
	choice.set_meta("gamepad_default", true)
	if replace_focus:
		choice.grab_focus()
	elif direction == 0 and not get_viewport().gui_get_focus_owner():
		UI.focus(choice)


func _value(car: Dictionary) -> String:
	match SORTS.keys()[_order]:
		"speed":
			return "%d km/h" % roundi(car.speed * 3.6)
		"accel":
			return "%.2f m/s²" % car.accel
		"turn":
			return "%.2f turn" % car.turn
		"grip":
			return "%.2f grip" % car.grip
		"mass":
			return "%d kg" % roundi(car.mass * 1000.)
	return Data.TYPES[car.id]


func _hover_row(id: String) -> void:
	# Avoid generating an entire page of meshes when crossing the list.
	_candidate = id
	_hover.start(.115)


func _leave_row(id: String) -> void:
	if _candidate == id:
		_hover.stop()
		_candidate = ""


func _preview(id: String) -> void:
	_hover.stop()
	if id != _shown and id in Data.cars:
		_shown = id
		previewed.emit(id)
