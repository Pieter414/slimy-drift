extends VBoxContainer
## Times stay on this finish board. A DNF keeps its completed sectors.
const UI := preload("res://client/ui/widgets.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Heat := preload("res://client/lab/exhibition.gd")


class Table extends GridContainer:
	func _init(id: String, count: int) -> void:
		name = id
		columns = count
		add_theme_constant_override("v_separation", 2)
		add_theme_constant_override("h_separation", 3)

	func cell(value: String, title := false, header := false) -> Label:
		var item := UI.label(value, 15, title or header, UI.PURPLE if header else UI.INK)
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if title else HORIZONTAL_ALIGNMENT_CENTER
		item.mouse_filter = MOUSE_FILTER_PASS
		add_child(item if title else UI.expand(item))
		return item

	func fastest(item: Label, tip: String) -> void:
		item.theme_type_variation = &"Heading"
		item.add_theme_stylebox_override("normal", UI.shape(Color("c1f8df"), 6))
		item.tooltip_text = tip


func _init(rows: Array[Dictionary]) -> void:
	var sectors := Table.new("Sectors", Drive.GATES + 1)
	add_child(sectors)
	sectors.cell("Sector times (s)", true, true)
	var quickest := PackedInt32Array()
	for i in Drive.GATES:
		sectors.cell("Finish" if i + 1 == Drive.GATES else "Ring %d" % (i + 1), false, true)
		var times: Array[int] = []
		for row in rows:
			if i < row.crossings.size():
				times.append(_elapsed(row.crossings, i))
		quickest.append(times.min() if times.size() > 1 and times.min() < times.max() else -1)
	for row in rows:
		sectors.cell("%s  ·  %s" % [row.name, Heat.LANES[row.start_place - 1]], true)
		for gate in Drive.GATES:
			if gate >= row.crossings.size():
				sectors.cell("—")
				continue
			var elapsed := _elapsed(row.crossings, gate)
			var cell := sectors.cell("%.3f" % (elapsed * .001))
			if elapsed == quickest[gate]:
				sectors.fastest(cell, "Fastest sector: %s s" % cell.text)
	if rows[0].has("previous_ms"):
		_both_lanes(rows)


func _elapsed(times: PackedInt32Array, gate: int) -> int:
	return times[gate] - (times[gate - 1] if gate else 0)


static func _total(row: Dictionary) -> int:
	return row.previous_ms + row.time_ms


static func combined_result(rows: Array[Dictionary]) -> String:
	var gap := _total(rows[0]) - _total(rows[1])
	if not gap:
		return "Both lanes   ·   Tie"
	var faster := rows[0] if gap < 0 else rows[1]
	return "Both lanes   ·   %s by %.3f s" % [faster.name, absi(gap) * .001]


func _both_lanes(rows: Array[Dictionary]) -> void:
	var times := Table.new("BothLanes", 5)
	add_child(times)
	times.cell("Both lanes", true, true)
	for title in ["Left lane", "Right lane", "Total", "Total gap"]:
		times.cell(title, false, true)
	var first := _total(rows[0])
	var second := _total(rows[1])
	var best := mini(first, second)
	for row in rows:
		var total := _total(row)
		times.cell(row.name, true)
		for lane in [1, 2]:
			times.cell(Heat.Data.format_time(row.time_ms if row.start_place == lane else row.previous_ms))
		var cell := times.cell(Heat.Data.format_time(total))
		if first == second:
			times.cell("Tie")
		elif total == best:
			times.fastest(cell, "Fastest over both lanes: " + row.name)
			times.cell("—")
		else:
			times.cell("+%.3f" % ((total - best) * .001))
