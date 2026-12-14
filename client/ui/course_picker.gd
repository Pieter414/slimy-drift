extends VBoxContainer
## The picker works for both offline setup and host-controlled online rooms.
signal selected(track_id: String, laps: int)

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
var _track := ""
var _laps := 0
var _preview: TextureRect
var _title: Label
var _count: Label
var _caption: Label
var _track_row: HBoxContainer
var _lap_row: HBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(0, 144)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_preview)
	_track_row = UI.arrows("", _cycle_track.bind(-1), _cycle_track.bind(1), 22)
	_title = _track_row.get_node("Value")
	add_child(_track_row)
	_caption = UI.centered(UI.label("", 18, false, UI.SUBTLE))
	add_child(_caption)
	_lap_row = UI.arrows("", _cycle_laps.bind(-1), _cycle_laps.bind(1))
	_count = _lap_row.get_node("Value")
	add_child(UI.labeled("Laps", _lap_row))


func display(id: String, laps: int, editable := true) -> void:
	_track = id
	_laps = laps
	var route: Dictionary = Data.tracks[id]
	_count.text = str(laps)
	_title.text = route.name
	_caption.text = "%s  ·  %.2f km  ·  %d jumps" % [
		Data.ROUTES[id], route.distance * 0.001, route.ramps.size(),
	]
	_preview.texture = load("res://client/world/previews/%s.png" % id)
	for line in [_track_row, _lap_row]:
		line.get_node("Previous").disabled = not editable
		line.get_node("Next").disabled = not editable


func _cycle_track(direction: int) -> void:
	selected.emit(Data.next_key(Data.tracks, _track, direction), _laps)


func _cycle_laps(direction: int) -> void:
	selected.emit(_track, 1 + posmod(_laps - 1 + direction, 5))


func compact(enabled: bool) -> void:
	_preview.visible = not enabled
	_caption.visible = not enabled
