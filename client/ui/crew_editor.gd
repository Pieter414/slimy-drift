extends CenterContainer
## A car's first seat supplies its model and paint. Swapping people keeps
## the controls in their seats. Swapping controls preserves everyone's share.
signal canceled
signal saved(assignments: Array)

const Rules := preload("res://client/game/rules.gd")
const Crew := preload("res://client/game/crew.gd")
const Data := preload("res://client/game/catalog.gd")
const UI := preload("res://client/ui/widgets.gd")

class Seat:
	var id: int
	var car: int
	var captain: bool
	var actions: Array[int] = []
	var buttons: Array[Button] = []

class Team:
	var seats: Array[Seat] = []
	var title := UI.label("", 20, true, UI.PURPLE)
	var swatch := Panel.new()
	var surface := UI.shape(UI.SOFT, 14, 0, 10)
	var model := UI.label("", 17, true)

var revision: int
var editable: bool
var _mode: String
var _mods := 0
var _relay := false
var _twin := false
var _people := {}
var _teams: Array[Team] = []
var _initial: Array
var _selected: Seat
var _column := 0  # First button is the driver's name.


func _ready() -> void:
	# Leave room for the full control names beside a 16-character driver name.
	var box := UI.STYLE.get_stylebox("panel", "PanelContainer").duplicate() as StyleBoxFlat
	box.set_content_margin_all(17)
	%Panel.add_theme_stylebox_override("panel", box)
	var heading: HBoxContainer = %Mode.get_parent()
	var content := heading.get_parent()
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UI.shape(UI.NIGHT, 15, 0, 11))
	content.add_child(banner)
	content.move_child(banner, 0)
	heading.reparent(banner, false)
	var icon := TextureRect.new()
	icon.texture = UI.icon("local")
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.custom_minimum_size.x = 40
	icon.modulate = UI.HONEY
	heading.add_child(icon)
	heading.move_child(icon, 0)
	heading.get_node("Title").add_theme_color_override("font_color", UI.PAPER)
	heading.get_node("Title").add_theme_font_size_override("font_size", 28)
	%Mode.add_theme_color_override("font_color", UI.MINT)
	%Hint.add_theme_font_size_override("font_size", 17)
	UI.symbol(%Cancel, "back")
	UI.symbol(%Save, "check")
	resized.connect(_fit)
	%Panel.minimum_size_changed.connect(_fit)
	%Cancel.pressed.connect(canceled.emit)
	%Save.pressed.connect(_save)


func _fit() -> void:
	if not is_inside_tree():
		return
	var safe: Vector4 = get_node("/root/Profile").safe_insets(self)
	var room := size - Vector2(safe.x + safe.z, safe.y + safe.w)
	if room.x <= 0. or room.y <= 0.:
		return
	%Panel.custom_minimum_size.x = 654. if _teams.size() == 1 else clampf(room.x - 18., 1054., 1248.)
	var required: Vector2 = %Panel.get_combined_minimum_size()
	if required.y <= 0.:
		return
	pivot_offset = size * .5
	scale = Vector2.ONE * minf(1., minf(room.x / required.x, room.y / required.y))


func open(players: Array, mode: String, version: int, host: bool, relay := false, twin := false, mods := 0) -> void:
	_mods = mods
	_relay = relay
	_twin = twin
	editable = host
	revision = version
	_mode = mode
	_selected = null
	_people.clear()
	_teams.clear()
	UI.clear(%Teams)
	for player in players:
		_people[player.id] = player
	for car in Crew.cars(players):
		_add_team(car)
	_initial = _assignments()
	%Mode.text = Crew.mode_name(mode)
	%Cancel.text = "Cancel" if host else "Done"
	%Save.visible = host
	var single := _teams.size() == 1
	%Teams.columns = 1 if single else 2
	%Hint.custom_minimum_size.y = 52 if single else 28
	%CrewScroll.scroll_vertical = 0
	%CrewScroll.custom_minimum_size.y = 248 if _teams.size() <= 2 else 414
	_fit()
	_display()
	show()


func update_people(players: Array) -> void:
	# A co-driver can change their personal car while the host edits a draft.
	# If they take the captain's seat, preview that new car immediately.
	for player in players:
		_people[player.id] = player
	_display()


func _add_team(car: Dictionary) -> void:
	var group := Team.new()
	var number := _teams.size() + 1
	_teams.append(group)
	var panel := PanelContainer.new()
	panel.name = "Car%d" % number
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", group.surface)
	%Teams.add_child(panel)
	var seats := UI.column(6)
	panel.add_child(seats)
	var header := UI.row(8)
	header.add_child(UI.expand(group.title))
	group.swatch.custom_minimum_size = Vector2(19, 19)
	group.swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(group.swatch)
	header.add_child(group.model)
	seats.add_child(header)
	var members: Array = car.members.duplicate()
	members.erase(car.id)
	members.push_front(car.id)
	for id: int in members:
		var seat := Seat.new()
		group.seats.append(seat)
		seat.id = id
		seat.car = number
		seat.captain = id == car.id
		var row := UI.row(6)
		seats.add_child(row)
		for bit in Crew.BITS:
			if _people[id].controls & bit:
				seat.actions.append(bit)
		var columns := 1 if _relay or _twin or _mods & Rules.SUPPORT or Crew.guided(_mode) else seat.actions.size() + 1
		for column in columns:
			var button := UI.button("", _pick.bind(seat, column), "Quiet", 54)
			button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			button.add_theme_font_size_override("font_size", 16)
			if column == 0:
				UI.expand(button)
				button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			else:
				button.custom_minimum_size.x = 92
			if column > 0:
				button.add_theme_stylebox_override("normal", UI.shape(Color.WHITE, 13))
			if not editable:
				button.add_theme_color_override("font_disabled_color", UI.INK)
				button.add_theme_stylebox_override("disabled", UI.shape(UI.SOFT if column == 0 else UI.PAPER, 15))
			seat.buttons.append(button)
			row.add_child(button)


func _pick(seat: Seat, column: int) -> void:
	if not editable:
		return
	if not _selected:
		_selected = seat
		_column = column
	# Selecting the highlighted choice a second time cancels the swap.
	elif _selected == seat:
		_selected = null
	elif column == 0 and _column == 0:
		var other := _selected.id
		_selected.id = seat.id
		seat.id = other
		_selected = null
	elif column > 0 and _column > 0 and seat.car == _selected.car:
		var other := _selected.actions[_column - 1]
		_selected.actions[_column - 1] = seat.actions[column - 1]
		seat.actions[column - 1] = other
		_selected = null
	_display()


func _display() -> void:
	if _mods & Rules.TELEPHONE and not _selected:
		%Hint.text = "The messenger relays calls to the driver, then takes the wheel at the next checkpoint."
	elif _mods & Rules.SUPPORT and not _selected:
		%Hint.text = "The captain drives. Swap seats to change the driver."
	elif _twin and not _selected:
		%Hint.text = "Both drivers have pedals. Swap names to change axles." if editable else "Both drivers have pedals."
	elif _relay and not _selected:
		%Hint.text = "The captain drives first. All controls pass every two rings." + (" Swap names to change captains." if editable else "")
	elif Crew.guided(_mode) and not _selected:
		%Hint.text = "The captain drives first. Pass the wheel and blindfold at each ring." + (" Swap names to change captains." if editable else "")
	elif not editable:
		%Hint.text = "Captains choose the cars. The host assigns seats and controls."
	elif not _selected:
		%Hint.text = "Swap two names to change seats, or trade two controls in the same car."
	elif _column == 0:
		%Hint.text = "Choose another name to switch seats with %s." % _people[_selected.id].name
	else:
		var action := Crew.label(_selected.actions[_column - 1])
		var car := _teams[_selected.car - 1].title.text
		%Hint.text = "Trade %s for a teammate’s control in %s." % [action, car]
	# The lobby numbers cars by captain ID. Keep the buttons in place while
	# previewing the order that will appear after a change of captain.
	var captains := _teams.map(func(group): return group.seats[0].id)
	captains.sort()
	for group in _teams:
		var captain: Dictionary = _people[group.seats[0].id]
		var local := group.seats.any(func(seat): return _people[seat.id].local)
		group.surface.bg_color = Color("d8f8ef") if local else UI.SOFT
		group.title.text = "Car %d" % (captains.find(captain.id) + 1)
		group.model.text = "%s · %s" % [Data.cars[captain.car].name, Data.PAINT_NAMES[captain.paint]]
		group.model.tooltip_text = group.model.text
		group.swatch.add_theme_stylebox_override("panel", UI.shape(Data.PAINTS[captain.paint], 10, 2))
		for seat in group.seats:
			_display_seat(seat)
	%Save.disabled = _selected != null or _assignments() == _initial


func _display_seat(seat: Seat) -> void:
	var person: String = _people[seat.id].name
	var role := "Captain" if seat.captain else "Co-driver"
	if _relay:
		role = "First driver" if seat.captain else "Relay driver"
	elif _twin:
		role = Crew.axle_label(Crew.FRONT_AXLE if seat.captain else Crew.REAR_AXLE)
	elif Crew.guided(_mode):
		role = "Blind driver · all controls" if seat.captain else "Navigator · call turns"
	var teammates := _teams[seat.car - 1].seats
	var special := Rules.support_role(_mods, seat.id, teammates[0].id, teammates.map(func(s): return s.id))
	if not special.is_empty():
		role = special
	if _people[seat.id].local:
		role = "You · " + role
	seat.buttons[0].add_theme_font_size_override("font_size", 15 if person.length() > 14 else 16)
	for i in seat.buttons.size():
		var button := seat.buttons[i]
		var picked := _selected == seat and i == _column
		button.text = person + "\n" + role if i == 0 else Crew.label(seat.actions[i - 1])
		button.tooltip_text = "%s · %s" % [person, role if i == 0 else button.text]
		button.accessibility_name = button.tooltip_text
		button.theme_type_variation = &"Primary" if picked else (&"" if i == 0 else &"Quiet")
		if i > 0:
			if picked:
				button.remove_theme_stylebox_override("normal")
			elif not button.has_theme_stylebox_override("normal"):
				button.add_theme_stylebox_override("normal", UI.shape(Color.WHITE, 13))
		var can_swap := not _selected or picked or (i == 0 and _column == 0)
		if _selected and _selected != seat and seat.car == _selected.car:
			can_swap = can_swap or (i > 0 and _column > 0)
		button.disabled = not editable or not can_swap
		button.focus_mode = FOCUS_NONE if button.disabled else FOCUS_ALL


func _assignments() -> Array[Dictionary]:
	var assignments: Array[Dictionary] = []
	for group in _teams:
		for seat in group.seats:
			var mask := 0
			for bit in seat.actions:
				mask |= bit
			assignments.append({"id": seat.id, "team": group.seats[0].id, "controls": mask})
	return assignments


func _save() -> void:
	var draft := _assignments()
	if editable and not %Save.disabled and Crew.valid(_mode, draft):
		saved.emit(draft)


func back() -> void:
	if _selected:
		_selected = null
		_display()
	else:
		canceled.emit()


func gamepad_default() -> Control:
	if _selected:
		return _selected.buttons[_column]
	return _teams[0].seats[0].buttons[0] if editable else %Cancel


func gamepad_cycle(direction: int) -> void:
	if not editable:
		%CrewScroll.scroll_vertical += direction * 190
		return
	if _selected and _column > 0:
		return
	var focus := get_viewport().gui_get_focus_owner()
	for group in _teams:
		for seat in group.seats:
			if focus in seat.buttons:
				var next := posmod(seat.car - 1 + direction, _teams.size())
				_teams[next].seats[0].buttons[0].grab_focus()
				return
	gamepad_default().grab_focus()
