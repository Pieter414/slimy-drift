extends RefCounted
## Flat-shaded, vertex-painted meshes. Clockwise winding is front-facing in Godot.

var _surface := SurfaceTool.new()


func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_smooth_group(-1)


func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_surface.set_color(color)
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tri(a, b, c, color)
	tri(c, d, a, color)


## Fabric and leaves need both faces, unlike solid volumes.
func sheet(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	tri(a, b, c, color)
	tri(c, b, a, color)


## Facing direction is right.cross(up). Both axes specify half extents.
func panel(center: Vector3, right: Vector3, up: Vector3, color: Color) -> void:
	quad(center - right - up, center - right + up, center + right + up, center + right - up, color)


func box(center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var x := basis.x * size.x * 0.5
	var y := basis.y * size.y * 0.5
	var z := basis.z * size.z * 0.5
	panel(center + z, x, y, color)
	panel(center - z, -x, y, color)
	panel(center + x, -z, y, color)
	panel(center - x, z, y, color)
	panel(center + y, x, -z, color)
	panel(center - y, x, z, color)


func beam(a: Vector3, b: Vector3, width: float, height: float, color: Color) -> void:
	var z := (b - a).normalized()
	var x := Vector3.UP.cross(z).normalized() if absf(z.y) < 0.999 else Vector3.RIGHT
	box((b + a) * 0.5, Vector3(width, height, a.distance_to(b)), color, Basis(x, z.cross(x), z))


## Sweep a faceted tube. Transport the normal between samples so adjacent
## rings keep their orientation through twists and vertical sections.
func tube(points: PackedVector3Array, radius: float, color: Color, sides := 7) -> void:
	var normal := Vector3.UP
	var previous := PackedVector3Array()
	for i in points.size():
		var a := points[maxi(0, i - 1)]
		var dir := a.direction_to(points[mini(points.size() - 1, i + 1)])
		if absf(normal.dot(dir)) > .999:
			normal = Vector3.RIGHT if absf(dir.x) < .99 else Vector3.BACK
		var side := normal.cross(dir).normalized()
		normal = dir.cross(side)
		var ring := PackedVector3Array()
		for j in sides:
			var angle := j * TAU / sides
			ring.append(points[i] + (cos(angle) * normal + sin(angle) * side) * radius)
		if i > 0:
			for j in sides:
				quad(previous[j - 1], previous[j], ring[j], ring[j - 1], color)
		previous = ring


## Open ends for stacked segments. The adjoining pieces hide the caps.
func band(
	base: Vector3, height: float, bottom: float, top: float, color: Color,
	sides := 8, lean := Vector3.ZERO
) -> void:
	column(base, height, bottom, top, color, sides, lean, Vector3.ONE, false)


## Ellipsoids share their latitude rings. End each pole in a triangle fan
## so there are no zero-area faces in the baked normals or collision mesh.
func oval(
	center: Vector3, radii: Vector3, color: Color, sides := 8, bands := 5, basis := Basis.IDENTITY
) -> void:
	var last := PackedVector3Array()
	for i in range(bands + 1):
		var angle := PI * (float(i) / bands - .5)
		var y := sin(angle)
		var ring := PackedVector3Array()
		for j in sides:
			var azimuth := TAU * j / sides
			var p := Vector3(cos(azimuth) * cos(angle), y, sin(azimuth) * cos(angle))
			ring.append(center + basis * (p * radii))
		if i > 0:
			for j in sides:
				if i > 1:
					tri(last[j - 1], last[j], ring[j], color)
				if i < bands:
					tri(last[j - 1], ring[j], ring[j - 1], color)
		last = ring


## A tapered column. Offset the crown to lean a trunk or shape a rock face.
func column(
	base: Vector3, height: float, bottom: float, top: float, color: Color,
	sides := 8, lean := Vector3.ZERO, stretch := Vector3.ONE, capped := true
) -> void:
	var cap := base + Vector3.UP * height + lean
	var previous := Vector3.RIGHT * stretch
	for i in range(1, sides + 1):
		var angle := TAU * i / sides
		var next := Vector3(cos(angle), 0, sin(angle)) * stretch
		var a := base + previous * bottom
		var b := base + next * bottom
		if top > 0:
			var c := cap + next * top
			var d := cap + previous * top
			quad(a, b, c, d, color)
			if capped:
				tri(cap, d, c, color)
		else:
			tri(a, b, cap, color)
		if capped:
			tri(base, b, a, color)
		previous = next


func mesh(unlit := false, indexed := false) -> ArrayMesh:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	paint.roughness = 1.0
	if unlit:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_surface.set_material(paint)
	_surface.generate_normals()
	if indexed:
		_surface.index()
	return _surface.commit()


func attach(parent: Node3D, label: String, cast_shadow := true, unlit := false) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh(unlit)
	if not cast_shadow or unlit:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bake stable sibling names even when a landmark repeats. Numeric
	# engine-generated names can collide with runtime nodes after loading.
	parent.add_child(part, true)
	return part
