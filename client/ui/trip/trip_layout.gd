extends RefCounted
## The map and its paper inserts share a fixed print area. Scale the whole
## surface to the canvas once, so taps, focus outlines and text stay aligned.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Garage := preload("res://client/ui/garage_browser.gd")
const Portrait := preload("res://client/ui/trip/trip_portrait.gd")
const PAGE := Vector2(1096, 668)
const WATER := Color("61deda")
const PLUM := Color("422578")
const FAINT := Color("d7cfe9")
const CARD_ATLAS := preload("res://client/ui/art/car_cards.webp")


static func place(parent: Control, child: Control, box: Rect2) -> void:
	child.position = box.position
	child.size = box.size
	if child is not Button:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(child)


static func paper(parent: Control, box: Rect2, color := UI.PAPER, radius := 20, border := 0) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.shape(color, radius, border))
	place(parent, panel, box)
	return panel


static func card(parent: Control, box: Rect2, color := UI.PAPER, radius := 22) -> Panel:
	paper(parent, Rect2(box.position + Vector2(0, 6), box.size), UI.NIGHT, radius)
	return paper(parent, box, color, radius, 4)


static func text(parent: Control, box: Rect2, value: String, points := 20, ink := UI.INK,
		bold := true, center := false) -> Label:
	var line := UI.label("", points, bold, ink)
	line.clip_text = true
	if center:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(parent, line, box)
	update(line, value, points)
	return line


## Keep long translated captions in their own lane without stretching a card.
static func update(line: Label, value: String, points: int) -> void:
	line.text = value
	var font := line.get_theme_font("font")
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var pixels := mini(points, floori(points * maxf(1., line.size.x - 1.) / maxf(1., width)))
	line.add_theme_font_size_override("font_size", maxi(14, pixels))


static func paragraph(parent: Control, box: Rect2, value: String, points := 19,
		ink := UI.INK, bold := false) -> Label:
	var line := UI.label("", points, bold, ink)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_constant_override("line_spacing", 0)
	place(parent, line, box)
	line.text = value
	var pixels := points
	while line.get_combined_minimum_size().y > box.size.y and pixels > 15:
		pixels -= 1
		line.add_theme_font_size_override("font_size", pixels)
	line.size = box.size
	return line


static func button(parent: Control, box: Rect2, id: String, title: String, action: Callable,
		skin := "Quiet", icon := "", points := 19) -> Button:
	var item := UI.button(title, action, skin, int(box.size.y))
	item.name = id
	item.add_theme_font_size_override("font_size", points)
	if icon:
		UI.symbol(item, icon, UI.PAPER if skin == "" else UI.INK)
		if title.is_empty():
			item.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(parent, item, box)
	return item


static func image(parent: Control, box: Rect2, texture: Texture2D,
		cover := false, tint := Color.WHITE) -> TextureRect:
	var item := TextureRect.new()
	item.texture = texture
	item.modulate = tint
	item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(parent, item, box)
	return item


static func car_photo(id: String) -> AtlasTexture:
	var index := Data.cars.keys().find(id)
	var picture := AtlasTexture.new()
	picture.atlas = CARD_ATLAS
	picture.filter_clip = true
	var at := Vector2(index % Garage.COLUMNS, floori(float(index) / Garage.COLUMNS))
	picture.region = Rect2(at * Garage.TILE, Garage.TILE)
	return picture


static func photo(track: String) -> Texture2D:
	return load("res://client/world/previews/%s.png" % track) as Texture2D


static func portrait(parent: Control, box: Rect2, who: String, chapter: int) -> Portrait:
	var avatar := Portrait.new()
	avatar.present(who, chapter)
	place(parent, avatar, box)
	return avatar


static func arrow(parent: Control, at: Vector2, heading: String, callback: Callable, left: bool) -> Button:
	var item := button(parent, Rect2(at, Vector2(54, 52)), "Previous" if left else "Next",
		"‹" if left else "›", callback, "Quiet", "", 32)
	item.accessibility_name = heading
	item.tooltip_text = heading
	return item
