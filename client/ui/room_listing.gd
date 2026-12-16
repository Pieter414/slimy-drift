extends "res://client/ui/room_page.gd"
## Both entry points ask before advertising a room. Unlisting is immediate.
var _confirm: Button


func _build() -> void:
	name = "RoomListing"
	heading.text = "Make this room public?"
	detail.text = "Private room   ·   " + GameSession.room_code
	close_button.text = "Keep private"
	var warning := UI.label("Anyone on this server can see your room code and join without an invitation.", 23, true)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(warning)
	var limits := UI.label(
		"Find a room shows your lobby when it has a free seat and no race is underway.\n"
		+ "Making the room private hides it again. People who saved the code can still join.",
		20, false, UI.SUBTLE)
	limits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(limits)
	_confirm = UI.symbol(UI.button("Make public", _publish, "Primary", 56), "online")
	_confirm.name = "ConfirmPublic"
	content.add_child(_confirm)


func _publish() -> void:
	_confirm.disabled = true
	GameSession.set_listing(true)
	back()
