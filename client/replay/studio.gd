extends "res://client/ui/replay_studio.gd"
## All edits are transient camera decisions. Input is local and replay poses
## are read from the original tape for every seek, clip and export frame.
const CameraRig := preload("res://client/replay/studio_camera.gd")
const Capture := preload("res://client/replay/studio_capture.gd")
const FilmAudio := preload("res://client/replay/film_audio.gd")
const Impact := preload("res://client/replay/impact.gd")
const Meter := preload("res://client/replay/impact_meter.gd")
const Reel := preload("res://client/replay/reel.gd")
const LENGTHS := [5, 10, 15, 30]
const MOVES := {
	"left": Vector3.LEFT, "right": Vector3.RIGHT, "forward": Vector3.FORWARD,
	"back": Vector3.BACK, "rise": Vector3.UP, "drop": Vector3.DOWN,
}
var rig := CameraRig.new()
var output := Capture.new()
var _length := 0
var _tape: RefCounted
var _lens: Camera3D
var _saved := {}
var _clip_end := 0.
var _clips: Array[Dictionary] = []
var _hits: Array[Dictionary] = []
var _has_scanned := false
var _meter := Meter.new()
var _pin := false
var _incident := {}
var _drag := false
var _finger := -1
var _interpolation := {}
var _audio := true
var _mixer: FilmAudio
var _vertical := false


func bind(director: Control) -> void:
	prepare(director)
	_tape = director._tape
	add_child(_meter)
	_meter.hide()
	_box.visibility_changed.connect(_show_meter)
	_box.visibility_changed.connect(_mark_keys)
	_lens = director._lens
	_lens.add_child(rig)
	rig.setup(_lens, _tape.track.path)
	add_child(output)
	output.setup(_lens)
	output.movie_selected.connect(_write)
	output.started.connect(_saving.bind(true))
	output.progress.connect(_count)
	output.ended.connect(_finish)
	hide()


func _exit_tree() -> void:
	_restore_interpolation()
	if is_instance_valid(rig):
		rig.hide()
		rig.queue_free()


func open() -> void:
	if visible:
		dismiss()
		return
	_pause()
	show()
	_select(_tab)
	_fold(false)


func _pause() -> void:
	if not _director.paused:
		_director.toggle()


func _process(dt: float) -> void:
	if visible and not _status.visible and rig.mode == CameraRig.FREE:
		rig.fly(dt)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _status.visible:
		if event.is_action_pressed("ui_cancel"):
			output.cancel()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		dismiss()
		get_viewport().set_input_as_handled()
	elif rig.mode == CameraRig.FREE:
		if event is InputEventScreenTouch:
			if event.pressed or event.index == _finger:
				_finger = event.index if event.pressed else -1
		elif event is InputEventScreenDrag and event.index == _finger:
			rig.turn(event.relative * .0042)
		elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		elif event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_drag = event.pressed
			elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				rig.travel(Vector3.FORWARD if event.button_index == MOUSE_BUTTON_WHEEL_UP else Vector3.BACK)
		elif event is InputEventMouseMotion and _drag:
			_drag = bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT)
			if _drag:
				rig.turn(event.relative * .0042)


func frame_step(direction: int) -> void:
	if output.busy or _status.visible:
		return
	_pause()
	_director.stop_reel()
	# Strictly previous or next *recorded* row, including the final short
	# interval and any missing packets in an online recording.
	var ms: float = _director.time_ms
	var index: int = _tape._upper(ms if direction > 0 else ms - .001)
	if direction < 0:
		index -= 1
	index = clampi(index, 0, _tape.frames - 1)
	_director.seek(_tape._raw.decode_u32(index * _tape._stride))


func _mode(next: int) -> void:
	_director.stop_reel()
	_drag = false
	_finger = -1
	rig.mode = next
	_lens.reset_follow()
	_director._cut = true
	_director._render(_director.STEP, _director.time_ms)
	_director._caption()


func _fly() -> void:
	if rig.mode != CameraRig.FREE:
		_mode(CameraRig.FREE)


func _jump_to(key: Dictionary) -> void:
	if not key:
		return
	_pause()
	_fly()
	_lens.global_transform = key.pose
	_lens.fov = key.fov
	_director.seek(key.ms)


func _scan() -> void:
	if not _has_scanned:
		_hits = Reel.crashes(_tape)
		_has_scanned = true


func _closest_hit(direction := 0) -> Dictionary:
	if _hits.is_empty():
		return {}
	var now := roundi(_director.time_ms)
	if direction > 0:
		for hit in _hits:
			if hit.ms > now:
				return hit
		return _hits.front()
	if direction < 0:
		for i in range(_hits.size() - 1, -1, -1):
			if _hits[i].ms < now:
				return _hits[i]
		return _hits.back()
	var best := _hits.front() as Dictionary
	for hit in _hits:
		if absi(hit.ms - now) < absi(best.ms - now):
			best = hit
	return best


func _show_meter() -> void:
	_meter.visible = _pin and _tab == 4 and _box.visible and not _meter.data.is_empty()


func show_impact(data: Dictionary) -> void:
	_meter.data = data
	_show_meter()


func _inspect(hit: Dictionary) -> void:
	if hit.is_empty():
		return
	_pause()
	_director.stop_reel()
	rig.mode = -1
	_director._index = _tape.players.find_custom(func(s): return s.id == hit.id)
	_director.seek(hit.ms)
	_incident = Impact.inspect(_tape, hit)
	show_impact(_incident)


func _compare(on: bool) -> void:
	_director.compare(on, int(_incident.get("other", 0)))
	_split = is_instance_valid(_director._duel)
	output.compare = _director._duel.secondary if _split else null
	queue_redraw()


func _act(id: String) -> void:
	if id == "cancel":
		output.cancel()
		return
	if _status.visible:
		return
	var msg := ""
	var stamp := roundi(_director.time_ms)
	match id:
		"fly":
			if rig.mode == CameraRig.FREE:
				_director._angle = 0
				_mode(-1)
			else:
				_fly()
		"aim":
			_fly()
			rig.aim()
		"in", "out":
			_fly()
			_lens.fov = clampf(_lens.fov + (-6. if id == "in" else 6.), 22., 104.)
		"prior", "next":
			frame_step(-1 if id == "prior" else 1)
		"add":
			_pause()
			if not rig.rail.put(stamp, _lens.global_transform, _lens.fov):
				msg = "24 keys reached. Delete a camera key to make space."
			else:
				_fly()
		"remove":
			_pause()
			if not rig.rail.remove(stamp):
				msg = "Visit a key with the arrows, then delete it."
			elif rig.mode == CameraRig.PATH:
				_fly()
		"prev_key", "next_key":
			_jump_to(rig.rail.nearby(stamp, -1 if id == "prev_key" else 1))
		"edit": _fly()
		"run":
			if rig.rail.keys.size() >= 2:
				_pause()
				_mode(CameraRig.PATH)
				_director.seek(rig.rail.keys.front().ms)
				_director.toggle()
		"light": rig.light = (rig.light + 1) % CameraRig.LIGHTS.size()
		"near", "far":
			rig.focus = posmod(rig.focus + (-1 if id == "near" else 1), CameraRig.FOCUS.size())
		"focus": rig.focus = 0
		"blur": rig.depth = (rig.depth + 1) % CameraRig.BLUR.size()
		"dimmer", "brighter": rig.exposure = clampi(rig.exposure + (-1 if id == "dimmer" else 1), -6, 6)
		"reset":
			rig.exposure = 0
			rig.light = 0
			rig.focus = 0
			rig.depth = 0
		"format":
			_portrait = not _portrait
			output.portrait = _portrait
			queue_redraw()
		"length": _length = (_length + 1) % LENGTHS.size()
		"sound": _audio = not _audio
		"short":
			_pause()
			_vertical = true
			output.portrait = true
			output.compare = null
			_clips = Reel.automatic(_tape, _director.focus_id())
			output.choose_movie(true)
			return
		"snap", "png":
			_pause()
			output.photo()
			return
		"preview", "reel":
			_scan()
			_clips = _hits
			if _clips.is_empty():
				msg = "No big hits, rolls or falls in this recording."
			elif id == "reel":
				_pause()
				output.choose_movie(true)
			elif _director.in_reel():
				_director.stop_reel()
				_pause()
			else:
				_director.play_reel(_clips)
		"avi":
			_pause()
			output.choose_movie(false)
		"prior_hit", "next_hit":
			_pin = true
			_inspect(_closest_hit(1 if id == "next_hit" else -1))
		"data":
			_pin = not _pin
			if _pin:
				_inspect(_closest_hit())
			_show_meter()
		"cut":
			if _director.in_reel():
				_pause()
				_director.stop_reel()
			else:
				var hit := _closest_hit()
				if hit:
					_inspect(hit)
					var single: Array[Dictionary] = [hit]
					_director.play_reel(single)
		"compare":
			_compare(not _split)
		"other":
			if _split:
				_director._duel.choose(_director._frame.cars, _director.focus_id(), true)
				_director._cut = true
				_director._render(_director.STEP, _director.time_ms)
			else:
				_compare(true)
		"card":
			_pause()
			var moment := _closest_hit()
			var info := Impact.inspect(_tape, moment) if moment else {}
			output.photo(Capture.Card.describe(_director, info))
			return
		"what_if":
			if _director.take_wheel():
				return
			msg = "No live frame for that car. Try a different driver."
		_:
			if MOVES.has(id):
				_fly()
				rig.travel(MOVES[id] * 1.25)
	if _tab == 2:
		rig.adjust()
	_refresh()
	if msg:
		_tip.text = msg


func _mark_keys() -> void:
	_director.mark_camera_keys(rig.rail.keys if _tab == 1 and _box.is_visible_in_tree() else [])


func _refresh() -> void:
	_show_meter()
	_mark_keys()
	match _tab:
		0:
			_buttons.fly.text = "Follow car" if rig.mode == CameraRig.FREE else "Fly free"
			_tip.text = "Drag to aim. WASD moves, Q / E changes height. Shift flies faster."
			if Profile.has_touch_controls():
				_tip.text = "Fly free, drag the track to aim and use the buttons to move."
		1:
			var n := rig.rail.keys.size()
			_buttons.run.disabled = n < 2
			for key in ["prev_key", "next_key", "remove"]:
				_buttons[key].disabled = n == 0
			_tip.text = "%d / 24 keys. Set a pose, seek to a new time and add another." % n
		2:
			_buttons.light.text = CameraRig.LIGHTS[rig.light]
			_buttons.focus.text = "%s m" % CameraRig.FOCUS[rig.focus] if rig.focus else "Auto"
			_buttons.blur.text = "Blur %d / 3" % rig.depth
			_buttons.snap.disabled = not Capture.Transfer.can_pick()
			_tip.text = "Exposure %+.2f EV. Auto tracks the driver. Tap the distance to reset." % (rig.exposure * .25)
		3:
			_buttons.format.text = "9:16" if _portrait else "16:9"
			_buttons.length.text = "%d sec" % LENGTHS[_length]
			_buttons.png.disabled = not Capture.Transfer.can_pick()
			_buttons.sound.text = "Audio on" if _audio else "Muted"
			for key in ["avi", "length", "reel", "sound", "short"]:
				_buttons[key].disabled = not Capture.can_movie()
			_buttons.preview.text = "Stop reel" if _director.in_reel() else "Crash reel"
			_tip.text = "24 fps AVI. Engines, skids, horns and impacts only. Auto picks the best moments in 9:16."
			if not Capture.can_movie():
				_tip.text = "Video export is available in desktop builds."
			if not Capture.Transfer.can_pick():
				_tip.text = "This device has no file picker. Use Hide UI for a clean screenshot."
			elif _split:
				_tip.text = "Split exports stack the cameras in 9:16. Auto vertical always uses one camera."
		4:
			_scan()
			for key in ["prior_hit", "next_hit", "data", "cut"]:
				_buttons[key].disabled = _hits.is_empty()
			_buttons.data.text = "Hide data" if _pin else "Show data"
			_buttons.cut.text = "Stop cut" if _director.in_reel() else "Watch cut"
			_buttons.compare.disabled = _tape.players.size() < 2
			_buttons.compare.text = "Single view" if _split else "Compare"
			_buttons.other.disabled = _tape.players.size() < 3
			_buttons.card.disabled = not Capture.Transfer.can_pick()
			_tip.text = "Find a hit, then try What If? to drive from 5 seconds earlier. Your result stays saved."
			if _hits.is_empty():
				_tip.text = "No crashes found. Try What If? to take control five seconds before the current frame."
			elif _split:
				_tip.text = "Use the bottom car arrows for the left view. Other car changes the right. Exports hide names."
			elif _pin and _incident:
				_tip.text = Impact.line(_incident)


func _count(frame: int, limit: int) -> void:
	_progress.max_value = maxi(1, limit)
	_progress.value = frame
	_progress.show()
	_frames.text = "Saving  ·  %.1f s  /  %d s" % [float(frame) / Capture.Writer.FPS, limit / Capture.Writer.FPS]


func _write(path: String, reel: bool) -> void:
	_pause()
	_director.stop_reel()
	_saved = {"ms": _director.time_ms, "index": _director._index, "pose": _lens.global_transform,
		"fov": _lens.fov, "mode": rig.mode}
	# Export advances on completed render frames, independent of physics
	# ticks. Interpolating that second clock would duplicate wheel poses.
	for node: Node in [_director._fleet, _director._circuit, _lens]:
		_interpolation[node] = node.physics_interpolation_mode
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var seconds: int = LENGTHS[_length]
	_clip_end = float(_tape.end_ms)
	if reel:
		seconds = 30
		_director.play_reel(_clips, true)
	elif rig.mode == CameraRig.PATH:
		_clip_end = float(rig.rail.keys.back().ms)
		_director.seek(rig.rail.keys.front().ms)
	elif _director.time_ms >= _clip_end:
		_director.seek(maxf(_tape.start_ms, _clip_end - seconds * 1000.))
	if _audio:
		_mixer = FilmAudio.new(Sound)
	output.record(path, seconds, _advance, _audio_block if _audio else Callable())


func _audio_block() -> PackedByteArray:
	return _mixer.block(_tape, _director._frame, _director._roster, _director.focus_id(),
		_lens.global_basis.x, _director.time_ms)


func _advance(dt: float) -> bool:
	if _director.in_reel():
		return _director.advance(dt)
	if _director.time_ms >= _clip_end:
		return false
	return _director.advance(dt, _clip_end)


func _finish(message: String) -> void:
	_mixer = null
	if _vertical:
		_vertical = false
		output.portrait = _portrait
		output.compare = _director._duel.secondary if _split else null
	if _saved:
		_director.stop_reel()
		_director._index = _saved.index
		rig.mode = _saved.mode
		_lens.global_transform = _saved.pose
		_lens.fov = _saved.fov
		_director.seek(_saved.ms)
		_saved = {}
	_restore_interpolation()
	_saving(false)
	_refresh()
	_tip.text = message


func _restore_interpolation() -> void:
	for node in _interpolation:
		if is_instance_valid(node):
			node.physics_interpolation_mode = _interpolation[node]
			node.reset_physics_interpolation()
	_interpolation.clear()
