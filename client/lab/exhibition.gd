extends "res://client/game/series.gd"
## One unranked Circuit heat. The loader and the simulation use the same complete roster.
const Policy := preload("res://client/lab/policy.gd")
enum Mode { DUEL, PRO, BOTH, WATCH }
enum Seat { YOU, BOT, PRO }
const GRIDS := [
	[Seat.YOU, Seat.BOT],
	[Seat.YOU, Seat.PRO],
	[Seat.YOU, Seat.BOT, Seat.PRO],
	[Seat.BOT, Seat.PRO],
]
const PAINTS := [0, 2, 1]
const LANES := ["Left", "Right", "Back"]


class Draft:
	var track := "tide"
	var reverse := false
	var mode := Mode.WATCH
	var models: Array[String] = ["grt", "grt", "grt"]
	var policy := Policy.new()
	var pace := true
	var swapped := false

	func grid() -> Array:
		return GRIDS[mode]

	func label(seat: int) -> String:
		return ["You", policy.label(), "Pro"][seat]

	func slots() -> String:
		if mode == Mode.BOTH:
			return "210" if swapped else "120"
		return "10" if swapped else "01"


var local_id: int
var bot_id: int
var policy: Policy
var pace: bool
var previous_ms: Dictionary[int, int]


func _init(draft: Draft, other_lane_ms: Dictionary[int, int] = {}) -> void:
	local_id = draft.grid().find(Seat.YOU) + 1
	bot_id = draft.grid().find(Seat.BOT) + 1
	policy = draft.policy if bot_id else null
	pace = draft.pace
	previous_ms = other_lane_ms
	var roster: Array[Dictionary] = []
	for seat: int in draft.grid():
		roster.append({"id": roster.size() + 1, "name": draft.label(seat), "paint": PAINTS[seat],
			"car": draft.models[seat], "online": true})
	super({
		"track": draft.track, "drivers": roster, "devices": [], "bots": 0, "level": 1, "adaptive": false,
		"event": "", "mods": Rules.REVERSE if draft.reverse else 0, "rounds": 1, "laps": 1,
		"start_rules": {"order": "custom", "slots": draft.slots(), "grace": -1},
	})
