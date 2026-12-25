extends Node3D
## Reconstruct moving hazards from the simulation clock. There is no tween
## state to reset on a rematch, network correction or replay seek.

const Models := preload("res://client/world/hazard_models.gd")
const Orbit := preload("res://client/world/orbit.gd")
const Airport := preload("res://client/world/airport.gd")
const G := preload("res://client/world/geometry.gd")
const Path := preload("res://client/world/circuit_path.gd")
const Road := preload("res://client/driving/road_features.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
const INK := Models.INK
const GOLD := Models.GOLD
const MINT := Color("#46ffca")
const RED := Color("#ff3954")
const WHITE := Color("#fff5e5")

var _items: Array[Dictionary] = []
var _active := false
var _normal: MeshInstance3D
var _light: MeshInstance3D
var _jet: MeshInstance3D
var _anchor: Transform3D


func build(track: Dictionary) -> void:
	name = "Hazards"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var path := Path.new(track)
	for spec: Dictionary in path.hazards:
		var i := int(spec.index)
		var axis := path.at(i + 1) - path.at(i)
		if spec.get("mirrored", false):
			axis = path.at(i - 1) - path.at(i)
		axis.y = 0.
		var frame := Node3D.new()
		frame.name = "%s%d" % [str(spec.kind).capitalize(), i]
		frame.transform = Transform3D(Basis.looking_at(axis.normalized(), Vector3.UP), path.at(i))
		add_child(frame)
		var item := {"spec": spec, "frame": frame}
		if spec.kind in ["bridge", "crumble"]:
			_deck(item, path, i)
		else:
			_crossing(item, path, i)
		_items.append(item)
	if not _items.is_empty() and path.id in ["orbit", "airport"]:
		# Attach to an active crossing so the whole installation hides
		# together when hazards are disabled, including in time trials.
		var frame: Node3D = _items[0].frame
		_anchor = frame.transform.affine_inverse()
		if track.id == "orbit":
			_normal = Orbit.indicators(path, false).attach(frame, "Down", false, true)
			_light = Orbit.indicators(path, true).attach(frame, "Float", false, true)
			_normal.transform = _anchor
			_light.transform = _anchor
		elif track.id == "airport":
			_jet = Airport.jet().attach(frame, "FinalApproach")
	SurfaceFinish.watch(self)
	tick(0, false)


func tick(elapsed: int, hazards_enabled: bool, low_gravity := false) -> void:
	if not hazards_enabled and not _active and elapsed > 0:
		return
	_active = hazards_enabled
	if _normal:
		# Match the 360-tick gravity cycle in both drive models. Flash
		# during the last second so drivers can anticipate the switch.
		# The permanent Low Gravity rule overrides the cycle, even in replays.
		var light := low_gravity or posmod(elapsed, 720) >= 360
		var lit := low_gravity or posmod(elapsed, 360) < 300 or posmod(elapsed, 16) < 10
		_normal.visible = _active and not light and lit
		_light.visible = _active and light and lit
	if _jet:
		var phase := float(posmod(elapsed, 1020)) / 1020.
		var p := Vector3(-44, 55., 560.).lerp(Vector3(-44., 160., -560.), phase)
		_jet.transform = _anchor * Transform3D(Basis(Vector3.UP, PI / 2.), p)
	for item in _items:
		var phase := Road.clock(item.spec, elapsed) if _active else 0.
		if item.has("leaves"):
			_open_deck(item, phase)
			continue
		item.frame.visible = _active
		if _active:
			_translate(item, phase)


func _crossing(item: Dictionary, path: Path, i: int) -> void:
	var id := path.id
	var width := path.half_width + Path.SHOULDER
	var frame: Node3D = item.frame
	var kind: String = item.spec.kind
	var truss := G.new()
	var lights := G.new()
	var height := 8.9 if id == "port" else 7.7
	var to_local_space := frame.transform.affine_inverse()
	# Paint the crossing on the actual grade and banking of the deck.
	for sign_z: int in [-1, 1]:
		var a := to_local_space * path.at(i, -width, .04)
		var b := to_local_space * path.at(i, width, .04)
		var c := to_local_space * path.at(i + sign_z, width, .04)
		var d := to_local_space * path.at(i + sign_z, -width, .04)
		var left := a.lerp(d, .42)
		var right := b.lerp(c, .42)
		truss.beam(left, right, .24, .055, INK)
		lights.beam(left + Vector3.UP * .04, right + Vector3.UP * .04, .11, .04, GOLD)
		for k in 15:
			var p := a.lerp(b, (k + .5) / 15.)
			var q := d.lerp(c, (k + .5) / 15.)
			lights.beam(p.lerp(q, .72), p.lerp(q, .84), .59, .026, WHITE)
	for side: int in [-1, 1]:
		# Crossbucks sit just before the moving path, outside the shoulder.
		var foot := Vector3((width + 1.05) * side, -.55, 3.5)
		truss.box(foot, Vector3(.19, 7.5, .19), INK)
		truss.beam(foot + Vector3.DOWN * 2.12, Vector3((width - .6) * side, -1.4, 0), .34, .36, INK)
		for sign_x: int in [-1, 1]:
			var mount := foot + Vector3.UP * 4.02
			var axis := Basis(Vector3.BACK, sign_x * PI / 4.)
			lights.box(mount, Vector3(.49, 3.2, .17), RED, axis)
			lights.box(mount, Vector3(.27, 2.75, .23), WHITE, axis)
		if kind == "rotor" or id == "port":
			truss.box(Vector3(side * (width + 2.), 2., 0), Vector3(.58, height * 1.5, .58), INK)
			truss.beam(Vector3(side * (width + 2.), -2., 0), Vector3(side * (width - 1.), -.8, 0), .53, .76, GOLD)
		else:
			var distance := 14. - width
			truss.box(Vector3(side * (width + distance * .5), -.52, 0), Vector3(distance, 1., 3.45), INK)
			truss.beam(Vector3(side * 13.85, -.52, 0), Vector3(side * (width - 1.), -4., 0), .62, .89, INK)
			truss.beam(Vector3(side * (width - 1.), -.52, 0), Vector3(side * (width - 1.), -4., 0), .62, .89, INK)
			for z: float in [-1.4, 1.4]:
				truss.box(Vector3(side * (width + distance * .5), .07, z), Vector3(distance, .2, .17), GOLD)
	if kind == "rotor" or id == "port":
		truss.box(Vector3.UP * height, Vector3(2. * width + 6., .51, .51), GOLD)
		var beam := Vector3.UP * height
		for j in range(-5, 6):
			lights.box(beam + Vector3.RIGHT * j * 1.5, Vector3(.64, .55, .54), INK)
	truss.attach(frame, "Supports", false)
	lights.attach(frame, "Crossbucks", false, true)
	var bodies: Array[MeshInstance3D] = []
	if kind == "rotor":
		var top := G.new()
		top.column(Vector3.UP * 6.05, .46, 4.86, 4.92, INK, 16)
		for j in 8:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, j * PI / 4.)
			top.beam(dir * .5 + Vector3.UP * 6.28, dir * 5.05 + Vector3.UP * 6.28,
				.74, .66, RED if j % 2 else GOLD)
		top.column(Vector3.UP * 6.5, 1.3, .87, .7, RED, 10)
		item.disc = top.attach(frame, "RotatingPlate")
		bodies.append(Models.spinner(id).attach(frame, "Spinner"))
	elif kind == "rock":
		bodies.append(Models.roller(id).attach(frame, "Roller"))
	else:
		for n in 3:
			var model := Models.carriage(id, kind == "train", n)
			bodies.append(model.attach(frame, "Carriage%d" % n))
	item.bodies = bodies


func _translate(item: Dictionary, phase: float) -> void:
	var kind: String = item.spec.kind
	var front := Road.center(kind, phase)
	if kind == "rotor":
		item.disc.rotation.y = phase * TAU
	for i: int in item.bodies.size():
		var body: MeshInstance3D = item.bodies[i]
		var x := front - 6. * i
		body.position.x = x
		body.visible = absf(x) < 14.
		if not body.visible:
			continue
		if kind == "rotor":
			body.rotation.y = phase * TAU * 4.
		else:
			# Enter and leave outside the playable shoulder. Never scale a
			# body while its collision disc can overlap a driver's position.
			var amount := 1. - smoothstep(10., 14., absf(x))
			body.scale = Vector3.ONE * maxf(.005, amount)
			if kind == "rock":
				body.position.y = 1.72 * amount
				body.rotation.z = -x / 1.72


func _deck(item: Dictionary, path: Path, i: int) -> void:
	var frame: Node3D = item.frame
	var approach := path.at(i).distance_to(path.at(i - 2))
	var length := path.at(i).distance_to(path.at(i + Road.GAP_SPAN))
	var width := path.half_width + Path.SHOULDER
	var timber: bool = item.spec.kind == "crumble"
	var kicker := G.new()
	kicker.box(Vector3(0, -.29, -approach * .5), Vector3(2 * width, .58, approach), INK)
	for k in 2:
		var tip := Vector3(0, .026, -approach * (.49 + k * .45))
		for side: int in [-1, 1]:
			kicker.beam(tip, tip + Vector3(side * 3.5, 0, 1.72), .82, .05, GOLD)
	for side: int in [-1, 1]:
		kicker.box(Vector3((width - .63) * side, .03, -approach * .5), Vector3(1.18, .06, approach), GOLD)
	item.kicker = kicker.attach(frame, "Kicker", false)
	item.kicker.position.z = approach
	item.approach = approach
	var count := 8 if timber else 2
	var leaves: Array[MeshInstance3D] = []
	var span := length / count
	for n in count:
		var leaf := G.new()
		var tint := Color("#b75742") if timber else Color("#25577c")
		if path.id == "antarctic":
			tint = Color("#70dfff")
		elif path.id in ["volcano", "bromo"]:
			tint = Color("#883049")
		elif path.id == "venice":
			tint = Color("#b16145")
		var mid := Vector3(0, -.32, -span * .5)
		leaf.box(mid, Vector3(2 * width, .64, span - .05), tint.darkened(.14 * (n % 2)))
		for side: int in [-1, 1]:
			var bolt := mid + Vector3(side * (width - .46), .34, 0)
			leaf.box(bolt, Vector3(.73, .07, span - .08), GOLD)
			leaf.column(bolt + Vector3.UP * .04, .053, .19, .19, INK, 6)
			if not timber:
				var stripe := Vector3(path.half_width * side, .02, -span * .5)
				leaf.box(stripe, Vector3(.2, .04, span), WHITE)
		var part := leaf.attach(frame, "Deck%d" % n)
		part.position.z = -n * span
		if not timber and n == 1:
			part.position.z = -length
			part.rotation.y = PI
		leaves.append(part)
	item.leaves = leaves
	var warnings := G.new()
	for side: int in [-1, 1]:
		var p := Vector3((width + .69) * side, 2.2, approach - 1.)
		warnings.box(p, Vector3(.34, 7.65, .41), INK)
		warnings.box(p + Vector3.UP * 2.3, Vector3(1.57, 3.63, .46), INK)
		for y: float in [1.37, 2.34, 3.31]:
			warnings.box(p + Vector3.UP * y, Vector3(.83, .62, .51), RED)
		var bank := Vector3(side * (width + .29), 1.25, -length)
		warnings.box(bank, Vector3(.39, 5., .36), MINT)
	item.warning = warnings.attach(frame, "Warning", false, true)


func _open_deck(item: Dictionary, phase: float) -> void:
	var raised := phase >= .28 and phase < .72
	item.warning.visible = phase >= .16 and phase < .72
	var height := 1. if raised else 0.
	item.kicker.rotation.x = atan2(height, item.approach)
	item.kicker.scale.z = Vector2(item.approach, height).length() / item.approach
	var opening := 0.
	if phase >= .35 and phase < .65:
		opening = minf(smoothstep(.35, .4, phase), smoothstep(.0, .05, .65 - phase))
	for n: int in item.leaves.size():
		var part: MeshInstance3D = item.leaves[n]
		if item.spec.kind == "crumble":
			part.position.y = -opening * (12. + (n * 5) % 7)
			part.rotation.z = opening * sin(n * 3.7) * .72
		else:
			part.rotation.x = -opening * PI * .46
