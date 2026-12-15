extends SceneTree
## Exercises camera ownership and framing against the actual room scene.

const ROOM_SCENE: PackedScene = preload("res://scenes/versailles_room_preview.tscn")
const SEATING_PATH := "VersaillesRoom/Furniture/NegotiationSeating"

var failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var room: Node3D = ROOM_SCENE.instantiate() as Node3D
	root.add_child(room)
	await process_frame
	var seating := room.get_node_or_null(SEATING_PATH)
	var camera := room.get_node_or_null("Camera3D") as Camera3D
	_expect(seating != null and camera != null, "Room owns its camera and seating")
	if seating == null or camera == null:
		await _finish(room)
		return

	seating.set("participant_count", 0)
	seating.set("participant_count", 3)
	_add_delegate(seating, 0, "britain")
	_add_delegate(seating, 1, "france")
	_add_delegate(seating, 2, "china")
	room.call("set_player_seat_index", 0)
	var eye := seating.get_node("Participant_01/PlayerEye") as Marker3D
	_expect(camera.global_position.is_equal_approx(eye.global_position), "Overview uses the player eye")
	_expect(camera.get_parent() == room, "Camera remains owned by the room")
	_expect(is_equal_approx(camera.fov, 72.0), "Overview uses a wide seated field of view")

	var valid: bool = room.call("set_speaker_view", "china", true)
	var china := seating.get_node("Participant_03") as Node3D
	var target := china.global_position + Vector3.UP * 1.00
	var direction := -camera.global_basis.z.normalized()
	_expect(valid, "A current speaker is resolved")
	_expect(camera.global_position.is_equal_approx(eye.global_position), "China speaker focus stays at the player eye")
	_expect(direction.dot(camera.global_position.direction_to(target)) > 0.999, "Speaker view faces the speaker")
	_expect(is_equal_approx(camera.fov, 44.0), "Reduced motion applies the speaker field of view immediately")
	_expect(camera.get_parent() == room, "Speaker view keeps the camera under the room")
	valid = room.call("set_speaker_view", "france", true)
	var france := seating.get_node("Participant_02") as Node3D
	target = france.global_position + Vector3.UP * 1.00
	direction = -camera.global_basis.z.normalized()
	_expect(valid, "The French speaker is resolved")
	_expect(camera.global_position.is_equal_approx(eye.global_position), "French speaker focus stays at the player eye")
	_expect(direction.dot(camera.global_position.direction_to(target)) > 0.999, "French speaker view faces France")

	valid = room.call("set_speaker_view", "missing", true)
	_expect(not valid and is_equal_approx(camera.fov, 72.0), "Unknown speaker restores overview")
	valid = room.call("set_speaker_view", "../china", true)
	_expect(not valid, "Invalid actor IDs cannot resolve arbitrary nodes")
	valid = room.call("set_speaker_view", "britain", true)
	_expect(valid and is_equal_approx(camera.fov, 72.0), "Player speaker uses overview")

	room.call("set_speaker_view", "france", false)
	room.call("set_overview_view", true)
	await create_timer(0.45).timeout
	_expect(is_equal_approx(camera.fov, 72.0), "A reduced-motion change cancels an active transition")
	room.call("set_speaker_view", "china", false)
	await create_timer(0.45).timeout
	_expect(is_equal_approx(camera.fov, 44.0), "Normal motion reaches the speaker view")

	# Match the client lifecycle when it replaces the roster.
	room.call("set_player_seat_index", -1)
	seating.set("participant_count", 0)
	_expect(is_instance_valid(camera) and camera.get_parent() == room, "Roster removal preserves the camera")
	_expect(not room.call("set_speaker_view", "china", true), "Removed delegates are no longer resolved")
	seating.set("participant_count", 3)
	_add_delegate(seating, 0, "china")
	_add_delegate(seating, 1, "britain")
	_add_delegate(seating, 2, "france")
	room.call("set_player_seat_index", 1)
	_expect(room.call("set_speaker_view", "china", true), "Reordered roster resolves the new seat")
	var new_target := (seating.get_node("Participant_01") as Node3D).global_position + Vector3.UP * 1.00
	_expect((-camera.global_basis.z.normalized()).dot(camera.global_position.direction_to(new_target)) > 0.999, "Reordered speaker is framed")
	await _finish(room)


func _add_delegate(seating: Node, index: int, actor_id: String) -> void:
	var delegate := Node3D.new()
	delegate.name = "Delegate_" + actor_id
	seating.get_node("Participant_%02d" % (index + 1)).add_child(delegate)


func _finish(room: Node) -> void:
	room.queue_free()
	await process_frame
	if failures.is_empty():
		print("ROOM CAMERA TESTS PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("ROOM CAMERA TESTS FAIL: %d" % failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
