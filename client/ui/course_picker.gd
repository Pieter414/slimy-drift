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
var browse := Button.new()
var _lap_row: HBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(0, 144)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_preview)
	_preview.mouse_filter = MOUSE_FILTER_IGNORE
	browse.name = "BrowseCircuits"
	browse.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	browse.tooltip_text = "Browse circuits"
	browse.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	browse.add_theme_stylebox_override("hover", UI.shape(Color(UI.HONEY, .15), 0))
	browse.add_theme_stylebox_override("pressed", UI.shape(Color(UI.INK, .32), 0))
	browse.add_theme_stylebox_override("disabled", UI.shape(Color(UI.INK, .54), 0))
	_preview.add_child(browse)
	browse.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_title = UI.label("", 21, true, UI.PAPER)
	_title.clip_text = true
	_title.add_theme_stylebox_override("normal", UI.shape(Color(UI.NIGHT, .92), 9, 0, 7))
	browse.add_child(_title)
	_title.set_anchors_preset(PRESET_BOTTOM_WIDE)
	_title.offset_left = 9
	_title.offset_top = -51
	_title.offset_right = -61
	_title.offset_bottom = -9
	var chevron := TextureRect.new()
	chevron.texture = UI.icon("arrow")
	chevron.mouse_filter = MOUSE_FILTER_IGNORE
	chevron.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UI.shape(UI.HONEY, 9))
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	browse.add_child(badge)
	badge.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	badge.offset_left = -51
	badge.offset_top = -51
	badge.offset_right = -9
	badge.offset_bottom = -9
	chevron.modulate = UI.NIGHT
	badge.add_child(chevron)
	_caption = UI.centered(UI.label("", 18, false, UI.SUBTLE))
	_caption.clip_text = true
	add_child(_caption)
	_lap_row = UI.arrows("", _cycle_laps.bind(-1), _cycle_laps.bind(1))
	_count = _lap_row.get_node("Value")
	add_child(UI.labeled("Laps", _lap_row))


func display(id: String, laps: int, editable := true, minimum := 1, event := "", settings := {}) -> void:
	_minimum = minimum
	_lap_row.get_parent().visible = not Events.platform(event)
	_track = id
	_laps = laps
	var route: Dictionary = Data.route(id)
	_count.text = str(laps)
	_title.text = route.name
	browse.accessibility_name = "%s. Browse circuits" % route.name
	_caption.text = "%s  ·  %.2f km  ·  %s" % [
		Data.ROUTES.get(id, "Workshop"), route.distance * 0.001, Data.jump_count(route),
	]
	var duration: int = settings.get("duration", Events.DURATIONS.get(event, 0))
	if event == "arena":
		_caption.text = "Shrinking arena  ·  Survive for %d s" % duration
	elif event == "seek":
		var hide_time := Events.HIDE / 60
		_caption.text = "Giant playground  ·  %d s to hide, %d s to seek" % [hide_time, duration - hide_time]
	elif event == "tandem":
		_caption.text = "Tandem  ·  Finish or score for %d s" % duration
	elif event == "infection":
		_caption.text = "Infection  ·  Finish or survive %d s" % duration
	elif event in Events.DURATIONS:
		_caption.text = "First finish or %d s" % duration
	elif settings.has("limit"):
		_caption.text = "%d s for all laps  ·  %.2f km" % [settings.limit, route.distance * 0.001]
	_preview.texture = Data.preview(id)
	_lap_row.get_node("Previous").disabled = not editable
	_lap_row.get_node("Next").disabled = not editable


func _cycle_track(direction: int) -> void:
	var ids := Data.tracks.keys() + Profile.circuits
	if _track not in ids:
		ids.append(_track)
	selected.emit(ids[posmod(ids.find(_track) + direction, ids.size())], _laps)


func _cycle_laps(direction: int) -> void:
	selected.emit(_track, _minimum + posmod(_laps - _minimum + direction, 6 - _minimum))


func compact(enabled: bool) -> void:
	_preview.custom_minimum_size.y = 68 if enabled else 144
	_caption.visible = not enabled
