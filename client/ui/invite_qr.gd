extends RefCounted
## Offline room invites. Fixed QR version 5-L, byte mode, one RS block,
## mask 0 and a four-module quiet zone. No remote QR service sees the code.
## Tables at https://www.thonky.com/qr-code-tutorial/error-correction-table
const SIZE := 37
const WORDS := 108
const ECC := 26
const FORMAT := 0x77C4
const FREE := 2
var cells := PackedByteArray()


static func _times(a: int, b: int) -> int:
	var value := 0
	while b:
		if b & 1:
			value ^= a
		b >>= 1
		a <<= 1
		if a & 256:
			a ^= 0x11d
	return value


static func _block(data: PackedByteArray) -> PackedByteArray:
	# Header and terminator together take two bytes.
	var words := PackedByteArray([0x40 | (data.size() >> 4)])
	var tail := (data.size() & 15) << 4
	for byte in data:
		words.append(tail | (byte >> 4))
		tail = (byte & 15) << 4
	words.append(tail)
	var pad := 0xEC
	while words.size() < WORDS:
		words.append(pad)
		pad ^= 0xFD
	var poly := PackedByteArray([1])
	var root := 1
	for i in ECC:
		poly.append(0)
		for j in range(i + 1, 0, -1):
			poly[j] ^= _times(poly[j - 1], root)
		root = _times(root, 2)
	var rem := words.duplicate()
	rem.resize(WORDS + ECC)
	for i in WORDS:
		var factor := rem[i]
		for j in poly.size():
			rem[i + j] ^= _times(factor, poly[j])
	words.append_array(rem.slice(WORDS))
	return words


func _pixel(x: int, y: int, lit: bool) -> void:
	if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
		cells[y * SIZE + x] = int(lit)


func _finder(cx: int, cy: int) -> void:
	for x in range(-4, 5):
		for y in range(-4, 5):
			_pixel(cx + x, cy + y, maxi(absi(x), absi(y)) in [0, 1, 3])


func _markers() -> void:
	for i in SIZE:
		_pixel(i, 6, i % 2 == 0)
		_pixel(6, i, i % 2 == 0)
	_finder(3, 3)
	_finder(SIZE - 4, 3)
	_finder(3, SIZE - 4)
	for x in range(-2, 3):
		for y in range(-2, 3):
			_pixel(30 + x, 30 + y, maxi(absi(x), absi(y)) != 1)
	for i in 15:
		var dark := bool(FORMAT & (1 << i))
		if i < 8:
			_pixel(8, i + int(i >= 6), dark)
			_pixel(SIZE - 1 - i, 8, dark)
		else:
			_pixel(14 - i + int(i == 8), 8, dark)
			_pixel(8, SIZE - 15 + i, dark)
	_pixel(8, SIZE - 8, true)


func image(text: String) -> Image:
	var bytes := text.to_utf8_buffer()
	if bytes.is_empty() or bytes.size() > WORDS - 2:
		return null
	var words := _block(bytes)
	cells.resize(SIZE * SIZE)
	cells.fill(FREE)
	_markers()
	var bit := 0
	var right := SIZE - 1
	var going_up := true
	while right > 0:
		if right == 6:
			right -= 1
		for row in SIZE:
			var y := SIZE - 1 - row if going_up else row
			for column in 2:
				var x := right - column
				if cells[y * SIZE + x] != FREE:
					continue
				var set_bit := bit < words.size() * 8 and bool(words[bit >> 3] & (128 >> (bit % 8)))
				_pixel(x, y, set_bit != ((x + y) % 2 == 0))
				bit += 1
		right -= 2
		going_up = not going_up
	var result := Image.create_empty(SIZE + 8, SIZE + 8, false, Image.FORMAT_RGB8)
	result.fill(Color.WHITE)
	for y in SIZE:
		for x in SIZE:
			if cells[y * SIZE + x] == 1:
				result.set_pixel(x + 4, y + 4, Color("102443"))
	return result
