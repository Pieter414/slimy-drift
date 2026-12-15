extends RefCounted
## Each packet is independent. A late packet may be dropped with no effect on
## decoding the next one. The first byte is reserved for the server's seat ID.
const RATE := 8000
const FRAMES := 320
const BYTES := 2 + FRAMES
const RANGE := 60.0
const LOG_256 := 5.54517744448
static var _samples := PackedFloat32Array()


static func encode(pcm: PackedVector2Array, sequence: int) -> PackedByteArray:
	var packet := PackedByteArray()
	packet.resize(BYTES)
	packet[1] = sequence & 255
	var pos := 0
	for i in FRAMES:
		# Average both channels over the corresponding interval of the mix.
		var limit := floori((i + 1) * float(pcm.size()) / FRAMES)
		var n := maxi(1, limit - pos)
		var total := 0.0
		while pos < limit:
			total += pcm[pos].x + pcm[pos].y
			pos += 1
		var v := clampf(total / (2 * n), -1.0, 1.0)
		var level := roundi(127.0 * log(1.0 + 255.0 * absf(v)) / LOG_256)
		packet[i + 2] = level | (128 if v < 0.0 else 0)
	return packet


static func decode(packet: PackedByteArray, gain: Vector2) -> PackedVector2Array:
	var pcm := PackedVector2Array()
	if packet.size() != BYTES:
		return pcm
	if _samples.is_empty():
		for i in 256:
			var x := (exp(float(i & 127) * LOG_256 / 127.0) - 1.0) / 255.0
			_samples.append(-x if i >= 128 else x)
	pcm.resize(FRAMES)
	for i in FRAMES:
		pcm[i] = gain * _samples[packet[i + 2]]
	return pcm


static func stereo(offset: Vector3, right: Vector3) -> Vector2:
	var distance := offset.length()
	var pan := clampf(offset.dot(right) / maxf(3.0, distance), -0.96, 0.96)
	var level := 1.0 - smoothstep(4.0, RANGE, distance)
	return Vector2(sqrt(1.0 - pan), sqrt(1.0 + pan)) * level * 0.7
