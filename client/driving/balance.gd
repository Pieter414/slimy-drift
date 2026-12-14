extends RefCounted
## Server and local race rules match server/balance.go. Online clients only
## apply the server's signed assist to their own predicted car.

static func update(cars: Array[Dictionary]) -> void:
	var count := 0
	for car in cars:
		if car.finish_ms >= 0:
			count += 1
	for car in cars:
		if car.finish_ms != 0 or count < 2:
			car.assist = 0.0
			continue
		var target := 0.0
		for other in cars:
			if other.id != car.id and other.finish_ms >= 0:
				target += gap_weight(other.progress - car.progress)
		car.assist += (target / (count - 1) - car.assist) / 60.0


static func gap_weight(gap: float) -> float:
	# Ignore the closest 0.5% of a lap. At 9% the adjustment is fully engaged.
	var x := clampf((absf(gap) - 0.005) / 0.085, 0.0, 1.0)
	return signf(gap) * x * (2.0 - x)


static func strength(assist: float) -> float:
	return clampf(assist, -1.0, 1.0) * (0.5 if assist < 0.0 else 1.0)


static func tuned(model: Dictionary, assist: float) -> Dictionary:
	if assist == 0.0:
		return model
	var amount := strength(assist)
	var car := model.duplicate()
	car.speed *= 1.0 + 0.14 * amount
	car.grip *= 1.0 + 0.18 * amount
	car.turn *= 1.0 + 0.10 * amount
	return car
