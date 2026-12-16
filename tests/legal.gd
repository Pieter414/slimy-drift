extends SceneTree
## Exercise bundled notices offline, including when profile transfers are locked.
var _failures := 0


func _initialize() -> void:
	create_timer(30.0).timeout.connect(func(): quit(1))
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failures += 1
		push_error("Notices: " + reason)


func _run() -> void:
	var profile := root.get_node("Profile")
	profile.persistent = false
	for handheld in [false, true]:
		profile.handheld = handheld
		root.size = Vector2i(1280, 720) if not handheld else Vector2i(1152, 594)
		root.content_scale_size = root.size
		var panel: Control = load("res://client/ui/settings.tscn").instantiate()
		panel.allow_restore = not handheld
		root.add_child(panel)
		_check(not panel._notices.visible, "hidden on unrelated pages")
		panel._select(5)
		await process_frame
		await process_frame
		for id in ["PrivacyPolicy", "Terms"]:
			var open := panel._notices.get_node(id) as Button
			_check(open.is_visible_in_tree() and panel.get_global_rect().encloses(open.get_global_rect()),
				"visible account footer " + id)
			open.grab_focus()
			open.pressed.emit()
			await process_frame
			await process_frame
			var reader: Control = panel._reader
			_check(reader.name == id and not panel.get_node("Center").visible, "topmost " + id)
			_check(root.gui_get_focus_owner() == reader.close_button, "back gets focus " + id)
			_check(panel.get_global_rect().encloses(reader._sheet.get_global_rect()), "safe sheet " + id)
			var content := ""
			for item in reader._text.get_children():
				content += item.text + "\n"
				_check(item.size.x <= reader._scroll.size.x, "wrap within document " + id)
			_check("slimmy.drift@gmail.com" in content and "Heraldo Arman" in content, "contact " + id)
			if id == "PrivacyPolicy":
				_check("Delete Friends profile" in content and "Delete cloud save" in content
					and "Hold to talk" in content and "Check at launch" in content, "privacy controls")
			else:
				_check("PolyForm Strict License 1.0.0" in content, "code terms")
			var scroll: ScrollContainer = reader._scroll
			_check(scroll.scroll_vertical == 0, "starts at beginning " + id)
			panel.gamepad_cycle(1)
			_check(scroll.scroll_vertical > 0 and panel._page == 5, "bumpers page the notice " + id)
			reader.find_child("PageUp", true, false).pressed.emit()
			_check(scroll.scroll_vertical == 0, "page up " + id)
			for i in 32:
				reader.find_child("PageDown", true, false).pressed.emit()
			_check(reader._progress.value >= 99.9, "last paragraph reachable " + id)
			if id == "Terms":
				panel.back()
			else:
				reader.close_button.pressed.emit()
			await process_frame
			_check(not panel._reader and open.is_visible_in_tree() and open.has_focus(), "return to trigger " + id)
		panel.close()
		await process_frame
	if not _failures:
		print("Offline privacy, terms, scrolling, account access and focus return passed")
	quit(int(_failures > 0))
