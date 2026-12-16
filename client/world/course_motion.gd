extends RefCounted
## Baked meshes only carry a small motion descriptor, never a live tween.
## Reconstruct positions directly from race ticks, including on replay seeks.

enum { BOB, SWAY, SPIN, SHUTTLE, BURST, PULSE, LOOP, VENT, PENDULUM, BELT }
const TAG := &"course_motion"
var _moves: Array[Dictionary] = []


static func mark(node: Node3D, kind: int, period: int, axis: Vector3, phase := 0.) -> void:
	node.set_meta(TAG, [kind, period, axis, phase])


func _init(view: Node3D) -> void:
	for child in view.get_children():
		if child is Node3D and child.has_meta(TAG):
			var spec: Array = child.get_meta(TAG)
			_moves.append({"node": child, "base": child.transform, "kind": spec[0],
				"period": spec[1], "axis": spec[2], "phase": spec[3]})


func tick(elapsed: int) -> void:
	for move in _moves:
		var period := int(move.period)
		var t := fposmod(float(posmod(elapsed, period)) / period + float(move.phase), 1.)
		var axis: Vector3 = move.axis
		var pose: Transform3D = move.base
		var wave := sin(t * TAU)
		match int(move.kind):
			BOB:
				pose.origin += axis * wave
			SWAY:
				pose.origin += axis * wave + Vector3.UP * (.65 * cos(t * TAU * 2.))
				pose.basis = pose.basis.rotated(Vector3.FORWARD, .1 * wave)
			SPIN:
				pose.basis = pose.basis.rotated(axis, TAU * t)
			PENDULUM:
				pose.basis = pose.basis.rotated(axis.normalized(), wave * axis.length())
			SHUTTLE:
				pose.origin += axis * wave + Vector3.UP * (4. * wave * wave)
				pose.basis = pose.basis.rotated(Vector3.BACK, .32 * wave)
			PULSE:
				pose.basis = pose.basis.scaled_local(Vector3.ONE + wave * axis)
			BURST:
				var fade := 1. - smoothstep(.38, .77, t)
				pose.origin += axis * (t - t*t)
				pose.basis = pose.basis.scaled(Vector3.ONE * maxf(.001, fade * sqrt(t * 3.)))
			BELT:
				pose.origin += axis * (t - .5)
			LOOP:
				pose.origin += axis * (2. * t - 1.)
				var end := smoothstep(0., .09, minf(t, 1. - t))
				pose.basis = pose.basis.scaled(Vector3.ONE * maxf(.001, end))
			VENT:
				pose.origin += axis * t + Vector3.RIGHT * (2.4 * wave)
				pose.basis = pose.basis.scaled(Vector3.ONE * maxf(.001, sin(t * PI)))
		move.node.transform = pose
