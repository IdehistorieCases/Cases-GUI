extends SceneTree
## Capture the offline game fixture and the same delegates from close views.
## Run with a graphical Godot instance and pass an absolute output directory.

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	var output: String = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	var client = load("res://tests/fixtures/pass2_ui_fixture.gd").new()
	root.add_child(client)
	for dimensions in [Vector2i(1280, 800), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(dimensions)
		root.size = dimensions
		await create_timer(1.0).timeout
		var suffix := "%dx%d" % [dimensions.x, dimensions.y]
		client._room.call("set_overview_view", true)
		await _save(output.path_join("overview-ui-" + suffix + ".png"))
		for actor in ["france", "china"]:
			client._room.call("set_speaker_view", actor, true)
			client._active_delegate_id = actor
			client._set_actor_talking(true)
			await _save(output.path_join("speaker-" + actor + "-ui-" + suffix + ".png"))
			client._set_actor_talking(false)
		client._room.call("set_overview_view", true)
		client._stage._notes_button.emit_signal("pressed")
		await _save(output.path_join("notes-ui-" + suffix + ".png"))
		client._stage._notes_button.emit_signal("pressed")

	# Hide the interface for the geometry review while keeping the game room.
	client._hud_screen.visible = false
	var camera := root.get_viewport().get_camera_3d()
	var seating = client._room.get_node("VersaillesRoom/Furniture/NegotiationSeating")
	for flag in seating.find_children("TableFlag_*", "Node3D", true, false):
		flag.visible = false
	for actor in ["france", "china"]:
		var seat: Node3D = seating.get_node("Participant_02" if actor == "france" else "Participant_03")
		var player: AnimationPlayer = client._delegate_players[actor]
		for clip in ["SeatedIdle", "SeatedTalking"]:
			player.play(clip, 0.0)
			player.seek(0.35 if clip == "SeatedIdle" else 0.70, true)
			player.pause()
			for view in ["front", "side", "three-quarter", "rear"]:
				var front := seat.global_basis.z.normalized()
				var right := seat.global_basis.x.normalized()
				var offset := front
				match view:
					"side":
						offset = right
					"three-quarter":
						offset = (front + right).normalized()
					"rear":
						offset = (-front + right).normalized()
				var target := seat.global_position + front * 0.22 + Vector3.UP * 1.22
				camera.global_position = target + offset * 0.85 + Vector3.UP * 0.07
				camera.look_at(target, Vector3.UP)
				camera.fov = 34.0
				await _save(output.path_join("close-%s-%s-%s.png" % [actor, clip, view]))
	print("ROOM REFINEMENT CAPTURES SAVED ", output)
	quit()

func _save(path: String) -> void:
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(path)
	print("CAPTURE ", path, " ", error)
