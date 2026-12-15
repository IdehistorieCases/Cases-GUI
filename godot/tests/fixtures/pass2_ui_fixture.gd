extends "res://scripts/game_client.gd"

## Offline visual fixture. No network calls or persistent session writes.
@export var include_room := true


func _ready() -> void:
	_scenario = {
		"title": "Fredskonferencen i Paris",
		"description": "De allierede forhandler om fredsvilkårene efter krigen.",
		"actors": [{"id": "britain"}, {"id": "france"}, {"id": "china"}],
		"negotiation_issues": [
			{"id": "french_security", "title": "Fransk sikkerhed", "description": "Hvordan kan Frankrig få sikkerhed mod et nyt angreb?"},
			{"id": "reparations", "title": "Erstatninger", "description": "Hvordan skal erstatningerne fastsættes og betales?"},
			{"id": "shandong", "title": "Shandong", "description": "Hvordan skal de tidligere tyske rettigheder i Shandong behandles?"}
		]
	}
	_opening = {
		"title": "Ved forhandlingsbordet",
		"scene": "De britiske, franske og kinesiske delegationer har taget plads ved bordet.",
		"immediate_tension": "Frankrig ønsker sikkerhed. Kina ønsker at blive hørt om Shandong.",
		"player_goal": "Rådgiv den britiske delegation om næste skridt."
	}
	_turns = [{
		"turn_number": 1,
		"player_text": "Kan vi drøfte en tidsbegrænset garanti for Frankrig?",
		"dialogue": [
			{"actor_id": "france", "text": "Vi må vide, hvem der vil komme os til hjælp, hvis grænsen igen trues."},
			{"actor_id": "china", "text": "Vi vil gerne høre, hvordan en sådan garanti kan forenes med de øvrige delegationers rettigheder."}
		],
		"next_player_prompt": "Spørg, hvilke vilkår Frankrig vil acceptere."
	}]
	_session_snapshot = {
		"turn_number": 1,
		"state": {
			"completion_status": "active",
			"negotiation_issues": [
				{"id": "french_security", "status": "contested", "current_recommendation": "En tidsbegrænset garanti.", "responses": [{"actor_id": "france", "stance": "counter", "position": "Garantien skal angive, hvem der hjælper.", "counteroffer": null}]},
				{"id": "reparations", "status": "open"},
				{"id": "shandong", "status": "open"}
			]
		}
	}
	_store = {
		"sessions": [{"local_id": "fixture-local", "session_id": "fixture-session", "pending_turn": {}, "draft": ""}],
		"current_session_local_id": "fixture-local",
		"base_url": ""
	}
	_backend_ready = true
	_scenario_available = true
	_narrator_ready = true
	_current_turn_number = 1
	if include_room:
		_room = ROOM_SCENE.instantiate() as Node3D
		add_child(_room)
		_populate_delegates(_room, _scenario)
	_build_interface()
	_update_briefing_labels()
	_update_issue_board()
	_render_transcript()
	_set_status("Forbundet. Scenariet er klar.", "ok")


func _save_store() -> void:
	pass
