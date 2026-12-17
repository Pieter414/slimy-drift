extends Control
## These alternatives deliberately have separate launch paths. A drill and
## an online challenge never count as finishing a stop.
signal closed
signal assisted
signal practice
signal host
const UI := preload("res://client/ui/widgets.gd")
const Layout := preload("res://client/ui/trip/trip_layout.gd")
const Trip := preload("res://client/story/road_trip.gd")
const Data := preload("res://client/game/catalog.gd")
const Events := preload("res://client/driving/events.gd")
const Rules := preload("res://client/game/rules.gd")
const Guide := preload("res://client/ui/field_guide.gd")
var _default: Button


func open(state: Dictionary, stop: Dictionary) -> void:
	name = "TripOptions"
	var sheet := Layout.card(self, Rect2(54, 54, 988, 554))
	Layout.text(sheet, Rect2(28, 17, 760, 49), stop.title, 35)
	var close := Layout.button(sheet, Rect2(835, 19, 132, 51), "Back", "Back", closed.emit, "Quiet", "back")
	var rules := Layout.paper(sheet, Rect2(24, 89, 462, 437), UI.NIGHT)
	Layout.text(rules, Rect2(22, 16, 419, 39), Events.title(stop.event), 27, UI.MINT)
	var detail := Rules.names(stop.mods)
	Layout.text(rules, Rect2(22, 58, 416, 30), "  •  ".join(detail) if detail else "Classic rules", 18, UI.HONEY)
	var explanation := Events.tip(stop.event)
	if not stop.event:
		explanation = "Pass each glowing ring in order, then cross the finish line."
	if stop.rounds > 1:
		explanation = "Race every stage. Each finish earns points toward your final place."
	Layout.paragraph(rules, Rect2(22, 94, 414, 86), explanation, 19, UI.PAPER)
	var hint := Layout.paper(rules, Rect2(16, 192, 430, 146), Color("423360"), 16)
	Layout.portrait(hint, Rect2(11, 9, 50, 50), "Bloop", stop.chapter)
	Layout.text(hint, Rect2(74, 10, 348, 36), "Bloop’s tip", 21, UI.MINT)
	Layout.paragraph(hint, Rect2(20, 54, 393, 82), stop.tip, 19, UI.PAPER)
	var more := Layout.button(rules, Rect2(17, 363, 427, 52), "Guide", "Event guide",
		func(): Guide.open(self, "event/" + stop.event), "Quiet", "guide", 19)
	if stop.schedule:
		Layout.text(sheet, Rect2(30, 53, 740, 25), "  ›  ".join(stop.schedule.map(
			func(id: String): return Data.tracks[id].name)), 19, UI.PURPLE)
	var right := Layout.paper(sheet, Rect2(507, 89, 456, 437), Color.TRANSPARENT)
	if Trip.can_assist(state, stop.id):
		# Read about the changed goal before accepting the easier grid.
		Layout.button(right, Rect2(4, 0, 446, 54), "Assisted", "Start assisted race", assisted.emit, "Primary", "play")
		var aid: String = stop.assist_goal + (" with Chill rivals." if stop.bots and stop.event != "seek" else ".")
		Layout.paragraph(right, Rect2(10, 60, 433, 76), aid + " Earn one star. Replay normally for bonuses.", 18)
	else:
		Layout.text(right, Rect2(8, 0, 433, 29), "TO CLEAR THIS STOP", 17, UI.PURPLE)
		Layout.text(right, Rect2(8, 32, 431, 40), stop.goals[0], 25)
		Layout.paragraph(right, Rect2(8, 77, 428, 54), "Clear the goal for one star. Come back for the two bonus stars anytime.", 18)
	Layout.paper(right, Rect2(7, 144, 438, 2), Layout.FAINT)
	if Events.platform(stop.event):
		Layout.text(right, Rect2(7, 165, 428, 37), "No practice sections", 22, UI.SUBTLE)
		Layout.paragraph(right, Rect2(7, 211, 426, 70), "This arena has no checkpoint rings for practice.", 18, UI.SUBTLE)
	else:
		Layout.button(right, Rect2(4, 166, 446, 54), "Practice", "Practice a section", practice.emit, "", "practice")
		var course: String = Data.tracks[stop.track].name
		Layout.paragraph(right, Rect2(10, 227, 430, 65),
			"Train on %s with standard rules. Practice earns no stars." % course, 18)
	Layout.button(right, Rect2(4, 310, 446, 54), "PlayWithFriends", "Play with friends", host.emit, "", "friends")
	Layout.paragraph(right, Rect2(10, 372, 430, 64), "Create a room with this race setup. Only solo story races advance the trip.", 18)
	_default = close
	more.focus_neighbor_top = more.get_path_to(close)


func gamepad_default() -> Control:
	return _default
