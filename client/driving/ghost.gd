extends RefCounted
## Ten poses per second, local to the current track and lap count.
## Replays contain only numbers and a known model id. They never join a grid.
const Data := preload("res://client/game/catalog.gd")
const MAGIC := "SDG2"
const MAX_SAMPLES := 18100 # Five six-minute laps at 10 Hz plus the finish.
const BYTES_PER_POSE := 32
var model := ""
var _filename: String
var _recording := PackedVector4Array()
var _replay := PackedVector4Array()
var _flight := PackedVector4Array()
var _recorded_flight := PackedVector4Array()
var _cursor := 0


func _init(track: String, laps: int) -> void:
	_filename = "user://ghost_%s_%d.dat" % [Data.tracks[track].record_id, laps]


func read() -> bool:
	if not FileAccess.file_exists(_filename):
		return false
	var file := FileAccess.open(_filename, FileAccess.READ)
	if file == null or file.get_length() < 13 or file.get_length() > MAX_SAMPLES * BYTES_PER_POSE + 32:
		return false
	if file.get_buffer(4).get_string_from_ascii() != MAGIC:
		return false
	var length := file.get_8()
	if length > 16:
		return false
	var car := file.get_buffer(length).get_string_from_ascii()
	var count := file.get_32()
	if car not in Data.cars or count < 2 or count > MAX_SAMPLES or file.get_length() != 9 + length + count * BYTES_PER_POSE:
		return false
	var poses := PackedVector4Array()
	var air := PackedVector4Array()
	var previous := -1.0
	for i in count:
		var pose := Vector4(file.get_float(), file.get_float(), file.get_float(), file.get_float())
		var flight := Vector4(file.get_float(), file.get_float(), file.get_float(), file.get_float())
		if not flight.is_finite() or flight.length_squared() > 4000000:
			return false
		if not pose.is_finite() or maxf(absf(pose.x), absf(pose.y)) > 2000 or pose.w <= previous:
			return false
		poses.append(pose)
		air.append(flight)
		previous = pose.w
	_replay = poses
	_flight = air
	_cursor = 0
	model = car
	return true


func record(s: Dictionary, time_ms: int) -> void:
	if time_ms < 0 or _recording.size() == MAX_SAMPLES:
		return
	if not _recording.is_empty():
		var elapsed := time_ms - _recording[-1].w
		if elapsed <= 0.0 or (elapsed < 99.0 and s.finish_ms <= 0):
			return
	_recording.append(Vector4(s.x, s.z, s.yaw, time_ms))
	_recorded_flight.append(Vector4(s.y, s.pitch, s.air, s.fall))


func write(car: String) -> void:
	if _recording.size() < 2:
		return
	var file := FileAccess.open(_filename, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save the new ghost")
		return
	file.store_buffer(MAGIC.to_ascii_buffer())
	file.store_8(car.length())
	file.store_buffer(car.to_ascii_buffer())
	file.store_32(_recording.size())
	for i in _recording.size():
		for p: Vector4 in [_recording[i], _recorded_flight[i]]:
			file.store_float(p.x)
			file.store_float(p.y)
			file.store_float(p.z)
			file.store_float(p.w)


func at(time_ms: int) -> Dictionary:
	if _replay.is_empty() or time_ms < 0 or time_ms > _replay[-1].w:
		return {}
	while _cursor < _replay.size() - 2 and _replay[_cursor + 1].w < time_ms:
		_cursor += 1
	var a := _replay[_cursor]
	var b := _replay[_cursor + 1]
	var span := b.w - a.w
	# A checkpoint respawn can move the car hundreds of meters within a sample.
	var teleported := Vector2(a.x, a.y).distance_squared_to(Vector2(b.x, b.y)) > 64.0
	var t := clampf((time_ms - a.w) / span, 0.0, 1.0)
	if (teleported or span >= 200.0) and time_ms < b.w:
		t = 0.0
	var first := _flight[_cursor]
	var second := _flight[_cursor + 1]
	var pose := first.lerp(second, t)
	return {
		"x": lerpf(a.x, b.x, t), "z": lerpf(a.y, b.y, t), "yaw": lerp_angle(a.z, b.z, t),
		"y": pose.x, "pitch": lerp_angle(first.y, second.y, t), "air": pose.z, "fall": pose.w,
	}
