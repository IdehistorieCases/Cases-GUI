@tool
extends EditorScenePostImport
## Enable glTF COLOR_0 on the fitted hair and beard surfaces.

func _post_import(scene: Node) -> Object:
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance == null or instance.mesh == null:
			continue
		var name_lower := str(instance.name).to_lower()
		if not (name_lower.contains("fitted scalp") or name_lower.contains("fitted surface")):
			continue
		for surface in range(instance.mesh.get_surface_count()):
			var material := instance.mesh.surface_get_material(surface) as StandardMaterial3D
			if material == null:
				continue
			var colored := material.duplicate() as StandardMaterial3D
			colored.vertex_color_use_as_albedo = true
			colored.vertex_color_is_srgb = false
			instance.set_surface_override_material(surface, colored)
	return scene
