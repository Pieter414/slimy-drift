extends SceneTree
## Exercise the settings editor, stored offsets and live controller at
## different screen sizes, including a home indicator and camera cutout.
const Layout := preload("res://client/driving/touch_layout.gd")
const Crew := preload("res://client/game/crew.gd")
const VIEW := Vector2(1152, 720)
const SAFE := Vector4(28, 22, 28, 22)
var _profile: Node
var _errors: Array[String] = []


func _initialize() -> void:
	create_timer(8.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok and reason not in _errors:
		_errors.append(reason)


func _run() -> void:
	root.size = Vector2i(VIEW)
	_profile = root.get_node("Profile")
	_profile.persistent = false
	_profile.touch = 1
	_profile.touch_inset = 50
	_profile.touch_layouts = {}
	_imports()
	for mode in Layout.Mode.size():
		await _edit(mode)
	_identity()
	_controller()
	await _instrument_clearance()
	await _settings()
	for error in _errors:
		push_error(error)
	if _errors.is_empty():
		print("Touch editor, all five layouts, profile validation and safe dashboard spacing passed")
	quit(0 if _errors.is_empty() else 1)


func _imports() -> void:
	var valid := {"2": {"wheel": [0, 40, -10, 105]}, "4": {"brake": [1, 0, -30, 75]}}
	var transferred := Layout.clean_layouts(JSON.parse_string(JSON.stringify(valid)))
	_check(not transferred.is_empty() and transferred == Layout.clean_layouts(valid), "JSON transfer changed control positions")
	for invalid in [null, [], 3, {"0": "wrong"}, {1: {}}, {"00": {}}, {"9": {}},
		{"0": {"wheel": [1, 0, 0, 100]}}, {"4": {"talk": [1, 0, 0, 100]}}]:
		_check(Layout.clean_layouts(invalid).is_empty(), "Unknown mode, button or bad dictionary accepted")
	for value in [null, 42, {}, [], [0, 0, 100], [0, 0, 0, 60], [1, "0", 0, 95], [1, 0, 0, 100.5],
		[2, 0, 0, 100], [0, NAN, 0, 90], [1, 0, INF, 95], [1, 0, 10000, 95], [1, 0, 0, 145]]:
		_check(Layout.clean_layouts({"0": {"gas": value}}).is_empty(), "Malformed button edit accepted")


func _tap(id: int, point: Vector2, down := true, cancelled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.index = id
	event.pressed = down
	event.canceled = cancelled
	root.push_input(event, true)


func _drag(id: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	root.push_input(event, true)


func _editor() -> Control:
	var editor := load("res://client/ui/touch_editor.gd").new() as Control
	root.add_child(editor)
	return editor


func _edit(mode: int) -> void:
	_profile.mobile_control = mode
	var editor := _editor()
	await process_frame
	var before: Rect2 = editor._buttons.horn
	_tap(1, before.get_center())
	_drag(1, Vector2(30, 250))
	_tap(2, editor._buttons.gas.get_center())
	_check(editor._selected == "horn", "Second touch stole a drag")
	_tap(2, Vector2.ZERO, false)
	_tap(1, Vector2(30, 250), false, true)
	_check(editor._buttons.horn == before, "Cancelled drag moved a control")
	_tap(1, before.get_center())
	_drag(1, Vector2(40, 160))
	_tap(1, Vector2(40, 160), false)
	_check(editor._buttons.horn != before and editor._zones[0].encloses(editor._buttons.horn),
		"Drag escaped safe thumb area")
	editor._reset_selected()
	_check(editor._buttons.horn == before, "Reset button failed")
	var gas: Rect2 = editor._buttons.gas
	_tap(4, gas.get_center())
	_tap(4, gas.get_center(), false)
	editor._resize(20)
	_check(editor._size_percent() == 120 and editor._buttons.gas.size.is_equal_approx(gas.size * 1.2), "Scale missed input target")
	_check(is_equal_approx(editor._display._pads.gas.scale.x, 1.2), "Pedal artwork did not scale")
	var saved: Dictionary = editor._buttons.duplicate()
	editor._save()
	await process_frame
	editor = _editor()
	for key in saved:
		_check(saved[key].is_equal_approx(editor._buttons[key]), "Stored change moved another button")
	editor._reset_layout()
	_check(editor._buttons.gas == gas, "Reset layout failed")
	editor.close()
	await process_frame
	_check(_profile.touch_layouts.has(str(mode)), "Cancel persisted pending changes")


func _identity() -> void:
	# Put a horn on the opposite side and simulate an imported edit that
	# tries to overlap it. Both controls must remain usable on a new phone.
	var edits := {"horn": [1, 0, -99, 100], "drift": [1, 0, -100, 140], "gas": [1, 4, -30, 110]}
	for mode in Layout.Mode.size():
		for safe in [SAFE, Vector4(98, 86, 98, 86)]:
			for view in [VIEW, Vector2(1792, 720)]:
				for amount in [0, 50, 100]:
					var bounds := Layout.touch_bounds(view, safe, mode, amount)
					var zones := Layout.zones(view, safe, bounds)
					var buttons := Layout.customized(bounds, zones, mode, {str(mode): edits})
					_check(buttons.size() == Layout.areas(bounds, mode).size(), "A fallback lost an input")
					for key in buttons:
						var rect: Rect2 = buttons[key]
						_check(zones[0].grow(.01).encloses(rect) or zones[1].grow(.01).encloses(rect),
							"Control outside safe dashboard zones")
						for other in buttons:
							if other != key:
								_check(not rect.intersects(buttons[other]), "Two controls overlap")
	var bounds := Layout.touch_bounds(VIEW, SAFE, Layout.Mode.BUTTONS, 50)
	var zones := Layout.zones(VIEW, SAFE, bounds)
	var swap := Layout.customized(bounds, zones, 0, {"0": {"horn": [1, 0, -96, 100]}})
	_check(zones[1].encloses(swap.horn), "Control cannot change sides")
	_check(Layout.pack(bounds, 0, swap).horn[0] == 1, "Cross-side position lost on save")


func _controller() -> void:
	var pad := load("res://client/driving/controller.gd").new() as Control
	pad.size = VIEW
	root.add_child(pad)
	for mode in Layout.Mode.size():
		_profile.mobile_control = mode
		_profile.changed.emit()
		var gas: Rect2 = pad._areas.gas
		_tap(1, gas.get_center())
		_tap(2, pad._areas.drift.get_center())
		pad.poll()
		_check(pad.axes.y == 1 and pad.drifting, "Cannot combine edited input with handbrake")
		_tap(2, Vector2.ZERO, false)
		_profile.touch_layouts[str(mode)].gas[3] = 95
		_profile.changed.emit()
		pad.poll()
		_check(pad.axes == Vector2.ZERO and pad._areas.gas.size.x < gas.size.x, "Edit left a finger held")
		pad.set_actions(Crew.LEFT | Crew.RIGHT)
		_tap(1, gas.get_center())
		pad.poll()
		_check(pad.axes.y == 0 and not pad._display._pads.gas.visible, "Edits bypass crew ownership")
		_tap(1, Vector2.ZERO, false)
		pad.set_actions(Crew.ALL)
	pad.free()


func _instrument_clearance() -> void:
	_profile.mobile_control = 0
	_profile.touch_layouts = {"0": {"horn": [0, -60, -300, 100], "gas": [1, 10, -320, 100]}}
	_profile.diagnostics = true
	_profile.voice_mode = 2
	var hud := load("res://client/ui/race_hud.gd").new() as Control
	var tools := HBoxContainer.new()
	tools.name = "Tools"
	hud.add_child(tools)
	tools.owner = hud
	tools.unique_name_in_owner = true
	root.add_child(hud)
	hud.size = VIEW
	hud.online = true
	hud.shared = true
	var roster: Array[Dictionary] = []
	for i in 10:
		roster.append({"id": i + 1, "name": "Driver %d" % i, "paint": 1, "online": true})
	hud.setup(load("res://client/game/catalog.gd").tracks.tide, 3, roster)
	await process_frame
	var bounds := Layout.touch_bounds(VIEW, SAFE, 0, 50)
	var buttons := Layout.customized(bounds, Layout.zones(VIEW, SAFE, bounds), 0, _profile.touch_layouts)
	for rect: Rect2 in buttons.values():
		for instrument in [hud._rank, hud._map_bounds, hud._cue, hud._link, hud._order.bounds, hud._speed, hud._roles]:
			_check(not rect.intersects(instrument), "Touch target overlapped an instrument")
	_check(not hud._order.bounds.intersects(hud._speed), "Ten-car board covers the speedometer")
	_check(not hud._order.bounds.intersects(hud._link), "Diagnostics overlap the standings")
	_check(hud._roles.end.y <= bounds[0].end.y - 122, "Team role overlaps voice controls")
	hud.free()


func _settings() -> void:
	var settings := load("res://client/ui/settings.tscn").instantiate() as Control
	root.add_child(settings)
	settings._select(3)
	await process_frame
	settings._edit_touch()
	await process_frame
	var edits: Dictionary = _profile.touch_layouts.duplicate(true)
	settings._editor._reset_layout()
	settings.gamepad_cycle(1)
	settings.back()
	await process_frame
	_check(settings._page == 3 and settings.get_node("Center").visible and settings._editor == null,
		"Back did not return to Mobile")
	_check(_profile.touch_layouts == edits, "Back persisted unconfirmed changes")
	settings._edit_touch()
	settings._editor._reset_layout()
	settings._editor._save()
	await process_frame
	_check(_profile.touch_layouts.is_empty(), "Reset layout did not persist through Settings")
	settings.close()
	await process_frame
