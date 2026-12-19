extends RefCounted
## Match server/events.go. Online clients only predict deck contact.
## Capture state and win conditions always come from authoritative frames.
const Rules := preload("res://client/game/rules.gd")
const Data := preload("res://client/game/catalog.gd")
const Drive := preload("res://client/driving/drive_model.gd")
const RoadEvents := preload("res://client/driving/road_events.gd")
const Chain := preload("res://client/driving/chain.gd")
const GREEN := 540
const HIDE := 20 * 60
const DURATIONS := {"seek": 110, "arena": 90, "tandem": 150, "infection": 120, "crown": 90, "bounty": 90}
const IDS := [
	"", "wrong_way", "potato", "cops", "arena", "infection", "delivery", "tandem", "relay", "lava", "seek", "teams",
	"chained", "kiri", "haunted", "sabotage", "double", "crown", "convoy", "bounty", "boss", "journey",
]
const TITLES := [
	"Circuit", "Wrong Way", "Hot Potato", "Cops & Robbers", "Last Car Standing",
	"Infection", "Delivery Disaster", "Tandem Drift", "Relay Race",
	"The Floor Is Lava", "Hide and Seek", "Team Racing",
	"Chained Together", "Kiri Bang!", "Haunted Lap", "Road Sabotage", "Double Trouble",
	"King of the Hill", "Truck Convoy", "Bounty Hunter", "Boss Race", "Impossible Journey",
]
const HELP := [
	"Pass every glowing ring in order and cross the final line first.",
	"Alternate grid places race in opposite directions on the same road. Follow your rings to the finish.",
	"A collision passes the potato. When the 18-second fuse burns out, the holder drops out. Finish first or survive alone.",
	"Get a getaway car across the line or arrest every getaway driver. Hard hits and low-speed pins fill the arrest meter.",
	"Shove rivals off a shrinking disc. Be the last car left, or the closest to the center when time runs out.",
	"Infected cars spread slime on impact. Stay clean until time runs out or get a clean car across the finish.",
	"Deliver your cargo first. Crashes and recoveries cost cargo health. A broken load stops the car for a replacement.",
	"Drift together within 16 m to score. Lead on points when someone finishes or time runs out.",
	"One teammate drives at a time. Pass all six controls every two rings. Get your team across the line first.",
	"Stay ahead of the lava. The chase starts after 16 seconds. Cross the line first or be the last survivor.",
	"Hide behind giant drums for a 20-second head start. The seeker must tag every hider before time runs out.",
	"Mint against Cherry. Each finisher earns points for the team. The highest combined score wins.",
	"Elastic links join pairs or a final trio. Race the whole chain to the finish. Your last car sets the team's time.",
	"Run an angkot route. Pick up at rings 1 and 5. Drop off at 3 and 7. Finish with the most paid fares.",
	"Past laps return as solid ghosts. Race at least two laps and dodge earlier versions of everyone on the road.",
	"Honk to hide a trap at the next numbered ring on your side of the road. Avoid the traps next lap and finish first.",
	"The captain steers the front and recovers. The partner steers the rear and drifts. Both drivers get gas and brake.",
	"Take the crown and keep moving. The longest moving reign wins at the first finish or when time runs out.",
	"Deliver the truck's cargo before time runs out. Raiders win if they destroy the load or stop the delivery.",
	"Hit your marked target off the road within four seconds of contact. Lead on claims at the first finish or when time runs out.",
	"Outrun a giant slime, dinosaur or train. Bring everyone home before your team runs out of shared lives.",
	"Race a Grand Prix with Arcade or Hardcore damage. Heat, tire wear and damage follow you to the next circuit."
]
const MINT := Color("5dffd3")
const RED := Color("ff6576")
var cooldown := 0
var road := RoadEvents.new()


static func boss_kind(track_id: String) -> String:
	match track_id:
		"dino", "stone", "mesa", "grove", "dragon", "bali", "bromo", "puncak", "kelok", "bolivia", "caldera", "volcano":
			return "dino"
		"swiss", "jakarta", "shibuya", "neon", "sakura", "fuji", "paris", "monaco", "amalfi", "mudik", "port", "junction", "wall":
			return "train"
	return "slime"


static func title(id: String) -> String:
	return TITLES[maxi(0, IDS.find(id))]


## A stable margin for roof accessories, even during a crown handoff.
static func tag_lift(id: String) -> float:
	match id:
		"crown":
			return 1.275
		"convoy":
			return .943
	return .12


static func tip(id: String) -> String:
	return HELP[maxi(0, IDS.find(id))]


static func platform(id: String) -> bool:
	return id in ["arena", "seek"]


static func blocked(id: String, split_controls := false) -> int:
	# Both Pairs and Trios can contain a three-person crew, whose third
	# teammate normally owns the brake and drift. Relay gives one driver all six.
	var mask := Rules.NO_BRAKES if split_controls and id != "relay" else 0
	if platform(id):
		return (mask | Rules.DEATH | Rules.DOUBLE_BACK | Rules.SHRINKING | Rules.MUSICAL_CARS |
			Rules.SHARED_FATE | Rules.INVISIBLE | Rules.GRAVITY | Rules.BOUNCY | Rules.REVERSE |
			Rules.SURFACES | Rules.FUEL | Rules.BREAKAWAY | Rules.DIRECTOR | Rules.BLOWOUT | Rules.TOW)
	if id in ["cops", "infection", "potato", "lava", "tandem"]:
		return mask | Rules.DEATH
	match id:
		"chained":
			return mask | Rules.DEATH | Rules.DOUBLE_BACK | Rules.SHARED_FATE | Rules.INVISIBLE | Rules.TOW
		"kiri":
			return mask | Rules.DEATH | Rules.NO_BRAKES | Rules.GARAGE | Rules.MUSICAL_CARS
		"haunted":
			return mask | Rules.DOUBLE_BACK
		"sabotage":
			return mask | Rules.DOUBLE_BACK | Rules.EXPLOSIVE_HORN | Rules.TOW
		"double":
			return mask | Rules.BLIND_DRIVER | Rules.NO_BRAKES | Rules.CREW_EXTRAS
		"crown", "bounty":
			return mask | Rules.DEATH | Rules.DOUBLE_BACK | Rules.INVISIBLE
		"convoy":
			return mask | Rules.DEATH | Rules.DOUBLE_BACK | Rules.INVISIBLE | Rules.GARAGE | Rules.MUSICAL_CARS | Rules.TINY
		"boss":
			return mask | Rules.DEATH | Rules.DOUBLE_BACK
		"journey":
			return mask | Rules.DEATH | Rules.MUSICAL_CARS | Rules.GARAGE
	return (Rules.BLIND_DRIVER | Rules.CREW_EXTRAS) if id == "relay" else mask


## Keep the loading card and local grid in step with server/events.go.
static func grid_model(event: String, choice: String, first: bool) -> String:
	if event == "kiri":
		return "angkot"
	if event == "convoy" and first:
		return "oleng"
	return choice


static func needs_rivals(id: String, mods := 0) -> bool:
	return id not in ["", "delivery", "relay", "lava", "kiri", "haunted", "sabotage", "double", "boss", "journey"] or bool(mods & Rules.RIVAL_MODS)


static func rival_requirement(id: String, mods: int) -> String:
	if needs_rivals(id):
		return title(id)
	var names := Rules.names(mods & Rules.RIVAL_MODS)
	return names[0] if names else ""


static func allows_swap(id: String) -> bool:
	return id not in ["relay", "double"] and not platform(id)


static func choose(options: Dictionary, id: String, split_controls := false) -> void:
	options.event = id
	options.mods &= ~blocked(id, split_controls)
	if id == "journey":
		options.rounds = maxi(3, options.get("rounds", 1))
		if not options.mods & Rules.DAMAGE_MASK:
			options.mods |= Rules.ARCADE
	if not allows_swap(id):
		options.swap = false


## The miniature hull and visuals belong to this event. Leave the host's
## Tiny Trouble toggle alone when the room switches back to a normal race.
static func race_mods(id: String, mods: int) -> int:
	return mods | Rules.TINY if id == "seek" else mods


static func two_way(id: String, mods: int) -> bool:
	return id == "wrong_way" or bool(mods & Rules.DOUBLE_BACK)


static func route(id: String, event: String, mods: int, opposite := false) -> Dictionary:
	var reverse := bool(mods & Rules.REVERSE) != opposite
	return Data.two_way(id, reverse) if two_way(event, mods) else Data.route(id, reverse)


static func chaser(event: String, s: Dictionary) -> bool:
	return (event == "cops" and s.job == 2) or (event == "infection" and s.job == 1) or (event == "convoy" and s.job != 1)


static func spawn(track: Dictionary, event: String, position: int, count: int, start_place := 0) -> Dictionary:
	# Roster position owns the event role. Only the physical start can move.
	if not start_place:
		start_place = position
	var index := start_place
	var opposite := event == "wrong_way" and start_place % 2 == 0
	if event == "wrong_way":
		index -= (start_place + 1) % 2
	var course := Data.two_way(track.id, not track.reverse) if opposite else track
	var s := Drive.grid(course.path, index, course)
	s.id = position
	s.place = start_place
	s._start_place = start_place
	s.job = 0
	s.meter = 0
	s.until = 0
	s.opposite = opposite
	s._pin = 0
	match event:
		"teams", "cops":
			s.job = 1 + (position - 1) % 2
		"seek", "infection", "potato":
			if position == 1:
				s.job = 1
				if event == "potato":
					s.until = GREEN + 18 * 60
				if event == "seek":
					s.until = GREEN + HIDE
		"delivery":
			s.meter = 100
		"tandem", "chained":
			s.job = mini(1 + (position - 1) / 2, maxi(1, count / 2))
			s._tandem = event == "tandem"
		"boss":
			s.job = mini(5, 2 + count)
			s.meter = RoadEvents.BOSS_ORIGIN
		"convoy":
			s.job = 1 if position == 1 else 2 + (position - 2) % 2
			s.meter = 100
		"double":
			s.job = 10
			s.meter = 100
			s.until = 100
	if event in RoadEvents.SCORE:
		s._score_by_meter = true
	if platform(event):
		var angle := (start_place - 1) * PI / 5
		s.x = sin(angle) * 17.
		s.z = cos(angle) * 17.
		s.yaw = angle
		s.y = deck(track)
	return s


static func ring(id: String, tick: int) -> float:
	return 105. if id == "seek" else maxf(2., 36. - maxi(0, tick - GREEN - 360) * .0075)


static func deck(track: Dictionary) -> float:
	return track.heights[0] + 44.


static func crate(i: int) -> Vector2:
	var a := (i % 10) * PI / 5 + (i / 10) * .31
	return Vector2(sin(a), cos(a)) * (28. + (i / 10) * 27.)


static func platform_surface(id: String, tick: int, s: Dictionary, track: Dictionary) -> bool:
	var p := Vector2(s.x, s.z)
	var v := Vector2(s.vx, s.vz)
	if id == "seek":
		for i in 30:
			var offset := p - crate(i)
			var length := offset.length()
			if length >= 7.5 or length == 0.:
				continue
			var normal := offset.normalized()
			p += normal * (7.5 - length)
			v -= normal * (1.5 * minf(0., v.dot(normal)))
	if p.length() > ring(id, tick):
		if id == "arena":
			return false
		p = p.normalized() * 93.
		v *= -.3
		s.recoveries += 1
	s.x = p.x
	s.z = p.y
	s.vx = v.x
	s.vz = v.y
	s.y = deck(track)
	s.vy = 0.
	s.pitch = 0.
	s.air = 0.
	s.fall = 0.
	s.offroad = false
	return true


func hit(id: String, tick: int, a: Dictionary, b: Dictionary) -> void:
	match id:
		"crown", "bounty", "convoy":
			road.hit(id, tick, a, b)
		"potato":
			if tick >= cooldown and a.job != b.job:
				var old := int(a.job)
				var timer := int(a.until)
				a.job = b.job
				a.until = b.until
				b.job = old
				b.until = timer
				cooldown = tick + 90
		"infection":
			if a.job != b.job and tick >= cooldown:
				a.job = 1
				b.job = 1
				cooldown = tick + 36
		"delivery":
			for s in [a, b]:
				if tick >= s.until and s.meter > 0:
					s.meter = maxi(0, s.meter - 25)
					s.until = tick + 45
		"cops":
			if a.job != b.job:
				var robber := b if a.job == 2 else a
				if tick >= robber.until:
					robber.meter += 30
					robber.until = tick + 60


static func recovery(id: String, tick: int, s: Dictionary) -> void:
	if id == "delivery":
		s.meter = maxi(0, s.meter - 40)
		if s.meter == 0:
			s.until = tick + 90


static func frozen(id: String, tick: int, s: Dictionary) -> bool:
	if id == "seek" and s.job == 1 and tick <= GREEN + HIDE:
		s.vx = 0.
		s.vz = 0.
		s.protect = 1.
		return true
	if id == "delivery" and s.meter == 0:
		s.vx *= .92
		s.vz *= .92
		if tick >= s.until:
			s.meter = 100
		return true
	return false


static func chase(id: String, tick: int, s: Dictionary, cars: Array, fallback: Vector2, caution := 0.0) -> Vector2:
	if not platform(id) and not chaser(id, s) and not (id == "potato" and s.job == 1):
		return fallback
	var nearest := {}
	var gap := INF
	var p := Vector2(s.x, s.z)
	var v := Vector2(s.vx, s.vz)
	for b in cars:
		if b.id == s.id or b.finish_ms or (id != "arena" and b.job == s.job):
			continue
		var dist := p.distance_to(Vector2(b.x, b.z))
		if dist < gap:
			nearest = b
			gap = dist
	if nearest.is_empty():
		return fallback
	var t := Vector2(nearest.x, nearest.z)
	# A rookie follows the bumper. A pro aims ahead to intercept.
	var target := t + Vector2(nearest.vx, nearest.vz) * (.32 * (1.0 - caution))
	var front := Vector2(-sin(s.yaw), -cos(s.yaw))
	if not platform(id) and (gap > 14. or absf(s.y - nearest.y) > 2. or front.dot(target - p) < 0.):
		return fallback
	if id == "arena" and (p + v * .96).length() > ring(id, tick) * .88:
		target = Vector2.ZERO
	if id == "seek":
		if s.job != 1:
			target = crate(20 + (s.id - 1) % 10) * 1.14
			if gap < 27.:
				target = (p - (t - p)) * .75
		for i in 30:
			var offset := crate(i) - p
			if offset.length() < 14. and offset.dot(target - p) > 0.:
				target = crate(i) + Vector2(-offset.y, offset.x).normalized() * 10.
				break
	var angle := front.angle_to(target - p)
	var pace := 8. if id == "arena" else 16.
	if absf(angle) > 1.15:
		pace = 3.
	if id == "seek" and s.job != 1 and target.distance_to(p) < 4.:
		pace = 0.
	return Vector2(clampf(angle * 2., -1., 1.), clampf((pace - v.length()) * .5, -1., 1.))


static func _retire(race: RefCounted, s: Dictionary) -> void:
	s.retired_tick = race.frame.tick
	race._finish(s, -1)


static func _win(race: RefCounted, s: Dictionary) -> void:
	s._finish_tick = race.frame.tick - GREEN
	race._finish(s, maxi(1, race.frame.time_ms))


static func resolve(race: RefCounted) -> void:
	var id: String = race.event
	match id:
		"chained":
			Chain.results(race)
			return
		"convoy":
			RoadEvents.truck_run(race)
			return
		"boss":
			race._event_rules.road.slime_chase(race)
			return
		"sabotage":
			RoadEvents.spring_traps(race)
			return
		"crown", "bounty":
			race._event_rules.road.resolve_contest(race)
			return
		"double", "kiri", "haunted", "journey":
			return
	if id in ["", "wrong_way", "delivery", "teams", "relay"]:
		return
	var cars: Array = race.cars
	var active := cars.filter(func(s): return s.finish_ms == 0)
	if active.is_empty():
		return
	var tick: int = race.frame.tick
	var elapsed := tick - GREEN
	var timed_out: bool = tick >= race._frame_limit
	match id:
		"potato":
			var holder := active.find_custom(func(s): return s.job == 1)
			if holder >= 0 and tick >= active[holder].until and active.size() > 1:
				_retire(race, active[holder])
				holder = -1
			if holder < 0:
				for s in active:
					if s.finish_ms == 0:
						s.job = 1
						s.until = tick + 1080
						break
		"arena":
			if timed_out:
				var winner: Dictionary = active[0]
				for s in active:
					if Vector2(s.x, s.z).length_squared() < Vector2(winner.x, winner.z).length_squared():
						winner = s
				for s in active:
					if s.id == winner.id:
						_win(race, s)
					else:
						_retire(race, s)
		"lava":
			var front := (elapsed / 60. - 16.) / 360. * 1.7
			for s in active:
				if s.progress < front:
					_retire(race, s)
		"cops", "seek", "infection":
			var hunters := active.filter(func(s): return s.job == (2 if id == "cops" else 1))
			var runners := active.filter(func(s): return s not in hunters)
			if (id == "cops" and elapsed > 3 * 60) or (id == "seek" and elapsed > HIDE):
				for s in runners:
					for hunter in hunters:
						if Vector2(hunter.x - s.x, hunter.z - s.z).length() > 4.6 or absf(hunter.y - s.y) > 2.8:
							continue
						if id == "seek":
							s.meter = 100
						elif Vector2(s.vx, s.vz).length() < 5.:
							s._pin += 1
							s.meter += int(s._pin) % 2
					if s.meter >= 100:
						_retire(race, s)
			var escaped := cars.any(func(s): return s.finish_ms > 0)
			var caught := not runners.any(func(s): return s.finish_ms == 0)
			if escaped or caught or hunters.is_empty() or timed_out:
				for s in active:
					if s.finish_ms == 0:
						if (s in hunters) == (caught and not escaped):
							_win(race, s)
						else:
							_retire(race, s)
		"tandem":
			for s in active:
				if s.drifting < .1:
					continue
				for b in active:
					if b.job != s.job or b.id <= s.id or b.drifting < .1 or absf(b.y - s.y) > 2.:
						continue
					var dist := Vector2(b.x - s.x, b.z - s.z).length()
					if dist < 16.:
						var points := 1 + int((16. - dist) * .24)
						s.meter += points
						b.meter += points
			if timed_out or cars.any(func(s): return s.finish_ms > 0):
				for s in active:
					_win(race, s)
	if id in ["potato", "arena", "lava"] and cars.size() > 1 and not cars.any(func(s): return s.finish_ms > 0):
		var live := active.filter(func(s): return s.finish_ms == 0)
		if live.size() == 1:
			_win(race, live[0])

static func status(id: String, s: Dictionary, tick: int) -> String:
	var job := int(s.get("job", 0))
	var meter := int(s.get("meter", 0))
	var seconds := maxi(0, ceili((s.get("until", 0) - tick) / 60.))
	match id:
		"wrong_way":
			return "Oncoming traffic"
		"potato":
			return "Pass it!  %ds" % seconds if job else "Dodge the potato"
		"cops":
			return "Police  ·  Pin a car" if job == 2 else "Getaway  ·  %d%% held" % mini(100, meter)
		"arena":
			return "Radius  %d m" % ceili(ring(id, tick))
		"infection":
			return "Infected  ·  Tag them" if job else "Stay clean"
		"delivery":
			return "Cargo  %d%%" % meter if meter else "Reloading  %ds" % seconds
		"tandem":
			return "Group %d  ·  %d pts" % [job, meter]
		"relay":
			return "Handoff next ring" if int(s.checkpoint) % 2 else "Handoff in 2 rings"
		"lava":
			var gap: float = s.get("progress", 0.) * 360. / 1.7 - (tick - GREEN) / 60. + 16.
			return "Lava  %.1fs behind" % maxf(gap, 0.)
		"seek":
			return ("Search in %ds" % seconds if seconds else "Seeker  ·  Tag them") if job else "Hide behind drums"
		"teams":
			return "Mint team" if job == 1 else "Cherry team"
	return RoadEvents.objective(id, s, tick, job, meter, seconds)


static func outcome(id: String, cars: Array) -> String:
	if id == "teams":
		var points := [0, 0]
		for car in cars:
			if car.finish_ms > 0 and car.get("job", 0) in [1, 2]:
				points[car.job - 1] += Rules.POINTS[car.place - 1]
		var winner := "Teams tied" if points[0] == points[1] else ("Mint wins" if points[0] > points[1] else "Cherry wins")
		return "%s   ·   Mint %d   /   Cherry %d" % [winner, points[0], points[1]]
	var first := cars.find_custom(func(s): return s.place == 1 and s.finish_ms > 0)
	if first < 0:
		return "The boss caught your crew!" if id == "boss" else ""
	var s: Dictionary = cars[first]
	match id:
		"chained":
			return "Chain %d wins together" % s.job
		"kiri":
			return "Best route   ·   %d fare%s" % [s.meter, "" if s.meter == 1 else "s"]
		"crown":
			return "Longest reign   ·   %.2f s" % (s.meter / 60.)
		"convoy":
			return "Raiders win" if s.job == 2 else "Delivered with %d%% cargo" % s.meter
		"bounty":
			return "Top hunter   ·   %d claimed" % s.meter
		"boss":
			return "All escaped!   ·   %d heart%s left" % [s.job, "" if s.job == 1 else "s"]
		"journey":
			return "Journey   ·   Stage %d of %d" % [s.job, s.meter]
		"tandem":
			if cars.size() <= 3:
				return "Tandem high score  ·  %d pts" % s.meter
			return "Group %d wins  ·  %d pts" % [s.job, s.meter]
		"cops":
			return "Police win" if s.job == 2 else "Getaway crew wins"
		"seek":
			return "Seeker wins" if s.job else "Hiders win"
		"infection":
			return "Everyone infected" if s.job else "Survivors win"
	return ""
