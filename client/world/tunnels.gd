extends RefCounted
## The sound mix and both camera views use the same open/covered samples.

const G := preload("res://client/world/geometry.gd")
const Scene := preload("res://client/world/scenery.gd")
const Path := preload("res://client/world/circuit_path.gd")
const SECTORS := {
	"volcano": [1, 3, 4, 5, 7],
	"stomach": [0, 1, 2, 3, 4, 5, 6, 7],
	"bolivia": [3, 6],
	"kelok": [2, 4],
	"mudik": [1, 4],
	"puncak": [5],
}
const COLORS := {
	"stomach": ["ca355d", "ff7663", "ffdc83"],
	"volcano": ["441a3c", "92223f", "ff7e16"],
	"bolivia": ["625336", "a78b51", "ffe6a4"],
	"kelok": ["304645", "dc993f", "fff4a9"],
	"mudik": ["506080", "2a77b4", "c5feff"],
	"puncak": ["3b6051", "75b847", "d1ffd8"],
}


static func prepare(track: Dictionary) -> PackedByteArray:
	var result := PackedByteArray()
	var custom := track.has("tunnel_spans")
	if not custom and not SECTORS.has(track.id):
		return result
	var n: int = track.points.size()
	result.resize(n)
	if custom:
		for span: Array in track.tunnel_spans:
			for i in range(int(span[0]), int(span[1])):
				result[posmod(i, n)] = 1
	else:
		for i in n:
			var sample := n - i - 1 if track.reverse else i
			if floori(float(sample) * Path.GATES / n) in SECTORS[track.id]:
				result[i] = 1
	# Open the canopy for takeoffs, moving obstacles, junctions and gates.
	for i in Path.GATES:
		_open(result, roundi(float(i * n) / Path.GATES) - 5, 10)
	for j in track.ramps.size():
		# Opposing grids share the same canopy above their paired banks.
		var start := int(track.ramp_starts[j]) - (7 if track.get("two_way", false) else 5)
		_open(result, start, int(track.landings[j]) + 13 - start)
	for spec: Dictionary in track.get("hazards", []):
		_open(result, int(spec.index) - 7, 14)
	for pair: Array in track.get("crossings", []):
		for k: int in 2:
			_open(result, int(pair[k]) - 10, 20)
	for cut: Dictionary in track.get("shortcuts", []):
		_open(result, int(cut.from) - 6, int(cut.to) - int(cut.from) + 12)
	# Reserve the grid approach for the last drone move in either direction.
	_open(result, n - 28, 56)
	var run := 0
	for i in n:
		if result[i]:
			run += 1
		else:
			if run < 8:
				_open(result, i - run, run)
			run = 0
	return result


static func _open(bits: PackedByteArray, first: int, length: int) -> void:
	for i in length:
		bits[posmod(first + i, bits.size())] = 0


static func build(scene: Scene) -> void:
	var path := scene.path
	if not path.tunnels.has(1):
		return
	var palette: Array = COLORS.get(path.id, ["32395d", "697496", "ffea92"])
	var shell := G.new()
	var ribs := G.new()
	var lights := G.new()
	var previous := PackedVector3Array()
	var inside := Color(palette[0])
	var shade := Color(palette[1])
	var glow := Color(palette[2])
	for i in path.count:
		if not path.tunnels[i]:
			continue
		var entry := not path.tunnels[i - 1]
		var exit := not path.tunnels[(i + 1) % path.count]
		if entry:
			previous = _arch(path, i)
			ribs.tube(previous, .61, shade)
			lights.tube(_arch(path, i, -.53), .14, glow)
		var arch := _arch(path, i + 1)
		for j in range(1, arch.size()):
			var tone := inside.lerp(shade, .14 + .12 * sin(float(i + j) * 1.73))
			shell.quad(previous[j - 1], previous[j], arch[j], arch[j - 1], tone)
			shell.quad(previous[j], previous[j - 1], arch[j - 1], arch[j], shade)
		if exit or i % 5 == 3:
			ribs.tube(arch, .57 if exit else .34, shade)
			if exit:
				lights.tube(_arch(path, i + 1, -.53), .14, glow)
		if i % 3 == 1:
			for j: int in [2, arch.size() - 3]:
				var inward := (path.at(i, 0., 4.) - previous[j]).normalized() * .28
				lights.beam(previous[j] + inward, arch[j] + inward, .43, .34, glow)
		previous = arch
	shell.attach(scene.root, "Tunnels", false)
	ribs.attach(scene.root, "Ribs", false)
	lights.attach(scene.root, "Strips", false, true)


static func _arch(path: Path, i: int, inset := 0.) -> PackedVector3Array:
	var organic := path.id == "stomach"
	var width := path.half_width + 4.6 + inset
	var contour := PackedVector3Array([path.at(i, -width, -1.8)])
	for j in 9:
		var angle := PI * float(j) / 8.
		var wrinkle := .51 * sin(i * .95 + j * .83) if organic else 0.
		contour.append(path.at(i, -(width + wrinkle) * cos(angle), 4.8 + (7.3 + inset + wrinkle) * sin(angle)))
	contour.append(path.at(i, width, -1.8))
	return contour
