extends VBoxContainer
## The picker works for both offline setup and host-controlled online rooms.
signal selected(track_id: String, laps: int)

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Events := preload("res://client/driving/events.gd")
var _track := ""
var _laps := 0
var _minimum := 1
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


func display(id: String, laps: int, editable := true, minimum := 1, event := "") -> void:
	_minimum = minimum
	_lap_row.get_parent().visible = not Events.platform(event)
	_track = id
	_laps = laps
	var route: Dictionary = Data.route(id)
	_count.text = str(laps)
	_title.text = route.name
	_caption.text = "%s  ·  %.2f km  ·  %s" % [
		Data.ROUTES.get(id, "Workshop"), route.distance * 0.001, Data.jump_count(route),
	]
	if event == "arena":
		_caption.text = "Shrinking arena  ·  Survive for %d s" % Events.DURATIONS.arena
	elif event == "seek":
		var hide_time := Events.HIDE / 60
		_caption.text = "Giant playground  ·  %d s to hide, %d s to seek" % [hide_time, Events.DURATIONS.seek - hide_time]
	elif event == "tandem":
		_caption.text = "Tandem  ·  Finish or score for %d s" % Events.DURATIONS.tandem
	elif event == "infection":
		_caption.text = "Infection  ·  Finish or survive %d s" % Events.DURATIONS.infection
	_preview.texture = Data.preview(id)
	for line in [_track_row, _lap_row]:
		line.get_node("Previous").disabled = not editable
		line.get_node("Next").disabled = not editable


func _cycle_track(direction: int) -> void:
	var ids := Data.tracks.keys() + Profile.circuits
	if _track not in ids:
		ids.append(_track)
	selected.emit(ids[posmod(ids.find(_track) + direction, ids.size())], _laps)


func _cycle_laps(direction: int) -> void:
	selected.emit(_track, _minimum + posmod(_laps - _minimum + direction, 6 - _minimum))


func compact(enabled: bool) -> void:
	_preview.visible = not enabled
	_caption.visible = not enabled
