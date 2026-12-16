extends SceneTree
## 30 fps, 2 seconds per vehicle. Reuses the in-game garage and slime rig.
## godot --path . --resolution 1280x720 --audio-driver Dummy --script tools/capture_garage.gd
## Append "-- --preview" for a proof sheet, or "-- oleng becak" for specific cars.
## ffmpeg -framerate 30 -i build/garage8/beauty/%04d.jpg -frames:v 1200 -pix_fmt yuv420p out.mp4

const Data := preload("res://client/game/catalog.gd")
const OUT := "res://build/garage8"
const MODELS := [
	"oleng", "odong", "becak", "brio",
	"avanzo", "xania", "innoy", "panther",
	"paje", "fort", "rover", "cyber",
	"egg", "fit", "rice", "plow",
	"digger", "carpet", "coffin", "desk",
]
const DEPOT := ["oleng", "odong", "becak", "xania", "panther", "desk"]
const NIGHT := ["brio", "fort", "cyber", "egg", "fit", "coffin"]
const QUARRY := ["paje", "rover", "plow", "digger"]
const TINT := ["fff9ff", "b5e6ff", "baaeff", "ffd6ab"]
const SIZE := Vector2i(1280, 720)
const FRAMES := 60
const FPS := 30.
const PROOFS := [0, 29, 59]
const THUMB := Vector2i(300, 169)

var _proof := false
var _stage: SubViewportContainer
var _background: TextureRect
var _dir := ""
var _sheet: Image


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Garage capture needs a graphical display.")
		quit(1)
		return
	var ids := []
	for arg in OS.get_cmdline_user_args():
		if arg == "--preview":
			_proof = true
		elif arg in Data.cars:
			ids.append(arg)
		else:
			push_error("Unknown model " + arg)
			quit(1)
			return
	if ids.is_empty():
		ids = MODELS.duplicate()
	_dir = OUT.path_join("beauty-preview" if _proof else "beauty")
	if DirAccess.make_dir_recursive_absolute(_dir) != OK:
		push_error("Cannot create " + _dir)
		quit(1)
		return
	if _proof:
		_sheet = Image.create(THUMB.x * 6, THUMB.y * ceili(ids.size() * .5), false, Image.FORMAT_RGB8)
	root.size = SIZE
	root.get_node("Sound")._muted = true
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile.vsync = false
	profile.quality = 2
	profile.resolution = 2
	profile.auto_resolution = false
	profile.frame_limit = 4
	profile.apply_graphics()
	_background = TextureRect.new()
	_background.texture = load("res://client/ui/art/lagoon.svg")
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.size = SIZE
	root.add_child(_background)
	_stage = load("res://client/ui/showroom.gd").new()
	_stage.size = SIZE
	root.add_child(_stage)
	_stage.set_process(false)
	_stage.get_child(0).msaa_3d = Viewport.MSAA_8X
	for i in 5:
		await RenderingServer.frame_post_draw
	var manifest := FileAccess.open(_dir.path_join("timings.tsv"), FileAccess.WRITE)
	if not manifest:
		push_error("Cannot open garage clip manifest.")
		quit(1)
		return
	manifest.store_line("frame\tseconds\tid\tname\tclass\tkmh")
	for slot in ids.size():
		var id: String = ids[slot]
		var car: Dictionary = Data.cars[id]
		var first := slot * FRAMES
		manifest.store_line("%d\t%.3f\t%s\t%s\t%s\t%d" % [
			first, first / FPS, id, car.name, Data.TYPES[id], roundi(car.speed * 3.6)])
		if not await _shot(slot, id):
			push_error("Failed to record " + id)
			quit(1)
			return
		print("%s · %s at %.2f s" % [id, car.name, first / FPS])
	manifest.close()
	if _proof and _sheet.save_jpg(_dir.path_join("proof.jpg"), .945) != OK:
		push_error("Cannot save proof sheet.")
		quit(1)
		return
	_stage.free()
	_background.free()
	quit()


func _shot(slot: int, id: String) -> bool:
	var room := 1 if id in DEPOT else 2 if id in NIGHT else 3 if id in QUARRY else 0
	_background.modulate = Color(TINT[room])
	_stage._replace_car({"car": id, "paint": Data.cars[id].paint, "style": 0})
	_stage.scenery(room)
	_stage._frame_vehicle()
	var cam: Camera3D = _stage._camera
	var fov := cam.fov
	var model: Node3D = _stage._car
	var top: float = model.tag_height()
	var aim := .43 * top - .491
	var high := id in ["carpet", "desk", "coffin", "becak"]
	var rear := id in ["panther", "paje", "desk", "rover", "egg"]
	var sign_yaw := 1. if slot % 2 == 0 else -1.
	for frame in range(-9, FRAMES):
		var t := clampf(frame / float(FRAMES - 1), 0., 1.)
		var wave := lerpf(t, smoothstep(0., 1., t), .4)
		var sweep := 1. - wave if slot % 4 >= 2 else wave
		var yaw := lerpf(.375, 1.324, sweep)
		if rear:
			yaw = PI - yaw
		if id in ["oleng", "odong", "becak", "egg"]:
			yaw = lerpf(.591, 2.571, wave)
		_stage._pivot.rotation.y = -.672 + sign_yaw * yaw
		cam.position = Vector3(4.45, 2.388 + .499 * sweep + (1.197 if high else 0.), -5.6)
		cam.look_at(Vector3.UP * aim)
		cam.fov = fov * (.989 + .046 * sweep)
		var sway := sin(TAU * t - .55)
		var pedal := 1.55 if id == "becak" else 0.
		var slip := sway * (.52 if id in ["oleng", "digger"] else .12)
		var load := -.833 * sin(PI * t) if id == "egg" else .095 * sway
		model.animate(1. / FPS, pedal, .225 * sway, slip, load, false)
		if _proof and frame not in PROOFS:
			continue
		if frame == 0:
			for i in 2:
				await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if frame < 0:
			continue
		var img := root.get_texture().get_image()
		if img.get_size() != SIZE:
			return false
		var path := _dir.path_join("%04d.jpg" % [slot * FRAMES + frame])
		if img.save_jpg(path, .976) != OK:
			return false
		if _proof:
			img.resize(THUMB.x, THUMB.y, Image.INTERPOLATE_LANCZOS)
			img.convert(Image.FORMAT_RGB8)
			var x := 3 * (slot % 2) + PROOFS.find(frame)
			var y := floori(slot * .5)
			_sheet.blit_rect(img, Rect2i(Vector2i.ZERO, THUMB), Vector2i(x, y) * THUMB)
	return true
