extends RefCounted
## Decorative damage only. UV.y tags from Coachwork.Joint let two swinging
## doors and two loose pieces stay in the original single-surface mesh.
## Debris flies independently in world space, even while the car spins or grows.

const Spec := preload("res://client/vehicles/car_spec.gd")
const FLIGHT_RADIUS := 28.


class Piece:
	enum State { INTACT, FLYING, LOST }
	var state := State.INTACT
	var center: Vector3
	var pivot: Vector3
	var basis: Basis
	var velocity: Vector3
	var spin: Vector3
	var ground: Plane
	var can_bounce: bool
	var time: float


	func launch(
		chassis: Transform3D, origin: Vector3, road: Plane, grounded: bool,
		linear: Vector3, angular: Vector3
	) -> void:
		if state != State.INTACT:
			return
		state = State.FLYING
		time = 0.
		pivot = origin
		center = chassis * pivot
		basis = chassis.basis
		velocity = linear
		spin = angular
		ground = road
		can_bounce = grounded


	func advance(dt: float, chassis: Transform3D) -> Transform3D:
		time += dt
		velocity.y -= 17.8 * dt
		center += velocity * dt
		# The only contact is a single bounce off the launch slope.
		# No collision queries or bodies belong in the race simulation.
		if can_bounce and not ground.is_point_over(center) and velocity.dot(ground.normal) < 0.:
			center = ground.project(center)
			velocity = velocity.bounce(ground.normal) * .45
			can_bounce = false
		if time >= 1.65 or center.distance_squared_to(chassis.origin) > FLIGHT_RADIUS * FLIGHT_RADIUS:
			state = State.LOST
			return Transform3D.IDENTITY
		basis = Basis(spin.normalized(), spin.length() * dt) * basis
		var fade := 1. - smoothstep(1.32, 1.65, time)
		var turn := basis.scaled(Vector3.ONE * fade)
		return chassis.affine_inverse() * Transform3D(turn, center - turn * pivot)


var hood := Piece.new()
var bumper := Piece.new()
var tyre := Piece.new()
var _wheel: MeshInstance3D
var angles := Vector2.ZERO
# Inward deflection of left, right, nose and tail. Independent from the
# simulation's tyre condition and the doors' spring-driven opening angles.
var crumple := Vector4.ZERO
var roof_drop := 0.
var density := 2:
	set(value):
		density = value
		if value == 0 and bumper.state == Piece.State.FLYING:
			bumper.state = Piece.State.LOST
		if value < 2 and hood.state == Piece.State.FLYING:
			hood.state = Piece.State.LOST
var _loose := Vector2.ZERO
var _swing := Vector2.ZERO
var _fork_time := 0.
var _spec: Spec
var _body: MeshInstance3D
var _paint: ShaderMaterial


func _init(spec: Spec, body: MeshInstance3D, paint: ShaderMaterial) -> void:
	_spec = spec
	_body = body
	_paint = paint
	_paint.set_shader_parameter("hinge", spec.hinge)
	_paint.set_shader_parameter("shell_size", Vector4(spec.track, -spec.nose, spec.tail, spec.roof_y))


func reset() -> void:
	hood.state = Piece.State.INTACT
	bumper.state = Piece.State.INTACT
	tyre.state = Piece.State.INTACT
	if _wheel:
		_wheel.hide()
	angles = Vector2.ZERO
	crumple = Vector4.ZERO
	roof_drop = 0.
	_paint.set_shader_parameter("crumple", crumple)
	_paint.set_shader_parameter("roof_drop", roof_drop)
	_loose = Vector2.ZERO
	_swing = Vector2.ZERO
	_fork_time = 0.
	_body.extra_cull_margin = 0.
	_paint.set_shader_parameter("panel_state", Vector4.ZERO)
	_paint.set_shader_parameter("fork_lift", 0.)


func lose_tyre(point: Vector3, rubber: Mesh, velocity: Vector3) -> void:
	if not density or tyre.state != Piece.State.INTACT:
		return
	# Use a single reusable piece. World-space motion remains independent of
	# the moving car and the mesh keeps its paint and spectator layer.
	if not _wheel:
		_wheel = MeshInstance3D.new()
		_wheel.name = "LooseWheel"
		_wheel.mesh = rubber
		_wheel.material_override = _paint
		_wheel.layers = _body.layers
		_wheel.top_level = true
		_body.add_child(_wheel)
	var pose := _body.global_transform
	var right := 1. if point.x > 0 else -1.
	var facing := pose.basis.orthonormalized()
	var road := Plane(facing.y, pose.origin + facing.y * _spec.radius)
	tyre.launch(pose, point, road, true,
		velocity * .77 + facing * Vector3(5.6 * right, 7.1, 1.6),
		facing * Vector3(12., 1.1, -4.1 * right))
	# The shared wheel mesh faces +X. Keep its rim outboard when the
	# left tyre detaches, just as on the axle before contact.
	if point.x < 0.:
		tyre.basis *= Basis(Vector3.UP, PI)
	_wheel.global_transform = Transform3D(tyre.basis, tyre.center)
	_wheel.reset_physics_interpolation()
	_wheel.show()


func drop_bumper() -> void:
	# Authoritative debris has its own track prop, including after a seek.
	if bumper.state == Piece.State.LOST:
		return
	bumper.state = Piece.State.LOST
	_paint.set_shader_parameter("panel_state", Vector4(angles.x, angles.y, hood.state, bumper.state))


func hit(
	strength: float, impulse: Vector3, pose: Transform3D, velocity: Vector3, grounded: bool
) -> void:
	if _spec.id == "fork" and impulse.z > .6:
		_fork_time = .58
	if strength < .35:
		return
	var force := smoothstep(.24, .88, strength)
	# The impact vector points away from the struck panel. Keep a deeper
	# crease after repeated contact on the same side, with a hard cap.
	var sides := Vector4(impulse.x, -impulse.x, impulse.z, -impulse.z).clampf(0., 1.)
	crumple = (crumple + sides * (force * .94)).clampf(0., 1.)
	roof_drop = minf(.249 * minf(1., _spec.roof_y), roof_drop + .17 * force * force)
	_paint.set_shader_parameter("crumple", crumple)
	_paint.set_shader_parameter("roof_drop", roof_drop)
	var side := -1. if impulse.x >= 0. else 1.
	var door := int(side > 0.)
	_loose[door] = 1.
	_swing[door] = 11. * strength
	if strength >= .78:
		_loose[1 - door] = 1.
		_swing[1 - door] = 6. * strength
	var facing := pose.basis.orthonormalized()
	var road := Plane(facing.y, pose.origin + facing.y * .11)
	var chassis := pose * _body.transform
	# Panels inherit the car's motion *before* the impact. The struck
	# side peels away first and the two pieces tumble in opposite directions.
	var carry := velocity - facing * impulse * (strength * 2.8)
	if strength >= .53:
		if density > 0:
			bumper.launch(
				chassis, _spec.bumper_center, road, grounded,
				carry + facing * Vector3(-side * 4.3, 5.3, 5.8),
				facing * Vector3(2.2, side * 8.2, -5.9)
			)
		else:
			bumper.state = Piece.State.LOST
	if strength >= .72:
		if density >= 2:
			hood.launch(
				chassis, _spec.hood_center, road, grounded,
				carry + facing * Vector3(side * 2.8, 8.6, 1.5),
				facing * Vector3(-9.6, -side * 3.1, 4.4)
			)
		else:
			hood.state = Piece.State.LOST


func animate(delta: float, pose: Transform3D, lateral: float, speed: float) -> void:
	if tyre.state == Piece.State.FLYING:
		# Use the car as the distance origin, with world axes for the
		# detached mesh. Otherwise tyres disappear far from world zero.
		var flight := tyre.advance(delta, Transform3D(Basis.IDENTITY, pose.origin))
		_wheel.visible = tyre.state == Piece.State.FLYING and density > 0
		if _wheel.visible:
			_wheel.global_transform = Transform3D(flight.basis, tyre.center)
	if _fork_time > 0.:
		_fork_time = maxf(0., _fork_time - delta)
		var lift := smoothstep(0., .39, _fork_time) * smoothstep(0., .1, .58 - _fork_time)
		_paint.set_shader_parameter("fork_lift", .825 * lift)
	if _loose == Vector2.ZERO:
		return
	var target := Vector2.ONE * (.31 + .21 * speed) + Vector2(1, -1) * (.67 * lateral)
	var steps := maxi(1, ceili(delta * 120.))
	var dt := delta / steps
	for step in steps:
		_swing += ((_loose * target - angles) * 30. - _swing * 3.2) * dt
		angles += _swing * dt
		for i in 2:
			if angles[i] < 0. or angles[i] > 1.46:
				angles[i] = clampf(angles[i], 0., 1.46)
				_swing[i] *= -.42
	if hood.state == Piece.State.FLYING or bumper.state == Piece.State.FLYING:
		var chassis := pose * _body.transform
		if hood.state == Piece.State.FLYING:
			_paint.set_shader_parameter("hood_pose", Projection(hood.advance(delta, chassis)))
		if bumper.state == Piece.State.FLYING:
			_paint.set_shader_parameter("bumper_pose", Projection(bumper.advance(delta, chassis)))
	var flying := hood.state == Piece.State.FLYING or bumper.state == Piece.State.FLYING
	var margin := FLIGHT_RADIUS + 2. if flying else 1.8
	if _body.extra_cull_margin != margin:
		_body.extra_cull_margin = margin
	_paint.set_shader_parameter("panel_state", Vector4(angles.x, angles.y, hood.state, bumper.state))
