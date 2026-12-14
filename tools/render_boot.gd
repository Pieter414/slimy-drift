extends SceneTree
## Regenerate the engine's required PNG splash from our UI art.
## godot --path . --script tools/render_boot.gd (needs a renderer)
const STYLE := preload("res://client/ui/lobby_theme.tres")
const Logo := preload("res://client/ui/logo.gd")
const INK := Color("241b48")


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Render the boot artwork using a graphical Godot build")
		quit(1)
		return
	var viewport := SubViewport.new()
	viewport.disable_3d = true
	viewport.size = Vector2i(1024, 1024)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var background := ColorRect.new()
	background.size = viewport.size
	background.color = INK
	viewport.add_child(background)
	background.draw.connect(_decoration.bind(background))
	var logo := Logo.new()
	logo.theme = STYLE
	logo.size = Vector2(770, 370)
	logo.position = Vector2(127, 112)
	background.add_child(logo)
	for piece in ["ripples", "mascot"]:
		var icon := Sprite2D.new()
		icon.texture = load("res://client/ui/art/" + piece + ".svg")
		if piece == "mascot":
			icon.position = Vector2(512, 630)
			icon.scale = Vector2.ONE * 0.76
		else:
			icon.position = Vector2(512, 767)
			icon.scale = Vector2.ONE * 0.71
		background.add_child(icon)
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := viewport.get_texture().get_image()
	var result := picture.save_png("res://client/boot.png")
	quit(0 if result == OK else 1)


func _decoration(canvas: ColorRect) -> void:
	var center := Vector2(512, 512)
	for i in 4:
		var shade := Color("8654f5")
		shade.a = .09 + .021 * i
		canvas.draw_circle(center, 435 - i * 55, shade, true, -1, true)
	for side in [-1, 1]:
		for i in 4:
			var edge := center + Vector2(side * (310 + i * 13), -30 + i * 29)
			var tip := edge + Vector2(side * (109 - i * 16), -side * 12)
			canvas.draw_line(edge, tip, Color("8051d8"), 13, true)
		for i in 5:
			var x := (153 + i * 11) if i % 2 == 1 else (370 + i * 18)
			var p := center + Vector2(side * x, 297 - i * 134 + side * 27)
			var extent := (10.0 + i * 1.5)
			var corners := PackedVector2Array()
			for j in 8:
				var length := extent * (1.0 if j % 2 == 0 else .3)
				corners.append(p + Vector2.RIGHT.rotated(j * PI / 4.0) * length)
			canvas.draw_colored_polygon(corners, Color("ffdb60") if i % 2 else Color("fff9ed"))
