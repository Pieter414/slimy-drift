extends Control
## The same tools drive private drafts and a room's live drawing. A host can
## stage an unverified test. Publishing still needs a verified layout.
signal closed
signal canceled
signal trial(id: String)

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Plan := preload("res://client/game/blueprint.gd")
const Map := preload("res://client/ui/workshop_map.gd")
const Preview := preload("res://client/ui/workshop_preview.gd")
const Community := preload("res://client/ui/community_courses.gd")
const Sync := preload("res://client/network/workshop_sync.gd")

const ROAD := 0
const WORLD := 1
const SHARE := 2
const PIECES := 3
const HELP := 4
const TABS := [ROAD, PIECES, WORLD, SHARE]
const DECK := ["Open air", "Tunnel", "Bridge", "Crossroads"]
const OBJECTS := ["None", "Train", "Traffic", "Boulder", "Rotor", "Drawbridge", "Crumble"]
const PROPS := ["None", "Blossoms", "Checkers", "Star lights", "Food stalls", "Pinwheels", "Crystals", "Balloons"]
const CLIMATES := ["Clear", "Rain", "Snow", "Fog", "Wind"]
const TERRAINS := ["Natural", "Islands", "Ravines", "High peaks"]
const HINTS := {
	"pin": "Each handle controls the span from that number to the next. The final one leads back to the grid.",
	"x": "Move east or west in 4 m steps. Keep at least 32 m between consecutive handles.",
	"z": "Move south or north in 4 m steps. Keep at least 32 m between consecutive handles.",
	"height": "Uphill costs speed. Downhill adds it. Keep the two ends of a jump almost level.",
	"gap": "Jump skips four road sections. Long gap skips six. Leave room to accelerate and land straight.",
	"prop": "Line the span with landmarks. They mark a bend without closing the shoulder.",
	"position": "Aim for a quarter, half or three quarters of the span. The editor avoids ramps and rings.",
	"period": "A shorter cycle repeats faster. Watch one full cycle in 3D preview to find a safe window.",
	"phase": "Start partway through a cycle. For a 6 s cycle, 25% starts the obstacle 1.5 s ahead.",
	"theme": "Choose the background, lighting and music. Terrain shapes the ground beside the road.",
	"width": "A wider road gives room to pass but needs more space between bends.",
	"ring": "Choose one of the seven checkpoint rings. The start and finish stay fixed.",
	"shift": "Move the selected ring up to 8 m along the road. Leave space for ramps and crossings.",
	"forecast": "Room follows race settings. Custom loops your five stages every 75 s for all drivers.",
	"moment": "Each stage lasts 15 s. The first 5 s blend from the previous weather.",
	"slot": "Choose a saved circuit. Load replaces your drawing. Undo restores it.",
}
const STRUCTURE_HELP := [
	"Open air leaves the road exposed. Add a tunnel, bridge or crossing on this span.",
	"A tunnel opens around rings, jumps, crossings and hazards. Preview the roof before racing.",
	"A bridge exposes the drop underneath. Allow 14 m of clearance above a crossing road.",
	"Keep both passes level. Cars can hit each other where the two lanes cross.",
]
const OBSTACLE_HELP := [
	"Add a moving obstacle to unlock placement and timing. It also runs in solo test laps.",
	"Three train cars cross the road. Wait for the last car or beat the engine across.",
	"Three vehicles drive across your lane. Time a gap or risk getting hit from the side.",
	"A boulder rolls across your line once per cycle. Follow behind it to dodge the hit.",
	"A rotor sweeps across the lane and back. Pass on the side it just left.",
	"A rising bridge opens a gap. Build speed for the jump or wait for the deck to settle.",
	"Road panels drop away. Cross early, jump the gap at speed or wait for them to reset.",
]
const TERRAIN_HELP := [
	"Natural follows the scenery’s usual shoreline, canyon or forest floor.",
	"Islands flood low ground, leaving the road high above the water.",
	"Ravines carve steep valleys below the road. Try a bridge across the drop.",
	"High peaks raise rocky hills along the route. Preview the view through each turn.",
]
const WEATHER_HELP := [
	"Clear skies leave the usual road grip. The next weather change still arrives on schedule.",
	"Rain takes away up to 15% of grip at speed. Brake sooner before a tight turn.",
	"Snow takes away up to 32% of grip at speed. Give each bend a long approach.",
	"Fog limits how far you can see. Watch for rings and road markings.",
	"Wind pushes fast cars sideways. Leave a little space beside the edge.",
]
const DEMOS := [
	["Cross traffic", "A level figure eight. Mark one outgoing span as Crossroads and keep both passes flat.", "SD80304040404040404010000431f0c20004f1e0c030067570c800072540c010074330ca000692b0c000050620c400043640c000008"],
	["High road", "Drive above the other lane. Raise the bridge at least 14 m above the entire crossing.", "SD80404040404040404034a86431f1220004f1e1f020067571f8000725418010074330ca000692b0c000050620c400043640c0000ce"],
	["Storm train", "Time the train and traffic lights. The third handle adds a short gap on a bridge.", "SD8030404040404040402d18847220e210061221268036e305842006e5814800058620fe42b455a0c0000f6"],
	["Broken drawbridge", "Lift or drop four road panels on a timer. Build speed or wait until the deck closes.", "SD8050404040404040402000047220c210061220c10036e300c16106e580c800058620c182b455a0c000094"],
]

var plan := Plan.new()
var board := Map.new()
var live := false
var _content := MarginContainer.new()
var _controls := UI.column(7)
var _info := UI.label("", 17, true, UI.MINT)
var _status := UI.label("", 17, false, UI.PAPER)
var _session := UI.label("", 16, true, UI.HONEY)
var _tabs := {}
var _scroll := ScrollContainer.new()
var _offsets := {}
var _adjust := {}
var _drive: Button
var _preview: Button
var _undo: Button
var _before: Array[String] = []
var _import: LineEdit
var _slot := 0
var _ring := 1
var _weather := 0
var _tab := 0
var _publish: Button
var _copy: Button
var _test := ""
var _page: Control
var _sync: Sync
var _follow := true
var _host := false
var _follow_button: Button
var _backup: Button
var _waiting := false
var _quitting := false
var _dirty := false


func _ready() -> void:
	name = "Workshop"
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("#171332")
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	_content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_content)
	var safe := Profile.safe_insets(self)
	for i in 4:
		_content.add_theme_constant_override("margin_" + ["left", "top", "right", "bottom"][i], int(safe[i]) + 6)
	var stack := UI.column(10)
	_content.add_child(stack)
	var header := UI.row(12)
	stack.add_child(header)
	var emblem := TextureRect.new()
	emblem.texture = UI.icon("workshop")
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.modulate = UI.HONEY
	header.add_child(emblem)
	header.add_child(UI.label("Live workshop" if live else "Track workshop", 31, true, UI.PAPER))
	_info.clip_text = true
	header.add_child(UI.expand(_info))
	_undo = _button("Undo", _revert)
	header.add_child(_undo)
	header.add_child(UI.symbol(_button("Examples", _show_tab.bind(HELP)), "guide"))
	header.add_child(UI.symbol(_button("Back", back), "back"))
	var columns := UI.row(14)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(columns)
	board.plan = plan
	var left := UI.column(6)
	columns.add_child(UI.expand(left))
	board.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(board)
	board.picked.connect(_select_pin)
	board.started.connect(_save_step)
	board.moved.connect(_move)
	var legend := UI.row(14)
	left.add_child(legend)
	for item in [["Rings", UI.MINT], ["Gaps", Color("#ff9956")], ["Tunnels", Map.DECK[1]],
			["Bridges", Map.DECK[2]], ["Crossings", Map.DECK[3]]]:
		legend.add_child(UI.label(item[0], 16, true, item[1]))
	_session.clip_text = true
	_session.visible = live
	left.add_child(_session)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 434
	panel.add_theme_stylebox_override("panel", UI.shape(UI.PAPER, 24, 0, 16))
	columns.add_child(panel)
	var right := UI.column(10)
	panel.add_child(right)
	var tabs := UI.row(5)
	for index: int in TABS:
		var title: String = ["Road", "World", "Room" if live else "Share", "Pieces"][index]
		var b := _button(title, _show_tab.bind(index))
		b.add_theme_font_size_override("font_size", 17)
		_tabs[index] = b
		tabs.add_child(UI.expand(b))
	right.add_child(tabs)
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	right.add_child(_scroll)
	_scroll.add_child(UI.expand(_controls))
	var actions := UI.row(7)
	_preview = UI.symbol(_button("3D preview", _view, "Quiet", 54), "camera", UI.PURPLE)
	_drive = UI.symbol(_button("Test lap", _test_drive, "Primary", 54), "flag")
	_drive.name = "Test"
	actions.add_child(UI.expand(_preview))
	actions.add_child(UI.expand(_drive))
	right.add_child(actions)
	_status.clip_text = true
	stack.add_child(_status)
	if live:
		_host = GameSession.is_host()
		_sync = Sync.new()
		_sync.backup = GameSession.sheet_backup
		_sync.updated.connect(_received)
		_sync.status.connect(_notice)
		_sync.test.connect(_join_test)
		_sync.closed.connect(_finish_live)
		GameSession.error_received.connect(_rejected)
		_sync.start(GameSession)
	else:
		if Profile.draft:
			plan.read(Profile.draft)
		set_process(false)
	_show_tab(ROAD)
	if live and _sync.backup:
		_notice("A local edit was kept for this room. Open Room to save it as your private draft.")


func _exit_tree() -> void:
	if live and _sync and GameSession.state in ["in_room", "reconnecting"]:
		# A socket interruption may close the page before a drag is accepted.
		# Never auto-send the copy or overwrite a private draft.
		GameSession.sheet_backup = _sync.value if _sync.dirty() else _sync.backup


func _button(title: String, handler: Callable, kind := "Quiet", height := 45) -> Button:
	var b := UI.button(title, handler, kind, height)
	b.add_theme_font_size_override("font_size", 19)
	return b


func _hint(text: String, heading := false) -> void:
	var hint := UI.label(text, 18 if heading else 17, heading, UI.PURPLE if heading else UI.SUBTLE)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls.add_child(hint)


func _choice(label: String, key: String) -> void:
	var arrows := UI.arrows("", _step.bind(key, -1), _step.bind(key, 1), 18)
	_adjust[key] = arrows.get_node("Value")
	for part in arrows.get_children():
		if part is Button:
			part.accessibility_name += " for " + label
			part.focus_entered.connect(_explain.bind(key))
			part.mouse_entered.connect(_explain.bind(key))
	_controls.add_child(UI.labeled(label, arrows, 125))


func _explain(key: String) -> void:
	if board.route.is_empty() or _quitting or _waiting or key not in _adjust:
		return
	var item := plan.marker(board.selected)
	match key:
		"deck": _status.text = STRUCTURE_HELP[item & 3]
		"obstacle": _status.text = OBSTACLE_HELP[(item >> 2) & 7]
		"terrain": _status.text = TERRAIN_HELP[plan.terrain]
		"climate": _status.text = WEATHER_HELP[(plan.timeline >> (3 * _weather)) & 7]
		"slot" when live: _status.text = "Choose a local circuit. Share selected track replaces the room drawing."
		_: _status.text = HINTS.get(key, _status.text)


func _pair(a: Button, b: Button) -> void:
	var actions := UI.row(7)
	actions.add_child(UI.expand(a))
	actions.add_child(UI.expand(b))
	_controls.add_child(actions)


func _restore_scroll(index: int) -> void:
	if is_inside_tree() and index == _tab:
		_scroll.scroll_vertical = _offsets.get(index, 0)


func _show_tab(index: int) -> void:
	_offsets[_tab] = _scroll.scroll_vertical
	_tab = index
	for i: int in TABS:
		_tabs[i].theme_type_variation = "Primary" if i == index else "Quiet"
	UI.clear(_controls)
	_scroll.scroll_vertical = 0
	_restore_scroll.call_deferred(index)
	_adjust.clear()
	board.ring = _ring if index == WORLD else -1
	match index:
		ROAD:
			_hint("Drag a handle or use the arrows. Each handle sets the road to the next point.")
			_choice("Handle", "pin")
			_choice("East", "x")
			_choice("South", "z")
			_choice("Height", "height")
			_choice("Next span", "gap")
			_pair(_button("Insert after", _insert), _button("Remove", _remove))
			_hint("The checkered start stays fixed. A longer gap needs a faster, straighter approach.")
		PIECES:
			_choice("From pin", "pin")
			_choice("Structure", "deck")
			_choice("Roadside", "prop")
			_choice("Obstacle", "obstacle")
			_choice("Placement", "position")
			_choice("Cycle", "period")
			_choice("Starts at", "phase")
			_hint("Choose an obstacle to set its clock. Rings and jumps have priority. A nearby safe slot is chosen automatically.")
			_hint("Tunnel roofs open at rings, jumps and crossings. Check the finished structure in 3D preview.")
		WORLD:
			_choice("Scenery", "theme")
			_choice("Terrain", "terrain")
			_choice("Road width", "width")
			_choice("Checkpoint", "ring")
			_choice("Ring offset", "shift")
			_choice("Forecast", "forecast")
			_choice("Time slot", "moment")
			_choice("Weather", "climate")
			_hint("A custom forecast loops every 75 seconds in every mode. Each stage takes five seconds to fade in. Room uses the host’s weather settings.")
		SHARE:
			_sharing()
		HELP:
			_examples()
	_refresh()
	if index == PIECES:
		_explain("obstacle")
	elif index == WORLD:
		_explain("forecast")


func _sharing() -> void:
	if live:
		_hint("Build together", true)
		_hint("Changes sync as you edit. The host stages the layout. Editors who opt in get their own car in Practice, with no points or results. Return to the room before switching layouts.")
		if _host:
			_controls.add_child(_button("End shared editing", _stop))
		else:
			_follow_button = _button("", _toggle_follow)
			_controls.add_child(_follow_button)
			_toggle_follow(false)
		_pair(_button("Keep as draft", _keep), _button("Use my draft", _use_draft))
		_backup = _button("Keep recovered copy instead", _keep.bind(true))
		_backup.visible = _sync.backup != ""
		_controls.add_child(_backup)
		_hint("Keep replaces your private editor draft. Use shares that draft with everyone in this room.")
		_choice("Library", "slot")
		var share := _button("Share selected track", _open_slot)
		share.name = "ShareTrack"
		_controls.add_child(share)
		# The host may not have staged a test. Keep the preview reachable
		# even when the nearest action below the scroller is disabled.
		share.focus_neighbor_bottom = share.get_path_to(_preview)
		return
	_controls.add_child(_button("Community circuits", _community, "Primary"))
	_hint("Browse this week’s pick or publish a verified layout. Open your own saved circuits in solo and online race setup.")
	_publish = _button("Save to my circuits", _save_code)
	_copy = _button("Copy code", _copy_code)
	_pair(_publish, _copy)
	_choice("Library", "slot")
	_pair(_button("Load", _open_slot), _button("Remove", _erase_slot))
	_import = LineEdit.new()
	_import.max_length = Plan.MAX_CODE + 1
	_import.placeholder_text = "Paste a friend’s SD6 or SD8 code"
	_import.custom_minimum_size.y = 49
	_import.add_theme_font_size_override("font_size", 18)
	_controls.add_child(_import)
	_controls.add_child(_button("Import circuit", _read_code))


func _examples() -> void:
	_hint("Start from a working circuit", true)
	_hint("Load any example to edit it. Undo restores your drawing. Open 3D preview to inspect each feature.")
	_controls.add_child(_button("Starter loop", _reset))
	for row: Array in DEMOS:
		_controls.add_child(_button(row[0], _load.bind(row[2])))
		_hint(row[1])
	_hint("Build online", true)
	_hint("Open Workshop in the room as host, then ask drivers to join. Pick Room to share a private draft. Test together launches a shared practice.")
	_hint("Publish a circuit", true)
	_hint("Complete one full private test lap first. Under Share, copy a code for friends or publish under Community circuits. A server bot checks both directions before listing it.")


func _refresh() -> void:
	var id := plan.code()
	if live:
		_sync.value = id
	else:
		Profile.draft = id
	var track := Data.route(id)
	board.route = track
	board.queue_redraw()
	_undo.disabled = _before.is_empty()
	_preview.disabled = track.is_empty()
	if track.is_empty():
		plan.build()
		_info.text = "Adjust the layout"
		_status.text = plan.error
	else:
		_info.text = "%s   ·   %.2f km   ·   %s" % [track.name, track.distance * .001, Data.jump_count(track)]
		if live:
			_status.text = "Editing with the room. Back leaves this editor. Your private draft stays separate."
		else:
			_status.text = "Lap verified. Share this code or open your circuit in race setup." if _verified() else "Complete a test lap through every ring to unlock sharing. Changes stay in your draft."
	_drive.disabled = track.is_empty()
	if live:
		_shared_controls()
	match _tab:
		ROAD:
			var p: Array = plan.pins[board.selected]
			_adjust.pin.text = "%d / %d" % [board.selected + 1, plan.pins.size()]
			_adjust.x.text = "%+d m" % p[0]
			_adjust.z.text = "%+d m" % p[2]
			_adjust.height.text = "%d m" % p[1]
			_adjust.gap.text = ["Road", "Jump", "Long gap"][p[3]]
		PIECES:
			var item := plan.marker(board.selected)
			_adjust.pin.text = "%d / %d" % [board.selected + 1, plan.pins.size()]
			_adjust.deck.text = DECK[item & 3]
			_adjust.prop.text = PROPS[(item >> 5) & 7]
			_adjust.obstacle.text = OBJECTS[(item >> 2) & 7]
			var placed := (item & 28) != 0
			_timed("position", placed, ["Middle", "Early", "Late"][item >> 13])
			_timed("period", placed, "%d s" % (3 + ((item >> 8) & 7)))
			_timed("phase", placed, "%d%%" % (25 * ((item >> 11) & 3)))
		WORLD:
			_adjust.theme.text = ["Harbor", "Pines", "Canyon"][plan.theme]
			_adjust.terrain.text = TERRAINS[plan.terrain]
			_adjust.width.text = "%.1f m" % (2. * Plan.WIDTHS[plan.width])
			_adjust.ring.text = "Ring %d" % _ring
			_adjust.shift.text = "%+d m" % (plan.shifts[_ring - 1] * 2)
			_adjust.forecast.text = "Custom" if plan.timeline else "Room"
			_timed("moment", plan.timeline != 0, "%d–%d s" % [15 * _weather, 15 * (_weather + 1)])
			_timed("climate", plan.timeline != 0, CLIMATES[(plan.timeline >> (3 * _weather)) & 7])
		SHARE:
			if not live:
				_publish.disabled = not _verified() or id in Profile.circuits
				_publish.text = "Saved" if id in Profile.circuits else "Save circuit"
				_copy.disabled = not _verified()
			if Profile.circuits.is_empty():
				_adjust.slot.text = "Empty"
			else:
				_slot = posmod(_slot, Profile.circuits.size())
				_adjust.slot.text = Data.route(Profile.circuits[_slot]).name


func _timed(key: String, enabled: bool, display: String) -> void:
	var label: Label = _adjust[key]
	label.text = display if enabled else "Off"
	for child in label.get_parent().get_children():
		if child is Button:
			child.disabled = not enabled


func _verified() -> bool:
	return plan.code() in Profile.circuits or plan.code() == Profile.certified


func _select_pin(index: int) -> void:
	board.selected = index
	if _tab not in [ROAD, PIECES]:
		_show_tab(ROAD)
	else:
		_refresh()
		if _tab == PIECES:
			_explain("obstacle")


func _save_step() -> void:
	if _before.is_empty() or _before.back() != plan.code():
		_before.append(plan.code())
		if _before.size() > 32:
			_before.pop_front()


func _revert() -> void:
	if not _before.is_empty():
		plan.read(_before.pop_back())
		board.selected = mini(board.selected, plan.pins.size() - 1)
		_refresh()


func _move(x: int, z: int) -> void:
	var pin: Array = plan.pins[board.selected]
	if pin[0] != x or pin[2] != z:
		pin[0] = x
		pin[2] = z
		_refresh()


func _step(key: String, direction: int) -> void:
	if key not in ["slot", "ring", "pin", "moment"]:
		_save_step()
	var pin: Array = plan.pins[board.selected]
	match key:
		"pin": board.selected = posmod(board.selected + direction, plan.pins.size())
		"x": pin[0] = clampi(pin[0] + direction * 4, -220, 220)
		"z": pin[2] = clampi(pin[2] + direction * 4, -220, 220)
		"height": pin[1] = clampi(pin[1] + direction, 6, 48)
		"gap": pin[3] = posmod(pin[3] + direction, 3)
		"theme": plan.theme = posmod(plan.theme + direction, 3)
		"width": plan.width = posmod(plan.width + direction, 3)
		"terrain": plan.terrain = posmod(plan.terrain + direction, TERRAINS.size())
		"forecast": plan.timeline = 0 if plan.timeline else 0x8000 | 1 | 2 << 3 | 3 << 6 | 4 << 9
		"moment": _weather = posmod(_weather + direction, 5)
		"climate":
			if plan.timeline:
				var shift := 3 * _weather
				var stage := posmod(((plan.timeline >> shift) & 7) + direction, 5)
				plan.timeline = (plan.timeline & ~(7 << shift)) | (stage << shift)
		"ring":
			_ring = 1 + posmod(_ring - 1 + direction, 7)
			board.ring = _ring
		"shift": plan.shifts[_ring - 1] = clampi(plan.shifts[_ring - 1] + direction, -4, 4)
		"slot": _slot += direction
		_: _piece(key, direction)
	_refresh()
	_explain(key)


func _piece(key: String, direction: int) -> void:
	var value := plan.marker(board.selected)
	if key in ["period", "phase", "position"] and (value & 28) == 0:
		return
	match key:
		"deck": value = (value & ~3) | posmod((value & 3) + direction, 4)
		"prop": value = (value & ~224) | (posmod(((value >> 5) & 7) + direction, 8) << 5)
		"obstacle":
			var next := posmod(((value >> 2) & 7) + direction, OBJECTS.size())
			if next == 0:
				value &= 255
			elif (value & 28) == 0:
				value |= 3 << 8 # six-second cycle by default
			value = (value & ~28) | (next << 2)
		"period": value = (value & ~(7 << 8)) | (posmod(((value >> 8) & 7) + direction, 8) << 8)
		"phase": value = (value & ~(3 << 11)) | (posmod(((value >> 11) & 3) + direction, 4) << 11)
		"position": value = (value & ~(3 << 13)) | (posmod((value >> 13) + direction, 3) << 13)
	plan.set_marker(board.selected, value)


func _insert() -> void:
	if plan.pins.size() >= Plan.MAX_PINS:
		_status.text = "This loop already has 18 handles."
		return
	_save_step()
	var i := board.selected
	var a: Array = plan.pins[i]
	var b: Array = plan.pins[i + 1] if i + 1 < plan.pins.size() else Plan.END
	plan.extras.resize(plan.pins.size())
	plan.extras.insert(i + 1, 0)
	plan.pins.insert(i + 1, [roundi((a[0] + b[0]) / 8.) * 4, (a[1] + b[1]) / 2,
		roundi((a[2] + b[2]) / 8.) * 4, 0])
	_select_pin(i + 1)


func _remove() -> void:
	if plan.pins.size() <= Plan.MIN_PINS:
		_status.text = "Keep at least four handles."
		return
	_save_step()
	plan.extras.resize(plan.pins.size())
	plan.extras.remove_at(board.selected)
	plan.pins.remove_at(board.selected)
	_select_pin(mini(board.selected, plan.pins.size() - 1))


func _reset() -> void:
	_load(Plan.new().code())


func _load(code: String) -> void:
	_save_step()
	if not plan.read(code):
		_notice("This layout is unavailable.")
		return
	board.selected = 0
	_show_tab(ROAD)


func _test_drive() -> void:
	if _drive.disabled:
		return
	if live:
		if _host:
			_waiting = true
			_shared_controls()
			GameSession.edit_sheet("test", plan.code(), _sync.revision)
		else:
			GameSession.practice(true)
		return
	_test = plan.code()
	Profile.save()
	trial.emit(_test)


func finish(id: String, time: int) -> void:
	if time > 0 and id == _test and id == plan.code():
		Profile.certified = id
		Profile.save()
		_show_tab(SHARE)


func _save_code() -> void:
	if not _verified() or plan.code() in Profile.circuits:
		return
	if not Profile.add_circuit(plan.code()):
		_status.text = "Library full. Remove one of the 12 circuits to make room."
		return
	_slot = Profile.circuits.size() - 1
	_refresh()


func _copy_code() -> void:
	if not _verified():
		return
	_import.text = plan.code()
	_import.select_all()
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(plan.code())
		_status.text = "Code copied. Send it to a friend to import in Track workshop."
	else:
		_status.text = "Select the code above and copy it to share."


func _read_code() -> void:
	_accept(_import.text.strip_edges())


func _accept(code: String) -> void:
	if not Plan.custom(code) or not Data.valid_route(code):
		_notice("Invalid track. Paste a complete SD6 or SD8 code including its final two digits.")
		return
	if not Profile.add_circuit(code):
		_notice("Library full. Remove a circuit before importing.")
		return
	if _page:
		_close_page()
	_slot = Profile.circuits.find(code)
	_open_slot()
	_status.text = "Circuit imported and ready to race."


func _open_slot() -> void:
	if Profile.circuits:
		_load(Profile.circuits[_slot])


func _erase_slot() -> void:
	if Profile.circuits:
		var id: String = Profile.circuits[_slot]
		Profile.circuits.remove_at(_slot)
		Profile.favorite_tracks.erase(id)
		if Profile.quick_race.get("track") == id:
			Profile.quick_race.clear()
		if Profile.track == id:
			Profile.track = "tide"
		Profile.save()
		_refresh()


func _view() -> void:
	if board.route.is_empty():
		return
	var preview := Preview.new()
	preview.track = board.route
	_open_page(preview)


func _community() -> void:
	var browser := Community.new()
	browser.draft = plan.code()
	browser.code = browser.draft if _verified() else ""
	browser.imported.connect(_accept)
	_open_page(browser)


func _open_page(page: Control) -> void:
	_page = page
	_content.hide()
	add_child(page)
	page.canceled.connect(_close_page)


func _close_page() -> void:
	_page.queue_free()
	_page = null
	_content.show()
	_tabs[_tab if _tab != HELP else ROAD].grab_focus()


func refresh() -> void:
	if not live or not _sync:
		return
	_sync.receive("room")
	var promoted := GameSession.is_host()
	if promoted != _host:
		_waiting = false
		_host = promoted
		_show_tab(_tab)
	_shared_controls()


func _received(code: String) -> void:
	if not plan.read(code):
		return
	_before.clear()
	board.selected = mini(board.selected, plan.pins.size() - 1)
	if _adjust or _tab == HELP:
		_refresh()


func _shared_controls() -> void:
	var who := "a driver"
	for member: Dictionary in GameSession.players:
		if member.id == _sync.author:
			who = member.name
			break
	_dirty = _sync.dirty()
	_session.text = "%s   ·   Edit %d by %s   ·   %s" % [
		GameSession.room_code, _sync.revision, who, "Syncing…" if _dirty else "Synced"]
	_drive.disabled = board.route.is_empty() or _dirty or _waiting
	if _host:
		_drive.text = "Starting…" if _waiting else "Test together"
	else:
		var staged := GameSession.track_id == plan.code()
		_drive.disabled = _drive.disabled or not staged
		_drive.text = "Join test" if staged else "Host tests"
		if _follow:
			_session.text += "   ·   Auto-join on"
	if _tab == SHARE and is_instance_valid(_backup):
		_backup.visible = not _sync.backup.is_empty()


func _process(_delta: float) -> void:
	if not live or not _sync:
		return
	_sync.poll()
	if _dirty != _sync.dirty():
		_shared_controls()
	if _quitting and not _sync.dirty():
		_finish_live()


func _join_test() -> void:
	_waiting = false
	if _host or _follow:
		GameSession.practice(true)
	else:
		_notice("Test is open. Choose Join test when ready.")


func _toggle_follow(toggle := true) -> void:
	if toggle:
		_follow = not _follow
	_follow_button.text = "Join shared tests   ·   " + ("On" if _follow else "Off")
	_shared_controls()


func _keep(conflict := false) -> void:
	Profile.draft = _sync.backup if conflict else plan.code()
	if conflict:
		_sync.backup = ""
		GameSession.sheet_backup = ""
		_backup.hide()
	Profile.save()
	_notice("Saved privately. Open Track workshop from the menu to drive a validation lap.")


func _use_draft() -> void:
	if Profile.draft:
		_load(Profile.draft)
	else:
		_notice("No private draft yet. Choose an example or a saved circuit instead.")


func _stop() -> void:
	GameSession.edit_sheet("close", "", _sync.revision)


func _finish_live() -> void:
	if is_queued_for_deletion():
		return
	set_process(false)
	canceled.emit()


func _rejected(message: String) -> void:
	if _sync.reject():
		_quitting = false
		message += " Open Room to keep your copy."
	_notice(message)


func _notice(message: String) -> void:
	if _page is Community:
		_page._status.text = message
		return
	if live:
		_waiting = false
		_shared_controls()
	_status.text = message


func gamepad_default() -> Control:
	if _page:
		return _page.gamepad_default()
	return _tabs[_tab if _tab != HELP else ROAD]


func gamepad_cycle(direction: int) -> void:
	if _page:
		_page.gamepad_cycle(direction)
		return
	_show_tab(TABS[posmod(TABS.find(_tab) + direction, TABS.size())])
	_tabs[_tab].grab_focus()


func back() -> void:
	if _page:
		_page.back()
	elif _tab == HELP:
		_show_tab(ROAD)
	elif live:
		if _sync.dirty():
			_quitting = true
			_notice("Syncing the last change before returning to the room…")
		else:
			_finish_live()
	else:
		Profile.save()
		closed.emit()
