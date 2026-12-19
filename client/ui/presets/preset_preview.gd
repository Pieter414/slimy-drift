extends RefCounted
## Resolve a local, couch or room preview without mutating the saved recipe.
const Presets := preload("res://client/game/race_presets.gd")
const Notes := preload("res://client/help/race_notes.gd")
const Data := Presets.Data
const Crew := Presets.Crew
const Plan := Presets.Plan
const Rules := Presets.Rules
const Events := Presets.Events
const StartRules := preload("res://client/game/start_rules.gd")


static func snapshot(config: Dictionary, mode: String) -> Dictionary:
	var options := config.duplicate()
	options.merge({"event": "", "schedule": []})
	options.mode = mode
	options.adaptive = options.get("adaptive_requested", options.adaptive)
	if options.get("playlist", []):
		options.event = options.playlist[0]
	return Presets.checked(Presets.Social.sanitize(options))


## The old GP slots contain courses and events, without race rules, cars
## or a preferred crew. Supply the smallest compatible set of rules.
static func from_plan(tracks: Array, plan: Dictionary) -> Dictionary:
	if tracks.size() not in [3, 5, 10] or (plan and not Plan.valid_saved(plan, tracks.size())):
		return {}
	var events: Array = plan.get("playlist", [])
	var settings := {"track": tracks[0], "schedule": tracks, "event": events[0] if events else "",
		"rounds": tracks.size(), "knockout": plan.get("knockout", false), "adaptive": true,
		"mode": "pairs" if "double" in events or "relay" in events else "classic",
		"mods": Rules.ARCADE if "journey" in events else 0, "bots": 3, "level": 1, "swap": false}
	if events and events.count(events[0]) < events.size():
		settings.playlist = events
	settings.laps = Rules.minimum_laps(settings)
	return Presets.checked(settings)


static func with_track(options: Dictionary, track: String) -> Dictionary:
	var result := options.duplicate(true)
	if result.schedule:
		if track not in Data.tracks:
			return {}
		result.schedule[0] = track
	result.track = track
	return Presets.checked(result)


static func shuffle(options: Dictionary, previous: String) -> Dictionary:
	var tracks := Data.tracks.keys()
	tracks.shuffle()
	if tracks[0] == previous:
		tracks.push_back(tracks.pop_front())
	var result := options.duplicate(true)
	if result.rounds > 1:
		result.schedule = tracks.slice(0, result.rounds)
	result.track = tracks[0]
	return Presets.checked(result)


static func resolve(source: Dictionary, context: Dictionary) -> Dictionary:
	var options := Presets.checked(source)
	var result := {"options": options, "block": "", "note": ""}
	if options.is_empty():
		result.block = "This setup is incomplete. Check the track, laps and race rules."
		return result
	var local: bool = context.scope == "local"
	var room: bool = context.scope == "room"
	var seats: int = context.seats
	var notes := PackedStringArray()
	var mode: String = options.mode
	if room and not context.host:
		result.block = "Only the host can change the race. You can still save or share it."
	elif room and options.has("start_rules") and not context.get("supports_start_rules", true):
		result.block = StartRules.UNSUPPORTED
	elif local and context.handheld:
		result.block = "Local play needs a desktop."
	elif room and context.split and mode != "classic":
		result.block = "Disconnect split-screen guests before switching to a shared car."
	elif not room and (Crew.guided(mode) or options.mods & (Rules.CREW_EXTRAS | Rules.BLIND_DRIVER)):
		result.block = "Invite a teammate in an online room to use these crew controls."
	elif local and mode == "classic" and mode != context.mode:
		# A normal race can also be driven with shared controls, provided
		# every leg allows them. Keep the chosen physical seat arrangement.
		mode = context.mode
		options.mode = mode
		if Presets.checked(options).is_empty():
			result.block = "Choose separate cars in Local play for these rules."
		else:
			notes.append("Using your shared car")
	elif not room and mode != context.mode:
		result.block = "Use %s in an online room or choose matching shared seats in Local play." % Crew.mode_name(mode)
	if result.block:
		return result
	var groups := Crew.sizes(mode, seats)
	if groups.is_empty():
		result.block = "%s fits up to %d players." % [Crew.mode_name(mode), Crew.capacity(mode)]
	elif (local or (room and context.split)) and Plan.includes_event(options, "seek"):
		result.block = "Hide and Seek needs a private screen for each player."
	elif options.mods & Rules.TELEPHONE and (seats < 3 or seats % 3):
		result.block = "Broken Telephone needs three people in each car."
	elif Plan.includes_event(options, "double") and (seats < 2 or seats % 2):
		result.block = "Double Trouble needs two people per car. Invite one more."
	elif seats < 2 and (Crew.guided(mode) or Plan.includes_event(options, "relay") or Rules.needs_crew(options)):
		result.block = "Invite a second driver to share the car. Bots drive their own cars."
	if result.block:
		return result
	if options.track not in Data.tracks:
		if room:
			notes.append("Shares the Workshop layout")
		elif options.track not in context.circuits:
			if context.circuits.size() >= 12:
				result.block = "Workshop is full. Keep your track or shuffle the route."
				return result
			notes.append("Adds this track to Workshop")
	var free := Crew.MAX_CARS - groups.size()
	if options.bots > free:
		notes.append("Grid fits %d of %d bots" % [free, options.bots])
		if not room:
			options.bots = free
	if groups.size() == 1 and options.bots == 0 and (Plan.needs_rival(options) != "" or (room and seats == 1)):
		notes.append("Adds a bot to race against")
		options.bots = 1
	result.note = "  ·  ".join(notes)
	return result


static func rules(options: Dictionary) -> String:
	var titles := Rules.names(options.mods)
	titles.append_array(StartRules.summary(options.get("start_rules", {})))
	if options.swap:
		titles.append("Hot Swap")
	return "  ·  ".join(titles) if titles else "Classic rules  ·  Cosmetic damage"


static func duration(options: Dictionary) -> String:
	var seconds := 0.
	for i in options.rounds:
		var event: String = options.playlist[i] if options.get("playlist", []) else options.event
		var limit := StartRules.seconds(options.get("start_rules", {}), event, options.laps)
		if event in Events.DURATIONS:
			seconds += limit
		else:
			# Approximate the moving time at 54 km/h. Unplanned GP rounds
			# use the opening circuit as a baseline until the next draw.
			var track: String = options.schedule[i] if options.schedule else options.track
			seconds += minf(limit, Data.route(track).distance * options.laps / 15.)
	return "~%d min" % maxi(1, roundi(seconds / 60.))


static func summary(options: Dictionary) -> String:
	var series := "%d lap%s" % [options.laps, "s" if options.laps > 1 else ""]
	if Events.platform(options.event):
		series = "%d sec" % StartRules.seconds(options.get("start_rules", {}), options.event, options.laps)
	if options.rounds > 1:
		series = "%s × %d" % ["Knockout" if options.get("knockout", false) else "GP", options.rounds]
	var rivals := "%d %s bot%s" % [options.bots, Presets.LEVELS[options.level], "" if options.bots == 1 else "s"]
	return "%s  ·  %s  ·  %s  ·  %s" % [Crew.mode_name(options.mode), series,
		rivals if options.bots else "No bots", duration(options)]


static func details(options: Dictionary, explain := false) -> String:
	var assist := "On with rivals" if options.adaptive else "Off"
	if Events.platform(options.event) and not options.get("playlist", []):
		assist = "Off in arenas"
	elif options.adaptive and (Plan.includes_event(options, "arena") or Plan.includes_event(options, "seek")):
		assist = "On with rivals outside arenas"
	var lines := PackedStringArray([summary(options), "Adaptive  " + assist, rules(options), ""])
	var settings: Dictionary = options.get("start_rules", {})
	if settings.get("order") == "custom":
		var slots := PackedStringArray()
		for slot in settings.slots:
			slots.append(str(int(slot) + 1))
		lines.append("Roster order from pole: " + ", ".join(slots))
	var events := PackedStringArray()
	for i in options.rounds:
		var event: String = options.playlist[i] if options.get("playlist", []) else options.event
		if event not in events:
			events.append(event)
		var track: String = options.schedule[i] if options.schedule else options.track
		var name := str(Data.route(track).name) if options.schedule or i == 0 else "Next draw"
		var length := "%d lap%s" % [options.laps, "s" if options.laps > 1 else ""]
		if event in Events.DURATIONS:
			length = "%d sec" % StartRules.seconds(settings, event, options.laps)
		elif settings.has("limit"):
			length += " in " + StartRules.clock(settings.limit)
		lines.append("%02d   %s  ·  %s  ·  %s" % [i + 1, name, Events.title(event), length])
	if explain:
		# Reuse the field guide explanations. A mixed GP can change the
		# objective every round even though its modifiers stay the same.
		if options.get("knockout", false):
			lines.append("\nKnockout\nThe top four by points race in the semifinals. Win your duel to reach the final.")
		for event in events:
			lines.append("\n%s\n%s" % [Events.title(event), Events.tip(event)])
		for i in Rules.TITLES.size():
			if options.mods & Rules.flag(i):
				lines.append("\n%s\n%s" % [Rules.TITLES[i], Notes.MODIFIER[i]])
		if options.swap:
			lines.append("\nHot Swap\nTrade controls at the start of each lap. Watch the labels for your next job.")
		if options.mods & Rules.DAMAGE_MASK:
			lines.append("\nRepairs\nStop on a mint pad by a ring for two seconds. Arenas have no service pads.")
	else:
		lines.append("\n" + Events.tip(options.event))
	return "\n".join(lines)
