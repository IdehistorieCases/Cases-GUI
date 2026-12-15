extends SceneTree

class FakeApi extends Node:
	func get_json(path: String, _capability: String) -> Dictionary:
		if path.ends_with("/initialization"):
			return {"ok": true, "data": {"opening": {"title": "Test"}}}
		if path.ends_with("/turns"):
			return {"ok": true, "data": {"turns": []}}
		return {"ok": true, "data": {"turn_number": 2, "state": {"completion_status": "active"}}}


var failures: PackedStringArray = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 800)
	await process_frame
	var fixture_script: Script = load("res://tests/fixtures/pass2_ui_fixture.gd")
	var client = fixture_script.new()
	client.include_room = false
	root.add_child(client)
	await process_frame
	await process_frame

	_expect(client._api == null, "Fixture never creates a network client")
	_expect(client._composer.editable, "An active session accepts a draft")
	_expect(not client._send_button.disabled, "A ready session can send")
	_expect(client._hud_conversation.visible, "Conversation is visible")
	_expect(not client._hud_sidebar.visible and client._points_button.visible, "Briefing is available without covering the room")
	var original_top: float = client._hud_conversation.offset_top
	client._toggle_reading()
	_expect(client._hud_conversation.offset_top < original_top, "Expanded reading uses more of the screen")
	client._toggle_reading()
	var paper := client._hud_conversation.get_theme_stylebox("panel") as StyleBoxFlat
	_expect(paper != null and is_equal_approx(paper.bg_color.a, 1.0), "Reading surface is opaque")
	_expect(client._composer.get_theme_font_size("font_size") >= 20, "Composer text is at least 20 logical pixels")
	_expect(client._starter_issues.size() == 3, "Writing help uses the three authoritative issues")
	_expect(client._reflection_text(null).is_empty() and client._reflection_text("<null>").is_empty(), "Nulls never become visible text")
	_expect(not client._is_current_reflection({"status": "ready", "summary": "Old"}), "Old reflection cache is rejected")
	_expect(client._is_current_reflection({"schema_version": 2, "status": "ready", "summary": "Ny"}), "Version 2 reflection is accepted")

	client._issue_picker.select(2)
	client._starter_picker.select(0)
	client._insert_starter()
	_expect(client._composer.text.contains("Kina") and client._composer.text.contains("Shandong"), "Issue-specific starter fills the draft")
	_expect(client._current_record().get("pending_turn", {}).is_empty(), "Writing help does not submit")
	client._composer.text = "Et eksisterende udkast."
	client._issue_picker.select(0)
	client._starter_picker.select(1)
	client._insert_starter()
	_expect(client._composer.text.begins_with("Et eksisterende udkast.") and client._composer.text.contains("garanti"), "Starter preserves existing draft")

	var record: Dictionary = client._current_record()
	record["pending_turn"] = {"client_turn_id": "original-id", "expected_turn": 0, "text": "Et gemt indlæg."}
	client._mark_pending_review(record)
	client._update_controls()
	_expect(client._review_button.visible and client._send_button.disabled, "Ambiguous pending turn requires review")
	_expect(record["pending_turn"]["client_turn_id"] == "original-id", "Review preserves the original idempotency key")
	client._release_pending_draft()
	_expect(record["pending_turn"].is_empty() and client._composer.text == "Et gemt indlæg.", "Review returns the text to a draft without sending")
	_expect(not client._send_button.disabled, "Reviewed draft may be submitted explicitly")

	# A changed server turn is insufficient proof that our own request ran.
	record["pending_turn"] = {"client_turn_id": "unconfirmed-id", "expected_turn": 1, "text": "Bevar kladden."}
	client._api = FakeApi.new()
	client.add_child(client._api)
	var refreshed: bool = await client._refresh_authoritative_state(record)
	_expect(refreshed and record["pending_turn"]["client_turn_id"] == "unconfirmed-id", "Refresh preserves unconfirmed submissions")
	await client._resume_pending_turn(record, {})
	_expect(record.get("pending_needs_review", false), "Advanced server turn requires explicit review")
	client._release_pending_draft()

	client._confirm_new_session()
	var dialogs: Array = client.get_children().filter(func(node: Node) -> bool: return node is ConfirmationDialog)
	_expect(dialogs.size() == 1, "Starting over asks for confirmation")
	if dialogs.size() == 1:
		dialogs[0].hide()
		dialogs[0].emit_signal("canceled")
	await process_frame
	client._confirm_complete_session()
	dialogs = client.get_children().filter(func(node: Node) -> bool: return node is ConfirmationDialog)
	_expect(dialogs.size() == 1, "Ending a session asks for confirmation")
	if dialogs.size() == 1:
		dialogs[0].hide()
		dialogs[0].emit_signal("canceled")
	await process_frame
	_expect(not client._session_completed, "Cancel leaves the session active")

	client._set_font_scale(2)
	_expect(client._composer.get_theme_font_size("font_size") == 30, "Large text scales the composer")
	_expect(client._points_button.visible, "Large text uses the compact navigation")
	client._toggle_points()
	_expect(client._hud_sidebar.visible and not client._hud_conversation.visible, "Compact points view opens")
	client._toggle_points()
	_expect(client._hud_conversation.visible, "Conversation can be reopened")
	client._toggle_room()
	_expect(not client._hud_conversation.visible and not client._hud_sidebar.visible, "Room view removes reading overlays")
	client._toggle_room()
	_expect(client._hud_conversation.visible, "Room view can be closed")
	client._session_completed = true
	client._render_transcript()
	_expect(client._results_panel.visible and not client._composer_row.visible, "Completion shows reflection and hides composer")

	client.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS2 FLOW TESTS PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("PASS2 FLOW TESTS FAIL: %d" % failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)