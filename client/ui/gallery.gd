extends ColorRect
## Shared, bounded gallery for all the ways to pick a car or circuit. Focus
## changes only the preview. The caller owns the eventual selection.
signal canceled

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const Tile := preload("res://client/ui/gallery_tile.gd")
const PER_PAGE := 9
const MUTED := Color("d1c9f5")

var catalog_only := false
var _shell := UI.column(12)
var _detail := UI.column(9)
var _title := UI.label("", 27, true, UI.PAPER)
var _subtitle := UI.label("", 17, false, UI.MINT)
var _apply: Button
var _favorite := UI.button("", _toggle_favorite, "Quiet", 51)
var _saved := UI.button("Favorites", _toggle_saved, "Quiet", 51)
var _search := LineEdit.new()
var _help := UI.button("", _explain, "Quiet", 51)
var _rows := GridContainer.new()
var _tray := Control.new()
var _empty := UI.column(14)
var _hint := UI.column(20)
var _message := UI.centered(UI.label("", 22, true))
var _reset := UI.button("Show all", _clear_filters, "", 52)
var _sorting := UI.arrows("", _sort.bind(-1), _sort.bind(1), 18)
var _filters := UI.arrows("", _filter.bind(-1), _filter.bind(1), 18)
var _paging := UI.arrows("", page.bind(-1), page.bind(1), 18)
var _order := 0
var _group := 0
var _page := 0
var _ids: Array[String] = []
var _sorts: Array
var _groups: Array
var _cars := false
var _only_saved := false
var _shown := ""
var _touch := -1
var _origin := Vector2.ZERO


func _ready() -> void:
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(UI.NIGHT, .94)
	add_child(_shell)
	resized.connect(_layout)
	# During a resize a wrapping label can report a one-character width for
	# one layout pass. Refit when that temporary minimum settles.
	_shell.minimum_size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var safe := Profile.safe_insets(self)
	var room := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	var factor := minf(1., minf(room.x / 1050., room.y / 655.))
	if factor <= 0.:
		return
	_shell.size = (room / factor).min(Vector2(1360., 800.)).floor()
	_shell.scale = Vector2.ONE * factor
	_shell.position = (Vector2(safe.x, safe.y) + (room - _shell.size * factor) * .5).round()


func _start(id: String, title: String, cars: bool, sorts: Array, groups: Array) -> void:
	_cars = cars
	_sorts = sorts
	_groups = groups
	_shown = id
	var top := UI.row(13)
	_shell.add_child(top)
	var heading := UI.row(12)
	heading.alignment = BoxContainer.ALIGNMENT_BEGIN
	var icon := TextureRect.new()
	icon.texture = UI.icon("garage" if cars else "map")
	icon.modulate = UI.HONEY
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(37, 37)
	heading.add_child(icon)
	heading.add_child(UI.label(title, 34, true, UI.PAPER))
	top.add_child(UI.expand(heading))
	_search.name = "Search"
	_search.placeholder_text = "Name, type or drive" if cars else "Circuit, scenery or difficulty"
	_search.accessibility_name = "Search cars" if cars else "Search circuits"
	_search.clear_button_enabled = true
	_search.max_length = 48
	_search.custom_minimum_size = Vector2(297, 51)
	_search.add_theme_font_size_override("font_size", 19)
	_search.text_changed.connect(func(_text: String): _sort(0))
	_search.text_submitted.connect(func(_text: String): gamepad_default().grab_focus())
	top.add_child(_search)
	_saved.name = "Favorites"
	_saved.visible = not catalog_only
	UI.symbol(_saved, "star")
	_saved.custom_minimum_size.x = 173
	_saved.add_theme_font_size_override("font_size", 19)
	top.add_child(_saved)
	UI.symbol(_help, "guide")
	_help.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help.custom_minimum_size.x = 54
	_help.tooltip_text = "Field guide"
	_help.accessibility_name = _help.tooltip_text
	top.add_child(_help)
	var close := UI.button("Back", back, "Quiet", 51)
	UI.symbol(close, "back")
	close.custom_minimum_size.x = 113
	top.add_child(close)

	var body := UI.row(14)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	_shell.add_child(body)
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 22, 0, 16))
	board.size_flags_stretch_ratio = 1.31
	body.add_child(UI.expand(board))
	var column := UI.column(10)
	board.add_child(column)
	var tools := UI.row(14)
	tools.add_child(UI.expand(_sorting))
	tools.add_child(UI.expand(_filters))
	column.add_child(tools)
	_tray.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(_tray)
	_tray.add_child(_rows)
	for axis in ["h_separation", "v_separation"]:
		_rows.add_theme_constant_override(axis, 9)
	_empty.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty.size_flags_vertical = SIZE_EXPAND_FILL
	_empty.add_child(_message)
	_reset.size_flags_horizontal = SIZE_SHRINK_CENTER
	_reset.custom_minimum_size.x = 186
	_empty.add_child(_reset)
	column.add_child(_empty)
	column.add_child(_paging)

	var sidebar := PanelContainer.new()
	sidebar.add_theme_stylebox_override("panel", UI.shape(Color("342858"), 22, 0, 17))
	body.add_child(UI.expand(sidebar))
	sidebar.add_child(_detail)
	sidebar.add_child(_hint)
	_hint.alignment = BoxContainer.ALIGNMENT_CENTER
	var mascot := TextureRect.new()
	mascot.custom_minimum_size = Vector2(215, 127)
	mascot.size_flags_horizontal = SIZE_SHRINK_CENTER
	mascot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mascot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mascot.texture = preload("res://client/ui/art/mascot.svg")
	_hint.add_child(mascot)
	_hint.add_child(UI.centered(UI.label("Try a few keywords", 24, true, UI.MINT)))
	var suggestions := "Search “bus” or “rear drive”." if cars else "Search “harbor” or “expert”."
	_hint.add_child(UI.centered(UI.label(suggestions, 19, false, UI.PAPER)))
	var caption := UI.row(7)
	_detail.add_child(caption)
	var titles := UI.column(0)
	caption.add_child(UI.expand(titles))
	for label: Label in [_title, _subtitle]:
		label.clip_text = true
		titles.add_child(label)
	_favorite.name = "Star"
	_favorite.visible = not catalog_only
	_favorite.custom_minimum_size.x = 54
	_favorite.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_favorite.size_flags_vertical = SIZE_SHRINK_CENTER
	caption.add_child(_favorite)
	_build_detail()
	_sort(0)
	UI.focus(gamepad_default())


func _sort(direction: int) -> void:
	_order = posmod(_order + direction, _sorts.size())
	_sorting.get_node("Value").text = _sorts[_order]
	_filters.get_node("Value").text = _groups[_group]
	var query := Array(_search.text.strip_edges().to_lower().split(" ", false))
	_ids.clear()
	for id: String in _catalog():
		if _only_saved and id not in _favorites():
			continue
		if not _matches(id, _group):
			continue
		if query:
			var text := _keywords(id).to_lower()
			if not query.all(func(word: String): return text.contains(word)):
				continue
		_ids.append(id)
	if _order:
		_ids.sort_custom(_before)
	_page = floori(float(maxi(0, _ids.find(_shown))) / PER_PAGE) if direction == 0 else 0
	page(0)


func _filter(direction: int) -> void:
	_group = posmod(_group + direction, _groups.size())
	_sort(0)


func _clear_filters() -> void:
	_group = 0
	_search.text = ""
	_only_saved = true
	_toggle_saved()
	gamepad_default().grab_focus()


func _toggle_saved() -> void:
	_only_saved = not _only_saved
	_saved.theme_type_variation = "Primary" if _only_saved else "Quiet"
	_saved.icon = UI.icon("star_fill" if _only_saved else "star")
	_saved.accessibility_description = "Only favorites" if _only_saved else "Show favorites"
	_sort(0)


func _favorites() -> Array[String]:
	return Profile.favorite_cars if _cars else Profile.favorite_tracks


func _toggle_favorite() -> void:
	if catalog_only or _favorite.disabled or not _shown:
		return
	Profile.toggle_favorite(_shown, _cars)
	if _only_saved:
		_sort(0)
	else:
		_mark()


func _mark() -> void:
	var starred := _shown in _favorites()
	UI.symbol(_favorite, "star_fill" if starred else "star")
	_favorite.theme_type_variation = "Primary" if starred else "Quiet"
	_favorite.disabled = not _shown or (not _cars and _shown not in Data.tracks and _shown not in Profile.circuits)
	_favorite.tooltip_text = "Remove from favorites" if starred else "Add to favorites"
	if _favorite.disabled:
		_favorite.tooltip_text = "Save this track in Workshop to favorite it."
	_favorite.accessibility_name = _favorite.tooltip_text
	_help.disabled = not _shown
	for tile: Tile in _rows.get_children():
		tile.mark(_shown, tile.key in _favorites())


func page(direction: int) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var refocus := focus and _rows.is_ancestor_of(focus)
	UI.clear(_rows)
	var count := ceili(float(_ids.size()) / PER_PAGE)
	_empty.visible = count == 0
	_hint.visible = _empty.visible
	_tray.visible = count > 0
	_detail.visible = count > 0
	for button in ["Previous", "Next"]:
		_paging.get_node(button).disabled = count < 2
	if not count:
		_paging.get_node("Value").text = "0 results"
		_message.text = "No matches. Try a shorter search."
		if _only_saved and not _favorites():
			_message.text = "No favorites yet.\nTap the star beside a name to save it."
		_touch = -1
		_preview("")
	else:
		_page = posmod(_page + direction, count)
		var first := _page * PER_PAGE
		var last := mini(first + PER_PAGE, _ids.size())
		_size_grid(last - first)
		_paging.get_node("Value").text = "%s %d–%d of %d" % ["Cars" if _cars else "Circuits", first + 1, last, _ids.size()]
		for i in range(first, last):
			var id := _ids[i]
			var button := _tile(id)
			button.pressed.connect(_choose_tile.bind(button))
			button.focus_entered.connect(_preview.bind(id))
			_rows.add_child(button)
		var index := _ids.find(_shown)
		_preview(_shown if first <= index and index < last else _ids[first])
	if refocus:
		gamepad_default().grab_focus()


func _size_grid(count: int) -> void:
	# Keep a partially filled last page at the same scale as earlier pages.
	# A short search or favorites list instead gets larger landscape tiles.
	var enlarged := _ids.size() <= 4
	_rows.columns = (1 if count == 1 else 2) if enlarged else 3
	var columns := 2 if enlarged else 3
	var used := ceili(float(count) / _rows.columns)
	var width := .72 if count == 1 and enlarged else 1.
	var height := .72 if count == 1 and enlarged else float(used) / columns
	_rows.anchor_left = (1. - width) * .5
	_rows.anchor_right = 1. - _rows.anchor_left
	_rows.anchor_top = (1. - height) * .5 if enlarged else 0.
	_rows.anchor_bottom = _rows.anchor_top + height
	_rows.offset_left = 0
	_rows.offset_top = 0
	_rows.offset_right = 0
	_rows.offset_bottom = 0


func _choose_tile(tile: Tile) -> void:
	_preview(tile.key)
	# Controller A and Enter take focus to the action, never silently apply.
	# A tap or click stays in the gallery to keep browsing.
	if tile.has_focus() and not tile.pointer and not _apply.disabled:
		_apply.grab_focus()


func _preview(id: String) -> void:
	if id != _shown or not _title.text:
		_shown = id
		_show_detail(id)
	_mark()


func _explain() -> void:
	if _shown:
		var key := ("car/" if _cars else "track/") + _shown
		Guide.open(self, key if _cars or _shown in Data.tracks else "draw")


func gamepad_default() -> Control:
	for tile: Tile in _rows.get_children():
		if tile.key == _shown:
			return tile
	return _reset


func gamepad_cycle(direction: int) -> void:
	page(direction)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _tray.visible or _ids.size() <= PER_PAGE:
		return
	if get_tree().has_group(Guide.GROUP):
		_touch = -1
		return
	if event is InputEventScreenTouch:
		if event.pressed and _rows.get_global_rect().has_point(event.position):
			_origin = event.position
			_touch = event.index
		elif not event.pressed and event.index == _touch:
			_touch = -1
			var delta: Vector2 = event.position - _origin
			if not event.canceled and absf(delta.x) > maxf(65., absf(delta.y)):
				get_viewport().set_input_as_handled()
				page(-signi(int(delta.x)))
	elif event is InputEventMouseButton and event.pressed and _rows.get_global_rect().has_point(event.position):
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			get_viewport().set_input_as_handled()
			page(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)


func back() -> void:
	if _search.has_focus() and DisplayServer.virtual_keyboard_get_height() > 0:
		_search.release_focus()
	else:
		canceled.emit()


# Each gallery supplies one catalog and a detail pane. Search, paging, input
# and persistence remain identical in solo, local and room configurations.
func _build_detail() -> void:
	pass


func _catalog() -> Array:
	return []


func _matches(_id: String, _filter_index: int) -> bool:
	return true


func _keywords(_id: String) -> String:
	return ""


func _before(_a: String, _b: String) -> bool:
	return false


func _tile(_id: String) -> Tile:
	return null


func _show_detail(_id: String) -> void:
	pass
