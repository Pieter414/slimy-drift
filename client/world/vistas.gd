extends RefCounted
## Three two-second camera moves per circuit, framed at 65 degrees vertical.
## Each row is [camera from, camera to, target from, target to].
const FLIGHTS := {
	"swiss": [
		[Vector3(-247, 257, -224), Vector3(-181, 213, -171), Vector3(65, 36, 13), Vector3(85, 46, -12)],
		[Vector3(-7, 49, 53), Vector3(-4, 20, 7), Vector3(24, 19, -92), Vector3(14, 13, -92)],
		[Vector3(4, 32, 62), Vector3(0, 10, 35), Vector3(0, 8, -17), Vector3(0, 3, -9)],
	],
	"jakarta": [
		[Vector3(-291, 260, 177), Vector3(-218, 201, 109), Vector3(-38, 51, -66), Vector3(-56, 71, -30)],
		[Vector3(-9, 48, 53), Vector3(-6, 28, 20), Vector3(18, 26, -92), Vector3(20, 23, -67)],
		[Vector3(2, 25, 43), Vector3(0, 11, 33), Vector3(2, 8, -30), Vector3(0, 3, -9)],
	],
	"dragon": [
		[Vector3(267, 238, 248), Vector3(213, 193, 171), Vector3(31, 59, 16), Vector3(28, 73, 55)],
		[Vector3(7, 45, 29), Vector3(1, 18, -6), Vector3(-16, 24, -105), Vector3(-8, 14, -77)],
		[Vector3(-6, 26, 47), Vector3(0, 11, 34), Vector3(-5, 9, -29), Vector3(0, 3, -10)],
	],
	"kitchen": [
		[Vector3(276, 216, 199), Vector3(195, 184, 187), Vector3(4, 34, 7), Vector3(-16, 46, 16)],
		[Vector3(-5, 48, 53), Vector3(-11, 24, 9), Vector3(19, 16, -69), Vector3(21, 15, -97)],
		[Vector3(6, 29, 57), Vector3(0, 11, 34), Vector3(4, 10, -19), Vector3(0, 3, -9)],
	],
	"port": [
		[Vector3(-267, 239, 221), Vector3(-206, 210, 141), Vector3(34, 40, -31), Vector3(15, 49, -42)],
		[Vector3(8, 38, 42), Vector3(5, 13, -8), Vector3(-27, 17, -108), Vector3(-7, 9, -105)],
		[Vector3(-4, 25, 42), Vector3(0, 11, 34), Vector3(-3, 7, -18), Vector3(0, 3, -9)],
	],
	"junction": [
		[Vector3(313, 233, 242), Vector3(269, 192, 201), Vector3(132, 43, 5), Vector3(128, 60, -41)],
		[Vector3(104, 124, -74), Vector3(117, 90, -29), Vector3(152, 66, 15), Vector3(134, 65, 13)],
		[Vector3(0, 38, 48), Vector3(0, 11, 31), Vector3(-2, 11, -26), Vector3(0, 3, -9)],
	],
	"aurora": [
		[Vector3(-221, 218, 236), Vector3(-144, 183, 207), Vector3(14, 21, -18), Vector3(18, 26, -66)],
		[Vector3(-72, 36, -180), Vector3(-21, 14, -200), Vector3(6, 8, -260), Vector3(23, 7, -253)],
		[Vector3(-11, 36, 61), Vector3(0, 11, 35), Vector3(-2, 7, -19), Vector3(0, 3, -9)],
	],
	"caldera": [
		[Vector3(423, 265, 208), Vector3(354, 211, 134), Vector3(127, 48, 0), Vector3(102, 37, -2)],
		[Vector3(-31, 93, 127), Vector3(23, 72, 113), Vector3(106, 51, -14), Vector3(112, 54, -7)],
		[Vector3(14, 35, 70), Vector3(0, 10, 34), Vector3(0, 6, -11), Vector3(0, 2, -10)],
	],
	"tide": [
		[Vector3(-92, 196, 173), Vector3(-60, 145, 110), Vector3(156, 8, -43), Vector3(130, 0, -63)],
		[Vector3(-69, 27, -68), Vector3(-21, 13, -46), Vector3(-5, 11, -134), Vector3(-5, 8, -94)],
		[Vector3(-17, 30, 59), Vector3(1, 12, 34), Vector3(0, 6, -29), Vector3(0, 3, -7)],
	],
	"mesa": [
		[Vector3(48, 168, 167), Vector3(17, 128, 119), Vector3(-168, 10, -31), Vector3(-147, 21, -61)],
		[Vector3(-145, 64, -45), Vector3(-195, 38, -18), Vector3(-220, 17, 5), Vector3(-276, 15, 54)],
		[Vector3(-30, 25, 65), Vector3(1, 11, 37), Vector3(-3, 3, 6), Vector3(0, 1, -7)],
	],
	"grove": [
		[Vector3(-75, 201, 149), Vector3(-46, 144, 93), Vector3(132, 26, -64), Vector3(148, 23, -72)],
		[Vector3(81, 91, -231), Vector3(130, 66, -206), Vector3(165, 16, -126), Vector3(211, 12, -152)],
		[Vector3(25, 34, 70), Vector3(1, 12, 36), Vector3(0, 6, -11), Vector3(0, 2, -14)],
	],
	"neon": [
		[Vector3(-96, 166, 144), Vector3(-51, 96, 106), Vector3(107, 30, -21), Vector3(81, 23, -57)],
		[Vector3(-45, 24, 43), Vector3(-19, 14, 9), Vector3(1, 22, -74), Vector3(-5, 18, -77)],
		[Vector3(0, 31, 84), Vector3(0, 13, 40), Vector3(0, 9, -11), Vector3(0, 4, -11)],
	],
	"sakura": [
		[Vector3(209, 189, 215), Vector3(148, 133, 167), Vector3(77, 17, -29), Vector3(72, 28, -27)],
		[Vector3(23, 67, 36), Vector3(-17, 32, -9), Vector3(-64, 43, -163), Vector3(-50, 34, -138)],
		[Vector3(-8, 32, 61), Vector3(1, 11, 35), Vector3(0, 15, -29), Vector3(0, 3, -10)],
	],
	"fuji": [
		[Vector3(83, 224, 112), Vector3(49, 166, 74), Vector3(-181, 33, -38), Vector3(-160, 47, -44)],
		[Vector3(35, 40, 25), Vector3(2, 20, 10), Vector3(-15, 23, -120), Vector3(4, 18, -100)],
		[Vector3(-14, 30, 64), Vector3(1, 11, 34), Vector3(0, 7, -9), Vector3(0, 3, -10)],
	],
	"paris": [
		[Vector3(241, 196, 133), Vector3(156, 146, 140), Vector3(0, 20, -37), Vector3(-3, 34, -37)],
		[Vector3(74, 46, 6), Vector3(41, 26, -36), Vector3(-32, 33, -135), Vector3(-38, 32, -154)],
		[Vector3(16, 29, 63), Vector3(0, 11, 34), Vector3(-7, 6, -7), Vector3(0, 2, -9)],
	],
	"bali": [
		[Vector3(-125, 184, 152), Vector3(-62, 124, 112), Vector3(117, 15, -12), Vector3(101, 17, -63)],
		[Vector3(-74, 21, 26), Vector3(-34, 18, -34), Vector3(-17, 11, -77), Vector3(-16, 13, -87)],
		[Vector3(-20, 32, 62), Vector3(1, 10, 34), Vector3(-3, 10, -10), Vector3(0, 2, -10)],
	],
	"monaco": [
		[Vector3(-134, 161, 125), Vector3(-75, 125, 50), Vector3(133, 30, -30), Vector3(135, 18, -57)],
		[Vector3(-81, 18, 24), Vector3(-46, 23, -33), Vector3(-9, 4, -71), Vector3(-5, 8, -103)],
		[Vector3(-18, 24, 34), Vector3(1, 9, 31), Vector3(0, 4, -9), Vector3(0, 2, -10)],
	],
	"amalfi": [
		[Vector3(-138, 161, 136), Vector3(-83, 112, 74), Vector3(74, 15, -43), Vector3(85, 21, -32)],
		[Vector3(180, 98, 294), Vector3(116, 65, 244), Vector3(43, 39, 85), Vector3(54, 43, 102)],
		[Vector3(-28, 37, 38), Vector3(1, 11, 35), Vector3(1, 7, -19), Vector3(0, 2, -10)],
	],
}


static func shots(id: String, reverse := false, track := {}) -> Array:
	if not FLIGHTS.has(id) and track.has("points"):
		return _custom_flight(track.points)
	var route: Array = FLIGHTS.get(id, FLIGHTS.tide)
	if not reverse:
		return route
	return [route[0], route[1], [
		Vector3(0, 29, -45), Vector3(0, 11, -34), Vector3(0, 6, 19), Vector3(0, 3, 9),
	]]


## Editor routes can be drawn anywhere. Orbit their actual bounds, then
## approach the start along the last few samples in the chosen direction.
static func _custom_flight(points: Array) -> Array:
	var bounds := AABB()
	for pt: Variant in points:
		bounds = bounds.expand(Vector3(pt[0], pt[1], pt[2]))
	var mid := bounds.get_center()
	var span := maxf(80., bounds.get_longest_axis_size())
	var aim := mid - Vector3.UP * .05 * span
	var behind := Vector3(points[-8][0], points[-8][1], points[-8][2])
	var start := Vector3(points[0][0], points[0][1], points[0][2])
	var ahead := Vector3(points[4][0], points[4][1], points[4][2])
	return [
		[mid + Vector3(-.5, .76, .52) * span, mid + Vector3(-.27, .59, .54) * span, aim, mid],
		[mid + Vector3(.61, .52, -.24) * span, mid + Vector3(.43, .4, -.4) * span, aim, mid],
		[behind + Vector3.UP * 25, behind + Vector3.UP * 8, start, ahead + Vector3.UP * 2.5],
	]
