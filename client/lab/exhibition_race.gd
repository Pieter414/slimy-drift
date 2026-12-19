extends "res://client/driving/local_race.gd"

const Exhibition := preload("res://client/lab/exhibition.gd")
const Stage2Pilot := preload("res://client/lab/stage2_pilot.gd")
var challenger: Stage2Pilot
var _fields: Array[Array] = []


func _init(heat: Exhibition) -> void:
	var grid: Array[Dictionary] = heat.config.drivers
	# Pass the complete roster before assigning pilots so every car keeps its own engine.
	super(heat.course(), 1, grid[0], 0, 1, false, heat.config, grid.slice(1))
	human_count = heat.local_id
	solo_pace = heat.pace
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
		var planned := pilot.input_for(s, _model(i), STEP, _fields[index], laps)
		set_local(i, planned, pilot == challenger and challenger.handbrake)
