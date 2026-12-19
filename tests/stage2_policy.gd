extends SceneTree

const Policy := preload("res://client/lab/policy.gd")
var _errors := 0


func _initialize() -> void:
	var policy := Policy.new()
	var obs := PackedFloat32Array()
	obs.resize(34)
	obs[4] = -.5
	obs[19] = .2
	obs[23] = .4
	_check(policy.label() == "Teacher demo" and is_equal_approx(policy.predict(obs)[0], .55), "untrained teacher")
	_check(policy.read(pack({"kind": "teacher", "action": [.5]})) == OK
		and is_equal_approx(policy.predict(obs)[0], .8), "teacher uses tuned speed, limit_30 and offset")
	_check(policy.read(pack({"kind": "stock", "action": [0]})) == OK and policy.label() == "Stage 2 stock"
		and policy.predict(obs)[0] == 0.0, "stock selection")
	_check(policy.read(pack({"mode": "line", "action": [-.75, 1]})) == OK
		and policy.predict(obs) == PackedFloat32Array([-.75, 1]), "tuned line rule")
	for kind: String in ["ppo-speed", "clone", "ppo-line", "direct"]:
		var payload := actor(kind)
		_check(policy.read(payload) == OK, "load " + kind)
		_check(policy.label() == "Speed Demon" and policy.training_seed == 414, "identify " + kind)
		obs[0] = .4
		var out := policy.predict(obs)
		_check(out.size() == Policy.OUTPUTS[Policy.ACTORS[kind]] and is_equal_approx(
			out[0], tanh(.25 + .65 * tanh(.5 * tanh(.4)))), "three tanh layers " + kind)
		if kind == "direct":
			_check(out[1] > 0 and out[2] == 0, "signed throttle and handbrake")
	_check(policy.read(actor("ppo-line", {"diagnostic": true})) == OK
		and policy.diagnostic and policy.label() != "Speed Demon", "diagnostic label")
	var before := policy.revision
	var damaged := actor("ppo-speed")
	damaged[-1] ^= 1
	for invalid: PackedByteArray in [PackedByteArray(), damaged, damaged.slice(0, 5),
			pack({}, PackedFloat32Array([1.])), pack({"kind": "clone", "action": [], "seed": 414, "probe": [0.]}),
			actor("direct", {"probe": [0, 0, 0]}), actor("clone", {"mode": "line"}),
			actor("ppo-line", {}, NAN), actor("ppo-line", {}, INF), actor("ppo-line", {}, 129.0)]:
		_check(policy.read(invalid) != OK, "reject corrupt or mismatched payload")
	for invalid in [{"handling": "old"}, {"game": "unknown"}, {"schema": "circuit-v1"}, {"profile": "wild"},
			{"kind": "stock"}, {"kind": "other"}, {"features": "speed"}, {"mode": "direct"},
			{"action": [2]}, {"action": [true]}, {"action": null}, {"seed": "414"}, {"seed": -2},
			{"ticks": 7}, {"ticks": false}, {"diagnostic": true}, {"kind": []}, {"extra": 42}]:
		_check(policy.read(pack(invalid)) != OK, "reject " + str(invalid))
	var huge := PackedByteArray()
	huge.resize(Policy.MAX_BYTES + 1)
	_check(policy.read(huge) != OK and policy.revision == before and policy.diagnostic,
		"bad replacement keeps the current policy")
	for path in OS.get_cmdline_user_args():
		_check(policy.read(FileAccess.get_file_as_bytes(path)) == OK, "external pack compatibility")
	print("Stage 2 numeric packs and inference: %d external packs, %d failures" % [
		OS.get_cmdline_user_args().size(), _errors])
	quit(int(_errors != 0))


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		_errors += 1


static func actor(kind: String, overrides := {}, first := 1.0) -> PackedByteArray:
	var mode: String = Policy.ACTORS[kind]
	var outputs: int = Policy.OUTPUTS[mode]
	var weights := PackedFloat32Array()
	weights.resize(34 * 64 + 64 + 64 * 64 + 64 + 65 * outputs)
	weights[0] = first
	weights[34 * 64 + 64] = .5
	weights[34 * 64 + 64 + 64 * 64 + 64] = .65
	weights[-outputs] = .25
	var probe := [tanh(.25 + .65 * tanh(.5 * tanh(-1.0)))]
	if outputs >= 2:
		weights[1 - outputs] = .8
		probe.append(tanh(.8))
	if outputs == 3:
		probe.append(0)
	return pack({"kind": kind, "mode": mode, "seed": 414, "action": [], "probe": probe}.merged(overrides, true), weights)


static func pack(overrides: Dictionary, weights := PackedFloat32Array()) -> PackedByteArray:
	var meta := {
		"game": Policy.GAME, "handling": "rear-lock-1", "schema": "circuit-v2", "ticks": 6,
		"features": Policy.FEATURES, "profile": "pro", "kind": "fixed", "mode": "speed",
		"action": [.5], "seed": -1, "diagnostic": false, "probe": [],
	}.merged(overrides, true)
	var body := (JSON.stringify(meta) + "\n").to_ascii_buffer() + weights.to_byte_array()
	var hash_body := HashingContext.new()
	hash_body.start(HashingContext.HASH_SHA256)
	hash_body.update(body)
	return "SDB1".to_ascii_buffer() + hash_body.finish() + body
