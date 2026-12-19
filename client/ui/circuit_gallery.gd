extends "res://client/ui/gallery.gd"
## A route is a draft until Select. Direction is a rule for the whole series.
## Votes and individual championship rounds therefore pick only a circuit.
signal selected(id: String, reverse: bool)
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const Advice := preload("res://client/help/course_tips.gd")
const Postcard := preload("res://client/ui/circuit_postcard.gd")
const SORTS := ["Tour order", "Name A–Z", "Shortest first", "Most jumps", "Most elevation", "Most hazards"]
const LEVELS := ["Beginner", "Sport", "Hard", "Expert", "Master", "Workshop"]
const COLORS := [UI.MINT, Color("98ddff"), UI.HONEY, Color("ffb578"), Color("ff97ba"), Color("d7beff")]
var editable := true
var _vote := false
var _plan := false
var _reverse := false
var _locked := ""
var _laps := 1
var _event := ""
var _duration := 0
var _cards := {}
var _song := ""
var _art := Postcard.new()
var _metrics: Array[Label] = []
var _record := UI.centered(UI.label("", 17, true, UI.MINT))
var _tip := UI.label("", 17, false, MUTED)
var _direction := UI.button("", _flip, "Quiet", 49)
var _play := UI.button("Flyover", _fly, "Quiet", 49)
var _listen := UI.button("Music", _music, "Quiet", 49)


func open(id: String, laps: int, options: Dictionary, can_pick := true, vote := false, plan := false) -> void:
	name = "CircuitGallery"
	editable = can_pick
	_vote = vote
	_plan = plan
	_laps = laps
	_event = options.get("event", "")
	_duration = options.get("start_rules", {}).get("duration", Events.DURATIONS.get(_event, 0))
	_reverse = bool(int(options.get("mods", 0)) & Rules.REVERSE)
	if vote:
		_locked = "Voting changes the circuit only."
	elif plan:
		_locked = "Set direction in Race rules for the whole series."
	elif not editable:
		_locked = "The host chooses the direction."
	else:
		var events: Array = [_event] + options.get("playlist", [])
		for event: String in events:
			if Events.blocked(event) & Rules.REVERSE:
				_locked = "%s needs a forward grid." % Events.title(event)
				_reverse = false
				break
	for key in Data.tracks:
		_index(key)
	if not vote and not plan and not catalog_only:
		if editable:
			for code in Profile.circuits:
				_index(code)
		if id not in _cards:
			_index(id)
	var groups := ["All circuits", "Beginner", "Sport", "Hard", "Expert", "Master", "With hazards"]
	if _cards.size() > Data.tracks.size():
		groups.append("Workshop")
	_start(id if id in _cards else _cards.keys().front(), "Circuit gallery", false, SORTS, groups)


func _index(id: String) -> void:
	var route := Data.route(id)
	if route.is_empty():
		return
	var high := -INF
	var low := INF
	for h: float in route.heights:
		high = maxf(high, h)
		low = minf(low, h)
	var jumps: int = route.ramps.size()
	# Difficulty follows the same progression as the racing guide.
	var level := clampi(jumps - 3, 0, 4) if id in Data.tracks else 5
	_cards[id] = {
		"title": route.name, "level": level, "km": route.distance * .001,
		"elevation": roundi(high - low), "jumps": jumps, "hazards": route.get("hazards", []).size(),
		"tag": Data.ROUTES.get(id, "Workshop"), "theme": route.get("theme", id),
	}


func _build_detail() -> void:
	_apply = UI.button("Select circuit", _pick, "Primary", 54)
	_detail.add_child(_art)
	var controls := UI.row(8)
	UI.symbol(_play, "play")
	UI.symbol(_listen, "audio")
	_direction.name = "Direction"
	_direction.disabled = not _locked.is_empty()
	_direction.tooltip_text = _locked if _locked else "Change Reverse Circuit for the whole race or series."
	for button: Button in [_play, _listen, _direction]:
		button.add_theme_font_size_override("font_size", 18)
		controls.add_child(UI.expand(button))
	_detail.add_child(controls)
	var stats := UI.row(4)
	for label in ["Distance", "Elevation", "Jumps", "Hazards"]:
		var block := UI.column(0)
		var value := UI.centered(UI.label("", 20, true, UI.PAPER))
		block.add_child(value)
		var accent: Color = {"Jumps": UI.HONEY, "Hazards": Color("ff98a7")}.get(label, MUTED)
		block.add_child(UI.centered(UI.label(label, 16, false, accent)))
		stats.add_child(UI.expand(block))
		_metrics.append(value)
	_detail.add_child(stats)
	_record.clip_text = true
	_detail.add_child(_record)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size.y = 76.
	_detail.add_child(_tip)
	_apply.name = "SelectCircuit"
	if not editable:
		_apply.text = "Back to room"
	elif _vote:
		_apply.text = "Vote for circuit"
	elif _plan:
		_apply.text = "Use for this round"
	_detail.add_child(_apply)


func _catalog() -> Array:
	return _cards.keys()


func _matches(id: String, group: int) -> bool:
	if group == 6:
		return _cards[id].hazards > 0
	if group == 7:
		return _cards[id].level == 5
	return group == 0 or _cards[id].level == group - 1


func _keywords(id: String) -> String:
	var item: Dictionary = _cards[id]
	return " ".join([item.title, item.tag, LEVELS[item.level], item.theme, Advice.TIPS.get(id, "")])


func _before(a: String, b: String) -> bool:
	var left: Dictionary = _cards[a]
	var right: Dictionary = _cards[b]
	var field: String = ["", "title", "km", "jumps", "elevation", "hazards"][_order]
	if field == "title" or left[field] == right[field]:
		return left.title.naturalnocasecmp_to(right.title) < 0
	return left.km < right.km if field == "km" else left[field] > right[field]


func _tile(id: String) -> Tile:
	var item: Dictionary = _cards[id]
	return Tile.new(id, item.title, Data.preview(id), false, LEVELS[item.level], COLORS[item.level])


func _show_detail(id: String) -> void:
	_stop_music()
	_play.text = "Flyover"
	UI.symbol(_play, "play")
	var empty := id.is_empty()
	_play.get_parent().visible = not empty
	_metrics[0].get_parent().get_parent().visible = not empty
	_record.visible = not empty
	_apply.disabled = empty and editable
	if empty:
		_art.show_track({})
		_title.text = "No circuit selected"
		_subtitle.text = ""
		_tip.text = ""
		return
	var card: Dictionary = _cards[id]
	_title.text = card.title
	_subtitle.text = "%s   ·   %s" % [LEVELS[card.level], card.tag]
	_direction.text = "Reverse" if _reverse else "Forward"
	UI.symbol(_direction, "back" if _reverse else "arrow")
	_direction.theme_type_variation = "Primary" if _reverse else "Quiet"
	_art.show_track(Data.route(id, _reverse))
	_metrics[0].text = "%.2f km" % card.km
	_metrics[1].text = "%s m" % card.elevation
	_metrics[2].text = str(card.jumps)
	_metrics[3].text = str(card.hazards)
	_tip.text = Advice.TIPS.get(id, "Workshop layout. Play the flyover to see the custom road and jumps.")
	if Events.platform(_event):
		_tip.text = "This event uses a platform over the circuit. Normal lap and jump counts do not apply."
	_update_record()


func refresh() -> void:
	if _shown:
		_update_record()


func _update_record() -> void:
	if _song:
		_record.text = "Playing   ·   " + Sound.track_title(_song)
	elif catalog_only:
		_record.text = "Exhibition   ·   No lap records"
	elif Events.platform(_event):
		_record.text = Events.title(_event) + "   ·   %d s" % _duration
	elif _reverse:
		_record.text = "Reverse Circuit   ·   No lap records"
	else:
		var best := Profile.best_time(_shown, _laps)
		_record.text = "Time trial best   ·   %d %s   ·   %s" % [
			_laps, "lap" if _laps == 1 else "laps", Data.format_time(best) if best else "No time yet"]


func _flip() -> void:
	if not _locked and _shown:
		_reverse = not _reverse
		_show_detail(_shown)


func _fly() -> void:
	if _art._flight:
		_art.stop()
		_play.text = "Flyover"
		UI.symbol(_play, "play")
	elif _shown:
		_play.text = "End view"
		UI.symbol(_play, "close")
		_art.play()


func _music() -> void:
	if _song:
		_stop_music()
	elif _shown:
		_song = _cards[_shown].theme
		Sound.play_music(_song)
		_listen.text = "Stop"
		_listen.theme_type_variation = "Primary"
	_update_record()


func _stop_music() -> void:
	if _song:
		Sound.end_music_preview(_song)
		_song = ""
		_listen.text = "Music"
		_listen.theme_type_variation = "Quiet"


func _exit_tree() -> void:
	_stop_music()


func _pick() -> void:
	if not editable:
		back()
	elif _shown in _cards:
		_stop_music()
		selected.emit(_shown, _reverse)
