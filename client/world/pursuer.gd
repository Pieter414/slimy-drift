extends Node3D
## The boss front is an authoritative distance, in laps. These toys only
## animate around it. Their noses line up with the point that costs a life.
const Geometry := preload("res://client/world/geometry.gd")
const Road := preload("res://client/driving/road_events.gd")
const INK := Color("2b1e4a")
const CREAM := Color("fff8d9")
const SKY := Color("51ddff")
const GOLD := Color("ffbe36")
const ROSE := Color("fd4068")
const MINT := Color("39e8a7")
var _body: MeshInstance3D
var _jaw: MeshInstance3D
var _legs: Array[Node3D] = []
var _cars: Array[Node3D] = []
var _puffs: Array[Node3D] = []
var _kind := ""
var _track: Dictionary


func build(kind: String, track: Dictionary) -> void:
	_kind = kind
	_track = track
	hide()
	match kind:
		"dino":
			_dinosaur()
		"train":
			_locomotive()
		_:
			_slime()
	# A giant passing through the chase camera would cover the road.
	# Distance dither only hides geometry near the individual viewport.
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var mat: StandardMaterial3D = part.mesh.surface_get_material(0)
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER
		mat.distance_fade_min_distance = 2.
		mat.distance_fade_max_distance = 6.5
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _eyes(g: Geometry, center: Vector3, separation: float, size: float) -> void:
	for side in [-1., 1.]:
		var eye: Vector3 = center + Vector3.RIGHT * side * separation
		g.oval(eye, Vector3(.62, .72, .37) * size, CREAM, 10, 7)
		g.oval(eye + Vector3(-side * .087, -.036, -.277) * size, Vector3(.341, .467, .159) * size, INK)
		g.oval(eye + Vector3(-side * .16, .109, -.421) * size, Vector3.ONE * (.088 * size), CREAM)
		g.beam(eye + Vector3(-side * .633, .221, -.326) * size,
			eye + Vector3(side * .646, .692, -.326) * size, .31 * size, .261 * size, INK)


func _slime() -> void:
	var g := Geometry.new()
	var face := Color("9250f3")
	g.oval(Vector3(0., 3.23, 0.), Vector3(4.83, 4.26, 3.96), face, 14, 9)
	for i in 11:
		var arm := Basis(Vector3.UP, TAU * i / 11)
		g.oval(arm * Vector3(0., .738, 3.502), Vector3(1.67, 1.02, 1.43), face, 8, 4, arm)
	g.oval(Vector3(-1.141, 6.884, .127), Vector3(1.091, 1.758, .956), face, 8, 6, Basis(Vector3.BACK, .39))
	g.oval(Vector3(1.682, 7.698, -.35), Vector3.ONE * .72, Color("cf90ff"))
	g.oval(Vector3(2.55, 8.62, -.811), Vector3.ONE * .269, Color("c1a7ff"))
	_eyes(g, Vector3(0., 4.34, -3.41), 1.244, 1.56)
	g.oval(Vector3(0., 2.64, -3.758), Vector3(1.781, 1.121, .421), INK, 12, 6)
	g.oval(Vector3(.111, 2.026, -3.924), Vector3(1.15, .454, .277), ROSE)
	for i in 5:
		var x := (i - 2) * .521
		g.column(Vector3(x, 2.903 - .131 * absf(x), -4.164), .672, .011, .286, CREAM, 5)
	for side in [-1., 1.]:
		g.oval(Vector3(side * 2.668, 3.18, -3.194), Vector3(.658, .331, .211), ROSE, 7, 4)
	_body = g.attach(self, "Slime")


func _dinosaur() -> void:
	var g := Geometry.new()
	g.oval(Vector3(0., 3.46, 1.811), Vector3(2.51, 2.763, 3.161), MINT, 11, 7)
	g.oval(Vector3(0., 3.41, .273), Vector3(2.013, 2.633, 1.874), GOLD, 10, 6)
	g.oval(Vector3(0., 5.371, -.57), Vector3(2.69, 2.086, 2.71), MINT, 11, 7)
	g.oval(Vector3(0., 4.742, -2.49), Vector3(2.537, 1.326, 1.831), MINT, 12, 7)
	for side in [-1., 1.]:
		g.oval(Vector3(1.018 * side, 5.001, -4.081), Vector3(.266, .264, .134), INK)
		g.beam(Vector3(1.73 * side, 3.582, .6), Vector3(2.349 * side, 3.339, -.691), .496, .564, MINT)
		g.oval(Vector3(2.349 * side, 3.304, -.741), Vector3(.444, .437, .344), MINT)
		for j in 2:
			g.column(Vector3(2.349 * side, 2.769, -.947 + j * .289), .5, .017, .178, CREAM, 6)
	_eyes(g, Vector3(0., 6.05, -2.439), 1.557, 1.354)
	for i in 6:
		var z := i * 1.018
		g.column(Vector3(0., 6.73 - i * .484, z), 1.474, .642, 0., ROSE, 5, Vector3.BACK * .72)
	g.tube(PackedVector3Array([Vector3(0., 3.781, 3.95), Vector3(0., 3.342, 5.816), Vector3(0., 4.245, 7.26)]), .708, MINT, 7)
	g.column(Vector3(0., 4.25, 7.26), 1.375, .775, 0., MINT, 7, Vector3.BACK * 1.21)
	for i in 8:
		var x := (i - 3.5) * .506
		g.column(Vector3(x, 3.279, -3.708 + x * x * .144), .912, 0., .262, CREAM, 5)
	_body = g.attach(self, "Stampede")
	g = Geometry.new()
	g.oval(Vector3(0., 0., -1.654), Vector3(2.378, .65, 2.187), MINT, 12, 5)
	g.oval(Vector3(0., .344, -1.793), Vector3(2.281, .45, 2.126), INK, 12, 5)
	g.oval(Vector3(0., .561, -2.167), Vector3(1.372, .375, 1.588), ROSE, 9, 5)
	for i in 7:
		var x := (i - 3) * .534
		g.column(Vector3(x, .258, -3.572 + x * x * .134), .88, .22, 0., CREAM, 5)
	_jaw = g.attach(_body, "Chomp")
	_jaw.position = Vector3(0., 2.625, -.303)
	for side in [-1., 1.]:
		g = Geometry.new()
		g.oval(Vector3(0., -1.197, .144), Vector3(.931, 1.792, 1.081), MINT)
		g.oval(Vector3(0., -2.671, -.384), Vector3(1.042, .645, 1.434), MINT)
		for j in 3:
			g.oval(Vector3((j - 1) * .487, -2.916, -1.53), Vector3(.237, .382, .639), CREAM, 5, 4)
		var leg := g.attach(_body, "Foot")
		leg.position = Vector3(2.071 * side, 3.213, 2.187)
		_legs.append(leg)


static func _wheels(g: Geometry) -> void:
	for side in [-1., 1.]:
		for z in [-1.847, 0., 1.847]:
			var tire := Vector3(1.841 * side, .83, z)
			g.oval(tire, Vector3(.48, .94, .931), INK, 12, 7)
			g.oval(tire + Vector3(.44 * side, 0., 0.), Vector3(.122, .61, .61), GOLD, 9, 5)
		g.beam(Vector3(2.364 * side, .831, -1.867), Vector3(2.364 * side, .831, 1.867), .21, .224, CREAM)


func _locomotive() -> void:
	var g := Geometry.new()
	_wheels(g)
	g.box(Vector3(0., 1.666, 0.), Vector3(4.765, .646, 6.813), INK)
	g.box(Vector3(0., 3.59, 1.678), Vector3(4.421, 3.938, 3.118), ROSE)
	g.box(Vector3(0., 5.741, 1.605), Vector3(4.921, .619, 3.641), INK)
	g.box(Vector3(0., 4.591, 1.664), Vector3(4.514, 1.471, 2.168), SKY)
	g.box(Vector3(0., 4.591, .099), Vector3(3.672, 1.484, .216), SKY)
	g.box(Vector3(0., 4.591, .019), Vector3(.315, 1.568, .315), ROSE)
	g.oval(Vector3(0., 2.981, -1.585), Vector3(2.228, 1.928, 2.568), ROSE, 12, 7)
	g.column(Vector3(0., 4.437, -1.994), 1.947, .619, .768, INK, 10)
	g.column(Vector3(0., 5.848, -1.994), .595, .783, 1.188, GOLD, 10)
	g.column(Vector3(0., 6.217, -1.994), .366, 1.19, 1.207, INK, 10)
	_eyes(g, Vector3(0., 3.275, -3.854), 1.058, 1.381)
	g.box(Vector3(0., 1.594, -3.807), Vector3(4.766, .519, 1.034), GOLD)
	for i in 11:
		g.beam(Vector3(.424 * (i - 5), 1.512, -3.794), Vector3(.469 * (i - 5), .174, -4.641), .441, .269, ROSE if i % 2 else CREAM)
	for side in [-1., 1.]:
		g.oval(Vector3(side * 1.874, 2.115, -3.623), Vector3.ONE * .421, CREAM)
	_body = g.attach(self, "Express")
	for tint in [SKY, GOLD]:
		g = Geometry.new()
		_wheels(g)
		g.box(Vector3(0., 1.666, 0.), Vector3(4.465, .656, 6.816), INK)
		g.box(Vector3(0., 2.799, 0.), Vector3(4.26, 1.825, 6.502), tint)
		g.box(Vector3(0., 4.422, 0.), Vector3(4.032, 1.521, 6.394), INK)
		g.box(Vector3(0., 5.4, 0.), Vector3(4.56, .524, 6.685), tint)
		for z in [-2., 0., 2.]:
			g.box(Vector3(0., 4.381, z), Vector3(4.119, 1.091, 1.674), SKY.lightened(.47))
		_cars.append(g.attach(self, "Carriage"))
	for i in 4:
		g = Geometry.new()
		g.oval(Vector3.ZERO, Vector3(1.482, 1.122, 1.613), CREAM)
		_puffs.append(g.attach(_body, "Steam"))


func _pose(progress: float) -> Transform3D:
	var pose := Road.path_pose(_track, progress)
	var nose := Road.path_pose(_track, progress + 3. / _track.distance)
	var tail := Road.path_pose(_track, progress - 3. / _track.distance)
	var forward := nose.origin - tail.origin
	if forward.length_squared() > .1 and absf(forward.normalized().y) < .97:
		pose.basis = Basis.looking_at(forward, Vector3.UP)
	return pose


func update(tick: int, owner: Dictionary) -> void:
	visible = tick > Road.GREEN and owner.get("job", 0) > 0
	if not visible:
		return
	var front := (float(owner.get("meter", Road.BOSS_ORIGIN)) - Road.BOSS_ORIGIN) / 100000.
	var center: float = front - 4. / _track.distance
	_body.transform = _pose(center)
	var wave := sin(tick * .159)
	match _kind:
		"dino":
			_body.position.y += maxf(.0, absf(wave) * .419 - .113)
			_legs[0].rotation.x = wave * .488
			_legs[1].rotation.x = -wave * .488
			_jaw.rotation.x = -.069 - .222 * absf(wave)
		"train":
			for i in _cars.size():
				_cars[i].transform = _pose(center - (i + 1) * 7.303 / _track.distance)
			for i in _puffs.size():
				var age := fposmod(tick / 88. + i * .25, 1.)
				_puffs[i].position = Vector3(.35 * sin(age * 8.), 6.416 + age * 7.3, -1.944 + age * age * 5.)
				_puffs[i].scale = Vector3.ONE * (.157 + sin(PI * age) * 1.426)
		_:
			var bounce := .5 + sin(tick * .085) * .5
			_body.position.y += bounce * 1.365
			_body.scale = Vector3(1.083 - bounce * .172, .831 + bounce * .313, 1.)
