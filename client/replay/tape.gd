extends RefCounted
## A bounded 10 Hz record of what happened. No simulation, scripts or local
## secrets travel with a replay. See docs/replays.md for the binary format.
const Events := preload("res://client/driving/events.gd")
const Data := preload("res://client/game/catalog.gd")
const Legacy := preload("res://client/game/legacy_courses.gd")
const Rules := preload("res://client/game/rules.gd")
const Style := preload("res://client/game/driver_style.gd")
const Codec := preload("res://client/replay/state_codec.gd")
const Echoes := preload("res://client/replay/echo_reader.gd")
const MAX_BYTES := 16 * 1024 * 1024
const MAX_FRAMES := 18002
const MAX_DURATION_MS := 1800000
const GREEN_TICK := 540
const SAMPLE_TICKS := 6
const MAGIC := 0x31524453 # SDR1 in little-endian order.
const MAGIC_6 := 0x32524453 # SDR2 extends the modifier field by one byte.
const LEGACY_LAYOUTS := {
	"tide": ["tide_ice5_054c0e78", "tide_ice5_63228308"],
	"mesa": ["mesa_ice5_5ff48ff3", "mesa_ice5_d4da55d0"],
	"grove": ["grove_ice5_a3793001", "grove_ice5_53d6de92"],
	"neon": ["neon_ice5_ff533e09", "neon_ice5_4372afec"],
	"sakura": ["sakura_ice5_be51eaad", "sakura_ice5_f31f1cb2"],
	"paris": ["paris_ice5_8d7f3963", "paris_ice5_b384798f"],
	"fuji": ["fuji_ice5_6a045b75", "fuji_ice5_829a6e91"],
	"bali": ["bali_ice5_68da8e83", "bali_ice5_2cde6630"],
	"monaco": ["monaco_ice5_15a34dcb", "monaco_ice5_56b39f59"],
	"amalfi": ["amalfi_ice5_8dd9a41e", "amalfi_ice5_87b3f646"],
	"aurora": ["aurora_ice5_6353cf24", "aurora_ice5_a96bb2f4"],
	"caldera": ["caldera_ice5_1a99eb46", "caldera_ice5_cb1466af"],
}
const MAGIC_7 := 0x33524453
const MAGIC_8 := 0x34524453
const HEADER := 26
const PREFIX := 16
const DIGEST := 32
const ROW := 22
const OLD_ROW := 6
const CAR := 90
const OLD_CAR := 44
const CELL := 200 # Four metres at 50 position units per metre.
const SIDE := 328 # Covers the entire range of a signed 16-bit coordinate.
static var _corridor_id := ""
static var _corridor := PackedByteArray()
static var _flight_bounds := Rect2()
static var _ceiling := 10000
const CONTINUOUS := [
	"x", "y", "z", "vx", "vy", "vz", "pitch", "air", "fall", "steer", "drifting",
	"progress", "throttle", "protect",
]

var track: Dictionary = {}
var players: Array[Dictionary] = []
var laps := 1
var mods := 0
var event := ""
var start_ms := 0
var end_ms := 0
var highlight_ms := -1
var highlight_id := 0
var date := ""
var frames := 0

var _stamp := 0
var _stride := 0
var _raw := PackedByteArray()
var _slot := {}
var _horns := 0
var _last_tick := -1
var _done := false
var _best := 0.0
var _recent := {}
var _echoes: Echoes


func begin(route: Dictionary, count: int, modifiers: int, roster: Array, event_id := "") -> void:
	event = event_id
	track = route
	laps = count
	mods = modifiers
	_stamp = int(Time.get_unix_time_from_system())
	date = Time.get_datetime_string_from_unix_time(_stamp) + "Z"
	frames = 0
	start_ms = 0
	end_ms = 0
	highlight_id = 0
	highlight_ms = -1
	_last_tick = -1
	_horns = 0
	_done = false
	_best = 0.0
	_recent.clear()
	_echoes = Echoes.new() if event == "haunted" else null
	_raw = PackedByteArray()
	_slot.clear()
	players = []
	_stride = ROW + CAR * roster.size()
	if roster.is_empty() or roster.size() > 10 or count < 1 or count > 5 or not Rules.valid_mods(mods) or event not in Events.IDS or mods & Events.blocked(event):
		return
	for p in roster:
		var entry := {
			"id": int(p.id), "car": str(p.car), "name": str(p.name),
			"paint": int(p.paint), "style": int(p.get("style", 0)),
			"distance_m": int(p.get("distance_m", 0)),
		}
		if not _valid_entry(entry) or entry.id in _slot:
			players.clear()
			_slot.clear()
			return
		_slot[entry.id] = players.size()
		players.append(entry)


static func _printable(code: int) -> bool:
	# Reject terminal controls, invalid Unicode scalars and direction overrides.
	return (
		code >= 32 and code <= 0x10ffff and (code < 127 or code > 159)
		and (code < 0xd800 or code > 0xdfff) and (code < 0x2028 or code > 0x202e)
		and (code < 0x2066 or code > 0x2069)
	)


static func _valid_entry(p: Dictionary) -> bool:
	if (
		p.id < 1 or p.id > 29 or not Data.cars.has(p.car) or p.paint < 0
		or p.paint >= Data.PAINTS.size() or p.style < 0 or p.style > Style.MAX_STYLE
		or p.get("distance_m", 0) < 0 or p.get("distance_m", 0) > Codec.MAX_DISTANCE
		or p.name.length() > 64 or p.name.strip_edges().is_empty()
	):
		return false
	for i in p.name.length():
		if not _printable(p.name.unicode_at(i)):
			return false
	return true


func horn(id: int) -> void:
	if id in _slot and not _done:
		_horns |= 1 << int(_slot[id])


func capture(frame: Dictionary) -> void:
	if _done or players.is_empty() or frame.cars.size() != players.size():
		return
	var tick := int(frame.tick)
	var ms := int(frame.time_ms)
	var final: bool = frame.get("phase", "") == "results"
	if tick < GREEN_TICK or tick < _last_tick or ms < 0 or ms > MAX_DURATION_MS:
		return
	if not final and tick < _last_tick + SAMPLE_TICKS:
		return
	var replace := tick == _last_tick
	if frames >= MAX_FRAMES and not replace:
		return
	# Never depend on the snapshot order. Co-drivers, bots and spectators
	# can make car IDs sparse, and place changes continuously during a race.
	var seen := 0
	for s in frame.cars:
		if s.id not in _slot or seen & (1 << int(_slot[s.id])):
			return
		seen |= 1 << int(_slot[s.id])
	var offset := (frames - int(replace)) * _stride
	if _raw.size() < offset + _stride:
		# Grow geometrically rather than copying a long race at each sample.
		_raw.resize(mini(MAX_FRAMES, maxi(64, 2 * frames)) * _stride)
	if frames == 0:
		start_ms = ms
	if replace:
		_horns |= _raw.decode_u16(offset + 4)
	elif frames > 0:
		_find_hit(frame.cars, ms, offset - _stride + ROW)
	_raw.encode_u32(offset, ms)
	_raw.encode_u16(offset + 4, _horns)
	Codec.director(_raw, offset + 6, frame.get("director", {}) if mods & Rules.DIRECTOR else {})
	_horns = 0
	for s in frame.cars:
		_write_car(offset + ROW + int(_slot[s.id]) * CAR, s, tick)
		if final:
			players[_slot[s.id]].distance_m = clampi(int(s.get("distance_m", 0)), 0, Codec.MAX_DISTANCE)
	if not replace:
		frames += 1
	end_ms = ms
	_last_tick = tick
	_done = final


func _find_hit(cars: Array, ms: int, last: int) -> void:
	# A fall alone also sets crash to 1. Only a new hard hit credited by
	# the simulation can nominate a nearby victim for the highlight.
	for a in cars:
		var prev := last + int(_slot[a.id]) * CAR
		if int(a.hits) <= _raw.decode_u16(prev + 34) or ms - end_ms > 250:
			continue
		var victim := 0
		var best := 0.0
		for b in cars:
			if a.id == b.id or b.crash <= 0.0:
				continue
			var dist := Vector3(a.x - b.x, a.y - b.y, a.z - b.z).length()
			if dist > 5.0 + (ms - end_ms) * 0.13:
				continue
			var score: float = b.crash / (1.0 + 0.03 * dist)
			if score > best:
				best = score
				victim = b.id
		if victim:
			_recent[victim] = {"at": ms, "power": best}
	for car in cars:
		if car.id not in _recent:
			continue
		var hit: Dictionary = _recent[car.id]
		if ms - hit.at > 2500:
			_recent.erase(car.id)
			continue
		var strength: float = hit.power
		if car.fall > 0.0:
			strength += 1.0
			_recent.erase(car.id)
		if strength > _best:
			_best = strength
			highlight_ms = hit.at
			highlight_id = car.id


func _write_car(p: int, s: Dictionary, tick: int) -> void:
	_raw.encode_s16(p, roundi(s.x * 50.0))
	_raw.encode_s16(p + 2, roundi(s.y * 50.0))
	_raw.encode_s16(p + 4, roundi(s.z * 50.0))
	_raw.encode_s16(p + 6, roundi(s.vx * 256.0))
	_raw.encode_s16(p + 8, roundi(s.vy * 256.0))
	_raw.encode_s16(p + 10, roundi(s.vz * 256.0))
	_raw.encode_s16(p + 12, roundi(wrapf(s.yaw, -PI, PI) * 10000.0))
	_raw.encode_s16(p + 14, roundi(wrapf(s.pitch, -PI, PI) * 10000.0))
	_raw.encode_u16(p + 16, roundi(s.air * 1000.0))
	_raw.encode_u16(p + 18, roundi(s.fall * 1000.0))
	_raw[p + 20] = roundi(s.crash * 255.0)
	_raw.encode_s8(p + 21, roundi(s.steer * 127.0))
	_raw[p + 22] = roundi(s.drifting * 255.0)
	_raw[p + 23] = int(s.braking) | (int(s.offroad) << 1) | (int(s.get("handbrake", false)) << 2)
	var age := tick - int(s.get("blast_tick", 0))
	if mods & Rules.EXPLOSIVE_HORN and age >= 0 and age < 30:
		_raw[p + 23] |= (age + 1) << 3
	_raw[p + 24] = int(s.lap)
	_raw[p + 25] = int(s.gate)
	_raw[p + 26] = int(s.checkpoint)
	_raw[p + 27] = int(s.place)
	_raw.encode_u16(p + 28, int(s.recoveries))
	_raw.encode_s32(p + 30, int(s.finish_ms))
	_raw.encode_u16(p + 34, int(s.hits))
	_raw.encode_u32(p + 36, int(s.drift))
	_raw.encode_u16(p + 40, roundi(s.progress * 10000.0))
	_raw.encode_s8(p + 42, roundi(s.get("throttle", 0.0) * 127.0))
	_raw[p + 43] = roundi(s.protect * 100.0)


	_raw[p + 44] = s.get("tune", 0)
	Codec.pack(_raw, p, s)
	_raw.encode_s16(p + 58, roundi(s.get("roll", 0.) * 5000.))
	_raw.encode_s8(p + 60, roundi(s.get("pull", 0.) * 500.))
	for i in 3:
		_raw[p + 61 + i] = roundi(s.get(["heat", "temp", "wear"][i], 0.) * 2.)
	_raw[p + 64] = s.get("slime", 0)
	_raw[p + 65] = s.get("pit", 0)
	_raw.encode_u16(p + 66, mini(65535, s.get("streak", 0)))
	_raw[p + 68] = s.get("dirt", 0)
	_raw[p + 69] = s.get("draft", 0)
	for i in 2:
		var item: Array = s.get("debris" if i == 0 else "trail", [])
		var start := p + 70 + 10 * i
		_raw.encode_u16(start, int(item[-1]) if item else 0)
		if item.is_empty():
			continue
		for k in 3:
			_raw.encode_s16(start + 2 + k * 2, roundi(item[k + 1 - i] * 50.))
		if i == 0:
			_raw[start + 8] = item[0]
		else:
			_raw.encode_s8(start + 8, roundi(item[3] * 127.))
			_raw.encode_s8(start + 9, roundi(item[4] * 127.))


func _read_car(p: int, id: int) -> Dictionary:
	var s := {
		"tune": _raw[p + 44],
		"roll": _raw.decode_s16(p + 58) / 5000., "pull": _raw.decode_s8(p + 60) / 500.,
		"heat": _raw[p + 61] * .5, "temp": _raw[p + 62] * .5, "wear": _raw[p + 63] * .5,
		"slime": _raw[p + 64], "pit": _raw[p + 65], "streak": _raw.decode_u16(p + 66),
		"dirt": _raw[p + 68], "draft": _raw[p + 69], "debris": [], "trail": [],
		"id": id, "x": _raw.decode_s16(p) / 50.0, "y": _raw.decode_s16(p + 2) / 50.0,
		"z": _raw.decode_s16(p + 4) / 50.0, "vx": _raw.decode_s16(p + 6) / 256.0,
		"vy": _raw.decode_s16(p + 8) / 256.0, "vz": _raw.decode_s16(p + 10) / 256.0,
		"yaw": _raw.decode_s16(p + 12) / 10000.0, "pitch": _raw.decode_s16(p + 14) / 10000.0,
		"air": _raw.decode_u16(p + 16) / 1000.0, "fall": _raw.decode_u16(p + 18) / 1000.0,
		"crash": _raw[p + 20] / 255.0, "steer": _raw.decode_s8(p + 21) / 127.0,
		"drifting": _raw[p + 22] / 255.0, "braking": bool(_raw[p + 23] & 1),
		"offroad": bool(_raw[p + 23] & 2), "handbrake": bool(_raw[p + 23] & 4),
		"blast_age": (_raw[p + 23] >> 3) - 1, "lap": _raw[p + 24], "gate": _raw[p + 25], "checkpoint": _raw[p + 26],
		"place": _raw[p + 27], "recoveries": _raw.decode_u16(p + 28),
		"finish_ms": _raw.decode_s32(p + 30), "hits": _raw.decode_u16(p + 34),
		"drift": _raw.decode_u32(p + 36), "progress": _raw.decode_u16(p + 40) / 10000.0,
		"throttle": _raw.decode_s8(p + 42) / 127.0, "protect": _raw[p + 43] / 100.0,
	}


	Codec.unpack(_raw, p, s)
	for i in 2:
		var start := p + 70 + 10 * i
		var life := _raw.decode_u16(start)
		if life:
			var values := [_raw.decode_s16(start + 2) * .02, _raw.decode_s16(start + 4) * .02, _raw.decode_s16(start + 6) * .02]
			if i == 0:
				s.debris = [_raw[start + 8]] + values + [life]
			else:
				s.trail = values + [_raw.decode_s8(start + 8) / 127., _raw.decode_s8(start + 9) / 127., life]
	return s


# First row whose timestamp is greater than time_ms, or frames if none.
func _upper(time_ms: float) -> int:
	var lo := 0
	var hi := frames
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _raw.decode_u32(mid * _stride) <= time_ms:
			lo = mid + 1
		else:
			hi = mid
	return lo


func at(time_ms: float) -> Dictionary:
	if frames == 0:
		return {}
	var ms := clampf(time_ms, start_ms, end_ms)
	var after := _upper(ms)
	var offset := maxi(after - 1, 0) * _stride
	var weight := 0.0
	if after < frames:
		var t := _raw.decode_u32(offset)
		var gap := _raw.decode_u32(after * _stride) - t
		# Hold through a missing network interval instead of drawing a shortcut.
		if gap > 0 and gap <= 350:
			weight = (ms - t) / gap
	var cars: Array[Dictionary] = []
	for i in players.size():
		var p := offset + ROW + i * CAR
		var s := _read_car(p, players[i].id)
		if weight > 0.0 and s.recoveries == _raw.decode_u16(p + _stride + 28):
			var b := _read_car(p + _stride, s.id)
			for key in CONTINUOUS:
				s[key] = lerpf(s[key], b[key], weight)
			s.yaw = lerp_angle(s.yaw, b.yaw, weight)
			s.roll = lerp_angle(s.roll, b.roll, weight)
		if _echoes:
			s.echoes = _echoes.poses(self, i, s, ms)
		if ms >= end_ms:
			s.distance_m = players[i].get("distance_m", 0)
		cars.append(s)
	return {"event": event, "tick": GREEN_TICK + roundi(ms * 0.06), "time_ms": roundi(ms), "cars": cars,
		"director": Codec.read_director(_raw, offset + 6)}


func horns_between(from_ms: float, to_ms: float) -> Array[int]:
	var result: Array[int] = []
	for i in range(_upper(from_ms), _upper(to_ms)):
		var mask := _raw.decode_u16(i * _stride + 4)
		if mask:
			for j in players.size():
				if mask & (1 << j):
					result.append(players[j].id)
	return result


static func _checksum(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()


func encode() -> PackedByteArray:
	if frames < 2 or players.is_empty():
		return PackedByteArray()
	var bytes := PackedByteArray()
	bytes.resize(HEADER)
	bytes.encode_u32(0, MAGIC_8)
	bytes.encode_u32(4, _stamp)
	bytes.encode_u16(8, frames)
	bytes[10] = track.id.length()
	bytes[11] = track.layout_id.length()
	bytes[12] = mods & 255
	bytes.encode_u32(20, (mods >> 8) & 0xffffffff)
	bytes[24] = mods >> 40
	bytes[25] = Events.IDS.find(event)
	bytes[13] = laps
	bytes[14] = players.size()
	bytes[15] = highlight_id
	bytes.encode_s32(16, highlight_ms)
	bytes.append_array(track.id.to_ascii_buffer())
	bytes.append_array(track.layout_id.to_ascii_buffer())
	for p in players:
		var offset := bytes.size()
		bytes.resize(offset + PREFIX + p.name.length() * 4)
		bytes[offset] = p.id
		bytes[offset + 1] = p.paint
		bytes[offset + 2] = p.name.length()
		bytes[offset + 3] = p.car.length()
		bytes.encode_u64(offset + 4, p.style)
		bytes.encode_u32(offset + 12, p.get("distance_m", 0))
		for j in p.name.length():
			bytes.encode_u32(offset + PREFIX + j * 4, p.name.unicode_at(j))
		bytes.append_array(p.car.to_ascii_buffer())
	bytes.append_array(_raw.slice(0, _stride * frames))
	bytes.append_array(_checksum(bytes))
	return bytes


func decode(bytes: PackedByteArray) -> bool:
	# Check bounds independently of the checksum. Imported bytes may have
	# been edited with a new checksum. Never deserialize Variants.
	if bytes.size() < HEADER + DIGEST or bytes.size() > MAX_BYTES:
		return false
	var limit := bytes.size() - DIGEST
	var magic := bytes.decode_u32(0)
	if magic not in [MAGIC, MAGIC_6, MAGIC_7, MAGIC_8] or _checksum(bytes.slice(0, limit)) != bytes.slice(limit):
		return false
	var stamp := bytes.decode_u32(4)
	var rows := bytes.decode_u16(8)
	var current := magic == MAGIC_8
	var modern := current or magic == MAGIC_7
	var header := HEADER if current else (24 if modern else (21 if magic == MAGIC_6 else 20))
	var car_bytes := CAR if modern else OLD_CAR
	var row_bytes := ROW if current else OLD_ROW
	var prefix := PREFIX if current else (12 if modern else 8)
	var event_id := ""
	var flags := bytes[12] if magic == MAGIC else bytes[12] | (bytes[20] << 8)
	if modern:
		var index := bytes[25] if current else bytes[23]
		if index >= (Events.IDS.size() if current else 12):
			return false
		event_id = Events.IDS[index]
		flags |= (bytes.decode_u16(21) << 16)
		if current:
			flags |= bytes.decode_u16(23) << 32
		elif flags >= 1 << 28:
			return false
		if not Rules.valid_mods(flags) or flags & Events.blocked(event_id):
			return false
	var count := bytes[13]
	var size := bytes[14]
	var focus := bytes[15]
	var marker := bytes.decode_s32(16)
	if rows < 2 or rows > MAX_FRAMES or count < 1 or count > 5 or size < 1 or size > 10:
		return false
	var stride := row_bytes + car_bytes * size
	var payload := limit - stride * rows
	var offset := header + bytes[10] + bytes[11]
	if offset > payload:
		return false
	var key := bytes.slice(header, header + bytes[10]).get_string_from_ascii()
	if key.length() != bytes[10] or not Data.valid_route(key):
		return false
	var route := Events.route(key, event_id, flags)
	var layout: String = route.layout_id
	if magic == MAGIC:
		if key not in LEGACY_LAYOUTS:
			return false
		layout = LEGACY_LAYOUTS[key][int(route.reverse)]
	if magic == MAGIC_6:
		layout = Legacy.record_id(route)
		if layout.is_empty():
			return false
	if magic == MAGIC_7:
		layout = Legacy.record_id_7(route)
		if layout.is_empty():
			return false
	if bytes.slice(header + bytes[10], offset) != layout.to_ascii_buffer():
		return false
	var roster: Array[Dictionary] = []
	var seen := {}
	for i in size:
		if offset + prefix > payload:
			return false
		var chars := bytes[offset + 2]
		var length := bytes[offset + 3]
		var end := offset + prefix + 4 * chars + length
		if chars > 64 or end > payload:
			return false
		var p := {
			"id": bytes[offset], "paint": bytes[offset + 1], "style": bytes.decode_u64(offset + 4) if modern else bytes.decode_u32(offset + 4),
			"distance_m": bytes.decode_u32(offset + 12) if current else 0,
			"car": bytes.slice(end - length, end).get_string_from_ascii(), "name": "",
		}
		for j in chars:
			var code := bytes.decode_u32(offset + prefix + j * 4)
			if not _printable(code):
				return false
			p.name += String.chr(code)
		if p.id in seen or p.car.length() != length or not _valid_entry(p):
			return false
		if not current and p.style >= (1 << (52 if modern else 30)):
			return false
		roster.append(p)
		seen[p.id] = true
		offset = end
	if payload != offset or (focus == 0) != (marker == -1) or (focus != 0 and focus not in seen):
		return false
	_build_corridor(route)
	if not _valid_rows(bytes, payload, rows, stride, size, count, marker, flags, car_bytes, row_bytes, event_id):
		return false
	# Commit only after the complete payload has passed validation.
	begin(route, count, flags, roster, event_id)
	if current:
		_raw = bytes.slice(payload, limit)
	else:
		# Normalize legacy rows to the current layout only after all bounds
		# and the appropriate version-specific catalog hash have passed.
		_raw.resize(_stride * rows)
		_raw.fill(0)
		for i in rows:
			var source := payload + i * stride
			var target := i * _stride
			for j in OLD_ROW:
				_raw[target + j] = bytes[source + j]
			for k in size:
				var car_start := target + ROW + k * CAR
				for j in car_bytes:
					_raw[car_start + j] = bytes[source + OLD_ROW + k * car_bytes + j]
				Codec.upgrade(_raw, car_start)
	frames = rows
	start_ms = _raw.decode_u32(0)
	end_ms = _raw.decode_u32((frames - 1) * _stride)
	_stamp = stamp
	date = Time.get_datetime_string_from_unix_time(stamp) + "Z"
	highlight_ms = marker
	highlight_id = focus
	_done = true
	return true


static func _build_corridor(route: Dictionary) -> void:
	# Reject sustained off-map playback before it can force a full road
	# search for each wheel every frame. Cache only the last trusted layout.
	if _corridor_id == route.layout_id:
		return
	_corridor_id = route.layout_id
	# Several master routes crest above the old 200 m limit. Use only
	# trusted track heights, with room for a launch or a midair impact.
	_ceiling = 10000
	for height: float in route.heights:
		_ceiling = maxi(_ceiling, ceili((height + 32.0) * 50.0))
	_corridor.resize(SIDE * SIDE)
	_corridor.fill(0)
	_flight_bounds = Rect2(route.path[0], Vector2.ZERO)
	# A grounded car on a narrow bypass can be far from the main loop.
	# Trust only lanes defined by the catalog, sampled every three metres.
	var centerline: PackedVector2Array = route.path.duplicate()
	for cut in route.get("shortcuts", []):
		var a: Vector2 = route.path[int(cut.from)]
		var b: Vector2 = route.path[int(cut.to)]
		var count := ceili(a.distance_to(b) / 3.0)
		for k in range(1, count):
			centerline.append(a.lerp(b, float(k) / count))
	# A 12.8 m Workshop road has a 9 m driveable half-width including
	# grass. Allow for the nearest path sample, a 4 m cell's half-diagonal
	# and 2 cm quantization. Preserve the original bound on narrower roads.
	var radius := 615 if route.half_width > 5.5 else 575
	for point: Vector2 in centerline:
		_flight_bounds = _flight_bounds.expand(point)
		var center := point * 50.0 + Vector2(32768, 32768)
		var x := int(center.x) / CELL
		var z := int(center.y) / CELL
		for j in range(maxi(z - 3, 0), mini(z + 4, SIDE)):
			for i in range(maxi(x - 3, 0), mini(x + 4, SIDE)):
				var cell := Vector2(i + 0.5, j + 0.5) * CELL
				if cell.distance_squared_to(center) <= radius * radius:
					_corridor[j * SIDE + i] = 1
	# Allow a high-speed low-gravity launch followed by the full fall timer.
	_flight_bounds = _flight_bounds.grow(230.0)


static func _valid_rows(
	bytes: PackedByteArray, start: int, rows: int, stride: int, size: int, count: int, marker: int,
	flags: int, car_bytes: int, row_bytes: int, event_id: String
) -> bool:
	var platform := Events.platform(event_id)
	var max_ms := MAX_DURATION_MS if row_bytes == ROW else count * 360000
	var previous := -1
	var found := marker == -1
	var last_reset := PackedInt32Array()
	last_reset.resize(size)
	last_reset.fill(-1000)
	for i in rows:
		var offset := start + i * stride
		var ms := bytes.decode_u32(offset)
		if ms <= previous or ms > max_ms or bytes.decode_u16(offset + 4) >= (1 << size):
			return false
		if row_bytes == ROW and not Codec.valid_director(bytes, offset + 6, flags, ms):
			return false
		var elapsed := ms - previous
		if i > 0 and elapsed < (15 if i == rows - 1 else 99):
			return false
		previous = ms
		if ms == marker:
			found = true
		var places := 0
		for j in size:
			var p := offset + row_bytes + j * car_bytes
			if car_bytes == CAR and (
				bytes[p + 44] > 53 or bytes[p + 46] > 4 or not Codec.valid(bytes, p, row_bytes == OLD_ROW)
				or absi(bytes.decode_s16(p + 58)) > 31416 or absi(bytes.decode_s8(p + 60)) > 90
				or bytes[p + 61] > 200 or bytes[p + 62] > 200 or bytes[p + 63] > 200
				or bytes[p + 64] > 150 or bytes[p + 65] > 120 or bytes[p + 68] > 150 or bytes[p + 69] > 90
				or bytes.decode_u16(p + 70) > 360 or bytes.decode_u16(p + 80) > 360
				or (bytes.decode_u16(p + 70) > 0 and bytes[p + 78] not in [1, 2])
				or bytes[p + 88] == 128 or bytes[p + 89] == 128
			):
				return false
			if event_id == "sabotage":
				var gate := bytes[p + 45] >> 3
				var lane := bytes.decode_u32(p + 50) & Codec.METER
				if gate >= 8 or lane > 2 or (gate == 0) != (lane == 0):
					return false
			var place := bytes[p + 27]
			var finish := bytes.decode_s32(p + 30)
			var air := bytes.decode_u16(p + 16)
			var fall := bytes.decode_u16(p + 18)
			var resets := bytes.decode_u16(p + 28)
			var x := bytes.decode_s16(p)
			var y := bytes.decode_s16(p + 2)
			var z := bytes.decode_s16(p + 4)
			var vx := bytes.decode_s16(p + 6)
			var vz := bytes.decode_s16(p + 10)
			var cell := ((z + 32768) / CELL) * SIDE + (x + 32768) / CELL
			if (
				place < 1 or place > size or places & (1 << place)
				or bytes[p + 21] == 128 or bytes[p + 42] == 128 or bytes[p + 23] > (247 if flags & Rules.EXPLOSIVE_HORN else 7)
				or bytes[p + 43] > 125 or y < -10000 or y > _ceiling
				or vx * vx + vz * vz > 25600 * 25600
				or absi(bytes.decode_s16(p + 12)) > 31416 or absi(bytes.decode_s16(p + 14)) > 31416
				or bytes[p + 24] < 1 or bytes[p + 24] > count
				or bytes[p + 25] >= 8 or bytes[p + 26] >= 8
				or bytes.decode_u16(p + 40) > count * 10000
				or resets > 1 + ms / 1000 or bytes.decode_u16(p + 34) > 1 + ms / 450
				or bytes.decode_u32(p + 36) > 3000000
				or finish < -1 or finish > ms + 1
				or air > 10000 or air > ms + 20 or fall > 1500 or air < fall
			):
				return false
			if platform and x * x + z * z > 5500 * 5500:
				return false
			if not platform and not _corridor[cell] and (air == 0 or not _flight_bounds.has_point(Vector2(x, z) * 0.02)):
				return false
			places |= 1 << place
			if i == 0:
				continue
			var prior := p - stride
			var was_done := bytes.decode_s32(prior + 30)
			var recovered := resets - bytes.decode_u16(prior + 28)
			if event_id == "haunted" and bytes[p + 24] < bytes[prior + 24]:
				return false
			var team_result := was_done > 0 and (
				(event_id == "chained" and finish >= was_done)
				or (event_id in ["chained", "boss"] and finish == -1)
			)
			if was_done != 0 and ((finish != was_done and not team_result) or recovered != 0):
				return false
			if recovered != 0:
				if recovered < 0 or recovered > 1 + elapsed / 1000 or ms - last_reset[j] < 750:
					return false
				# A recovery during a gap may predate the received frame.
				last_reset[j] = ms - elapsed
				continue
			if not platform and not _corridor[cell] and not finish and elapsed <= 350:
				var old_air := bytes.decode_u16(prior + 16)
				if old_air and absi(air - old_air - elapsed) > 3:
					return false
			# Allow for bumper separation as well as travel. The unlimited
			# case is an actual checkpoint recovery, which playback cuts.
			var dx := x - bytes.decode_s16(prior)
			var dy := y - bytes.decode_s16(prior + 2)
			var dz := z - bytes.decode_s16(prior + 4)
			var limit := elapsed * 5 + 250 # 100 m/s plus 5 m of contact correction.
			if dx * dx + dz * dz > limit * limit or absi(dy) > elapsed * 7 + 300:
				return false
			if was_done and (dx != 0 or dy != 0 or dz != 0):
				return false
	return found
