"""Bake a restrained tabletop reach into copies of the seated actions."""
import bpy
import math
from mathutils import Vector, Quaternion


def fit_seated_hands(rig, clips):
    scene = bpy.context.scene
    animation = rig.animation_data_create()
    for track in animation.nla_tracks:
        track.mute = True
    result = {}

    def aim(bone, current, desired):
        rotation = current.normalized().rotation_difference(desired.normalized())
        head = bone.head.copy()
        matrix = rotation.to_matrix().to_4x4() @ bone.matrix
        matrix.translation = head
        bone.matrix = matrix
        bpy.context.view_layer.update()

    def turn_palm_down(hand):
        axis = (hand.tail-hand.head).normalized()
        rest_to_pose = hand.matrix.to_3x3() @ hand.bone.matrix_local.to_3x3().inverted()
        palm = rest_to_pose @ Vector((0, 0, -1))
        palm = (palm-axis*palm.dot(axis)).normalized()
        desired = Vector((0, 0, -1))
        desired = (desired-axis*desired.dot(axis)).normalized()
        angle = math.atan2(axis.dot(palm.cross(desired)), palm.dot(desired))
        head = hand.head.copy()
        matrix = Quaternion(axis, angle).to_matrix().to_4x4() @ hand.matrix
        matrix.translation = head
        hand.matrix = matrix
        bpy.context.view_layer.update()

    for clip_name, original in clips.items():
        animation.action = original
        first, last = (round(v) for v in original.frame_range)
        frames = list(range(first, last+1, 4))
        if frames[-1] != last:
            frames.append(last)
        samples = {}
        previous = {}
        for frame in frames:
            scene.frame_set(frame)
            for side, sign in (("l", 1.0), ("r", -1.0)):
                upper = rig.pose.bones["upperarm_"+side]
                lower = rig.pose.bones["lowerarm_"+side]
                hand = rig.pose.bones["hand_"+side]
                shoulder = upper.head.copy()
                elbow = lower.head.copy()
                length_a = (upper.tail-shoulder).length
                length_b = (lower.tail-elbow).length
                phase = 2*math.pi*(frame-first)/max(1, last-first)
                gesture = math.sin(phase+(0.0 if side == "l" else 1.8))
                amount = 0.012 if clip_name == "SeatedTalking" else 0.003
                target = Vector((sign*(0.19+amount*gesture), -0.18+amount*gesture,
                                 0.91+max(0.0, amount*gesture)))
                axis = (target-shoulder).normalized()
                distance = min((target-shoulder).length, length_a+length_b-0.004)
                target = shoulder+axis*distance
                pole = elbow-shoulder
                pole -= axis*pole.dot(axis)
                if pole.length < 0.001:
                    pole = Vector((sign, 0, -0.5))
                    pole -= axis*pole.dot(axis)
                pole.normalize()
                along = (length_a**2-length_b**2+distance**2)/(2*distance)
                height = math.sqrt(max(0.0, length_a**2-along**2))
                desired_elbow = shoulder+axis*along+pole*height
                aim(upper, upper.tail-upper.head, desired_elbow-shoulder)
                aim(lower, lower.tail-lower.head, target-lower.head)
                aim(hand, hand.tail-hand.head, Vector((-sign*0.06, -1.0, -0.10)))
                turn_palm_down(hand)
                for bone in (upper, lower, hand):
                    rotation = bone.rotation_quaternion.copy()
                    if bone.name in previous:
                        rotation.make_compatible(previous[bone.name])
                    previous[bone.name] = rotation.copy()
                    samples[(frame, bone.name)] = rotation
                # Relax the source gesture's curled fingers for the resting
                # tabletop pose, retaining a small amount of natural bend.
                for bone in rig.pose.bones:
                    if not (bone.name.endswith("_"+side) and
                            bone.name.startswith(("index_", "middle_", "ring_", "pinky_", "thumb_"))):
                        continue
                    rotation = Quaternion().slerp(bone.rotation_quaternion, 0.30)
                    if bone.name in previous:
                        rotation.make_compatible(previous[bone.name])
                    previous[bone.name] = rotation.copy()
                    samples[(frame, bone.name)] = rotation
        action = original.copy()
        action.name = clip_name + "_tabletop"
        for curve in list(action.fcurves):
            if any(curve.data_path == 'pose.bones["'+name+'"].rotation_quaternion' for name in previous):
                action.fcurves.remove(curve)
        animation.action = action
        for (frame, name), rotation in samples.items():
            bone = rig.pose.bones[name]
            bone.rotation_mode = "QUATERNION"
            bone.rotation_quaternion = rotation
            bone.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=name)
        for curve in action.fcurves:
            if any(curve.data_path == 'pose.bones["'+name+'"].rotation_quaternion' for name in previous):
                for key in curve.keyframe_points:
                    key.interpolation = "BEZIER"
                    key.handle_left_type = "AUTO_CLAMPED"
                    key.handle_right_type = "AUTO_CLAMPED"
        result[clip_name] = action
    animation.action = None
    scene.frame_set(0)
    return result
