extends RefCounted
## Protocol v6. Options travel with a race, never with the car catalog.
const ICE := 1
const GRAVITY := 2
const BUMPER := 4
const TINY := 8
const GARAGE := 16
const DEATH := 32
const REVERSE := 64
const WEATHER := 128
const NO_BRAKES := 256
const SHARED_FATE := 512
const GROWING := 1024
const RANDOM_STEERING := 2048
const EXPLOSIVE_HORN := 4096
const BLIND_DRIVER := 8192
const MUSICAL_CARS := 16384
const MISSING_WHEEL := 32768
const MAX_MODS := 2 * MISSING_WHEEL - 1
const DIRT_TICKS := 150
const DRAFT_TICKS := 90
const BLAST_COOLDOWN := 300
const FLIP_CYCLE := 18 * 60
const FLIP_LENGTH := 3 * 60
const POINTS := [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
const DEFAULT := {"rounds": 1, "mods": 0, "bots": 0, "swap": false}
const TITLES := [
	"Black Ice", "Low Gravity", "Bumper Cars", "Tiny Trouble",
	"Random Garage", "Sudden Death", "Reverse Circuit", "Unstable Weather",
	"No Brakes", "Shared Fate", "Growing Cars", "Random Steering",
	"Explosive Horn", "Blind Driver", "Musical Cars", "One Wheel Missing",
]


static func names(mods: int) -> PackedStringArray:
	var result := PackedStringArray()
	for i in TITLES.size():
		if mods & (1 << i):
			result.append(TITLES[i])
	return result


## Sparse wire fields default to idle. Keep the limits next to their rules,
## including the horn clock that persists through a recovery.
static func valid_state(car: Dictionary, tick: int) -> bool:
	for key in ["dirt", "draft", "blast_tick"]:
		var value: Variant = car.get(key, 0)
		var limit := DIRT_TICKS if key == "dirt" else (DRAFT_TICKS if key == "draft" else tick)
		if not (value is float or value is int) or not is_finite(value) or value < 0 or value > limit or value != int(value):
			return false
		car[key] = int(value)
	return true


## All drivers get the same three-second switch at a different instant in
## each block. Negative means elapsed ticks since the last inversion.
static func steering_clock(elapsed: int) -> int:
	var block := maxi(0, elapsed) / FLIP_CYCLE
	var start := 8 * 60 + (block * block * 71 + block * 241 + 137) % 360
	return start - maxi(0, elapsed) % FLIP_CYCLE


static func inverted(elapsed: int) -> bool:
	var until := steering_clock(elapsed)
	return until <= 0 and until > -FLIP_LENGTH


static func scale_for(mods: int, hits: int) -> float:
	return 1.0 + 0.10 * clampi(hits, 0, 5) if mods & GROWING else 1.0


## Original team order and lap are available to late spectators and stored
## replays. Never mutate the starting lineup or a user's garage selection.
static func model_index(index: int, count: int, lap: int, mods: int) -> int:
	return posmod(index + maxi(0, lap - 1), count) if mods & MUSICAL_CARS else index


static func status(state: Dictionary, tick: int, mods: int) -> String:
	if state.get("finish_ms", 0) != 0 or tick < 540:
		return ""
	if mods & RANDOM_STEERING:
		var until := steering_clock(tick - 540)
		if until > 0 and until <= 180:
			return "Steering flips in %d" % ceili(until / 60.0)
		if until <= 0 and until > -FLIP_LENGTH:
			return "Reversed!  %ds" % ceili((FLIP_LENGTH + until) / 60.0)
	if int(state.get("dirt", 0)) > 0:
		return "Dirty tires  %.1fs" % (state.dirt / 60.0)
	if int(state.get("draft", 0)) > 0:
		return "Slipstream  %d%%" % roundi(100.0 * state.draft / DRAFT_TICKS)
	if mods & EXPLOSIVE_HORN:
		var last := int(state.get("blast_tick", 0))
		var remaining := last + BLAST_COOLDOWN - tick
		return "Horn ready" if last == 0 or remaining <= 0 else "Horn  %ds" % ceili(remaining / 60.0)
	return ""
