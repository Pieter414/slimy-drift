extends Control
## Story setup lives only for the duration of a trip to this screen. Main
## commits the preferred car and resume point once it has accepted a race.
signal closed
signal depart(id: String, car: String, assist: bool)
signal practice(id: String, car: String)
signal play_with_friends(id: String)
signal chapter_changed(chapter: int)

const Trip := preload("res://client/story/road_trip.gd")
const Events := preload("res://client/driving/events.gd")
const UI := preload("res://client/ui/widgets.gd")
const Guide := preload("res://client/ui/field_guide.gd")
const Layout := preload("res://client/ui/trip/trip_layout.gd")
const Island := preload("res://client/ui/trip/island.gd")
const Ticket := preload("res://client/ui/trip/ticket.gd")
const Options := preload("res://client/ui/trip/trip_options.gd")
const Garage := preload("res://client/ui/trip/trip_garage.gd")
const Postcard := preload("res://client/ui/trip/postcard.gd")
const Passport := preload("res://client/ui/trip/passport.gd")
const WATERS := [
	["b0f6e4", "35bfd6"], ["ffdfec", "6bd9ec"], ["ffe6b2", "88c8fc"], ["bcffde", "43dac1"],
	["ffdda9", "ffa88e"], ["d8febb", "55d7bc"], ["cfccff", "80a4fb"], ["a3fada", "37d7dc"],
]

var initial_id := ""
var after_win := false
var selected_id := ""
var _state: Dictionary
var _stats: Dictionary
var _stop: Dictionary
var _chapter := -1
var _preferred := ""
var _car := ""
var _shell := Control.new()
var _body := Control.new()
var _island := Island.new()
var _ticket := Ticket.new()
var _title: Label
var _number: Label
var _previous: Button
var _next: Button
var _bubble: Button
var _speaker: Control
var _rival: Control
var _preview: Label
var _sender: Label
var _popup: Control
var _return_to: Control


func _ready() -> void:
	name = "TravelBoard"
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_state = Trip.sanitize(Profile.story)
	_stats = Trip.progress(_state)
	_preferred = _state.car
	Layout.place(self, _shell, Rect2(Vector2.ZERO, Layout.PAGE))
	Layout.place(_shell, _body, Rect2(Vector2.ZERO, Layout.PAGE))
	resized.connect(_layout)
	_layout()
	_header()
	_map()
	var target: String = initial_id if Trip.available(_state, initial_id) else _state.resume
	var postcard := ""
	if after_win and Trip.stars(_state, initial_id):
		if initial_id == Trip.LAST:
			postcard = Postcard.FINALE
		else:
			target = Trip.next_id(_state)
			if Trip.mission(initial_id).rival and _stats.main < Trip.MAIN_COUNT:
				postcard = Postcard.INTRO
	elif initial_id.is_empty() and _stats.main == 0 and _state.fails.is_empty():
		postcard = Postcard.INTRO
	show_stop(target)
	if postcard:
		_read(postcard)
	else:
		UI.focus(gamepad_default())


func _layout() -> void:
	var inset := Profile.safe_insets(self)
	var canvas := size - Vector2(inset.x + inset.z, inset.y + inset.w)
	var factor := maxf(.01, minf(canvas.x / Layout.PAGE.x, canvas.y / Layout.PAGE.y))
	_shell.scale = Vector2.ONE * factor
	_shell.position = (Vector2(inset.x, inset.y) + (canvas - Layout.PAGE * factor) * .5).round()
	queue_redraw()


func _draw() -> void:
	var sky := Color(WATERS[_chapter][0])
	var sea := Color(WATERS[_chapter][1])
	draw_polygon([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)], [sky, sky, sea, sea])
	var line := _shell.position.y + 67. * _shell.scale.y
	draw_set_transform(Vector2.ZERO, 0., _shell.scale)
	var extent := size / _shell.scale
	var rng := RandomNumberGenerator.new()
	rng.seed = 453
	for i in 95:
		var at := Vector2(rng.randf_range(0, extent.x), rng.randf_range(0, extent.y))
		var tone := Color(UI.PAPER, rng.randf_range(.20, .40))
		if i % 3 == 0:
			draw_line(at - Vector2(5, 0), at + Vector2(5, 0), tone, 2., true)
			draw_line(at - Vector2(0, 5), at + Vector2(0, 5), tone, 2., true)
		else:
			draw_line(at - Vector2(12, 0), at + Vector2(13, 0), tone, 3., true)
			draw_line(at + Vector2(5, 6), at + Vector2(19, 6), tone, 2., true)
	draw_set_transform(Vector2.ZERO)
	if _body.visible:
		draw_rect(Rect2(0, 0, size.x, line), UI.NIGHT)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(UI.PURPLE, .24))


func _header() -> void:
	Layout.image(_body, Rect2(0, 6, 39, 39), UI.icon("map"), false, UI.HONEY)
	Layout.text(_body, Rect2(49, 0, 391, 53), "The World’s Worst Road Trip", 28, UI.PAPER)
	var resume := Layout.button(_body, Rect2(456, 0, 240, 52), "ResumeTrip", "", _resume)
	resume.accessibility_name = "Resume trip. %d percent complete" % _stats.percent
	resume.tooltip_text = "Find the next stop"
	Layout.text(resume, Rect2(16, 0, 146, 32), "Resume   %d / %d" % [_stats.main, Trip.MAIN_COUNT], 17)
	Layout.text(resume, Rect2(171, 0, 58, 32), "%d%%" % _stats.percent, 17, UI.PURPLE, true, true)
	Layout.paper(resume, Rect2(16, 33, 208, 9), Color("bcafd9"), 5)
	if _stats.percent:
		var width: float = 208. * _stats.main / Trip.MAIN_COUNT
		var fill := Layout.paper(resume, Rect2(16, 33, width, 9), UI.PURPLE, 5)
		if after_win and not Profile.reduced_motion and Trip.stars(_state, initial_id) and not Trip.mission(initial_id).side:
			fill.size.x = width - 208. / Trip.MAIN_COUNT
			fill.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(
				fill, "size:x", width, .52)
	Layout.button(_body, Rect2(714, 0, 168, 52), "Passport", "Passport", _passport, "", "camera", 20)
	var help := Layout.button(_body, Rect2(896, 0, 55, 52), "Help", "",
		func(): Guide.open(self, "road_trip"), "Quiet", "help")
	help.accessibility_name = "Story guide"
	Layout.button(_body, Rect2(965, 0, 131, 52), "Back", "Back", back, "Quiet", "back")


func _map() -> void:
	_number = Layout.text(_body, Rect2(68, 75, 474, 27), "", 17, Layout.PLUM, true, true)
	_title = Layout.text(_body, Rect2(68, 97, 474, 43), "", 32, UI.INK, true, true)
	_previous = Layout.arrow(_body, Vector2(0, 82), "Previous chapter", gamepad_cycle.bind(-1), true)
	_next = Layout.arrow(_body, Vector2(553, 82), "Next chapter", gamepad_cycle.bind(1), false)
	_previous.focus_neighbor_right = _previous.get_path_to(_next)
	_next.focus_neighbor_left = _next.get_path_to(_previous)
	_island.name = "Island"
	Layout.place(_body, _island, Rect2(0, 143, 610, 380))
	_island.selected.connect(show_stop)
	_island.enter_ticket.connect(func(): _ticket.primary().grab_focus())
	_legend()
	_ticket.name = "Ticket"
	Layout.place(_body, _ticket, Rect2(630, 80, 466, 581))
	_ticket.start.connect(_depart.bind(false))
	_ticket.pick_car.connect(_garage)
	_ticket.show_options.connect(_options)
	_ticket.resume_trip.connect(_resume)
	_bubble = Layout.button(_body, Rect2(0, 554, 607, 105), "ReadChat", "", _read.bind(Postcard.PHONE))
	_speaker = Layout.portrait(_bubble, Rect2(10, 7, 89, 89), "Bloop", 0)
	_sender = Layout.text(_bubble, Rect2(109, 8, 438, 27), "", 17, UI.PURPLE)
	_preview = Layout.paragraph(_bubble, Rect2(109, 34, 433, 58), "", 19)
	Layout.image(_bubble, Rect2(553, 35, 32, 32), UI.icon("chat"), false, UI.PURPLE)


func _legend() -> void:
	var number := Layout.paper(_body, Rect2(27, 511, 32, 32), UI.PAPER, 16, 3)
	Layout.text(number, Rect2(0, 0, 32, 32), "1", 18, UI.INK, true, true)
	Layout.text(_body, Rect2(69, 510, 130, 34), "Main route", 19)
	var letter := Layout.paper(_body, Rect2(225, 512, 29, 29), UI.PURPLE, 7, 3)
	letter.pivot_offset = letter.size * .5
	letter.rotation = PI * .25
	Layout.text(_body, Rect2(225, 512, 29, 29), "A", 16, UI.PAPER, true, true)
	Layout.text(_body, Rect2(268, 510, 181, 34), "Optional detour", 19)
	_rival = Layout.portrait(_body, Rect2(464, 506, 41, 41), "Rival", 0)
	Layout.text(_body, Rect2(516, 510, 90, 34), "Rival", 19)


func show_stop(id: String) -> void:
	if _popup or selected_id == id or not Trip.mission(id):
		return
	selected_id = id
	_stop = Trip.mission(id)
	var changed: bool = _chapter != _stop.chapter
	if changed:
		_chapter = _stop.chapter
		queue_redraw()
		_rival.present(Trip.chapters()[_chapter].rival, _chapter)
		_island.set_map(_state, _chapter)
		var pins := _island.stops
		_previous.focus_neighbor_bottom = _previous.get_path_to(pins[0])
		pins[0].focus_neighbor_top = pins[0].get_path_to(_previous)
		pins[1].focus_neighbor_top = pins[1].get_path_to(_previous)
		_next.focus_neighbor_bottom = _next.get_path_to(pins[4])
		pins[4].focus_neighbor_top = pins[4].get_path_to(_next)
		var count := 0
		for entry: Dictionary in Trip.missions(_chapter):
			if not entry.side and Trip.stars(_state, entry.id):
				count += 1
		_number.text = "CHAPTER   %d / 8     •     %d / 5   STOPS" % [_chapter + 1, count]
		Layout.update(_title, Trip.chapters()[_chapter].title, 32)
	_island.mark(id)
	var allowed := Trip.available(_state, id)
	_car = _stop.car if _stop.car else _preferred
	_ticket.present(_state, _stop, _car)
	var message: String = _stop.phone[0] if allowed else "Bloop: Clear the previous stops to read this chat."
	if Trip.stars(_state, id):
		message = _stop.after
	var words := message.split(": ", true, 1)
	var name_tag := words[0] if words.size() == 2 else "Bloop"
	_speaker.present(name_tag, _chapter)
	_sender.text = name_tag + ("   •   Read chat" if allowed else "   •   Chat locked")
	_preview.text = words[-1]
	_bubble.disabled = not allowed
	_bubble.accessibility_name = _sender.text + ". " + _preview.text
	var pin := _island.stops[Trip.missions(_chapter).find(_stop)]
	for item: Control in [_ticket.garage, _ticket.options, _ticket.primary(), _bubble]:
		item.focus_neighbor_left = item.get_path_to(pin)
	_island.stops[4].focus_neighbor_right = _island.stops[4].get_path_to(_ticket.primary())
	_next.focus_neighbor_right = _next.get_path_to(_ticket.primary())
	_bubble.focus_neighbor_top = _bubble.get_path_to(pin)
	if allowed:
		_ticket.drive.focus_neighbor_left = _ticket.drive.get_path_to(_ticket.options)
		_ticket.garage.focus_neighbor_top = _ticket.garage.get_path_to(_next)
		_ticket.options.focus_neighbor_left = _ticket.options.get_path_to(_bubble)
	if changed:
		chapter_changed.emit(_chapter)


func _resume() -> void:
	show_stop(Trip.next_id(_state))
	_ticket.primary().grab_focus()


func _insert(page: Control) -> void:
	_return_to = get_viewport().gui_get_focus_owner()
	_popup = page
	_body.hide()
	if page is Garage:
		add_child(page)
	else:
		Layout.place(_shell, page, Rect2(Vector2.ZERO, Layout.PAGE))
	queue_redraw()


func _dismiss() -> void:
	_popup.get_parent().remove_child(_popup)
	_popup.queue_free()
	_popup = null
	_body.show()
	queue_redraw()
	if is_instance_valid(_return_to) and _return_to.is_visible_in_tree():
		_return_to.grab_focus()
	else:
		UI.focus(_ticket.primary())
	_return_to = null


func _read(kind: String) -> void:
	if _popup or not Trip.available(_state, selected_id):
		return
	var page := Postcard.new()
	page.closed.connect(_dismiss)
	_insert(page)
	page.open(_state, _stop, kind)
	UI.focus(page.gamepad_default())


func _garage() -> void:
	if _popup or not Trip.available(_state, selected_id):
		return
	var page := Garage.new()
	page.canceled.connect(_dismiss)
	page.picked.connect(_choose_car)
	_insert(page)
	page.for_stop(_state, _stop, _car)


func _choose_car(id: String) -> void:
	if id not in Trip.cars(_state, selected_id):
		return
	_car = id
	if not _stop.car:
		_preferred = id
	_ticket.present(_state, _stop, _car)
	_dismiss()


func _options() -> void:
	if _popup or not Trip.available(_state, selected_id):
		return
	var page := Options.new()
	page.closed.connect(_dismiss)
	page.assisted.connect(_depart.bind(true))
	page.practice.connect(_practice)
	page.host.connect(_host)
	_insert(page)
	page.open(_state, _stop)
	UI.focus(page.gamepad_default())


func _depart(assist: bool) -> void:
	if _car not in Trip.cars(_state, selected_id):
		return
	if assist and not Trip.can_assist(_state, selected_id):
		return
	depart.emit(selected_id, _car, assist)


func _practice() -> void:
	if not Events.platform(_stop.event) and _car in Trip.cars(_state, selected_id):
		_dismiss()
		practice.emit(selected_id, _car)


func _host() -> void:
	if Trip.available(_state, selected_id):
		play_with_friends.emit(selected_id)


func _passport() -> void:
	if _popup:
		return
	var book := Passport.new()
	book.closed.connect(_dismiss)
	book.visit.connect(_visit)
	_insert(book)
	book.open(_state, selected_id)
	UI.focus(book.gamepad_default())


func _visit(id: String, kind: String) -> void:
	_dismiss()
	show_stop(id)
	if kind:
		_read(kind)
	else:
		_ticket.primary().grab_focus()


func back() -> void:
	if _popup is Garage:
		_popup.back()
	elif _popup:
		_dismiss()
	else:
		closed.emit()


func gamepad_default() -> Control:
	return _popup.gamepad_default() if _popup else _ticket.primary()


func gamepad_cycle(direction: int) -> void:
	if _popup:
		if _popup.has_method("gamepad_cycle"):
			_popup.gamepad_cycle(direction)
		return
	var index := posmod(_chapter + direction, Trip.chapters().size())
	var was_pin := get_viewport().gui_get_focus_owner() in _island.stops
	var rows := Trip.missions(index)
	var next: String = rows[0].id
	for stop: Dictionary in rows:
		if Trip.available(_state, stop.id) and not Trip.stars(_state, stop.id):
			next = stop.id
			break
	show_stop(next)
	if was_pin:
		_island.stops[rows.find(_stop)].grab_focus()
	elif not get_viewport().gui_get_focus_owner():
		UI.focus(gamepad_default())
