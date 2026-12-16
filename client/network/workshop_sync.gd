extends RefCounted
## One outstanding write per editor. A drag coalesces locally while the last
## move is in flight. A different player's committed edit is never rolled back
## by an out-of-date drag or by the editor's Undo button.
const Plan := preload("res://client/game/blueprint.gd")

signal updated(code: String)
signal status(message: String)
signal closed
signal test

var session: Node
var revision := 0
var author := 0
var value := ""
var base := ""
var backup := ""
var _pending := ""
var _next := 0


func start(room: Node) -> void:
	session = room
	session.sheet_updated.connect(receive)
	receive("room")


func dirty() -> bool:
	return value != base or _pending != ""


func poll() -> void:
	if _pending or base == value or revision == 0 or session.phase != "lobby" or session.state != "in_room":
		return
	var now := Time.get_ticks_msec()
	if now < _next:
		return
	_next = now + 180
	_pending = value
	session.edit_sheet("change", _pending, revision)


## A rejected edit must not leave the editor waiting forever to go back.
## Preserve the local work separately, then restore the accepted drawing.
func reject() -> bool:
	if _pending.is_empty():
		return false
	_pending = ""
	backup = value
	value = base
	updated.emit(value)
	return true


func receive(cue: String) -> void:
	var current: Dictionary = session.sheet
	if current.is_empty():
		closed.emit()
		return
	var fresh := int(current.revision)
	var action_conflict := cue == "stale" and _pending.is_empty()
	if cue in ["busy", "stale"]:
		_pending = ""
		_next = Time.get_ticks_msec() + 180 + randi_range(0, 110)
	if fresh != revision:
		var remote: String = current.track
		revision = fresh
		author = int(current.author)
		if _pending == remote:
			_pending = ""
			base = remote
		else:
			# Arriving at the same code via another editor is harmless.
			var combined := merge(base, value, remote) if base and value != base else remote
			base = remote
			if combined.is_empty():
				backup = value
				value = remote
				updated.emit(value)
				status.emit("Both edited the same part. The room kept the first change. See Room to keep your copy.")
			else:
				value = combined
				updated.emit(value)
	if action_conflict:
		status.emit("The layout changed. Check the new drawing and try again.")
	if cue == "test":
		if dirty():
			status.emit("The test is using the previous edit. Join from Practice after your changes sync.")
		else:
			test.emit()


## Combine changes to different pins, weather slots, geometry and scenery.
## Insertions and removals deliberately require a fresh drawing: array index
## identity is no longer reliable. Never silently overwrite concurrent edits.
static func merge(before: String, mine: String, theirs: String) -> String:
	if mine == before or mine == theirs:
		return theirs
	if theirs == before:
		return mine
	var original := Plan.new()
	var local := Plan.new()
	var remote := Plan.new()
	if not original.read(before) or not local.read(mine) or not remote.read(theirs):
		return ""
	if original.pins.size() != local.pins.size() or original.pins.size() != remote.pins.size():
		return ""
	for field in ["theme", "width", "terrain"]:
		if local[field] != original[field]:
			if remote[field] != original[field] and local[field] != remote[field]:
				return ""
			remote[field] = local[field]
	for mask in [7, 56, 448, 3584, 28672, 32768]:
		var changed: int = (local.timeline ^ original.timeline) & mask
		if changed:
			if (remote.timeline ^ original.timeline) & mask and (remote.timeline ^ local.timeline) & mask:
				return ""
			remote.timeline = (remote.timeline & ~mask) | (local.timeline & mask)
	if remote.timeline != 0 and remote.timeline < 32768:
		return ""
	for i in 7:
		if local.shifts[i] != original.shifts[i]:
			if remote.shifts[i] not in [local.shifts[i], original.shifts[i]]:
				return ""
			remote.shifts[i] = local.shifts[i]
	for i in original.pins.size():
		for k in 4:
			if local.pins[i][k] != original.pins[i][k]:
				if remote.pins[i][k] not in [local.pins[i][k], original.pins[i][k]]:
					return ""
				remote.pins[i][k] = local.pins[i][k]
		# Timings stay attached to their specific obstacle.
		for mask in [3, 224, 0x7f1c]:
			var src: int = local.marker(i) & mask
			var prior: int = original.marker(i) & mask
			if src != prior:
				if (remote.marker(i) & mask) not in [src, prior]:
					return ""
				remote.set_marker(i, (remote.marker(i) & ~mask) | src)
	return remote.code()
