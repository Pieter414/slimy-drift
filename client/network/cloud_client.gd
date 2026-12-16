extends Node
## Opt-in save transfer and invitation-only time trial tables. Never persist
## keys in profile.ini or exports, never follow a change of server with a key.
signal completed(action: String, reason: String)

const Archive := preload("res://client/game/archive.gd")
const Data := preload("res://client/game/catalog.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const MAX_LAPS := 5
const MAX_TIMES := 200
const MS_PER_LAP := 360000
const ERRORS := {
	"offline": "This server has cloud saves turned off.",
	"busy": "Server busy. Try again in a moment.",
	"unknown": "Save key not found on this server.",
	"bad_invite": "This board was closed or the invite is wrong.",
	"full": "This server has reached its storage limit.",
	"crowded": "This board already has 20 drivers.",
	"too_many": "Leave a board first. You can join up to eight.",
	"conflict": "Another device saved first. Fetch its changes before uploading.",
	"storage": "The server could not access its save folder.",
	"invalid": "The server couldn't validate the request.",
}
static var key := ""
static var origin := ""
static var revision := 0
static var invite := ""
static var owns_board := false
static var members := []
static var available := PackedByteArray()
var _operation := ""
var _auth := ""
var _board := ""
var _url := ""
var _request := HTTPRequest.new()
var _result := {}


static func reset() -> void:
	key = ""
	origin = ""
	revision = 0
	invite = ""
	owns_board = false
	members = []
	available = PackedByteArray()


static func endpoint(url: String) -> String:
	if not url.ends_with("/ws") or Endpoint.native_url(url, true).is_empty():
		return ""
	if url.begins_with("wss://"):
		return "https://" + url.trim_prefix("wss://").trim_suffix("/ws") + "/api/sync"
	# Debugging and the bundled loopback server only.
	var host := url.trim_prefix("ws://").get_slice("/", 0)
	if host.get_slice(":", 0) in ["127.0.0.1", "localhost"] or host == "[::1]" or host.begins_with("[::1]:"):
		return "http://" + host + "/api/sync"
	return ""


static func valid_secret(value: String, prefix: String) -> bool:
	if not value.begins_with(prefix) or value.length() != 28:
		return false
	for letter in value.substr(2):
		if letter not in "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567":
			return false
	return true


static func times(profile: Node) -> Dictionary:
	# The same standard solo category as the garage. Recoveries are legal.
	# Missing or slower times on this device never clear a published best.
	var records := {}
	for id in Data.tracks:
		for laps in range(1, MAX_LAPS + 1):
			var best := int(profile.best_time(id, laps, false, false))
			if best > 0 and best <= laps * MS_PER_LAP:
				records["%s_%d" % [Data.tracks[id].record_id, laps]] = best
	return records


static func rankings(route: String, laps: int) -> Array:
	var record := "%s_%d" % [Data.tracks[route].record_id, laps]
	var result := []
	for entry in members:
		result.append({"name": entry.name, "mine": entry.get("self", false), "ms": int(entry.times.get(record, 0))})
	result.sort_custom(func(a, b):
		if a.ms == b.ms:
			return a.name < b.name
		return a.ms > 0 and (b.ms == 0 or a.ms < b.ms)
	)
	return result


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_request.body_size_limit = 256 * 1024
	_request.max_redirects = 0
	_request.timeout = 12.
	add_child(_request)
	_request.request_completed.connect(_receive)


func busy() -> bool:
	return not _operation.is_empty()


func result_tab() -> String:
	if _result.is_empty():
		return ""
	return "friends" if _result.op in ["new_board", "board", "publish", "leave"] else "cloud"


func take_result() -> Dictionary:
	var value := _result
	_result = {}
	return value


func run(op: String, profile: Node, secret := "", board := "") -> void:
	if busy():
		return
	_operation = op
	_result = {}
	_url = endpoint(Endpoint.resolve())
	if _url.is_empty() or (not origin.is_empty() and _url != origin):
		_finish("Check your server in Online. Lock the previous save before switching servers.")
		return
	_auth = secret.strip_edges().to_upper() if secret else key
	_board = board.strip_edges().to_upper() if board else invite
	var message := {"op": op}
	if op != "create":
		if not valid_secret(_auth, "S-"):
			_finish("Enter your private S- key first.")
			return
		message.key = _auth
	if op in ["board", "publish", "leave"]:
		if not valid_secret(_board, "B-"):
			_finish("Enter a B- invite from a friend.")
			return
		message.invite = _board
	if op in ["push", "delete"]:
		if _auth != key or revision == 0:
			_finish("Fetch this save before making changes.")
			return
		message.revision = revision
	if op in ["create", "push"]:
		var bytes := Archive.pack(Archive.collect(profile))
		if Archive.read(profile, bytes).is_empty():
			_finish("This profile cannot be exported.")
			return
		message.save = Marshalls.raw_to_base64(bytes)
	if op in ["new_board", "publish"]:
		message.name = profile.driver_name if profile.driver_name else "Driver"
		message.times = times(profile)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if _request.request(_url, headers, HTTPClient.METHOD_POST, JSON.stringify(message)) != OK:
		_finish("Couldn't connect to this server.")


func _finish(reason: String) -> void:
	var op := _operation
	_operation = ""
	_auth = ""
	_board = ""
	_result = {"op": op, "reason": reason}
	completed.emit(op, reason)


func _receive(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_TIMEOUT:
		_finish("Cloud request timed out. Check your save or board before trying again.")
		return
	if result != HTTPRequest.RESULT_SUCCESS or _url != endpoint(Endpoint.resolve()):
		_finish("Server unavailable or changed. Reconnect and check the current revision.")
		return
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK or json.data is not Dictionary:
		_finish("The server did not return a cloud response.")
		return
	var data: Dictionary = json.data
	if status != 200 or data.has("error"):
		_finish(ERRORS.get(data.get("error", ""), "Cloud action failed."))
		return
	if _operation == "delete":
		reset()
		_finish("")
		return
	if typeof(data.get("revision")) not in [TYPE_INT, TYPE_FLOAT] or data.revision <= 0:
		_finish("Missing save revision.")
		return
	if _operation == "create":
		if data.get("key") is not String or not valid_secret(data.key, "S-"):
			_finish("Missing private save key.")
			return
		reset()
		key = data.key
	elif _operation == "pull":
		if data.get("save") is not String or data.save.length() > 175000:
			_finish("Invalid cloud backup.")
			return
		var bytes := Marshalls.base64_to_raw(data.save)
		if Archive.read(get_node("/root/Profile"), bytes).is_empty():
			_finish("This backup needs a different game version or is damaged.")
			return
		if key != _auth:
			reset()
		key = _auth
		available = bytes
	elif _operation == "push":
		available = PackedByteArray()
	elif _operation == "leave":
		invite = ""
		members = []
		owns_board = false
	else:
		if not _valid_table(data):
			_finish("Invalid leaderboard.")
			return
		members = data.members
		owns_board = data.get("owner", false)
		invite = data.get("invite", _board)
	if _operation in ["create", "push", "pull"]:
		# Viewing the friends table mustn't acknowledge changes from another device.
		revision = int(data.revision)
		origin = _url
	_finish("")


func _valid_table(data: Dictionary) -> bool:
	if data.get("members") is not Array or data.members.is_empty() or data.members.size() > 20:
		return false
	if data.get("owner", false) is not bool or data.get("invite", _board) is not String or not valid_secret(data.get("invite", _board), "B-"):
		return false
	for item in data.members:
		if (item is not Dictionary or item.get("name") is not String or item.name.length() > 16
			or item.name != item.name.strip_escapes() or item.get("self", false) is not bool
			or item.get("times") is not Dictionary or item.times.size() > MAX_TIMES):
			return false
		for record: String in item.times:
			var laps := int(record.right(1))
			if laps < 1 or laps > MAX_LAPS or not Archive._int_between(item.times[record], 1, laps * MS_PER_LAP):
				return false
	return true
