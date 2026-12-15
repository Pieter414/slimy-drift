extends ColorRect
## One optional pass after the full scene and local split views have been drawn.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var assist := ShaderMaterial.new()
	assist.shader = preload("res://client/ui/color_assist.gdshader")
	material = assist
	Profile.changed.connect(_apply)
	_apply()


func _apply() -> void:
	visible = Profile.palette != 0
	material.set_shader_parameter("mode", Profile.palette)
