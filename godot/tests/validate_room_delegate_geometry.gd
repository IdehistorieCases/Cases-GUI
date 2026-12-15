extends SceneTree
## Check the fitted surfaces and tabletop reach after glTF import.

const ASSETS := {
	"senior_mediator": 3,
	"scholarly_delegate": 4,
}

var failures := 0

func _initialize() -> void:
	call_deferred("_validate")

func _validate() -> void:
	for persona in ASSETS:
		var path := "res://assets/characters/cases_suited_negotiator_%s.glb" % persona
		var model := (load(path) as PackedScene).instantiate() as Node3D
		root.add_child(model)
		var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var fitted := 0
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			var label := str(mesh.name).to_lower()
			if label.contains("fitted scalp") or label.contains("fitted surface"):
				fitted += 1
				for surface in range(mesh.mesh.get_surface_count()):
					var material := mesh.get_active_material(surface) as StandardMaterial3D
					if material == null or not material.vertex_color_use_as_albedo:
						_fail("%s has no imported vertex colors" % mesh.name)
					elif mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR] == null:
						_fail("%s has no color attribute" % mesh.name)
		if fitted != ASSETS[persona]:
			_fail("%s has %d fitted surfaces" % [persona, fitted])
		for clip in ["SeatedIdle", "SeatedTalking"]:
			var duration := player.get_animation(clip).length
			for fraction in [0.0, 0.25, 0.5, 0.75, 0.99]:
				player.play(clip, 0.0)
				player.seek(duration*fraction, true)
				player.advance(0.0)
				skeleton.force_update_all_bone_transforms()
				for side in ["l", "r"]:
					var index := skeleton.find_bone("hand_" + side)
					var hand := skeleton.to_global(skeleton.get_bone_global_pose(index).origin)
					if hand.y < 0.86 or hand.y > 0.97:
						_fail("%s %s %s wrist height %.3f" % [persona, clip, side, hand.y])
		print("ROOM DELEGATE checked ", persona, " fitted surfaces ", fitted)
		model.free()
	print("ROOM DELEGATE failures: ", failures)
	quit(1 if failures else 0)

func _fail(message: String) -> void:
	failures += 1
	push_error(message)
