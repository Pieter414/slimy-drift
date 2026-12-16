extends Control
## Fetch a compact index. Decode only the selected track, on demand, into
## the same local preview used by the editor. Browsing needs no account.
signal canceled
signal imported(code: String)

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Map := preload("res://client/ui/workshop_map.gd")
const Club := preload("res://client/network/club_client.gd")
const Preview := preload("res://client/ui/workshop_preview.gd")
const FILTERS := ["All", "Top rated", "Favorites", "Mine"]
const SIGN_IN := "Sign in under Multiplayer → Friends & clubs to publish, rate or favorite circuits."

var code := "" # Only set after a verified lap or import.
var draft := "" # Private fallback preview. Never sent to the server.
var _api := Club.new()
var _map := Map.new()
var _title := UI.label("", 25, true, UI.HONEY)
var _meta := UI.label("", 17, true, UI.MINT)
var _status := UI.label("", 17, false, UI.PAPER)
var _rows := UI.column(7)
var _filter_buttons: Array[Button] = []
var _search := LineEdit.new()
var _name: LineEdit
var _publish: Button
var _favorite: Button
var _import: Button
var _withdraw: Button
var _preview: Button
var _stars: Array[Button] = []
var _rating := UI.row(6)
var _confirm := ""
var _saving := false
var _source: Array = []
var _matches: Array = []
var _row := {}
var _filter := 0
var _stage: Control
var _list := ScrollContainer.new()
var _refresh: Button
var _content := MarginContainer.new()


func _ready() -> void:
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("#181431")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	_content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_content)
	var safe := Profile.safe_insets(self)
	for i in 4:
		_content.add_theme_constant_override("margin_" + ["left", "top", "right", "bottom"][i], int(safe[i]) + 8)
	var stack := UI.column(10)
	_content.add_child(stack)
	var top := UI.row(16)
	stack.add_child(top)
	top.add_child(UI.expand(UI.label("Community circuits", 32, true, UI.PAPER)))
	_refresh = _button("Refresh", _load_list)
	top.add_child(_refresh)
	top.add_child(_button("Back", back))
	var body := UI.row(16)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(body)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 432
	panel.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 22, 0, 16))
	body.add_child(panel)
	var left := UI.column(9)
	panel.add_child(left)
	_search.placeholder_text = "Search by track or author"
	_search.max_length = 40
	_search.custom_minimum_size.y = 44
	_search.add_theme_font_size_override("font_size", 17)
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_s): _show(_filter))
	left.add_child(_search)
	var filters := UI.row(5)
	left.add_child(filters)
	for i in FILTERS.size():
		var b := _button(FILTERS[i], _show.bind(i))
		b.add_theme_font_size_override("font_size", 16)
		_filter_buttons.append(b)
		filters.add_child(UI.expand(b))
	_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_vertical = SIZE_EXPAND_FILL
	_list.follow_focus = true
	left.add_child(_list)
	_list.add_child(UI.expand(_rows))
	if code and Club.signed_in():
		left.add_child(UI.label("Publish this editor layout", 18, true))
		var publish := UI.row(6)
		left.add_child(publish)
		_name = LineEdit.new()
		_name.placeholder_text = "Public track name"
		_name.custom_minimum_size.y = 46
		_name.max_length = 28
		_name.add_theme_font_size_override("font_size", 17)
		publish.add_child(UI.expand(_name))
		_publish = _button("Publish", _submit, "Primary")
		publish.add_child(_publish)
		var details := UI.label("Your name and track code become public. A bot tests both directions.", 16, false, UI.SUBTLE)
		details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(details)
	else:
		var hint := "Complete a private test lap through every ring to publish this layout." if Club.signed_in() else SIGN_IN
		var guide := UI.label(hint, 16, false, UI.SUBTLE)
		guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(guide)
	var right := UI.column(7)
	body.add_child(UI.expand(right))
	_title.clip_text = true
	_meta.clip_text = true
	right.add_child(_title)
	right.add_child(_meta)
	_map.readonly = true
	_map.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(_map)
	_rating.add_child(UI.label("Rate", 17, true, UI.PAPER))
	for i in 5:
		var b := _button(str(i + 1), _rate.bind(i + 1))
		b.accessibility_name = "Rate %d out of 5" % (i + 1)
		_stars.append(b)
		_rating.add_child(UI.expand(b))
	right.add_child(_rating)
	var buttons := UI.row(7)
	right.add_child(buttons)
	_preview = _button("Preview", _view)
	_import = _button("Add & open", _add, "Primary")
	_favorite = _button("Favorite", _save)
	_withdraw = _button("Withdraw", _remove)
	for button: Button in [_preview, _favorite, _withdraw, _import]:
		buttons.add_child(UI.expand(button))
	_status.clip_text = true
	stack.add_child(_status)
	add_child(_api)
	_api.completed.connect(_received)
	_show(0)
	_load_list()


func _button(label: String, handler: Callable, kind := "Quiet") -> Button:
	var b := UI.button(label, handler, kind, 44)
	b.add_theme_font_size_override("font_size", 18)
	return b


func _load_list() -> void:
	_request("courses", {}, "Looking for shared circuits…")


func _request(op: String, fields: Dictionary, message: String) -> void:
	if _api.busy():
		return
	_status.text = message
	_saving = op != "courses"
	_api.send(op, fields)
	_actions()


func _received(op: String, result: Dictionary) -> void:
	_saving = false
	if result.has("error"):
		_status.text = result.error
		_actions()
		return
	_source = result.courses
	if op == "publish":
		_name.clear()
		_filter = 3
		_search.clear()
	_status.text = {
		"courses": "New featured pick every week. Add a circuit to race offline or with friends.",
		"favorite": "Favorites updated.", "rate": "Rating saved. Select a different score to change it.",
		"publish": "Published. Other drivers can now add your circuit.", "withdraw": "Removed from the public list. Saved copies stay playable.",
	}.get(op, "")
	_show(_filter)


func _show(filter: int) -> void:
	_filter = filter
	for i in _filter_buttons.size():
		_filter_buttons[i].theme_type_variation = "Primary" if i == filter else "Quiet"
	UI.clear(_rows)
	var selected := 0
	var query := _search.text.strip_edges().to_lower()
	_matches = []
	for item: Dictionary in _source:
		if (filter == 2 and not item.favorite) or (filter == 3 and not item.mine):
			continue
		if query and not (item.name + " " + item.author).to_lower().contains(query):
			continue
		_matches.append(item)
	if filter == 1:
		_matches.sort_custom(func(a, b): return a.votes > b.votes if a.rating == b.rating else a.rating > b.rating)
	for i in _matches.size():
		var item: Dictionary = _matches[i]
		var score := "%.1f / 5" % item.rating if item.votes else "New"
		var b := _button("", _select.bind(i))
		b.custom_minimum_size.y = 65
		b.clip_text = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = ("This week    " if item.featured else "") + item.name + "\n" + item.author + "    ·    " + score
		b.tooltip_text = b.text
		_rows.add_child(b)
		if item.id == _row.get("id"):
			selected = i
	if _matches.is_empty():
		var empty := UI.label("No matches yet." if Club.signed_in() or filter < 2 else SIGN_IN, 18, false, UI.SUBTLE)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows.add_child(empty)
	_select(selected)


func _select(index: int) -> void:
	_confirm = ""
	_row = _matches[index] if _matches else {}
	var item := _row
	for i in _matches.size():
		_rows.get_child(i).theme_type_variation = "Primary" if i == index else "Quiet"
	_map.plan = Data.Blueprint.new()
	var layout: String = draft if item.is_empty() else item.track
	var starter := item.is_empty() and (layout.is_empty() or not Data.valid_route(layout))
	if starter:
		layout = _map.plan.code()
	_map.route = Data.route(layout) if _map.plan.read(layout) else {}
	_map.visible = not _map.route.is_empty()
	_map.queue_redraw()
	if item.is_empty():
		_title.text = "Starter loop   ·   Local preview" if starter else "Your drawing   ·   Local preview"
		_meta.text = "Search by name or author. You can also try Examples in the editor."
	elif not _map.visible:
		_title.text = "Unavailable circuit"
		_meta.text = "This code cannot be opened on the current version."
	else:
		_title.text = ("This week   ·   " if item.featured else "") + item.name
		var rating := "No ratings yet"
		if item.votes:
			rating = "%.1f / 5   ·   %d %s" % [item.rating, item.votes, "rating" if item.votes == 1 else "ratings"]
		_meta.text = "%s   ·   %.2f km   ·   %s   ·   %s" % [
			item.author, _map.route.distance * .001, Data.jump_count(_map.route), rating]
	_actions()


func _actions() -> void:
	var enabled := _map.visible and not _row.is_empty()
	var busy := _api.busy()
	_refresh.disabled = busy
	_preview.disabled = not _map.visible
	_import.disabled = not enabled or busy
	_import.text = "Open" if _row.get("track") in Profile.circuits else "Add & open"
	_favorite.visible = enabled and Club.signed_in()
	_favorite.disabled = busy
	_favorite.text = "Unfavorite" if _row.get("favorite", false) else "Favorite"
	_withdraw.visible = enabled and _row.get("mine", false)
	_withdraw.disabled = busy
	_withdraw.text = "Confirm" if _confirm and _confirm == _row.get("id") else "Withdraw"
	_rating.visible = _favorite.visible and not _withdraw.visible
	for i in _stars.size():
		_stars[i].theme_type_variation = "Primary" if i < int(_row.get("stars", 0)) else "Quiet"
		_stars[i].disabled = busy
	if _publish:
		var listed := _source.any(func(entry): return entry.track == code)
		_publish.text = "Listed" if listed else "Publish"
		_publish.disabled = busy or listed


func _submit() -> void:
	var title := _name.text.strip_edges()
	if title.is_empty():
		_status.text = "Add a public name before publishing."
		_name.grab_focus()
		return
	if code and Club.signed_in():
		_request("publish", {"name": title, "track": code}, "A bot is checking the forward and reverse laps…")


func _save() -> void:
	_request("favorite", {"id": _row.id, "favorite": not _row.favorite}, "Updating favorites…")


func _rate(stars: int) -> void:
	_request("rate", {"id": _row.id, "rating": stars}, "Saving rating…")


func _remove() -> void:
	if _confirm != _row.id:
		_confirm = _row.id
		_status.text = "Confirm to withdraw this circuit from the public list. Local copies stay playable."
		_actions()
		return
	_request("withdraw", {"id": _row.id}, "Removing circuit…")


func _add() -> void:
	imported.emit(_row.track)


func _view() -> void:
	var preview := Preview.new()
	preview.track = _map.route
	_stage = preview
	_content.hide()
	add_child(preview)
	preview.canceled.connect(func():
		preview.queue_free()
		_stage = null
		_content.show()
		_preview.grab_focus())


func gamepad_default() -> Control:
	return _stage.gamepad_default() if _stage else _filter_buttons[_filter]


func gamepad_cycle(direction: int) -> void:
	if _stage:
		_stage.gamepad_cycle(direction)
	elif _matches:
		var index := posmod(_matches.find(_row) + direction, _matches.size())
		_select(index)
		_rows.get_child(index).grab_focus()


func back() -> void:
	if _stage:
		_stage.back()
	elif _saving:
		_status.text = "Waiting for the server to confirm the change…"
		return
	else:
		canceled.emit()
