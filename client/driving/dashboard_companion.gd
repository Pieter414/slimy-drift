extends Node2D
## The co-driver the cockpit lens cannot see on the roof. Cache its little
## silhouette and hands. Steering, braking and bumps only move the pieces.
const Spec := preload("res://client/vehicles/car_spec.gd")
const INK := Color("241a44")
const CHEEK := Color("ff8799")
var _head := Head.new()
var _face := Face.new()
var _hands: Array[Palm] = [Palm.new(), Palm.new()]
var _model := ""
var _age := 0.
var _spring := Vector2.ZERO
var _velocity := Vector2.ZERO
var _panic := 0.
var _brace := 0.


class Head extends Node2D:
	var jelly: Color
	var base: Color

	func _draw() -> void:
		var low := Color(base, .98)
		draw_circle(Vector2.ZERO, 33., INK, true, -1., true)
		draw_circle(Vector2.ZERO, 31., low, true, -1., true)
		draw_circle(Vector2(0., -4.), 27., jelly, true, -1., true)
		draw_arc(Vector2.ZERO, 22., -2.56, -1.86, 9, Color("ffffffb8"), 5., true)
		draw_circle(Vector2(3., -23.), 2.75, Color.WHITE, true, -1., true)
		draw_circle(Vector2(1., -39.), 5., INK, true, -1., true)
		draw_circle(Vector2(1., -39.), 3.5, jelly, true, -1., true)


class Face extends Node2D:
	enum {GRIN, BRACE, YELP}
	var mood := GRIN

	func _draw() -> void:
		for side in [-1., 1.]:
			var eye := Vector2(side * 12., 0.)
			if mood == BRACE:
				var tip := eye + Vector2(-side * 3., 0.)
				for sign_y in [-1., 1.]:
					draw_line(eye + Vector2(side * 6., sign_y * 5.), tip, INK, 3., true)
			else:
				draw_circle(eye, 7. if mood == YELP else 5.5, INK, true, -1., true)
				draw_circle(eye - Vector2(1., 2.), 2., Color.WHITE, true, -1., true)
			draw_line(Vector2(side * 15., 8.), Vector2(side * 22., 8.), CHEEK, 4., true)
		if mood == BRACE:
			draw_arc(Vector2(0., 16.), 5., PI, TAU, 9, INK, 2.5, true)
		elif mood == YELP:
			draw_circle(Vector2(0., 12.), 6., INK, true, -1., true)
			draw_circle(Vector2(1., 15.), 2.7, CHEEK, true, -1., true)
		else:
			draw_arc(Vector2(0., 4.), 6., 0., PI, 9, INK, 2.5, true)


class Palm extends Node2D:
	var jelly: Color
	var base: Color

	func _draw() -> void:
		draw_circle(Vector2.ZERO, 11., INK, true, -1., true)
		draw_circle(Vector2.ZERO, 9., base, true, -1., true)
		draw_circle(Vector2.UP * 2., 7., jelly, true, -1., true)
		draw_circle(Vector2(-3., -5.), 2., Color.WHITE, true, -1., true)


func _ready() -> void:
	add_child(_head)
	_head.add_child(_face)
	for palm in _hands:
		add_child(palm)


func hit(power: float, side: float) -> void:
	_velocity = Vector2(-side * 155., -188.) * power
	_panic = maxf(_panic, power)


func update(spec: Spec, state: Dictionary, speed: float, delta: float, snap: bool) -> void:
	var dt := clampf(delta, 0., .06)
	if _model != spec.id:
		_model = spec.id
		_head.jelly = spec.jelly
		_head.base = spec.jelly_base
		_head.queue_redraw()
		for palm in _hands:
			palm.base = spec.jelly_base
			palm.jelly = spec.jelly
			palm.queue_redraw()
	if snap:
		_spring = Vector2.ZERO
		_velocity = Vector2.ZERO
		_panic = 0.
		_brace = 0.
	_age += dt
	_panic = maxf(_panic - dt * 1.4, 0.)
	var steer := float(state.get("steer", 0.)) * smoothstep(1., 13., speed)
	var air := float(state.get("air", 0.) > 0.)
	var brake := smoothstep(2., 10., speed) if state.get("braking", false) else 0.
	_brace = move_toward(_brace, brake, dt * 5.1)
	var target := Vector2(-steer * 14., _brace * 10. - air * 16. + 1.3 * sin(_age * 5.1))
	_velocity += ((target - _spring) * 109. - _velocity * 9.8) * dt
	_spring = (_spring + _velocity * dt).limit_length(27.)
	_head.position = Vector2(0., -22.) + _spring
	_head.rotation = _spring.x * .019
	_head.scale = Vector2(1.14 + .12 * _brace, 1. + .13 * air - .12 * _brace)
	_face.position = Vector2(steer * 3., 2.)
	var mood := Face.YELP if _panic > .21 or air else Face.BRACE if _brace > .55 else Face.GRIN
	if _face.mood != mood:
		_face.mood = mood
		_face.queue_redraw()
	for i in 2:
		var side := -1. if i == 0 else 1.
		var wave := air * (26. + 8. * sin(_age * 13. + i * PI))
		_hands[i].position = Vector2(
			side * (31. + 7. * _brace + air * 8.) + _spring.x * .49, -8. + _brace * 10. - wave)
		_hands[i].scale = Vector2(1. + _brace * .29, 1. - _brace * .14)
