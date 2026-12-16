@tool
extends Control
## The two lines share a slanted baseline and an enamel pin outline.
const INK := Color("201936")


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var factor := minf(size.x / 534., size.y / 280.)
	var tilt := Transform2D(deg_to_rad(-5), Vector2.ONE*factor, .12, size/2.)
	draw_set_transform_matrix(tilt)
	var honey := Color("ffda50")
	for j in 3:
		var y := 13. + 34.*j
		var x := -268. + 24.*j
		var p := PackedVector2Array([Vector2(x,y),Vector2(x+100.,y),Vector2(x+100.,y+19.),Vector2(x+23.,y+19.)])
		draw_polyline(p+PackedVector2Array([p[0]]), INK,14.,true)
		draw_colored_polygon(p,honey)
	var font := get_theme_font("font", "Heading")
	for pass_id in 3:
		for lower in [false, true]:
			var word := "DRIFT" if lower else "SLIMMY"
			var pixels := 149 if lower else 112
			var origin := Vector2(-236, 96) if lower else Vector2(-265, -16)
			if pass_id == 0:
				draw_string_outline(font, origin+Vector2(0, 9), word, HORIZONTAL_ALIGNMENT_CENTER, 520, pixels, 29, INK)
			elif pass_id == 1:
				draw_string_outline(font, origin, word, HORIZONTAL_ALIGNMENT_CENTER, 520, pixels, 22, INK)
			else:
				draw_string(font, origin, word, HORIZONTAL_ALIGNMENT_CENTER, 520, pixels, honey if lower else Color("fff9e3"))
	for i in 2:
		var point := Vector2(220.,-14.) if i == 0 else Vector2(253.,-40.)
		var star := PackedVector2Array()
		for j in 8:
			star.append(point+Vector2.from_angle(j*PI/4.)*(26. if j%2 == 0 else 9.)*(1. if i == 0 else .48))
		draw_colored_polygon(star,Color("62f4ca"))
		draw_polyline(star+PackedVector2Array([star[0]]),INK,6. if i == 0 else 4.,true)
