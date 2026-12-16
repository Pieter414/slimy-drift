extends VBoxContainer
## Occupied seats, readiness and the last setup change share a fixed area.
## Only roster snapshots affect these values. Ping packets never reset them.
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const Crew := preload("res://client/game/crew.gd")
var _progress := ProgressBar.new()
var _message := UI.label("", 16, true)
var _timer := Timer.new()
var _last := {}
var _default := ""
var _anim: Tween
var _current := -1.
var _normal := UI.shape(UI.SOFT, 9, 0, 5)
var _notice := UI.shape(UI.MINT, 9, 0, 5)


func _ready() -> void:
	name = "RoomStatus"
	add_theme_constant_override("separation", 7)
	_progress.name = "ReadyProgress"
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 8
	_progress.max_value = 1.
	_progress.step = .001
	_progress.add_theme_stylebox_override("background", UI.shape(UI.SOFT, 4))
	_progress.add_theme_stylebox_override("fill", UI.shape(Color("0ba477"), 4))
	add_child(_progress)
	_message.name = "Update"
	_message.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	_message.accessibility_live = AccessibilityServer.LIVE_POLITE
	_message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_message.custom_minimum_size.y = 34
	_message.add_theme_stylebox_override("normal", _normal)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_message)
	_timer.one_shot = true
	_timer.timeout.connect(_restore)
	add_child(_timer)


func clear() -> void:
	if _anim:
		_anim.kill()
		_anim = null
	_timer.stop()
	_message.text = ""
	_message.tooltip_text = ""
	_progress.value = 0.
	_last.clear()
	_current = -1.
	_default = ""


func update_grid(people: Array[Dictionary], local: int, active: bool) -> void:
	var ready_count := 0
	var host_name := "Host"
	var waiting := ""
	var seats := {}
	for seat in people:
		if seat.id == GameSession.host_id:
			host_name = seat.name
		if seat.ready and seat.online:
			ready_count += 1
		elif waiting.is_empty():
			waiting = seat.name
		seats[seat.id] = [seat.get("team", seat.id), seat.get("controls", Crew.ALL)]
	var count := people.size()
	var ratio := float(ready_count) / maxi(count, 1)
	_progress.accessibility_name = "%d of %d players ready" % [ready_count, count]
	if ratio != _current:
		if _anim:
			_anim.kill()
		if Profile.reduced_motion or _current < 0.:
			_progress.value = ratio
		else:
			_anim = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_anim.tween_property(_progress, "value", ratio, .22)
		_current = ratio
	var next := {
		"host": GameSession.host_id, "track": GameSession.track_id, "laps": GameSession.laps,
		"mode": GameSession.mode, "adaptive": GameSession.adaptive,
		"options": GameSession.options.duplicate(true), "seats": seats, "listed": GameSession.listed,
	}
	var change := _change(next, host_name, local)
	_last = next
	_default = "%d / %d ready" % [ready_count, count]
	if not active:
		_default += "   ·   Reconnecting to the room…"
	elif ready_count == count:
		_default += "   ·   Everyone is ready" if GameSession.is_host() else "   ·   Waiting for %s to start" % host_name
	elif ready_count + 1 == count:
		_default += "   ·   Waiting for " + waiting
	else:
		_default += "   ·   Host   " + host_name
	if not active:
		_timer.stop()
	elif not change.is_empty():
		_message.text = change
		_message.tooltip_text = change
		_message.add_theme_stylebox_override("normal", _notice)
		_timer.start(4.2)
	if _timer.is_stopped():
		_restore()


func _restore() -> void:
	_message.text = _default
	_message.tooltip_text = _default
	_message.add_theme_stylebox_override("normal", _normal)


func _change(next: Dictionary, host_name: String, local: int) -> String:
	if _last.is_empty():
		return ""
	if _last.host != next.host:
		return "You are now the host" if next.host == local else "%s is now the host" % host_name
	if _last.listed != next.listed:
		if not next.listed:
			return "Private again   ·   Your room code still works"
		return "Public   ·   Listed while seats are available"
	var summary := ""
	if _last.track != next.track:
		summary = "New circuit   " + Data.route(next.track).name
	elif _last.mode != next.mode:
		summary = "New crew mode   " + Crew.mode_name(next.mode)
	elif _last.laps != next.laps:
		summary = "Now %d %s" % [next.laps, "lap" if next.laps == 1 else "laps"]
	elif _last.adaptive != next.adaptive:
		summary = "Adaptive racing " + ("on" if next.adaptive else "off")
	elif _last.options != next.options:
		if _last.options.get("event", "") != next.options.get("event", ""):
			summary = "New event   " + Events.title(next.options.get("event", ""))
		elif (_last.options.mods ^ next.options.mods) & Rules.REVERSE:
			summary = "Circuit reversed" if next.options.mods & Rules.REVERSE else "Driving forward again"
		else:
			summary = "Race rules changed"
	elif _last.seats.has(local) and next.seats.has(local) and _last.seats[local] != next.seats[local]:
		summary = "Your seat changed   ·   Check your controls"
	if summary.is_empty():
		return ""
	return summary + "   ·   Ready up again"
