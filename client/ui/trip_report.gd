extends Control
## Keep this run's three objectives separate from the stars on a saved stop.
## A failed replay can never take a previously earned star away.
const Layout := preload("res://client/ui/trip/trip_layout.gd")
const Trip := preload("res://client/story/road_trip.gd")
const Data := preload("res://client/game/catalog.gd")
const UI := preload("res://client/ui/widgets.gd")
const PRINT := Vector2(1000, 332)
var _sheet := Control.new()
var _report: Dictionary


func _init(report: Dictionary) -> void:
	name = "TripReport"
	_report = report
	custom_minimum_size.y = PRINT.y
	add_child(_sheet)
	_sheet.size = PRINT
	resized.connect(_fit)


func _fit() -> void:
	var factor := minf(size.x / PRINT.x, size.y / PRINT.y)
	_sheet.scale = Vector2.ONE * factor
	_sheet.position = (size - PRINT * factor) * .5


func _ready() -> void:
	_fit()
	var stop := Trip.mission(_report.id)
	var info := Trip.progress(_report.state)
	var ink := UI.MINT if _report.passed else UI.HONEY
	Layout.paper(_sheet, Rect2(0, 2, 480, 328), UI.NIGHT)
	Layout.text(_sheet, Rect2(22, 16, 305, 22), "DETOUR" if stop.side else "ON THE ROAD", 16, ink)
	Layout.text(_sheet, Rect2(22, 40, 431, 40), stop.title, 31, UI.PAPER)
	Layout.text(_sheet, Rect2(332, 16, 135, 22), "%d/3 THIS RUN" % _report.stars, 16, ink, true, true)
	for i in 3:
		var filled := bool(_report.score & (1 << i))
		var color := UI.HONEY if filled else Layout.FAINT
		var y := 92 + i * 40
		Layout.image(_sheet, Rect2(23, y, 26, 26), UI.icon("star_fill" if filled else "star"), false, color)
		var text: String = stop.assist_goal if i == 0 and _report.aid else stop.goals[i]
		var item := Layout.text(_sheet, Rect2(61, y - 2, 391, 30), text, 21, color, filled)
		item.accessibility_name = text + (", earned" if filled else ", missed")
	var total := "%d/%d stops   ·   %d/%d detours" % [info.main, Trip.MAIN_COUNT, info.side, Trip.SIDE_COUNT]
	Layout.text(_sheet, Rect2(24, 232, 350, 30), total, 20, UI.PAPER)
	Layout.text(_sheet, Rect2(375, 228, 78, 35), "%d%%" % info.percent, 27, UI.MINT, true, true)
	Layout.paper(_sheet, Rect2(23, 277, 430, 16), Color("4a3d68"), 8)
	if info.main:
		Layout.paper(_sheet, Rect2(23, 277, 430.0 * info.main / Trip.MAIN_COUNT, 16), UI.MINT, 8)
	_postcard(stop)


func _postcard(stop: Dictionary) -> void:
	Layout.paper(_sheet, Rect2(494, 2, 506, 148), UI.SOFT)
	var line: String = _report.line
	var speaker := line.get_slice(": ", 0) if ": " in line else "Bloop"
	var face := Layout.portrait(_sheet, Rect2(501, 10, 129, 129), speaker, stop.chapter)
	face.present(speaker, stop.chapter, _report.passed)
	Layout.text(_sheet, Rect2(640, 14, 338, 25), speaker, 18, UI.PURPLE)
	Layout.paragraph(_sheet, Rect2(640, 41, 338, 94), line.trim_prefix(speaker + ": "), 21, UI.INK, true)
	var receipt := "STORY GARAGE"
	var heading := ""
	var detail := ""
	if _report.new_cars:
		var car: String = _report.new_cars[0]
		Layout.image(_sheet, Rect2(493, 176, 172, 118), Layout.car_photo(car))
		heading = Data.cars[car].name
		detail = "Ready for your next drive."
	else:
		var picture := "map"
		if _report.passed:
			receipt = "TRIP PASSPORT"
			heading = Trip.chapters()[stop.chapter].stamp if stop.rival else "Stop cleared"
			detail = "%d of 3 stars saved here." % Trip.stars(_report.state, stop.id)
			picture = "trophy"
		else:
			receipt = "TRY AGAIN"
			var help := Trip.can_assist(_report.state, stop.id)
			var button := "Get help" if help else "Options"
			heading = "Practice this track"
			detail = "Open %s on the trip map to practice a tricky section." % button
			if Trip.Events.platform(stop.event):
				heading = "Arena strategy"
				detail = "Open %s on the trip map for the event guide and Bloop’s tip." % button
			if help and not _report.aid:
				heading = "Assist available"
				detail = "Choose Get help on the trip map for a one-star challenge."
			picture = "practice"
		Layout.image(_sheet, Rect2(523, 190, 104, 95), UI.icon(picture), false, UI.PURPLE)
	if _report.new_tracks:
		var names := PackedStringArray()
		for id in _report.new_tracks:
			names.append(Data.tracks[id].name)
		detail = "New routes  ·  " + ", ".join(names)
	if _report.aid and _report.passed:
		detail = "Replay without Assist for the two bonus stars."
	Layout.text(_sheet, Rect2(675, 167, 324, 25), receipt, 16, UI.PURPLE)
	Layout.text(_sheet, Rect2(675, 191, 324, 39), heading, 25)
	Layout.paragraph(_sheet, Rect2(675, 233, 324, 86), detail, 18, UI.SUBTLE)
