extends "res://client/ui/garage_browser.gd"
## Reuse the normal showroom, including the live turntable, filters and
## compare tool. A locked preview cannot change either garage's selection.
const Trip := preload("res://client/story/road_trip.gd")
const Portrait := preload("res://client/ui/trip/trip_portrait.gd")
var _allowed: Array
var _required := ""
var _earned := {}
var _prizes := {}


func for_stop(state: Dictionary, stop: Dictionary, id: String) -> void:
	name = "StoryGarage"
	_allowed = Trip.cars(state, stop.id)
	_required = stop.car
	for car: String in Trip.progress(state).cars:
		_earned[car] = true
	for offer: Dictionary in Trip.missions():
		for car: String in offer.rewards:
			_prizes[car] = "Clear “%s” in chapter %d to unlock this car." % [offer.title, offer.chapter + 1]
	var sorts := SORTS.values()
	sorts[0] = "Unlocked first"
	_start(id, "Story garage", true, sorts, FILTERS)


func _catalog() -> Array:
	# The default view bypasses gallery sorting. Keep the playable cars
	# together even when a recent reward lives on the last factory page.
	var ids := _allowed.duplicate()
	for id: String in _earned:
		if id not in ids:
			ids.append(id)
	for id: String in Data.cars:
		if id not in _earned:
			ids.append(id)
	return ids


func _before(a: String, b: String) -> bool:
	if (a in _allowed) != (b in _allowed):
		return a in _allowed
	if _earned.has(a) != _earned.has(b):
		return _earned.has(a)
	return super._before(a, b)


func _tile(id: String) -> Tile:
	if id in _allowed:
		return super._tile(id)
	var car: Dictionary = Data.cars[id]
	var badge := "Other stop" if id in _earned else "Locked"
	return Tile.new(id, car.name, _thumbnail(id), true, badge, UI.SUBTLE)


func _show_detail(id: String) -> void:
	super._show_detail(id)
	if id:
		_stage._car.tint_passenger(Portrait.LIME, Color("38dec3"))
	_eligibility(id)


func _pin() -> void:
	super._pin()
	_eligibility(_shown)


func _eligibility(id: String) -> void:
	var eligible := id in _allowed
	_apply.disabled = not eligible
	_apply.text = "Use in story" if eligible else "Unavailable"
	if not id:
		return
	if _required:
		_advice.text = "This stop requires the %s." % Data.cars[_required].name
	if id not in _earned:
		_advice.text = _prizes.get(id, "Finish story stops to unlock more cars.")


func _pick() -> void:
	if _shown in _allowed:
		picked.emit(_shown)
