extends Node
## Opt-in identity per server. Only the public D code belongs in a friend
## request. Never put the private F- credential in a URL, profile or replay.
signal completed(op: String, result: Dictionary)
const Cloud := preload("res://client/network/cloud_client.gd")
const Blueprint := preload("res://client/game/blueprint.gd")
const Endpoint := preload("res://client/network/server_endpoint.gd")
const Protocol := preload("res://client/network/lobby_protocol.gd")
const ERRORS := {
	"offline": "Can’t reach the social service on this server.",
	"signin": "Sign in under Multiplayer → Friends & clubs on this server first.",
	"invalid": "Check your entry. You can’t rate your own track.",
	"unknown": "That friend, club invite or course is unavailable.",
	"busy": "The server is busy. Try again in a moment.",
	"full": "No free space. Try removing an older entry first.",
	"owner": "Only the owner can do that.",
	"leave": "Leave your current club before joining another one.",
	"storage": "The server could not save changes.",
	"duplicate": "That circuit has already been shared.",
	"course": "This course failed the server’s test lap. Check both directions.",
	"confirm": "The public D code must match your signed-in Friends profile.",
}
const COURSE_OPS := ["courses", "rate", "favorite", "withdraw", "publish"]
static var _key := ""
static var _origin := ""
static var _generation := 0
static var profile := {}
static var refresh_at := 0
static var _newest_response := 0
static var _issued := 0
var _request_id := 0
var _request := HTTPRequest.new()
var _op := ""
var _url := ""
var _secret := ""
var _serial := 0


static func endpoint() -> String:
	return Cloud.endpoint(Endpoint.resolve()).replace("/api/sync", "/api/social")


static func signed_in() -> bool:
	return not _key.is_empty() and _origin == endpoint()


static func private_key() -> String:
	return _key if signed_in() else ""


static func forget() -> void:
	_generation += 1
	_key = ""
	_origin = ""
	profile = {}
	refresh_at = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_request.timeout = 12
	_request.max_redirects = 0
	_request.body_size_limit = 192 * 1024
	add_child(_request)
	_request.request_completed.connect(_receive)


func busy() -> bool:
	return not _op.is_empty()


func send(op: String, fields: Dictionary = {}) -> void:
	if busy():
		return
	_issued += 1
	_request_id = _issued
	_serial = _generation
	_op = op
	_url = endpoint()
	var msg := fields.duplicate()
	msg.op = op
	_secret = ""
	if _url.is_empty():
		_fail.call_deferred("offline")
		return
	if op == "login":
		_secret = str(msg.get("key", "")).strip_edges().to_upper()
		msg.op = "status"
		if not Cloud.valid_secret(_secret, "F-"):
			_fail.call_deferred("signin")
			return
	elif op != "register" and signed_in():
		_secret = _key
	elif op not in ["register", "courses"]:
		_fail.call_deferred("signin")
		return
	if op == "delete_profile" and (not _id(msg.get("id")) or msg.id != profile.get("id")):
		_fail.call_deferred("confirm")
		return
	msg.erase("key")
	if not _secret.is_empty():
		msg.key = _secret
	if _request.request(_url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(msg)) != OK:
		_fail.call_deferred("offline")


func _fail(code: String) -> void:
	if _op == "delete_profile" and code in ["invalid", "offline", "bad_data"]:
		_finish({"error": "Couldn’t confirm deletion. Check your profile and the server version before trying again."})
		return
	_finish({"error": ERRORS.get(code, "Unexpected response from the server.")})


func _finish(result: Dictionary) -> void:
	var op := _op
	_secret = ""
	_op = ""
	completed.emit(op, result)


func _receive(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _serial != _generation or _url != endpoint() or result != HTTPRequest.RESULT_SUCCESS:
		_fail("offline")
		return
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK or json.data is not Dictionary:
		_fail("offline")
		return
	var data: Dictionary = json.data
	if data.has("error") or status != 200:
		_fail(str(data.get("error", "offline")))
		return
	if _op == "delete_profile" and (data.get("ok") is not bool or not data.ok):
		_fail("bad_data")
		return
	if _op in ["logout", "delete_profile"]:
		forget()
		_finish({})
		return
	if _op in COURSE_OPS:
		if not _valid_courses(data.get("courses")):
			_fail("bad_data")
			return
		_finish({"courses": data.courses})
		return
	if _op == "register":
		if data.get("key") is not String or not Cloud.valid_secret(data.key, "F-"):
			_fail("bad_data")
			return
		_secret = data.key
	data.erase("key")
	if not _valid_profile(data):
		_fail("bad_data")
		return
	if _op in ["register", "login"]:
		_generation += 1
	_origin = _url
	_key = _secret
	# A slower presence response cannot overwrite a newer manual change.
	if _request_id >= _newest_response:
		_newest_response = _request_id
		profile = data
	refresh_at = Time.get_ticks_msec() + 24_000
	_finish(profile)


static func _name(value: Variant, limit := 16) -> bool:
	return value is String and value.length() > 0 and value.length() <= limit and value.strip_escapes() == value


static func _id(value: Variant) -> bool:
	return value is String and value.length() == 15 and value.begins_with("D") and value.substr(1).is_valid_hex_number(false)


static func _members(items: Variant, limit: int) -> bool:
	if items is not Array or items.size() > limit:
		return false
	for row in items:
		if (row is not Dictionary or not _id(row.get("id")) or not _name(row.get("name"))
				or row.get("online", false) is not bool or row.get("following", false) is not bool
				or (row.has("code") and (row.code is not String or not Protocol.valid_code(row.code)))):
			return false
	return true


static func _valid_profile(data: Dictionary) -> bool:
	if (not _name(data.get("name")) or not _id(data.get("id")) or data.get("temporary") is not bool
			or (data.get("leader") != "" and not _id(data.get("leader")))):
		return false
	for group in ["friends", "requests", "blocked"]:
		if not _members(data.get(group), 40):
			return false
	if data.has("club"):
		var club: Variant = data.club
		if (club is not Dictionary or not _id(club.get("owner")) or not _name(club.get("name"), 22)
				or not Protocol._whole(club.get("color"), 0, 8) or not Protocol._whole(club.get("emblem"), 0, 5)
				or not _members(club.get("members"), 20)
				or (club.has("invite") and (club.invite is not String or not Cloud.valid_secret(club.invite, "C-")))):
			return false
		club.color = int(club.color)
		club.emblem = int(club.emblem)
	return true


static func _valid_courses(rows: Variant) -> bool:
	if rows is not Array or rows.size() > 100:
		return false
	# Check compact bytes here and build only a selected course in the UI.
	# Reusing an ID with another design could send a vote to the wrong track.
	var seen := {}
	var plan := Blueprint.new()
	for c in rows:
		if (c is not Dictionary or not _name(c.get("name"), 28) or not _name(c.get("author"))
				or not _name(c.get("id")) or not _name(c.get("track"), Blueprint.MAX_CODE)
				or c.id in seen or c.id != c.track.sha256_text().left(16) or not plan.read(c.track)
				or not Protocol._whole(c.get("votes"), 0, 1024)
				or not Protocol._whole(c.get("stars"), 0, 5) or not (c.get("rating") is float or c.get("rating") is int)
				or not is_finite(c.rating) or c.rating < 0 or c.rating > 5 or c.get("mine") is not bool
				or c.get("favorite") is not bool or c.get("featured") is not bool
				or c.featured != seen.is_empty() or (c.mine and c.stars > 0)
				or (c.votes == 0 and (c.rating != 0 or c.stars != 0)) or (c.votes > 0 and c.rating < 1)):
			return false
		seen[c.id] = true
		c.votes = int(c.votes)
		c.stars = int(c.stars)
	return true
