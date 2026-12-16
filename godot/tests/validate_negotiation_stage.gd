extends SceneTree

var failures: PackedStringArray = []

func _initialize() -> void:
    call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
    if not condition:
        failures.append(message)

func _run() -> void:
    root.size = Vector2i(1280, 800)
    var client = load("res://tests/fixtures/pass2_ui_fixture.gd").new()
    client.include_room = false
    root.add_child(client)
    await process_frame
    await process_frame
    var stage = client._stage
    _expect(stage != null and stage.visible, "Stage is visible during play")
    _expect(stage._left_title.text == "Kina", "China is on the left")
    _expect(stage._right_title.text == "Frankrig", "France is on the right")
    _expect(stage._left_text.text.contains("garanti"), "Left dialogue belongs to China")
    _expect(stage._right_text.text.contains("grænsen"), "Right dialogue belongs to France")
    _expect(stage._notes.position.y < stage._left.position.y, "Notes are above delegates")
    _expect(stage._left.position.x < stage._right.position.x, "Delegates occupy separate sides")
    _expect(stage._left.position.y + stage._left.size.y <= client._hud_conversation.position.y + 1, "Delegate windows clear player input")
    _expect(not client._transcript_scroll.visible, "History is collapsed during play")
    stage._notes_button.emit_signal("pressed")
    _expect(stage.notes_open and stage._notes_body.visible, "Notes expand")
    stage._notes_button.emit_signal("pressed")
    client._toggle_reading()
    _expect(client._transcript_scroll.visible and not stage.visible, "History opens independently")
    client._toggle_reading()
    _expect(stage.visible and not client._transcript_scroll.visible, "Returning restores the stage")
    client._delegate_players = {"france": null, "china": null}
    client._start_dialogue_playback(client._turns[0]["dialogue"])
    _expect(stage._right_title.text == "Frankrig · taler", "The first speaker is identified")
    _expect(stage._right_text.text.contains("hjælp"), "The current line is shown")
    client._toggle_speaker()
    _expect(stage._left_title.text == "Kina · taler", "Advancing identifies the next speaker")
    _expect(stage._left_text.text.contains("rettigheder"), "The next line is shown")
    client._toggle_reading()
    _expect(not client._dialogue_playback_active, "Opening history cancels playback")
    _expect(stage._right_title.text == "Frankrig" and stage._left_title.text == "Kina", "All speaker cards are restored")
    client._toggle_reading()
    client._toggle_room()
    _expect(not stage.visible and not client._hud_conversation.visible, "Room view clears overlays")
    client._toggle_room()
    client._scenario["actors"] = [{"id": "britain"}, {"id": "france"}, {"id": "japan"}]
    client._turns = [{"dialogue": [{"actor_id": "japan", "text": "Japans svar."}, {"actor_id": "france", "text": "Frankrigs svar."}]}]
    client._refresh_stage()
    _expect(stage._left_title.text == "Japan" and stage._left_text.text == "Japans svar.", "Other delegates follow the actual roster")
    _expect(stage._right_title.text == "Frankrig" and stage._right_text.text == "Frankrigs svar.", "France remains on the right")
    var seating = load("res://scripts/negotiation_seating.gd").new()
    _expect(seating._flag_style("Unknown country").is_empty(), "Unknown countries never inherit the French flag")
    _expect(seating._flag_style("China").get("colors", []).size() == 5, "China uses the five-colour 1919 flag")
    seating.free()
    root.size = Vector2i(2560, 1440)
    await process_frame
    await process_frame
    _expect(client._display_scale > 1.5, "Large canvases increase HUD scale")
    _expect(client._composer.get_theme_font_size("font_size") > 30, "Large canvases scale input text")
    root.size = Vector2i(1280, 800)
    await process_frame
    client.queue_free()
    await process_frame
    if failures.is_empty():
        print("NEGOTIATION STAGE TESTS PASS")
        quit(0)
    else:
        for failure in failures:
            push_error(failure)
        quit(1)