extends RefCounted
## Expand markers into a bounded list of built-in objects. Keep millimetres,
## search order and acceptance limits identical to server/workshop_layout.go.
const DECK_BRIDGE := 2
const INTERSECTION := 3
const HAZARDS := ["", "train", "traffic", "rock", "rotor", "bridge", "crumble"]
const SEPARATE := "Separate overlapping roads. For a crossing, mark a level span or raise a bridge by 14 m."
const TITLE := "Give the crossing a wider angle and leave room around rings, jumps and the grid."

var error := ""
var _spans: Array[Dictionary] = []
var _pairs := {}


func _init(runs: Array, extras: PackedInt32Array, length: int, reverse: bool) -> void:
	for i in runs.size():
		var row: Array = runs[i]
		var item := extras[i] if i < extras.size() else 0
		var clock := item >> 8
		if reverse and clock >> 5:
			clock ^= 96 # Early becomes late on the return line.
		_spans.append({
			"start": length - row[1] if reverse else row[0],
			"end": length - row[0] if reverse else row[1],
			"deck": item & 3, "obstacle": (item >> 2) & 7, "prop": (item >> 5) & 7,
			"timing": clock, "pin": i,
		})
	if reverse:
		_spans.reverse()


func _owner(distance: int) -> int:
	for i in _spans.size():
		if distance >= _spans[i].start and distance < _spans[i].end:
			return i
	return -1


func crossing(a: int, b: int, lengths: PackedInt64Array, left: Array, right: Array) -> bool:
	var i := _owner(lengths[a])
	var j := _owner(lengths[b])
	if i < 0 or j < i + 2:
		return false
	var upper: int = _spans[i].deck
	var lower: int = _spans[j].deck
	var height := roundi((left[1] - right[1]) * 1000)
	if height < 0:
		height = -height
		upper = lower
	if height == 0:
		if upper != INTERSECTION and lower != INTERSECTION:
			return false
	elif height < 14000 or upper != DECK_BRIDGE:
		return false
	var key := Vector2i(i, j)
	var dx := roundi((left[0] - right[0]) * 1000)
	var dz := roundi((left[2] - right[2]) * 1000)
	var d := dx * dx + dz * dz
	if not _pairs.has(key):
		if _pairs.size() >= 4:
			return false
		_pairs[key] = {"a": a, "b": b, "best": d, "bounds": [a, a, b, b]}
		return true
	var pair: Dictionary = _pairs[key]
	if d < pair.best or (d == pair.best and a < pair.a):
		pair.a = a
		pair.b = b
		pair.best = d
	var p: Array = pair.bounds
	p[0] = mini(p[0], a)
	p[1] = maxi(p[1], a)
	p[2] = mini(p[2], b)
	p[3] = maxi(p[3], b)
	return true


static func _mark(used: PackedByteArray, first: int, last: int) -> void:
	for i in range(maxi(0, first), mini(used.size(), last + 1)):
		used[i] = 1


func _junctions(track: Dictionary, used: PackedByteArray, claimed: Array) -> bool:
	var n := used.size()
	var section := n / 8
	var points: Array = track.points
	for key: Vector2i in _pairs:
		var pair: Dictionary = _pairs[key]
		var a: int = pair.a
		var b: int = pair.b
		if pair.best > 3500 * 3500 or a < 20 or b >= n - 19:
			return false
		var ax := roundi((points[a + 1][0] - points[a - 1][0]) * 1000)
		var az := roundi((points[a + 1][2] - points[a - 1][2]) * 1000)
		var bx := roundi((points[b + 1][0] - points[b - 1][0]) * 1000)
		var bz := roundi((points[b + 1][2] - points[b - 1][2]) * 1000)
		if 3 * absi(ax * bz - az * bx) < 2 * roundi(sqrt(ax * ax + az * az)) * roundi(sqrt(bx * bx + bz * bz)):
			return false
		for k in 2:
			var center := a if k == 0 else b
			if (center - pair.bounds[2 * k] > 11 or pair.bounds[2 * k + 1] - center > 11
				or mini(center % section, section - center % section) < 4):
				return false
			for i in range(pair.bounds[2 * k], pair.bounds[2 * k + 1] + 1):
				if used[i]:
					return false
			claimed.append(key[k])
		track.crossings.append([a, b])
	for pair: Array in track.crossings:
		for center: int in pair:
			_mark(used, center - 13, center + 13)
	return true


func _obstacle(track: Dictionary, lengths: PackedInt64Array, used: PackedByteArray, span: Dictionary) -> bool:
	var n := used.size()
	var section := n / 8
	var timing: int = span.timing
	var period := 60 * (3 + (timing & 7))
	var prefer: int = [2, 1, 3][timing >> 5]
	var target := lengths.bsearch(span.start + (span.end - span.start) * prefer / 4)
	var kind: String = HAZARDS[span.obstacle]
	var deck := kind in ["bridge", "crumble"]
	var margin := 8 if deck else 5
	for shift in 15:
		for signum: int in [1, -1]:
			var j := target + signum * shift
			if (j < 20 or j >= n - 19 or used[j] or mini(j % section, section - j % section) < margin
				or lengths[j] < span.start + 8000 or lengths[j] > span.end - 12000):
				continue
			if deck:
				var a: Array = track.points[j]
				var b: Array = track.points[j + 4]
				var dx := roundi((b[0] - a[0]) * 1000)
				var dz := roundi((b[2] - a[2]) * 1000)
				if absi(roundi((b[1] - a[1]) * 1000)) > 700 or dx * dx + dz * dz > 11500 * 11500:
					continue
			_mark(used, j - 14, j + 14)
			track.hazards.append({"kind": kind, "index": j, "period": period, "phase": period * ((timing >> 3) & 3) / 4})
			return true
	return false


func place(track: Dictionary, lengths: PackedInt64Array) -> void:
	var used := PackedByteArray()
	var n := lengths.size()
	used.resize(n)
	_mark(used, 0, 19)
	_mark(used, n - 19, n - 1)
	for i in track.ramps.size():
		_mark(used, track.ramp_starts[i] - 7, track.landings[i] + 11)
	track.crossings = []
	track.hazards = []
	track.bridge_spans = []
	track.tunnel_spans = []
	track.landmarks = []
	var claimed := []
	if not _junctions(track, used, claimed):
		error = TITLE
		return
	for i in _spans.size():
		var span: Dictionary = _spans[i]
		var first := lengths.bsearch(span.start)
		var end := lengths.bsearch(span.end)
		if span.deck == INTERSECTION and i not in claimed:
			error = "Span %d needs a crossing. Move another road across it at the same height." % (span.pin + 1)
			return
		if span.deck == 1:
			track.tunnel_spans.append([first, end])
		elif span.deck == DECK_BRIDGE:
			track.bridge_spans.append([first, end])
		if span.prop:
			track.landmarks.append([first, end, span.prop])
		if span.obstacle and not _obstacle(track, lengths, used, span):
			error = "No safe obstacle slot on span %d. Try a longer, flatter span, clear of ramps and rings." % (span.pin + 1)
			return
