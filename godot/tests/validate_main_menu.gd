extends SceneTree

var failures: PackedStringArray = []


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    var menu: Control = load("res://scripts/main_menu.gd").new()
    root.add_child(menu)
    await process_frame
    var events := {"start": 0, "continue": 0}
    menu.connect("start_requested", func(): events["start"] += 1)
    menu.connect("continue_requested", func(): events["continue"] += 1)
    menu.call("configure", {"metadata": {"title": "Paris"}},
        {"title": "Rådgiver", "introduction": "Din rolle."},
        false, false, false, false, "Forbinder", 1.0, false)
    _expect(menu.get("_page") == -1, "Home is the initial page")
    _expect((menu.get("_secondary") as Button).disabled, "Continue requires a save")
    menu.call("_on_primary")
    _expect(menu.get("_page") == 0, "Start opens the presentation")
    menu.call("_on_primary")
    _expect((menu.get("_body") as Label).text == "Rådgiver", "Role uses scenario data")
    menu.call("_on_back")
    _expect(menu.get("_page") == 0, "Back returns to the previous slide")
    menu.call("_on_primary")
    menu.call("_on_primary")
    _expect((menu.get("_primary") as Button).disabled, "Offline start is disabled")
    menu.call("_on_primary")
    _expect(events["start"] == 0, "Offline start cannot emit")
    menu.call("configure", {"metadata": {"title": "Paris"}},
        {"title": "Rådgiver"}, true, true, true, false, "Forbundet", 1.25, true)
    menu.call("_on_primary")
    _expect(events["start"] == 1, "Ready presentation starts the game")
    menu.call("show_home")
    menu.call("_on_secondary")
    _expect(events["continue"] == 1, "Saved game can be continued")
    _expect((menu.get("_return") as Button).visible, "Return to active game is offered")
    menu.free()
    if failures.is_empty():
        print("MAIN MENU TESTS PASS")
        quit(0)
    else:
        for failure in failures:
            push_error(failure)
        quit(1)


func _expect(condition: bool, message: String) -> void:
    if not condition:
        failures.append(message)
