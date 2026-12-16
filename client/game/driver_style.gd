extends RefCounted
## JSON numbers carry integers up to 2^53−1 exactly. Keep every v5–7 style
## (including reserved horn codes) intact. Bit 52 switches the horn field
## to a second bank starting immediately after the last v7 model.
const MAX_STYLE := (1 << 53) - 1
const HORN_BANK := 1 << 52
const SECOND_BANK_START := 41
const STICKER_BITS := (3 << 10) | (31 << 47)
const FIELDS := {
	"hat": [0, 7], "face": [3, 3], "glasses": [5, 3],
	"livery": [7, 7], "decal": [10, 3], "number": [12, 127],
	"smoke": [19, 7], "skid": [22, 7], "horn": [25, 63],
	"kit": [31, 3], "wing": [33, 3], "rim": [35, 3],
	"first": [37, 31], "second": [42, 31], "move_x": [47, 7], "move_y": [50, 3],
}
const CAPTIONS := {
	"hat": "Hat", "face": "Face", "glasses": "Glasses",
	"livery": "Livery", "decal": "Decal", "number": "Race no.",
	"smoke": "Smoke", "skid": "Skid marks", "horn": "Horn",
	"kit": "Body kit", "wing": "Spoiler", "rim": "Wheels",
	"first": "Initial 1", "second": "Initial 2", "move_x": "Across", "move_y": "Height",
}
const INITIALS := " ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const TINTS := [
	Color.WHITE, Color("32f7c5"), Color("2294ff"), Color("ff3866"),
	Color("f8ff49"), Color("a75eff"), Color("ff8b32"), Color("fd73ea"),
]
const COLORS := ["Stock", "Mint", "Lagoon", "Cherry", "Electric", "Ube", "Mango", "Guava"]
const HORNS := [
	"", "grt", "sprint", "tofu", "comet", "bison", "rocket", "papaya", "zed",
	"pony", "derby", "winch", "pip", "skiff", "sting",
	"rsr", "bull", "soup", "brick", "peel", "cart", "bus", "fork", "sundae", "chair",
	"civic", "rotary", "rally", "evo", "bug", "firenza", "banso", "safari",
	"bajaj", "medic", "loo", "fridge", "trans", "metro", "angkot", "flint",
	"avanzo", "xania", "innoy", "paje", "fort", "brio", "panther", "oleng", "odong", "becak",
	"cyber", "egg", "rice", "rover", "fit", "plow", "digger", "carpet", "coffin", "desk",
]
const CHOICES := {
	"hat": ["Original", "Pit cap", "Sailor", "Cowboy", "Hard hat", "Chef", "Orbit", "Crown"],
	"face": ["Smile", "Oops", "Fierce", "Hearts"],
	"glasses": ["None", "Rounds", "Shades", "Visor"],
	"livery": ["Factory", "Twin stripes", "Checkers", "Waves", "Speed lines", "Pulse", "Prism", "Gold rush"],
	"decal": ["None", "Star", "Bolt", "Bloom"],
	"smoke": COLORS, "skid": COLORS, "horn": HORNS,
	"kit": ["Factory", "Splitters", "Gravel", "Afterglow"],
	"wing": ["Factory", "Tail lip", "Rally", "Twin deck"],
	"rim": ["Factory", "Turbofan", "Sunburst", "Meteor"],
	"first": INITIALS, "second": INITIALS,
	"move_x": ["Centre", "+1", "+2", "+3", "+4", "−3", "−2", "−1"],
	"move_y": ["Centre", "+1", "+2", "−1"],
}


static func count(slot: String) -> int:
	if slot in ["first", "second"]:
		return INITIALS.length()
	return 100 if slot == "number" else CHOICES[slot].size()


static func read(style: int, slot: String) -> int:
	if style < 0 or style > MAX_STYLE:
		return 0
	var field: Array = FIELDS[slot]
	var index: int = (style >> field[0]) & field[1]
	if slot == "horn":
		if style & HORN_BANK:
			index += SECOND_BANK_START
		elif index > 24:
			index = index - 7 if index >= 32 and index <= 47 else 0
	# Reserved number and horn values render as stock.
	return index if index < count(slot) else 0


static func replace(style: int, slot: String, index: int) -> int:
	var field: Array = FIELDS[slot]
	if index < 0 or index >= count(slot):
		index = 0
	if slot == "horn":
		style &= ~HORN_BANK
		if index >= SECOND_BANK_START:
			style |= HORN_BANK
			index -= SECOND_BANK_START
		elif index > 24:
			index += 7
	return (style & MAX_STYLE & ~(field[1] << field[0])) | (index << field[0])


static func horn(model: String, style: int) -> String:
	var index := read(style, "horn")
	return HORNS[index] if index else model


static func plate(style: int) -> String:
	var first := INITIALS[read(style, "first")]
	var second := INITIALS[read(style, "second")]
	var prefix := (first + second).strip_edges()
	return "" if prefix.is_empty() else prefix + "%02d" % read(style, "number")


static func offset(style: int) -> Vector2:
	var x := read(style, "move_x")
	var y := read(style, "move_y")
	return Vector2(x if x <= 4 else x - 8, y if y <= 2 else y - 4)
