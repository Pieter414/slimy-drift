extends Control
## Input comes from keyboard, gamepad and independent touch pointers.
signal recover
signal switch_camera
signal honk

const Layout := preload("res://client/driving/touch_layout.gd")
const Display := preload("res://client/driving/touch_display.gd")
const Motion := preload("res://client/driving/gyro_steering.gd")
const Pad := preload("res://client/driving/pad_input.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const ACTIONS := {
	"gas": Crew.GAS, "brake": Crew.BRAKE, "left": Crew.LEFT, "right": Crew.RIGHT,
	"drift": Crew.DRIFT, "reset": Crew.RECOVER,
	"stick": Crew.LEFT | Crew.RIGHT | Crew.GAS | Crew.BRAKE,
	"slide": Crew.LEFT | Crew.RIGHT, "wheel": Crew.LEFT | Crew.RIGHT,
	"gyro": Crew.LEFT | Crew.RIGHT,
}
const ARROWS := {"left": KEY_LEFT, "right": KEY_RIGHT, "gas": KEY_UP, "brake": KEY_DOWN}
const ANALOG := ["stick", "wheel", "slide"]
const NO_POINTER := -2 # Mouse uses -1, touch indices are nonnegative.
var preview := false
## A live test uses a temporary layout even when touch is turned off in a
## race. Keep keyboard events and changes to the gyro center out of it.
var rehearsal := false
var trial_layouts := {}
var _trial_center := 0.
var actions := Crew.ALL
var axes := Vector2.ZERO
var drifting := false
var rear := false
var gyro := Motion.new()
var _tilt := 0.0
var _touches := {}
var _areas := {}
var _road := Rect2()
var _drift_points := {}
var _mode := -1
var _inset := 0
var _edits_hash := 0
var _analog := Vector2.ZERO
var _thumb := NO_POINTER
var _spoke := Vector2.ZERO
var _turn := 0.0
var _hub_drag := false
var _hub_start := 0.0
var _display := Display.new()
var _pad := -1
var _held_triggers := {}
var _enabled := true
var _touch := false
var _focused := true
var _gear := 1
var _shift_touches := {}
const SHIFT_TRAVEL := .32
const SHIFT_RETURN := .10


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_trial_center = Profile.gyro_center
	if preview:
		set_process_input(false)
	visibility_changed.connect(_sync_gyro)
	gyro.state_changed.connect(_refresh_controls)
	resized.connect(_layout)
	Profile.changed.connect(_preferences)
	_layout()


func use_gamepad(device: int) -> void:
	if device != _pad:
		_pad = device
		_sync_triggers()


func _sync_triggers() -> void:
	# A player can let go while paused or keep a trigger held through the
	# pause. Neither should consume the next press or fire an extra horn.
	_held_triggers.clear()
	if _pad < 0 or _pad not in Input.get_connected_joypads():
		return
	var raw := Pad.read_axes(_pad)
	for code in [Pad.LT, Pad.RT]:
		if Profile.pad.pedal(_pad, code, raw.y if code == Pad.LT else raw.z) > .36:
			_held_triggers[code] = true


func tune() -> int:
	if not actions & Crew.GAS:
		return 0
	return Rules.tune(_gear if Profile.transmission else 0, Profile.countersteer, Profile.suspension)


func _shift(direction: int) -> void:
	if Profile.transmission and actions & Crew.GAS:
		_gear = clampi(_gear + direction, 1, 5)


func set_actions(mask: int) -> void:
	if actions != mask:
		actions = mask
		_release()
		_sync_triggers()
		_sync_gyro()


func _allowed(action: String) -> bool:
	return not ACTIONS.has(action) or (actions & ACTIONS[action]) != 0


func enable(on: bool) -> void:
	if on == _enabled:
		return
	_enabled = on
	visible = on
	if not on:
		_release()
	else:
		_sync_triggers()


func _release() -> void:
	axes = Vector2.ZERO
	drifting = false
	rear = false
	_touches.clear()
	_shift_touches.clear()
	_drift_points.clear()
	_center_thumb()
	_refresh_controls()
	queue_redraw()


func _preferences() -> void:
	_display.manual = Profile.transmission != 0
	if not Profile.transmission:
		_gear = 1
		_shift_touches.clear()
	if _touch != (preview or rehearsal or Profile.has_touch_controls()) or (
		_mode != Profile.mobile_control or _inset != Profile.touch_inset or _edits_hash != Profile.touch_layouts.hash()
	):
		_layout()


func _layout() -> void:
	_touch = preview or rehearsal or Profile.has_touch_controls()
	_mode = Profile.mobile_control
	_inset = Profile.touch_inset
	_edits_hash = Profile.touch_layouts.hash()
	var safe := Profile.safe_insets(self)
	var bounds := Layout.touch_bounds(size, safe, _mode, _inset)
	var edits := trial_layouts if rehearsal else Profile.touch_layouts
	_areas = Layout.customized(bounds, Layout.zones(size, safe, bounds), _mode, edits)
	_display.layout(self, _areas, bounds[0].size.x / Layout.WIDTH if _touch else 0.0, Layout.areas(bounds, _mode))
	# Keep the gesture away from the map, instruments, and top-row tools.
	bounds = Layout.occupied(bounds, _areas)
	var start := bounds[0].end.x + 10
	var width := maxf(0, bounds[1].position.x - 10 - start)
	var top := size.y * 0.32
	var bottom := minf(size.y * 0.84, bounds[0].end.y - 56)
	_road = Rect2(start, top, width, maxf(0, bottom - top))
	_release()
	_sync_gyro()


func _exit_tree() -> void:
	gyro.stop()


func _sync_gyro() -> void:
	var active := _mode == Layout.Mode.GYRO and _touch and _focused and _enabled \
			and is_visible_in_tree() and _allowed("gyro")
	set_physics_process(active and preview)
	if active:
		gyro.start()
	else:
		_tilt = 0.0
		gyro.stop()


func _physics_process(dt: float) -> void:
	# The read-only settings preview never polls buttons or sends input.
	_update_gyro(dt)


func _update_gyro(dt: float) -> void:
	gyro.sample(dt)
	var value := gyro.steering(_trial_center if rehearsal else Profile.gyro_center, Profile.gyro_lock)
	value = Crew.masked(Vector2(value, 0), actions).x
	if not is_equal_approx(value, _tilt):
		_tilt = value
		_refresh_controls()


func center_gyro() -> void:
	if gyro.state == "active":
		if rehearsal:
			_trial_center = gyro.angle
		else:
			Profile.gyro_center = gyro.angle
		_tilt = 0.0
		_refresh_controls()
	else:
		gyro.request()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_focused = false
		_release()
		_sync_gyro()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		_focused = true
		_sync_triggers()
		_sync_gyro()


func _pressed(action: String) -> bool:
	if not _allowed(action):
		return false
	if rehearsal:
		return _touches.find_key(action) != null
	return Input.is_key_pressed(Profile.keys[action]) or (
		ARROWS.has(action) and Input.is_key_pressed(ARROWS[action])
	) or _touches.find_key(action) != null


func poll() -> void:
	if preview or not _enabled or not _focused:
		return
	if gyro.state != "idle":
		_update_gyro(1.0 / Engine.physics_ticks_per_second)
	var steer := float(_pressed("right")) - float(_pressed("left"))
	if steer == 0:
		steer = _analog.x if _thumb != NO_POINTER else _tilt
	var gas := maxf(float(_pressed("gas")), _analog.y)
	var brake := maxf(float(_pressed("brake")), -_analog.y)
	drifting = _pressed("drift")
	rear = _pressed("rear")
	if _pad >= 0:
		steer = Profile.pad.steering(_pad, Profile.deadzone * 0.01, actions, steer)
		if actions & Crew.GAS:
			gas = maxf(gas, Profile.pad.value(_pad, "gas"))
		if actions & Crew.BRAKE:
			brake = maxf(brake, Profile.pad.value(_pad, "brake"))
		if actions & Crew.DRIFT:
			drifting = drifting or Profile.pad.pressed(_pad, "drift")
		rear = rear or Profile.pad.pressed(_pad, "rear")
	axes.x = clampf(steer * Profile.sensitivity / 100.0, -1.0, 1.0)
	axes.y = -brake if brake > 0.01 else gas
	axes = Crew.masked(axes, actions)


func _input(event: InputEvent) -> void:
	if preview or not _enabled or not _focused or not is_visible_in_tree():
		return
	if not rehearsal and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == Profile.keys.shift_up:
			_shift(1)
		elif event.keycode == Profile.keys.shift_down:
			_shift(-1)
		if event.keycode == Profile.keys.reset and actions & Crew.RECOVER:
			recover.emit()
		elif event.keycode == Profile.keys.camera:
			switch_camera.emit()
		elif event.keycode == Profile.keys.horn:
			honk.emit()
	if not rehearsal and (event is InputEventJoypadButton or event is InputEventJoypadMotion) and event.device == _pad:
		# Right-stick motion is reserved for the online crew radio.
		var action := Profile.pad.edge(event, _held_triggers)
		if action == "shift_up":
			_shift(1)
		elif action == "shift_down":
			_shift(-1)
		elif action == "reset" and actions & Crew.RECOVER:
			recover.emit()
		elif action == "camera":
			switch_camera.emit()
		elif action == "horn":
			honk.emit()
	if not _touch:
		return
	if event is InputEventScreenTouch:
		_pointer(event.index, make_canvas_position_local(event.position), event.pressed and not event.canceled)
	elif event is InputEventScreenDrag and event.index in _touches:
		_pointer(event.index, make_canvas_position_local(event.position), true)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_pointer(-1, make_canvas_position_local(event.position), event.pressed)
		elif event is InputEventMouseMotion and -1 in _touches:
			var down: bool = event.button_mask & MOUSE_BUTTON_MASK_LEFT != 0
			_pointer(-1, make_canvas_position_local(event.position), down)


func _hit(point: Vector2, fresh: bool) -> String:
	for action in _areas:
		if not fresh and (action in ANALOG or action in ["reset", "horn", "gyro", "drift"]):
			continue
		# Forgive near misses in the gutters between neighboring targets.
		if _allowed(action) and _areas[action].grow(5 * _display.scale).has_point(point):
			return action
	if fresh and _allowed("drift") and _road.has_point(point):
		return "drift"
	return ""


func _pointer(id: int, point: Vector2, down: bool) -> void:
	if preview or not _touch or not _enabled or not _focused:
		return
	if not down:
		if not _touches.has(id):
			return
		_touches.erase(id)
		_shift_touches.erase(id)
		if _drift_points.erase(id):
			queue_redraw()
		if id == _thumb:
			_center_thumb()
	elif not _touches.has(id):
		var action := _hit(point, true)
		if action.is_empty() or (action in ANALOG and _thumb != NO_POINTER):
			return
		_touches[id] = action
		if action == "gas" and Profile.transmission:
			_shift_touches[id] = {"start": point, "armed": true}
		if action in ANALOG:
			_thumb = id
			_move_thumb(action, point, true)
		elif action == "reset":
			recover.emit()
		elif action == "horn":
			honk.emit()
		elif action == "gyro":
			center_gyro()
		elif action == "drift" and _road.has_point(point):
			_drift_points[id] = point
			queue_redraw()
	elif id in _shift_touches and absf(point.x - _shift_touches[id].start.x) <= _areas.gas.size.x * 0.65:
		# Keep the accelerator pressed while shifting, even past its top.
		# The trip back to the resting point must not undo the shift. A
		# second deliberate swipe can then shift again without lifting.
		var swipe: Dictionary = _shift_touches[id]
		var delta_y: float = swipe.start.y - point.y
		if swipe.armed and absf(delta_y) >= _areas.gas.size.y * SHIFT_TRAVEL:
			_shift(1 if delta_y > 0.0 else -1)
			swipe.armed = false
		elif absf(delta_y) <= _areas.gas.size.y * SHIFT_RETURN:
			swipe.armed = true
	elif id == _thumb:
		# A thumb stays captured outside the pad until this finger lifts.
		_move_thumb(_touches[id], point, false)
	else:
		var previous: String = _touches[id]
		_shift_touches.erase(id)
		# Bridge the small gaps between buttons and allow sliding between
		# pedals. Drags can never fire a horn, recovery or drift.
		if previous not in ["reset", "horn", "drift", "gyro"] and (
			previous.is_empty() or not _areas[previous].grow(8).has_point(point)
		):
			_touches[id] = _hit(point, false)
	get_viewport().set_input_as_handled()
	_refresh_controls()


func _center_thumb() -> void:
	_thumb = NO_POINTER
	_analog = Vector2.ZERO
	_spoke = Vector2.ZERO
	_turn = 0.0
	_hub_drag = false


func _move_thumb(action: String, point: Vector2, fresh: bool) -> void:
	var area: Rect2 = _areas[action]
	var offset := point - area.get_center()
	var radius := area.size.x * 0.5
	var intent := Vector2.ZERO
	match action:
		"stick":
			# Map a circular reach onto two independent analog axes. At a
			# diagonal the player can use full gas and steering together.
			var unit := offset / (radius * Layout.STICK_TRAVEL)
			var reach := maxf(absf(unit.x), absf(unit.y))
			if reach > 0.0:
				unit *= minf(unit.length(), 1.0) / reach
			intent = Vector2(_axis(unit.x), _axis(-unit.y))
		"slide":
			intent.x = _axis(offset.x / (radius * Layout.SLIDE_TRAVEL))
		"wheel":
			intent.x = _rotate_wheel(offset / radius, fresh)
	_analog = Crew.masked(intent, actions)


func _axis(value: float) -> float:
	# Leave a small center zone for a resting thumb and straight driving.
	return signf(value) * clampf(inverse_lerp(0.085, 1.0, absf(value)), 0, 1)


func _rotate_wheel(offset: Vector2, fresh: bool) -> float:
	var hub := offset.length() < 0.28
	if fresh:
		_hub_drag = hub
		_hub_start = offset.x
	if _hub_drag:
		_turn = _axis((offset.x - _hub_start) / 0.75)
	else:
		# Track incremental angles across the +/- PI seam. Crossing the hub
		# breaks the angle reference so the wheel never flips 180 degrees.
		if not hub and _spoke != Vector2.ZERO:
			_turn += _spoke.angle_to(offset) / Layout.WHEEL_LOCK
		_spoke = Vector2.ZERO if hub else offset
	_turn = clampf(_turn, -1 if actions & Crew.LEFT else 0, 1 if actions & Crew.RIGHT else 0)
	return _turn


func _refresh_controls() -> void:
	if not _touch or _display.scale <= 0:
		return
	var held := _touches.values()
	var analog := _analog if _thumb != NO_POINTER else Vector2(_tilt, 0)
	_display.gyro_caption = Motion.CAPTIONS[gyro.state]
	_display.manual = Profile.transmission != 0
	for action in _areas:
		var active: bool = action in held or (action == "slide" and absf(_tilt) > 0)
		_display.update(action, _allowed(action), active, analog, actions, _spoke)


func _draw() -> void:
	for point in _drift_points.values():
		_display.skid(self, point)
