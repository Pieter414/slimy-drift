extends RefCounted
## Portable editor format. Keep the bounded integer sampling and validation
## in sync with server/blueprint.go. A code contains data only, never a path.
const Layout := preload("res://client/game/workshop_layout.gd")
const MAX_CODE := 207
const THEMES := ["tide", "grove", "mesa"]
const WIDTHS := [4.6, 5.5, 6.4]
const MAX_PINS := 18
const MIN_PINS := 4
const STEPS := 24
const MAX_LENGTH := 2100000 # mm
const SCALE := 1000
const MIN_SPAN := 32
const LIP_DROP_MM := 4696
const RAMP_WEIGHTS := [1, 3, 6, 9, 12, 15]
const START := [[0, 12, 0], [0, 12, -56]]
const END := [0, 12, 56]

var pins: Array = [
	[28, 14, -120, 0], [132, 18, -120, 0], [184, 24, -64, 1],
	[184, 20, 96, 0], [96, 15, 136, 0], [20, 12, 104, 0],
]
var shifts := [0, 0, 0, 0, 0, 0, 0]
var theme := 0
var width := 1
## SD8 pairs a marker with each outgoing span. Bits 0..1 select the deck,
## 2..4 the obstacle, 5..7 the prop, 8..10 the cycle, 11..12 phase, 13..14 placement.
var extras := PackedInt32Array()
var terrain := 0
var timeline := 0
var _runs := []
var error := ""
var _dense: Array = []
var _lengths := PackedInt64Array()
var _spans: Array = []
var _length := 0


static func _check(bytes: PackedByteArray) -> int:
	var check := 61
	for b in bytes:
		check = (check * 31 + b) & 255
	return check


static func custom(id: String) -> bool:
	return id.begins_with("SD6") or id.begins_with("SD8")


func marker(i: int) -> int:
	return extras[i] if i >= 0 and i < extras.size() else 0


func set_marker(i: int, value: int) -> void:
	extras.resize(pins.size())
	extras[i] = value


func _extended() -> bool:
	if terrain or timeline:
		return true
	for i in pins.size():
		if marker(i):
			return true
	return false


func code() -> String:
	var extended := _extended()
	var raw := PackedByteArray([theme + 3 * width])
	for bias in shifts:
		raw.append(bias + 4)
	if extended:
		raw.append(terrain)
		raw.append(timeline & 255)
		raw.append(timeline >> 8)
	for i in pins.size():
		var pin: Array = pins[i]
		raw.append(int(pin[0]) / 4 + 64)
		raw.append(int(pin[2]) / 4 + 64)
		raw.append(pin[1] + 64 * pin[3])
		if extended:
			raw.append(marker(i) & 255)
			raw.append(marker(i) >> 8)
	raw.append(_check(raw))
	return ("SD8" if extended else "SD6") + raw.hex_encode()


func read(id: String) -> bool:
	var extended := id.begins_with("SD8")
	var base := 27 if extended else 21
	var stride := 10 if extended else 6
	if (
		id.length() < base + stride * MIN_PINS or id.length() > base + stride * MAX_PINS
		or (id.length() - base) % stride != 0 or not custom(id)
	):
		return false
	var text := id.substr(3)
	if text != text.to_lower() or text[0] in ["+", "-"] or not text.is_valid_hex_number():
		return false
	var bytes := text.hex_decode()
	if bytes.size() * 2 != text.length() or bytes[0] >= 9 or _check(bytes.slice(0, -1)) != bytes[-1]:
		return false
	var ground := 0
	var forecast := 0
	var details := PackedInt32Array()
	var has_edits := false
	if extended:
		ground = bytes[8]
		forecast = bytes[9] | (bytes[10] << 8)
		if ground > 3 or (forecast and forecast < 0x8000):
			return false
		for i in 5:
			if ((forecast >> (3 * i)) & 7) > 4:
				return false
		has_edits = ground > 0 or forecast > 0
	var controls := []
	for i in range((base - 5) / 2, bytes.size() - 1, stride / 2):
		var x := (int(bytes[i]) - 64) * 4
		var z := (int(bytes[i + 1]) - 64) * 4
		var y := bytes[i + 2] & 63
		var jump := bytes[i + 2] >> 6
		if absi(x) > 220 or absi(z) > 220 or y < 6 or y > 48 or jump > 2:
			return false
		if extended:
			var item := bytes[i + 3]
			var clock := bytes[i + 4]
			var hazard := (item >> 2) & 7
			if hazard == 7 or clock >= 96 or (hazard == 0 and clock != 0):
				return false
			has_edits = has_edits or item != 0
			details.append(item | (clock << 8))
		controls.append([x, y, z, jump])
	if extended and not has_edits:
		return false # Never mint an SD8 alias for an existing SD6 road.
	var timing := []
	for i in range(1, 8):
		if bytes[i] > 8:
			return false
		timing.append(int(bytes[i]) - 4)
	theme = int(bytes[0]) % 3
	width = int(bytes[0]) / 3
	pins = controls
	shifts = timing
	extras = details
	terrain = ground
	timeline = forecast
	return true


# Catmull-Rom using millimetres. Both start straights are fixed so the
# tenth grid slot is safe in either direction. Lock the tangents at the seam.
static func _spline(a: int, b: int, c: int, d: int, step: int) -> int:
	var u := STEPS
	var term := (2 * b * u * u * u + (-a + c) * step * u * u
		+ (2 * a - 5 * b + 4 * c - d) * step * step * u
		+ (-a + 3 * b - 3 * c + d) * step * step * step)
	return term * SCALE / (2 * u * u * u)


func _sample() -> void:
	_dense.clear()
	_runs.clear()
	_spans.clear()
	_lengths.clear()
	_length = 0
	var nodes := START + pins + [END, START[0]]
	for i in range(1, nodes.size()):
		var a: Array = nodes[i - 2] if i >= 2 else END
		var b: Array = nodes[i - 1]
		var c: Array = nodes[i]
		var d: Array = nodes[i + 1] if i + 1 < nodes.size() else START[1]
		if i == 1:
			d = [0, 12, -112]
		if i == nodes.size() - 1:
			a = [0, 12, 112]
		if i == 2:
			a = [c[0], c[1], c[2] + 112]
		if i == nodes.size() - 2:
			d = [b[0], b[1], b[2] - 112]
		if (b[0] - c[0]) ** 2 + (b[2] - c[2]) ** 2 < MIN_SPAN * MIN_SPAN:
			error = "Move neighboring handles at least 32 m apart."
			return
		var start := _length
		for step in range(0 if i == 1 else 1, STEPS + 1):
			var point := []
			for k in 3:
				point.append(_spline(a[k], b[k], c[k], d[k], step))
			if _dense:
				var dx: int = point[0] - _dense[-1][0]
				var dz: int = point[2] - _dense[-1][2]
				var span := roundi(sqrt(dx * dx + dz * dz))
				if span < 100 or absi(point[1] - _dense[-1][1]) * 2 > span:
					error = "Ease the tight bend or reduce the height change."
					return
				_length += span
			_dense.append(point)
			_lengths.append(_length)
		if i >= 3 and i < 3 + pins.size():
			_runs.append([start, _length])
		if b.size() > 3 and b[3]:
			_spans.append([start, _length, b[3]])
	if _length < 350000 or _length > MAX_LENGTH:
		error = "Make the loop between 350 and 2,100 m long."


func _at(distance: int) -> Array:
	var j := maxi(1, _lengths.bsearch(distance))
	var ratio := distance - _lengths[j - 1]
	var size := _lengths[j] - _lengths[j - 1]
	var point := []
	for k in 3:
		var a: int = _dense[j - 1][k]
		var b: int = _dense[j][k]
		var mm: int = a + (b - a) * ratio / size
		point.append(mm * 0.001)
	return point


# The HUD and takeoff assist assume about one second of flight. Like a
# catalog jump, the lip must clear the far bank even on an uphill road.
# Ease in over two steps, then keep a steady grade. Reject steep candidates
# before changing any samples so another placement can use the same road.
static func _raise_ramp(points: Array, lip: int, bank: int) -> bool:
	var start := lip - RAMP_WEIGHTS.size()
	var base := roundi(points[start][1] * SCALE)
	var landing := roundi(points[bank][1] * SCALE)
	var rise := landing + LIP_DROP_MM - base
	if rise <= 0 or absi(roundi(points[lip][1] * SCALE) - landing) > 2000:
		return false
	var heights := PackedInt32Array([base])
	for j in RAMP_WEIGHTS.size():
		var a: Array = points[start + j]
		var b: Array = points[start + j + 1]
		var dx := roundi((b[0] - a[0]) * SCALE)
		var dz := roundi((b[2] - a[2]) * SCALE)
		var y: int = base + (rise * RAMP_WEIGHTS[j] + 7) / 15
		var dy := y - heights[-1]
		if 4 * dy * dy > dx * dx + dz * dz:
			return false
		heights.append(y)
	for j in range(1, heights.size()):
		points[start + j][1] = heights[j] * 0.001
	for j in range(lip + 1, bank):
		points[j][1] = points[bank][1]
	return true


# Both asphalt edges must advance along each endpoint tangent. If the
# inside edge doubles back, the triangles overlap even when the centerline
# clears every other bend. Match server/blueprint.go in integer mm.
static func _edges_advance(prev: Array, a: Array, b: Array, after: Array, width_mm: int) -> bool:
	var dx := roundi((b[0] - a[0]) * SCALE)
	var dz := roundi((b[2] - a[2]) * SCALE)
	var ax := roundi((b[0] - prev[0]) * SCALE)
	var az := roundi((b[2] - prev[2]) * SCALE)
	var bx := roundi((after[0] - a[0]) * SCALE)
	var bz := roundi((after[2] - a[2]) * SCALE)
	var offset := (width_mm + 10) * absi(ax * bz - az * bx)
	return (dx * ax + dz * az) * roundi(sqrt(bx * bx + bz * bz)) > offset \
		and (dx * bx + dz * bz) * roundi(sqrt(ax * ax + az * az)) > offset


func _build(reverse: bool) -> Dictionary:
	var count := (_length + 10000) / 20000 * 8
	var points := []
	var lengths := PackedInt64Array()
	var gates := [0]
	for i in 7:
		var offset: int = shifts[6 - i] * -1 if reverse else shifts[i]
		gates.append(_length * (i + 1) / 8 + offset * 2000)
	gates.append(_length)
	var section := count / 8
	for gate in 8:
		for step in section:
			var distance: int = gates[gate] + (gates[gate + 1] - gates[gate]) * step / section
			lengths.append(distance)
			points.append(_at(_length - distance if reverse else distance))
	# Permit deliberate crossings only on a level stretch or beneath a
	# bridge. The layout checks every nearby pair, not just the center.
	var layout := Layout.new(_runs, extras, _length, reverse)
	var cells := {}
	var width_mm := roundi(WIDTHS[width] * SCALE)
	for i in count:
		if not _edges_advance(points[i - 1], points[i], points[(i + 1) % count], points[(i + 2) % count], width_mm):
			error = "Widen the bend or reduce road width to stop the inside edge folding."
			return {}
		var p := Vector2(points[i][0], points[i][2])
		if p.distance_squared_to(Vector2(points[i - 1][0], points[i - 1][2])) < 1.0:
			error = "Open up the bend at the folded road."
			return {}
		var key := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
		for x in range(key.x - 1, key.x + 2):
			for y in range(key.y - 1, key.y + 2):
				for j: int in cells.get(Vector2i(x, y), []):
					if (mini(i - j, count - (i - j)) >= 10 and p.distance_squared_to(Vector2(points[j][0], points[j][2])) < 225.0
						and not layout.crossing(j, i, lengths, points[j], points[i])):
						error = Layout.SEPARATE
						return {}
		if not cells.has(key):
			cells[key] = []
		cells[key].append(i)
	var starts := []
	var lips := []
	var banks := []
	for span in _spans:
		var first: int = _length - span[1] if reverse else span[0]
		var last: int = _length - span[0] if reverse else span[1]
		var gap := 4 if span[2] == 1 else 6
		var middle := lengths.bsearch((first + last) / 2) - gap / 2
		var best := -1
		for distance in 22:
			for signum in [1, -1]:
				var lip: int = middle + distance * signum
				if lip < 15 or lip + gap + 13 >= count or lengths[lip] < first + 29000 or lengths[lip + gap] > last - 23000:
					continue
				if lip % section < 10 or lip % section + gap + 6 >= section:
					continue
				if not _raise_ramp(points, lip, lip + gap):
					continue
				best = lip
				break
			if best > 0:
				break
		if best == -1:
			error = "Put jumps on long, level sections between rings."
			return {}
		starts.append(best - RAMP_WEIGHTS.size())
		lips.append(best)
		banks.append(best + gap)
	if reverse:
		starts.reverse()
		lips.reverse()
		banks.reverse()
	var track := {
		"id": code(), "name": "Workshop " + code().sha256_text().left(5).to_upper(),
		"theme": THEMES[theme], "half_width": WIDTHS[width], "reverse": reverse,
		"points": points, "ramp_starts": starts, "ramps": lips, "landings": banks,
	}
	if _extended():
		track.terrain = terrain
		track.timeline = timeline
		layout.place(track, lengths)
		if layout.error:
			error = layout.error
			return {}
	return track


func build() -> Array:
	error = ""
	_sample()
	if error:
		return []
	var forward := _build(false)
	if error:
		return []
	var reverse := _build(true)
	return [] if error else [forward, reverse]
