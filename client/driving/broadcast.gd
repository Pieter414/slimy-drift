extends RefCounted
## Interest is inferred entirely from the visible race snapshots. Never
## influences steering or results. Manual cuts pin the chosen car.
const SAMPLE := 6
const SHOT := 3 * 60
const LONG_SHOT := 9 * 60
var enabled := true
var _previous := {}
var _last_sample := -9999
var _cut := -1
var _target := 0


func choose(frame: Dictionary, ids: Array[int], current: int) -> int:
	if not enabled or ids.size() < 2:
		return current
	var tick := int(frame.tick)
	if tick - _last_sample < SAMPLE:
		return current
	_last_sample = tick
	if _target != current or _cut < 0:
		_cut = tick
		_target = current
	var nominee := current
	var best := -1.
	for a in frame.cars:
		if not ids.has(a.id):
			continue
		var score := 1.0 / maxf(1., float(a.place))
		var last := int(_previous.get(a.id, a.place))
		_previous[a.id] = a.place
		if current == a.id and tick - _cut >= LONG_SHOT:
			continue
		if int(a.place) < last:
			score += 4.
		score += clampf(float(a.get("crash", 0)), 0., 1.) * 9.
		if a.get("air", 0.) > 0.15:
			score += 2.
		if a.get("fall", 0.) > 0.:
			score += 1.5
		var closest := 25.
		for b in frame.cars:
			if b.id == a.id or b.id not in ids:
				continue
			var separation := Vector3(a.x - b.x, a.y - b.y, a.z - b.z)
			closest = minf(closest, separation.length())
		score += 3. * (1. - closest / 25.)
		if score > best:
			best = score
			nominee = a.id
	if tick - _cut >= SHOT and nominee != current:
		_cut = tick
		_target = nominee
		return nominee
	return current
