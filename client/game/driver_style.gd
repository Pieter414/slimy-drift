extends RefCounted
## A car's loadout is a single 30-bit integer in saves, replays and protocol v6.
## Keep the bit offsets and horn IDs stable even when the catalog is reordered.
const MAX_STYLE := 0x3fffffff
const FIELDS := {
	"hat": [0, 7], "face": [3, 3], "glasses": [5, 3],
	"livery": [7, 7], "decal": [10, 3], "number": [12, 127],
	"smoke": [19, 7], "skid": [22, 7], "horn": [25, 31],
}
const CAPTIONS := {
	"hat": "Hat", "face": "Face", "glasses": "Glasses",
	"livery": "Livery", "decal": "Decal", "number": "Race no.",
	"smoke": "Smoke", "skid": "Skid marks", "horn": "Horn",
}
const TINTS := [
	Color.WHITE, Color("32f7c5"), Color("2294ff"), Color("ff3866"),
	Color("f8ff49"), Color("a75eff"), Color("ff8b32"), Color("fd73ea"),
]
const COLORS := ["Stock", "Mint", "Lagoon", "Cherry", "Electric", "Ube", "Mango", "Guava"]
const HORNS := [
	"", "grt", "sprint", "tofu", "comet", "bison", "rocket", "papaya", "zed",
	"pony", "derby", "winch", "pip", "skiff", "sting",
	"rsr", "bull", "soup", "brick", "peel", "cart", "bus", "fork", "sundae", "chair",
]
const CHOICES := {
	"hat": ["Original", "Pit cap", "Sailor", "Cowboy", "Hard hat", "Chef", "Orbit", "Crown"],
	"face": ["Smile", "Oops", "Fierce", "Hearts"],
	"glasses": ["None", "Rounds", "Shades", "Visor"],
	"livery": ["Factory", "Twin stripes", "Checkers", "Waves", "Speed lines", "Pulse", "Prism", "Gold rush"],
	"decal": ["None", "Star", "Bolt", "Bloom"],
	"smoke": COLORS, "skid": COLORS, "horn": HORNS,
}


static func count(slot: String) -> int:
	return 100 if slot == "number" else CHOICES[slot].size()


static func read(style: int, slot: String) -> int:
	if style < 0 or style > MAX_STYLE:
		return 0
	var field: Array = FIELDS[slot]
	var index: int = (style >> field[0]) & field[1]
	# Reserved number and horn values render as stock.
	return index if index < count(slot) else 0


static func replace(style: int, slot: String, index: int) -> int:
	var field: Array = FIELDS[slot]
	if index < 0 or index >= count(slot):
		index = 0
	return (style & MAX_STYLE & ~(field[1] << field[0])) | (index << field[0])


static func horn(model: String, style: int) -> String:
	var index := read(style, "horn")
	return HORNS[index] if index else model
