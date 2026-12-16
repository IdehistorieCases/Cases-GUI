extends Node

## First playable network path for the existing seated negotiator prototype.
## The backend remains authoritative for scenario state and generated dialogue.

const MAIN_MENU_SCRIPT = preload("res://scripts/main_menu.gd")
const STAGE_SCRIPT = preload("res://scripts/negotiation_stage.gd")
const BACKEND_API_SCRIPT = preload("res://scripts/cases_backend_api.gd")
const ROOM_SCENE: PackedScene = preload("res://scenes/versailles_room_preview.tscn")
const BRITISH_DELEGATE: PackedScene = preload("res://assets/characters/cases_suited_negotiator.glb")
const FRENCH_DELEGATE: PackedScene = preload("res://assets/characters/cases_suited_negotiator_senior_mediator.glb")
const CHINESE_DELEGATE: PackedScene = preload("res://assets/characters/cases_suited_negotiator_scholarly_delegate.glb")
const SCENARIO_SLUG := "versailles-1919"
const PINNED_SCENARIO_VERSION := "3.3-learning-ai"
const PREVIOUS_SCENARIO_VERSION := "3.1-negotiation-ai"
const PLAYER_ROLE_ID := "british_adviser"
const NARRATOR_ID := "gpt6_luna_high"
const SESSION_STORE_PATH := "user://cases_sessions.json"
const DEFAULT_BACKEND_URL := "http://127.0.0.1:18082"
const DEFAULT_WEB_BACKEND_URL := "https://marcus-computer.taile97c31.ts.net"
const INITIALIZATION_POLL_LIMIT := 180
const TURN_POLL_LIMIT := 360
const REFLECTION_REQUEST_TIMEOUT_SECONDS := 300.0

# Ink, paper and a single burgundy accent keep the room legible at a glance.
const COLOR_GOLD := Color(0.39, 0.17, 0.20)
const COLOR_TEXT := Color(0.16, 0.14, 0.13)
const COLOR_MUTED := Color(0.34, 0.31, 0.28)
const COLOR_GREEN := Color(0.16, 0.36, 0.25)
const COLOR_RED := Color(0.57, 0.16, 0.16)
const COLOR_AMBER := Color(0.45, 0.29, 0.10)
const COLOR_PAPER := Color(0.96, 0.94, 0.89)
const COLOR_RULE := Color(0.75, 0.70, 0.63)
const COLOR_WHITE := Color(0.99, 0.98, 0.95)
const COLOR_BURGUNDY := Color(0.39, 0.17, 0.20)

var _api: Node
var _room: Node3D
var _store: Dictionary = {"sessions": [], "current_session_local_id": "", "base_url": ""}
var _session_store_path := SESSION_STORE_PATH
var _api_base_url := DEFAULT_BACKEND_URL
var _scenario: Dictionary = {}
var _active_scenario: Dictionary = {}
var _player_role: Dictionary = {}
var _opening: Dictionary = {}
var _turns: Array = []
var _session_snapshot: Dictionary = {}
var _narrator_ready := false
var _backend_ready := false
var _scenario_available := false
var _operation_in_progress := false
var _session_completed := false
var _current_turn_number := 0

var _endpoint_input: LineEdit
var _header_status: Label
var _sidebar_status: Label
var _scenario_title_label: Label
var _scenario_summary_label: Label
var _role_title_label: Label
var _role_intro_label: Label
var _narrator_status_label: Label
var _briefing_tension_label: Label
var _briefing_goal_label: Label
var _session_id_label: Label
var _issue_board_container: VBoxContainer
var _transcript_column: VBoxContainer
var _transcript_scroll: ScrollContainer
var _next_prompt_label: Label
var _composer: TextEdit
var _connect_button: Button
var _new_session_button: Button
var _resume_button: Button
var _retry_opening_button: Button
var _retry_turn_button: Button
var _complete_button: Button
var _retry_reflection_button: Button
var _send_button: Button
var _composer_row: BoxContainer
var _results_panel: PanelContainer
var _results_status_label: Label
var _results_scroll: ScrollContainer
var _results_content: VBoxContainer
var _simulation_badge: Label
var _turn_status_label: Label
var _connection_details: VBoxContainer
var _connection_toggle_button: Button
var _latest_turn_request_id := ""
var _reflection_retry_pending := false
var _reflection_failed_permanently := false
var _reflection_loading := false
var _reflection_error := ""
var _reflection_result: Dictionary = {}
var _delegate_players: Dictionary = {}
var _active_delegate_id := "france"
var _game_canvas: CanvasLayer
var _main_menu: Control
var _hud_screen: Control
var _hud_header: PanelContainer
var _hud_sidebar: PanelContainer
var _hud_conversation: PanelContainer
var _stage: Control
var _conversation_heading: Label
var _points_button: Button
var _reading_button: Button
var _room_button: Button
var _speaker_button: Button
var _notice_label: Label
var _session_action_button: Button
var _review_button: Button
var _starter_toggle: Button
var _starter_panel: VBoxContainer
var _issue_picker: OptionButton
var _starter_picker: OptionButton
var _starter_context: Label
var _starter_issues: Array = []
var _expanded_issues: Dictionary = {}
var _compact_points := false
var _room_only := false
var _reading_focus := false
var _speaker_view := false
var _dialogue_playback_active := false
var _dialogue_playback_lines: Array[Dictionary] = []
var _dialogue_playback_index := -1
var _dialogue_playback_ticket := 0
var _reduced_motion := false
var _font_scale := 1.0
var _display_scale := 1.0
var _last_notice := ""
var _last_notice_state := ""
var _heading_font: FontVariation
var _saved_picker: OptionButton


func _ready() -> void:
	_room = ROOM_SCENE.instantiate() as Node3D
	_room.name = "VersaillesNegotiationRoom"
	add_child(_room)

	_api = BACKEND_API_SCRIPT.new()
	_api.name = "CasesBackendApi"
	add_child(_api)

	_load_store()
	_build_interface()
	_build_main_menu()
	_api.call("set_base_url", _api_base_url)
	# Let the web canvas and room finish their first frames before starting HTTP.
	await get_tree().process_frame
	await get_tree().process_frame
	if OS.has_feature("web"):
		await get_tree().create_timer(1.0).timeout
	_connect_backend()


func _build_main_menu() -> void:
	var layer := CanvasLayer.new()
	layer.name = "MenuInterface"
	layer.layer = 20
	add_child(layer)
	_main_menu = MAIN_MENU_SCRIPT.new()
	layer.add_child(_main_menu)
	_main_menu.connect("start_requested", _request_menu_start)
	_main_menu.connect("continue_requested", _continue_from_menu)
	_main_menu.connect("settings_requested", _open_menu_settings)
	_main_menu.connect("reconnect_requested", _connect_backend)
	_main_menu.connect("return_requested", _enter_game_view)
	_game_canvas.visible = false
	_refresh_main_menu()
	_main_menu.call("show_home")


func _refresh_main_menu() -> void:
	if _main_menu == null:
		return
	var record := _current_record()
	var can_start := _backend_ready and _scenario_available and _narrator_ready
	if not record.is_empty() and str(record.get("session_id", "")).is_empty():
		can_start = false
	var connection := "Forbundet · Fortælleren er klar" if can_start else "Forbinder til scenariet"
	if _last_notice_state == "error":
		connection = _last_notice
	elif _operation_in_progress:
		connection = _last_notice
	_main_menu.call("configure", _scenario, _player_role, not record.is_empty(),
		can_start, not _opening.is_empty(), _operation_in_progress, connection,
		_font_scale * _display_scale, _backend_ready)


func _show_main_menu() -> void:
	if _main_menu == null or _operation_in_progress:
		return
	_stop_dialogue_playback()
	_game_canvas.visible = false
	_refresh_main_menu()
	_main_menu.call("show_home")


func _enter_game_view() -> void:
	_main_menu.hide()
	_game_canvas.visible = true
	_apply_layout()


func _request_menu_start() -> void:
	if _operation_in_progress or not _backend_ready or not _scenario_available or not _narrator_ready:
		return
	if not _current_record().is_empty() and not _session_completed:
		_confirm_action("Start en ny forhandling?",
			"Den nuværende forhandling og dens kladde bliver gemt lokalt.",
			"Start ny", _launch_menu_game)
	else:
		_launch_menu_game()


func _launch_menu_game() -> void:
	_enter_game_view()
	_start_new_session()


func _continue_from_menu() -> void:
	if _operation_in_progress or not _backend_ready or _current_record().is_empty():
		return
	_enter_game_view()
	_resume_saved_session()


func _open_menu_settings() -> void:
	_compact_points = true
	_room_only = false
	_reading_focus = false
	_enter_game_view()
	_connection_details.visible = true
	_connection_toggle_button.text = "Skjul forbindelse"
	var scroll := _hud_sidebar.find_child("BriefingScroll", true, false) as ScrollContainer
	if scroll != null:
		scroll.ensure_control_visible.call_deferred(_connection_details)


func _populate_delegates(room: Node3D, scenario: Dictionary) -> void:
	var seating := room.get_node_or_null("VersaillesRoom/Furniture/NegotiationSeating")
	if seating == null:
		push_warning("CASES: room seating was not found.")
		return
	var actors: Variant = scenario.get("actors", [])
	if not actors is Array or actors.size() != 3:
		push_warning("CASES: this room requires three delegations.")
		return
	var country_by_actor := {
		"britain": "United Kingdom", "france": "France", "china": "China",
		"japan": "Japan", "italy": "Italy", "united_states": "United States",
		"belgium": "Belgium", "poland": "Poland", "romania": "Romania",
		"germany": "Germany", "greece": "Greece"
	}
	var scene_by_actor := {
		"britain": BRITISH_DELEGATE, "france": FRENCH_DELEGATE, "china": CHINESE_DELEGATE
	}
	var player_actor := str(_player_role.get("actor_id", "britain"))
	var countries := PackedStringArray()
	var seen: Dictionary = {}
	for actor in actors:
		if not actor is Dictionary:
			push_warning("CASES: invalid delegation entry.")
			return
		var id := str(actor.get("id", ""))
		if not id.is_valid_identifier() or seen.has(id):
			push_warning("CASES: invalid or repeated delegation ID.")
			return
		seen[id] = true
		# An unknown country must never silently receive another country's flag.
		countries.append(str(country_by_actor.get(id, actor.get("country", ""))))
	if not seen.has(player_actor):
		push_warning("CASES: the player delegation is absent from the roster.")
		return
	room.call("set_player_seat_index", -1)
	seating.set("participant_count", 0)
	seating.set("participant_countries", countries)
	seating.set("participant_count", actors.size())
	_delegate_players.clear()
	var player_seat_index := -1
	for index in range(actors.size()):
		var id := str(actors[index].get("id", ""))
		var seat := seating.get_node_or_null("Participant_%02d" % (index + 1)) as Node3D
		if seat == null:
			push_warning("CASES: missing seat for %s." % id)
			continue
		var is_player_seat := id == player_actor
		if is_player_seat:
			player_seat_index = index
		var chair := seat.get_node_or_null("Chair") as Node3D
		if chair != null:
			chair.visible = is_player_seat
		var delegate_scene: PackedScene = scene_by_actor.get(id, BRITISH_DELEGATE)
		var actor := delegate_scene.instantiate() as Node3D
		if actor == null:
			continue
		actor.name = "Delegate_" + id
		# Bring the occupied chairs toward the table so the seated reach
		# places the delegates' hands at its edge. The player eye stays fixed.
		actor.position = Vector3.ZERO if is_player_seat else Vector3(0, 0, 0.22)
		actor.visible = not is_player_seat
		seat.add_child(actor)
		var animation_player := _find_animation_player(actor)
		if animation_player != null and animation_player.has_animation("SeatedIdle"):
			animation_player.play("SeatedIdle")
			_delegate_players[id] = animation_player
	room.call("set_player_seat_index", player_seat_index)
	_update_camera()
	_refresh_stage()


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var result := _find_animation_player(child)
		if result != null:
			return result
	return null


func _load_store() -> void:
	if FileAccess.file_exists(_session_store_path):
		var file := FileAccess.open(_session_store_path, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				_store = parsed
	if not (_store.get("sessions", []) is Array):
		_store["sessions"] = []
	if not _store.has("current_session_local_id"):
		_store["current_session_local_id"] = ""

	var environment_url := OS.get_environment("CASES_API_BASE_URL").strip_edges()
	if not environment_url.is_empty():
		_api_base_url = environment_url.trim_suffix("/")
	else:
		var saved_url := str(_store.get("base_url", "")).strip_edges()
		var default_url := _default_backend_url()
		_api_base_url = saved_url.trim_suffix("/") if not saved_url.is_empty() else default_url


func _default_backend_url() -> String:
	if not OS.has_feature("web"):
		return DEFAULT_BACKEND_URL
	# Web previews proxy the API at the same origin, including its port.
	var origin := str(JavaScriptBridge.eval("window.location.origin")).strip_edges().trim_suffix("/")
	if _is_safe_endpoint(origin):
		return origin
	return DEFAULT_WEB_BACKEND_URL


func _save_store() -> void:
	_store["base_url"] = _api_base_url
	var file := FileAccess.open(_session_store_path, FileAccess.WRITE)
	if file == null:
		_set_status(
			"Kunne ikke gemme den lokale session (%d)." % FileAccess.get_open_error(),
			"error"
		)
		return
	file.store_string(JSON.stringify(_store))


func _build_interface() -> void:
	var canvas := CanvasLayer.new()
	_game_canvas = canvas
	canvas.name = "GameInterface"
	canvas.layer = 10
	add_child(canvas)
	_hud_screen = Control.new()
	_hud_screen.name = "HudRoot"
	_hud_screen.mouse_filter = Control.MOUSE_FILTER_PASS
	canvas.add_child(_hud_screen)
	_hud_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_font_scale = clampf(float(_store.get("font_scale", 1.0)), 1.0, 1.5)
	_reduced_motion = bool(_store.get("reduced_motion", false))
	_hud_header = _build_header()
	_hud_screen.add_child(_hud_header)
	_hud_sidebar = _build_sidebar()
	_hud_screen.add_child(_hud_sidebar)
	_stage = STAGE_SCRIPT.new()
	_stage.name = "NegotiationStage"
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_screen.add_child(_stage)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_conversation = _build_conversation()
	_hud_screen.add_child(_hud_conversation)
	if is_inside_tree():
		get_viewport().size_changed.connect(_apply_layout)
		_apply_layout()
	else:
		tree_entered.connect(_on_hud_entered, CONNECT_ONE_SHOT)
	_update_session_label()
	_update_controls()


func _on_hud_entered() -> void:
	get_viewport().size_changed.connect(_apply_layout)
	_apply_layout.call_deferred()


func _apply_layout() -> void:
	if not is_inside_tree() or _hud_conversation == null:
		return
	var view := get_viewport().get_visible_rect().size
	# Web canvases can use the full physical size of a high-DPI display.
	# Scale the HUD with the viewport so the same layout remains readable.
	var next_scale := clampf(minf(view.x / 1440.0, view.y / 900.0), 1.0, 2.4)
	if not is_equal_approx(next_scale, _display_scale):
		_display_scale = next_scale
		for control in _hud_screen.find_children("*", "Control", true, false):
			if control.has_meta("base_font_size"):
				control.add_theme_font_size_override("font_size", _scaled_size(int(control.get_meta("base_font_size"))))
	var ui_scale := _font_scale * _display_scale
	_refresh_main_menu()
	var margin := 14.0 * ui_scale
	var header_height := maxf(54.0 * ui_scale, 50.0 * ui_scale)
	var header_bottom := 10.0 + header_height
	_hud_header.anchor_left = 0.0
	_hud_header.anchor_right = 1.0
	_hud_header.anchor_top = 0.0
	_hud_header.anchor_bottom = 0.0
	_hud_header.offset_left = margin
	_hud_header.offset_top = 10.0
	_hud_header.offset_right = -margin
	_hud_header.offset_bottom = header_bottom

	var bottom_height := 238.0 * ui_scale
	if _starter_panel != null and _starter_panel.visible:
		bottom_height += 130.0 * ui_scale
	if _opening.is_empty():
		bottom_height = 180.0 * ui_scale
	bottom_height = minf(bottom_height, view.y * 0.46)
	var bottom_top := view.y - margin - bottom_height
	var full_panel := _reading_focus or _session_completed
	if full_panel:
		bottom_top = header_bottom + 10.0

	_hud_sidebar.anchor_left = 0.0
	_hud_sidebar.anchor_right = 1.0
	_hud_sidebar.anchor_top = 0.0
	_hud_sidebar.anchor_bottom = 1.0
	_hud_sidebar.offset_left = margin
	_hud_sidebar.offset_right = -margin
	_hud_sidebar.offset_top = header_bottom + 10.0
	_hud_sidebar.offset_bottom = -margin
	_hud_sidebar.visible = not _room_only and _compact_points
	_hud_conversation.anchor_left = 0.0
	_hud_conversation.anchor_right = 1.0
	_hud_conversation.anchor_top = 0.0
	_hud_conversation.anchor_bottom = 1.0
	_hud_conversation.offset_left = margin
	_hud_conversation.offset_right = -margin
	_hud_conversation.offset_top = bottom_top
	_hud_conversation.offset_bottom = -margin
	_hud_conversation.visible = not _room_only and not _compact_points
	_stage.visible = not _room_only and not _compact_points and not full_panel
	_stage.call("place", view, bottom_top, header_bottom, ui_scale)
	if _transcript_scroll != null:
		_transcript_scroll.visible = _reading_focus and not _session_completed
	if _conversation_heading != null:
		_conversation_heading.text = "Forhandlingshistorik" if _reading_focus else "Dit indlæg"
	_points_button.visible = not _room_only
	_points_button.text = "Samtale" if _compact_points else "Forhandlingspunkter"
	_reading_button.visible = not _room_only
	_reading_button.text = "Tilbage" if _reading_focus else "Historik"
	_header_status.visible = view.x >= 970.0 * ui_scale and _font_scale <= 1.15
	_connect_button.visible = view.x >= 1100.0 * ui_scale and _font_scale <= 1.15
	_room_button.text = "Vis samtale" if _room_only else "Vis rum"
	_speaker_button.visible = not _room_only and view.x >= 850.0 * ui_scale
	if _dialogue_playback_active:
		_speaker_button.text = "Næste replik" if _dialogue_playback_index + 1 < _dialogue_playback_lines.size() else "Tilbage til bordet"
	else:
		_speaker_button.text = "Oversigt" if _speaker_view else "Vis taler"
	_composer_row.vertical = view.x < 700.0 * ui_scale
	_composer.custom_minimum_size = Vector2(0, 60.0 * ui_scale)
	_send_button.custom_minimum_size = Vector2(110.0 * ui_scale, 38.0 * ui_scale)
	_complete_button.custom_minimum_size = Vector2(110.0 * ui_scale, 38.0 * ui_scale)

func _refresh_stage() -> void:
	if _stage == null:
		return
	var names: Dictionary = {}
	for actor in _scenario.get("actors", []):
		if actor is Dictionary:
			var id := str(actor.get("id", ""))
			names[id] = _actor_display_name(id)
	var player_actor := str(_player_role.get("actor_id", "britain"))
	_stage.call("refresh", _scenario, _turns, _opening, player_actor, names)

func _toggle_reading() -> void:
	_stop_dialogue_playback()
	_reading_focus = not _reading_focus
	_apply_layout()


func _toggle_points() -> void:
	_stop_dialogue_playback()
	_compact_points = not _compact_points
	_apply_layout()


func _toggle_room() -> void:
	_stop_dialogue_playback()
	_room_only = not _room_only
	_compact_points = false
	_speaker_view = false
	if _room != null and _room.has_method("set_overview_view"):
		_room.call("set_overview_view", _reduced_motion)
	_apply_layout()


func _toggle_speaker() -> void:
	if _dialogue_playback_active:
		_advance_dialogue_playback()
		return
	_speaker_view = not _speaker_view
	_update_camera()
	_apply_layout()


func _update_camera() -> void:
	if _room == null:
		return
	if _speaker_view and _room.has_method("set_speaker_view"):
		var found := bool(_room.call("set_speaker_view", _active_delegate_id, _reduced_motion))
		if found:
			return
		_speaker_view = false
	if _room.has_method("set_overview_view"):
		_room.call("set_overview_view", _reduced_motion)

func _build_header() -> PanelContainer:
	var panel := _make_panel(COLOR_PAPER, COLOR_RULE)
	panel.name = "TopBar"
	var padding := MarginContainer.new()
	padding.add_theme_constant_override("margin_left", 14)
	padding.add_theme_constant_override("margin_right", 14)
	padding.add_theme_constant_override("margin_top", 4)
	padding.add_theme_constant_override("margin_bottom", 4)
	panel.add_child(padding)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	padding.add_child(row)
	var brand := _make_label("CASES · Paris 1919", 20, COLOR_GOLD, true)
	brand.autowrap_mode = TextServer.AUTOWRAP_OFF
	brand.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.add_child(brand)
	var menu_button := _make_button("Menu", false)
	menu_button.pressed.connect(_show_main_menu)
	row.add_child(menu_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_header_status = _make_label("Forbinder …", 12, COLOR_AMBER, true)
	_header_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_header_status.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(_header_status)
	_points_button = _make_button("Spil og punkter", false)
	_points_button.pressed.connect(_toggle_points)
	row.add_child(_points_button)
	_reading_button = _make_button("Udvid tekst", false)
	_reading_button.pressed.connect(_toggle_reading)
	row.add_child(_reading_button)
	_speaker_button = _make_button("Vis taler", false)
	_speaker_button.pressed.connect(_toggle_speaker)
	row.add_child(_speaker_button)
	_room_button = _make_button("Vis rum", false)
	_room_button.pressed.connect(_toggle_room)
	row.add_child(_room_button)
	_connect_button = _make_button("Forbind igen", false)
	_connect_button.pressed.connect(_connect_backend)
	row.add_child(_connect_button)
	return panel

func _build_sidebar() -> PanelContainer:
	var panel := _make_panel(Color(0.075, 0.09, 0.10, 0.95), Color(0.35, 0.33, 0.27, 1.0))
	panel.name = "BriefingSidebar"
	panel.custom_minimum_size = Vector2(292, 0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 0.25
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 17)
	margin.add_theme_constant_override("margin_top", 15)
	margin.add_theme_constant_override("margin_right", 17)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var sidebar_layout := VBoxContainer.new()
	sidebar_layout.name = "SidebarLayout"
	sidebar_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar_layout.add_theme_constant_override("separation", 9)
	margin.add_child(sidebar_layout)

	var scroll := ScrollContainer.new()
	scroll.name = "BriefingScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar_layout.add_child(scroll)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 9)
	scroll.add_child(column)

	column.add_child(_make_label("SCENARIET", 11, COLOR_GOLD, true))
	_scenario_title_label = _make_label("Fredskonferencen i Paris", 18, COLOR_TEXT, true)
	column.add_child(_scenario_title_label)
	_scenario_summary_label = _make_label(
		"Henter oplæg …",
		12,
		COLOR_MUTED
	)
	column.add_child(_scenario_summary_label)
	column.add_child(_make_separator())
	column.add_child(_make_label("DIN ROLLE", 11, COLOR_GOLD, true))
	_role_title_label = _make_label("Britisk rådgiver", 15, COLOR_TEXT, true)
	column.add_child(_role_title_label)
	_role_intro_label = _make_label(
		"Du rådgiver Storbritannien ved fredsforhandlingerne.",
		12,
		COLOR_MUTED
	)
	column.add_child(_role_intro_label)

	var briefing_card := _make_panel(Color(0.13, 0.12, 0.095, 0.94), Color(0.49, 0.40, 0.24, 1.0))
	briefing_card.name = "ObjectiveCard"
	var briefing_margin := MarginContainer.new()
	briefing_margin.add_theme_constant_override("margin_left", 12)
	briefing_margin.add_theme_constant_override("margin_top", 10)
	briefing_margin.add_theme_constant_override("margin_right", 12)
	briefing_margin.add_theme_constant_override("margin_bottom", 10)
	briefing_card.add_child(briefing_margin)
	var briefing_column := VBoxContainer.new()
	briefing_column.add_theme_constant_override("separation", 5)
	briefing_margin.add_child(briefing_column)
	briefing_column.add_child(_make_label("DIT MÅL", 10, COLOR_GOLD, true))
	_briefing_tension_label = _make_label(
		"Dit mål vises, når forhandlingen starter.",
		14,
		COLOR_TEXT,
		true
	)
	briefing_column.add_child(_briefing_tension_label)
	_briefing_goal_label = _make_label("", 12, COLOR_MUTED)
	briefing_column.add_child(_briefing_goal_label)
	column.add_child(briefing_card)

	column.add_child(_make_label("FORHANDLINGSPUNKTER", 10, COLOR_GOLD, true))
	_issue_board_container = VBoxContainer.new()
	_issue_board_container.name = "TreatyIssueBoard"
	_issue_board_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_issue_board_container.add_theme_constant_override("separation", 6)
	column.add_child(_issue_board_container)
	column.add_child(
		_make_label(
			"Din rolle er rådgiver. Forslag er ikke bindende aftaler.",
			10,
			COLOR_AMBER
		)
	)

	_connection_details = VBoxContainer.new()
	_connection_details.name = "ConnectionDetails"
	_connection_details.visible = false
	_connection_details.add_theme_constant_override("separation", 7)
	column.add_child(_connection_details)
	_connection_details.add_child(_make_label("BACKEND-ADRESSE", 10, COLOR_GOLD, true))
	_endpoint_input = LineEdit.new()
	_endpoint_input.text = _api_base_url
	_endpoint_input.placeholder_text = "https://server.example.dk"
	_endpoint_input.custom_minimum_size = Vector2(0, 38)
	_endpoint_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connection_details.add_child(_endpoint_input)
	_endpoint_input.add_theme_font_size_override("font_size", _scaled_size(18))
	_endpoint_input.set_meta("base_font_size", 18)
	var reconnect := _make_button("Forbind igen", false)
	reconnect.pressed.connect(_connect_backend)
	_connection_details.add_child(reconnect)
	var scale_label := _make_label("Tekststørrelse", 14, COLOR_TEXT, true)
	_connection_details.add_child(scale_label)
	var scale_picker := OptionButton.new()
	scale_picker.add_item("Normal")
	scale_picker.add_item("Stor")
	scale_picker.add_item("Ekstra stor")
	scale_picker.select(2 if _font_scale >= 1.45 else (1 if _font_scale >= 1.2 else 0))
	scale_picker.add_theme_font_size_override("font_size", _scaled_size(18))
	scale_picker.set_meta("base_font_size", 18)
	scale_picker.item_selected.connect(_set_font_scale)
	_connection_details.add_child(scale_picker)
	var motion_toggle := CheckButton.new()
	motion_toggle.text = "Reducer kamerabevægelse"
	motion_toggle.button_pressed = _reduced_motion
	motion_toggle.add_theme_font_size_override("font_size", _scaled_size(18))
	motion_toggle.set_meta("base_font_size", 18)
	motion_toggle.toggled.connect(_set_reduced_motion)
	_connection_details.add_child(motion_toggle)
	_sidebar_status = _make_label("Backend kontrolleres …", 12, COLOR_AMBER)
	_connection_details.add_child(_sidebar_status)
	_narrator_status_label = _make_label("ChatGPT 6 Luna: kontrolleres …", 12, COLOR_MUTED)
	_connection_details.add_child(_narrator_status_label)

	var actions := VBoxContainer.new()
	actions.name = "NegotiationActions"
	actions.add_theme_constant_override("separation", 6)
	sidebar_layout.add_child(actions)
	_session_id_label = _make_label("Ingen forhandling endnu", 11, COLOR_MUTED)
	actions.add_child(_session_id_label)

	_new_session_button = _make_button("Start forhandling", true)
	_new_session_button.custom_minimum_size = Vector2(0, 42)
	_new_session_button.pressed.connect(_confirm_new_session)
	actions.add_child(_new_session_button)

	_saved_picker = OptionButton.new()
	_saved_picker.add_theme_font_size_override("font_size", _scaled_size(18))
	_saved_picker.set_meta("base_font_size", 18)
	actions.add_child(_saved_picker)
	_resume_button = _make_button("Åbn valgt spil", false)
	_resume_button.custom_minimum_size = Vector2(0, 38)
	_resume_button.pressed.connect(_resume_selected_session)
	actions.add_child(_resume_button)

	_retry_opening_button = _make_button("Prøv åbningen igen", false)
	_retry_opening_button.custom_minimum_size = Vector2(0, 36)
	_retry_opening_button.visible = false
	_retry_opening_button.pressed.connect(_retry_opening)
	actions.add_child(_retry_opening_button)

	_retry_turn_button = _make_button("Prøv svaret igen", false)
	_retry_turn_button.custom_minimum_size = Vector2(0, 36)
	_retry_turn_button.visible = false
	_retry_turn_button.pressed.connect(_retry_turn)
	actions.add_child(_retry_turn_button)

	_connection_toggle_button = _make_button("Forbindelse", false)
	_connection_toggle_button.custom_minimum_size = Vector2(0, 34)
	_connection_toggle_button.pressed.connect(_toggle_connection_details)
	actions.add_child(_make_separator())
	actions.add_child(_connection_toggle_button)
	return panel


func _build_conversation() -> PanelContainer:
	var panel := _make_panel(COLOR_PAPER, COLOR_RULE)
	panel.name = "NegotiationPanel"
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title := _make_label("Forhandlingen · simulation", 20, COLOR_TEXT, true)
	_conversation_heading = title
	heading.add_child(title)
	_turn_status_label = _make_label("Klar til start", 14, COLOR_GOLD, true)
	_turn_status_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_turn_status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.add_child(_turn_status_label)
	_simulation_badge = _make_label("Simuleret dialog", 12, COLOR_MUTED)
	_simulation_badge.visible = false
	column.add_child(_simulation_badge)
	_notice_label = _make_label("", 16, COLOR_AMBER)
	_notice_label.visible = false
	column.add_child(_notice_label)
	column.add_child(_make_separator())

	var scroll := ScrollContainer.new()
	scroll.name = "TranscriptScroll"
	_transcript_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_transcript_column = VBoxContainer.new()
	_transcript_column.name = "Transcript"
	_transcript_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_transcript_column.add_theme_constant_override("separation", 12)
	scroll.add_child(_transcript_column)
	_add_message("Før du starter", "Start en forhandling for at læse oplægget og tale med delegationerne.", "system")

	_next_prompt_label = _make_label("Du kan genoptage dit seneste spil eller starte en ny forhandling.", 16, COLOR_MUTED)
	_next_prompt_label.name = "PromptHint"
	_next_prompt_label.max_lines_visible = 2
	_next_prompt_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_next_prompt_label)
	_session_action_button = _make_button("Start forhandling", true)
	_session_action_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_session_action_button.pressed.connect(_inline_session_action)
	column.add_child(_session_action_button)
	_review_button = _make_button("Gennemgå gemt indlæg", false)
	_review_button.visible = false
	_review_button.pressed.connect(_review_pending_turn)
	column.add_child(_review_button)
	_starter_toggle = _make_button("Skrivehjælp", false)
	_starter_toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_starter_toggle.toggle_mode = true
	_starter_toggle.toggled.connect(_toggle_starters)
	column.add_child(_starter_toggle)
	_starter_panel = VBoxContainer.new()
	_starter_panel.visible = false
	_starter_panel.add_theme_constant_override("separation", 6)
	column.add_child(_starter_panel)
	var choices := HBoxContainer.new()
	_starter_panel.add_child(choices)
	_issue_picker = OptionButton.new()
	_issue_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_issue_picker.add_theme_font_size_override("font_size", _scaled_size(18))
	_issue_picker.set_meta("base_font_size", 18)
	_issue_picker.item_selected.connect(_update_starter_context)
	choices.add_child(_issue_picker)
	_starter_picker = OptionButton.new()
	for choice in ["Spørg om vilkår", "Foreslå ændring", "Søg kompromis"]:
		_starter_picker.add_item(choice)
	_starter_picker.add_theme_font_size_override("font_size", _scaled_size(18))
	_starter_picker.set_meta("base_font_size", 18)
	choices.add_child(_starter_picker)
	_starter_context = _make_label("", 14, COLOR_MUTED)
	_starter_panel.add_child(_starter_context)
	var insert_button := _make_button("Tilføj til kladde", false)
	insert_button.pressed.connect(_insert_starter)
	_starter_panel.add_child(insert_button)

	_composer_row = BoxContainer.new()
	_composer_row.name = "ComposerRow"
	_composer_row.add_theme_constant_override("separation", 10)
	column.add_child(_composer_row)
	_composer = TextEdit.new()
	_composer.name = "ProposalComposer"
	_composer.custom_minimum_size = Vector2(0, 60)
	_composer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_composer.placeholder_text = "Skriv dit indlæg …"
	_composer.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_composer.add_theme_font_size_override("font_size", _scaled_size(20))
	_composer.set_meta("base_font_size", 20)
	_composer.add_theme_color_override("font_color", COLOR_TEXT)
	_composer.add_theme_color_override("font_placeholder_color", COLOR_MUTED)
	_composer.add_theme_stylebox_override("normal", _make_style(COLOR_WHITE, COLOR_RULE, 4))
	var edit_focus := _make_style(COLOR_WHITE, COLOR_GOLD, 4)
	edit_focus.set_border_width_all(2)
	_composer.add_theme_stylebox_override("focus", edit_focus)
	_composer.text_changed.connect(_save_draft)
	_composer_row.add_child(_composer)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	_composer_row.add_child(actions)
	_send_button = _make_button("Send forslag", true)
	_send_button.name = "SendProposalButton"
	_send_button.pressed.connect(_submit_turn)
	actions.add_child(_send_button)
	_complete_button = _make_button("Afslut", false)
	_complete_button.name = "CompleteSessionButton"
	_complete_button.tooltip_text = "Afslut forhandlingen og læs refleksionen."
	_complete_button.pressed.connect(_confirm_complete_session)
	actions.add_child(_complete_button)

	_results_panel = _make_panel(COLOR_PAPER, COLOR_RULE)
	_results_panel.name = "ResultsReflectionPanel"
	_results_panel.custom_minimum_size = Vector2(0, 184)
	_results_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_results_panel.visible = false
	column.add_child(_results_panel)
	var results_column := VBoxContainer.new()
	results_column.add_theme_constant_override("separation", 6)
	_results_panel.add_child(results_column)
	_results_status_label = _make_label("Refleksion", 16, COLOR_GOLD, true)
	_results_status_label.name = "ReflectionStatus"
	results_column.add_child(_results_status_label)
	_results_scroll = ScrollContainer.new()
	_results_scroll.name = "ResultsScroll"
	_results_scroll.custom_minimum_size = Vector2(0, 112)
	_results_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_results_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	results_column.add_child(_results_scroll)
	_results_content = VBoxContainer.new()
	_results_content.name = "ResultsContent"
	_results_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_results_content.add_theme_constant_override("separation", 8)
	_results_scroll.add_child(_results_content)
	_retry_reflection_button = _make_button("Hent refleksion igen", false)
	_retry_reflection_button.name = "RetryReflectionButton"
	_retry_reflection_button.visible = false
	_retry_reflection_button.pressed.connect(_request_reflection)
	results_column.add_child(_retry_reflection_button)
	return panel


func _scaled_size(base: int) -> int:
	return roundi(float(base) * _font_scale * _display_scale)


func _set_font_scale(index: int) -> void:
	_font_scale = [1.0, 1.25, 1.5][clampi(index, 0, 2)]
	_store["font_scale"] = _font_scale
	_save_store()
	for control in _hud_screen.find_children("*", "Control", true, false):
		if control.has_meta("base_font_size"):
			control.add_theme_font_size_override("font_size", _scaled_size(int(control.get_meta("base_font_size"))))
	_apply_layout()


func _set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	_store["reduced_motion"] = enabled
	_save_store()
	_update_camera()


func _toggle_starters(enabled: bool) -> void:
	_starter_panel.visible = enabled
	_apply_layout.call_deferred()
	if enabled:
		_update_starter_issues()


func _update_starter_issues() -> void:
	if _issue_picker == null:
		return
	var selected_id := ""
	if _issue_picker.selected >= 0 and _issue_picker.selected < _starter_issues.size():
		selected_id = str(_starter_issues[_issue_picker.selected].get("id", ""))
	_issue_picker.clear()
	_starter_issues.clear()
	var state: Variant = _session_snapshot.get("state", {})
	var issues: Variant = state.get("negotiation_issues", []) if state is Dictionary else []
	if not issues is Array or issues.is_empty():
		issues = _scenario.get("negotiation_issues", [])
	if issues is Array:
		for issue in issues:
			if not issue is Dictionary or str(issue.get("id", "")).is_empty():
				continue
			var resolved: Dictionary = _resolved_issue(issue)
			_starter_issues.append(resolved)
			_issue_picker.add_item(_reflection_text(resolved.get("title")) if not _reflection_text(resolved.get("title")).is_empty() else str(resolved.get("id")))
			if str(issue.get("id")) == selected_id:
				_issue_picker.select(_starter_issues.size() - 1)
	_update_starter_context(_issue_picker.selected)


func _resolved_issue(issue: Dictionary) -> Dictionary:
	var resolved := {}
	var definitions: Variant = _scenario.get("negotiation_issues", [])
	if definitions is Array:
		for definition in definitions:
			if definition is Dictionary and str(definition.get("id", "")) == str(issue.get("id", "")):
				resolved = definition.duplicate()
				break
	resolved.merge(issue, true)
	return resolved


func _update_starter_context(index: int) -> void:
	if _starter_context == null:
		return
	if index < 0 or index >= _starter_issues.size():
		_starter_context.text = "Ingen forhandlingspunkter er indlæst."
		return
	var issue: Dictionary = _starter_issues[index]
	var description := _reflection_text(issue.get("description"))
	_starter_context.text = _clip_board_text(description, 180)


func _learning_briefing_body(key: String) -> String:
	var briefings: Variant = _scenario.get("learning_briefings", [])
	if not briefings is Array:
		return ""
	for briefing in briefings:
		if not briefing is Dictionary or str(briefing.get("key", "")) != key:
			continue
		var roles: Variant = briefing.get("role_ids", [])
		if roles is Array and roles.has(PLAYER_ROLE_ID):
			return _reflection_text(briefing.get("body"))
	return ""


func _briefing_text(body: String) -> String:
	var lines := PackedStringArray()
	for line in body.split("\n"):
		if not line.strip_edges().begins_with("https://"):
			lines.append(line)
	return "\n".join(lines).strip_edges()


func _is_learning_source(url: String) -> bool:
	return url.begins_with("https://history.state.gov/") or url.begins_with("https://www.archives.gov/")


func _add_briefing_links(parent: VBoxContainer, body: String) -> bool:
	var added := false
	for line in body.split("\n"):
		var url := line.strip_edges()
		if not _is_learning_source(url):
			continue
		var link := _make_button("Læs historisk kilde (engelsk)", false)
		link.tooltip_text = url
		link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		link.pressed.connect(_open_learning_source.bind(url))
		parent.add_child(link)
		added = true
	return added


func _open_learning_source(url: String) -> void:
	if not _is_learning_source(url):
		return
	if OS.shell_open(url) != OK:
		DisplayServer.clipboard_set(url)
		_set_status("Kildelinket er kopieret til udklipsholderen.", "ok")


func _insert_starter() -> void:
	var index := _issue_picker.selected
	if index < 0 or index >= _starter_issues.size() or not _composer.editable:
		return
	var issue: Dictionary = _starter_issues[index]
	var title := _reflection_text(issue.get("title"))
	if title.is_empty():
		title = str(issue.get("id", ""))
	var starter := ""
	match _starter_picker.selected:
		0:
			starter = "Hvilken betingelse skal være opfyldt, før I kan støtte et forslag om %s?" % title
		1:
			starter = "Jeg foreslår, at vi undersøger en ændring af %s. Hvilken omkostning ser I?" % title
		2:
			starter = "Kan vi finde et kompromis om %s, hvis begge delegationer får deres vigtigste hensyn belyst?" % title
	match str(issue.get("id", "")):
		"french_security":
			starter = [
				"Hvem skal kontrollere garantien ved Rhinen, og hvornår bør den vurderes igen?",
				"Jeg anbefaler en tidsbegrænset garanti med fælles kontrol, fordi …",
				"Kan en kortere garanti med fælles kontrol give Frankrig tilstrækkelig tryghed?"
			][_starter_picker.selected]
		"reparations":
			starter = [
				"Hvilke skader bør dækkes først, og hvordan vurderer vi betalingsevnen?",
				"Jeg foreslår en betalingsplan for erstatningen, så …",
				"Kan en første betaling til genopbygning følges af en senere vurdering?"
			][_starter_picker.selected]
		"shandong":
			starter = [
				"Hvordan kan Kina blive hørt om Shandong, før der gives en anbefaling?",
				"Jeg anbefaler, at Kina fremlægger sit krav om Shandong, fordi …",
				"Kan vi høre både Kina og Japan om rettighederne, før vi anbefaler en løsning?"
			][_starter_picker.selected]
	if not _composer.text.strip_edges().is_empty():
		_composer.text += "\n\n"
	_composer.text += starter
	_save_draft()
	_composer.set_caret_line(_composer.get_line_count() - 1)
	_composer.grab_focus()
	_starter_toggle.button_pressed = false


func _save_draft() -> void:
	var record := _current_record()
	if record.is_empty() or _composer == null:
		return
	record["draft"] = _composer.text
	_save_store()


func _inline_session_action() -> void:
	var record := _current_record()
	if _session_completed or record.is_empty():
		_confirm_new_session()
	else:
		_resume_saved_session()


func _confirm_new_session() -> void:
	if _operation_in_progress:
		return
	if _current_record().is_empty() or _session_completed:
		_start_new_session()
		return
	_confirm_action(
		"Start en ny forhandling?",
		"Den nuværende forhandling og dens kladde bliver gemt lokalt. En ny forhandling åbnes.",
		"Start ny",
		_start_new_session
	)


func _confirm_complete_session() -> void:
	if _operation_in_progress:
		return
	var record := _current_record()
	var pending: Variant = record.get("pending_turn", {})
	if pending is Dictionary and not pending.is_empty():
		_set_status("Afklar det gemte indlæg, før du afslutter.", "error")
		return
	var completion: Variant = record.get("pending_completion", {})
	if completion is Dictionary and not completion.is_empty():
		_complete_session()
		return
	var message := "Forhandlingen afsluttes, og du får en refleksion over dine valg."
	if _composer != null and not _composer.text.strip_edges().is_empty():
		message += " Din usendte kladde bliver ikke sendt."
	_confirm_action("Afslut forhandlingen?", message, "Afslut", _complete_session)


func _confirm_action(title: String, message: String, action_label: String, action: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = title
	dialog.dialog_text = message
	dialog.ok_button_text = action_label
	dialog.cancel_button_text = "Annuller"
	dialog.min_size = Vector2i(440, 150)
	dialog.get_label().add_theme_font_size_override("font_size", _scaled_size(18))
	dialog.get_ok_button().add_theme_font_size_override("font_size", _scaled_size(18))
	dialog.get_cancel_button().add_theme_font_size_override("font_size", _scaled_size(18))
	add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		dialog.queue_free()
		action.call()
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.popup_centered()
	dialog.get_cancel_button().call_deferred("grab_focus")

func _make_label(
	text_value: String,
	font_size: int,
	color: Color,
	bold: bool = false
) -> Label:
	var label := Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var base_size := 18
	if font_size <= 11:
		base_size = 16
	elif font_size >= 18:
		base_size = 22
	elif font_size >= 15:
		base_size = 20
	label.set_meta("base_font_size", base_size)
	label.add_theme_font_size_override("font_size", _scaled_size(base_size))
	label.add_theme_color_override("font_color", color)
	if bold:
		if _heading_font == null:
			_heading_font = FontVariation.new()
			_heading_font.base_font = ThemeDB.fallback_font
			_heading_font.variation_embolden = 0.6
		label.add_theme_font_override("font", _heading_font)
		label.add_theme_constant_override("line_spacing", 2)
	return label


func _make_separator() -> HSeparator:
	var separator := HSeparator.new()
	var rule := StyleBoxLine.new()
	rule.color = COLOR_RULE
	rule.thickness = 1
	separator.add_theme_stylebox_override("separator", rule)
	return separator


func _make_panel(_background: Color, _border: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := _make_style(COLOR_PAPER, COLOR_RULE, 5)
	style.content_margin_left = 0
	style.content_margin_top = 0
	style.content_margin_right = 0
	style.content_margin_bottom = 0
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_style(background: Color, border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(background.r, background.g, background.b, 1.0)
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 10
	style.content_margin_top = 6
	style.content_margin_right = 10
	style.content_margin_bottom = 6
	return style


func _make_button(text_value: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_ALL
	button.set_meta("base_font_size", 18)
	button.add_theme_font_size_override("font_size", _scaled_size(18))
	button.add_theme_color_override("font_color", COLOR_WHITE if primary else COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", COLOR_WHITE if primary else COLOR_GOLD)
	button.add_theme_color_override("font_pressed_color", COLOR_WHITE if primary else COLOR_GOLD)
	button.add_theme_color_override("font_disabled_color", COLOR_MUTED)
	var base := COLOR_BURGUNDY if primary else COLOR_WHITE
	var border := COLOR_BURGUNDY if primary else COLOR_RULE
	button.add_theme_stylebox_override("normal", _make_style(base, border, 4))
	button.add_theme_stylebox_override("hover", _make_style(base.darkened(0.08) if primary else COLOR_PAPER, COLOR_GOLD, 4))
	button.add_theme_stylebox_override("pressed", _make_style(base.darkened(0.14) if primary else COLOR_PAPER.darkened(0.05), COLOR_GOLD, 4))
	button.add_theme_stylebox_override("disabled", _make_style(COLOR_PAPER.darkened(0.05), COLOR_RULE, 4))
	var focus := _make_style(Color.TRANSPARENT, COLOR_GOLD, 4)
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	return button

func _connect_backend() -> void:
	if _operation_in_progress:
		return
	var candidate := _endpoint_input.text.strip_edges().trim_suffix("/") if _endpoint_input != null else _api_base_url
	if not _is_safe_endpoint(candidate):
		_set_status(
			"Brug HTTPS til en ekstern server. Almindelig HTTP er kun tilladt på localhost.",
			"error"
		)
		return

	_api_base_url = candidate
	_api.call("set_base_url", _api_base_url)
	_save_store()
	_set_busy(true)
	_set_status("Kontrollerer backend …", "working")

	var health: Dictionary = {}
	for attempt in range(3):
		health = await _api.call("get_json", "/healthz", "", 8.0)
		if health.get("ok", false):
			break
		var status := int(health.get("status", 0))
		if attempt == 2 or status not in [0, 502, 503, 504]:
			break
		_set_status("Forbindelsen svarer langsomt. Prøver igen …", "working")
		await get_tree().create_timer(1.5 * (attempt + 1)).timeout
	if not health.get("ok", false):
		_backend_ready = false
		_scenario_available = false
		_set_status("Backend kan ikke nås: %s" % health.get("error", "Ukendt netværksfejl"), "error")
		_set_busy(false)
		return

	var ready: Dictionary = await _api.call("get_json", "/readyz", "")
	if not ready.get("ok", false) or not ready.get("data", {}).get("database", false):
		_backend_ready = false
		_scenario_available = false
		_set_status("Backend svarer, men databasen er ikke klar.", "error")
		_set_busy(false)
		return
	_backend_ready = true

	var scenario_response: Dictionary = await _api.call(
		"get_json",
		"/api/v1/scenarios/" + SCENARIO_SLUG,
		""
	)
	if not scenario_response.get("ok", false):
		_scenario_available = false
		_set_status(
			"Backend er klar, men Versailles-sagen kunne ikke indlæses: %s"
			% scenario_response.get("error", "Ukendt fejl"),
			"error"
		)
		_set_busy(false)
		return

	_scenario = scenario_response.get("data", {})
	if str(_scenario.get("version", "")) != PINNED_SCENARIO_VERSION:
		_scenario_available = false
		_set_status(
			"Forkert scenarieversion: forventede %s, men backend har %s."
			% [PINNED_SCENARIO_VERSION, str(_scenario.get("version", "ukendt"))],
			"error"
		)
		_set_busy(false)
		return
	_active_scenario = _scenario
	_scenario_available = not _scenario.is_empty()
	_update_scenario_labels()
	_update_issue_board()
	if _room != null:
		_populate_delegates(_room, _scenario)

	var narrators: Dictionary = await _api.call("get_json", "/api/v1/narrators", "")
	_narrator_ready = false
	if narrators.get("ok", false) and narrators.get("data") is Array:
		for narrator in narrators["data"]:
			if narrator is Dictionary and narrator.get("id") == NARRATOR_ID:
				_narrator_ready = bool(narrator.get("ready", false))
				break
	if _narrator_ready:
		_narrator_status_label.text = "ChatGPT 6 Luna: klar"
		_narrator_status_label.add_theme_color_override("font_color", COLOR_GREEN)
	else:
		_narrator_status_label.text = "ChatGPT 6 Luna: ikke klar endnu — åbningen kan fejle"
		_narrator_status_label.add_theme_color_override("font_color", COLOR_AMBER)

	print(
		"CASES backend ready: %s/%s; gpt6_luna_high_ready=%s"
		% [str(_scenario.get("slug", "")), str(_scenario.get("version", "")), str(_narrator_ready)]
	)
	if _narrator_ready:
		_set_status("Forbundet. Scenariet er klar.", "ok")
	else:
		_set_status("Scenariet er indlæst, men fortælleren er ikke klar. Kontrollér forbindelsen.", "error")
	_sidebar_status.text = "Forbundet · %s" % _api_base_url
	_sidebar_status.add_theme_color_override("font_color", COLOR_GREEN)
	_update_session_label()
	_set_busy(false)


func _is_safe_endpoint(value: String) -> bool:
	if value.is_empty() or value.contains("@") or value.contains("?") or value.contains("#"):
		return false
	var lower := value.to_lower()
	if lower.begins_with("https://"):
		return true
	if lower == "http://localhost" or lower.begins_with("http://localhost:"):
		return true
	if lower == "http://127.0.0.1" or lower.begins_with("http://127.0.0.1:"):
		return true
	return false


func _update_scenario_labels() -> void:
	var metadata: Dictionary = _scenario.get("metadata", {})
	var full_title := str(metadata.get("title", "Fredskonferencen i Paris")).strip_edges()
	var is_versailles := SCENARIO_SLUG == "versailles-1919"
	var display_title := full_title
	if is_versailles:
		display_title = "Fredskonferencen i Paris"
	else:
		var title_separator := full_title.find(":")
		if title_separator >= 0:
			display_title = full_title.substr(0, title_separator).strip_edges()
	_scenario_title_label.text = display_title
	_scenario_title_label.tooltip_text = "Paris, 1919" if is_versailles else full_title
	_scenario_summary_label.text = (
		"Paris, 1919. Forhandl om, hvordan freden skal se ud efter krigen."
		if is_versailles
		else str(metadata.get("summary", "Samtalerne tager udgangspunkt i fredsforhandlingerne i Paris."))
	)
	var overview := _learning_briefing_body("briefing_overview")
	if is_versailles and not overview.is_empty():
		_scenario_summary_label.text = overview.get_slice("\n\n", 0).strip_edges()
	_player_role = {}
	var roles: Array = _scenario.get("roles", [])
	for role in roles:
		if role is Dictionary and role.get("id") == PLAYER_ROLE_ID:
			_player_role = role
			break
	if not _player_role.is_empty():
		_role_title_label.text = (
			"Britisk rådgiver"
			if is_versailles
			else str(_player_role.get("title", "Britisk rådgiver"))
		)
		_role_intro_label.text = (
			"Du rådgiver Storbritannien ved fredsforhandlingerne."
			if is_versailles
			else str(_player_role.get("introduction", "Du rådgiver en delegation ved fredsforhandlingerne."))
		)
	else:
		_role_title_label.text = "Den britiske rolle mangler"
		_role_intro_label.text = "Tjek, at scenariet er hentet korrekt fra serveren."


func _start_new_session() -> void:
	if _operation_in_progress or not _backend_ready or not _scenario_available or not _narrator_ready:
		return
	if not _current_record().is_empty() and str(_current_record().get("session_id", "")).is_empty():
		_set_status("Genoptag først den igangværende oprettelse.", "error")
		return
	if not _active_scenario.is_empty():
		_scenario = _active_scenario
		_update_scenario_labels()

	_session_completed = false
	_reflection_retry_pending = false
	_reflection_failed_permanently = false
	_reflection_loading = false
	_reflection_error = ""
	_reflection_result = {}
	var record := {
		"local_id": _make_uuid(),
		"session_id": "",
		"scenario": SCENARIO_SLUG,
		"scenario_version": PINNED_SCENARIO_VERSION,
		"role_id": PLAYER_ROLE_ID,
		"narrator": NARRATOR_ID,
		"creation_key": _make_uuid(),
		"capability": _make_capability(),
		"pending_turn": {},
		"pending_request_id": "",
		"draft": "",
		"pending_needs_review": false,
		"reflection": {},
		"pending_completion": {},
	}
	var sessions: Array = _store.get("sessions", [])
	sessions.append(record)
	_store["sessions"] = sessions
	_store["current_session_local_id"] = record["local_id"]
	_session_snapshot = {}
	_opening = {}
	_turns = []
	_composer.text = ""
	_speaker_view = false
	_active_delegate_id = "france"
	_save_store()
	_update_issue_board()
	_render_transcript()
	_operation_in_progress = true
	_update_controls()
	_set_status("Opretter en fast britisk session …", "working")
	var created := await _create_session(record)
	if not created:
		_operation_in_progress = false
		_update_controls()
		return
	await _restore_session(record)


func _refresh_saved_picker() -> void:
	if _saved_picker == null:
		return
	var selected_id := ""
	if _saved_picker.selected >= 0:
		selected_id = str(_saved_picker.get_item_metadata(_saved_picker.selected))
	if selected_id.is_empty():
		selected_id = str(_store.get("current_session_local_id", ""))
	_saved_picker.clear()
	var sessions: Variant = _store.get("sessions", [])
	if not sessions is Array:
		return
	for index in range(sessions.size()):
		var record: Variant = sessions[index]
		if not record is Dictionary:
			continue
		var local_id := str(record.get("local_id", ""))
		if local_id.is_empty():
			continue
		var caption := "Forhandling %d" % (index + 1)
		if local_id == str(_store.get("current_session_local_id", "")):
			caption += " · aktuel"
		_saved_picker.add_item(caption)
		var item_index := _saved_picker.item_count - 1
		_saved_picker.set_item_metadata(item_index, local_id)
		if local_id == selected_id:
			_saved_picker.select(item_index)


func _resume_selected_session() -> void:
	if _operation_in_progress or not _backend_ready or _saved_picker == null or _saved_picker.selected < 0:
		return
	var local_id := str(_saved_picker.get_item_metadata(_saved_picker.selected))
	if local_id.is_empty():
		return
	if local_id != str(_store.get("current_session_local_id", "")):
		_store["current_session_local_id"] = local_id
		_session_snapshot = {}
		_opening = {}
		_turns = []
		_session_completed = false
		_composer.text = ""
		_speaker_view = false
		_active_delegate_id = "france"
		_save_store()
		_update_issue_board()
		_render_transcript()
	await _resume_saved_session()


func _resume_saved_session() -> void:
	if _operation_in_progress or not _backend_ready:
		return
	var record := _current_record()
	if record.is_empty():
		_set_status("Der er ingen gemt session at genoptage.", "error")
		return
	_store["current_session_local_id"] = str(record.get("local_id", ""))
	_save_store()
	_operation_in_progress = true
	_update_controls()
	if str(record.get("session_id", "")).is_empty():
		_set_status("Fortsætter den idempotente session-oprettelse …", "working")
		var created := await _create_session(record)
		if not created:
			_operation_in_progress = false
			_update_controls()
			return
	await _restore_session(record)


func _create_session(record: Dictionary) -> bool:
	var payload := {
		"scenario": SCENARIO_SLUG,
		"scenario_version": str(record.get("scenario_version", PREVIOUS_SCENARIO_VERSION)),
		"role_id": PLAYER_ROLE_ID,
		"narrator": NARRATOR_ID,
	}
	var headers := {
		"Idempotency-Key": str(record.get("creation_key", "")),
		"X-Session-Capability": str(record.get("capability", "")),
	}
	var response: Dictionary = await _api.call(
		"post_json",
		"/api/v1/sessions",
		payload,
		"",
		headers
	)
	if not response.get("ok", false):
		_set_status("Sessionen blev ikke oprettet: %s" % response.get("error", "Ukendt fejl"), "error")
		return false

	var data: Dictionary = response.get("data", {})
	var session_id := str(data.get("id", ""))
	if session_id.is_empty():
		_set_status("Backend svarede uden et session-id.", "error")
		return false
	record["session_id"] = session_id
	var returned_capability := str(data.get("token", ""))
	if not returned_capability.is_empty():
		record["capability"] = returned_capability
	_store["current_session_local_id"] = str(record.get("local_id", ""))
	_save_store()
	return true


func _restore_session(record: Dictionary) -> void:
	_reflection_retry_pending = false
	_reflection_failed_permanently = false
	var session_id := str(record.get("session_id", ""))
	var capability := str(record.get("capability", ""))
	if session_id.is_empty() or capability.is_empty():
		_set_status("Den gemte session mangler de nødvendige lokale data.", "error")
		_operation_in_progress = false
		_update_controls()
		return

	var session_response: Dictionary = await _api.call(
		"get_json",
		"/api/v1/sessions/" + session_id,
		capability
	)
	if not session_response.get("ok", false):
		_set_status(
			"Sessionen kunne ikke genoptages: %s. Opret en ny session, hvis den er udløbet."
			% session_response.get("error", "Ukendt fejl"),
			"error"
		)
		_operation_in_progress = false
		_update_controls()
		return
	_session_snapshot = session_response.get("data", {})
	var session_version := str(_session_snapshot.get("scenario_version", ""))
	if (
		str(_session_snapshot.get("scenario", "")) != SCENARIO_SLUG
		or session_version not in [PINNED_SCENARIO_VERSION, PREVIOUS_SCENARIO_VERSION]
	):
		_set_status(
			"Den gemte session tilhører en anden scenarieversion end %s."
			% PINNED_SCENARIO_VERSION,
			"error"
		)
		_operation_in_progress = false
		_update_controls()
		return
	if str(_scenario.get("version", "")) != session_version:
		var pinned: Dictionary = await _api.call(
			"get_json", "/api/v1/scenarios/%s?version=%s" % [SCENARIO_SLUG, session_version], ""
		)
		var pinned_data: Variant = pinned.get("data", {})
		if not pinned.get("ok", false) or not pinned_data is Dictionary or str(pinned_data.get("version", "")) != session_version:
			_set_status("Den gemte scenarieversion kunne ikke hentes. Prøv igen.", "error")
			_operation_in_progress = false
			_update_controls()
			return
		_scenario = pinned_data
		_update_scenario_labels()
		_update_issue_board()
	_current_turn_number = int(_session_snapshot.get("turn_number", 0))
	var cached_reflection: Variant = record.get("reflection", {})
	_reflection_result = cached_reflection if cached_reflection is Dictionary else {}

	var initialization: Dictionary = await _api.call(
		"get_json",
		"/api/v1/sessions/%s/initialization" % session_id,
		capability
	)
	if not initialization.get("ok", false):
		_set_status("Åbningen kunne ikke læses: %s" % initialization.get("error", "Ukendt fejl"), "error")
		_operation_in_progress = false
		_update_controls()
		return

	var turns_response: Dictionary = await _api.call(
		"get_json",
		"/api/v1/sessions/%s/turns" % session_id,
		capability
	)
	if not turns_response.get("ok", false):
		_set_status("Samtalehistorikken kunne ikke læses.", "error")
		_operation_in_progress = false
		_update_controls()
		return

	var initialization_data: Dictionary = initialization.get("data", {})
	_opening = initialization_data.get("opening", {}) if initialization_data.get("opening") is Dictionary else {}
	_turns = turns_response.get("data", {}).get("turns", [])
	_session_completed = _session_snapshot.get("state", {}).get("completion_status") == "complete"
	var saved_pending: Variant = record.get("pending_turn", {})
	_composer.text = (
		_reflection_text(saved_pending.get("text"))
		if saved_pending is Dictionary and not saved_pending.is_empty()
		else str(record.get("draft", ""))
	)
	_update_briefing_labels()
	_render_transcript()
	_update_session_label()

	var init_status := str(initialization_data.get("status", ""))
	if init_status in ["queued", "running", "uninitialized"]:
		_set_status("Backend forbereder åbningen …", "working")
		await _poll_initialization(record)
		return
	if init_status == "retryable_failure":
		_retry_opening_button.visible = true
		_set_status("Åbningen kunne ikke genereres. Du kan prøve igen.", "error")
		_operation_in_progress = false
		_update_controls()
		return
	if init_status == "failed":
		_set_status("Backend kunne ikke oprette åbningen.", "error")
		_operation_in_progress = false
		_update_controls()
		return
	if init_status != "ready" and init_status != "not_applicable":
		_set_status("Ukendt status fra backend: %s" % init_status, "error")
		_operation_in_progress = false
		_update_controls()
		return
	if _session_completed:
		var pending_completion: Variant = record.get("pending_completion", {})
		if pending_completion is Dictionary and not pending_completion.is_empty():
			record["pending_completion"] = {}
			_save_store()
		_operation_in_progress = false
		_render_transcript()
		_update_controls()
		await _request_reflection()
		return

	await _resume_pending_turn(record, _session_snapshot.get("pending_request", {}))


func _poll_initialization(record: Dictionary) -> void:
	var session_id := str(record.get("session_id", ""))
	var capability := str(record.get("capability", ""))
	for attempt in range(INITIALIZATION_POLL_LIMIT):
		var response: Dictionary = await _api.call(
			"get_json",
			"/api/v1/sessions/%s/initialization" % session_id,
			capability
		)
		if not response.get("ok", false):
			_set_status("Status for åbningen kunne ikke hentes: %s" % response.get("error", ""), "error")
			_operation_in_progress = false
			_update_controls()
			return
		var data: Dictionary = response.get("data", {})
		var status := str(data.get("status", ""))
		if status == "ready":
			_opening = data.get("opening", {}) if data.get("opening") is Dictionary else {}
			var refreshed := await _refresh_authoritative_state(record)
			if not refreshed:
				_operation_in_progress = false
				_update_controls()
				return
			_retry_opening_button.visible = false
			_set_status("Åbningen er klar. Forhandlingen kan begynde.", "ok")
			await _resume_pending_turn(record, _session_snapshot.get("pending_request", {}))
			return
		if status == "retryable_failure":
			_retry_opening_button.visible = true
			_set_status("Åbningen fejlede, men kan forsøges igen.", "error")
			_operation_in_progress = false
			_update_controls()
			return
		if status == "failed":
			_set_status("Backend markerede åbningen som fejlet.", "error")
			_operation_in_progress = false
			_update_controls()
			return
		if attempt % 5 == 0:
			_set_status("Backend forbereder åbningen … (%d sek.)" % attempt, "working")
		await get_tree().create_timer(1.0).timeout

	_set_status(
		"Åbningen tager længere tid end forventet. Genoptag sessionen for at kontrollere igen.",
		"error"
	)
	_operation_in_progress = false
	_update_controls()


func _retry_opening() -> void:
	if _operation_in_progress:
		return
	var record := _current_record()
	if record.is_empty():
		return
	_operation_in_progress = true
	_update_controls()
	var response: Dictionary = await _api.call(
		"post_json",
		"/api/v1/sessions/%s/initialization/retry" % str(record.get("session_id", "")),
		null,
		str(record.get("capability", "")),
		{}
	)
	if not response.get("ok", false):
		_set_status("Åbningen kan ikke genstartes: %s" % response.get("error", ""), "error")
		_operation_in_progress = false
		_update_controls()
		return
	_retry_opening_button.visible = false
	await _poll_initialization(record)


func _resume_pending_turn(record: Dictionary, server_pending: Variant) -> void:
	if _session_completed:
		var pending_completion: Variant = record.get("pending_completion", {})
		if pending_completion is Dictionary and not pending_completion.is_empty():
			record["pending_completion"] = {}
			_save_store()
		_operation_in_progress = false
		_render_transcript()
		_update_controls()
		await _request_reflection()
		return

	var saved_request_id := str(record.get("pending_request_id", ""))
	if not saved_request_id.is_empty():
		_latest_turn_request_id = saved_request_id
		var request_is_local := not bool(record.get("pending_request_is_external", false))
		await _poll_turn_request(record, saved_request_id, request_is_local)
		return

	var pending_turn: Variant = record.get("pending_turn", {})
	if pending_turn is Dictionary and not pending_turn.is_empty():
		_composer.text = str(pending_turn.get("text", ""))
		var expected := int(pending_turn.get("expected_turn", -1))
		if bool(record.get("pending_needs_review", false)) or _current_turn_number != expected:
			_mark_pending_review(record)
			_operation_in_progress = false
			_update_controls()
			return
		await _send_saved_turn(record, pending_turn)
		return

	if server_pending is Dictionary and not str(server_pending.get("request_id", "")).is_empty():
		_latest_turn_request_id = str(server_pending.get("request_id", ""))
		record["pending_request_id"] = _latest_turn_request_id
		record["pending_request_is_external"] = true
		record["external_request_retryable"] = false
		_save_store()
		await _poll_turn_request(record, _latest_turn_request_id, false)
		return

	var pending_completion: Variant = record.get("pending_completion", {})
	if pending_completion is Dictionary and not pending_completion.is_empty():
		await _send_completion(record, pending_completion)
		return

	_set_status("Sessionen er genoptaget.", "ok")
	_operation_in_progress = false
	_update_controls()


func _submit_turn() -> void:
	if _operation_in_progress or _session_completed or not _backend_ready:
		return
	var text_value := _composer.text.strip_edges()
	if text_value.is_empty():
		_set_status("Skriv et indlæg først.", "error")
		return
	var record := _current_record()
	if record.is_empty() or str(record.get("session_id", "")).is_empty():
		_set_status("Start eller genoptag en session, før du skriver.", "error")
		return

	var pending: Dictionary = record.get("pending_turn", {})
	if bool(record.get("pending_needs_review", false)):
		_set_status("Gennemgå det gemte indlæg, før du sender igen.", "error")
		return
	if not pending.is_empty():
		if str(pending.get("text", "")) != text_value:
			_set_status(
				"Et tidligere indlæg afventer stadig svar. Genoptag det, før du skriver et nyt.",
				"error"
			)
			return
	else:
		pending = {
			"client_turn_id": _make_uuid(),
			"expected_turn": _current_turn_number,
			"text": text_value,
		}
		record["pending_turn"] = pending
		_save_store()

	_operation_in_progress = true
	_update_controls()
	await _send_saved_turn(record, pending)


func _send_saved_turn(record: Dictionary, pending: Dictionary) -> void:
	_stop_dialogue_playback()
	var session_id := str(record.get("session_id", ""))
	var capability := str(record.get("capability", ""))
	var turn_id := str(pending.get("client_turn_id", ""))
	var payload := {
		"client_turn_id": turn_id,
		"expected_turn": int(pending.get("expected_turn", _current_turn_number)),
		"text": str(pending.get("text", "")),
		"input_language": "da",
	}
	var headers := {"Idempotency-Key": turn_id}
	_set_status("Indlæg sendes til backend …", "working")
	_set_actor_talking(false)

	var response: Dictionary = await _api.call(
		"post_json",
		"/api/v1/sessions/%s/turns" % session_id,
		payload,
		capability,
		headers
	)
	if not response.get("ok", false):
		var response_data: Variant = response.get("data", {})
		if int(response.get("status", 0)) == 409 and response_data is Dictionary and response_data.has("request_id"):
			_latest_turn_request_id = str(response_data.get("request_id", ""))
			record["pending_request_id"] = _latest_turn_request_id
			record["pending_request_is_external"] = true
			record["external_request_retryable"] = false
			_save_store()
			_set_status("En anden tur er allerede i gang. Dit indlæg er gemt, mens status kontrolleres …", "working")
			await _poll_turn_request(record, _latest_turn_request_id, false)
			return
		if (
			int(response.get("status", 0)) == 409
			and str(response.get("error", "")).contains("Expected turn does not match session")
		):
			var refreshed := await _refresh_authoritative_state(record)
			if refreshed:
				_mark_pending_review(record)
				_set_actor_talking(false)
			_operation_in_progress = false
			_update_controls()
			return
		_set_actor_talking(false)
		_set_status(
			"Indlægget blev ikke bekræftet: %s. Det kan sendes sikkert igen."
			% response.get("error", "Ukendt fejl"),
			"error"
		)
		_operation_in_progress = false
		_update_controls()
		return

	var result_data: Dictionary = response.get("data", {})
	_latest_turn_request_id = str(result_data.get("request_id", ""))
	if _latest_turn_request_id.is_empty():
		_set_actor_talking(false)
		_set_status("Backend svarede uden et turn-request-id.", "error")
		_operation_in_progress = false
		_update_controls()
		return
	record["pending_request_id"] = _latest_turn_request_id
	record["pending_request_is_external"] = false
	record["external_request_retryable"] = false
	_save_store()
	await _poll_turn_request(record, _latest_turn_request_id, true)


func _poll_turn_request(
	record: Dictionary, request_id: String, resolve_local_turn: bool = true
) -> void:
	var capability := str(record.get("capability", ""))
	for attempt in range(TURN_POLL_LIMIT):
		var response: Dictionary = await _api.call(
			"get_json",
			"/api/v1/turn-requests/" + request_id,
			capability
		)
		if not response.get("ok", false):
			_set_actor_talking(false)
			_set_status(
				"Turn-status kunne ikke hentes. Sessionen kan genoptages senere.",
				"error"
			)
			_operation_in_progress = false
			_update_controls()
			return
		var data: Dictionary = response.get("data", {})
		var status := str(data.get("status", ""))
		if status == "completed":
			var refreshed := await _refresh_authoritative_state(record)
			if not refreshed:
				_operation_in_progress = false
				_update_controls()
				return
			if resolve_local_turn:
				_clear_pending_turn(record, true)
				_set_status("Svaret er gemt i sessionen.", "ok")
			else:
				_finish_external_request(record)
				_set_status(
					"En anden tur blev gemt. Dit indlæg er bevaret; kontrollér det, og send igen.",
					"ok"
				)
			_set_actor_talking(false)
			_retry_turn_button.visible = false
			_operation_in_progress = false
			_update_controls()
			if (
				not _session_completed and resolve_local_turn and not _turns.is_empty()
				and not (_reading_focus or _compact_points or _room_only)
			):
				var latest_turn: Variant = _turns.back()
				if latest_turn is Dictionary:
					_start_dialogue_playback(latest_turn.get("dialogue", []))
			if _session_completed:
				var pending_completion: Variant = record.get("pending_completion", {})
				if pending_completion is Dictionary and not pending_completion.is_empty():
					record["pending_completion"] = {}
					_save_store()
				await _request_reflection()
				return
			var pending_completion: Variant = record.get("pending_completion", {})
			if pending_completion is Dictionary and not pending_completion.is_empty():
				await _send_completion(record, pending_completion)
				return
			return
		if status == "retryable_failure":
			var failure: Dictionary = data.get("failure", {})
			_latest_turn_request_id = request_id
			_retry_turn_button.visible = true
			_set_actor_talking(false)
			if resolve_local_turn:
				_retry_turn_button.text = "Genforsøg turen"
				_set_status(
					"Svaret fejlede, men kan forsøges igen: %s"
					% failure.get("message", "Backendens turn-worker kunne ikke færdiggøre turen."),
					"error"
				)
			else:
				record["external_request_retryable"] = true
				_save_store()
				_retry_turn_button.text = "Genforsøg den anden tur"
				_set_status(
					"En anden tur venter på genforsøg. Dit indlæg er gemt imens.",
					"error"
				)
			_operation_in_progress = false
			_update_controls()
			return
		if status == "failed":
			var failure: Dictionary = data.get("failure", {})
			if resolve_local_turn:
				_clear_pending_turn(record, false)
			else:
				_finish_external_request(record)
			_retry_turn_button.visible = false
			_set_actor_talking(false)
			if resolve_local_turn:
				_set_status(
					"Turen kunne ikke gennemføres: %s"
					% failure.get("message", "Backendens turn-worker afviste turen."),
					"error"
				)
			else:
				_set_status(
					"Den anden tur fejlede permanent. Dit indlæg er bevaret og kan sendes igen.",
					"error"
				)
			_operation_in_progress = false
			_update_controls()
			return
		if status == "cancelled":
			if resolve_local_turn:
				_clear_pending_turn(record, false)
			else:
				_finish_external_request(record)
			_retry_turn_button.visible = false
			_set_actor_talking(false)
			_set_status("Turen blev annulleret. Dit indlæg er stadig tilgængeligt.", "error")
			_operation_in_progress = false
			_update_controls()
			return
		if status in ["queued", "running"]:
			if attempt % 5 == 0:
				_set_status("Backendens turn-worker behandler indlægget … (%d sek.)" % attempt, "working")
			await get_tree().create_timer(1.0).timeout
			continue
		_set_status("Ukendt turn-status fra backend: %s" % status, "error")
		_operation_in_progress = false
		_update_controls()
		return

	_set_actor_talking(false)
	_set_status(
		"Svaret er stadig under behandling. Genoptag sessionen senere for at kontrollere status.",
		"error"
	)
	_operation_in_progress = false
	_update_controls()


func _retry_turn() -> void:
	if _operation_in_progress or _latest_turn_request_id.is_empty():
		return
	var record := _current_record()
	if record.is_empty():
		return
	_operation_in_progress = true
	_update_controls()
	var request_is_local := not bool(record.get("pending_request_is_external", false))
	var response: Dictionary = await _api.call(
		"post_json",
		"/api/v1/turn-requests/%s/retry" % _latest_turn_request_id,
		null,
		str(record.get("capability", "")),
		{}
	)
	if not response.get("ok", false):
		_set_status("Turen kan ikke genstartes: %s" % response.get("error", ""), "error")
		_operation_in_progress = false
		_update_controls()
		return
	record["external_request_retryable"] = false
	_save_store()
	_retry_turn_button.visible = false
	_set_actor_talking(false)
	await _poll_turn_request(record, _latest_turn_request_id, request_is_local)


func _complete_session() -> void:
	if _operation_in_progress or not _backend_ready or _session_completed:
		return
	var record := _current_record()
	if record.is_empty() or str(record.get("session_id", "")).is_empty():
		return
	if _opening.is_empty():
		_set_status("Åbningen skal være klar, før forløbet kan afsluttes.", "error")
		return
	var pending: Variant = record.get("pending_completion", {})
	if not (pending is Dictionary) or pending.is_empty():
		pending = {
			"client_turn_id": _make_uuid(),
			"expected_turn": _current_turn_number,
		}
		record["pending_completion"] = pending
		_save_store()
	await _send_completion(record, pending)


func _send_completion(record: Dictionary, pending: Dictionary) -> void:
	_stop_dialogue_playback()
	if not _operation_in_progress:
		_operation_in_progress = true
		_update_controls()
	var client_turn_id := str(pending.get("client_turn_id", ""))
	if client_turn_id.is_empty():
		pending["client_turn_id"] = _make_uuid()
		client_turn_id = str(pending["client_turn_id"])
		pending["expected_turn"] = _current_turn_number
		record["pending_completion"] = pending
		_save_store()
	var payload := {
		"client_turn_id": client_turn_id,
		"expected_turn": int(pending.get("expected_turn", _current_turn_number)),
	}
	var response: Dictionary = await _api.call(
		"post_json",
		"/api/v1/sessions/%s/completion" % str(record.get("session_id", "")),
		payload,
		str(record.get("capability", "")),
		{"Idempotency-Key": client_turn_id}
	)
	if not response.get("ok", false):
		var response_data: Variant = response.get("data", {})
		if int(response.get("status", 0)) == 409 and response_data is Dictionary:
			var conflicting_request_id := str(response_data.get("request_id", ""))
			if not conflicting_request_id.is_empty():
				_latest_turn_request_id = conflicting_request_id
				record["pending_request_id"] = conflicting_request_id
				record["pending_request_is_external"] = true
				record["external_request_retryable"] = false
				_save_store()
				_set_status("En anden tur afsluttes først. Afslutningen fortsætter bagefter …", "working")
				await _poll_turn_request(record, conflicting_request_id, false)
				return
			if str(response.get("error", "")).contains("Expected turn does not match session"):
				var refreshed := await _refresh_authoritative_state(record)
				if refreshed and _session_completed:
					record["pending_completion"] = {}
					_save_store()
					_operation_in_progress = false
					_render_transcript()
					_update_controls()
					await _request_reflection()
					return
				if refreshed:
					pending["expected_turn"] = _current_turn_number
					pending["client_turn_id"] = _make_uuid()
					record["pending_completion"] = pending
					_save_store()
			_set_status(
				"Afslutningen blev ikke bekræftet: %s. Prøv afslutningen igen; den gemte anmodning genbruges sikkert."
				% response.get("error", "Ukendt fejl"),
				"error"
			)
		_operation_in_progress = false
		_update_controls()
		return

	var refreshed := await _refresh_authoritative_state(record)
	if not refreshed:
		_set_status("Afslutningen blev gemt, men kunne ikke genindlæses. Genoptag sessionen for at kontrollere.", "error")
		_operation_in_progress = false
		_update_controls()
		return
	if not _session_completed:
		_set_status("Backend bekræftede ikke, at forløbet er afsluttet. Genoptag sessionen for at kontrollere.", "error")
		_operation_in_progress = false
		_update_controls()
		return
	record["pending_completion"] = {}
	_save_store()
	_operation_in_progress = false
	_render_transcript()
	_set_status("Forhandlingen er afsluttet. Refleksionen hentes nu …", "ok")
	await _request_reflection()


func _request_reflection() -> void:
	if _operation_in_progress or not _backend_ready or not _session_completed:
		return
	var record := _current_record()
	if record.is_empty():
		return
	var saved_reflection: Variant = record.get("reflection", {})
	if _is_current_reflection(saved_reflection):
		_reflection_retry_pending = false
		_reflection_failed_permanently = false
		_reflection_result = saved_reflection
		_render_results()
		_set_status("Den afsluttende refleksion er klar.", "ok")
		return
	if saved_reflection is Dictionary and str(saved_reflection.get("status", "")) == "ready":
		record["reflection"] = {}
		_reflection_result = {}
		_save_store()

	_reflection_loading = true
	_reflection_error = ""
	_operation_in_progress = true
	_update_controls()
	_render_results()
	_set_status("Henter den afsluttende refleksion …", "working")
	var session_id := str(record.get("session_id", ""))
	var response: Dictionary = await _api.call(
		"post_json",
		"/api/v1/sessions/%s/reflection" % session_id,
		null,
		str(record.get("capability", "")),
		{},
		REFLECTION_REQUEST_TIMEOUT_SECONDS
	)
	if not response.get("ok", false):
		var status_code := int(response.get("status", 0))
		_reflection_retry_pending = (
			status_code == 0 or status_code == 408 or status_code == 429 or status_code >= 500
		)
		_reflection_failed_permanently = not _reflection_retry_pending
		_reflection_error = str(response.get("error", "Ukendt fejl"))
		_reflection_loading = false
		var retry_message := " Du kan prøve igen." if _reflection_retry_pending else ""
		_set_status(
			"Den afsluttende refleksion kunne ikke hentes: %s.%s"
			% [response.get("error", "Ukendt fejl"), retry_message],
			"error"
		)
		_operation_in_progress = false
		_render_results()
		_update_controls()
		return

	var reflection_data: Variant = response.get("data", {})
	var reflection_summary := (
		_reflection_text(reflection_data.get("summary"))
		if reflection_data is Dictionary
		else ""
	)
	if not _is_current_reflection(reflection_data) or reflection_summary.is_empty():
		_reflection_retry_pending = true
		_reflection_failed_permanently = false
		_reflection_loading = false
		_reflection_error = "Backend returnerede ikke en komplet refleksion."
		_set_status(
			"Backend returnerede ikke en komplet refleksion. Du kan prøve igen.",
			"error"
		)
		_operation_in_progress = false
		_render_results()
		_update_controls()
		return

	record["reflection"] = reflection_data
	_reflection_result = reflection_data
	_reflection_retry_pending = false
	_reflection_failed_permanently = false
	_reflection_loading = false
	_reflection_error = ""
	_save_store()
	_operation_in_progress = false
	_render_results()
	_set_status("Den afsluttende refleksion er klar.", "ok")
	_update_controls()
	if is_inside_tree():
		call_deferred("_scroll_results_to_end")


func _is_current_reflection(value: Variant) -> bool:
	return (
		value is Dictionary
		and int(value.get("schema_version", 0)) == 2
		and str(value.get("status", "")) == "ready"
		and not _reflection_text(value.get("summary")).is_empty()
	)


func _reflection_text(value: Variant) -> String:
	if not value is String:
		return ""
	var normalized_text := str(value).strip_edges()
	if normalized_text.to_lower() in ["<null>", "null", "none", "undefined"]:
		return ""
	return normalized_text


func _refresh_authoritative_state(record: Dictionary) -> bool:
	var session_id := str(record.get("session_id", ""))
	var capability := str(record.get("capability", ""))
	var session_response: Dictionary = await _api.call(
		"get_json",
		"/api/v1/sessions/" + session_id,
		capability
	)
	if not session_response.get("ok", false):
		_set_status("Sessionens status kunne ikke genindlæses.", "error")
		return false
	_session_snapshot = session_response.get("data", {})
	_current_turn_number = int(_session_snapshot.get("turn_number", 0))
	_session_completed = _session_snapshot.get("state", {}).get("completion_status") == "complete"

	var initialization: Dictionary = await _api.call(
		"get_json",
		"/api/v1/sessions/%s/initialization" % session_id,
		capability
	)
	if initialization.get("ok", false):
		var init_data: Dictionary = initialization.get("data", {})
		_opening = init_data.get("opening", {}) if init_data.get("opening") is Dictionary else {}

	var turns_response: Dictionary = await _api.call(
		"get_json",
		"/api/v1/sessions/%s/turns" % session_id,
		capability
	)
	if not turns_response.get("ok", false):
		_set_status("Samtalehistorikken kunne ikke genindlæses.", "error")
		return false
	_turns = turns_response.get("data", {}).get("turns", [])
	_update_briefing_labels()
	_update_issue_board()
	_update_session_label()
	_render_transcript()

	# A newer turn alone cannot prove that the local submission was accepted.
	# Only the matching completed request may clear its pending draft.
	return true


func _actor_display_name(actor_id: String) -> String:
	var names := {"britain": "Storbritannien", "france": "Frankrig", "china": "Kina"}
	if names.has(actor_id):
		return names[actor_id]
	for actor in _scenario.get("actors", []):
		if actor is Dictionary and str(actor.get("id", "")) == actor_id:
			return str(actor.get("name", actor_id.replace("_", " ").capitalize()))
	for role in _scenario.get("roles", []):
		if role is Dictionary and str(role.get("actor_id", "")) == actor_id:
			return str(role.get("title", actor_id))
	return actor_id.replace("_", " ").capitalize()


func _render_transcript() -> void:
	if _transcript_column == null:
		return
	for child in _transcript_column.get_children():
		_transcript_column.remove_child(child)
		child.queue_free()

	if _opening.is_empty():
		if _current_record().is_empty():
			_add_message("Før du starter", "Start en forhandling for at læse oplægget og tale med delegationerne.", "system")
		else:
			_add_message("Åbningen mangler", "Genoptag forhandlingen for at hente den seneste status.", "system")
	else:
		var overview := _learning_briefing_body("briefing_overview")
		if not overview.is_empty():
			_add_message("BAGGRUND · Paris 1919", _briefing_text(overview), "system")
			var overview_links := VBoxContainer.new()
			if _add_briefing_links(overview_links, overview):
				_add_collapsible_notes("Læs baggrundskilden", overview_links)
			else:
				overview_links.free()
		var opening_title := _reflection_text(_opening.get("title"))
		if opening_title.is_empty():
			opening_title = "Åbning"
		var opening_text := _reflection_text(_opening.get("scene"))
		var tension := _reflection_text(_opening.get("immediate_tension"))
		_add_message("ÅBNING · " + opening_title, opening_text, "system")
		if not tension.is_empty():
			_add_message("SITUATION", tension, "system")
		var disclaimer := _reflection_text(
			_scenario.get("historical_context", {}).get("counterfactual_disclaimer")
		)
		if not disclaimer.is_empty():
			var source_note := VBoxContainer.new()
			_add_message("Kildegrundlag", disclaimer, "system", source_note)
			_add_collapsible_notes("Kildegrundlag", source_note)

	if _turns.is_empty() and not _opening.is_empty():
		_add_message(
			"KLAR TIL FORHANDLING",
			_reflection_text(_opening.get("player_prompt")) if not _reflection_text(_opening.get("player_prompt")).is_empty() else "Skriv dit første indlæg, når du er klar.",
			"system"
		)

	for turn in _turns:
		if not (turn is Dictionary):
			continue
		var player_text := _reflection_text(turn.get("player_text"))
		var reply := _reflection_text(turn.get("reply"))
		if not player_text.is_empty():
			_add_message("DIG", player_text, "player")
		var details := VBoxContainer.new()
		details.add_theme_constant_override("separation", 6)
		var dialogue: Variant = turn.get("dialogue", [])
		if not reply.is_empty():
			if dialogue is Array and not dialogue.is_empty():
				_add_message("Fortæller", reply, "system", details)
			else:
				_add_message("FORTÆLLER · SIMULERET", reply, "response")
		if dialogue is Array:
			for line in dialogue:
				if not (line is Dictionary):
					continue
				var actor_id := str(line.get("actor_id", "")).strip_edges()
				var dialogue_text := _reflection_text(line.get("text"))
				if not actor_id.is_empty() and not dialogue_text.is_empty():
					_add_message(
						_actor_display_name(actor_id),
						dialogue_text,
						"response"
					)
		var outcome := _reflection_text(turn.get("outcome_summary"))
		if not outcome.is_empty():
			_add_message("Udvikling", outcome, "system", details)

		var assessment: Variant = turn.get("negotiation_assessment", {})
		if assessment is Dictionary:
			var consequence := _reflection_text(assessment.get("consequence"))
			var disagreement := _reflection_text(assessment.get("remaining_disagreement"))
			var status_text := "Konsekvens: %s" % consequence if not consequence.is_empty() else ""
			if not disagreement.is_empty():
				if not status_text.is_empty():
					status_text += "\n\n"
				status_text += "Uenighed tilbage: " + disagreement
			if not status_text.is_empty():
				_add_message("Forhandlingsstatus", status_text, "system", details)

		var issue_updates: Variant = turn.get("issue_updates", [])
		if issue_updates is Array:
			for update_value in issue_updates:
				if not update_value is Dictionary:
					continue
				var update: Dictionary = update_value
				var issue_title := str(update.get("issue_id", "Forhandlingspunkt"))
				for issue_definition in _scenario.get("negotiation_issues", []):
					if issue_definition is Dictionary and str(issue_definition.get("id", "")) == str(update.get("issue_id", "")):
						issue_title = str(issue_definition.get("title", issue_title))
				var update_status := str(update.get("status", "proposed"))
				var status_label := "Foreslået"
				if update_status == "open":
					status_label = "Åben"
				elif update_status == "contested":
					status_label = "Omstridt"
				elif update_status == "agreed":
					status_label = "Foreløbig enighed (ikke bindende)"
				var update_lines := PackedStringArray()
				var update_prefix := (
					"Drøftelse (intet nyt vilkår): "
					if str(update.get("action_type", "proposal")) == "discussion"
					else "Rådgiverens forslag (ikke bindende): "
				)
				update_lines.append(update_prefix + _reflection_text(update.get("recommendation")))
				var responses: Variant = update.get("responses", [])
				if responses is Array:
					for response_value in responses:
						if not response_value is Dictionary:
							continue
						var response: Dictionary = response_value
						var response_actor := str(response.get("actor_id", ""))
						var response_name := "Frankrig" if response_actor == "france" else "Kina" if response_actor == "china" else _actor_display_name(response_actor)
						var response_stance := str(response.get("stance", ""))
						match response_stance:
							"accept":
								response_stance = "accepterer foreløbigt"
							"counter":
								response_stance = "fremsætter modforslag"
							"reject":
								response_stance = "afviser"
							"defer":
								response_stance = "afventer"
						var response_text := "%s · %s" % [response_stance, _reflection_text(response.get("position"))]
						if not _reflection_text(response.get("counteroffer")).is_empty():
							response_text += " · Modforslag: " + _reflection_text(response.get("counteroffer"))
						update_lines.append(response_name + ": " + response_text)
				update_lines.append("Status: " + status_label)
				_add_message(issue_title, "\n".join(update_lines), "system", details)
		if details.get_child_count() > 0:
			_add_collapsible_notes("Noter til tur %02d" % int(turn.get("turn_number", 0)), details)
		else:
			details.free()

	if _session_completed:
		_next_prompt_label.text = "Forhandlingen er afsluttet. Se resultatet og refleksionen nedenfor."
	elif not _turns.is_empty():
		var latest: Dictionary = _turns[_turns.size() - 1]
		var next_prompt: Variant = latest.get("next_player_prompt")
		_next_prompt_label.text = (
			_clip_board_text(str(next_prompt).strip_edges(), 170)
			if next_prompt is String and not str(next_prompt).strip_edges().is_empty()
			else "Du kan fortsætte forhandlingen med et nyt indlæg."
		)
	elif not _opening.is_empty():
		var prompt := _reflection_text(_opening.get("player_prompt"))
		if prompt.is_empty():
			prompt = _reflection_text(_opening.get("player_goal"))
		_next_prompt_label.text = _clip_board_text(prompt, 220) if not prompt.is_empty() else "Skriv et indlæg for at fortsætte."
	else:
		_next_prompt_label.text = "Åbningen vises her, når backendens initialiseringsjob er færdigt."

	_update_session_label()
	if _composer_row != null:
		_composer_row.visible = not _session_completed
	if _transcript_scroll != null:
		_transcript_scroll.visible = not _session_completed
	if _next_prompt_label != null:
		_next_prompt_label.visible = not _session_completed
	_refresh_stage()
	_update_camera()
	_render_results()
	_update_controls()
	_apply_layout()
	if is_inside_tree():
		call_deferred("_scroll_transcript_to_end")


## Present newly received lines in order. The camera remains at the player's seat.
func _start_dialogue_playback(lines: Variant) -> void:
	_stop_dialogue_playback()
	if not lines is Array:
		return
	for line in lines:
		if not line is Dictionary:
			continue
		var actor_id := str(line.get("actor_id", "")).strip_edges()
		var text := _reflection_text(line.get("text"))
		if actor_id != str(_player_role.get("actor_id", "britain")) and _delegate_players.has(actor_id) and not text.is_empty():
			_dialogue_playback_lines.append({"actor_id": actor_id, "text": text})
	if _dialogue_playback_lines.is_empty():
		return
	_dialogue_playback_active = true
	_dialogue_playback_index = -1
	_advance_dialogue_playback()


func _advance_dialogue_playback() -> void:
	if not _dialogue_playback_active:
		return
	_dialogue_playback_index += 1
	if _dialogue_playback_index >= _dialogue_playback_lines.size():
		_stop_dialogue_playback()
		return
	_dialogue_playback_ticket += 1
	var line: Dictionary = _dialogue_playback_lines[_dialogue_playback_index]
	var actor_id := str(line["actor_id"])
	var text := str(line["text"])
	_track_dialogue_speaker(actor_id)
	_update_camera()
	_set_actor_talking(true)
	if _stage != null and _stage.has_method("set_dialogue_focus"):
		_stage.call("set_dialogue_focus", actor_id, text)
		_refresh_stage()
	_apply_layout()
	if is_inside_tree():
		# Leave enough time to read each line, with a manual advance available.
		var duration := clampf(float(text.split(" ", false).size()) / 3.0 + 1.5, 5.0, 20.0)
		_schedule_dialogue_timer(_dialogue_playback_ticket, duration)


func _schedule_dialogue_timer(ticket: int, duration: float) -> void:
	await get_tree().create_timer(duration).timeout
	_on_dialogue_timer(ticket)


func _on_dialogue_timer(ticket: int) -> void:
	if _dialogue_playback_active and ticket == _dialogue_playback_ticket:
		_advance_dialogue_playback()


func _stop_dialogue_playback() -> void:
	if not _dialogue_playback_active:
		return
	_dialogue_playback_active = false
	_dialogue_playback_ticket += 1
	_dialogue_playback_lines.clear()
	_dialogue_playback_index = -1
	_set_actor_talking(false)
	_speaker_view = false
	_update_camera()
	if _stage != null and _stage.has_method("set_dialogue_focus"):
		_stage.call("set_dialogue_focus", "", "")
		_refresh_stage()
	_apply_layout()


func _track_dialogue_speaker(actor_id: String) -> void:
	if actor_id == str(_player_role.get("actor_id", "britain")):
		# The player speaks from their own seat, so restore the eye-level overview.
		_active_delegate_id = actor_id
		_speaker_view = false
	elif _delegate_players.has(actor_id):
		_active_delegate_id = actor_id
		_speaker_view = true


func _add_collapsible_notes(title: String, content: VBoxContainer) -> void:
	var toggle := _make_button(title, false)
	toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	toggle.toggle_mode = true
	content.visible = false
	toggle.toggled.connect(func(open: bool) -> void: content.visible = open)
	_transcript_column.add_child(toggle)
	_transcript_column.add_child(content)


func _add_message(
	speaker: String, message: String, tone: String, target: VBoxContainer = null
) -> void:
	if message.strip_edges().is_empty():
		return
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 3)
	block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var speaker_color := COLOR_GOLD if tone == "player" else COLOR_MUTED
	if tone == "response":
		speaker_color = COLOR_GREEN
	block.add_child(_make_label(speaker, 12, speaker_color, true))
	block.add_child(_make_label(message, 16, COLOR_TEXT))
	var destination := target if target != null else _transcript_column
	destination.add_child(block)
	destination.add_child(_make_separator())

func _render_results() -> void:
	if _results_panel == null or _results_content == null:
		return
	_results_panel.visible = _session_completed
	for child in _results_content.get_children():
		_results_content.remove_child(child)
		child.queue_free()
	if not _session_completed:
		return

	var record := _current_record()
	var cached_reflection: Variant = record.get("reflection", {})
	var reflection := _reflection_result
	if _is_current_reflection(cached_reflection):
		reflection = cached_reflection
		_reflection_result = cached_reflection
	var is_ready := _is_current_reflection(reflection)
	if _reflection_loading:
		_results_status_label.text = "AFSLUTTET · HENTER REFLEKSION …"
	elif not _reflection_error.is_empty():
		_results_status_label.text = (
			"AFSLUTTET · REFLEKSIONEN KUNNE IKKE HENTES · PRØV IGEN"
			if _reflection_retry_pending
			else "AFSLUTTET · REFLEKSIONEN KUNNE IKKE HENTES"
		)
	elif is_ready:
		_results_status_label.text = "Resultat"
	else:
		_results_status_label.text = "AFSLUTTET · KVALITATIV REFLEKSION"

	var state: Dictionary = _session_snapshot.get("state", {})
	var completion_reason := str(state.get("completion_reason", ""))
	var completion_line := "Forhandlingen er afsluttet."
	if completion_reason == "player_end":
		completion_line = "Du valgte at afslutte forløbet."
	elif completion_reason == "objectives_complete":
		completion_line = "Scenariets afslutningsmål blev nået."
	elif completion_reason == "turn_limit":
		completion_line = "Scenariets turgrænse blev nået."
	var turn_count := int(_session_snapshot.get("turn_number", _current_turn_number))
	_add_result_section(
		"FORLØBETS AFSLUTNING",
		"%s Registrerede ture: %d." % [completion_line, turn_count]
	)
	if not _reflection_error.is_empty():
		var error_text := _reflection_error
		if _reflection_retry_pending:
			error_text += "\nForsøget fejlede midlertidigt. Brug knappen nedenfor for at prøve igen."
		_add_result_section("REFLEKSION", error_text)
		return
	if not is_ready:
		_add_result_section("REFLEKSION", "Refleksionen vises her, når backend har færdiggjort den.")
		return

	var reflection_summary := _reflection_text(reflection.get("summary"))
	if not reflection_summary.is_empty():
		_add_result_section("REFLEKSION", reflection_summary)
	elif is_ready:
		_add_result_section(
			"REFLEKSION",
			"Resuméet mangler i refleksionssvaret. Du kan hente refleksionen igen."
		)

	var choices: Variant = reflection.get("player_choices", [])
	if choices is Array and not choices.is_empty():
		var choice_lines := PackedStringArray()
		for choice in choices:
			if not (choice is Dictionary):
				continue
			var action := _reflection_text(choice.get("action"))
			var choice_summary := _reflection_text(choice.get("summary"))
			var choice_line := "Tur %d" % int(choice.get("turn_number", 0))
			if not action.is_empty():
				choice_line += " · " + action
			if not choice_summary.is_empty() and not action.to_lower().contains(choice_summary.to_lower()):
				choice_line += "\n" + choice_summary
			choice_lines.append(choice_line)
		if not choice_lines.is_empty():
			_add_result_section("DINE VALG", "\n\n".join(choice_lines))

	var consequences: Variant = reflection.get("simulated_consequences", [])
	if consequences is Array and not consequences.is_empty():
		var consequence_lines := PackedStringArray()
		var issue_turns: Dictionary = {}
		for consequence in consequences:
			if consequence is Dictionary and consequence.get("event_type") == "negotiation_issue_updated":
				issue_turns[int(consequence.get("turn_number", 0))] = true
		for consequence in consequences:
			if not (consequence is Dictionary):
				continue
			if consequence.get("event_type") == "negotiation_turn_assessed" and issue_turns.has(int(consequence.get("turn_number", 0))):
				continue
			var details: Variant = consequence.get("details", {})
			if not (details is Dictionary):
				continue
			var detail := ""
			for detail_key in ["consequence", "remaining_disagreement", "summary", "resolution", "reason"]:
				detail = _reflection_text(details.get(detail_key))
				if not detail.is_empty():
					break
			if not detail.is_empty():
				var line := "Tur %d · %s" % [int(consequence.get("turn_number", 0)), detail]
				if not consequence_lines.has(line):
					consequence_lines.append(line)
		if not consequence_lines.is_empty():
			_add_result_section("SIMULEREDE FØLGER", "\n".join(consequence_lines))

	var objectives: Variant = reflection.get("objectives", [])
	if objectives is Array:
		var objective_lines := PackedStringArray()
		for objective in objectives:
			if not (objective is Dictionary):
				continue
			var objective_name := _reflection_text(objective.get("title"))
			if objective_name.is_empty():
				objective_name = _reflection_text(objective.get("description"))
			if objective_name.is_empty():
				objective_name = _reflection_text(objective.get("id")).replace("_", " ").capitalize()
			if objective_name.is_empty():
				objective_name = "Læringsmål"
			var feedback := _reflection_text(objective.get("reflection"))
			if not feedback.is_empty():
				objective_lines.append("%s\n%s" % [objective_name, feedback])
		if not objective_lines.is_empty():
			_add_result_section("LÆRINGSMÅL", "\n\n".join(objective_lines))

	var evidence_ids: Variant = reflection.get("historical_evidence_ids", [])
	var comparison := _reflection_text(reflection.get("historical_comparison"))
	if evidence_ids is Array and not evidence_ids.is_empty() and not comparison.is_empty():
		_add_result_section("HISTORISK SAMMENLIGNING", comparison)
		var source_titles := PackedStringArray()
		var sources: Variant = reflection.get("sources", [])
		if sources is Array:
			for source in sources:
				if source is Dictionary:
					var source_title := _reflection_text(source.get("source_title"))
					if not source_title.is_empty():
						source_titles.append(source_title)
		if not source_titles.is_empty():
			_add_result_section("KILDER", "\n".join(source_titles))
	else:
		var abstention := _reflection_text(reflection.get("historical_abstention"))
		if abstention.is_empty():
			match str(reflection.get("evidence_status", "")):
				"evidence_unavailable":
					abstention = "Der var ikke godkendt historisk belæg til en sammenligning."
				"retrieval_failure":
					abstention = "Kildesøgningen fejlede; den historiske sammenligning er uafklaret."
				_:
					abstention = "Ingen kildebaseret historisk sammenligning blev returneret."
		_add_result_section("KILDESTATUS", abstention)

	var uncertainty_notes: Variant = reflection.get("uncertainty_notes", [])
	if uncertainty_notes is Array and not uncertainty_notes.is_empty():
		var notes := PackedStringArray()
		for note in uncertainty_notes:
			var note_text := _reflection_text(note)
			if not note_text.is_empty():
				notes.append("• " + note_text)
		if not notes.is_empty():
			_add_result_section("USIKKERHED OG BEGRÆNSNINGER", "\n".join(notes))
	_add_result_section(
		"OM REFLEKSIONEN",
		"Dette er en kvalitativ refleksion over den simulerede forhandling. Den giver ingen karakter eller vurdering af mestring."
	)


func _add_result_section(heading: String, body: String) -> void:
	if body.strip_edges().is_empty():
		return
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	var title := heading.substr(0, 1).to_upper() + heading.substr(1).to_lower()
	column.add_child(_make_label(title, 11, COLOR_GOLD, true))
	var label := _make_label(body, 13, COLOR_TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)
	_results_content.add_child(column)


func _scroll_results_to_end() -> void:
	await get_tree().process_frame
	if _results_scroll != null:
		_results_scroll.scroll_vertical = 0


func _scroll_transcript_to_end() -> void:
	await get_tree().process_frame
	if _transcript_column == null:
		return
	var scroll := _transcript_column.get_parent() as ScrollContainer
	if scroll != null:
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)


func _update_briefing_labels() -> void:
	if _opening.is_empty():
		_briefing_tension_label.text = "Dit mål vises, når forhandlingen starter."
		_briefing_goal_label.text = ""
		_simulation_badge.text = "FIKTIV FORHANDLING"
		return
	var tension := str(_opening.get("immediate_tension", ""))
	var goal := str(_opening.get("player_goal", "")).strip_edges()
	goal = goal.trim_prefix("Dit mål:").strip_edges()
	_briefing_tension_label.text = tension if not tension.is_empty() else "Åbningen er klar."
	_briefing_goal_label.text = goal
	_simulation_badge.text = "FIKTIV DIALOG"


func _update_issue_board() -> void:
	if _issue_board_container == null:
		return
	for child in _issue_board_container.get_children():
		_issue_board_container.remove_child(child)
		child.queue_free()
	var session_state: Variant = _session_snapshot.get("state", {})
	var issues: Variant = session_state.get("negotiation_issues", []) if session_state is Dictionary else []
	if not issues is Array or issues.is_empty():
		issues = _scenario.get("negotiation_issues", [])
	if not issues is Array or issues.is_empty():
		_issue_board_container.add_child(_make_label("Punkterne vises, når scenariet er indlæst.", 14, COLOR_MUTED))
		_update_starter_issues()
		return
	for issue_value in issues:
		if not issue_value is Dictionary:
			continue
		var issue: Dictionary = _resolved_issue(issue_value)
		var issue_id := _reflection_text(issue.get("id"))
		var title := _reflection_text(issue.get("title"))
		if title.is_empty():
			title = issue_id if not issue_id.is_empty() else "Forhandlingspunkt"
		var status := _reflection_text(issue.get("status"))
		var status_text := "Åben"
		var status_color := COLOR_MUTED
		match status:
			"proposed":
				status_text = "Foreslået"
				status_color = COLOR_AMBER
			"contested":
				status_text = "Omstridt"
				status_color = COLOR_RED
			"agreed":
				status_text = "Foreløbig enighed"
				status_color = COLOR_GREEN
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 4)
		_issue_board_container.add_child(section)
		section.add_child(_make_label(title, 16, COLOR_TEXT, true))
		section.add_child(_make_label(status_text, 12, status_color))
		var details := VBoxContainer.new()
		details.add_theme_constant_override("separation", 4)
		details.visible = bool(_expanded_issues.get(issue_id, false))
		var toggle := _make_button("Skjul detaljer" if details.visible else "Vis detaljer", false)
		toggle.toggle_mode = true
		toggle.button_pressed = details.visible
		toggle.toggled.connect(func(enabled: bool) -> void:
			_expanded_issues[issue_id] = enabled
			details.visible = enabled
			toggle.text = "Skjul detaljer" if enabled else "Vis detaljer"
		)
		section.add_child(toggle)
		section.add_child(details)
		var briefing := _learning_briefing_body("briefing_" + issue_id)
		if not briefing.is_empty():
			details.add_child(_make_label("HISTORISK BAGGRUND", 12, COLOR_GOLD, true))
			details.add_child(_make_label(_briefing_text(briefing), 14, COLOR_TEXT))
			_add_briefing_links(details, briefing)
		var recommendation := _reflection_text(issue.get("current_recommendation"))
		if not recommendation.is_empty():
			var prefix := "Drøftelse" if _reflection_text(issue.get("last_action_type")) == "discussion" else "Rådgiverens forslag"
			details.add_child(_make_label(prefix + "\n" + recommendation, 14, COLOR_TEXT))
		elif briefing.is_empty():
			var description := _reflection_text(issue.get("description"))
			if not description.is_empty():
				details.add_child(_make_label(description, 14, COLOR_TEXT))
		var responses: Variant = issue.get("responses", [])
		if responses is Array:
			for response in responses:
				if not response is Dictionary:
					continue
				var actor_id := _reflection_text(response.get("actor_id"))
				var actor_name := "Frankrig" if actor_id == "france" else "Kina" if actor_id == "china" else _actor_display_name(actor_id)
				var stance := _reflection_text(response.get("stance"))
				var stance_label := "Afventer"
				match stance:
					"accept":
						stance_label = "Accepterer foreløbigt"
					"counter":
						stance_label = "Modforslag"
					"reject":
						stance_label = "Afviser"
				var detail := _reflection_text(response.get("position"))
				var counteroffer := _reflection_text(response.get("counteroffer"))
				if not counteroffer.is_empty():
					detail += "\n" + counteroffer
				details.add_child(_make_label(actor_name + " · " + stance_label + "\n" + detail, 14, COLOR_MUTED))
		for key in ["last_consequence", "remaining_disagreement"]:
			var detail := _reflection_text(issue.get(key))
			if not detail.is_empty():
				var prefix := "Følge" if key == "last_consequence" else "Uenighed"
				details.add_child(_make_label(prefix + "\n" + detail, 14, COLOR_MUTED))
		_issue_board_container.add_child(_make_separator())
	_update_starter_issues()

func _clip_board_text(value: String, limit: int) -> String:
	var text_value := value.strip_edges()
	if text_value.length() <= limit:
		return text_value
	return text_value.substr(0, limit - 1).strip_edges() + "…"


func _update_session_label() -> void:
	var record := _current_record()
	if _turn_status_label != null:
		if _session_completed:
			_turn_status_label.text = "Afsluttet"
		elif _operation_in_progress:
			_turn_status_label.text = "Afventer svar"
		elif bool(record.get("pending_needs_review", false)):
			_turn_status_label.text = "Kladde til gennemgang"
		elif not _backend_ready:
			_turn_status_label.text = "Ingen forbindelse"
		elif not _narrator_ready:
			_turn_status_label.text = "Fortæller ikke klar"
		elif not _opening.is_empty():
			_turn_status_label.text = "Tur %d · din tur" % maxi(1, _current_turn_number + 1)
		else:
			_turn_status_label.text = "Klar til start"
	if _session_id_label == null:
		return
	if record.is_empty():
		_session_id_label.text = "Ingen forhandling endnu"
	elif str(record.get("session_id", "")).is_empty():
		_session_id_label.text = "Opretter forhandling …"
	else:
		_session_id_label.text = "Registrerede ture · %d" % _current_turn_number


func _update_controls() -> void:
	_refresh_main_menu()
	if _connect_button == null:
		return
	_connect_button.disabled = _operation_in_progress
	if _endpoint_input != null:
		_endpoint_input.editable = not _operation_in_progress
	var record := _current_record()
	var has_record := not record.is_empty()
	var has_session := has_record and not str(record.get("session_id", "")).is_empty()
	var pending: Variant = record.get("pending_turn", {})
	var has_pending: bool = pending is Dictionary and not pending.is_empty()
	var needs_review := bool(record.get("pending_needs_review", false))
	var has_request := not str(record.get("pending_request_id", "")).is_empty()
	var external_pending := bool(record.get("pending_request_is_external", false))
	_refresh_saved_picker()
	_resume_button.visible = has_record
	_resume_button.disabled = _operation_in_progress or not _backend_ready
	_saved_picker.visible = has_record
	_saved_picker.disabled = _operation_in_progress or not _backend_ready
	_new_session_button.disabled = (
		_operation_in_progress or not _backend_ready or not _scenario_available
		or not _narrator_ready or (has_record and not has_session)
	)
	_new_session_button.text = "Ny forhandling" if has_session else "Start forhandling"
	_retry_opening_button.disabled = _operation_in_progress or not _backend_ready
	_retry_turn_button.disabled = _operation_in_progress or not _backend_ready
	var pending_completion: Variant = record.get("pending_completion", {})
	var completion_pending: bool = pending_completion is Dictionary and not pending_completion.is_empty()
	if _complete_button != null:
		_complete_button.text = "Prøv igen" if completion_pending else "Afslut"
		_complete_button.disabled = (
			_operation_in_progress or not _backend_ready or not has_session
			or _opening.is_empty() or _session_completed or has_pending or external_pending
		)
	if _composer_row != null:
		_composer_row.visible = not _session_completed and not _opening.is_empty()
	if _retry_reflection_button != null:
		_retry_reflection_button.visible = (
			_session_completed and _reflection_retry_pending and not _reflection_failed_permanently
		)
		_retry_reflection_button.disabled = _operation_in_progress or not _backend_ready
	if _send_button != null:
		_send_button.text = "Send igen" if has_pending and not has_request else "Send forslag"
		_send_button.disabled = (
			_operation_in_progress or not _backend_ready or not has_session or _opening.is_empty()
			or _session_completed or external_pending or has_request or needs_review
		)
	if _composer != null:
		_composer.editable = (
			_backend_ready and has_session and not _opening.is_empty() and not _session_completed
			and not _operation_in_progress and not external_pending and not has_pending
		)
	if _session_action_button != null:
		_session_action_button.visible = _session_completed or _opening.is_empty() or has_request
		_session_action_button.text = (
			"Ny forhandling" if _session_completed else
			"Genoptag forhandling" if has_record else "Start forhandling"
		)
		_session_action_button.disabled = (
			_operation_in_progress or not _backend_ready
			or (not has_record or _session_completed) and (not _scenario_available or not _narrator_ready)
		)
	if _review_button != null:
		_review_button.visible = needs_review and not _session_completed
		_review_button.disabled = _operation_in_progress
	_update_session_label()
	if _starter_toggle != null:
		_starter_toggle.visible = not _session_completed and not _opening.is_empty()
		_starter_toggle.disabled = _composer == null or not _composer.editable
		if _starter_toggle.disabled:
			_starter_toggle.button_pressed = false


func _set_busy(value: bool) -> void:
	_operation_in_progress = value
	_update_controls()


func _toggle_connection_details() -> void:
	if _connection_details == null:
		return
	_connection_details.visible = not _connection_details.visible
	_connection_toggle_button.text = (
		"Skjul forbindelse" if _connection_details.visible else "Forbindelse"
	)


func _set_status(message: String, state: String) -> void:
	_last_notice = message
	_last_notice_state = state
	_refresh_main_menu()
	if _notice_label != null:
		_notice_label.text = message
		_notice_label.visible = state in ["error", "working"]
		_notice_label.add_theme_color_override("font_color", COLOR_RED if state == "error" else COLOR_AMBER)
	if _header_status == null:
		return
	var color := COLOR_MUTED
	var short_status := "Venter"
	match state:
		"ok":
			color = COLOR_GREEN
			short_status = "Forbundet"
			_connect_button.text = "Tjek forbindelsen"
		"working":
			color = COLOR_AMBER
			short_status = "Arbejder …"
			_connect_button.text = "Forbind igen"
		"error":
			color = COLOR_RED
			short_status = "Noget gik galt"
			_connect_button.text = "Forbind igen"
	_header_status.text = short_status
	_header_status.tooltip_text = message
	_header_status.add_theme_color_override("font_color", color)
	if _sidebar_status != null:
		_sidebar_status.text = message
		_sidebar_status.add_theme_color_override("font_color", color)
	if _connection_toggle_button != null:
		_connection_toggle_button.tooltip_text = message
		_connection_toggle_button.add_theme_color_override("font_color", color)


func _set_actor_talking(talking: bool) -> void:
	for actor_id in _delegate_players:
		var player: AnimationPlayer = _delegate_players[actor_id]
		var clip := "SeatedTalking" if talking and actor_id == _active_delegate_id else "SeatedIdle"
		if player != null and player.has_animation(clip):
			player.play(clip, 0.25)


func _mark_pending_review(record: Dictionary) -> void:
	record["pending_needs_review"] = true
	record["pending_request_id"] = ""
	record["pending_request_is_external"] = false
	record["external_request_retryable"] = false
	var pending: Variant = record.get("pending_turn", {})
	if pending is Dictionary:
		_composer.text = str(pending.get("text", ""))
	_save_store()
	_set_status("Sessionen er ændret. Kontrollér historikken og gennemgå det gemte indlæg, før du sender igen.", "error")


func _review_pending_turn() -> void:
	var record := _current_record()
	if record.is_empty() or not bool(record.get("pending_needs_review", false)):
		return
	_confirm_action(
		"Gennemgå gemt indlæg",
		"Indlægget kan allerede være med i historikken. Kontrollér samtalen først. Bevar derefter teksten som en redigerbar kladde.",
		"Bevar som kladde",
		_release_pending_draft
	)


func _release_pending_draft() -> void:
	var record := _current_record()
	var pending: Variant = record.get("pending_turn", {})
	if pending is Dictionary:
		_composer.text = str(pending.get("text", ""))
	record["pending_turn"] = {}
	record["pending_needs_review"] = false
	record["draft"] = _composer.text
	_save_store()
	_set_status("Kladde bevaret. Kontrollér den, før du sender.", "ok")
	_update_controls()
	_composer.grab_focus()


func _clear_pending_turn(record: Dictionary, clear_composer: bool) -> void:
	record["pending_turn"] = {}
	record["pending_needs_review"] = false
	record["pending_request_id"] = ""
	record["pending_request_is_external"] = false
	record["external_request_retryable"] = false
	_latest_turn_request_id = ""
	if clear_composer and _composer != null:
		_composer.text = ""
		record["draft"] = ""
	_save_store()


func _finish_external_request(record: Dictionary) -> void:
	record["pending_request_id"] = ""
	record["pending_request_is_external"] = false
	record["external_request_retryable"] = false
	_latest_turn_request_id = ""
	var pending: Variant = record.get("pending_turn", {})
	if pending is Dictionary and not pending.is_empty() and _current_turn_number != int(pending.get("expected_turn", -1)):
		_mark_pending_review(record)
	_save_store()


func _current_record() -> Dictionary:
	var current_id := str(_store.get("current_session_local_id", ""))
	var sessions: Array = _store.get("sessions", [])
	for record in sessions:
		if record is Dictionary and str(record.get("local_id", "")) == current_id:
			return record
	return {}


func _make_uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var value := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [
		value.substr(0, 8),
		value.substr(8, 4),
		value.substr(12, 4),
		value.substr(16, 4),
		value.substr(20, 12),
	]


func _make_capability() -> String:
	var value := Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(32))
	return value.replace("+", "-").replace("/", "_").replace("=", "")


func _api_get(path: String, capability: String = "") -> Dictionary:
	var result: Dictionary = await _api.call("get_json", path, capability)
	return result


func _is_valid_api_response(response: Dictionary) -> bool:
	return bool(response.get("ok", false))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_store()
