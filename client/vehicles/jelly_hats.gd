extends "res://client/vehicles/mesh_builder.gd"
## Small souvenirs that ride the spring at the tip of each slime. Only
## the factory outfit uses these. A player-selected hat takes precedence.

const IVORY := Color(1.0, .955, .785, 9)
const NAVY := Color(.09, .122, .236, 9)
const GOLD := Color(1., .671, .111, 9)
const ORANGE := Color(1., .333, .149, 9)
const CYAN := Color(.166, .95, 1., 9)
const ROSE := Color(1., .14, .35, 9)
const MINT := Color(.23, .931, .542, 9)


func extra_hat(model: String) -> bool:
	var center := Vector3(.039, .69, 0.)
	match model:
		"avanzo":
			# A tiny parasol to match the surfboard.
			var p := center + Vector3(.126, .226, -.011)
			beam(center, p, .027, .031, NAVY)
			for i in 10:
				var a := p + Vector3(.0, -.091, .0) + Basis(Vector3.UP, TAU * i / 10.).x * .244
				var b := p + Vector3(.0, -.091, .0) + Basis(Vector3.UP, TAU * (i + 1) / 10.).x * .244
				for dir: float in [-1., 1.]:
					face([p, a, b], Vector3.UP * dir, ROSE if i % 2 else IVORY)
			oval(p, Vector3.ONE * .036, GOLD, 6, 3)
		"xania":
			# Cherries.
			for s: float in [-1., 1.]:
				var p := center + Vector3(.106 * s, .013, .075)
				oval(p, Vector3.ONE * .091, ROSE, 8, 4)
				oval(p + Vector3(-.028, .045, .064), Vector3.ONE * .024, IVORY, 6, 3)
				beam(p + Vector3.UP * .071, center + Vector3.UP * .222, .024, .024, NAVY)
			oval(center + Vector3(.087, .25, 0.), Vector3(.121, .043, .059),
				MINT, 7, 4, Basis(Vector3.BACK, .341))
		"innoy":
			# Executive's fedora.
			var tilt := Basis(Vector3.BACK, -.163)
			oval(center, Vector3(.397, .046, .342), NAVY, 12, 4, tilt)
			oval(center + tilt.y * .09, Vector3(.252, .131, .242), NAVY, 10, 5, tilt)
			oval(center + tilt.y * .066, Vector3(.271, .038, .251), GOLD, 12, 4, tilt)
			oval(center + tilt * Vector3(-.238, .119, .059), Vector3(.044, .138, .042),
				ROSE, 8, 4, Basis(Vector3.BACK, .434))
		"paje":
			# Sand goggles parked above the eyes.
			oval(center + Vector3(.0, -.062, .0), Vector3(.31, .077, .262), NAVY, 12, 4)
			for s: float in [-1., 1.]:
				var lens := center + Vector3(.139 * s, -.036, .239)
				oval(lens, Vector3(.142, .095, .047), ORANGE, 10, 4)
				oval(lens + Vector3.BACK * .021, Vector3(.108, .071, .041), CYAN, 10, 4)
				oval(lens + Vector3(-.042, .028, .061), Vector3.ONE * .024, IVORY, 6, 3)
		"fort":
			prism([Vector2(-.146, .694), Vector2(.067, .948), Vector2(.165, .946),
				Vector2(.04, .686)], -.052, .109, GOLD)
			prism([Vector2(-.047, .672), Vector2(-.013, .811),
				Vector2(.207, .799), Vector2(-.069, .585)], -.029, .113, ORANGE)
		"brio":
			_duck(center)
		"panther":
			# Round cat ears with cream inner pads.
			for s: float in [-1., 1.]:
				var ear := center + Vector3(.244 * s, -.047, 0.)
				oval(ear, Vector3(.144, .141, .108), NAVY, 10, 4)
				oval(ear + Vector3.BACK * .055, Vector3(.096, .095, .066), IVORY, 8, 4)
			oval(center + Vector3(.0, -.069, .171), Vector3(.188, .067, .083), NAVY, 10, 4)
		"oleng":
			for i in 3:
				var axis := Basis(Vector3.UP, i * .37)
				var p := center + Vector3(.034 * (i - 1), .041 + i * .102, 0.)
				box(p, Vector3(.349, .102, .236), GOLD if i % 2 else ORANGE, axis)
				box(p, Vector3(.079, .109, .246), IVORY, axis)
		"odong":
			# Carousel crest.
			oval(center, Vector3(.313, .049, .282), ROSE, 10, 4)
			for i in 7:
				var p := center + Basis(Vector3.UP, TAU * i / 7.).x * .198
				beam(p, center + Vector3.UP * .18, .115, .112, CYAN if i % 2 else ROSE)
				oval(p + Vector3.UP * .036, Vector3.ONE * .039, IVORY, 6, 3)
			oval(center + Vector3.UP * .195, Vector3.ONE * .062, GOLD, 8, 4)
		"becak":
			oval(center, Vector3(.391, .044, .351), GOLD, 14, 4)
			for i in 12:
				var a := center + Basis(Vector3.UP, TAU * i / 12.).x * .394
				var b := center + Basis(Vector3.UP, TAU * (i + 1) / 12.).x * .394
				face([a, b, center + Vector3.UP * .233], Vector3.UP, IVORY if i % 2 else GOLD)
			oval(center + Vector3.UP * .215, Vector3(.063, .046, .061), MINT, 7, 4)
		"cyber":
			# Pixel antenna.
			box(center + Vector3.UP * .102, Vector3(.036, .216, .035), NAVY)
			var cube := center + Vector3.UP * .264
			box(cube, Vector3.ONE * .18, CYAN, Basis(Vector3.UP, .437))
			box(cube, Vector3(.201, .049, .186), NAVY, Basis(Vector3.UP, .437))
		"egg":
			oval(center + Vector3.LEFT * .061, Vector3(.246, .055, .264), IVORY, 11, 5)
			oval(center + Vector3.RIGHT * .117, Vector3(.241, .046, .204), IVORY, 8, 4)
			oval(center + Vector3.UP * .059, Vector3(.133, .107, .134), GOLD, 11, 5)
			oval(center + Vector3(-.04, .128, .077), Vector3(.032, .014, .023), IVORY, 7, 3)
		"rice":
			oval(center, Vector3(.206, .137, .196), ROSE, 10, 4)
			oval(center + Vector3.UP * .077, Vector3(.236, .041, .227), NAVY, 10, 4)
			oval(center + Vector3.UP * .131, Vector3(.207, .091, .191), IVORY, 9, 4)
			for i in 2:
				beam(center + Vector3(.061 * i, .169, .0), center + Vector3(.137 + .095 * i, .318, -.023),
					.021, .017, GOLD)
		"rover":
			# Ridge tent with a dark entrance.
			prism([Vector2(-.274, .668), Vector2(.023, .934), Vector2(.332, .668)], -.163, .33, ORANGE)
			prism([Vector2(-.129, .673), Vector2(.023, .877), Vector2(.205, .673)], .166, .025, NAVY)
			box(center + Vector3(-.017, .246, .003), Vector3(.041, .038, .441), GOLD)
		"fit":
			# Racing headphones and a pair of little signal lights.
			for s: float in [-1., 1.]:
				var pad := Vector3(.408 * s, .393, .01)
				oval(pad, Vector3(.12, .149, .135), NAVY, 10, 4)
				oval(pad + Vector3.RIGHT * .065 * s, Vector3(.081, .113, .101), CYAN, 9, 4)
				beam(pad, Vector3(.309 * s, .661, .013), .059, .065, NAVY)
				beam(Vector3(.309 * s, .661, .013), center + Vector3.UP * .068, .064, .069, NAVY)
				oval(center + Vector3(.118 * s, .109, .012), Vector3.ONE * .066, ROSE, 8, 4)
		"plow":
			# Wheat stalk.
			for s: float in [-1., 1.]:
				var shaft := center + Vector3(.141 * s, .211, .021)
				beam(center, shaft, .024, .026, MINT)
				for i in 3:
					var p := shaft + Vector3(.028 * s * i, .041 * i, .0)
					var axis := Basis(Vector3.BACK, (.237 if i % 2 else -.728) * s)
					oval(p, Vector3(.041, .077, .042), GOLD if i % 2 else IVORY, 8, 4, axis)
		"digger":
			oval(center, Vector3(.307, .182, .29), GOLD, 12, 5)
			oval(center + Vector3(0., -.027, .083), Vector3(.352, .038, .34), ORANGE, 12, 4)
			box(center + Vector3(.0, .101, .016), Vector3(.081, .158, .456), GOLD)
			box(center + Vector3(.0, .055, .266), Vector3(.172, .112, .034), NAVY)
			box(center + Vector3(.0, .057, .285), Vector3(.125, .067, .014), IVORY)
		"carpet":
			oval(center, Vector3(.311, .151, .287), IVORY, 10, 5)
			for s: float in [-1., 1.]:
				oval(center, Vector3(.328, .059, .319), GOLD, 12, 4, Basis(Vector3.BACK, .277 * s))
			oval(center + Vector3(0., .044, .302), Vector3(.087, .102, .041), ROSE, 7, 4)
			oval(center + Vector3(-.088, .183, .18), Vector3(.065, .192, .042),
				MINT, 7, 4, Basis(Vector3.BACK, .442))
		"coffin":
			for s: float in [-1., 1.]:
				prism([Vector2(.029, .679), Vector2(.287 * s, .897),
					Vector2(.397 * s, .763), Vector2(.294 * s, .701)], -.071, .114, NAVY)
				prism([Vector2(.166 * s, .716), Vector2(.321 * s, .806),
					Vector2(.286 * s, .647)], .046, .026, ROSE)
			oval(center + Vector3.UP * .039, Vector3(.127, .111, .097), NAVY, 9, 4)
			for s: float in [-1., 1.]:
				oval(center + Vector3(.041 * s, .039, .086), Vector3.ONE * .026, GOLD, 6, 3)
		"desk":
			# A sticky note reminder with a completed task.
			var p := center + Vector3(.137, .059, .148)
			var axis := Basis(Vector3.BACK, -.216)
			box(p, Vector3(.274, .288, .025), GOLD, axis)
			box(p + axis.y * .109, Vector3(.276, .053, .043), ORANGE, axis)
			beam(p + axis * Vector3(-.081, 0., .021), p + axis * Vector3(-.022, -.064, .021),
				.026, .021, NAVY)
			beam(p + axis * Vector3(-.022, -.064, .021), p + axis * Vector3(.073, .043, .021),
				.026, .021, NAVY)
		_:
			return false
	return true


func _duck(p: Vector3) -> void:
	oval(p + Vector3.UP * .071, Vector3(.199, .112, .153), GOLD, 10, 4)
	var head := p + Vector3(.072, .178, .059)
	oval(head, Vector3(.134, .115, .121), GOLD, 8, 5)
	oval(head + Vector3(.029, -.031, .099), Vector3(.079, .033, .093), ORANGE, 8, 4)
	for s: float in [-1., 1.]:
		oval(head + Vector3(.064 * s, .014, .097), Vector3.ONE * .019, NAVY, 6, 3)
