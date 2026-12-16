extends SceneTree
const D := preload("res://client/game/disasters.gd")
const Data := preload("res://client/game/catalog.gd")
const LocalRace := preload("res://client/driving/local_race.gd")
const Events := preload("res://client/driving/events.gd")
const Chaos := preload("res://client/driving/chaos.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const Mechanics := preload("res://client/driving/mechanics.gd")
const Rules := preload("res://client/game/rules.gd")
const Circuit := preload("res://client/world/circuit.gd")
const Stage := preload("res://client/world/disaster_stage.gd")
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, why: String) -> void:
	if not ok:
		push_error(why)
		_bad += 1


func _run() -> void:
	create_timer(45.0).timeout.connect(func(): quit(1))
	root.get_node("Profile").persistent = false
	var frame := {"tick": 0, "director": D.start()}
	var seen := {}
	for tick in range(D.GREEN, D.GREEN + 60 * 60 * 15):
		frame.tick = tick
		D.auto_call(frame)
		if tick == frame.director.start:
			seen[D.active(frame)] = true
		if tick % 30 == 0:
			_expect(D.valid(frame.director, tick), "timeline")
	_expect(seen.size() == D.IDS.size(), "Entire solo rotation")
	_expect(not D.valid({"id": 2}, 20), "Invalid director packet")
	for bad in [{"tow": 30}, {"towing": -1}, {"burst": 121}, {"fuel": 101.}]:
		_expect(not Rules.valid_state(bad, 1000), "Invalid car payload")
	for table: Dictionary in [Data.tracks, Data.reversed]:
		for track: Dictionary in table.values():
			_expect(not track.incident_spans.is_empty(), "No incident deck on " + track.id)
			_bridge(track)
	_horn()
	_drive()
	_visuals()
	await process_frame
	print("Director, rescue, high-speed punctures, fuel and crossings · ", _bad, " failures")
	quit(1 if _bad else 0)


func _bridge(track: Dictionary) -> void:
	for i in track.incident_spans:
		var span: Vector2i = track.incident_spans[i]
		if i != span.x:
			continue
		var s := Drive.spawn(track.path[i], 0.0)
		s.y = track.heights[i]
		s._mods = Rules.BRIDGE_FORCE
		s._elapsed = 333
		var near := Drive.nearest(s, track.path)
		Drive.surface(s, track, near, 1.0 / 60.0)
		_expect(s.fall > 0.0, "Bridge deck " + track.id)
		return


func _horn() -> void:
	var both := Rules.TOW | Rules.EXPLOSIVE_HORN
	_expect((Events.blocked("sabotage") & both) == both, "Sabotage reserves the horn for trap selection")
	var race := LocalRace.new(Data.tracks.tide, 2, {"id": 1, "car": "grt"}, 1, 1, false, {"mods": both})
	race.frame.phase = "racing"
	race.frame.tick = LocalRace.COUNTDOWN
	var a := race.cars[0]
	var b := race.cars[1]
	b.x = a.x + 8.
	b.y = a.y
	b.z = a.z
	race.blast(1)
	_expect(b.tow == 1 and b.towing == 240 and a.blast_tick == 0 and b.vx == 0., "Rescue before blast")
	race.blast(2)
	_expect(b.tow == 0 and b.towing == 0 and b.blast_tick == 0, "Release before blast")
	race.frame.tick += 60
	b.vx = 8.
	race.blast(1)
	_expect(b.tow == 0 and b.vx > 8. and a.blast_tick == race.frame.tick, "Blast moving rivals")


func _drive() -> void:
	var car: Dictionary = Data.cars.grt
	var a := Drive.spawn(Vector2.ZERO, 0.0)
	var b := Drive.spawn(Vector2(8, 0), 0.0)
	a.id = 1
	b.id = 2
	a.protect = 0.
	b.protect = 0.
	_expect(Chaos.attach_tow(a, [a, b]) and b.towing == 240, "Attach")
	Chaos.interactions([a, b], Rules.TOW)
	_expect(b.vx < 0. and b.towing == 239, "Pull")
	_expect(Chaos.attach_tow(b, [a, b]) and not b.tow, "Release")
	a.vx = 7.
	a.vz = -car.speed
	a.fuel = 50.
	a.burst = 119
	Drive.step(a, car, 1., 0., true, 1.0 / 60., Rules.FUEL | Rules.BLOWOUT, 500)
	_expect(is_equal_approx(a.fuel, 49.984) and a.flat and a.burst == 120, "Fuel and burst")
	var track: Dictionary = Data.tracks.tide
	var axis: Vector2 = (track.path[1] - track.path[0]).normalized()
	var point: Vector2 = track.path[0] + Vector2(-axis.y, axis.x) * (track.half_width + 1.)
	a.x = point.x
	a.z = point.y
	a.vx = 0.
	a.vz = 0.
	var near := Drive.nearest(a, track.path)
	for i in 120:
		Mechanics.repair(a, track, near, Drive.SHOULDER)
	_expect(a.fuel == 100.0 and not a.flat and not a.burst, "Service with cosmetic damage")


func _visuals() -> void:
	var track: Dictionary = Data.tracks.tide
	var circuit := Circuit.new()
	root.add_child(circuit)
	circuit.build(track, 0)
	var stage := Stage.new()
	circuit.add_child(stage)
	stage.setup(track, Rules.DIRECTOR, circuit)
	for key in D.IDS:
		var frame := {"tick": 1650, "director": {"start": 1650, "end": 1720, "hazard": key}}
		stage.sync(frame)
		_expect((stage._open > 0) == (key == "bridge"), "Opening " + key)
		_expect(stage._spans[0].pieces[0].visible == (key in ["herd", "fridge", "traffic"]), "Model " + key)
	circuit.queue_free()
