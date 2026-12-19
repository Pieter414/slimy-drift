extends "res://client/driving/local_race.gd"

signal policy_failed
const Exhibition := preload("res://client/lab/exhibition.gd")
const Stage2Pilot := preload("res://client/lab/stage2_pilot.gd")
var challenger: Stage2Pilot
var _fields: Array[Array] = []
var crossings: Dictionary[int, PackedInt32Array] = {}
var _launches: Dictionary[int, int] = {}


func _init(heat: Exhibition) -> void:
	var grid: Array[Dictionary] = heat.config.drivers
	# Pass the complete roster before assigning pilots so every car keeps its own engine.
	super(heat.course(), 1, grid[0], 0, 1, false, heat.config, grid.slice(1))
	human_count = heat.local_id
	solo_pace = heat.pace
	for car in cars:
		crossings[car.id] = PackedInt32Array()
		_launches[car.id] = 0
	var limits := Pilot.speed_plan(track)
	for i in range(human_count, cars.size()):
		var lane: int = cars[i]._start_place
		# A one-car field still runs Pilot's lane selection, without seeing rivals.
		var alone: Array[Dictionary] = [cars[i]]
		_fields.append(alone if solo_pace else cars)
		if cars[i].id == heat.bot_id:
			challenger = Stage2Pilot.new(lane, track, limits, heat.policy)
			_pilots.append(challenger)
		else:
			var pro := Pilot.new(lane, 1, track, limits)
			pro.set_grid(0, 3)
			_pilots.append(pro)


func _plan_inputs(axes: Vector2, drift: bool) -> void:
	if human_count:
		set_local(0, axes, drift)
		cars[0].tune = tune
	for i in range(human_count, cars.size()):
		var s := cars[i]
		if s.finish_ms:
			continue
		var index := i - human_count
		var pilot := _pilots[index]
		var checking := pilot == challenger and not challenger.degraded
		var planned := pilot.input_for(s, _model(i), STEP, _fields[index], laps)
		if checking and challenger.degraded:
			players[i].name = "Stock fallback"
			policy_failed.emit()
		set_local(i, planned, pilot == challenger and challenger.handbrake)


func _advance(axes: Vector2, drift: bool) -> void:
	super._advance(axes, drift)
	# Record only accepted crossings, even when Fast finish runs several ticks per frame.
	# The first sector runs from green through the start line to ring 1.
	for car in cars:
		var times := crossings[car.id]
		if times.size() == Drive.GATES:
			continue
		if car.air == STEP and car.fall == 0.0:
			_launches[car.id] += 1
		if car._gates == times.size() + 2:
			var tick: float = car._race_ticks - 1 + car._crossing
			times.append(car.finish_ms if car.finish_ms > 0 else roundi(tick * (1000.0 / 60.0)))


func matched() -> bool:
	return human_count == 0 and solo_pace and players[0].car == players[1].car


## Only compare the same two drivers in the same factory car, once per lane.
func pace_times() -> Dictionary[int, int]:
	if not matched() or challenger.degraded:
		return {}
	var times: Dictionary[int, int] = {}
	for car in cars:
		if (car.finish_ms <= 0 or car.recoveries or crossings[car.id].size() != Drive.GATES
				or _launches[car.id] < track.ramps.size()):
			return {}
		times[car.id] = car.finish_ms
	return times


func summary() -> String:
	var style := "Solo pace" if solo_pace else "Contact"
	var course: String = track.name + (" (reverse)" if track.reverse else "")
	var driver := "Original Quick Pro"
	if challenger:
		driver = challenger.policy.description()
		if challenger.degraded:
			driver = "Invalid action. Stock fallback used. Discard this comparison."
	return "Bot Lab   ·   %s   ·   %s   ·   %s" % [course, style, driver]
