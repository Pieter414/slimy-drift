extends GridContainer
## Times stay on this finish board. A DNF keeps its completed sectors.
const UI := preload("res://client/ui/widgets.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Heat := preload("res://client/lab/exhibition.gd")


func _init(rows: Array[Dictionary]) -> void:
	name = "Sectors"
	columns = Drive.GATES + 1
	add_theme_constant_override("v_separation", 2)
	add_theme_constant_override("h_separation", 3)
	_cell("Sector times (s)", true, true)
	var quickest := PackedInt32Array()
	for i in Drive.GATES:
		_cell("Finish" if i + 1 == Drive.GATES else "Ring %d" % (i + 1), false, true)
		var times: Array[int] = []
		for row in rows:
			if i < row.crossings.size():
				times.append(_elapsed(row.crossings, i))
		quickest.append(times.min() if times.size() > 1 and times.min() < times.max() else -1)
	for row in rows:
		_cell("%s  ·  %s" % [row.name, Heat.LANES[row.start_place - 1]], true)
		for gate in Drive.GATES:
			if gate >= row.crossings.size():
				_cell("—")
				continue
			var elapsed := _elapsed(row.crossings, gate)
			var cell := _cell("%.3f" % (elapsed * .001))
			if elapsed == quickest[gate]:
				cell.theme_type_variation = &"Heading"
				cell.add_theme_stylebox_override("normal", UI.shape(Color("c1f8df"), 6))
				cell.tooltip_text = "Fastest sector: %s s" % cell.text


func _elapsed(times: PackedInt32Array, gate: int) -> int:
	return times[gate] - (times[gate - 1] if gate else 0)


func _cell(value: String, title := false, header := false) -> Label:
	var cell := UI.label(value, 15, title or header, UI.PURPLE if header else UI.INK)
	cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if title else HORIZONTAL_ALIGNMENT_CENTER
	cell.mouse_filter = MOUSE_FILTER_PASS
	add_child(cell if title else UI.expand(cell))
	return cell
