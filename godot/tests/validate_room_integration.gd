extends SceneTree
## Checks the current three-party roster against the room and delegate animations.

const ROOM_SCENE: PackedScene = preload("res://scenes/versailles_room_preview.tscn")
const CLIENT_SCRIPT: Script = preload("res://scripts/game_client.gd")

var failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var room: Node3D = ROOM_SCENE.instantiate() as Node3D
	root.add_child(room)
	await process_frame
	var seating := room.get_node_or_null("VersaillesRoom/Furniture/NegotiationSeating")
	_expect(seating != null, "Room exposes negotiation seating")
	var client: Node = CLIENT_SCRIPT.new()
	var actors := [{"id": "britain"}, {"id": "france"}, {"id": "china"}]
	client.call("_populate_delegates", room, {"actors": actors})
	if seating != null:
		var countries: PackedStringArray = seating.get("participant_countries")
		_expect(countries == PackedStringArray(["United Kingdom", "France", "China"]), "Seat countries match roster order")
		for index in range(actors.size()):
			var actor_id: String = actors[index]["id"]
			var seat := seating.get_node_or_null("Participant_%02d" % (index + 1)) as Node3D
			_expect(seat != null, "%s seat exists" % actor_id)
			if seat == null:
				continue
			_expect(seat.get_node_or_null("Delegate_" + actor_id) != null, "%s delegate occupies the expected seat" % actor_id)
			var flag_name: String = ["United_Kingdom", "France", "China"][index]
			var flag := seat.get_node_or_null("TableFlag_" + flag_name)
			var layer_name: String = "UnionBlueField" if actor_id == "britain" else "Stripe_01"
			var front := flag.get_node_or_null(layer_name) as MeshInstance3D if flag != null else null
			var back := flag.get_node_or_null("Reverse_" + layer_name) as MeshInstance3D if flag != null else null
			_expect(front != null and back != null, "%s flag has both faces" % actor_id)
			if front != null and back != null:
				_expect(is_equal_approx(front.position.z, -back.position.z), "%s flag layers mirror" % actor_id)
			var chair := seat.get_node_or_null("Chair") as Node3D
			_expect(chair != null and chair.visible == (actor_id == "britain"), "%s chair visibility matches player role" % actor_id)

	var players: Dictionary = client.get("_delegate_players")
	_expect(players.size() == 3, "All three animation players are registered")
	client.set("_active_delegate_id", "china")
	client.call("_set_actor_talking", true)
	for actor_id in players:
		var player := players[actor_id] as AnimationPlayer
		var expected := "SeatedTalking" if actor_id == "china" else "SeatedIdle"
		_expect(player != null and player.current_animation == expected, "%s uses the expected animation" % actor_id)
	client.call("_set_actor_talking", false)
	for actor_id in players:
		var player := players[actor_id] as AnimationPlayer
		_expect(player != null and player.current_animation == "SeatedIdle", "%s returns to idle" % actor_id)

	client.free()
	room.queue_free()
	await process_frame
	if failures.is_empty():
		print("ROOM INTEGRATION TESTS PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("ROOM INTEGRATION TESTS FAIL: %d" % failures.size())
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
