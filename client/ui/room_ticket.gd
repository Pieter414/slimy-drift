extends PanelContainer
## An invite can encode only the public Web URL or the six-character code.
## Generate the QR once per room, never on a ping, vote, wave or ready check.
const UI := preload("res://client/ui/widgets.gd")
const QR := preload("res://client/ui/invite_qr.gd")
const Social := preload("res://client/network/social.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
var listing: Button
var _qr := TextureRect.new()
var _enlarge: Button
var _caption: Label
var _code: Label
var _last_code := ""


func build(invite: HBoxContainer, expand_qr: Callable, change_listing: Callable) -> void:
	name = "RoomTicket"
	add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 16, 0, 10))
	invite.reparent(self, false)
	invite.add_theme_constant_override("separation", 6)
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
	_caption.accessibility_live = AccessibilityServer.LIVE_POLITE
	_code = fields.get_node("RoomCode")
	_code.add_theme_color_override("font_color", UI.PAPER)
	_code.clip_text = true
	_code.resized.connect(_fit_code)
	listing = UI.button("", change_listing, "Quiet", 48)
	listing.name = "RoomVisibility"
	listing.size_flags_horizontal = SIZE_SHRINK_BEGIN
	listing.add_theme_font_size_override("font_size", 17)
	listing.add_theme_constant_override("h_separation", 4)
	fields.add_child(listing)
	for button in [invite.get_node("Copy"), invite.get_node("Leave")]:
		button.custom_minimum_size = Vector2(73, 48)
		button.add_theme_font_size_override("font_size", 17)
	invite.get_node("Copy").icon = null


func _fit_code() -> void:
	# Six wide letters and the temporary “Copied” label must fit together.
	if _code.size.x <= 0 or _code.text.is_empty():
		return
	var font := _code.get_theme_font("font")
	var pixels := 28
	while pixels > 20 and font.get_string_size(_code.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > _code.size.x:
		pixels -= 1
	if pixels != _code.get_theme_font_size("font_size"):
		_code.add_theme_font_size_override("font_size", pixels)


func clear() -> void:
	_last_code = ""
	_code.text = ""
	_qr.texture = null
	listing.disabled = true


func refresh(locked: bool) -> void:
	var code := GameSession.room_code
	var listed := GameSession.listed
	_caption.text = "PUBLIC ROOM" if listed else "PRIVATE ROOM"
	if listed and GameSession.players.size() >= GameSession.capacity:
		_caption.text = "PUBLIC · FULL"
	listing.visible = GameSession.is_host()
	listing.disabled = locked or not listing.visible or GameSession.phase != "lobby"
	var action := "Make private" if listed else "Make public"
	if listing.text != action:
		listing.text = action
		UI.symbol(listing, "lock" if listed else "online")
	if listing.disabled:
		listing.tooltip_text = "Change visibility when back in the lobby."
	elif listed:
		listing.tooltip_text = "Hide this room from Find a room. The code still works."
	else:
		listing.tooltip_text = "Show your room code in Find a room when a seat is free."
	_enlarge.disabled = locked
	if code == _last_code:
		return
	_code.text = code
	_fit_code()
	_last_code = code
	var invite := Social.invite(Endpoint.resolve(), code)
	_enlarge.visible = not invite.is_empty()
	_qr.texture = null if invite.is_empty() else ImageTexture.create_from_image(QR.new().image(invite))
