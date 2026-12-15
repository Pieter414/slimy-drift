extends SceneTree
## Mirror the server's balance vectors and keep assisted records separate.
const Balance := preload("res://client/driving/balance.gd")
const LocalRace := preload("res://client/driving/local_race.gd")
const Data := preload("res://client/game/catalog.gd")
var _failures := 0


func _initialize() -> void:
	create_timer(8.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _run() -> void:
	for pair in [[0.0, 0.0], [0.005, 0.0], [0.0475, 0.75], [0.09, 1.0], [1.03, 1.0]]:
		_check(is_equal_approx(Balance.gap_weight(pair[0]), pair[1]), "trailer weights")
		_check(is_equal_approx(Balance.gap_weight(-pair[0]), -pair[1]), "leader weights")
	for model in Data.cars.values():
		var original: Dictionary = model.duplicate()
		for vector in [
			[-2.0, 0.93, 0.91, 0.95], [-1.0, 0.93, 0.91, 0.95],
			[0.0, 1.0, 1.0, 1.0], [0.5, 1.07, 1.09, 1.05], [1.0, 1.14, 1.18, 1.10],
		]:
			var tune := Balance.tuned(model, vector[0])
			_check(is_equal_approx(tune.speed / model.speed, vector[1]), "top speed")
			_check(is_equal_approx(tune.grip / model.grip, vector[2]), "grip")
			_check(is_equal_approx(tune.turn / model.turn, vector[3]), "steering")
			_check(tune.accel == model.accel and tune.mass == model.mass, "fixed power and mass")
			_check(original == model, "catalog stays immutable")
	var driver := {"id": 1, "name": "Driver", "car": "grt", "paint": 0, "online": true}
	var trial := LocalRace.new(Data.tracks.tide, 1, driver, 0, 1)
	var fixed := LocalRace.new(Data.tracks.tide, 1, driver, 1, 1, false)
	var race := LocalRace.new(Data.tracks.tide, 2, driver, 2, 1)
	_check(not trial.adaptive and not fixed.adaptive and race.adaptive, "race defaults")
	for i in 3:
		race.cars[i].progress = [1.1, 1.0, 0.9][i]
	for i in 60:
		Balance.update(race.cars)
	var amount := 1.0 - pow(59.0 / 60.0, 60)
	_check(is_equal_approx(race.cars[0].assist, -amount), "leader response")
	_check(is_zero_approx(race.cars[1].assist), "level midfield")
	_check(is_equal_approx(race.cars[2].assist, amount), "cross-lap catch-up")
	race.cars[0].finish_ms = 120000
	race.cars[1].finish_ms = -1
	Balance.update(race.cars)
	_check(race.cars[0].assist == 0 and race.cars[2].assist > amount, "finished opponent")
	race.cars[0].finish_ms = -1
	Balance.update(race.cars)
	_check(race.cars[2].assist == 0, "DNFs leave the field")
	for i in LocalRace.COUNTDOWN + 480:
		trial.step(Vector2.DOWN, false)
		fixed.step(Vector2.ZERO, false)
	_check(trial.cars[0].assist == 0 and fixed.cars[0].assist == 0, "fixed handling")
	var profile := root.get_node("Profile")
	profile.persistent = false
	profile._saved = ConfigFile.new()
	_check(profile.adaptive and profile.mirror, "player defaults")
	_check(profile.record_result("tide", 1, 62000, true), "assisted record")
	_check(profile.best_time("tide", 1) == 0, "fixed time trial unaffected")
	_check(profile.record_result("tide", 1, 64000), "fixed record")
	_check(profile.best_time("tide", 1, true) == 62000, "separate assisted time")
	_check(profile.record_result("tide", 1, 61000, false, true), "fixed rivals record")
	_check(profile.best_time("tide", 1, false, true) == 61000 and profile.best_time("tide", 1) == 64000,
		"drafting with fixed rivals changed a time trial")
	_check(profile.best_time("tide", 1, true, true) == 62000, "adaptive rivals changed category")
	if _failures == 0:
		print("Adaptive racing, fixed handling and record separation passed")
	quit(1 if _failures else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Adaptive race failed at " + label)
		_failures += 1
