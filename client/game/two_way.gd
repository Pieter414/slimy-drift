extends RefCounted
## Shared gaps and opposing launch ramps for Wrong Way and Double Back.
## Keep this transformation identical to server/two_way.go. A custom track
## uses only its validated forward road, never a new network payload.

const Blueprint := preload("res://client/game/blueprint.gd")
const RUN := 6
const GAP := 4


static func pair(track: Dictionary) -> Array[Dictionary]:
	var forward := track.duplicate()
	var reverse := track.duplicate()
	forward.two_way = true
	reverse.two_way = true
	reverse.reverse = true
	forward.points = track.points.duplicate(true)
	reverse.points = []
	var count: int = track.points.size()
	var n: int = track.ramps.size()
	for side in [forward, reverse]:
		side.ramp_starts = []
		side.ramps = []
		side.landings = []
	for j in n:
		# Keep 29 m of flat grid behind the line in both directions.
		var lip := maxi(17, int(track.ramps[j]))
		var bank := lip + GAP
		var start := lip - RUN
		var end := bank + RUN
		var left := roundi(track.points[int(track.ramp_starts[j])][1] * 1000.)
		var right := roundi(track.points[end][1] * 1000.)
		var crest := (left + right) / 2 + Blueprint.LIP_DROP_MM
		for i in range(int(track.ramp_starts[j]), end + 1):
			var height := crest
			if i < lip:
				height = left + (crest - left) * maxi(0, i - start) / RUN
			elif i > bank:
				height = right + (crest - right) * (end - i) / RUN
			forward.points[i][1] = float(height) * .001
		forward.ramp_starts.append(start)
		forward.ramps.append(lip)
		forward.landings.append(bank)
		reverse.ramp_starts.push_front(count - end)
		reverse.ramps.push_front(count - bank)
		reverse.landings.push_front(count - lip)
	for i in count:
		reverse.points.append(forward.points[-i])
	if track.has("shortcuts"):
		reverse.shortcuts = []
		for cut: Dictionary in track.shortcuts:
			reverse.shortcuts.push_front({"from": count - int(cut.to), "to": count - int(cut.from)})
	if track.has("crossings"):
		reverse.crossings = []
		for crossing: Array in track.crossings:
			reverse.crossings.append([count - int(crossing[1]), count - int(crossing[0])])
	for name in ["tunnel_spans", "bridge_spans", "landmarks"]:
		if track.has(name):
			reverse[name] = []
			for marker: Array in track[name]:
				var flipped := marker.duplicate()
				flipped[0] = count - int(marker[1])
				flipped[1] = count - int(marker[0])
				reverse[name].push_front(flipped)
	if track.has("hazards"):
		# A one-way kicker cannot lift opposing traffic. Close the spans
		# and send cargo or falling rocks across those roads instead.
		forward.hazards = track.hazards.duplicate(true)
		reverse.hazards = []
		for h: Dictionary in forward.hazards:
			if h.kind == "bridge":
				h.kind = "traffic"
			elif h.kind == "crumble":
				h.kind = "rock"
			var mirrored := h.duplicate()
			mirrored.index = count - int(h.index)
			mirrored.mirrored = true
			reverse.hazards.push_front(mirrored)
	return [forward, reverse]
