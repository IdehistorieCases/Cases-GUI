"""Reimport a runtime GLB in a clean Blender scene and check its skin and poses."""
import math
import sys

import bpy


path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
objects = list(bpy.context.scene.objects)
assert not any(obj.type in {"CAMERA", "LIGHT"} for obj in objects)
rigs = [obj for obj in objects if obj.type == "ARMATURE"]
assert len(rigs) == 1, f"Expected one armature, found {len(rigs)}"
rig = rigs[0]
assert len(rig.data.bones) == 65
for name in ("Head", "neck_01", "spine_03", "hand_l", "hand_r"):
    assert name in rig.data.bones, name
meshes = [obj for obj in objects if obj.type == "MESH" and
          any(mod.type == "ARMATURE" for mod in obj.modifiers)]
assert len(meshes) >= 20
for obj in meshes:
    for vertex in obj.data.vertices:
        total = sum(group.weight for group in vertex.groups)
        assert abs(total-1.0) < 0.025, (obj.name, vertex.index, total)
for label in ("Hair · fitted scalp", "Brow · fitted surface"):
    matches = [obj for obj in meshes if obj.name.startswith(label)]
    assert matches and all(obj.data.color_attributes for obj in matches), label
assert any("Folded shirt collar" in obj.name for obj in meshes)

for clip in ("SeatedIdle", "SeatedTalking"):
    actions = [action for action in bpy.data.actions if clip in action.name]
    assert actions, f"Missing {clip}"
    action = max(actions, key=lambda a: len(a.fcurves))
    rig.animation_data_create().action = action
    for fraction in (0.0, 0.25, 0.5, 0.75, 0.99):
        frame = round(action.frame_range[0] + fraction*(action.frame_range[1]-action.frame_range[0]))
        bpy.context.scene.frame_set(frame)
        for side in ("l", "r"):
            wrist = rig.matrix_world @ rig.pose.bones["hand_"+side].head
            assert all(math.isfinite(value) for value in wrist)
            assert 0.85 < wrist.z < 0.98, (clip, side, frame, tuple(wrist))
    print("EXPORTED DELEGATE", clip, "frames", tuple(action.frame_range))
print("EXPORTED DELEGATE PASS", path, "meshes", len(meshes), "bones", len(rig.data.bones))
