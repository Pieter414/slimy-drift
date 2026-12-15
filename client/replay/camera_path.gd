extends RefCounted
## Session-only camera poses. Nothing in an imported recording chooses
## paths, writes files or supplies shader parameters.
const LIMIT := 24
var keys: Array[Dictionary] = []


func put(ms: int, pose: Transform3D, fov: float) -> bool:
	if ms < 0 or not pose.is_finite() or not is_finite(fov):
		return false
	var key := {"ms": ms, "pose": pose.orthonormalized(), "fov": clampf(fov, 22., 104.)}
	var index := 0
	while index < keys.size() and keys[index].ms < ms:
		index += 1
	if index < keys.size() and keys[index].ms == ms:
		keys[index] = key
	elif keys.size() < LIMIT:
		keys.insert(index, key)
	else:
		return false
	return true


func remove(ms: int) -> bool:
	for i in keys.size():
		if keys[i].ms == ms:
			keys.remove_at(i)
			return true
	return false


func nearby(ms: int, direction: int) -> Dictionary:
	if keys.is_empty():
		return {}
	if direction > 0:
		for key in keys:
			if key.ms > ms:
				return key
		return keys.front()
	for i in range(keys.size() - 1, -1, -1):
		if keys[i].ms < ms:
			return keys[i]
	return keys.back()


func sample(ms: float) -> Dictionary:
	if keys.is_empty():
		return {}
	if ms <= keys[0].ms:
		return keys[0]
	for i in range(1, keys.size()):
		var b := keys[i]
		if ms <= b.ms:
			var a := keys[i - 1]
			# Smooth starts and stops stay within each chosen segment. A
			# shortest-arc quaternion avoids spinning through the yaw seam.
			var t := smoothstep(a.ms, b.ms, ms)
			var start: Quaternion = a.pose.basis.get_rotation_quaternion()
			var end: Quaternion = b.pose.basis.get_rotation_quaternion()
			var origin: Vector3 = a.pose.origin.lerp(b.pose.origin, t)
			return {"ms": ms, "pose": Transform3D(Basis(start.slerp(end, t)), origin),
				"fov": lerpf(a.fov, b.fov, t)}
	return keys.back()
