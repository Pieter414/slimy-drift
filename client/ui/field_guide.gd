extends ColorRect
## Always attached to the invoking page. It cannot outlive a race setup
## that is replaced by Ready, host migration, a disconnect or a rematch.
const UI := preload("res://client/ui/widgets.gd")
const Book := preload("res://client/help/handbook.gd")
const Preview := preload("res://client/help/preview.gd")
const GROUP := "field_guide"
var _entries := Book.all()
var _current := 0
var _sections: Array[String] = []
var _section := ""
var _matches: Array[int] = []
var _index := PackedStringArray()
var _section_picker := UI.arrows("", _change_section.bind(-1), _change_section.bind(1), 20)
var _search := LineEdit.new()
var _list := UI.column(6)
var _scroll := ScrollContainer.new()
var _info := UI.column(9)
var _preview := Preview.new()
var _heading := UI.label("", 29, true)
var _stamp := UI.label("", 17, true, UI.PURPLE)
var _summary := UI.label("", 19, true)
var _advice := UI.label("", 18)
var _pause := UI.button("Pause", _toggle_preview, "Quiet", 46)
var _count := UI.centered(UI.label("", 17, true, UI.SUBTLE))
var _return_to: WeakRef
var _source: Control
var _id := ""
static var _bookmark := "first"
var _history := {}
var _layer: CanvasLayer


static func open(source: Control, key: String = "first", keyboard := false) -> void:
	if not is_instance_valid(source) or not source.is_visible_in_tree() or source.get_tree().has_group(GROUP):
		return
	var layer := CanvasLayer.new()
	layer.layer = 32
	source.add_child(layer)
	var panel := new()
	panel._source = source
	panel._layer = layer
	panel._id = _bookmark if key == "resume" else key
	panel._return_to = weakref(source.get_viewport().gui_get_focus_owner())
	layer.add_child(panel)
	if keyboard:
		# F1 leaves the invoking page visible. Keep Tab inside the guide.
		panel.gamepad_default().grab_focus()
	source.visibility_changed.connect(panel._check_source)


func _check_source() -> void:
	if not _source.is_visible_in_tree():
		back()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	add_to_group(GROUP)
	name = "FieldGuide"
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(.073, .045, .18, .90)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	center.add_child(card)
	var body := UI.column(10)
	card.add_child(body)
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 16, 0, 10))
	body.add_child(banner)
	var head := UI.row(12)
	banner.add_child(head)
	var mark := TextureRect.new()
	mark.texture = UI.icon("guide")
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.modulate = UI.MINT
	head.add_child(mark)
	head.add_child(UI.expand(UI.label("Field guide", 31, true, UI.PAPER)))
	_search.placeholder_text = "Search rules, controls, help…"
	_search.max_length = 60
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(431, 48)
	_search.add_theme_font_size_override("font_size", 19)
	_search.accessibility_name = "Search the entire field guide"
	head.add_child(_search)
	var done := UI.symbol(UI.button("Done", back, "Primary", 49), "check")
	done.custom_minimum_size.x = 135
	head.add_child(done)
	var row := UI.row(22)
	body.add_child(row)
	var left := UI.column()
	row.add_child(left)
	left.custom_minimum_size = Vector2(365, 470)
	left.add_child(_section_picker)
	_scroll.custom_minimum_size = Vector2(364, 403)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_scroll)
	_scroll.add_child(UI.expand(_list))
	var detail := PanelContainer.new()
	detail.add_theme_stylebox_override("panel", UI.shape(Color("f3eefb"), 18, 0, 15))
	row.add_child(detail)
	detail.add_child(_info)
	_info.custom_minimum_size = Vector2(504, 440)
	_info.alignment = BoxContainer.ALIGNMENT_CENTER
	var caption := UI.row()
	_info.add_child(caption)
	caption.add_child(UI.expand(_stamp))
	caption.add_child(_pause)
	_pause.text = "Play" if get_node("/root/Profile").reduced_motion else "Pause"
	_heading.clip_text = true
	_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_info.add_child(_heading)
	_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_info.add_child(_preview)
	for item: Label in [_summary, _advice]:
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_info.add_child(item)
	var foot := UI.row()
	body.add_child(foot)
	foot.add_child(UI.button("‹   Previous", gamepad_cycle.bind(-1), "Quiet", 46))
	foot.add_child(UI.expand(_count))
	foot.add_child(UI.button("Next   ›", gamepad_cycle.bind(1), "Quiet", 46))
	for i in _entries.size():
		var e := _entries[i]
		_index.append((" ".join([e.title, e.group, e.brief, e.tip, e.badge, e.key])).to_lower())
		if e.group not in _sections:
			_sections.append(e.group)
		if e.key == _id:
			_current = i
	_section = _entries[_current].group
	_search.text_changed.connect(_filter)
	_filter("")
	UI.focus(gamepad_default())


func _filter(query: String) -> void:
	_matches.clear()
	UI.clear(_list)
	var term := query.strip_edges().to_lower()
	var words := term.split(" ", false)
	var category := _section_picker.get_node("Value") as Label
	category.text = _section if term.is_empty() else "All sections"
	for i in _entries.size():
		var e := _entries[i]
		if term.is_empty():
			if _section != e.group:
				continue
		elif not _includes(_index[i], words):
			continue
		_matches.append(i)
		var b := UI.button(e.title, _show.bind(i), "Quiet", 49)
		b.clip_text = true
		b.accessibility_name = e.group + ". " + e.title
		b.add_theme_font_size_override("font_size", 19)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_entered.connect(_preview_focus.bind(i))
		_list.add_child(b)
	if _matches.is_empty():
		_preview.hide()
		_pause.hide()
		_stamp.text = "SEARCH"
		_heading.text = "No matches"
		_summary.text = "Try a shorter search, like “car” or “jump”."
		_advice.text = "Clear the search to browse a section."
		_count.text = "0 results"
	else:
		_show(_current if _matches.has(_current) else _matches[0])


static func _includes(description: String, words: PackedStringArray) -> bool:
	for word in words:
		if not description.contains(word):
			return false
	return true


func _preview_focus(index: int) -> void:
	if index != _current:
		_show(index)


func _show(index: int) -> void:
	_current = index
	var e := _entries[index]
	if _search.text.strip_edges().is_empty() and e.group == _section:
		_history[_section] = index
	var position := _matches.find(index)
	for j in _matches.size():
		_list.get_child(j).theme_type_variation = &"Primary" if j == position else &"Quiet"
	_stamp.text = e.badge.to_upper()
	_heading.text = e.title
	var heading_font := UI.STYLE.get_font("font", "Heading")
	var width := heading_font.get_string_size(e.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 29).x
	_heading.add_theme_font_size_override("font_size", mini(29, floori(29 * 503. / maxf(1., width))))
	_summary.text = e.brief
	_advice.text = e.tip
	_count.text = "%s    /    %d of %d" % [e.group, position + 1, _matches.size()]
	_preview.visible = e.demo != null
	_pause.visible = _preview.visible
	if _preview.visible:
		_preview.show_demo(e.demo)
	_scroll_target.call_deferred(index)


func _scroll_target(index: int) -> void:
	# Wait for the new section's buttons to receive actual rects.
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if is_visible_in_tree() and index == _current and _matches.has(index):
		_scroll.ensure_control_visible(_list.get_child(_matches.find(index)))


func _toggle_preview() -> void:
	_preview.pause(_preview.playing)
	_pause.text = "Play" if not _preview.playing else "Pause"


func _change_section(direction: int) -> void:
	_section = _sections[posmod(_sections.find(_section) + direction, _sections.size())]
	_search.text = ""
	_current = _history.get(_section, _current)
	_filter("")


func gamepad_default() -> Control:
	if _matches.has(_current):
		return _list.get_child(_matches.find(_current))
	return _search


func gamepad_cycle(direction: int) -> void:
	if not _matches.is_empty():
		_show(_matches[posmod(_matches.find(_current) + direction, _matches.size())])
		if Input.get_connected_joypads().size() > 0:
			gamepad_default().grab_focus()


func back() -> void:
	if not is_in_group(GROUP):
		return
	if _matches.has(_current):
		_bookmark = _entries[_current].key
	remove_from_group(GROUP)
	hide()
	_layer.queue_free()
	var target: Control = _return_to.get_ref() if _return_to else null
	if target and target.is_visible_in_tree():
		target.grab_focus()
