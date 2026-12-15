extends Node3D
## Owns the room camera. Seats can be rebuilt without freeing the camera.

const DEFAULT_CAMERA_POSITION := Vector3(2.4, 2.0, 3.0)
const DEFAULT_CAMERA_ROTATION_DEGREES := Vector3(-5.0, 38.7, 0.0)
const OVERVIEW_FOV := 72.0
const SPEAKER_FOV := 44.0
const SPEAKER_TARGET_HEIGHT := 1.00
const CAMERA_TRANSITION_SECONDS := 0.32
const SEATING_PATH := "VersaillesRoom/Furniture/NegotiationSeating"

var _player_seat_index := -1
var _camera_tween: Tween


func _ready() -> void:
	set_overview_view(true)


## Kept for callers that rebuild the roster. A negative index uses the room view.
func set_player_seat_index(index: int) -> void:
	_player_seat_index = -1
	if index >= 0:
		var seating := get_node_or_null(SEATING_PATH)
		var seat := _seat_at(seating, index)
		if seat != null and seat.get_node_or_null("PlayerEye") is Marker3D:
			_player_seat_index = index
		else:
			push_warning("VersaillesRoomPreview: player seat was not found.")
	set_overview_view(true)


## The seated overview keeps both other delegations in frame.
func set_overview_view(reduced_motion: bool = false) -> void:
	var frame := _overview_frame()
	var fov := OVERVIEW_FOV if _player_eye() != null else 70.0
	_move_camera(frame, fov, reduced_motion)


## Focus on a current roster member. Missing IDs restore the overview.
func set_speaker_view(actor_id: String, reduced_motion: bool = false) -> bool:
	var seat := _seat_for_actor(actor_id)
	if seat == null:
		set_overview_view(reduced_motion)
		return false

	# The player has no visible model at their own seat.
	if seat == _seat_at(get_node_or_null(SEATING_PATH), _player_seat_index):
		set_overview_view(reduced_motion)
		return true

	var camera_origin := _overview_frame().origin
	var room := get_node_or_null("VersaillesRoom") as Node3D
	if room == null:
		set_overview_view(reduced_motion)
		return false
	var delegate := seat.get_node_or_null("Delegate_" + actor_id) as Node3D
	var origin := delegate.global_position if delegate != null else seat.global_position
	var target := origin + Vector3.UP * SPEAKER_TARGET_HEIGHT
	if camera_origin.distance_squared_to(target) < 0.01:
		set_overview_view(reduced_motion)
		return false
	var frame := Transform3D(Basis.IDENTITY, camera_origin).looking_at(target, Vector3.UP)
	_move_camera(frame, SPEAKER_FOV, reduced_motion)
	return true


func _seat_at(seating: Node, index: int) -> Node3D:
	if seating == null or index < 0:
		return null
	return seating.get_node_or_null("Participant_%02d" % (index + 1)) as Node3D


func _seat_for_actor(actor_id: String) -> Node3D:
	if actor_id.is_empty() or not actor_id.is_valid_identifier():
		return null
	var seating := get_node_or_null(SEATING_PATH)
	if seating == null:
		return null
	for child in seating.get_children():
		if child is Node3D and str(child.name).begins_with("Participant_"):
			if child.get_node_or_null("Delegate_" + actor_id) != null:
				return child as Node3D
	return null


func _player_eye() -> Marker3D:
	var seat := _seat_at(get_node_or_null(SEATING_PATH), _player_seat_index)
	if seat == null:
		return null
	return seat.get_node_or_null("PlayerEye") as Marker3D


func _overview_frame() -> Transform3D:
	var eye := _player_eye()
	var room := get_node_or_null("VersaillesRoom") as Node3D
	if eye != null and room != null:
		var target := room.to_global(Vector3(0.0, 0.92, 0.0))
		return Transform3D(Basis.IDENTITY, eye.global_position).looking_at(target, Vector3.UP)
	var local_frame := Transform3D(
		Basis.from_euler(DEFAULT_CAMERA_ROTATION_DEGREES * (PI / 180.0)),
		DEFAULT_CAMERA_POSITION
	)
	return global_transform * local_frame


func _move_camera(frame: Transform3D, fov: float, reduced_motion: bool) -> void:
	if _camera_tween != null:
		_camera_tween.kill()
		_camera_tween = null
	var camera := _get_preview_camera()
	camera.current = true
	if reduced_motion or not is_inside_tree():
		camera.global_transform = frame
		camera.fov = fov
		return

	var start_frame := camera.global_transform
	var start_fov := camera.fov
	if start_frame.is_equal_approx(frame) and is_equal_approx(start_fov, fov):
		return
	_camera_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_method(
		_apply_camera_frame.bind(start_frame, frame, start_fov, fov),
		0.0, 1.0, CAMERA_TRANSITION_SECONDS
	)


func _apply_camera_frame(weight: float, start: Transform3D, finish: Transform3D, start_fov: float, finish_fov: float) -> void:
	var camera := _get_preview_camera()
	camera.global_transform = start.interpolate_with(finish, weight)
	camera.fov = lerpf(start_fov, finish_fov, weight)


func _get_preview_camera() -> Camera3D:
	var camera := get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		camera.near = 0.08
		add_child(camera)
		push_warning("VersaillesRoomPreview: Camera3D was missing; created a preview camera.")
	return camera
