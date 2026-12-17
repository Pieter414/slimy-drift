extends Control
## The album is reconstructed from earned stars. A player can revisit a
## memory even when they last drove the route on a different device.
signal closed
signal visit(id: String, kind: String)
const UI := preload("res://client/ui/widgets.gd")
const Layout := preload("res://client/ui/trip/trip_layout.gd")
const Trip := preload("res://client/story/road_trip.gd")
const Data := preload("res://client/game/catalog.gd")
const Landmark := preload("res://client/ui/trip/landmark.gd")
const Postcard := preload("res://client/ui/trip/postcard.gd")
var _state: Dictionary
var _chapter := -1
var _stamps: Array[Button] = []
var _memories: Array = []
var _index := 0
var _page: Panel
var _heading: Label
var _scene: TextureRect
var _cast: Control
var _subtitle: Label
var _caption: Label
var _story: Button
var _ending: Button
var _travel: Button
var _previous: Button
var _next: Button


func open(state: Dictionary, id: String) -> void:
	name = "PassportBook"
	_state = state
	var progress := Trip.progress(state)
	Layout.text(self, Rect2(3, 2, 496, 49), "Travel passport", 35)
	Layout.button(self, Rect2(947, 0, 149, 52), "Back", "Back", closed.emit, "Quiet", "back")
	var binder := Layout.card(self, Rect2(0, 70, 1096, 590), UI.NIGHT)
	var paper := Layout.paper(binder, Rect2(8, 8, 526, 574), UI.PAPER, 17)
	_page = Layout.paper(binder, Rect2(562, 8, 526, 574), UI.PAPER, 17)
	for i in 11:
		Layout.paper(binder, Rect2(507, 37 + i * 50, 81, 19), UI.INK, 9)
		Layout.paper(binder, Rect2(510, 39 + i * 50, 75, 11), Color("aca1ce"), 7)
		Layout.paper(binder, Rect2(520, 40 + i * 50, 55, 3), UI.PAPER, 3)
	Layout.text(paper, Rect2(25, 15, 454, 43), "Stamps   %d / 8" % progress.chapters, 29)
	Layout.text(paper, Rect2(26, 55, 458, 30), "Clear a chapter final to collect its stamp.", 18, UI.SUBTLE, false)
	for i in Trip.chapters().size():
		_stamp(paper, i)
	var miles := Layout.paper(paper, Rect2(24, 467, 457, 87), Layout.PLUM, 15)
	var scores := [
		["flag", "%d / %d stops" % [progress.main, Trip.MAIN_COUNT]],
		["map", "%d / %d detours" % [progress.side, Trip.SIDE_COUNT]],
		["star_fill", "%d / %d stars" % [progress.stars, Trip.missions().size() * 3]],
		["garage", "%d / %d cars" % [progress.cars.size(), Data.cars.size()]],
	]
	for n in scores.size():
		var x := 15 + (n % 2) * 222
		var y := 7 if n < 2 else 44
		Layout.image(miles, Rect2(x, y + 4, 25, 25), UI.icon(scores[n][0]), false, UI.HONEY)
		Layout.text(miles, Rect2(x + 34, y, 173, 33), scores[n][1], 18, UI.PAPER)
	var places := "%d / %d tracks   •   %d%% of the trip" % [progress.tracks.size(), Data.tracks.size(), progress.percent]
	Layout.text(self, Rect2(485, 2, 435, 48), places, 22, UI.INK, true, true)
	_album()
	_browse(Trip.mission(id).chapter, id)


func _stamp(page: Panel, chapter: int) -> void:
	var rows := Trip.missions(chapter)
	var accessible := Trip.available(_state, rows[0].id)
	var earned := Trip.stars(_state, rows[4].id) > 0
	var meta: Dictionary = Trip.chapters()[chapter]
	var pos := Vector2(25 + 235 * (chapter % 2), 95 + 92 * floori(chapter / 2.))
	var stamp := Layout.button(page, Rect2(pos, Vector2(220, 79)), "Stamp%d" % (chapter + 1), "",
		_select.bind(chapter))
	stamp.focus_entered.connect(_browse.bind(chapter))
	stamp.accessibility_name = "Chapter %d, %s. %s" % [chapter + 1, meta.title,
		meta.stamp if earned else ("Not yet stamped" if accessible else "Locked")]
	_stamps.append(stamp)
	var emblem := Layout.paper(stamp, Rect2(9, 9, 60, 60), UI.PAPER, 30, 2)
	if accessible:
		var mark := Landmark.new(chapter)
		Layout.place(emblem, mark, Rect2(6, 6, 48, 48))
		if not earned:
			mark.modulate.a = .42
	else:
		Layout.image(emblem, Rect2(16, 16, 28, 28), UI.icon("lock"), false, UI.SUBTLE)
	Layout.text(stamp, Rect2(78, 10, 133, 30), "CHAPTER %d" % (chapter + 1), 15, Layout.PLUM)
	var note: String = meta.stamp if earned else (meta.rival if accessible else "Locked")
	Layout.text(stamp, Rect2(78, 33, 133, 33), note, 19)


func _album() -> void:
	_heading = Layout.text(_page, Rect2(45, 14, 459, 45), "", 28, UI.INK, true, true)
	var frame := Layout.paper(_page, Rect2(46, 71, 455, 211), UI.INK, 14)
	frame.clip_children = CLIP_CHILDREN_ONLY
	_scene = Layout.image(frame, Rect2(Vector2.ZERO, frame.size), null, true)
	_cast = Layout.portrait(frame, Rect2(320, 73, 129, 129), "Bloop", 0)
	_subtitle = Layout.text(_page, Rect2(105, 293, 337, 58), "", 20, Layout.PLUM, true, true)
	_previous = Layout.arrow(_page, Vector2(45, 295), "Previous photo", gamepad_cycle.bind(-1), true)
	_next = Layout.arrow(_page, Vector2(448, 295), "Next photo", gamepad_cycle.bind(1), false)
	_caption = Layout.paragraph(_page, Rect2(47, 355, 459, 69), "", 19)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_story = Layout.button(_page, Rect2(45, 431, 456, 52), "Intro", "Read chapter intro",
		_open_intro, "Quiet", "chat")
	_ending = Layout.button(_page, Rect2(280, 431, 221, 52), "Finale", "Reunion",
		func(): visit.emit(Trip.LAST, Postcard.FINALE), "", "camera")
	_travel = Layout.button(_page, Rect2(45, 499, 456, 54), "Visit", "Go to stop",
		_visit, "Primary", "map", 21)
	_ending.focus_neighbor_left = _ending.get_path_to(_story)
	_ending.focus_neighbor_bottom = _ending.get_path_to(_travel)


func _select(chapter: int) -> void:
	_browse(chapter)
	if not _travel.disabled:
		_travel.grab_focus()


func _browse(chapter: int, id := "") -> void:
	if _chapter == chapter:
		return
	_chapter = chapter
	for index in _stamps.size():
		_stamps[index].theme_type_variation = "Primary" if index == chapter else "Quiet"
	var rows := Trip.missions(chapter)
	var accessible := Trip.available(_state, rows[0].id)
	var meta: Dictionary = Trip.chapters()[chapter]
	_memories.clear()
	_index = 0
	for stop: Dictionary in rows:
		if Trip.stars(_state, stop.id):
			if stop.id == id:
				_index = _memories.size()
			_memories.append(stop)
	Layout.update(_heading, "%d. %s" % [chapter + 1, meta.title], 28)
	_story.disabled = not accessible
	_ending.visible = chapter == Trip.chapters().size() - 1 and Trip.stars(_state, Trip.LAST) > 0
	_story.text = "Chapter intro" if _ending.visible else "Read chapter intro"
	_story.size.x = 221 if _ending.visible else 456
	_story.focus_neighbor_right = _story.get_path_to(_ending) if _ending.visible else NodePath()
	_travel.focus_neighbor_top = _travel.get_path_to(_story)
	_travel.disabled = not accessible
	_travel.text = "Go to stop" if _memories else ("Go to chapter" if accessible else "Chapter locked")
	_cast.visible = accessible
	_scene.modulate = Color.WHITE if accessible else Color("745489")
	_previous.disabled = _memories.size() <= 1
	_next.disabled = _previous.disabled
	if _memories:
		_photo()
	else:
		_scene.texture = Layout.photo(rows[0].track)
		_cast.present(meta.rival, chapter)
		Layout.update(_subtitle, "Meet %s" % meta.rival if accessible else "No photos yet", 20)
		_caption.text = "Earn stars to fill this page with photos." if accessible else Trip.locked_reason(_state, rows[0].id)


func _photo() -> void:
	var stop: Dictionary = _memories[_index]
	_scene.texture = Layout.photo(stop.track)
	var line: String = stop.after
	var speaker := line.split(": ", true, 1)
	_cast.present(speaker[0] if speaker.size() > 1 else "Bloop", _chapter)
	Layout.update(_subtitle, "%d / %d   •   %s" % [_index + 1, _memories.size(), stop.title], 20)
	_caption.text = line


func _open_intro() -> void:
	visit.emit(Trip.missions(_chapter)[0].id, Postcard.INTRO)


func _visit() -> void:
	visit.emit(_memories[_index].id if _memories else Trip.missions(_chapter)[0].id, "")


func gamepad_default() -> Control:
	return _stamps[_chapter]


func gamepad_cycle(direction: int) -> void:
	if _memories.size() > 1:
		_index = posmod(_index + direction, _memories.size())
		_photo()
