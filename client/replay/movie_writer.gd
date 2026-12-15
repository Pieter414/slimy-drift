extends RefCounted
## One silent Motion JPEG stream. Frames go directly to a sibling staging
## file. Only the tiny index and one compressed frame stay in memory.
const FPS := 24
const MAX_FRAMES := 30 * FPS
const MAX_BYTES := 256 * 1024 * 1024
const LANDSCAPE := Vector2i(1280, 720)
const PORTRAIT := Vector2i(720, 1280)
const INDEX_ENTRY := 16

var frames := 0
var _size := LANDSCAPE
var _stream: FileAccess
var _destination := ""
var _staging := ""
var _offsets := PackedInt32Array()
var _sizes := PackedInt32Array()
var _largest := 0
var _movi := 0


func begin(path: String, portrait: bool) -> Error:
	if _stream:
		return ERR_BUSY
	if path.get_extension().to_lower() != "avi":
		return ERR_INVALID_PARAMETER
	var staging := path + ".%d.part" % Time.get_ticks_usec()
	if FileAccess.file_exists(staging):
		return ERR_ALREADY_EXISTS
	_stream = FileAccess.open(staging, FileAccess.WRITE)
	if not _stream:
		return FileAccess.get_open_error()
	_destination = path
	_staging = staging
	_size = PORTRAIT if portrait else LANDSCAPE
	frames = 0
	_largest = 0
	_offsets.clear()
	_sizes.clear()
	_header(0, 0)
	_movi = _stream.get_position() - 4 # Offsets are relative to the movi tag.
	return _stream.get_error()


func _tag(code: String) -> void:
	_stream.store_buffer(code.to_ascii_buffer())


func _u32(values: Array) -> void:
	for value: int in values:
		_stream.store_32(value)


func _header(file_length: int, video_length: int) -> void:
	_stream.seek(0)
	_tag("RIFF")
	_stream.store_32(maxi(0, file_length - 8))
	_tag("AVI ")
	_tag("LIST")
	_stream.store_32(192)
	_tag("hdrl")
	_tag("avih")
	# Microseconds per frame, peak bytes per second, index flag, one stream.
	_u32([56, roundi(1000000. / FPS), _largest * FPS, 0, 0x10, frames, 0, 1,
		_largest, _size.x, _size.y, 0, 0, 0, 0])
	_tag("LIST")
	_stream.store_32(116)
	_tag("strl")
	_tag("strh")
	_stream.store_32(56)
	_tag("vids")
	_tag("MJPG")
	_u32([0, 0, 0, 1, FPS, 0, frames, _largest, 0xffffffff, 0, 0])
	_stream.store_16(_size.x)
	_stream.store_16(_size.y)
	_tag("strf")
	_u32([40, 40, _size.x, _size.y])
	_stream.store_16(1) # planes
	_stream.store_16(24) # RGB bits
	_tag("MJPG")
	_u32([_size.x * _size.y * 3, 0, 0, 0, 0])
	_tag("LIST")
	_stream.store_32(video_length)
	_tag("movi")


func append(image: Image) -> Error:
	if not _stream or frames >= MAX_FRAMES:
		return ERR_UNAVAILABLE
	if not image or image.get_size() != _size:
		return ERR_INVALID_PARAMETER
	var jpeg := image.save_jpg_to_buffer(.86)
	if jpeg.is_empty():
		return ERR_FILE_CANT_WRITE
	var position := _stream.get_position()
	var length := jpeg.size()
	var required := position + 8 + length + (length & 1) + 8 + (frames + 1) * INDEX_ENTRY
	if required > MAX_BYTES:
		return ERR_OUT_OF_MEMORY
	_tag("00dc")
	_stream.store_32(length)
	_stream.store_buffer(jpeg)
	if length & 1:
		_stream.store_8(0)
	if _stream.get_error() != OK:
		return ERR_FILE_CANT_WRITE
	_offsets.append(position - _movi)
	_sizes.append(length)
	_largest = maxi(_largest, length)
	frames += 1
	return OK


func finish() -> Error:
	if not _stream or frames == 0:
		cancel()
		return ERR_UNAVAILABLE
	var video_length := _stream.get_position() - _movi
	_tag("idx1")
	_stream.store_32(frames * INDEX_ENTRY)
	for i in frames:
		_tag("00dc")
		_u32([0x10, _offsets[i], _sizes[i]]) # Every JPEG is a key frame.
	var length := _stream.get_position()
	_header(length, video_length)
	_stream.flush()
	var ok := _stream.get_error() == OK and _stream.get_length() == length
	_stream.close()
	_stream = null
	if ok and DirAccess.rename_absolute(_staging, _destination) == OK:
		_staging = ""
		return OK
	cancel()
	return ERR_FILE_CANT_WRITE


func cancel() -> void:
	if _stream:
		_stream.close()
		_stream = null
	if not _staging.is_empty():
		DirAccess.remove_absolute(_staging)
		_staging = ""
