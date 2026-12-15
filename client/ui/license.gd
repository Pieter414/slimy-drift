extends PanelContainer
## A compact, cosmetic reading of local career totals. Cards never
## participate in matchmaking, unlocks or server scoring.
const UI := preload("res://client/ui/widgets.gd")
const Mascot := preload("res://client/ui/art/mascot.svg")
const TITLES := ["Rookie", "Cone collector", "No insurance", "Slippery when wet",
	"Air mail", "Last of the late brakers", "Licensed menace", "Here for the horn"]
const COLORS := [UI.MINT, UI.HONEY, Color("ffaaaf"), Color("8dccff"), Color("ccb7ff")]
const PALETTE := ["Mint", "Custard", "Punch", "Sky", "Violet"]


func display(driver: String, card: Dictionary) -> void:
	UI.clear(self)
	var accent: Color = COLORS[card.color]
	var frame := UI.shape(UI.INK, 20, 3, 16)
	frame.border_color = accent
	add_theme_stylebox_override("panel", frame)
	var box := UI.column(8)
	add_child(box)
	var head := UI.row(12)
	var icon := TextureRect.new()
	icon.texture = Mascot
	icon.custom_minimum_size = Vector2(77, 52)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(icon)
	var nameplate := UI.column(0)
	nameplate.add_child(UI.label("SLIMMY   /   RACING LICENSE", 15, true, accent))
	var owner := UI.label(driver if driver else "You", 26, true, UI.PAPER)
	owner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	owner.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	nameplate.add_child(owner)
	head.add_child(UI.expand(nameplate))
	box.add_child(head)
	var title := UI.centered(UI.label(TITLES[card.title], 21, true))
	title.add_theme_stylebox_override("normal", UI.shape(accent, 10, 0, 5))
	box.add_child(title)
	var stats := UI.row(6)
	for label in ["Races", "Wins", "Rams"]:
		var field := UI.column(-2)
		var n := int(card[label.to_lower()])
		field.add_child(UI.centered(UI.label("%d" % n if n < 100000 else "%dk" % (n / 1000), 24, true, UI.PAPER)))
		field.add_child(UI.centered(UI.label(label, 15, false, accent)))
		stats.add_child(UI.expand(field))
	box.add_child(stats)
