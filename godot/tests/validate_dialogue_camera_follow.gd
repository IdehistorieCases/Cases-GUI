extends SceneTree
## Verifies dialogue automatically follows the current speaker from the player seat.

const GAME_CLIENT_SCRIPT: GDScript = preload("res://scripts/game_client.gd")
const ROOM_SCENE: PackedScene = preload("res://scenes/versailles_room_preview.tscn")
const SEATING_PATH := "VersaillesRoom/Furniture/NegotiationSeating"

var failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var room := ROOM_SCENE.instantiate() as Node3D
	root.add_child(room)
	await process_frame
	var seating := room.get_node(SEATING_PATH)
	seating.set("participant_count", 3)
	for seat_index in range(3):
		var actor_id: String = ["britain", "france", "china"][seat_index]
		var actor := Node3D.new()
		actor.name = "Delegate_" + actor_id
		seating.get_node("Participant_%02d" % (seat_index + 1)).add_child(actor)
	room.call("set_player_seat_index", 0)

	var client := GAME_CLIENT_SCRIPT.new() as Node
	client.set("_player_role", {"actor_id": "britain"})
	client.set("_delegate_players", {"france": null, "china": null})
	client.set("_room", room)
	client.set("_reduced_motion", true)
	_expect(client.has_method("_track_dialogue_speaker"), "The game client exposes its dialogue focus update")
	if client.has_method("_track_dialogue_speaker"):
		client.call("_track_dialogue_speaker", "france")
		client.call("_update_camera")
		_expect(client.get("_active_delegate_id") == "france", "French dialogue selects France")
		_expect(client.get("_speaker_view"), "French dialogue enables automatic speaker focus")
		_expect(_camera_faces_seat(room, 1), "French dialogue turns the player camera toward France")
		client.call("_track_dialogue_speaker", "china")
		client.call("_update_camera")
		_expect(client.get("_active_delegate_id") == "china", "Chinese dialogue selects China")
		_expect(client.get("_speaker_view"), "Chinese dialogue keeps automatic speaker focus enabled")
		_expect(_camera_faces_seat(room, 2), "Chinese dialogue turns the player camera toward China")
		client.call("_track_dialogue_speaker", "britain")
		client.call("_update_camera")
		_expect(client.get("_active_delegate_id") == "britain", "Player dialogue selects the player's own role")
		_expect(not client.get("_speaker_view"), "Player dialogue restores the player eye overview")
		var eye := seating.get_node("Participant_01/PlayerEye") as Marker3D
		var camera := room.get_node("Camera3D") as Camera3D
		_expect(camera.global_position.is_equal_approx(eye.global_position), "Player dialogue keeps the camera at the player eye")
		client.call("_track_dialogue_speaker", "unknown")
		_expect(not client.get("_speaker_view"), "Unknown dialogue actors do not redirect the camera")
	_expect(client.has_method("_start_dialogue_playback"), "Dialogue playback is available")
	if client.has_method("_start_dialogue_playback"):
		client.call("_start_dialogue_playback", [
			{"actor_id": "france", "text": "Frankrig taler."},
			{"actor_id": "britain", "text": "Spilleren taler."},
			{"actor_id": "unknown", "text": "Ukendt."},
			{"actor_id": "china", "text": "Kina taler."},
		])
		_expect(client.get("_dialogue_playback_active"), "Dialogue playback starts")
		_expect(client.get("_active_delegate_id") == "france", "The first line focuses France")
		_expect(_camera_faces_seat(room, 1), "The first line points the camera at France")
		var old_ticket: int = client.get("_dialogue_playback_ticket")
		client.call("_advance_dialogue_playback")
		_expect(client.get("_active_delegate_id") == "china", "The next valid line focuses China")
		_expect(_camera_faces_seat(room, 2), "The next line points the camera at China")
		client.call("_on_dialogue_timer", old_ticket)
		_expect(client.get("_active_delegate_id") == "china", "A stale timer cannot change the speaker")
		client.call("_advance_dialogue_playback")
		_expect(not client.get("_dialogue_playback_active"), "Playback ends after the final line")
		_expect(not client.get("_speaker_view"), "Playback returns to the player overview")
	client.free()
	room.queue_free()
	await process_frame
	if failures.is_empty():
		print("DIALOGUE CAMERA FOLLOW TESTS PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("DIALOGUE CAMERA FOLLOW TESTS FAIL: %d" % failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _camera_faces_seat(room: Node3D, seat_index: int) -> bool:
	var camera := room.get_node("Camera3D") as Camera3D
	var seating := room.get_node(SEATING_PATH)
	var eye := seating.get_node("Participant_01/PlayerEye") as Marker3D
	var target_seat := seating.get_node("Participant_%02d" % (seat_index + 1)) as Node3D
	var target := target_seat.global_position + Vector3.UP
	var forward := -camera.global_basis.z.normalized()
	return camera.global_position.is_equal_approx(eye.global_position) and forward.dot(camera.global_position.direction_to(target)) > 0.999
