extends SceneTree
## Glide along each edge of every ascent and descent, sampling within
## and across road sections. A centerline projection used to jump here.
const Data := preload("res://client/game/catalog.gd")
const Surface := preload("res://client/driving/road_surface.gd")
const Drive := preload("res://client/driving/drive_model.gd")
var count := 0
var worst := 0.
var before := 0.
var worst_step := 0.


func _initialize() -> void:
	for track in Data.tracks.values() + Data.reversed.values():
		var sampler := Surface.new(track)
		var heights: PackedFloat32Array = track.heights
		var path: PackedVector2Array = track.path
		for i in path.size():
			var j := (i + 1) % path.size()
			if absf(heights[i] - heights[j]) < .1 or i in track.ramps:
				continue
			for offset: float in [-track.half_width, track.half_width, track.half_width + 2.4, -track.half_width - 2.4]:
				var a := path[i] + _right(path[j] - path[i - 1]) * offset
				var b := path[j] + _right(path[(j + 1) % path.size()] - path[i]) * offset
				var last := heights[i]
				for k in range(1, 11):
					var p := a.lerp(b, k * .1)
					var goal := lerpf(heights[i], heights[j], k * .1)
					var pose := sampler.sample(p, i - 1 if i else path.size() - 1)
					var old := Drive.nearest({"x": p.x, "z": p.y}, path, i)
					before = maxf(before, absf(goal - Drive._elevation(track, old)))
					worst = maxf(worst, absf(goal - pose.height))
					worst_step = maxf(worst_step, absf(pose.height - last - .1 * (heights[j] - heights[i])))
					last = pose.height
					count += 1
	print("Road edge %d samples, max old error %.4f m, max new error %.5f m, step error %.5f m" % [count, before, worst, worst_step])
	quit(0 if count > 100000 and before > .08 and worst < .001 and worst_step < .001 else 1)


func _right(tangent: Vector2) -> Vector2:
	return Vector2(-tangent.y, tangent.x).normalized()
