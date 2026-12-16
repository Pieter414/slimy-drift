extends Control
## A short broadcast-style opener. The server clock selects the same shot
## on every device, even when a driver reconnects midway through the tour.
signal skip_requested
signal pause_requested

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Vistas := preload("res://client/world/vistas.gd")
const DURATION_MS := 6000
const COUNTDOWN_MS := 3000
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


func setup(world: Node3D, track: Dictionary, laps: int, online: bool) -> void:
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_circuit = track
	var style: String = track.get("theme", track.id)
	_song = Sound.track_title(style)
	_online = online
	_shots = Vistas.shots(track.id, track.get("reverse", false), track)
	_tint = TINT.get(style, UI.MINT)
	_badge = UI.shape(_tint, 10)
	_lap_text = "%.2f km   ·   %s   ·   %d %s" % [
		track.distance / 1000.0, Data.jump_count(track), laps, "lap" if laps == 1 else "laps"]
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
	_skip = UI.button("Skip  ›", skip_requested.emit, "Primary", 58)
	_skip.name = "SkipIntro"
	_skip.focus_mode = FOCUS_NONE
	_skip.visible = not online
	add_child(_skip)
	resized.connect(_layout)
	_layout()
	hide()


func _layout() -> void:
	if not _skip:
		return
	_safe = Profile.safe_insets(self) + Vector4(18, 14, 18, 14)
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


func travel(time_ms: int) -> void:
	if not visible:
		show()
		_lens.make_current()
	_elapsed = clampf(1.0 + float(time_ms + COUNTDOWN_MS) / DURATION_MS, 0.0, 1.0)
	var index := mini(floori(_elapsed * _shots.size()), _shots.size() - 1)
	var shot: Array = _shots[index]
	var t := _elapsed * _shots.size() - index
	# Keep the camera moving through the cut, easing only the first/last frames.
	t = lerpf(t, smoothstep(0, 1, t), 0.22)
	Vistas.aim(_lens, shot, t)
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
	var lower := Vector2(_safe.x, base - 190)
	var n := Data.tracks.keys().find(_circuit.id) + 1
	if not _song.is_empty() and Profile.music > 0 and Profile.master > 0:
		var music := Vector2(_safe.x, _safe.y)
		var font := UI.STYLE.get_font("font", "Heading")
		var span := font.get_string_size(_song, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		draw_style_box(_plate, Rect2(music, Vector2(span + 72, 46)))
		draw_circle(music + Vector2(21, 28), 5, _tint, true, -1, true)
		draw_polyline(PackedVector2Array([music + Vector2(25, 28), music + Vector2(25, 14),
			music + Vector2(36, 12), music + Vector2(36, 25)]), _tint, 3.5, true)
		draw_circle(music + Vector2(32, 25), 5, _tint, true, -1, true)
		_type(_song, music + Vector2(52, 30), 19, UI.PAPER, span + 2)
	draw_style_box(_plate, Rect2(lower, Vector2(638, 162)))
	var badge := Rect2(lower + Vector2(172, 19), Vector2(127, 28))
	draw_style_box(_badge, badge)
	_type("CIRCUIT  %02d" % n if n else "CUSTOM", badge.position + Vector2(0, 20), 16, UI.INK, 127, true)
	var route := str(Data.ROUTES.get(_circuit.id, "Track Workshop"))
	var subtitle := ("Reverse  ·  " if _circuit.get("reverse", false) else "") + route
	_type(subtitle, lower + Vector2(313, 40), 18, _tint, 304)
	_type(_circuit.name, lower + Vector2(169, 102), 49, UI.PAPER, 444)
	_type(_lap_text, lower + Vector2(172, 137), 21, UI.PAPER, 436)
	draw_set_transform(lower + Vector2(85, 81))
	draw_polyline(_outline, Color(0.02, 0.015, 0.09, .9), 11, true)
	draw_polyline(_outline, _tint, 5.0, true)
	for cut: Dictionary in _circuit.get("shortcuts", []):
		draw_dashed_line(_outline[int(cut.from)], _outline[int(cut.to)], UI.MINT, 3.0, 4.0)
	draw_circle(_outline[0], 8, UI.INK, true, -1, true)
	draw_circle(_outline[0], 5.5, UI.HONEY, true, -1, true)
	draw_set_transform(Vector2.ZERO)
	if _online:
		var corner := Vector2(right - 182, base - 107)
		draw_style_box(_plate, Rect2(corner, Vector2(182, 58)))
		_type("Grid in %d s" % maxi(1, ceili(6.0 * (1 - _elapsed))), corner + Vector2(0, 37), 22, UI.PAPER, 182, true)
	var segment := (right - _safe.x + 8.0) / _shots.size()
	for i in _shots.size():
		var stripe := Rect2(_safe.x + segment * i, base - 6, segment - 8, 6)
		draw_rect(stripe, Color(UI.INK, 0.64))
		stripe.size.x *= clampf(_elapsed * _shots.size() - i, 0, 1)
		draw_rect(stripe, _tint)
