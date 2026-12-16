extends RefCounted
## Track the last five seconds of nominal 20 Hz snapshots. The WebSocket
## delivers in order but may replace an older state in a queue. This counts
## updates the simulation never observed, regardless of where they went.

const TICKS := 3
const CAPACITY := 100
const BIN_SIZE := 4 # 25 marks, one per 200 ms of scheduled updates.
var _ring := PackedByteArray()
var _late := PackedByteArray()
var _head := 0
var _size := 0
var _missed := 0


func _init() -> void:
	_ring.resize(CAPACITY)
	_late.resize(CAPACITY)


func clear() -> void:
	_head = 0
	_size = 0
	_missed = 0


func record(previous: int, current: int, delay_ms := 0.) -> void:
	# Extra off-cadence snapshots (joins, handoffs) cannot fill a missed
	# broadcast. Bound the work even if a device spent hours suspended.
	var count := mini(CAPACITY, current / TICKS - previous / TICKS)
	for i in count:
		if _size == CAPACITY:
			_missed -= _ring[_head]
		else:
			_size += 1
		var skipped := int(i != count - 1 or current % TICKS != 0)
		_ring[_head] = skipped
		_late[_head] = 2 if skipped or delay_ms >= 100. else int(delay_ms >= 30.)
		_missed += skipped
		_head = (_head + 1) % CAPACITY


func gap_percent() -> int:
	return roundi(100.0 * _missed / _size) if _size else -1


## Compact and copy only when receiving a packet. Keep history outside the
## wire format and leave unobserved time blank instead of inventing good data.
func strip() -> PackedByteArray:
	var result := PackedByteArray()
	result.resize(ceili(float(_size) / BIN_SIZE))
	for i in _size:
		var pos := result.size() - 1 - i / BIN_SIZE
		result[pos] = maxi(result[pos], _late[(_head + CAPACITY - 1 - i) % CAPACITY])
	return result
