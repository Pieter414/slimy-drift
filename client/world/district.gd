extends RefCounted
## Reusable architecture. Window shutters, rails and dormers share the
## vertex-painted mesh with each building, including its buried foundation.
const Geometry := preload("res://client/world/geometry.gd")
const WHITE := Color("#fff3dc")
const DARK := Color("#453949")
const GLASS := Color("#315270")
const TILE := Color("#b0462b")


static func townhouse(tint: Color, roof: Color) -> Geometry:
	var block := Geometry.new()
	block.box(Vector3(0., -2., 0.), Vector3(13., 36., 12.), tint)
	block.box(Vector3.UP * 15.82, Vector3(13.94, .6, 12.94), WHITE)
	block.box(Vector3.UP * 18., Vector3(12.67, 4., 11.63), roof)
	block.box(Vector3(3.6, 20., 1.), Vector3(1.27, 3.56, 1.47), TILE)
	block.box(Vector3(3.6, 21.6, 1.), Vector3(1.56, .42, 1.72), WHITE)
	for y: float in [3., 11.93]:
		block.box(Vector3.UP * y, Vector3(13.72, .48, 12.72), WHITE)
	for face in 4:
		var front := Vector3.BACK.rotated(Vector3.UP, face * PI * .5)
		var right := Vector3.UP.cross(front)
		var facade := front * (6. if face % 2 == 0 else 6.5)
		for j in 4:
			for k in 4:
				var p := facade + front * .06 + right * ((k - 1.5) * 2.88) + Vector3.UP * (4.54 + 3.05 * j)
				block.panel(p, right * .73, Vector3.UP * 1.04, GLASS)
				block.panel(p - Vector3.UP * .8 + front * .22, right * .96, Vector3.UP * .19, DARK)
			var dormer := facade + right * ((j - 1.5) * 2.95) + Vector3.UP * 17.43
			block.panel(dormer, right * .83, Vector3.UP, WHITE)
			block.panel(dormer + front * .07, right * .58, Vector3.UP * .83, DARK)
	return block


static func inn(tint: Color, accent: Color, floors: int) -> Geometry:
	var block := Geometry.new()
	var height := 3.25 * floors
	block.box(Vector3.UP * (height * .5 - 10.), Vector3(10., height + 20., 9.), tint)
	block.box(Vector3.UP * height, Vector3(10.46, .44, 9.42), WHITE)
	# A gabled terracotta roof in the fishing villages and stacked
	# balconies on the taller apartment blocks above the marina.
	var balconies := floors > 3
	if balconies:
		block.box(Vector3.UP * (height + 1.), Vector3(7.26, 2., 5.98), tint)
	else:
		for side: int in [-1, 1]:
			var a := Vector3.UP * (height + 1.94)
			block.beam(a, Vector3(side * 5.54, height, 0.), 9.9, .56, TILE)
			var pair := Vector3(0., 0., 4.5 * side)
			block.sheet(pair + Vector3(5., height, 0.), pair + Vector3(-5., height, 0.), pair + a, tint)
	for floor in floors:
		var y := 1.48 + 3.25 * floor
		if balconies:
			block.box(Vector3.UP * (y - 1.14), Vector3(11.2, .5, 10.67), WHITE)
		for face in 4:
			var front := Vector3.BACK.rotated(Vector3.UP, face * PI * .5)
			var right := Vector3.UP.cross(front)
			var facade := front * (4.56 if face % 2 == 0 else 5.06)
			var pos := facade + Vector3.UP * y
			if balconies:
				block.panel(pos, right * 4., Vector3.UP * .97, GLASS)
				block.panel(pos + front * .48 - Vector3.UP * .61, right * 4.99, Vector3.UP * .22, accent)
			else:
				for side: int in [-1, 0, 1]:
					var p := pos + right * 2.92 * side
					block.panel(p, right, Vector3.UP, accent)
					block.panel(p + front * .08, right * .60, Vector3.UP, GLASS)
	return block


static func tree(tint: Color) -> Geometry:
	var shape := Geometry.new()
	shape.band(Vector3.DOWN * 2., 7.6, .46, .32, Color("#684658"), 6)
	shape.band(Vector3.UP * 2.72, 2.94, 1.42, 3.11, tint.darkened(.2), 7)
	shape.column(Vector3.UP * 5.66, 3.47, 3.11, 1.59, tint, 7)
	return shape
