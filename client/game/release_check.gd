extends Node
## One bounded, anonymous, read-only request. Never follow a URL returned by
## the feed, execute installers or include any player or room information.
signal checked(tag: String, status: String)
const API := "https://api.github.com/repos/slimmy-drift/slimy-drift/releases/latest"
const RELEASE := "https://github.com/slimmy-drift/slimy-drift/releases/tag/"
const BODY_LIMIT := 256 * 1024
const UNAVAILABLE := "Couldn’t check for updates. Try again later."
const CURRENT := "You’re up to date."
const RATE_LIMIT := "GitHub is busy. Try again later."
var current: String = ProjectSettings.get_setting("application/config/version", "")
var manual := false
var transport: Callable
var opener: Callable = OS.shell_open
var _request: HTTPRequest
var _busy := false
var _last_check := -1
var _last_tag := ""
var _last_status := ""


func _ready() -> void:
	add_to_group("release_check")


func available() -> bool:
	if transport.is_valid():
		return true
	# Tests, imported projects, headless runs and scripted captures stay offline.
	var args := OS.get_cmdline_args()
	return (
		Profile.persistent and not OS.has_feature("editor")
		and not args.has("--script") and not args.has("-s")
	)


func check(from_settings := false) -> void:
	manual = manual or from_settings
	if _busy:
		return
	if not available():
		checked.emit("", UNAVAILABLE)
		return
	var now := Time.get_ticks_msec()
	if _last_check >= 0 and now - _last_check < 30000:
		checked.emit(_last_tag, _last_status)
		return
	_busy = true
	if transport.is_valid():
		transport.call(API, _receive)
		return
	_request = HTTPRequest.new()
	_request.timeout = 6.
	_request.max_redirects = 0
	_request.body_size_limit = BODY_LIMIT
	add_child(_request)
	_request.request_completed.connect(_receive, CONNECT_ONE_SHOT)
	var headers := PackedStringArray(["Accept: application/vnd.github+json"])
	if not OS.has_feature("web"):
		headers.append("User-Agent: Slimmy-Drift")
	if _request.request(API, headers) != OK:
		_done("", UNAVAILABLE)


func _receive(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or body.size() > BODY_LIMIT:
		_done("", UNAVAILABLE)
		return
	if code != 200:
		_done("", RATE_LIMIT if code in [403, 429] else UNAVAILABLE)
		return
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		_done("", UNAVAILABLE)
		return
	var payload: Variant = json.data
	if (
		payload is not Dictionary or payload.get("tag_name") is not String
		or payload.get("draft") is not bool or payload.get("prerelease") is not bool
	):
		_done("", UNAVAILABLE)
		return
	var tag: String = payload.tag_name
	if not _stable_tag(tag) or payload.draft or payload.prerelease:
		_done("", UNAVAILABLE)
		return
	if newer(tag, current):
		_done(tag, "Slimmy Drift %s is available." % tag)
	else:
		_done("", CURRENT)


func _done(tag: String, status: String) -> void:
	if _request:
		_request.queue_free()
		_request = null
	_busy = false
	_last_check = Time.get_ticks_msec()
	_last_tag = tag
	_last_status = status
	checked.emit(tag, status)


static func _stable_tag(tag: String) -> bool:
	if not tag.begins_with("v") or tag.length() > 30:
		return false
	var parts := tag.substr(1).split(".")
	if parts.size() != 3:
		return false
	for part in parts:
		if part.length() > 9 or not part.is_valid_int() or part.to_int() < 0 or str(part.to_int()) != part:
			return false
	return true


## Compare the three numeric components, including 0.10 > 0.9. A stable
## release supersedes an installed preview of the same version.
static func newer(tag: String, installed: String) -> bool:
	var local := installed.trim_prefix("v").get_slice("+", 0)
	var core := local.get_slice("-", 0)
	if not _stable_tag(tag) or not _stable_tag("v" + core):
		return false
	var current_parts := core.split(".")
	var new_parts := tag.substr(1).split(".")
	for i in 3:
		if new_parts[i] != current_parts[i]:
			return new_parts[i].to_int() > current_parts[i].to_int()
	return local.length() > core.length() + 1


func open_release(tag: String) -> bool:
	if tag != _last_tag or not newer(tag, current):
		return false
	return opener.call(RELEASE + tag) == OK
