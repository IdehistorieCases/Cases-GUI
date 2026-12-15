extends SceneTree

var failures: PackedStringArray = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var client: Node = load("res://scripts/game_client.gd").new()
	client.call("_build_interface")
	var canvas := client.get_node_or_null("GameInterface") as CanvasLayer
	_expect(canvas != null and canvas.layer == 10, "HUD draws above the room")
	_expect(client.get_node_or_null("GameInterface/HudRoot/TopBar") != null, "Header is present")
	_expect(client.get_node_or_null("GameInterface/HudRoot/BriefingSidebar") != null, "Briefing is present")
	_expect(client.get_node_or_null("GameInterface/HudRoot/NegotiationPanel") != null, "Conversation is present")
	var hud_root := client.get_node_or_null("GameInterface/HudRoot") as Control
	_expect(hud_root != null and hud_root.mouse_filter == Control.MOUSE_FILTER_PASS, "HUD background passes input")
	var start_button := client.get("_new_session_button") as Button
	var actions := _find_named(client, "NegotiationActions")
	_expect(start_button != null and start_button.get_parent() == actions, "Session actions remain available outside the briefing scroll")
	var details := _find_named(client, "ConnectionDetails") as Control
	var toggle := client.get("_connection_toggle_button") as Button
	_expect(details != null and not details.visible, "Technical details start collapsed")
	if details != null and toggle != null:
		toggle.emit_signal("pressed")
		_expect(details.visible, "Technical details open")
		toggle.emit_signal("pressed")
		_expect(not details.visible, "Technical details close")

	var transcript := _find_named(client, "Transcript") as VBoxContainer
	_expect(transcript != null, "Transcript is present")
	if transcript != null:
		client.call("_add_message", "Prøve", "Et fuldt indlæg.", "system")
		var labels := _label_texts(transcript)
		_expect(labels.has("Et fuldt indlæg."), "Transcript displays the full message")
		_expect(not labels.has("<null>"), "Transcript does not show a null token")
	var composer := client.get("_composer") as TextEdit
	_expect(composer != null and composer.get_theme_font_size("font_size") >= 20, "Composer text is readable")
	client.free()
	if failures.is_empty():
		print("GAME HUD TESTS PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("GAME HUD TESTS FAIL: %d" % failures.size())
		quit(1)


func _find_named(node: Node, target: String) -> Node:
	if node.name == target:
		return node
	for child in node.get_children():
		var found := _find_named(child, target)
		if found != null:
			return found
	return null


func _label_texts(node: Node) -> PackedStringArray:
	var result := PackedStringArray()
	if node is Label:
		result.append(node.text)
	for child in node.get_children():
		result.append_array(_label_texts(child))
	return result


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
