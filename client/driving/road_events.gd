extends RefCounted
## Objective rules mirrored by server/road_events.go. Only used to simulate
## local play. Online the only source of scores, jobs and traps is the host.
const Drive := preload("res://client/driving/drive_model.gd")
const GREEN := 540
const BUS_LIMIT := 32. / 3.6
const BOSS_ORIGIN := 50000
const BOSS_PACE := 155.
const TIMED := ["infection", "cops", "tandem", "crown", "bounty", "convoy", "boss"]
const SCORE := ["kiri", "crown", "bounty"]
const CONDITION := ["temp", "heat", "wear", "pull", "flat", "lost"]
const ROLES := ["", "Truck", "Raider", "Escort"]
var cooldown := 0
var stalled := 0
var boss_delay := 0


static func objective(id: String, s: Dictionary, _tick: int, job: int, meter: int, seconds: int) -> String:
	match id:
		"chained":
			return "Chain %d   ·   %d%% pull" % [job, meter] if not seconds else "Regroup!"
		"kiri":
			if job == 2 and seconds:
				return "Too fast!   ·   32 max"
			if s.gate in [1, 5]:
				return "Pick up   ·   32 km/h max"
			if job == 1:
				return "Drop %d   ·   32 km/h max" % (3 if s.gate <= 3 else 7)
			return "%d paid   ·   Pickup %d" % [meter, 5 if s.gate in [2, 3, 4] else 1]
		"haunted":
			return "Set your ghost lap" if s.lap == 1 else "Dodge solid ghosts!"
		"sabotage":
			var trap_id := int(s.get("_mission", 0))
			if trap_id:
				return "Next lap   ·   %d %s" % [(trap_id + 1) / 2, "left" if trap_id % 2 else "right"]
			if s.lap < s.get("_laps", 1):
				return "Honk to set a trap"
			return "Watch for traps!"
		"double":
			var rear := (job - 10) * 10
			return "Rear   ·   Straight" if not rear else "Rear   ·   %s %d%%" % ["Left" if rear < 0 else "Right", absi(rear)]
		"crown":
			if job and Vector2(s.vx, s.vz).length() <= 3.:
				return "Drive to keep it!"
			return "%s   ·   %.1f s" % ["Crowned!" if job else "Get crown", meter / 60.]
		"convoy":
			return "%s   ·   %d%% cargo" % [ROLES[clampi(job, 0, 3)], meter]
		"bounty":
			var target := str(s.get("_target_name", ""))
			return "%d   ·   Hit %s" % [meter, target.left(12)] if target else "%d claimed" % meter
		"boss":
			if seconds:
				return "Caught!   ·   %d lives" % job
			var gap := (float(s.progress) - (meter - BOSS_ORIGIN) / 100000.) * BOSS_PACE
			return "%d %s   ·   +%.1f s" % [job, "life" if job == 1 else "lives", maxf(0., gap)]
		"journey":
			return "Stage %d / %d   ·   Pit to fix" % [job, meter]
	return ""


static func setup(race: RefCounted, options: Dictionary) -> void:
	match race.event:
		"bounty":
			var wheel: Array = race.cars.duplicate()
			wheel.shuffle()
			for i in wheel.size():
				var s: Dictionary = wheel[i]
				s._claim = 0
				mission(s, wheel[(i + 1) % wheel.size()].id, race.players)
		"journey":
			var damage: Dictionary = options.get("condition", {})
			for s in race.cars:
				s.job = options.get("stage", 1)
				s.meter = options.get("rounds", 3)
				if s.id in damage:
					for key in CONDITION:
						s[key] = damage[s.id][key]
		"sabotage":
			for s in race.cars:
				s._mission = 0
				s._laps = race.laps


static func mission(s: Dictionary, id: int, roster: Array) -> void:
	if s.get("_mission", -1) == id:
		return
	s._mission = id
	s._target_name = ""
	for driver in roster:
		if driver.id == id:
			s._target_name = driver.name
			return


static func gate(race: RefCounted, s: Dictionary, before: int) -> void:
	var at := before % Drive.GATES
	match race.event:
		"kiri":
			if at % 2 == 0:
				return
			var slow := Vector2(s.vx, s.vz).length() <= BUS_LIMIT
			if at % 4 == 1:
				s.job = 1 if slow else 2
			elif s.job == 1:
				s.job = 3 if slow else 2
				if slow:
					s.meter += 1
			else:
				s.job = 0
			s.until = race.frame.tick + 135
		"sabotage":
			if at != 0 or before == 0 or before >= race.laps * Drive.GATES:
				return
			if s._mission == 0:
				s._mission = 1 + ((s.id - 1) * 5 + before / Drive.GATES * 3) % 14
			s.job = (s._mission + 1) / 2
			s.meter = 2 - s._mission % 2
			s.until = 0
			s._mission = 0


static func select_trap(s: Dictionary) -> void:
	if s._gates > (s._laps - 1) * Drive.GATES:
		return
	s._mission = maxi(1, s.gate) * 2 - int(s.near.offset < 0.)


static func trap(track: Dictionary, gate_id: int, lane: int) -> Transform3D:
	var i: int = gate_id * (track.path.size() / Drive.GATES)
	var p: Vector2 = track.path[i]
	var direction: Vector2 = (track.path[i + 1] - p).normalized()
	p += Vector2(-direction.y, direction.x) * (lane * 2 - 3) * track.half_width * .46
	var basis := Basis(Vector3.UP, atan2(-direction.x, -direction.y))
	return Transform3D(basis, Vector3(p.x, track.heights[i], p.y))


static func spring_traps(race: RefCounted) -> void:
	for owner in race.cars:
		if owner.job < 1 or owner.job >= Drive.GATES or owner.meter not in [1, 2] or owner.until > race.frame.tick:
			continue
		var pose := trap(race.track, owner.job, owner.meter)
		var side: int = owner.meter * 2 - 3
		for s in race.cars:
			if s.finish_ms != 0 or s.fall > 0 or s.protect > 0 or absf(s.y - pose.origin.y) > 1.5:
				continue
			if Vector2(s.x - pose.origin.x, s.z - pose.origin.z).length() > 1.78:
				continue
			s.vx += pose.basis.x.x * side * 8.5 / s.mass
			s.vz += pose.basis.x.z * side * 8.5 / s.mass
			Drive._impact(s, .68, side * 4.2, .25)
			owner.until = race.frame.tick + 180
			break


func hit(id: String, tick: int, a: Dictionary, b: Dictionary) -> void:
	match id:
		"convoy":
			if (a.job == 1 and b.job == 2) or (a.job == 2 and b.job == 1):
				var truck := a if a.job == 1 else b
				if tick >= truck.until:
					truck.meter = maxi(0, truck.meter - 12 - roundi(10 * truck.crash))
					truck.until = tick + 75
		"crown":
			if a.job != b.job and tick >= cooldown:
				var old := int(a.job)
				a.job = b.job
				b.job = old
				cooldown = tick + 75
				stalled = 0
		"bounty":
			if a._mission == b.id and not b.offroad:
				a._claim = tick + 240
			if b._mission == a.id and not a.offroad:
				b._claim = tick + 240


static func path_pose(track: Dictionary, progress: float) -> Transform3D:
	var n: int = track.path.size()
	var at := fposmod(progress, 1.) * n
	var i := floori(at) % n
	var j := (i + 1) % n
	var a: Vector2 = track.path[i]
	var b: Vector2 = track.path[j]
	var p := a.lerp(b, at - i)
	return Transform3D(Basis(Vector3.UP, atan2(a.x - b.x, a.y - b.y)),
		Vector3(p.x, lerpf(track.heights[i], track.heights[j], at - i), p.y))


static func crown_pose(track: Dictionary, tick: int) -> Transform3D:
	return path_pose(track, .015 + maxi(0, tick - GREEN) / (60. * 240.))


func _crown(race: RefCounted) -> void:
	var tick: int = race.frame.tick
	var holder := {}
	var leader := {}
	for s in race.cars:
		if s.job == 1:
			holder = s
		if s.finish_ms == 0 and (leader.is_empty() or s.progress > leader.progress):
			leader = s
	if holder.is_empty():
		var p := crown_pose(race.track, tick).origin
		var best := 4.2
		for s in race.cars:
			if s.finish_ms != 0 or s.fall > 0 or absf(s.y - p.y) > 2.8:
				continue
			var gap := Vector2(s.x - p.x, s.z - p.z).length()
			if gap < best:
				holder = s
				best = gap
		if holder.is_empty():
			return
		holder.job = 1
		cooldown = tick + 75
	if holder.finish_ms >= 0 and holder.fall == 0 and Vector2(holder.vx, holder.vz).length() > 3.:
		holder.meter += 1
		stalled = 0
	else:
		stalled += 1
	if not leader.is_empty() and (stalled >= 180 or holder.finish_ms < 0):
		holder.job = 0
		stalled = 0
		leader.job = 1
		cooldown = tick + 75


static func _bounty(race: RefCounted) -> void:
	for s in race.cars:
		if s.finish_ms < 0 or s._mission == 0:
			continue
		var target: Dictionary = race.cars[s._mission - 1]
		if s._claim >= race.frame.tick and (target.offroad or target.fall > 0):
			s.meter += 1
			s.until = race.frame.tick + 120
		elif target.finish_ms >= 0:
			continue
		s._claim = 0
		var next_id := 0
		for i in race.cars.size():
			var next: Dictionary = race.cars[(target.id + i) % race.cars.size()]
			if next.id != s.id and next.finish_ms == 0:
				next_id = next.id
				break
		mission(s, next_id, race.players)


func resolve_contest(race: RefCounted) -> void:
	if race.event == "crown":
		_crown(race)
	else:
		_bounty(race)
	var active := 0
	var done: bool = race.frame.tick >= race._frame_limit
	for s in race.cars:
		if s.finish_ms == 0:
			active += 1
		if s.finish_ms > 0:
			done = true
	if done or active <= 1:
		for s in race.cars:
			if s.finish_ms == 0:
				_win(race, s)


static func _win(race: RefCounted, s: Dictionary) -> void:
	s._finish_tick = race.frame.tick - GREEN
	race._finish(s, maxi(1, race.frame.time_ms))


static func _retire(race: RefCounted, s: Dictionary) -> void:
	s.retired_tick = race.frame.tick
	race._finish(s, -1)


static func truck_run(race: RefCounted) -> void:
	var truck: Dictionary = race.cars[0]
	var escorts := false
	var attackers := false
	for s in race.cars:
		if s.finish_ms != 0:
			continue
		if s.job == 2:
			attackers = true
		if (s.job == 3 and truck.meter > 0 and Vector2(truck.vx, truck.vz).length() > 2.
			and Vector2(s.x - truck.x, s.z - truck.z).length() < 12. and absf(s.y - truck.y) < 3.):
			escorts = true
	if escorts and race.frame.tick >= truck.until + 105 and race.frame.tick % 30 == 0:
		truck.meter = mini(100, truck.meter + 1)
	for s in race.cars:
		s.meter = truck.meter
	if truck.finish_ms == 0 and truck.meter > 0 and attackers and race.frame.tick < race._frame_limit:
		return
	var delivered: bool = truck.meter > 0 and (truck.finish_ms > 0 or (not attackers and truck.finish_ms == 0))
	for s in race.cars:
		if s.finish_ms < 0:
			continue
		if delivered == (s.job != 2):
			if s.finish_ms == 0:
				_win(race, s)
		else:
			_retire(race, s)


func slime_chase(race: RefCounted) -> void:
	var hearts: int = race.cars[0].job
	var gates := 0
	var racing := 0
	var retired := false
	for s in race.cars:
		if s.finish_ms < 0:
			retired = true
			continue
		gates += maxi(0, s._gates - 1)
		if s.finish_ms == 0:
			racing += 1
	var count: int = race.cars.size()
	boss_delay = mini(boss_delay + 1, gates * 180 / count)
	var delay := 16. + boss_delay / 60. + (mini(5, 2 + count) - hearts) * 14
	var front: float = ((race.frame.tick - GREEN) / 60. - delay) / BOSS_PACE
	if front >= 0:
		for s in race.cars:
			if s.finish_ms == 0 and s.progress <= front:
				hearts -= 1
				front -= 14. / BOSS_PACE
				for other in race.cars:
					other.until = race.frame.tick + 150
				break
	for s in race.cars:
		s.job = hearts
		s.meter = BOSS_ORIGIN + roundi(front * 100000.)
	if hearts > 0 and racing > 0 and not retired and race.frame.tick < race._frame_limit:
		return
	if hearts == 0 or racing > 0 or retired:
		for s in race.cars:
			if s.finish_ms >= 0:
				_retire(race, s)


static func pilot(race: RefCounted, s: Dictionary, axes: Vector2) -> Vector2:
	if s.fall > 0.:
		return axes
	var target := {}
	match race.event:
		"kiri":
			if s.gate % 2 == 1 and s.air == 0:
				var left: float = (s.gate / float(Drive.GATES) - s._previous) * race.course_for(s).distance
				if left >= 0 and left < 50:
					var cap := sqrt(6.4 * 6.4 + 2. * 7.2 * maxf(0., left - 4.))
					var speed := Vector2(s.vx, s.vz).length()
					if speed > cap - .75:
						axes.y = minf(axes.y, clampf((cap - speed) * .8, -1., .25))
		"sabotage":
			if s._mission == 0 and s.gate == 1 + ((s.id - 1) * 3 + s._gates / Drive.GATES) % 7:
				select_trap(s)
		"bounty":
			if s._mission > 0:
				target = race.cars[s._mission - 1]
		"crown":
			for other in race.cars:
				if other.job == 1:
					target = other
					break
		"convoy":
			if s.job == 2:
				target = race.cars[0]
			if s.job == 3:
				var truck: Dictionary = race.cars[0]
				if s.progress > truck.progress + .005 and Vector2(s.vx, s.vz).length() > 8:
					axes.y = minf(axes.y, -.4)
				for other in race.cars:
					if other.job == 2 and other.finish_ms == 0 and Vector2(other.x - truck.x, other.z - truck.z).length() < 10:
						target = other
						break
		"chained":
			if s.meter >= 55 and s.air == 0:
				for other in race.cars:
					if s.job == other.job and other.finish_ms == 0 and s.progress > other.progress + .005:
						axes.y = minf(axes.y, .05)
	if (not target.is_empty() and target.id != s.id and target.finish_ms == 0
		and s.protect == 0 and target.protect == 0 and absf(s.y - target.y) < 2.):
		var direction := Vector2(target.x - s.x, target.z - s.z) + Vector2(target.vx, target.vz) * .25
		var heading := Drive.forward(s.yaw)
		if direction.length() < 15 and heading.dot(direction) > 0:
			axes = Vector2(clampf(heading.angle_to(direction) * 2., -1., 1.), 1.)
	return axes
