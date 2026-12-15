"""Transfer source skin influences to closely fitted surfaces in rest space."""
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform


def make_skin_sampler(body, rig):
    previous = rig.data.pose_position
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    evaluated = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = evaluated.data
    mesh.calc_loop_triangles()
    coordinates = [v.co.copy() for v in mesh.vertices]
    triangles = [tuple(t.vertices) for t in mesh.loop_triangles]
    tree = BVHTree.FromPolygons(coordinates, triangles, all_triangles=True)
    influences = [
        {body.vertex_groups[g.group].name: g.weight for g in v.groups if g.weight > 0.0001}
        for v in body.data.vertices
    ]
    rig.data.pose_position = previous
    bpy.context.view_layer.update()

    def sample(point):
        hit, _, index, _ = tree.find_nearest(Vector(point))
        if index is None:
            return {"neck_01": 1.0}
        a, b, c = triangles[index]
        bary = barycentric_transform(hit, coordinates[a], coordinates[b], coordinates[c],
                                    Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        result = {}
        for vertex, factor in zip((a, b, c), bary):
            for name, weight in influences[vertex].items():
                result[name] = result.get(name, 0.0) + max(0.0, factor)*weight
        total = sum(result.values())
        return {name: weight/total for name, weight in result.items()} if total else {"neck_01": 1.0}

    return sample


def blend_weights(first, second, factor):
    return {
        name: first.get(name, 0.0)*(1-factor) + second.get(name, 0.0)*factor
        for name in set(first) | set(second)
    }
