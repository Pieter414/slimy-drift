extends Control
## A draggable placement grid. The same positions are available through
## the labelled arrows so a controller can reach every cell.
signal moved(column: int, row: int)

const UI := preload("res://client/ui/widgets.gd")
var _cursor := Vector2i(3, 2)
var _drag := false
var _finger := -1


func _init() -> void:
	custom_minimum_size = Vector2(160, 76)
	mouse_default_cursor_shape = CURSOR_CROSS
	name = "StickerPad"


func select(offset: Vector2) -> void:
	_cursor = Vector2i(3 + int(offset.x), 2 - int(offset.y))
	queue_redraw()


func _draw() -> void:
	draw_style_box(UI.shape(UI.INK, 12), Rect2(Vector2.ZERO, size))
	var cell := size / Vector2(8., 4.)
	for x in 8:
		for y in 4:
			var center := cell * Vector2(x + .5, y + .5)
			var active := _cursor == Vector2i(x, y)
			var tint := UI.MINT if active else UI.SOFT if x == 3 and y == 2 else UI.PURPLE.lightened(.23)
			draw_circle(center, 6. if active else 2., tint, true, -1., true)
			if active:
				draw_circle(center, 2., UI.INK)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not event.pressed and _finger != event.index:
			return
		_finger = event.index if event.pressed else -1
		_drag = event.pressed
	elif event is InputEventScreenDrag:
		if event.index != _finger:
			return
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
	elif event is not InputEventMouseMotion or _finger != -1:
		return
	if not _drag:
		return
	var p: Vector2 = event.position / size
	var target := Vector2i(clampi(floori(p.x * 8.), 0, 7), clampi(floori(p.y * 4.), 0, 3))
	if _cursor != target:
		_cursor = target
		moved.emit(posmod(_cursor.x - 3, 8), posmod(2 - _cursor.y, 4))
		queue_redraw()
	accept_event()
