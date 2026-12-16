extends SceneTree

var failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var client: Node = load("res://scripts/game_client.gd").new()
	client.call("_build_interface")
	client.set("_scenario", {
		"learning_briefings": [
			{"key": "briefing_overview", "role_ids": ["british_adviser"],
			"body": "Paris, 1919\nLæs baggrunden.\n\nhttps://history.state.gov/example"},
			{"key": "briefing_shandong", "role_ids": ["british_adviser"],
				"body": "Kina ønsker at få rettighederne tilbage."},
			{"key": "private_note", "role_ids": ["another_role"], "body": "Privat"},
		],
		"negotiation_issues": [{"id": "shandong", "title": "Shandong", "description": "Hvem høres?"}],
	})
	client.set("_opening", {"title": "Åbning", "scene": "Ved bordet.",
		"player_goal": "Afvej hensyn.", "player_prompt": "Hvem skal høres først?"})
	client.call("_update_scenario_labels")
	client.call("_render_transcript")
	client.call("_update_issue_board")
	_expect(client.call("_learning_briefing_body", "private_note") == "", "Private notes stay hidden")
	var labels := _label_texts(client)
	_expect(labels.has("BAGGRUND · Paris 1919"), "Overview appears in the transcript")
	_expect(labels.has("Paris, 1919\nLæs baggrunden."), "Source URL is not shown as body text")
	_expect(labels.has("HISTORISK BAGGRUND"), "Issue details contain historical context")
	_expect(labels.has("Kina ønsker at få rettighederne tilbage."), "Issue briefing is displayed")
	_expect(not _label_texts(client.get("_issue_board_container")).has("Hvem høres?"), "Briefings replace duplicate issue descriptions")
	_expect(client.get("_scenario_summary_label").text == "Paris, 1919\nLæs baggrunden.", "Overview appears on the issue board")
	_expect(client.get("_next_prompt_label").text == "Hvem skal høres først?", "Opening asks a concrete question")
	_expect(client.call("_is_learning_source", "https://history.state.gov/example"), "Historical source is allowed")
	_expect(not client.call("_is_learning_source", "https://history.state.gov.example.org/"), "Untrusted links are rejected")
	client.set("_scenario", {"negotiation_issues": [{"id": "shandong", "title": "Shandong", "description": "Hvem høres?"}]})
	client.call("_update_issue_board")
	_expect(_label_texts(client.get("_issue_board_container")).has("Hvem høres?"), "Older scenarios retain issue descriptions")
	client.free()
	if failures.is_empty():
		print("LEARNING BRIEFING TESTS PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _label_texts(node: Node) -> PackedStringArray:
	var result := PackedStringArray()
	if node is Label:
		result.append((node as Label).text)
	for child in node.get_children():
		result.append_array(_label_texts(child))
	return result


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
