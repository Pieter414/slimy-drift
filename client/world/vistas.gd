extends RefCounted
## Three two-second camera moves per circuit, framed at 65 degrees vertical.
## Each row is [camera from, camera to, target from, target to].
const FLIGHTS := {
	"puncak": [
		[Vector3(255, 278, 206), Vector3(201, 248, 134), Vector3(17, 72, -71), Vector3(19, 82, -116)],
		[Vector3(-18, 41, 23), Vector3(1, 15, -27), Vector3(18, 21, -83), Vector3(31, 19, -88)],
		[Vector3(8, 24, 55), Vector3(1, 11, 36), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"banjir": [
		[Vector3(-219, 310, 218), Vector3(-154, 242, 146), Vector3(41, 69, -43), Vector3(56, 83, -62)],
		[Vector3(19, 41, 41), Vector3(-2, 18, -28), Vector3(-16, 25, -86), Vector3(-23, 20, -92)],
		[Vector3(-8, 31, 53), Vector3(1, 11, 34), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"kelok": [
		[Vector3(296, 246, 87), Vector3(211, 169, 41), Vector3(95, 71, -44), Vector3(121, 46, -63)],
		[Vector3(14, 38, 44), Vector3(2, 14, -16), Vector3(-26, 20, -63), Vector3(-35, 14, -81)],
		[Vector3(-5, 28, 49), Vector3(2, 11, 35), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"pasar": [
		[Vector3(-266, 327, 181), Vector3(-221, 243, 110), Vector3(46, 85, -99), Vector3(62, 93, -156)],
		[Vector3(5, 42, 17), Vector3(0, 19, -36), Vector3(-9, 29, -118), Vector3(-7, 23, -93)],
		[Vector3(8, 30, 57), Vector3(0, 11, 34), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"bromo": [
		[Vector3(246, 304, 256), Vector3(151, 252, 171), Vector3(-22, 51, -28), Vector3(-33, 62, -39)],
		[Vector3(-9, 53, 53), Vector3(3, 32, 10), Vector3(8, 24, -86), Vector3(21, 23, -73)],
		[Vector3(5, 25, 53), Vector3(-1, 11, 35), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"mudik": [
		[Vector3(224, 287, 258), Vector3(156, 244, 144), Vector3(-80, 68, -28), Vector3(-62, 68, -78)],
		[Vector3(16, 39, 43), Vector3(-3, 17, -21), Vector3(-19, 18, -69), Vector3(-27, 17, -72)],
		[Vector3(7, 30, 51), Vector3(0, 11, 35), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"bolivia": [
		[Vector3(-235, 325, 171), Vector3(-174, 261, 122), Vector3(-28, 61, -72), Vector3(6, 83, -107)],
		[Vector3(20, 69, 54), Vector3(-5, 33, 12), Vector3(-16, 24, -76), Vector3(-24, 22, -77)],
		[Vector3(-8, 27, 55), Vector3(2, 10, 35), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"venice": [
		[Vector3(245, 272, 212), Vector3(139, 209, 142), Vector3(-49, 72, -47), Vector3(-69, 55, -72)],
		[Vector3(-21, 43, 32), Vector3(2, 19, -19), Vector3(8, 22, -83), Vector3(19, 17, -103)],
		[Vector3(7, 32, 52), Vector3(1, 11, 34), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"antarctic": [
		[Vector3(-255, 318, 218), Vector3(-183, 239, 128), Vector3(63, 78, -78), Vector3(78, 83, -111)],
		[Vector3(-20, 32, 25), Vector3(-1, 15, -27), Vector3(19, 14, -69), Vector3(24, 13, -76)],
		[Vector3(-6, 26, 51), Vector3(-1, 11, 35), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"volcano": [
		[Vector3(-167, 214, 83), Vector3(-96, 186, 56), Vector3(75, 64, -73), Vector3(42, 81, -93)],
		[Vector3(-6, 34, 33), Vector3(2, 14, -22), Vector3(22, 18, -89), Vector3(23, 14, -99)],
		[Vector3(7, 27, 53), Vector3(1, 11, 35), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"grocery": [
		[Vector3(187, 265, 203), Vector3(113, 239, 143), Vector3(-71, 85, -69), Vector3(-112, 71, -94)],
		[Vector3(4, 41, 23), Vector3(0, 24, -27), Vector3(-7, 9, -107), Vector3(7, 11, -112)],
		[Vector3(-8, 26, 49), Vector3(0, 11, 35), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"stomach": [
		[Vector3(-239, 314, 238), Vector3(-185, 255, 142), Vector3(36, 83, -53), Vector3(77, 64, -76)],
		[Vector3(-19, 35, 39), Vector3(10, 14, -32), Vector3(2, 16, -81), Vector3(0, 14, -91)],
		[Vector3(7, 27, 52), Vector3(-1, 11, 35), Vector3(-6, 6, -22), Vector3(0, 3, -10)],
	],
	"shibuya": [
		[Vector3(268, 335, 261), Vector3(182, 270, 174), Vector3(3, 68, -95), Vector3(12, 79, -127)],
		[Vector3(15, 59, 58), Vector3(14, 24, -6), Vector3(-51, 36, -98), Vector3(-43, 31, -116)],
		[Vector3(8, 31, 54), Vector3(-1, 11, 35), Vector3(-6, 7, -26), Vector3(0, 3, -10)],
	],
	"bath": [
		[Vector3(208, 307, 220), Vector3(122, 229, 163), Vector3(-45, 46, -46), Vector3(-63, 58, -69)],
		[Vector3(98, 115, 43), Vector3(26, 76, -12), Vector3(-71, 49, -149), Vector3(-64, 46, -145)],
		[Vector3(16, 36, 56), Vector3(2, 11, 34), Vector3(-7, 13, -35), Vector3(0, 2, -9)],
	],
	"airport": [
		[Vector3(-224, 305, 224), Vector3(-188, 213, 117), Vector3(96, 78, -68), Vector3(112, 70, -92)],
		[Vector3(19, 54, 63), Vector3(16, 25, 3), Vector3(-57, 26, -107), Vector3(-62, 23, -120)],
		[Vector3(-13, 29, 51), Vector3(1, 10, 35), Vector3(-6, 4, -16), Vector3(0, 2, -9)],
	],
	"build": [
		[Vector3(244, 349, 252), Vector3(154, 288, 180), Vector3(26, 106, -44), Vector3(29, 104, -53)],
		[Vector3(20, 61, 78), Vector3(15, 27, -1), Vector3(-47, 50, -127), Vector3(-52, 50, -126)],
		[Vector3(10, 22, 51), Vector3(-1, 11, 35), Vector3(-5, 7, -20), Vector3(0, 2, -10)],
	],
	"bedroom": [
		[Vector3(-209, 313, 268), Vector3(-126, 229, 192), Vector3(53, 65, -60), Vector3(47, 64, -64)],
		[Vector3(23, 49, 57), Vector3(13, 19, -7), Vector3(-36, 25, -97), Vector3(-17, 23, -92)],
		[Vector3(-11, 35, 57), Vector3(0, 10, 35), Vector3(12, 8, -15), Vector3(0, 3, -10)],
	],
	"orbit": [
		[Vector3(272, 322, 301), Vector3(194, 236, 176), Vector3(-50, 55, -66), Vector3(-66, 66, -87)],
		[Vector3(-56, 53, 89), Vector3(-20, 28, 27), Vector3(23, 40, -143), Vector3(30, 36, -166)],
		[Vector3(-16, 30, 55), Vector3(0, 11, 35), Vector3(8, 14, -12), Vector3(0, 2, -11)],
	],
	"himalaya": [
		[Vector3(243, 287, 234), Vector3(135, 230, 178), Vector3(-96, 57, -90), Vector3(-100, 69, -100)],
		[Vector3(44, 44, 23), Vector3(12, 18, -14), Vector3(-53, 16, -96), Vector3(-43, 14, -80)],
		[Vector3(19, 22, 65), Vector3(1, 10, 36), Vector3(-13, 9, -23), Vector3(0, 2, -12)],
	],
	"wall": [
		[Vector3(292, 302, 215), Vector3(234, 220, 157), Vector3(-93, 83, -76), Vector3(-71, 74, -119)],
		[Vector3(-21, 45, 45), Vector3(-16, 20, -14), Vector3(38, 25, -113), Vector3(36, 23, -77)],
		[Vector3(-14, 29, 51), Vector3(1, 11, 35), Vector3(13, 8, -29), Vector3(0, 2, -7)],
	],
	"stone": [
		[Vector3(228, 322, 301), Vector3(179, 231, 188), Vector3(-50, 64, -33), Vector3(-76, 87, -76)],
		[Vector3(-20, 24, 2), Vector3(5, 16, -21), Vector3(36, 18, -91), Vector3(36, 18, -79)],
		[Vector3(-8, 35, 52), Vector3(0, 10, 35), Vector3(13, 7, -18), Vector3(0, 3, -10)],
	],
	"dino": [
		[Vector3(-249, 313, 233), Vector3(-186, 230, 112), Vector3(76, 64, -63), Vector3(53, 78, -90)],
		[Vector3(7, 44, 43), Vector3(6, 27, -3), Vector3(7, 25, -115), Vector3(16, 25, -104)],
		[Vector3(-20, 37, 56), Vector3(2, 11, 35), Vector3(6, 8, -24), Vector3(0, 2, -10)],
	],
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


static func configure_lens(camera: Camera3D) -> void:
	camera.fov = 65
	camera.far = 1600
	camera.near = 0.3


static func aim(camera: Camera3D, shot: Array, t := 0.0) -> void:
	camera.position = shot[0].lerp(shot[1], t)
	camera.look_at(shot[2].lerp(shot[3], t))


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
