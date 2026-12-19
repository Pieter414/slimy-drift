extends Control
## Voting, invitations and social pages keep a stable header and return target.
## The center container can be hidden while a full-screen gallery is on top.
signal canceled

const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Crew := preload("res://client/game/crew.gd")
const Rules := preload("res://client/game/rules.gd")
const PAGE_ICONS := {
	"RoomChat": "chat", "Friends": "friends", "Ballot": "vote", "RoomGarage": "garage",
	"PublicRooms": "online", "Invites": "qr", "GrandPrix": "cup", "EventPicker": "flag",
	"CornerPractice": "practice", "BotLab": "practice", "RoomListing": "online",
	"PrivacyPolicy": "lock", "Terms": "rules",
}

var content := UI.column(12)
var heading := UI.label("", 29, true, UI.PAPER)
var detail := UI.label("", 17, false, UI.MINT)
var close_button: Button
var _page_frame := CenterContainer.new()
var _sheet := PanelContainer.new()


func _ready() -> void:
	theme = UI.STYLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_page_frame)
	_page_frame.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_page_frame.add_child(_sheet)
	_sheet.add_child(content)
	var surface := UI.STYLE.get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	surface.set_content_margin_all(17)
	_sheet.add_theme_stylebox_override("panel", surface)
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 15, 0, 12))
	content.add_child(banner)
	var header := UI.row(13)
	banner.add_child(header)
	var icon := TextureRect.new()
	icon.custom_minimum_size.x = 37
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.modulate = UI.HONEY
	header.add_child(icon)
	var title := UI.column(0)
	title.add_child(heading)
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.accessibility_live = AccessibilityServer.LIVE_POLITE
	detail.mouse_filter = MOUSE_FILTER_PASS
	detail.mouse_entered.connect(func(): detail.tooltip_text = detail.text)
	title.add_child(detail)
	header.add_child(UI.expand(title))
	close_button = UI.symbol(UI.button("Back to room", back, "Quiet", 51), "back")
	close_button.add_theme_font_size_override("font_size", 18)
	close_button.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(close_button)
	_build()
	icon.texture = UI.icon(PAGE_ICONS.get(str(name), "local"))
	refresh()
	resized.connect(_fit_to_screen)
	_sheet.minimum_size_changed.connect(_fit_to_screen)
	_fit_to_screen()
	UI.focus(gamepad_default())


func _fit_to_screen() -> void:
	if not is_inside_tree():
		return
	var safe: Vector4 = get_node("/root/Profile").safe_insets(self)
	var room := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	if room.x <= 0. or room.y <= 0.:
		return
	_sheet.custom_minimum_size.x = clampf(room.x - 26., 990., 1180.)
	var required := _sheet.get_combined_minimum_size()
	if required.y <= 0.:
		return
	_page_frame.pivot_offset = size * .5
	_page_frame.scale = Vector2.ONE * minf(1., minf(room.x / required.x, room.y / required.y))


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
