extends VBoxContainer
## Compact pages keep every stat, reward and result reachable by gamepad.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Style := preload("res://client/game/driver_style.gd")
const Career := preload("res://client/game/career.gd")
const PER_PAGE := 4
var _career: Career
var _tab := 0
var _page := 0
var _pages := 1
var _cards := UI.column(8)
var _pager: HBoxContainer


func open(tab: int) -> void:
	name = "CareerPanel"
	add_theme_constant_override("separation", 12)
	_career = Profile.career
	_tab = tab
	match tab:
		0:
			_pages = 3 + maxi(0, Profile.crews.rows.size() - 1)
		1:
			_pages = ceili(float(Career.REWARDS.size()) / PER_PAGE)
		2:
			_pages = maxi(1, ceili(float(_career.history.size()) / PER_PAGE))
		3:
			_pages = 3
	_cards.custom_minimum_size = Vector2(0, 334)
	add_child(_cards)
	_pager = UI.arrows("", _step.bind(-1), _step.bind(1), 19)
	_pager.name = "Pager"
	for id in ["Previous", "Next"]:
		_pager.get_node(id).disabled = _pages < 2
	add_child(_pager)
	_step(0)


func _step(direction: int) -> void:
	_page = posmod(_page + direction, _pages)
	_pager.get_node("Value").text = "%d  /  %d" % [_page + 1, _pages]
	UI.clear(_cards)
	match _tab:
		0: _stats()
		1: _rewards()
		2: _results()
		3: _goals()


func _heading(caption: String) -> void:
	_cards.add_child(UI.centered(UI.label(caption, 20, true, UI.PURPLE)))


func _card(tint := UI.SOFT) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.shape(tint, 16, 0, 8))
	_cards.add_child(panel)
	var lines := UI.column(1)
	panel.add_child(lines)
	return lines


func _line(title: String, value: String, bold := false) -> HBoxContainer:
	var row := UI.row(6)
	var pixels := 18 if bold else 16
	var caption := UI.label(title, pixels, bold)
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(UI.expand(caption))
	row.add_child(UI.label(value, pixels, true, UI.PURPLE if bold else UI.INK))
	return row


func _stats() -> void:
	var s := _career.totals
	var stats: Array
	if _page >= 2:
		_crew_page()
		return
	if _page == 0:
		_heading("On the grid")
		stats = [
			["Races", s.races, "Finishes", s.finishes],
			["Wins", s.wins, "Podiums", s.podiums],
			["Clean finishes", s.clean, "Online finishes", s.online],
			["Laps", s.laps, "Circuits finished", "%d / %d" % [s.tracks, Data.tracks.size()]],
		]
	else:
		_heading("Behind the wheel")
		stats = [
			["Drift points", s.drift, "Longest slide", _seconds(s.drift_ms)],
			["Airtime", _seconds(s.airtime_ms), "Biggest comeback", "+%d" % s.comeback],
			["Hits", s.hits, "Recoveries", s.recoveries],
			["Honks", s.honks, "Cars raced to the line", "%d / %d" % [s.models, Data.cars.size()]],
		]
	for values: Array in stats:
		var card := _card()
		card.add_child(_line(values[0], str(values[1]), true))
		card.add_child(_line(values[2], str(values[3])))


func _crew_page() -> void:
	const Journal := preload("res://client/game/crew_book.gd")
	var rows: Array = Profile.crews.rows
	if rows.is_empty():
		_heading("Crew Book")
		for tip in ["Share a car online or in desktop Local play.", "Finish together to collect crew badges.", "Crew stats match display names on this profile.", "Names can change. This is a keepsake, not an ID."]:
			_card().add_child(_line(tip, ""))
		return
	var entry: Dictionary = rows[_page - 2]
	var card := _card(UI.HONEY)
	card.add_child(_line(" + ".join(entry.names), "%d%% in sync" % Journal.rating(entry), true))
	card.add_child(_line("%d races    ·    %d wins" % [entry.races, entry.wins], "%d clean" % entry.clean))
	card = _card()
	card.add_child(_line("Drift  %d   ·   Air  %.1f s" % [entry.drift, entry.airtime_ms * .001], "%d resets" % entry.recoveries))
	for award in Journal.AWARDS:
		var got: bool = entry[award[2]] >= award[3]
		card.add_child(_line(award[0], "Earned" if got else award[1], got))
	_cards.add_child(UI.centered(UI.label("Saved by display name on this profile", 15, false, UI.SUBTLE)))
	var forget := UI.button("Forget this crew", func(): pass, "Quiet", 44)
	forget.add_theme_font_size_override("font_size", 17)
	forget.pressed.connect(func():
		if not forget.get_meta("confirmed", false):
			forget.set_meta("confirmed", true)
			forget.text = "Press again to clear these stats"
			return
		Profile.crews.rows.erase(entry)
		Profile.save()
		_pages = 3 + maxi(0, rows.size() - 1)
		_page = mini(_page, _pages - 1)
		_pager.get_node("Previous").grab_focus()
		_step(0)
	)
	_cards.add_child(forget)


func _seconds(ms: int) -> String:
	return "%.2f s" % (ms / 1000.)


func _rewards() -> void:
	var earned := Career.REWARDS.filter(_career.earned).size()
	_heading("%d of %d rewards earned" % [earned, Career.REWARDS.size()])
	var first := _page * PER_PAGE
	for reward: Dictionary in Career.REWARDS.slice(first, first + PER_PAGE):
		var done := _career.earned(reward)
		var card := _card(UI.MINT.lightened(.51) if done else UI.SOFT)
		var item: String = Style.CHOICES[reward.slot][reward.item]
		card.add_child(_line(reward.title, item + " · " + Style.CAPTIONS[reward.slot], true))
		var progress := _career.count(reward)
		var target: int = reward.target
		var status := "%d / %d" % [progress, target]
		if reward.key == "airtime_ms":
			status = "%.1f / 10" % (progress / 1000.)
		card.add_child(_line(reward.goal, "Earned" if done else status))


func _goals() -> void:
	var progress := _career.progress
	if _page == 0:
		_heading("Driver level %d" % _career.level())
		var xp := _career.xp()
		var level_xp := Career.Progression.LEVEL_XP
		var need := level_xp - xp % level_xp
		var level := _card(UI.HONEY.lightened(.53))
		level.add_child(_line("Lifetime XP", str(xp), true))
		level.add_child(_line("Next level", "%d XP left" % need))
		for i in 2:
			var task := progress.task(i)
			var done: bool = task.progress == task.target
			var card := _card(UI.MINT.lightened(.54) if done else UI.SOFT)
			card.add_child(_line("Weekly" if i else "Daily", "+%d XP" % task.bonus, true))
			var amount := "%d / %d" % [task.progress, task.target]
			card.add_child(_line(task.goal, "Complete" if done else amount))
		_cards.add_child(UI.centered(UI.label("Resets at 00:00 UTC, weekly on Monday.", 16)))
	elif _page == 1:
		var id: String = Profile.model
		_heading("Mastery  ·  " + Data.cars[id].name)
		var row := progress.mastery(id)
		var goals := ["Finish races", "Score drift points", "Finish without a recovery"]
		for i in goals.size():
			var target: int = Career.Progression.MASTERY[i]
			var done: bool = row[i] == target
			var card := _card(UI.MINT.lightened(.54) if done else UI.SOFT)
			card.add_child(_line(goals[i], "%d / %d" % [row[i], target], true))
		var prize := _card(UI.HONEY.lightened(.46))
		prize.add_child(_line("Meteor wheels", "+%d XP" % Career.Progression.MASTERY_XP, true))
		prize.add_child(_line("Cars mastered", "%d / %d" % [progress.completed(), Data.cars.size()]))
		_cards.add_child(UI.centered(UI.label("Master each car to unlock its wheels.", 16)))
	else:
		_heading("Achievements")
		var s := _career.totals
		var badges := [
			["Climb back", "Gain 4 positions", s.comeback, 4],
			["Road trip", "Finish on 12 circuits", s.tracks, 12],
			["Brass section", "Honk 50 times", s.honks, 50],
			["Mechanic", "Master 5 cars", progress.completed(), 5],
		]
		for badge in badges:
			var done: bool = badge[2] >= badge[3]
			var card := _card(UI.MINT.lightened(.54) if done else UI.SOFT)
			card.add_child(_line(badge[0], "Earned" if done else "%d / %d" % [badge[2], badge[3]], true))
			card.add_child(UI.label(badge[1], 16))


func _results() -> void:
	_heading("Most recent races")
	if _career.history.is_empty():
		_cards.alignment = BoxContainer.ALIGNMENT_CENTER
		_cards.add_child(UI.centered(UI.label("Your first result will appear here.", 18)))
		return
	var first := _page * PER_PAGE
	for entry: Dictionary in _career.history.slice(first, first + PER_PAGE):
		var card := _card(UI.HONEY.lightened(.46) if entry.place == 1 and entry.grid > 1 and entry.time_ms > 0 else UI.SOFT)
		var result := Data.format_time(entry.time_ms)
		if entry.grid > 1 and entry.time_ms > 0:
			result = "#%d/%d   %s" % [entry.place, entry.grid, result]
		card.add_child(_line(Data.tracks[entry.track].name, result, true))
		var mode: String = entry.mode
		if mode.is_empty():
			mode = "Online" if entry.online else "Solo"
		var count := "%d lap%s" % [entry.laps, "" if entry.laps == 1 else "s"]
		card.add_child(_line("%s  ·  %s  ·  %s" % [Data.cars[entry.car].name, count, mode], entry.date.left(10)))
