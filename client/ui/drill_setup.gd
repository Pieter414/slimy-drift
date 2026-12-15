extends "res://client/ui/room_page.gd"
signal launch(settings: Dictionary)
const Drive := preload("res://client/driving/drive_model.gd")
const SPEEDS := [0, 30, 60, 90]
var course := ""
var start := 0
var span := 1
var speed_index := 1
var _route := Route.new()
var _values: Array[Label] = []
var _go: Button


class Route extends Control:
	var path: PackedVector2Array
	var first := 0
	var length := 1

	func _draw() -> void:
		if path.is_empty():
			return
		var bounds := Rect2(path[0], Vector2.ZERO)
		for point in path:
			bounds = bounds.expand(point)
		var scale_factor := minf((size.x - 54.) / bounds.size.x, (size.y - 54.) / bounds.size.y)
		var line := PackedVector2Array()
		for point in path:
			line.append((point - bounds.get_center()) * scale_factor + size * 0.5)
		line.append(line[0])
		var stride := path.size() / Drive.GATES
		var section := PackedVector2Array()
		for i in range(length * stride + 1):
			section.append(line[(first * stride + i) % path.size()])
		draw_polyline(line, UI.SUBTLE, 7., true)
		draw_polyline(section, UI.MINT, 11., true)
		for i in Drive.GATES:
			var point := line[i * stride]
			var background := UI.HONEY if i == first else (UI.MINT if i == (first + length) % Drive.GATES else UI.PAPER)
			draw_circle(point, 15., UI.INK, true, -1., true)
			draw_circle(point, 12., background, true, -1., true)
			var text := str(i) if i else "S"
			draw_string(get_theme_font("font", "Label"), point + Vector2(-11., 6.), text, HORIZONTAL_ALIGNMENT_CENTER, 22., 16, UI.INK)


func _build() -> void:
	name = "CornerPractice"
	heading.text = "Corner practice"
	close_button.text = "Back"
	var track := Data.route(course)
	detail.text = track.name + "   ·   Repeat a section on your own. No records or XP."
	var body := UI.row(26)
	content.add_child(body)
	var preview := PanelContainer.new()
	preview.add_theme_stylebox_override("panel", UI.shape(UI.INK, 22))
	_route.custom_minimum_size = Vector2(420, 350)
	_route.path = track.path
	preview.add_child(_route)
	body.add_child(UI.expand(preview))
	var fields := UI.column(12)
	for index in 3:
		var picker := UI.arrows("", _adjust.bind(index, -1), _adjust.bind(index, 1), 19)
		_values.append(picker.get_node("Value"))
		fields.add_child(UI.labeled(["Start", "Finish", "Entry"][index], picker, 90))
	var note := UI.label("Yellow starts the run. Pass the rings on the mint route in order. Recover or fall to try again.", 17, false, UI.SUBTLE)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(note)
	_go = UI.button("Start practice", _launch, "Primary", 59)
	fields.add_child(_go)
	fields.custom_minimum_size.x = 421
	body.add_child(fields)


func refresh() -> void:
	_values[0].text = _gate(start)
	_values[1].text = _gate((start + span) % Drive.GATES)
	_values[2].text = "%d km/h" % SPEEDS[speed_index] if speed_index else "Standing"
	_route.first = start
	_route.length = span
	_route.queue_redraw()


func _gate(index: int) -> String:
	return "Ring %d" % index if index else "Start line"


func _adjust(index: int, delta: int) -> void:
	match index:
		0:
			start = posmod(start + delta, Drive.GATES)
		1:
			span = 1 + posmod(span - 1 + delta, Drive.GATES - 1)
		2:
			speed_index = posmod(speed_index + delta, SPEEDS.size())
	refresh()


func _launch() -> void:
	launch.emit({"start": start, "span": span, "speed": SPEEDS[speed_index]})


func gamepad_default() -> Control:
	return _go
