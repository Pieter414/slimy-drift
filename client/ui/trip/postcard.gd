extends Control
## The same postcard can be opened by a fresh chapter, the message bubble,
## an earned passport stamp or the final reunion. No save writes are needed.
signal closed
const UI := preload("res://client/ui/widgets.gd")
const Layout := preload("res://client/ui/trip/trip_layout.gd")
const Trip := preload("res://client/story/road_trip.gd")
const Data := preload("res://client/game/catalog.gd")
const Landmark := preload("res://client/ui/trip/landmark.gd")
const INTRO := "intro"
const PHONE := "phone"
const FINALE := "finale"
var _kind := ""
var _page := 0
var _stop: Dictionary
var _chat := []
var _continue: Button
var _page_root: Control
var _photo: Panel
var _enter: Tween


func open(state: Dictionary, stop: Dictionary, kind: String) -> void:
	name = "Postcard"
	_kind = kind
	_stop = stop
	match kind:
		INTRO:
			_chat = Trip.chapters()[stop.chapter].phone
		FINALE:
			_chat = Trip.ending()
		_:
			_chat = stop.phone.duplicate()
			if Trip.stars(state, stop.id):
				_chat.append(stop.after)
	_front()
	if kind == FINALE or (kind == INTRO and stop.chapter > 0):
		_stamp(stop.chapter if kind == FINALE else stop.chapter - 1)
	_messages()
	if not Profile.reduced_motion:
		_photo.rotation = -.11
		_photo.position.y -= 35.
		_enter = create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_enter.tween_property(_photo, "rotation", -.045, .41)
		_enter.tween_property(_photo, "position:y", 98., .46)


func _front() -> void:
	var chapter: Dictionary = Trip.chapters()[_stop.chapter]
	var end := _kind == FINALE
	_photo = Layout.card(self, Rect2(23, 98, 472, 473), Color("fffcee"))
	_photo.pivot_offset = _photo.size * .5
	_photo.rotation = -.045
	var preview := Layout.paper(_photo, Rect2(18, 18, 436, 319), UI.NIGHT, 10)
	preview.clip_children = CLIP_CHILDREN_ONLY
	Layout.image(preview, Rect2(Vector2.ZERO, preview.size),
		Layout.photo("bali" if end else _stop.track), true)
	var place: String = "BALI   /   DAY 73" if end else Data.tracks[_stop.track].name.to_upper()
	var ribbon := Layout.paper(preview, Rect2(16, 19, 265, 38), UI.NIGHT, 10)
	Layout.text(ribbon, Rect2(12, 1, 240, 36), place, 17, UI.PAPER, true, true)
	if end:
		_reunion(preview)
	else:
		var location := Layout.paper(preview, Rect2(335, 15, 86, 86), UI.PAPER, 43, 3)
		Layout.place(location, Landmark.new(_stop.chapter), Rect2(11, 11, 64, 64))
		var chapter_one: bool = _kind == INTRO and _stop.chapter == 0
		var car: String = _stop.car if _stop.car else chapter.model
		Layout.image(preview, Rect2(0, 138, 318, 182), Layout.car_photo(car))
		if chapter_one:
			Layout.portrait(preview, Rect2(96, 117, 85, 86), "Bloop", 0)
			Layout.portrait(preview, Rect2(279, 178, 144, 144), "GPS", 0)
			var review := Layout.paper(preview, Rect2(293, 147, 111, 42), UI.HONEY, 12, 3)
			Layout.image(review, Rect2(11, 9, 24, 24), UI.icon("star_fill"), false, UI.INK)
			Layout.text(review, Rect2(42, 2, 62, 38), "1.2 / 5", 19)
		else:
			Layout.portrait(preview, Rect2(273, 165, 157, 157), chapter.rival, _stop.chapter)
	var title: String = chapter.title
	var caption: String = chapter.summary
	if _kind == PHONE:
		title = _stop.title
		caption = "%s   •   %s" % [Data.tracks[_stop.track].name, "Optional detour" if _stop.side else "Main trip"]
	elif end:
		title = "Wish you were here!"
		caption = "Two towels. One sunburn. Eight new friends."
	Layout.text(_photo, Rect2(24, 344, 425, 48), title, 28, UI.INK, true, true)
	var note := Layout.paragraph(_photo, Rect2(29, 393, 415, 66), caption, 19, UI.SUBTLE)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tape := Layout.paper(_photo, Rect2(148, -12, 177, 39), Color("efffbf"), 1)
	tape.rotation = -.035
	tape.modulate.a = .76


func _stamp(index: int) -> void:
	var tag := Layout.card(self, Rect2(40, 594, 439, 59), UI.HONEY, 16)
	Layout.place(tag, Landmark.new(index), Rect2(15, 6, 47, 47))
	var title: String = Trip.chapters()[index].stamp
	var prefix := "Trip complete!  100%" if _kind == FINALE else "Passport stamp"
	Layout.text(tag, Rect2(75, 0, 351, 59), "%s   •   %s" % [prefix, title], 20, UI.INK, true, true)
	if not Profile.reduced_motion:
		tag.pivot_offset = tag.size * .5
		tag.scale = Vector2.ONE * .02
		tag.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(
			tag, "scale", Vector2.ONE, .25).set_delay(.32)


func _reunion(parent: Control) -> void:
	# The whole cast fits the group photo, including the co-driver.
	for i in 8:
		var x := 10 + (i % 4) * 101 + (0 if i < 4 else 19)
		var y := 59 if i < 4 else 131
		Layout.portrait(parent, Rect2(x, y, 105, 105), Trip.chapters()[i].rival, i)
	Layout.portrait(parent, Rect2(127, 199, 117, 117), "You", 0)
	Layout.portrait(parent, Rect2(210, 195, 127, 127), "Bloop", 0)
	var show := Confetti.new()
	Layout.place(parent, show, Rect2(Vector2.ZERO, parent.size))


func _messages() -> void:
	var refocus := is_instance_valid(_continue) and _continue.has_focus()
	if _page_root:
		remove_child(_page_root)
		_page_root.queue_free()
	_page_root = Layout.card(self, Rect2(528, 36, 548, 589), UI.NIGHT, 31)
	Layout.image(_page_root, Rect2(27, 29, 34, 34), UI.icon("chat"), false, UI.MINT)
	var chapter := "Chapter %d" % (_stop.chapter + 1)
	var heading := "Trip chat" if _kind == PHONE else ("Checking in" if _kind == FINALE else chapter)
	Layout.text(_page_root, Rect2(76, 22, 290, 47), heading, 29, UI.PAPER)
	Layout.button(_page_root, Rect2(407, 20, 119, 49), "Close",
		"Back" if _kind == PHONE else "Skip", closed.emit)
	var first := 3 * _page
	var pages := 2 if _kind == FINALE else 1
	var count := mini(3 if pages > 1 else 4, _chat.size() - first)
	var spacing := 103 if count == 4 else 128
	var start := int(292. - .5 * spacing * count)
	for i in count:
		var pair: PackedStringArray = _chat[first + i].split(": ", true, 1)
		var who: String = pair[0] if pair.size() == 2 else "Bloop"
		var words: String = pair[-1]
		var owner := who == "You"
		var y := start + spacing * i
		var icon_at := Rect2(448 if owner else 17, y + 9, 82, 82)
		var avatar := Layout.portrait(_page_root, icon_at, who, _stop.chapter)
		var bubble := Layout.paper(_page_root, Rect2(24 if owner else 107, y, 417, 96),
			UI.MINT if owner else UI.PAPER, 18)
		Layout.text(bubble, Rect2(15, 5, 386, 26), who, 17, Layout.PLUM)
		Layout.paragraph(bubble, Rect2(15, 30, 386, 58), words, 19)
		if not Profile.reduced_motion:
			avatar.pivot_offset = avatar.size * .5
			avatar.scale = Vector2.ONE * .83
			var pop := avatar.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pop.tween_property(avatar, "scale", Vector2.ONE, .24).set_delay(.10 * i)
	if pages == 1:
		var hint := "Map" if _kind == PHONE else "See route"
		_continue = Layout.button(_page_root, Rect2(24, 506, 500, 58), "Continue",
			hint, closed.emit, "Primary", "map", 22)
	else:
		var previous := Layout.button(_page_root, Rect2(24, 506, 151, 58), "Previous", "Previous",
			_show_page.bind(-1), "Quiet", "back")
		previous.disabled = _page == 0
		_continue = Layout.button(_page_root, Rect2(189, 506, 335, 58), "Continue",
			"Continue" if _page == 0 else "Back to the map", _show_page.bind(1), "Primary", "arrow", 21)
	if refocus:
		_continue.grab_focus()


func _show_page(direction: int) -> void:
	if _kind != FINALE:
		return
	if _page + direction > 1:
		closed.emit()
	elif _page + direction >= 0:
		_page += direction
		_messages()


func gamepad_default() -> Control:
	return _continue


func gamepad_cycle(_direction: int) -> void:
	if _kind == FINALE:
		_show_page(1 if _page == 0 else -1)


class Confetti extends Control:
	var _elapsed := 0.


	func _ready() -> void:
		set_process(not Profile.reduced_motion)


	func _process(delta: float) -> void:
		_elapsed += delta
		if _elapsed >= 3.4:
			set_process(false)
		queue_redraw()


	func _draw() -> void:
		for burst in 3:
			var amount := .9 if Profile.reduced_motion else minf(1., fposmod(_elapsed + burst * .36, 1.2))
			var origin := Vector2(70 + 143 * burst, 89 if burst == 1 else 247)
			var tone: Color = [UI.HONEY, UI.MINT, Color("ffb6ed")][burst]
			for n in 14:
				var angle := Vector2.from_angle(n * TAU / 14.) * 63.
				var at := origin + Vector2(0, 19 * amount * amount)
				draw_line(at + angle * amount * .75, at + angle * amount, tone, 4., true)
