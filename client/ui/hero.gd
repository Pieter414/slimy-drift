@tool
extends Control
## The multiplayer entry uses the same wordmark as Home.
const Logo := preload("res://client/ui/logo.gd")
const DESIGN_SIZE := Vector2(520, 530)
@onready var _art: Node2D = $Art
var _bob: Tween


func _ready() -> void:
	var wordmark := Logo.new()
	wordmark.theme = preload("res://client/ui/lobby_theme.tres")
	wordmark.size = Vector2(452, 237)
	wordmark.position = Vector2(34, -8)
	wordmark.mouse_filter = MOUSE_FILTER_IGNORE
	_art.add_child(wordmark)
	resized.connect(_fit)
	_fit()
	if Engine.is_editor_hint():
		return
	visibility_changed.connect(_motion)
	get_node("/root/Profile").changed.connect(_motion)
	_motion()


func _motion() -> void:
	if _bob:
		_bob.kill()
	$Art/Mascot.position.y = 228.
	if not is_visible_in_tree() or get_node("/root/Profile").reduced_motion:
		return
	_bob = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	_bob.tween_property($Art/Mascot, "position:y", 218., 1.15)
	_bob.tween_property($Art/Mascot, "position:y", 228., 1.15)


func _fit() -> void:
	var ratio := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_art.scale = Vector2.ONE * ratio
	_art.position = (size - DESIGN_SIZE * ratio) / 2.
