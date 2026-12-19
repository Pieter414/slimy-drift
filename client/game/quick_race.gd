extends RefCounted
## Only a solo grid can be recalled. Rebuild its driver from the current garage.
## Use the same bounded rule validator as room presets, never an arbitrary
## driver dictionary, device, invitation, replay or unfinished championship.
const Preset := preload("res://client/network/social.gd")
const Plan := preload("res://client/game/cup_plan.gd")
const Rules := preload("res://client/game/rules.gd")
const Data := preload("res://client/game/catalog.gd")


static func read(source: Variant, custom: Array) -> Dictionary:
	if source is not Dictionary or source.get("mode") != "classic" or source.get("track") is not String:
		return {}
	if source.track not in Data.tracks and source.track not in custom:
		return {}
	var clean := Preset.sanitize(source)
	if clean.is_empty() or clean.laps < Rules.minimum_laps(clean):
		return {}
	if clean.bots == 0 and Plan.needs_rival(clean) != "":
		return {}
	return clean


static func capture(config: Dictionary, custom: Array) -> Dictionary:
	if config.has("story_id"):
		return {}
	if not config.get("devices", []).is_empty() or config.get("shared", false) or config.get("drill") or config.get("trial", false):
		return {}
	var draft := config.merged({"mode": "classic", "event": "", "schedule": []})
	draft.adaptive = config.get("adaptive_requested", config.adaptive)
	return read(draft, custom).duplicate(true)


static func options(source: Dictionary) -> Dictionary:
	var settings := Rules.DEFAULT.duplicate()
	for key in ["event", "mods", "rounds", "schedule", "playlist", "knockout", "start_rules"]:
		if source.has(key):
			settings[key] = source[key]
	return settings.duplicate(true)
