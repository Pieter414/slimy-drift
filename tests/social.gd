extends SceneTree

const Social := preload("res://client/network/social.gd")
const QR := preload("res://client/ui/invite_qr.gd")
const Session := preload("res://client/network/game_session.gd")
const Online := preload("res://client/driving/online_race.gd")
const FILE := "user://__slimmy_test_presets.json"
const CODE := "ABCDEF"

var host := Session.new()
var guest := Session.new()
var errors := []
var reactions := []


func _initialize() -> void:
	Engine.max_fps = 120
	_run.call_deferred()


func _run() -> void:
	var url := Social.invite("wss://play.example.org/ws", CODE)
	var grid := QR.new()
	var pic := grid.image(url)
	if url != "https://play.example.org/#join=" + CODE or pic.get_width() != 45 or grid.cells.has(2):
		return _fail("QR")
	if Social.invite("ws://127.0.0.1:8787/ws", CODE) != CODE or grid.image("a".repeat(107)) != null:
		return _fail("local or long URLs")
	if (Social.invite("wss://play.example.org/custom/ws", CODE) != CODE
		or Social.invite("wss://play.example.org:8443/ws", CODE) != "https://play.example.org:8443/#join=" + CODE):
		return _fail("Web origin with a path or custom port")
	for seat in [host, guest]:
		root.add_child(seat)
		seat.error_received.connect(errors.append)
	host.create_room("Guest")
	if not await _until("create", func(): return host.is_host()):
		return
	var directory := load("res://client/ui/room_browser.gd")
	var window = directory.new()
	root.add_child(window)
	if not await _until("browse private", func(): return window._socket == null):
		return
	if not window.detail.text.contains("0 open"):
		return _fail("private room was listed")
	host.set_listing(true)
	if not await _until("listed", func(): return host.listed):
		return
	window._scan()
	if not await _until("browse", func(): return window._socket == null):
		return
	var join: Button = window.find_child("Room_" + host.room_code, true, false)
	if not join:
		return _fail("missing directory row")
	window.chosen.connect(func(code): guest.join_room("Driver", code))
	join.pressed.emit()
	if not await _until("join", func(): return guest.listed and host.players.size() == 2):
		return
	var setup := Social.preset(host)
	setup.track = "port"
	setup.laps = 2
	setup.event = "wrong_way"
	setup.start_rules = {"order": "custom", "slots": "10", "limit": 75, "countdown": 5}
	setup.token = "EXCLUDED"
	setup.listed = false
	if not Social.save_slot(1, setup, FILE):
		return _fail("save")
	var slot: Dictionary = Social.load_slots(FILE)[1]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	if slot.has("token") or slot.has("listed") or slot.get("track") != "port" or slot.get("start_rules") != setup.start_rules:
		return _fail("private preset data")
	guest.set_ready(true)
	if not await _until("guest ready", func(): return host.players[1].ready):
		return
	host.use_preset(slot)
	if not await _until("preset", func(): return guest.track_id == "port" and guest.laps == 2 and not guest.players[1].ready and guest.options.event == "wrong_way"):
		return
	if not guest.listed or not guest.supports_start_rules or guest.options.get("start_rules") != setup.start_rules:
		return _fail("preset visibility or grid")
	host.set_listing(false)
	if not await _until("private again", func(): return not guest.listed):
		return
	window._scan()
	if not await _until("browse after unlisting", func(): return window._socket == null):
		return
	if not window.detail.text.contains("0 open") or window.find_child("Room_" + host.room_code, true, false):
		return _fail("private code remained in the browser")
	window.queue_free()
	host.set_ready(true)
	guest.set_ready(true)
	if not await _until("ready", func(): return host.players.all(func(p): return p.ready)):
		return
	host.start_race()
	if not await _until("grid snapshot", func(): return not guest.snapshot.is_empty()):
		return
	var view := Online.new(guest)
	if not await _until("five lights", func(): return view.frame.phase == "countdown"):
		return
	if (guest.phase != "intro" or view.frame.time_ms < -5000 or view.frame.time_ms >= -3000
		or view.frame.cars[0].place != 2 or not view.frame.cars[0].opposite or view.frame.cars[1].place != 1):
		return _fail("configured lights and opposing positions")
	if not await _until("start", func(): return host.phase == "racing" and guest.phase == "racing"):
		return
	if view.frame.phase != "racing" or view.frame.time_ms + view.frame.remaining_ms != 75000:
		return _fail("shared green flag and race limit")
	guest.reaction_received.connect(func(id, cue): reactions.append([id, cue]))
	host.react("nice")
	host._send({"type": "react", "cue": "foul"})
	if not await _until("react", func(): return reactions.size() > 0):
		return
	await create_timer(0.25).timeout
	if reactions != [[1, "nice"]] or host.snapshot.cars[0].opposite == host.snapshot.cars[1].opposite:
		return _fail("reaction throttling or opposite start")
	host.leave_room()
	guest.leave_room()
	if not await _until("leave", func(): return host._socket == null and guest._socket == null):
		return
	print("QR, public browsing, host consent, private presets, opposing grids and throttled reactions passed")
	quit()


func _until(stage: String, condition: Callable) -> bool:
	var end := Time.get_ticks_msec() + 16_000
	while errors.is_empty() and not condition.call() and Time.get_ticks_msec() < end:
		await process_frame
	if errors.size() or not condition.call():
		_fail(stage)
		return false
	return true


func _fail(stage: String) -> void:
	push_error("Social test failed at %s, errors %s" % [stage, errors])
	quit(1)
