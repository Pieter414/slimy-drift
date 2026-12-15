extends RefCounted
## Protocol v5. Options travel with a race, never with the car catalog.
const ICE := 1
const GRAVITY := 2
const BUMPER := 4
const TINY := 8
const GARAGE := 16
const DEATH := 32
const REVERSE := 64
const WEATHER := 128
const POINTS := [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
const DEFAULT := {"rounds": 1, "mods": 0, "bots": 0, "swap": false}
const TITLES := [
	"Black Ice", "Low Gravity", "Bumper Cars", "Tiny Trouble",
	"Random Garage", "Sudden Death", "Reverse Circuit", "Unstable Weather",
]


static func names(mods: int) -> PackedStringArray:
	var result := PackedStringArray()
	for i in TITLES.size():
		if mods & (1 << i):
			result.append(TITLES[i])
	return result
