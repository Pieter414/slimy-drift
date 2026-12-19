extends "res://client/ui/gallery.gd"
## A single interactive showroom alongside the stock photo grid. Selecting a
## preview or pinning a comparison never changes a room seat or saved paint.
signal previewed(id: String)
signal picked(id: String)

const Advice := preload("res://client/game/garage_guide.gd")
const Showroom := preload("res://client/ui/showroom.gd")
const Specs := preload("res://client/ui/car_specs.gd")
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
const DRIVES := ["Rear", "Front", "All"]
const FILTERS := ["All cars", "Rear-wheel", "Front-wheel", "All-wheel"]
const TILE := Vector2(248, 148)
const COLUMNS := 6
var preview_paint := -1
var _atlas: Texture2D = load("res://client/ui/art/car_cards.webp")
var _stage := Showroom.new()
var _pinned := ""
var _reference := TextureRect.new()
var _advice := UI.label("", 18, false, MUTED)
var _stats := Specs.new()
var _compare := UI.button("Pin to compare", _pin, "Quiet", 54)


func open(id: String) -> void:
	name = "GarageBrowser"
	_start(id, "Car showroom", true, SORTS.values(), FILTERS)


func _build_detail() -> void:
	_apply = UI.button("Choose car", _pick, "Primary", 54)
	var screen := Control.new()
	screen.size_flags_vertical = SIZE_EXPAND_FILL
	screen.custom_minimum_size.y = 165
	_detail.add_child(screen)
	screen.add_child(_stage)
	_stage.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", UI.shape(UI.MINT, 12, 0, 4))
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	holder.position = Vector2(0., 5.)
	screen.add_child(holder)
	_reference.custom_minimum_size = Vector2(99., 59.)
	_reference.mouse_filter = MOUSE_FILTER_IGNORE
	_reference.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reference.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	holder.add_child(_reference)
	holder.hide()
	_detail.add_child(_stats)
	_advice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_advice.custom_minimum_size.y = 54.
	_detail.add_child(_advice)
	var actions := UI.row(9)
	_compare.name = "Compare"
	_compare.tooltip_text = "Pin the current preview. Browse another car to compare its numbers."
	actions.add_child(UI.expand(_compare))
	_apply.name = "ChooseCar"
	actions.add_child(UI.expand(_apply))
	_detail.add_child(actions)


func _catalog() -> Array:
	return Data.cars.keys()


func _matches(id: String, group: int) -> bool:
	return not group or int(Data.cars[id].layout) == group - 1


func _drive(id: String) -> String:
	return DRIVES[int(Data.cars[id].layout)] + "-wheel drive"


func _keywords(id: String) -> String:
	return " ".join([Data.cars[id].name, Data.TYPES[id], _drive(id), id])


func _before(a: String, b: String) -> bool:
	var field: String = SORTS.keys()[_order]
	if field == "recent":
		return Data.cars.keys().find(a) > Data.cars.keys().find(b)
	var left: Dictionary = Data.cars[a]
	var right: Dictionary = Data.cars[b]
	if field == "name" or left[field] == right[field]:
		return left.name.naturalnocasecmp_to(right.name) < 0
	return left[field] > right[field]


func _thumbnail(id: String) -> AtlasTexture:
	var index := Data.cars.keys().find(id)
	var picture := AtlasTexture.new()
	picture.atlas = _atlas
	picture.filter_clip = true
	picture.region = Rect2(Vector2(index % COLUMNS, floori(float(index) / COLUMNS)) * TILE, TILE)
	return picture


func _tile(id: String) -> Tile:
	var car: Dictionary = Data.cars[id]
	var field: String = SORTS.keys()[_order]
	var badge := Specs.value(car, field) if field in Specs.STATS else ""
	return Tile.new(id, car.name, _thumbnail(id), true, badge, Data.PAINTS[int(car.paint)])


func _show_detail(id: String) -> void:
	var empty := id.is_empty()
	_apply.disabled = empty
	_compare.disabled = empty
	_stats.visible = not empty
	_stage.visible = not empty
	_reference.get_parent().visible = not empty and _pinned != ""
	if empty:
		_title.text = "No car selected"
		_subtitle.text = ""
		_advice.text = ""
		return
	var car: Dictionary = Data.cars[id]
	_title.text = car.name
	_subtitle.text = "%s   ·   %s" % [Data.TYPES[id], _drive(id)]
	_advice.text = Advice.TIPS[id]
	_stats.present(id, _pinned)
	if preview_paint >= 0:
		_stage.display(true, {"car": id, "style": 0, "paint": preview_paint})
	else:
		_stage.display(true, {
			"car": id, "style": Profile.style_for(id),
			"paint": Profile.paint if id == Profile.model else int(car.paint),
		})
	previewed.emit(id)


func _pin() -> void:
	if not _shown:
		return
	_pinned = "" if _pinned else _shown
	_reference.get_parent().visible = not _pinned.is_empty()
	_reference.texture = _thumbnail(_pinned) if _pinned else null
	_compare.text = "Unpin" if _pinned else "Pin to compare"
	_compare.tooltip_text = "Clear comparison" if _pinned else "Pin this car to compare it with another."
	_stats.present(_shown, _pinned)
	_advice.text = "Choose another car to compare with " + _title.text + "." if _pinned else Advice.TIPS[_shown]


func _pick() -> void:
	if _shown in Data.cars:
		picked.emit(_shown)
