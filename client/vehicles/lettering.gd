extends RefCounted
## Hand-drawn five-column letters. The buses' destination boards and the
## four-glyph plates share these faces on every platform, even without fonts.
const Builder := preload("res://client/vehicles/mesh_builder.gd")
# Column bit 0 is the top row.
const GLYPHS := {
	"A": [126, 9, 9, 9, 126], "B": [127, 73, 73, 73, 54],
	"C": [62, 65, 65, 65, 34], "D": [127, 65, 65, 65, 62],
	"E": [127, 73, 73, 73, 65], "F": [127, 9, 9, 9, 1],
	"G": [62, 65, 73, 73, 122], "H": [127, 8, 8, 8, 127],
	"I": [0, 65, 127, 65, 0], "J": [32, 64, 65, 63, 1],
	"K": [127, 8, 20, 34, 65], "L": [127, 64, 64, 64, 64],
	"M": [127, 2, 12, 2, 127], "N": [127, 4, 8, 16, 127],
	"O": [62, 65, 65, 65, 62], "P": [127, 9, 9, 9, 6],
	"Q": [62, 65, 81, 33, 94], "R": [127, 9, 25, 41, 70],
	"S": [38, 73, 73, 73, 50], "T": [1, 1, 127, 1, 1],
	"U": [63, 64, 64, 64, 63], "V": [31, 32, 64, 32, 31],
	"W": [127, 32, 24, 32, 127], "X": [99, 20, 8, 20, 99],
	"Y": [3, 4, 120, 4, 3], "Z": [97, 81, 73, 69, 67],
	"0": [62, 81, 73, 69, 62], "1": [0, 66, 127, 64, 0],
	"2": [66, 97, 81, 73, 70], "3": [34, 65, 73, 73, 54],
	"4": [24, 20, 18, 127, 16], "5": [39, 69, 69, 69, 57],
	"6": [62, 73, 73, 73, 50], "7": [1, 113, 9, 5, 3],
	"8": [54, 73, 73, 73, 54], "9": [38, 73, 73, 73, 62],
}


static func draw(
	mesh: Builder, text: String, center: Vector3, size: float, ink: Color, facing := 1.
) -> void:
	var across := Vector3.RIGHT * size * facing
	var up := Vector3.UP * size
	var origin := center - across * (text.length() * 3 - 1)
	for i in text.length():
		var glyph: Array = GLYPHS.get(text[i], [])
		for x in glyph.size():
			var bits: int = glyph[x]
			var y := 0
			while y < 7:
				if (bits & (1 << y)) == 0:
					y += 1
					continue
				# Merge each vertical run into one face.
				var a := origin + across * (6 * i + x - .5) + up * (3.5 - y)
				var b := a + across
				while y < 7 and bits & (1 << y):
					y += 1
				var c := origin + across * (6 * i + x - .5) + up * (3.5 - y)
				mesh.quad(a, b, c + across, c, Vector3.BACK * facing, ink)
