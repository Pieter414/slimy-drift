extends RefCounted
## SDB1 is a bounded numeric export. The game never opens a Python checkpoint.
const Data := preload("res://client/game/catalog.gd")
const MAX_BYTES := 32 * 1024
const GAME := "cfa4703b98996246e85bc15616f3db9444558109"
const TICKS := 6
const FEATURES := (
	"speed lateral heading yaw_rate offset half_width grade air fall protection progress best "
	+ "gate_distance jump_distance grip accel top_speed caution clock limit "
	+ "turn_10 limit_10 turn_30 limit_30 turn_60 limit_60 curvature slope slope_10 slope_30 slope_60 "
	+ "lane steering corner_open"
)
const INPUTS := 34
const HIDDEN := 64
const OUTPUTS := {"speed": 1, "line": 2, "direct": 3}
const PROFILES := ["reference", "pro", "midfield", "rookie", "least_cautious"]
const ACTORS := {"clone": "speed", "ppo-speed": "speed", "ppo-line": "line", "direct": "direct"}
const TEST_LABELS := {"clone": "Clone test", "ppo-speed": "Speed test", "ppo-line": "Line test", "direct": "Direct test"}
const TITLES := {
	"clone": "Speed imitation", "ppo-speed": "Speed PPO", "ppo-line": "Line PPO",
	"direct": "Direct imitation", "fixed": "Tuned rules", "teacher": "Scripted teacher", "stock": "Stock",
}
const FIELDS := ["game", "handling", "schema", "features", "ticks", "profile",
	"kind", "mode", "action", "seed", "diagnostic", "probe"]

var profile := "pro"
var mode := "speed"
var kind := "teacher"
var revision := ""
var diagnostic := false
var training_seed := -1
var _action := PackedFloat32Array([0.0])
var _weights := PackedFloat32Array()


func label() -> String:
	if revision.is_empty():
		return "Teacher demo"
	if kind in ACTORS:
		return TEST_LABELS[kind] if diagnostic else "Speed Demon"
	return {"stock": "Stage 2 stock", "fixed": "Stage 2 rules", "teacher": "S2 teacher"}[kind]


func description() -> String:
	if revision.is_empty():
		return "Scripted teacher  ·  Untrained  ·  Pro base"
	var source := "Diagnostic" if diagnostic else "Selected"
	var method: String = TITLES[kind]
	if kind in ACTORS:
		method += "  ·  Seed %d" % training_seed
	elif kind == "fixed":
		method += "  ·  " + mode.capitalize()
	return "%s  ·  %s  ·  %s base  ·  %s" % [source, method, profile.capitalize(), revision]


static func _bounded(values: Variant, count: int) -> bool:
	if values is not Array or values.size() != count:
		return false
	for value in values:
		if value is not float or not is_finite(value) or absf(value) > 1.0:
			return false
	return true


static func _compatible(meta: Dictionary) -> bool:
	if meta.size() != FIELDS.size() or not meta.has_all(FIELDS):
		return false
	for field in ["game", "handling", "schema", "features", "profile", "mode", "kind"]:
		if meta[field] is not String:
			return false
	if (meta.game != GAME or meta.handling != Data.HANDLING_REVISION or meta.schema != "circuit-v2"
			or meta.features != FEATURES or meta.ticks is not float or meta.ticks != TICKS
			or meta.profile not in PROFILES or meta.mode not in OUTPUTS or meta.kind not in TITLES
			or meta.diagnostic is not bool or meta.seed is not float):
		return false
	if meta.kind in ACTORS:
		return (ACTORS[meta.kind] == meta.mode and _bounded(meta.action, 0)
			and _bounded(meta.probe, OUTPUTS[meta.mode]) and meta.seed >= 0.0
			and meta.seed <= 4294967295.0 and meta.seed == floorf(meta.seed))
	return (not meta.diagnostic and meta.seed == -1 and _bounded(meta.probe, 0)
		and (meta.mode == "speed" or (meta.kind == "fixed" and meta.mode == "line"))
		and _bounded(meta.action, OUTPUTS[meta.mode]) and (meta.kind != "stock" or meta.action[0] == 0.0))


func read(bytes: PackedByteArray) -> Error:
	if bytes.size() <= 36 or bytes.size() > MAX_BYTES or bytes.slice(0, 4) != "SDB1".to_ascii_buffer():
		return ERR_INVALID_DATA
	var body := bytes.slice(36)
	var hash_body := HashingContext.new()
	hash_body.start(HashingContext.HASH_SHA256)
	hash_body.update(body)
	var digest := hash_body.finish()
	if digest != bytes.slice(4, 36):
		return ERR_FILE_CORRUPT
	var end := body.find(10)
	if end < 1 or end > 2048:
		return ERR_INVALID_DATA
	for i in end:
		if body[i] < 32 or body[i] > 126:
			return ERR_INVALID_DATA
	var json := JSON.new()
	if json.parse(body.slice(0, end).get_string_from_ascii()) != OK or json.data is not Dictionary:
		return ERR_INVALID_DATA
	var meta: Dictionary = json.data
	if not _compatible(meta):
		return ERR_UNAVAILABLE
	var outputs: int = OUTPUTS[meta.mode]
	var count := (INPUTS + 1) * HIDDEN + (HIDDEN + 1) * (HIDDEN + outputs) if meta.kind in ACTORS else 0
	if body.size() != end + 1 + count * 4:
		return ERR_INVALID_DATA
	var weights := body.slice(end + 1).to_float32_array()
	if count:
		for value in weights:
			if not is_finite(value) or absf(value) > 128.0:
				return ERR_INVALID_DATA
		var sample := PackedFloat32Array()
		for i in INPUTS:
			sample.append(i / 17.0 - 1.0)
		var actual := _infer(weights, sample, outputs)
		for i in outputs:
			if absf(actual[i] - meta.probe[i]) > .0002:
				return ERR_FILE_CORRUPT
	profile = meta.profile
	kind = meta.kind
	mode = meta.mode
	diagnostic = meta.diagnostic
	training_seed = int(meta.seed)
	_action = PackedFloat32Array(meta.action)
	_weights = weights
	revision = digest.hex_encode().left(8)
	return OK


func predict(obs: PackedFloat32Array) -> PackedFloat32Array:
	if kind == "teacher":
		var bias := .5 * _action[0] + 4.0 * (obs[23] - obs[19]) - .5 * absf(obs[4])
		return PackedFloat32Array([clampf(bias, -1.0, 1.0)])
	if _weights.is_empty():
		return _action
	return _infer(_weights, obs, OUTPUTS[mode])


static func _infer(weights: PackedFloat32Array, values: PackedFloat32Array, outputs: int) -> PackedFloat32Array:
	var start := 0
	for width: int in [HIDDEN, HIDDEN, outputs]:
		var bias := start + width * values.size()
		var next := PackedFloat32Array()
		next.resize(width)
		for row in width:
			var sum := weights[bias + row]
			for column in values.size():
				sum += values[column] * weights[start + column]
			next[row] = tanh(sum)
			start += values.size()
		values = next
		start = bias + width
	return values
