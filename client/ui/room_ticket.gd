extends PanelContainer
## An invite can encode only the public Web URL or the six-character code.
## Generate the QR once per room, never on a ping, vote, wave or ready check.
const UI := preload("res://client/ui/widgets.gd")
const QR := preload("res://client/ui/invite_qr.gd")
const Social := preload("res://client/network/social.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
var _qr := TextureRect.new()
var _enlarge: Button
var _caption: Label
var _code: Label
var _last_code := ""


func build(invite: HBoxContainer, expand_qr: Callable) -> void:
	name = "RoomTicket"
	add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 16, 0, 10))
	invite.reparent(self, false)
	invite.add_theme_constant_override("separation", 8)
	_enlarge = UI.button("", expand_qr, "Quiet", 90)
	_enlarge.name = "OpenQR"
	_enlarge.tooltip_text = "Open the larger invite QR"
	_enlarge.accessibility_name = _enlarge.tooltip_text
	_enlarge.custom_minimum_size.x = 90
	_enlarge.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	invite.add_child(_enlarge)
	invite.move_child(_enlarge, 0)
	_qr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_qr.mouse_filter = MOUSE_FILTER_IGNORE
	_enlarge.add_child(_qr)
	_qr.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var fields: VBoxContainer = invite.get_node("Code")
	fields.alignment = BoxContainer.ALIGNMENT_CENTER
	fields.add_theme_constant_override("separation", -2)
	_caption = fields.get_node("Label")
	_caption.add_theme_font_size_override("font_size", 15)
	_caption.add_theme_color_override("font_color", UI.MINT)
	_code = fields.get_node("RoomCode")
	_code.add_theme_color_override("font_color", UI.PAPER)
	_code.add_theme_font_size_override("font_size", 31)
	for button in [invite.get_node("Copy"), invite.get_node("Leave")]:
		button.custom_minimum_size = Vector2(73, 48)
		button.add_theme_font_size_override("font_size", 17)
	invite.get_node("Copy").icon = null


func clear() -> void:
	_last_code = ""
	_code.text = ""
	_qr.texture = null


func refresh(code: String, listed: bool, locked: bool) -> void:
	_caption.text = "PUBLIC ROOM" if listed else "PRIVATE ROOM"
	_enlarge.disabled = locked
	_code.text = code
	if code == _last_code:
		return
	_last_code = code
	var invite := Social.invite(Endpoint.resolve(), code)
	_enlarge.visible = not invite.is_empty()
	_qr.texture = null if invite.is_empty() else ImageTexture.create_from_image(QR.new().image(invite))
