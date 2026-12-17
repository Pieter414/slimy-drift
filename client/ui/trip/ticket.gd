extends Control
## A departure ticket separates the race objective from two challenges.
## Only the first star is required. Fixed-car stops still let the driver
## peek in the story garage to see where to earn other cars.
signal start
signal pick_car
signal show_options
signal resume_trip
const UI := preload("res://client/ui/widgets.gd")
const Layout := preload("res://client/ui/trip/trip_layout.gd")
const Trip := preload("res://client/story/road_trip.gd")
const Data := preload("res://client/game/catalog.gd")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const DIFFICULTY := ["Chill", "Quick", "Wild"]
var garage: Button
var options: Button
var drive: Button
var _scene: TextureRect
var _course: Label
var _status: Label
var _mission: Label
var _rules: Label
var _prize: Label
var _reward_icon: TextureRect
var _stars: Array[TextureRect] = []
var _goals: Array[Label] = []
var _car: TextureRect
var _car_name: Label
var _car_note: Label
var _locked: Panel
var _reason: Label
var _resume: Button


func _ready() -> void:
	Layout.card(self, Rect2(Vector2.ZERO, size))
	var frame := Layout.paper(self, Rect2(16, 16, 434, 147), UI.NIGHT, 14)
	frame.clip_children = CLIP_CHILDREN_ONLY
	_scene = Layout.image(frame, Rect2(Vector2.ZERO, frame.size), null, true)
	Layout.paper(frame, Rect2(0, 106, 434, 41), Color(UI.NIGHT, .89), 0)
	Layout.image(frame, Rect2(12, 115, 23, 23), UI.icon("map"), false, UI.MINT)
	_course = Layout.text(frame, Rect2(45, 107, 373, 38), "", 19, UI.PAPER)
	_status = Layout.text(self, Rect2(24, 172, 414, 26), "", 16, UI.PURPLE)
	_mission = Layout.text(self, Rect2(23, 194, 420, 40), "", 30)
	_rules = Layout.text(self, Rect2(24, 236, 416, 25), "", 17, UI.SUBTLE)
	Layout.paper(self, Rect2(17, 269, 432, 40), Color("fff0b6"), 10)
	for i in 3:
		var y := 272 + i * 33
		_stars.append(Layout.image(self, Rect2(27, y + 4, 24, 24), UI.icon("star")))
		_goals.append(Layout.text(self, Rect2(59, y, 299, 33), "", 19, UI.INK, i == 0))
		Layout.text(self, Rect2(371, y + 1, 69, 30), "GOAL" if i == 0 else "BONUS", 14,
			Color("975017") if i == 0 else UI.SUBTLE, true, true)
	_reward_icon = Layout.image(self, Rect2(28, 380, 21, 21), UI.icon("cup"), false, UI.PURPLE)
	_prize = Layout.text(self, Rect2(58, 375, 380, 30), "", 18, UI.PURPLE)
	garage = Layout.button(self, Rect2(20, 414, 426, 68), "Garage", "", pick_car.emit)
	_car = Layout.image(garage, Rect2(8, 4, 107, 60), null)
	_car_note = Layout.text(garage, Rect2(122, 5, 270, 24), "", 15, UI.PURPLE)
	_car_name = Layout.text(garage, Rect2(121, 26, 267, 34), "", 23)
	Layout.image(garage, Rect2(387, 19, 28, 28), UI.icon("arrow"), false, UI.PURPLE)
	options = Layout.button(self, Rect2(20, 499, 154, 59), "Options", "Options", show_options.emit, "", "rules", 18)
	drive = Layout.button(self, Rect2(186, 499, 260, 59), "Drive", "Start race", start.emit, "Primary", "play", 23)
	_locked = Layout.paper(self, Rect2(13, 409, 440, 154), UI.PAPER, 14)
	Layout.image(_locked, Rect2(17, 21, 32, 32), UI.icon("lock"), false, UI.PURPLE)
	_reason = Layout.paragraph(_locked, Rect2(66, 0, 357, 78), "", 18, UI.INK, true)
	_resume = Layout.button(_locked, Rect2(7, 90, 426, 59), "Resume", "Resume trip", resume_trip.emit, "Primary", "play", 22)


func primary() -> Button:
	return _resume if _locked.visible else drive


func present(state: Dictionary, stop: Dictionary, selection: String) -> void:
	var idx := Trip.missions(stop.chapter).find(stop)
	var open := Trip.available(state, stop.id)
	var completed := Trip.stars(state, stop.id) > 0
	_scene.texture = Layout.photo(stop.track)
	_scene.modulate = Color.WHITE if open else Color("9085af")
	var place: String = Data.tracks[stop.track].name
	if stop.rounds > 1:
		place = "%d stages   •   %s first" % [stop.rounds, place]
	elif not Events.platform(stop.event):
		place += "   •   1 lap" if stop.laps == 1 else "   •   %s laps" % stop.laps
	if stop.bots:
		place += "   •   %d %s" % [stop.bots, "rival" if stop.bots == 1 else "rivals"]
	Layout.update(_course, place, 19)
	var caption := "STOP  %d / 5" % (idx + 1)
	if stop.rival:
		caption = "RIVAL   •   %s" % stop.rival.to_upper()
	elif stop.side:
		caption = "OPTIONAL  %s" % "ABC"[idx - 5]
	var mode_name: String = "GRAND PRIX" if stop.rounds > 1 else Events.title(stop.event).to_upper()
	var assisted := Trip.assisted(state, stop.id)
	if assisted:
		caption += "   •   ASSISTED"
	Layout.update(_status, "%s   /   %s" % [caption, mode_name], 16)
	Layout.update(_mission, stop.title, 30)
	var words := Rules.names(stop.mods)
	var mode := "Classic rules" if not words else "  •  ".join(words)
	if stop.bots:
		mode += "  •  %s" % DIFFICULTY[stop.level]
	Layout.update(_rules, mode, 17)
	for i in 3:
		var earned := Trip.earned(state, stop.id, i)
		_stars[i].texture = UI.icon("star_fill" if earned else "star")
		_stars[i].modulate = Color("cb7000") if earned else UI.INK
		# The yellow start button always launches the regular goal. An
		# assisted clear still counts, but repeating it requires Get help.
		var text: String = stop.goals[i]
		Layout.update(_goals[i], text, 19)
		_goals[i].accessibility_name = text + (", earned" if earned else ", not yet earned")
	var prize: String = Data.cars[stop.rewards[0]].name if stop.rewards else Trip.chapters()[stop.chapter].stamp
	_reward_icon.texture = UI.icon("check" if completed else "cup")
	Layout.update(_prize, ("Earned   •   " if completed else "Reward   •   ") + prize, 18)
	garage.visible = open
	options.visible = open
	drive.visible = open
	_locked.visible = not open
	if not open:
		_reason.text = Trip.locked_reason(state, stop.id)
		return
	_car.texture = Layout.car_photo(selection)
	_car_note.text = "REQUIRED CAR" if stop.car else "CHOOSE STORY CAR"
	Layout.update(_car_name, Data.cars[selection].name, 23)
	garage.accessibility_name = "Browse story garage. " + _car_name.text
	drive.text = "Replay race" if completed else ("Start GP" if stop.rounds > 1 else "Start race")
	if assisted:
		drive.text = "Retry normally"
	drive.accessibility_description = "%s. %s. %s." % [stop.title, Events.title(stop.event), _goals[0].text]
	options.text = "Get help" if Trip.can_assist(state, stop.id) else "Options"
	options.tooltip_text = "Tips, practice and play with friends"
