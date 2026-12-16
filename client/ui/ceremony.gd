extends HBoxContainer
## The receipt and animated podium share one tab even in a full Grand Prix.
const UI := preload("res://client/ui/widgets.gd")
const Stage := preload("res://client/ui/victory_stage.gd")
var _rows: Array
var _selected := 0
var _page := UI.column(7)
var _name: HBoxContainer
var _scene := Stage.new()


func populate(claims: Array, mine: int, finishers: Array) -> void:
	name = "Ceremony"
	_rows = claims
	_selected = maxi(0, claims.find_custom(func(row): return row.id == mine))
	add_theme_constant_override("separation", 14)
	_scene.rows = finishers.slice(0, 3)
	_scene.custom_minimum_size.y = 286
	_scene.size_flags_stretch_ratio = 1.16
	add_child(UI.expand(_scene))
	var receipt := PanelContainer.new()
	receipt.add_theme_stylebox_override("panel", UI.shape(UI.SOFT, 17, 0, 17))
	add_child(UI.expand(receipt))
	var col := UI.column(10)
	receipt.add_child(col)
	_name = UI.arrows("", _change.bind(-1), _change.bind(1), 19)
	for side in ["Previous", "Next"]:
		_name.get_node(side).add_theme_stylebox_override("normal", UI.shape(UI.PAPER, 11))
	col.add_child(_name)
	col.add_child(_page)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	_change(0)


func _change(amount: int) -> void:
	_selected = posmod(_selected + amount, _rows.size())
	var claim: Dictionary = _rows[_selected]
	_name.get_node("Value").text = claim.name
	_name.get_node("Previous").disabled = _rows.size() == 1
	_name.get_node("Next").disabled = _rows.size() == 1
	UI.clear(_page)
	_page.add_child(UI.centered(UI.label("SLIMMY INSURANCE CO.", 20, true, UI.PURPLE)))
	_line("Rams   /   recoveries", "%d   /   %d" % [claim.hits, claim.recoveries])
	_line("Air   /   longest fall", "%d m   /   %d m" % [claim.air, claim.drop])
	_line("Most contact", _count(claim.opponent, claim.contacts))
	_line("Session rival", _count(claim.rival, claim.most))
	_line("Damage estimate", _price(claim.cost))
	var stamp := "CLAIM DENIED     ·     $0 PAID" if claim.cost else "NO CLAIM     ·     CLEAN SHEET"
	_page.add_child(UI.centered(UI.label(stamp, 18, true, Color("b5324e") if claim.cost else Color("177358"))))


func _count(who: String, count: int) -> String:
	return ("%s  × %d" % [who, count]) if count else who


func _price(cost: int) -> String:
	var amount := str(cost)
	for i in range(amount.length() - 3, 0, -3):
		amount = amount.insert(i, ",")
	return "$" + amount


func _line(title: String, value: String) -> void:
	var row := UI.row()
	row.add_child(UI.label(title, 17))
	var label := UI.label(value, 17, true)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(UI.expand(label))
	_page.add_child(row)
