extends SceneTree

func _initialize() -> void:
    call_deferred("_capture")

func _capture() -> void:
    root.size = Vector2i(1280, 800)
    var client = load("res://tests/fixtures/pass2_ui_fixture.gd").new()
    root.add_child(client)
    await create_timer(2.0).timeout
    await RenderingServer.frame_post_draw
    var stage = client._stage
    print("NOTES_TEXT=", stage._note_preview.text, " RECT=", stage._note_preview.get_global_rect(), " VISIBLE=", stage._note_preview.is_visible_in_tree())
    var image := root.get_texture().get_image()
    var args := OS.get_cmdline_user_args()
    var base := args[0] if not args.is_empty() else "user://negotiation_stage"
    var result := image.save_png(base + ".png")
    print("CAPTURE_RESULT=", result, " SIZE=", image.get_size())
    stage._notes_button.emit_signal("pressed")
    await create_timer(0.5).timeout
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png(base + "_notes.png")
    quit(result)
