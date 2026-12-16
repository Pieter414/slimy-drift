extends RefCounted
## Previous laps already exist in a haunted recording. Seek them by timestamp
## without recording 40 additional traffic poses or recursing through Tape.at.
var _starts: Array[PackedInt32Array] = []
var _frames := -1


func _index(tape: RefCounted) -> void:
	_frames = tape.frames
	_starts.clear()
	for slot in tape.players.size():
		var prefix: int = tape.ROW + slot * tape.CAR
		var rows := PackedInt32Array([0])
		for lap in range(2, tape.laps + 1):
			var lo := int(rows[-1])
			var hi := _frames
			while lo < hi:
				var mid := (lo + hi) >> 1
				if tape._raw[mid * tape._stride + prefix + 24] < lap:
					lo = mid + 1
				else:
					hi = mid
			rows.append(lo)
		_starts.append(rows)


func poses(tape: RefCounted, slot: int, s: Dictionary, ms: float) -> Array:
	var result := []
	if s.lap <= 1 or s.lap > tape.laps or s.finish_ms:
		return result
	if tape.frames != _frames:
		_index(tape)
	var rows := _starts[slot]
	var stride: int = tape._stride
	var raw: PackedByteArray = tape._raw
	var ptr: int = tape.ROW + slot * tape.CAR
	var now := raw.decode_u32(rows[s.lap - 1] * stride)
	for i in s.lap - 1:
		if rows[i + 1] - rows[i] < 2 or (rows[i] == 0 and tape.start_ms > 200):
			continue
		var start := raw.decode_u32(rows[i] * stride)
		var duration := raw.decode_u32(rows[i + 1] * stride) - start
		var stamp := start + fposmod(ms - now, duration)
		var at: int = clampi(tape._upper(stamp) - 1, rows[i], rows[i + 1] - 1)
		var p := at * stride + ptr
		var q := p + stride
		var pose := [raw.decode_s16(p) * .02, raw.decode_s16(p + 2) * .02, raw.decode_s16(p + 4) * .02, raw.decode_s16(p + 12) * .0001]
		var a := raw.decode_u32(at * stride)
		var interval := raw.decode_u32((at + 1) * stride) - a
		if at + 1 < rows[i + 1] and interval > 0 and interval <= 350 and raw.decode_u16(p + 28) == raw.decode_u16(q + 28):
			var t := (stamp - a) / interval
			for axis in 3:
				pose[axis] = lerpf(pose[axis], raw.decode_s16(q + axis * 2) * .02, t)
			pose[3] = lerp_angle(pose[3], raw.decode_s16(q + 12) * .0001, t)
		result.append(pose)
	return result
