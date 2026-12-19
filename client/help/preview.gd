extends Control
## Looping diagrams share one canvas. Only the Cars chapter uses a 3D
## turntable. Previews never start an online session or a gameplay clock.
const Collection := preload("res://client/help/collection_preview.gd")
const UI := preload("res://client/ui/widgets.gd")
const Data := preload("res://client/game/catalog.gd")
const MINT := Color("62f9c5")
const GOLD := Color("ffd95a")
const RED := Color("ff728c")
const SKY := Color("9edcff")
const DARK := Color("23183f")
const PAPER := Color("fffcf6")
const W := 468.0
const H := 188.0
var _collection: Collection
var demo := ""
var seconds := 0.0
var playing := true
var _last := -1
var _pictures: Dictionary = {}
var _font := UI.STYLE.get_font("font", "Heading")


func _ready() -> void:
	playing = not get_node("/root/Profile").reduced_motion
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(W, H)
	resized.connect(queue_redraw)
	visibility_changed.connect(_visibility)
	_visibility()


func _visibility() -> void:
	set_process(is_visible_in_tree() and playing and (not _collection or not _collection.visible))


func show_demo(key: String) -> void:
	demo = key
	_pictures.clear()
	if key == "navigation":
		for icon in ["flag", "online", "garage", "studio", "settings"]:
			_pictures[icon] = UI.icon(icon)
	elif key == "favorites":
		for icon in ["star_fill", "star"]:
			_pictures[icon] = UI.icon(icon)
	if key.begins_with("car/") or key.begins_with("track/"):
		if not _collection:
			_collection = Collection.new()
			add_child(_collection)
			_collection.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_collection.show()
		_collection.select(key)
		_collection.pause(not playing)
	elif _collection:
		_collection.hide()
	_visibility()
	seconds = 0.0 if playing else 2.4
	_last = -1
	queue_redraw()


func pause(value: bool) -> void:
	playing = not value
	if _collection:
		_collection.pause(value)
	_visibility()


func _process(delta: float) -> void:
	seconds = fmod(seconds + delta, 6.0)
	var frame := int(seconds * 30)
	if frame != _last:
		_last = frame
		queue_redraw()


func _box(x: float, y: float, w: float, h: float, tint: Color, r := 4) -> void:
	var rect := Rect2(x, y, w, h)
	if r <= 0:
		draw_rect(rect, tint)
		return
	var radius := minf(r, minf(w, h) / 2)
	draw_rect(Rect2(x + radius, y, w - 2 * radius, h), tint)
	draw_rect(Rect2(x, y + radius, w, h - 2 * radius), tint)
	for cx in [x + radius, x + w - radius]:
		for cy in [y + radius, y + h - radius]:
			draw_circle(Vector2(cx, cy), radius, tint, true, -1, true)


func _badge(text: String, x: float, y: float, tint := MINT) -> void:
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 20
	x = clampf(x, 8 + width / 2, W - 8 - width / 2)
	_box(x - width / 2, y - 12, width, 25, tint, 8)
	draw_string(_font, Vector2(x - width / 2, y + 5), text, HORIZONTAL_ALIGNMENT_CENTER, width, 15, DARK)


func _car(x: float, y: float, tint: Color, yaw := 0.0, scale_by := 1.0, bus := false) -> void:
	draw_circle(Vector2(x, y + 5), 18 * scale_by, Color(0, 0, 0, 0.2))
	draw_set_transform(Vector2(x, y), yaw, Vector2.ONE * scale_by)
	var body := 46.0 if bus else 29.0
	for i in [-1, 1]:
		for j in [-1, 1]:
			_box((body - 11) * i - 6, j * 16 - 3, 13, 7, DARK)
	_box(-body - 2, -17, body * 2 + 4, 34, DARK, 10)
	_box(-body, -15, body * 2, 30, tint, 9)
	_box(-body + 7, -13, body * 2 - 22, 26, DARK, 7)
	_box(-body + 12, -12, body * 2 - 39, 24, tint.lightened(.16), 5)
	for side in [-1, 1]:
		_box(body - 5, side * 9 - 3, 5, 7, PAPER)
		_box(-body + 1, side * 9 - 3, 4, 7, RED if tint != RED else GOLD)
	draw_circle(Vector2(-3, 0), 9, DARK)
	draw_circle(Vector2(-3, 0), 7, MINT)
	for i in [-1, 1]:
		draw_circle(Vector2(0, 3 * i), 1.4, DARK)
	draw_set_transform(Vector2.ZERO)


func _gate(x: float, y: float, color := MINT) -> void:
	draw_arc(Vector2(x, y), 33, 0, TAU, 40, DARK, 10, true)
	draw_arc(Vector2(x, y), 33, 0, TAU, 40, color, 6, true)


func _track(t: float, narrow: float, night: bool) -> void:
	_box(0, 0, W, H, Color("211539") if night else Color("423181"), 18)
	for i in 17:
		var x := fposmod(i * 91.0 - t * 320, W - 44) + 22
		var y := 17 if i % 2 else 172
		draw_circle(Vector2(x, y), 7 + i % 9, Color("2d2154") if night else Color("6755b4"))
	_box(0, 34 + narrow, W, 120 - narrow * 2, Color("1f1b45") if night else Color("292845"), 0)
	for y in [35 + narrow, 151 - narrow]:
		draw_line(Vector2(0, y), Vector2(W, y), Color("8d88c5"), 3)
		for i in 8:
			var x := fmod(i * 64.0 + 512 - t * 640 + 1024, 512) - 32
			_box(x, y - 2, 30, 4, MINT if y < 90 else RED, 0)
	for i in 10:
		var x := fposmod(i * 52.0 - t * 780, 520) - 28
		_box(x, 92, 24, 4, Color("57537d"), 2)


# The two bumpers meet at 42% of the loop. Keep the handoff, hit meter
# and change of color on that frame so pausing the example is meaningful.
func _contact_demo(t: float) -> void:
	var approach := smoothstep(.02, .42, t)
	var separate := smoothstep(.46, .9, t)
	var hit := t >= .42
	var a := Vector2(64 + 138 * approach + 41 * separate, 122 - 21 * approach + 19 * separate)
	var b := Vector2(258 + 125 * separate, 65 + 18 * approach - 21 * separate)
	var first := GOLD
	var second := RED
	var angle := 0.
	var upper := ""
	var lower := ""
	match demo:
		"potato":
			upper = "PASS IT!" if not hit else "PULL CLEAR"
			lower = "FUSE  •  %d s" % ceili(6 - 6 * t)
		"infection":
			first = MINT
			second = MINT if hit else RED
			upper = "TAG A CLEAN CAR" if not hit else "BOTH INFECTED"
		"crown":
			upper = "STEAL THE CROWN" if not hit else "STAY ABOVE 10.8 km/h"
			lower = "HELD  %.1f s" % ((t - .42) * 6.) if hit else ""
		"bounty":
			b.y += 97 * separate
			angle = -1.4 * separate
			upper = "YOUR TARGET" if not hit else "SHOVE OFF WITHIN 4 s"
			lower = "+1 BOUNTY" if b.y > 153 else ""
		"cops":
			first = SKY
			a.y = 95.
			b = Vector2(a.x + 60 + (1. - approach) * 111, 95.)
			upper = "CLOSE IN" if not hit else "HOLD BELOW 18 km/h"
			if hit:
				var pin := mini(100, 30 + int((t - .42) * 180.))
				lower = "ARREST  %d%%" % pin if pin < 100 else "CAUGHT!"
		"delivery":
			upper = "PROTECT YOUR LOAD"
			lower = "CARGO  75%" if hit else "CARGO  100%"
	if demo == "bounty" and b.y <= 153:
		_gate(b.x, b.y, GOLD)
		for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(b + axis * 25, b + axis * 42, GOLD, 4, true)
	_car(a.x, a.y, first)
	_car(b.x, b.y, second, angle)
	if hit and t < .49:
		draw_arc(a + Vector2(30, -4), 3 + (t - .42) * 310, 0, TAU, 22, PAPER, 3, true)
	match demo:
		"potato":
			var p := (b if hit else a) + Vector2(0, -27)
			draw_circle(p, 14, DARK)
			draw_circle(p, 11, Color("ffa063"))
			draw_circle(p - Vector2(4, 3), 2, DARK)
			draw_circle(p + Vector2(3, 4), 2, DARK)
			draw_line(p + Vector2(5, -10), p + Vector2(10, -17), GOLD, 3, true)
			draw_circle(p + Vector2(10, -17), 4 + sin(t * 74), RED)
		"crown":
			var p := (a if hit else b) + Vector2(0, -29)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-12, 7), p + Vector2(-16, -9),
				p + Vector2(-6, -2), p + Vector2(0, -13), p + Vector2(6, -2),
				p + Vector2(16, -9), p + Vector2(12, 7)]), GOLD)
			draw_circle(p + Vector2(0, 2), 3, RED)
		"cops":
			_box(a.x - 17, a.y - 13, 7, 26, PAPER)
			_box(a.x - 17, a.y - 13, 7, 13, RED if int(t * 12) % 2 else SKY)
		"delivery":
			_box(a.x - 31, a.y - 12, 21, 24, Color("ac493e"))
			_box(a.x - 29, a.y - 10, 17, 20, Color("ff9356"))
			_box(a.x - 22, a.y - 10, 4, 20, PAPER)
	_badge(upper, W / 2, 18)
	if lower != "":
		_badge(lower, W / 2, 170, GOLD)


func _axles(t: float) -> void:
	var opposite := t < .5
	var response := sin(t * TAU)
	var center := Vector2(232, 94 - (0 if opposite else response * 23))
	var angle := .5 * response if opposite else 0.
	_car(center.x, center.y, GOLD, angle, 1.38)
	for side in [-1, 1]:
		var direction: int = side if opposite else 1
		var p := center + Vector2(72 * side, 0).rotated(angle)
		var arrow := Vector2(0, direction * 16)
		draw_line(p - arrow, p + arrow, PAPER, 4, true)
		draw_polyline(PackedVector2Array([p + arrow + Vector2(-8, -8 * direction),
			p + arrow, p + arrow + Vector2(8, -8 * direction)]), PAPER, 4, true)
	_badge("P2  •  REAR", 77, 94, RED)
	_badge("P1  •  FRONT", 389, 94)
	_badge("OPPOSITE  •  TURN" if opposite else "TOGETHER  •  SLIDE", W / 2, 18)


func _sabotage(t: float) -> void:
	var armed := t >= .45
	var fired := t >= .73
	var push := smoothstep(.73, .94, t)
	var x := 77 + 312 * (t - .45) / .55 if armed else 82 + 158 * smoothstep(0., .42, t)
	_gate(236, 94, Color("cf89ff") if armed else MINT)
	if armed or t > .2:
		_box(214, 90, 48, 50, Color("735489") if fired else Color("ae54ff"), 7)
		for y in [98, 111, 124]:
			draw_polyline(PackedVector2Array([Vector2(224, y), Vector2(238, y + 8), Vector2(252, y)]), PAPER, 4)
	if t > .11 and t < .3:
		draw_arc(Vector2(x, 114), 35 + (t - .11) * 112, -.65, .65, 18, GOLD, 4, true)
	_car(x, 113 + 50 * push, RED if armed else GOLD, 1.1 * push)
	_badge("NEXT LAP  •  TRAP LIVE" if armed else "HONK TO MARK THIS LANE", W / 2, 18)


func _kiri(t: float) -> void:
	var pickup := t < .5
	var phase := fposmod(t * 2., 1.)
	var x := 50 + 158 * smoothstep(.0, .44, phase) + 52 * phase + 158 * smoothstep(.56, 1., phase)
	var tint := MINT if pickup else GOLD
	_gate(235, 94, tint)
	_box(181, 130, 109, 18, tint)
	_car(x, 98, GOLD, 0, 1., true)
	var step := smoothstep(.41, .57, phase)
	var rider := Vector2(235, 139).lerp(Vector2(x - 22, 95), step if pickup else 1. - step)
	draw_circle(rider, 11, DARK)
	draw_circle(rider, 9, MINT)
	for i in [-1, 1]:
		draw_circle(rider + Vector2(3 * i, -1), 1.8, DARK)
	_badge("RING 1  •  PICK UP" if pickup else "RING 3  •  DROP OFF", W / 2, 18)
	_badge("+1 FARE" if not pickup and phase > .5 else "32 km/h MAX AT STOPS", W / 2, 170, GOLD)


func _boss(t: float) -> void:
	var across := smoothstep(.08, .54, t)
	var paused := t > .54
	var x := 48. + 84. * across
	var pulse := sin(8. * PI * t) * 3.
	draw_circle(Vector2(x - 7, 94), 45. + pulse, MINT)
	for i in [-1, 1]:
		draw_circle(Vector2(x - 20, 94 + i * 36), 20. - pulse, MINT)
		draw_circle(Vector2(x + 5, 94 + i * 17), 11, PAPER)
		draw_circle(Vector2(x + 9, 94 + i * 17), 6, DARK)
		draw_circle(Vector2(x - 20, 94 + i * 20), 6, PAPER)
	draw_arc(Vector2(x + 13, 94), 9, -.95, .95, 16, DARK, 4., true)
	_gate(239, 94)
	_car(185 + 183 * t, 68, SKY)
	_car(151 + 164 * t, 119, GOLD)
	_badge("CHASE PAUSED" if paused else "OUTRUN THE BOSS", W / 2, 18)
	_badge("+3 s TOGETHER" if paused else "EVERY RING HELPS", W / 2, 170, GOLD)


func _convoy(t: float) -> void:
	var impact := smoothstep(.05, .29, t)
	var separate := smoothstep(.3, .72, t)
	var repair := smoothstep(.79, .97, t)
	var x := 204. + 131. * t
	_car(x, 91, MINT, 0, 1., true)
	_box(x - 41, 80, 27, 22, Color("e79151"))
	_box(x - 31, 80, 6, 22, PAPER)
	_car(x - 148 + impact * 74 - separate * 109, 74 - separate * 20, RED, -.42 * separate)
	_car(x + 47 - 46 * separate, 139, SKY)
	_badge("HIT THE TRUCK" if t < .3 else "ESCORT WITHIN 12 m", W / 2, 18)
	var hp := 100 if t < .29 else 84 + roundi(repair * 2.)
	_badge("CARGO  %d%%" % hp, W / 2, 170, GOLD)


func _teams(t: float) -> void:
	for i in 12:
		_box(321 + 10 * (i % 2), 35 + i * 10, 10, 10, PAPER, 0)
	var mint_points := 0
	var cherry_points := 0
	for i in 3:
		var x := 176 + t * 255 - i * 48
		_car(x, 57 + 37 * i, RED if i == 1 else MINT, 0, .88)
		if x > 326:
			if i == 1:
				cherry_points = 18
			else:
				mint_points += 25 if i == 0 else 15
	_badge("EVERY FINISH COUNTS", W / 2, 18)
	_badge("MINT  %d" % mint_points, 140, 170)
	_badge("CHERRY  %d" % cherry_points, 328, 170, RED)


func _menu_demo(t: float) -> void:
	_box(0, 0, W, H, DARK, 18)
	match demo:
		"navigation":
			var labels := ["Race", "Multiplayer", "Garage", "Studio", "Settings"]
			var selected := floori(t * 5.)
			var ids := _pictures.keys()
			for i in ids.size():
				var x := 34. + i * 84.
				var focus := selected == i
				_box(x, 44, 62, 64, GOLD if focus else Color("533c87"), 13)
				draw_texture_rect(_pictures[ids[i]], Rect2(x+18, 63, 26, 26), false, DARK if focus else PAPER)
			_badge(labels[selected], W * .5, 145, GOLD)
		"favorites":
			var saved := t > .25
			_box(70, 35, 328, 79, Color("514083"), 13)
			_car(130, 74, RED)
			_car(295, 74, SKY)
			draw_texture_rect(_pictures["star_fill" if saved else "star"], Rect2(174, 60, 26, 26), false, GOLD)
			draw_texture_rect(_pictures.star, Rect2(338, 60, 26, 26), false, PAPER)
			_badge("SAVED TO FAVORITES" if saved else "TAP THE STAR", W * .5, 147, GOLD)
		"compare_cars":
			var order := ["grt", "egg"]
			for i in 2:
				var x := 23. + 222. * i
				var ink := MINT if not i else GOLD
				_car(x + 95, 34, ink)
				_badge(Data.cars[order[i]].name, x + 95, 78, ink)
				for j in 2:
					var metric := "speed" if j == 0 else "grip"
					var fraction: float = Data.cars[order[i]][metric] / Data.maxima[metric]
					var y := 112. + 32. * j
					draw_string(_font, Vector2(x, y + 10.), "Speed" if j == 0 else "Grip",
						HORIZONTAL_ALIGNMENT_LEFT, -1, 15, PAPER)
					_box(x+62, y, 130, 10, Color("564679"))
					_box(x+62, y, maxf(8., 130. * fraction * smoothstep(.0, .22, t)), 10, ink)


func _draw() -> void:
	if _collection and _collection.visible:
		return
	var t := seconds / 6.0
	if demo in ["navigation", "favorites", "compare_cars"]:
		_menu_demo(t)
		return
	if demo == "bot_lab":
		_track(t, .0, false)
		var x := 70. + 318. * smoothstep(.1, .9, t)
		_car(x, 70, RED)
		_car(x, 120, GOLD)
		_badge("STAGE 2", x, 26, RED)
		_badge("PRO", x, 165, GOLD)
		return
	if demo == "quick":
		_track(t, .0, false)
		_car(48. + 364. * smoothstep(.1, .8, t), 96, GOLD)
		_badge("CURRENT CAR", 116., 35, GOLD)
		_badge("LAST SOLO SETUP", 345., 150, MINT)
		return
	var wave := sin(t * TAU)
	var s := smoothstep(.10, .68, t)
	var rule := int(demo.trim_prefix("rule/")) if demo.begins_with("rule/") else -1
	var night := rule == 34 or demo == "night"
	_track(t, 23.0 * t if rule == 22 else 0.0, night)
	var a := Vector2(121 + 85 * t, 116 + wave * 9)
	var b := Vector2(287 - 40 * t, 68 - wave * 10)
	var color := GOLD
	var rival := RED
	var spin := 0.0
	var reverse := false
	var show_b := true
	var scale_a := 1.0
	var upper := ""
	var lower := ""
	if rule >= 0:
		match rule:
			0, 11, 27, 28, 29:
				a.y = 95 + wave * 38
				spin = cos(t * TAU) * .62
				if rule in [27, 28]:
					for i in 22:
						draw_circle(Vector2(95 + i * 12, 87 + sin(i * 2.0) * 30), 18, Color("996150") if rule == 27 else Color("e8ba70"))
				if rule == 29:
					for i in 10:
						var x := float(i * 45 + 30)
						draw_line(Vector2(x, 51), Vector2(x - 14, 91 + wave * 28), SKY, 3)
				upper = {0:"SLIDE", 11:"STEERING FLIPS", 27:"SOFT GROUND", 28:"LOOSE SAND", 29:"WIND"}[rule]
			1, 21, 30:
				_box(196, 34, 94, 120, Color("131128"), 0)
				a.x = 42 + t * 384
				scale_a += .45 * sin(t * PI)
				show_b = false
				upper = "LONG JUMP" if rule == 1 else ("SPRINGS" if rule == 21 else "BRIDGE OUT")
				if rule == 21:
					scale_a += absf(sin(t * TAU * 2.0)) * 0.34
				if rule == 30 and t < .42:
					_box(196, 34, 94, 120, RED.lerp(GOLD, absf(wave)), 0)
			2, 10, 12, 17, 18, 33:
				var push := smoothstep(.4, .75, t)
				a.x = 115 + 112 * smoothstep(.05, .45, t)
				b.x = 267 + 195 * push
				b.y = 105 - 52 * push
				if rule == 12:
					draw_arc(a, 24 + fmod(t * 2, 1) * 95, 0, TAU, 48, MINT, 3)
				if rule == 10:
					scale_a += .5 * push
				if rule == 17:
					b.x = 378 - 97 * s
				if rule == 18:
					b.x += 94
				if rule == 33:
					draw_circle(a + Vector2(-40 * push, -21 - 27 * push), 10, DARK)
					spin = .5 * push
				upper = {2:"TRIPLE SHOVE", 10:"UP TO +50%", 12:"HORN PULSE", 17:"PULL", 18:"PUSH", 33:"BURST TIRE"}[rule]
			3, 4, 14, 15:
				scale_a = .56 if rule == 3 else 1.0
				if rule in [4, 14]:
					color = [MINT, SKY, GOLD, RED][int(t * 4)]
					rival = [RED, GOLD, SKY, MINT][int(t * 4)]
				if rule == 15:
					spin = -.4 * wave
					draw_circle(a - Vector2(80, 24), 9, DARK)
				upper = {3:"SMALLER HITBOX", 4:"LUCK OF THE DRAW", 14:"NEW LAP • NEW CAR", 15:"THREE WHEELS"}[rule]
			5:
				show_b = t < .68
				b = Vector2(104 - t * 105, 67)
				upper = "%02d s" % ceili(30 * (1.0 - t / .68)) if show_b else "LAST CAR OUT"
			6, 25:
				reverse = rule == 6 or t > .5
				upper = "←  REVERSE" if reverse else "NEXT LAP  →"
				spin = PI if reverse else 0.0
				a.x = W - a.x if reverse else a.x
			7, 16, 39:
				for i in 48:
					var start := Vector2(fposmod(i * 81.0 - 525 * t, W), fposmod(t * 882 + i * 53, H))
					draw_line(start, start + Vector2(-3, 8), SKY, 1.7)
				if rule == 16:
					a.y += 10 * sin(t * 144)
					b.y += 9 * cos(t * 144)
				upper = "QUAKE" if rule == 16 else ("DIRECTOR  •  STORM" if rule == 39 else "RAIN  →  SNOW")
			8:
				a.x += 130 * t * (2.0 - t)
				upper = "RELEASE GAS EARLY"
			9, 32:
				draw_line(a, b, MINT, 4, true)
				upper = "STAY CLOSE" if rule == 9 else "HONK TO TOW"
			13, 23:
				_box(210 + wave * 19, 34, 245, 120, Color("74658a"), 0)
				upper = "TURN LEFT" if rule != 23 else "32 m  •  FOG"
				show_b = false
			19:
				show_b = t < .5 or t > .75
				upper = "LISTEN" if not show_b else "12 s CYCLE"
			20, 24, 26:
				for i in 8:
					var x := fposmod(i * 20.0 - 120 * t, 160.0) + 86
					if rule == 24:
						if i % 4 == 0:
							_box(x, 57, 21, 22, Color("ff9253"))
							draw_line(Vector2(x, 57), Vector2(x + 21, 79), GOLD, 3)
					else:
						draw_circle(Vector2(x, 71 + sin(t * 4 + i) * 10), 17, MINT if rule == 20 else SKY)
				upper = {20:"AVOID THE TRAIL", 24:"DODGE THE CRATE", 26:"AQUAPLANING"}[rule]
			22:
				upper = "ROAD NARROWS"
			31:
				upper = "STOP ON MINT"
				_box(160, 86, 108, 62, MINT, 8)
				a.x = 120 + 90 * s
				_box(270, 113, 128 * s, 10, MINT)
			34:
				draw_colored_polygon(PackedVector2Array([a, a+Vector2(210, -69), a+Vector2(210, 29)]), Color(1, .92, .54, .44))
				upper = "LIGHTS ON"
			35:
				upper = "P1  •  GAS" if t < .5 else "P2  •  GAS"
				lower = "15 s  •  SWAP CONTROLS"
				color = GOLD if t < .5 else RED
			36:
				# In-game voice and quick calls both need the middle seat.
				var relay := int(t * 3)
				for i in 3:
					var tag := str(["NAVIGATOR", "MESSENGER", "DRIVER"][i])
					_badge(tag, 79 + i * 155, 18, MINT if relay == i else PAPER)
				for x in [155, 311]:
					draw_line(Vector2(x - 9, 18), Vector2(x + 9, 18), MINT, 3)
					draw_polyline(PackedVector2Array([Vector2(x + 2, 12), Vector2(x + 9, 18), Vector2(x + 2, 24)]), MINT, 3)
				var turn := smoothstep(.66, .97, t)
				a = Vector2(58 + 346 * t, 122 - 55 * turn)
				spin = -.55 * turn
				_box(154, 34, 314, 120, Color(.22, .15, .34, .72), 0)
				_badge("LEFT!", 79 + 155 * clampf(3.0 * t, 0.0, 2.0), 57, GOLD)
				show_b = false
				lower = ["SPOT THE TURN", "REPEAT THE CALL", "STEER LEFT"][relay]
			37:
				upper = "COOL" if t < .5 else "SHIFT UP"
				lower = "ENGINE  %d°" % roundi(97 - s * 28)
			38:
				spin = wave * .4
				upper = "LOOK INTO THE TURN"
	else:
		match demo:
			"herd", "traffic":
				a.x = 76 + 79 * smoothstep(0., .27, t) + 237 * smoothstep(.76, 1., t)
				show_b = false
				for i in (2 if demo == "herd" else 3):
					var v := Vector2(246., t * 420. - 55. - i * 61.)
					if demo == "traffic":
						_car(v.x, v.y, RED if i != 1 else SKY, PI * .5, .78)
					else:
						draw_colored_polygon(PackedVector2Array([v + Vector2(-24, -32), v + Vector2(-2, -10), v + Vector2(10, -12)]), MINT)
						draw_circle(v, 17., MINT)
						draw_circle(v + Vector2(5., 13.), 12., MINT)
						draw_circle(v + Vector2(12., 12.), 3., DARK)
						draw_circle(v + Vector2(-2., 12.), 3., DARK)
				upper = "AFTER THE THIRD CAR" if demo == "traffic" else "WAIT FOR BOTH"
			"fridge":
				var hit := Vector2(245, 124)
				show_b = false
				draw_circle(hit, 33, Color(RED, .45))
				draw_arc(hit, 26, 0., TAU, 32, RED, 4.)
				var y := -55. + 155. * smoothstep(.16, .5, t)
				_box(226., y, 38, 47, PAPER, 3)
				_box(226., y + 21, 38, 3, DARK, 0)
				_box(233., y + 6, 4, 11, DARK, 0)
				a = Vector2(60. + 343. * t, 122. - 61. * (smoothstep(0., .38, t) - smoothstep(.72, 1., t)))
				upper = "DODGE THE DROP"
			"wrong_way":
				a.x = 58 + 352 * t
				b.x = 410 - 352 * t
				reverse = true
				upper = "←  ONCOMING"
				lower = "YOUR RINGS  →"
			"potato", "infection", "crown", "bounty", "cops", "delivery":
				_contact_demo(t)
				return
			"arena":
				_box(0, 0, W, H, Color("443680"), 16)
				draw_circle(Vector2(234, 94), 95 - t * 22, RED)
				draw_circle(Vector2(234, 94), 88 - t * 22, DARK)
				a = Vector2(174 + 54 * s, 96)
				b = Vector2(264 + smoothstep(.43, .91, t) * 116, 96)
				upper = "STAY ON THE DISC"
				lower = "90 s  •  CLOSEST TO CENTER"
			"sabotage":
				_sabotage(t)
				return
			"slide":
				spin = .7 * wave
				show_b = false
				upper = "TAP DRIFT" if t < .25 else ("COUNTERSTEER" if t < .75 else "STRAIGHTEN")
				a.y += 34 * wave
				a.x = 60 + 350 * t
			"tandem":
				spin = .25 + .32 * wave
				a = Vector2(135 + 54 * t, 115 + 13 * wave)
				b = a + Vector2(114 - 45 * s, -42)
				for car: Vector2 in [a, b]:
					for i in [-1, 1]:
						var wheel := car + Vector2(-21, 10 * i).rotated(spin)
						draw_line(wheel, wheel - Vector2(84, 11 * wave), Color(DARK, .9), 5, true)
				draw_line(a, b, MINT, 3)
				upper = "SLIDE WITHIN 16 m"
				lower = "+%d GROUP POINTS" % int(360 * t + 240 * s)
			"relay", "crew", "hot_swap":
				show_b = false
				a = Vector2(198, 94)
				if demo == "relay":
					for x in [316., 500.]:
						_gate(x - t * 458, 94)
					color = GOLD if t < .66 else MINT
					upper = "DRIVER 1" if t < .66 else "DRIVER 2"
					lower = "TWO RINGS" if t < .26 else ("ONE RING LEFT" if t < .66 else "HANDOFF")
				else:
					var swap := demo == "hot_swap" and t > .5
					if demo == "hot_swap":
						_gate(395 - t * 394, 94)
					upper = "P2  •  GAS, BRAKE, DRIFT" if swap else "P1  •  GAS, BRAKE, DRIFT"
					lower = "P1  •  LEFT, RIGHT, RECOVER" if swap else "P2  •  LEFT, RIGHT, RECOVER"
					color = MINT if swap else GOLD
			"lava":
				var front := 38 + 114 * t
				_box(0, 35, front, 117, RED, 0)
				for i in 7:
					var p := Vector2(front, i * 15 + 47)
					var r := 17 + 6 * sin(t * 6 + i)
					draw_circle(p, r, GOLD)
					draw_circle(p - Vector2(5, 0), r, RED)
				a.x = 138 + 136 * t
				upper = "16 s HEAD START"
				lower = "STAY CLEAR OF LAVA"
			"boss":
				_boss(t)
				return
			"seek":
				draw_circle(Vector2(213, 94), 48, SKY)
				draw_circle(Vector2(213, 94), 38, DARK)
				a.x = 129
				b = Vector2(213, 94) + Vector2(112, 0).rotated((t - .5) * 1.5)
				upper = "20 s TO HIDE"
				lower = "90 s TO FIND EVERYONE"
				scale_a = .72
			"teams":
				_teams(t)
				return
			"convoy":
				_convoy(t)
				return
			"chained", "tow":
				var taut := wave > .24
				b.x = maxf(a.x + 95, 290 + 74 * wave)
				b.y = 80 - 14 * wave
				var last := a
				for i in range(1, 17):
					var f := i / 16.
					var knot := a.lerp(b, f)
					if not taut:
						knot.y += 26 * sin(f * PI)
					draw_line(last, knot, RED if taut else MINT, 5, true)
					if i % 2 == 1:
						draw_circle(knot, 3., DARK)
					last = knot
				upper = "EASE OFF" if taut else "SLACK"
				lower = "REGROUP BEYOND 44 m" if demo == "chained" else "HONK TO TOW"
			"kiri":
				_kiri(t)
				return
			"haunted", "ghost":
				var solid := demo == "haunted"
				var deflect := smoothstep(.42, .77, t) if solid else 0.
				a = Vector2(218 + t * 61, 94 + 35 * deflect)
				spin = .46 * deflect
				_car(414 - t * 271, 94 - 31 * deflect, Color("9980eb"), 0, .90)
				show_b = false
				upper = "YOUR OLD LAP" if solid else "FRIEND'S GHOST"
				lower = "SOLID BUMPERS" if solid else "PASS THROUGH"
			"double":
				_axles(t)
				return
			"journey":
				var leg := mini(3, int(t * 3) + 1)
				var fixing := smoothstep(.69, .95, t)
				var worn := t > .15 and t < .95
				a = Vector2(76 + 144 * smoothstep(0., .68, t), 91 + 28 * s)
				show_b = false
				if leg == 3:
					_box(166, 91, 108, 56, MINT, 8)
					_box(277, 121, 123 * fixing, 10, MINT)
				if worn:
					draw_circle(a - Vector2(38, 19), 8., RED)
					spin = .09 * sin(t * 73)
				upper = "STAGE  %d  /  3" % leg
				lower = "DAMAGE CARRIES OVER" if leg < 3 else ("REPAIR  •  2 s" if worn else "FIXED!")
			_:
				_gate(393 - 243 * t, 94)
				upper = "THROUGH THE RING"
	if rule == 30:
		lower = "WAIT FOR REPAIR"
	if show_b:
		_car(b.x, b.y, rival, PI if reverse else spin)
	_car(a.x, a.y, color, spin, scale_a)
	if not upper.is_empty():
		_badge(upper, W / 2, 18)
	if not lower.is_empty():
		_badge(lower, W / 2, 170, GOLD)
