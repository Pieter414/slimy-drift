extends RefCounted
## Each check is a pair of [statistic, target] in simulation units. Keep its
## player-facing description, live counter and result predicate together.
const Rules := preload("res://client/game/rules.gd")
const FINISH := ["finish", 0]
const WIN := ["place", 1]
const PODIUM := ["place", 3]
const CLEAN := ["recoveries", 0]
const TEAM := ["team", 1]


static func label(check: Array) -> String:
	var target: int = check[1]
	match check[0]:
		"finish": return "Reach the finish"
		"place": return "Win the race" if target == 1 else "Finish in the top %d" % target
		"team": return "Help Mint beat Cherry"
		"recoveries":
			if target == 0:
				return "No recoveries"
			return "At most 1 recovery" if target == 1 else "At most %d recoveries" % target
		"time": return "Finish within %d:%02d" % [target / 60, target % 60]
		"air_distance": return "Fly %d m in total" % target
		"drift": return "Score %d drift points" % target
		"drift_ms": return "Hold a slide for %.1f s" % (target * .001)
		"hits": return "Land a hit" if target == 1 else "Land %d hits" % target
		"honks": return "Honk once" if target == 1 else "Honk %d times" % target
		"cargo": return "Deliver at least %d%% cargo" % target
		"fares": return "Deliver one fare" if target == 1 else "Deliver both fares"
		"tandem": return "Earn %d tandem points" % target
		"crown": return "Carry the crown for %d s" % target
		"bounty": return "Claim one bounty" if target == 1 else "Claim %d bounties" % target
		"lives": return "Keep at least %d lives" % target
		"gp": return "Win the Grand Prix" if target == 1 else "Top %d in the Grand Prix" % target
		"gp_finish": return "Finish the last race"
		"survive": return "Survive the arena"
		"seek": return "Tag one hider" if target == 1 else "Tag every hider"
		"potato": return "Survive the hot potato"
		"infection": return "Infect everyone"
		"cops": return "Escape the cops"
		"escape": return "Outrun the dinosaur"
		"chain": return "Finish together"
		"delivery": return "Deliver the cargo"
	return ""


static func easier(check: Array) -> Array:
	match check[0]:
		"seek": return ["seek", 1]
		"crown", "tandem": return [check[0], maxi(1, int(check[1]) / 4)]
		"place", "drift", "drift_ms", "air_distance", "time", "recoveries", "team", "hits":
			return FINISH
		"gp": return ["gp_finish", 0]
		"cargo": return ["delivery", 0]
		"fares": return ["fares", 1] if check[1] > 1 else FINISH
	return check


static func hud(check: Array, driver: Dictionary) -> String:
	if driver.is_empty():
		return label(check)
	var target: int = check[1]
	match check[0]:
		"drift": return "Drift points  %d / %d" % [driver.get("drift", 0), target]
		"drift_ms":
			# A slide of 107 ticks is 1.783 s. Only show a completed tenth.
			var tenths := floori(driver.get("drift_ms", 0) / 100.)
			return "Best slide  %.1f / %.1f s" % [tenths * .1, target * .001]
		"air_distance": return "Air distance  %d / %d m" % [driver.get("air_distance", 0), target]
		"hits": return "Hits  %d / %d" % [driver.get("hits", 0), target]
		"recoveries": return "Recoveries  %d / %d" % [driver.get("recoveries", 0), target]
		"cargo": return "Cargo  %d%%   •   Save %d%%" % [driver.get("meter", 0), target]
		"crown": return "Crown  %d / %d s" % [int(driver.get("meter", 0)) / 60, target]
		"tandem": return "Tandem  %d / %d" % [driver.get("meter", 0), target]
		"fares": return "Fares  %d / %d" % [driver.get("meter", 0), target]
	return label(check)


static func _met(check: Array, cars: Array, cup: Dictionary) -> bool:
	var driver: Dictionary = cars[0]
	var target: int = check[1]
	match check[0]:
		"finish", "gp_finish", "survive", "seek", "potato", "infection", "cops", "escape", "chain", "delivery":
			# LocalRace assigns a positive finish only to successful drivers
			# for elimination, escape and delivery events.
			return true
		"place": return driver.place <= target
		"team":
			var points := [0, 0]
			for car in cars:
				if car.finish_ms > 0 and car.get("job") in [1, 2]:
					points[car.job - 1] += Rules.POINTS[car.place - 1]
			return points[0] > points[1]
		"recoveries": return driver.get("recoveries", target + 1) <= target
		"time": return driver.finish_ms <= target * 1000
		"cargo", "fares", "tandem", "bounty": return driver.get("meter", 0) >= target
		"crown": return driver.get("meter", 0) >= target * 60
		"lives": return driver.get("job", 0) >= target
		"gp":
			for i in mini(target, cup.get("standings", []).size()):
				if cup.standings[i].id == 1:
					return true
			return false
		"hits", "drift", "drift_ms", "air_distance", "honks":
			return driver.get(check[0], 0) >= target
	return false


static func score(checks: Array, cars: Array, cup: Dictionary, assist: bool) -> int:
	if cars[0].finish_ms <= 0:
		return 0
	if assist:
		return int(_met(easier(checks[0]), cars, cup))
	if not _met(checks[0], cars, cup):
		return 0
	var bits := 1
	for i in [1, 2]:
		if _met(checks[i], cars, cup):
			bits |= 1 << i
	return bits
