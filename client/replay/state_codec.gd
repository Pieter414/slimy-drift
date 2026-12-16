extends RefCounted
## SDR4 keeps the 90-byte car width and adds a 16-byte director block
## per row. Packing small counters leaves 30 minutes at ten cars below
## the existing 16 MiB limit without compression or optional allocations.
const Disasters := preload("res://client/game/disasters.gd")
const Rules := preload("res://client/game/rules.gd")
const METER := (1 << 21) - 1
const UNTIL := (1 << 18) - 1
const MAX_TICK := 112000 # Full race plus final incident and rest.
const MAX_DISTANCE := 200000


static func director(raw: PackedByteArray, p: int, value: Dictionary) -> void:
	if value.is_empty():
		raw.encode_u64(p, 0)
		raw.encode_u64(p + 8, 0)
		return
	raw[p] = int(value.get("id", 0))
	raw[p + 1] = int(value.get("points", 0))
	raw[p + 2] = Disasters.IDS.find(value.get("hazard", "")) + 1
	raw[p + 3] = 1
	raw.encode_u32(p + 4, int(value.get("start", 0)))
	raw.encode_u32(p + 8, int(value.get("end", 0)))
	raw.encode_u32(p + 12, int(value.get("ready", 0)))


static func read_director(raw: PackedByteArray, p: int) -> Dictionary:
	if not raw[p + 3]:
		return {}
	return {
		"id": raw[p], "points": raw[p + 1],
		"hazard": Disasters.IDS[raw[p + 2] - 1] if raw[p + 2] else "",
		"start": raw.decode_u32(p + 4), "end": raw.decode_u32(p + 8), "ready": raw.decode_u32(p + 12),
	}


static func valid_director(raw: PackedByteArray, p: int, mods: int, ms: int) -> bool:
	if not raw[p + 3]:
		return not raw.decode_u64(p) and not raw.decode_u64(p + 8)
	if not mods & Rules.DIRECTOR or raw[p + 3] != 1 or raw[p] > 20 or raw[p + 1] > Disasters.MAX_POINTS:
		return false
	if raw[p + 2] > Disasters.IDS.size():
		return false
	return Disasters.valid(read_director(raw, p), Disasters.GREEN + roundi(ms * .06))


static func pack(raw: PackedByteArray, p: int, s: Dictionary) -> void:
	raw[p + 45] = int(s.get("flat", 0)) | (int(s.get("job", 0)) << 3)
	raw[p + 46] = int(s.get("lost", 0))
	raw[p + 47] = roundi(s.get("fuel", 100.) * 2.)
	raw[p + 48] = int(s.get("burst", 0))
	raw[p + 49] = int(s.get("tow", 0)) | (int(s.get("narrow", 0)) << 5)
	raw.encode_u32(p + 50, int(s.get("meter", 0)) | (int(s.get("service", 0)) << 21))
	var timing := int(s.get("until", 0)) | (int(s.get("cool", 0)) << 18)
	timing |= (int(s.get("view", -1)) + 1) << 27
	timing |= int(s.get("auto_drive", false)) << 29
	timing |= int(s.get("opposite", false)) << 30
	raw.encode_u32(p + 54, timing)
	raw[p + 79] = int(s.get("towing", 0))


static func unpack(raw: PackedByteArray, p: int, s: Dictionary) -> void:
	s.flat = raw[p + 45] & 7
	s.job = raw[p + 45] >> 3
	s.lost = raw[p + 46]
	s.fuel = raw[p + 47] * .5
	s.burst = raw[p + 48]
	s.narrow = raw[p + 49] >> 5
	s.tow = raw[p + 49] & 31
	var score := raw.decode_u32(p + 50)
	s.meter = score & METER
	s.service = score >> 21
	var timing := raw.decode_u32(p + 54)
	s.until = timing & UNTIL
	s.cool = (timing >> 18) & 511
	s.view = ((timing >> 27) & 3) - 1
	s.auto_drive = bool(timing & (1 << 29))
	s.opposite = bool(timing & (1 << 30))
	s.towing = raw[p + 79]


static func valid(raw: PackedByteArray, p: int, legacy: bool) -> bool:
	var score := raw.decode_u32(p + 50)
	var timing := raw.decode_u32(p + 54)
	if legacy:
		return (raw[p + 45] <= 4 and raw[p + 47] <= 1 and raw[p + 48] <= 20
			and raw[p + 49] <= 4 and score <= 1800000 and timing <= UNTIL)
	return (
		(raw[p + 45] & 7) <= 4 and raw[p + 45] >> 3 <= 20 and raw[p + 47] <= 200
		and raw[p + 48] <= 120 and (raw[p + 49] & 31) <= 29 and raw[p + 49] >> 5 <= 4
		and (score & METER) <= 1800000 and score >> 21 <= 1200 and (timing & UNTIL) <= MAX_TICK
		and ((timing >> 18) & 511) <= 480 and not timing >> 31 and raw[p + 79] <= 240
	)


static func upgrade(raw: PackedByteArray, p: int) -> void:
	# The legacy fields have already passed range checks. Read all bits
	# before overwriting them. The old debris padding byte was unused.
	raw.encode_u32(p + 54, raw.decode_u32(p + 54) | (raw[p + 47] << 30))
	raw[p + 45] |= raw[p + 48] << 3
	raw[p + 47] = 200
	raw[p + 48] = 0
	raw[p + 49] <<= 5
	raw[p + 79] = 0
