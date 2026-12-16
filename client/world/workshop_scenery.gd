extends RefCounted
## Roadside dressings are span-local batches. Always leave the shoulders,
## jump approaches, open bridges and the other lane of an overpass clear.
const Geometry := preload("res://client/world/geometry.gd")
const Scenery := preload("res://client/world/scenery.gd")
const RADIUS := [0., 2.6, 1.1, 1.3, 2.7, 2.3, 2., 1.4]
const MATERIAL := ["", "tree", "sign", "sign", "stall", "wood", "stone", "sign"]
const KEY := [&"", &"CandyTrees", &"CheckerPosts", &"StarSigns", &"PitStalls", &"Pinwheels", &"CrystalPiles", &"PartyBalloons"]
const RED := Color("#ff3e65")
const SUN := Color("#ffd751")
const MILK := Color("#fff2d5")
const INK := Color("#302655")
const TEAL := Color("#26e4ca")
const BLUE := Color("#575ad3")


static func build(scene: Scenery) -> void:
	var path := scene.path
	var seen := {}
	var plinths := Geometry.new()
	var has_bases := false
	for item: Array in path.landmarks:
		var kind: int = item[2]
		var key: StringName = KEY[kind]
		if kind not in seen:
			seen[kind] = true
			scene.model(key, _model(kind))
			scene.breakable(key, MATERIAL[kind])
		var start: int = item[0]
		var end: int = item[1]
		var step := 7 if kind in [1, 2, 3, 7] else 11
		var pairs := maxi(1, (end - start) / step)
		for k in pairs:
			var i := start + (2 * k + 1) * (end - start) / (2 * pairs)
			if path.is_gap(i, 3) or path.near_crossing(i, 10):
				continue
			for side: int in [-1, 1]:
				if kind in [4, 5, 6] and (i + k) % 2 != int(side == 1):
					continue
				var margin: float = RADIUS[kind]
				var tunnel := not path.tunnels.is_empty() and (path.tunnels[i] or path.tunnels[i - 1] or path.tunnels[(i + 1) % path.count])
				var p := path.at(i, (path.half_width + (5.9 if tunnel else 3.45) + margin) * side, -.33)
				if not path.fits(p, margin):
					continue
				var look := path.right[i] * -side
				var size := .86 + sin(i * .59) * .12
				var base := p - Vector3.UP * (p.y + 24.)
				has_bases = true
				plinths.column(base, p.y + 24., margin * .64, margin * .84, INK, 7)
				plinths.column(p - Vector3.UP * .35, .4, margin * .89, margin * .93, MILK, 7)
				scene.place(key, p, size, atan2(look.x, look.z))
	if has_bases:
		plinths.attach(scene.root, "MarkerBases", false)
	var junctions := Geometry.new()
	var marked := false
	for pair: Array in path.crossings:
		var left := path.at(pair[0])
		var right := path.at(pair[1])
		if absf(left.y - right.y) > .001:
			continue
		marked = true
		var center := left.lerp(right, .5)
		# A single matte roundel hides coplanar painted shoulders and gives
		# both approaches the same cross-traffic warning.
		var radius := path.half_width + 2.4
		junctions.column(center + Vector3.DOWN * .1, .18, radius, radius, INK, 20)
		for k in 16:
			var basis := Basis(Vector3.UP, k * PI / 8)
			junctions.box(center + basis.z * (radius - .6) + Vector3.UP * .10,
				Vector3(.86, .025, .28), SUN, basis)
		for angle in [PI * .25, -PI * .25]:
			junctions.box(center + Vector3.UP * .104, Vector3(radius * 1.15, .027, .56), MILK, Basis(Vector3.UP, angle))
	if marked:
		junctions.attach(scene.root, "JunctionMarkings", false)


static func _model(kind: int) -> Geometry:
	var g := Geometry.new()
	match kind:
		1:
			g.column(Vector3.ZERO, 3.8, .42, .24, Color("#763b55"), 7, Vector3(.3, 0., .12))
			for i in 5:
				var pos := Basis(Vector3.UP, i * TAU / 5.) * Vector3(1.31, 3.1 + (i % 2) * .54, 0.)
				g.oval(pos, Vector3(1.5, 1.15, 1.37), Color("#ff88bd").lightened(i * .07), 7, 4)
			g.oval(Vector3(0., 4.7, 0.), Vector3(1.86, 1.26, 1.69), Color("#ffc3d9"), 7, 4)
		2:
			g.column(Vector3.ZERO, 6., .13, .09, INK, 7)
			for i in 5:
				for j in 2:
					g.box(Vector3((j - .5) * .84, 5.45 - i * .77, .09), Vector3(.85, .78, .09), MILK if (i + j) % 2 else INK)
			g.box(Vector3(0., 6., 0.), Vector3(2.24, .3, .24), RED)
			g.oval(Vector3(0., 6.45, 0.), Vector3(.36, .36, .36), SUN, 7, 4)
		3:
			g.column(Vector3.ZERO, 4., .17, .16, BLUE, 6)
			g.column(Vector3.UP * 1.1, 1.6, .19, .19, TEAL, 7)
			for angle in [0., PI * .25, PI * .5, PI * .75]:
				g.box(Vector3.UP * 4.25, Vector3(2.51, .49, .36), BLUE, Basis(Vector3.BACK, angle))
				g.box(Vector3(0., 4.25, .18), Vector3(2.3, .24, .11), TEAL, Basis(Vector3.BACK, angle))
		4:
			g.box(Vector3.UP * .82, Vector3(4.2, 1.64, 2.42), RED)
			g.box(Vector3.UP * 1.74, Vector3(4.55, .23, 2.65), MILK)
			for side: int in [-1, 1]:
				g.column(Vector3(1.92 * side, 1.7, 0.), 1.85, .12, .1, INK, 6)
			for n in 7:
				g.box(Vector3((n - 3) * .66, 3.65, 0.), Vector3(.66, .47, 2.72), MILK if n % 2 else RED)
				g.oval(Vector3((n - 3) * .46, 2.12, .68), Vector3(.25, .3, .25), SUN if n % 2 else TEAL, 6, 4)
		5:
			g.column(Vector3.ZERO, 5., .62, .31, MILK, 7)
			for n in 5:
				var basis := Basis(Vector3.BACK, n * TAU / 5.)
				g.box(Vector3(0., 4.86, .55) + basis.y * 1.07,
					Vector3(.58, 2.17, .24), [RED, TEAL, BLUE, MILK, SUN][n], basis)
			g.oval(Vector3(0., 4.86, .77), Vector3(.51, .51, .51), SUN, 7, 4)
		6:
			for i in 5:
				var p := Basis(Vector3.UP, i * TAU / 5.) * Vector3(.95, -.1, 0.)
				var height := 1.5 + i * .58
				g.column(p, height, .85, .72, BLUE.lightened(.06 * i), 5)
				g.column(p + Vector3.UP * height, 1.34, .72, .04, TEAL.lightened(.12 * i), 5)
		7:
			for i in 3:
				var p := Vector3((i - 1) * .93, 4.8 + 1.4 * (i % 2), (.5 - (i % 2)) * .62)
				g.beam(Vector3.ZERO, p, .041, .041, MILK)
				g.oval(p, Vector3(.73, .97, .73), [RED, SUN, TEAL][i], 8, 5)
				g.oval(p + Vector3(.28, .32, .62), Vector3(.13, .17, .09), MILK, 5, 3)
	return g
