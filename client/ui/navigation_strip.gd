extends Control
## Shortcuts appear only after intentional keyboard or pad input. Keep
## them out of touch targets, the car viewport and device cutouts.
const UI := preload("res://client/ui/widgets.gd")
var _band := UI.row(16)
var _surface := PanelContainer.new()
var _card: Control
var _kind := ""


func attach(card: Control) -> void:
	_card = card
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_surface)
	var background := UI.shape(Color(UI.NIGHT, .92), 10, 0, 3)
	background.content_margin_left = 10
	background.content_margin_right = 10
	_surface.add_theme_stylebox_override("panel", background)
	_surface.add_child(_band)
	_card.item_rect_changed.connect(_place)
	_surface.minimum_size_changed.connect(_place)
	hide()


func display(kind: String, page: String) -> void:
	_kind = kind
	UI.clear(_band)
	if kind.is_empty():
		hide()
		return
	var pad := kind == "pad"
	_add("A" if pad else "Enter", "Select", UI.MINT)
	if page != "home":
		_add("B" if pad else "Esc", "Back", UI.CORAL)
	if page == "garage" or page == "book":
		_add("LB   RB" if pad else "PgUp   PgDn", "Cars" if page == "garage" else "Tabs", UI.PAPER)
	elif not pad:
		_add("F1", "Guide", UI.HONEY)
	elif page == "home":
		_add("D-pad", "Move", UI.HONEY)
	_place.call_deferred()


func _add(keys: String, action: String, color: Color) -> void:
	var item := UI.row(6)
	var legend := UI.centered(UI.label(keys, 14, true))
	legend.custom_minimum_size = Vector2(22, 22)
	var chip := UI.shape(color, 10 if keys.length() == 1 else 5)
	chip.content_margin_left = 6.
	chip.content_margin_right = 6.
	legend.add_theme_stylebox_override("normal", chip)
	item.add_child(legend)
	item.add_child(UI.label(action, 15, true, UI.PAPER))
	_band.add_child(item)


func _place() -> void:
	if _kind.is_empty() or not is_inside_tree():
		return
	var rect := _card.get_global_rect()
	_surface.reset_size()
	var at := Vector2(rect.get_center().x - _surface.size.x * .5, rect.end.y + 8.)
	var safe := Profile.safe_insets(self) - Vector4(0, 9, 0, 9)
	# On a short screen, fit above the card instead. Don't cover the UI.
	if at.y + _surface.size.y > get_viewport_rect().end.y - safe.w:
		at.y = rect.position.y - _surface.size.y - 7.
	visible = at.y >= safe.y and _surface.size.x <= rect.size.x
	_surface.global_position = at.round()
