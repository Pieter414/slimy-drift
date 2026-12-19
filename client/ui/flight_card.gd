extends Control
## A short broadcast-style opener. The server clock selects the same shot
## on every device, even when a driver reconnects midway through the tour.
signal skip_requested
signal pause_requested

const UI := preload("res://client/ui/widgets.gd")
const Events := preload("res://client/driving/events.gd")
const Data := preload("res://client/game/catalog.gd")
const Vistas := preload("res://client/world/vistas.gd")
const START_MS := 9000
const TINT := {
	"tide": Color("58f1dd"), "mesa": Color("ffb15c"), "grove": Color("ddaaff"),
	"neon": Color("55e3ff"), "sakura": Color("ff99c7"), "paris": Color("ffb763"),
	"fuji": Color("95d8ff"), "bali": Color("43ebcc"), "monaco": Color("ff947b"),
	"amalfi": Color("ffdf60"), "aurora": Color("85ffde"), "caldera": Color("ff9665"),
	"swiss": Color("87e0ff"), "jakarta": Color("ffc961"), "dragon": Color("ff8975"),
	"kitchen": Color("ffd377"), "port": Color("65e6e3"), "junction": Color("fc9df7"),
	"himalaya": Color("a9edff"), "shibuya": Color("ff8ad9"), "bath": Color("83edf4"),
	"airport": Color("ffc097"), "wall": Color("ff9f87"), "build": Color("ffcb56"),
	"bedroom": Color("bdaaff"), "orbit": Color("75e8ff"), "stone": Color("ffb46f"),
	"dino": Color("abf777"),
	"puncak": Color("abff81"),
	"banjir": Color("58e6ff"),
	"kelok": Color("ffc05d"),
	"pasar": Color("ffb168"),
	"bromo": Color("ffb36d"),
	"mudik": Color("6af3f9"),
	"bolivia": Color("d7f783"),
	"venice": Color("70f9e7"),
	"antarctic": Color("9efdfd"),
	"volcano": Color("ff9467"),
	"grocery": Color("ffe36c"),
	"stomach": Color("b7ff73"),
}

var _lens: Camera3D
var _shots: Array
var _shot := -1
var _elapsed := 0.0
var _duration_ms := 6000
var _lap_text := ""
var _song := ""
var _circuit: Dictionary
var _outline := PackedVector2Array()
var _safe: Vector4
var _tint: Color
var _skip: Button
var _pause: Button
var _plate := UI.shape(Color(0.086, 0.052, 0.20, 0.88), 24)
var _badge: StyleBoxFlat
var _online := false
var _event := ""
var _song_icon := UI.icon("audio")
var _panel := UI.shape(Color(UI.NIGHT, .94), 20)
var _edge := UI.shape(UI.MINT, 5)
var _directions := ""
var _arena := false
var _story_badge := ""


func set_mission(stop: Dictionary, goal: String) -> void:
	_story_badge = "DETOUR" if stop.side else "STORY   %02d" % (stop.chapter + 1)
	_directions = stop.title
	_lap_text = goal


func setup(world: Node3D, track: Dictionary, laps: int, online: bool, event := "") -> void:
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_circuit = track
	var style: String = track.get("theme", track.id)
	_song = Sound.track_title(style)
	_online = online
	_arena = Events.platform(event)
	_event = Events.title(event)
	_directions = ("Reverse  ·  " if track.get("reverse", false) else "") + str(Data.ROUTES.get(track.id, "Track Workshop"))
	_shots = Vistas.shots(track.id, track.get("reverse", false), track)
	_tint = TINT.get(style, UI.MINT)
	_badge = UI.shape(_tint, 8)
	_edge.bg_color = _tint
	_lap_text = "%.2f km   ·   %s   ·   %d %s" % [
		track.distance / 1000.0, Data.jump_count(track), laps, "lap" if laps == 1 else "laps"]
	if _arena:
		_lap_text = "Arena    /    " + ("Survive the shrinking ring" if event == "arena" else "Hide from the seeker")
		_directions = _event
	_lens = Camera3D.new()
	_lens.name = "Drone"
	Vistas.configure_lens(_lens)
	world.add_child(_lens)
	_pause = UI.button("", pause_requested.emit, "Quiet", 58)
	_pause.icon = preload("res://client/ui/art/pause.svg")
	_pause.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause.accessibility_name = "Race menu"
	_pause.focus_mode = FOCUS_NONE
	_pause.add_theme_stylebox_override("normal", UI.shape(Color(UI.INK, .84), 17))
	add_child(_pause)
	_skip = UI.button("Skip", skip_requested.emit, "Primary", 58)
	_skip.name = "SkipIntro"
	_skip.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.symbol(_skip, "arrow")
	_skip.focus_mode = FOCUS_NONE
	_skip.visible = not online
	add_child(_skip)
	resized.connect(_layout)
	_layout()
	hide()


func _layout() -> void:
	if not _skip:
		return
	_safe = Profile.safe_insets(self) + Vector4(38, 30, 38, 27)
	_pause.size = Vector2(64, 58)
	_pause.position = Vector2(size.x - _safe.z - 64, _safe.y)
	_skip.size = Vector2(152, 58)
	_skip.position = Vector2(size.x - _safe.z - 152, size.y - _safe.w - 48 - 58)
	var bounds := Rect2(_circuit.path[0], Vector2.ZERO)
	for point: Vector2 in _circuit.path:
		bounds = bounds.expand(point)
	var factor := 116.0 / maxf(bounds.size.x, bounds.size.y)
	_outline.clear()
	for point: Vector2 in _circuit.path:
		_outline.append((point - bounds.get_center()) * factor)
	_outline.append(_outline[0])


func travel(time_ms: int, countdown := 3) -> void:
	if not visible:
		show()
		_lens.make_current()
	_duration_ms = START_MS - countdown * 1000
	_elapsed = clampf(float(time_ms + START_MS) / _duration_ms, 0.0, 1.0)
	var index := mini(floori(_elapsed * _shots.size()), _shots.size() - 1)
	var shot: Array = _shots[index]
	var t := _elapsed * _shots.size() - index
	# Keep the camera moving through the cut, easing only the first/last frames.
	t = lerpf(t, smoothstep(0, 1, t), 0.22)
	Vistas.aim(_lens, shot, .45 if Profile.reduced_motion else t)
	if _shot != index:
		_shot = index
		_lens.reset_physics_interpolation()
	queue_redraw()


func finish(chase: Camera3D) -> void:
	if visible:
		hide()
		chase.make_current()
		chase.reset_physics_interpolation()


func _type(text: String, pos: Vector2, pixels: int, color: Color, width: float, centered := false) -> void:
	var font := UI.STYLE.get_font("font", "Heading")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var font_size := mini(pixels, floori(pixels * width / maxf(1, w)))
	var align := HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(font, pos.round(), text, align, width, font_size, color)


func _draw() -> void:
	if _shot < 0:
		return
	var base := size.y - _safe.w
	var right := size.x - _safe.z
	var n := Data.tracks.keys().find(_circuit.id) + 1
	if not _song.is_empty() and Profile.music > 0 and Profile.master > 0:
		var music := Vector2(_safe.x, _safe.y)
		var font := UI.STYLE.get_font("font", "Heading")
		var span := font.get_string_size(_song, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		draw_style_box(_plate, Rect2(music, Vector2(span + 72, 46)))
		draw_texture_rect(_song_icon, Rect2(music + Vector2(15, 10), Vector2.ONE * 26.), false, _tint)
		_type(_song, music + Vector2(52, 30), 19, UI.PAPER, span + 2)

	var enter := 1. if Profile.reduced_motion else smoothstep(.0, .055, _elapsed)
	var lower := Vector2(_safe.x - 45. * (1. - enter), base - 192)
	var w := minf(696., right - _safe.x - 212.)
	var plate := Rect2(lower, Vector2(w, 162))
	draw_style_box(_panel, plate)
	draw_style_box(_edge, Rect2(lower + Vector2(11, 25), Vector2(6,112)))
	var badge := Rect2(lower + Vector2(179, 19), Vector2(127, 28))
	draw_style_box(_badge, badge)
	var tag := "ARENA" if _arena else ("CIRCUIT  %02d" % n if n else "CUSTOM")
	if _story_badge:
		tag = _story_badge
	_type(tag, badge.position + Vector2(0, 20), 16, UI.INK, 127, true)
	_type(_directions, lower + Vector2(319, 40), 18, _tint, w - 340.)
	_type(_circuit.name, lower + Vector2(176, 102), 52, UI.PAPER, w - 199.)
	_type(_lap_text, lower + Vector2(179, 137), 21, UI.PAPER, w - 200.)
	draw_set_transform(lower + Vector2(94, 81))
	if _arena:
		draw_circle(Vector2.ZERO, 52, _tint, false, 6., true)
		draw_circle(Vector2.ZERO, 37, Color(_tint, .55), false, 4., true)
		draw_circle(Vector2.ZERO, 21, UI.HONEY, true, -1., true)
	else:
		draw_polyline(_outline, Color(UI.NIGHT, .9), 11., true)
		draw_polyline(_outline, _tint, 4.5, true)
		for cut: Dictionary in _circuit.get("shortcuts", []):
			draw_dashed_line(_outline[int(cut.from)], _outline[int(cut.to)], UI.MINT, 3., 4.)
		for i: int in _circuit.ramps:
			draw_circle(_outline[i], 4.5, UI.CORAL, true, -1., true)
		var idx := 0 if Profile.reduced_motion else roundi(_elapsed * (_outline.size() - 1))
		draw_circle(_outline[idx], 8, UI.NIGHT, true, -1., true)
		draw_circle(_outline[idx], 5.5, UI.HONEY, true, -1., true)
	draw_set_transform(Vector2.ZERO)
	if _online:
		var corner := Vector2(right - 182, base - 107)
		draw_style_box(_plate, Rect2(corner, Vector2(182, 58)))
		var remaining := maxi(1, ceili(_duration_ms * .001 * (1. - _elapsed)))
		_type("Grid in %d s" % remaining, corner + Vector2(0, 37), 22, UI.PAPER, 182, true)
	var segment := (right - _safe.x + 8.) / _shots.size()
	for i in _shots.size():
		var stripe := Rect2(_safe.x + segment * i, base - 6, segment - 8, 6)
		draw_rect(stripe, Color(UI.NIGHT, .64))
		stripe.size.x *= clampf(_elapsed * _shots.size() - i, 0, 1)
		draw_rect(stripe, _tint)
