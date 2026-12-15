extends CenterContainer
## One temporary page above the room. Dismiss on the next race or disconnect.
signal canceled

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
var content := UI.column(14)
var heading := UI.label("", 34, true)
var detail := UI.label("", 18, false, UI.SUBTLE)
var close_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 990
	add_child(card)
	card.add_child(content)
	var header := UI.row(18)
	var title := UI.column(0)
	title.add_child(heading)
	detail.clip_text = true
	title.add_child(detail)
	header.add_child(UI.expand(title))
	close_button = UI.button("Back to room", back, "Quiet", 49)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(close_button)
	content.add_child(header)
	_build()
	refresh()
	UI.focus(gamepad_default())


func _build() -> void:
	pass


func refresh() -> void:
	pass


func back() -> void:
	canceled.emit()


func gamepad_default() -> Control:
	return close_button


func gamepad_cycle(_direction: int) -> void:
	pass
