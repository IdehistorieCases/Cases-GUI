"""Fit the source neck and tailor the visible details before glTF export.

Coordinates are in the shared Quaternius rest space, in metres. The source
head and its weights remain intact above the jaw. All new moving surfaces use
the same armature as the body.
"""
import bpy
import math
from mathutils import Vector


def refine_delegate(rig, persona, skinned, shirt_material):
    body = bpy.data.objects["OriginalQuaterniusBody"]
    from art_source.scripts.delegate_skin_weights import make_skin_sampler, blend_weights
    keys = body.data.shape_keys
    evaluated = keys.key_blocks[-1].data if keys else body.data.vertices
    coordinate_sets = [key.data for key in keys.key_blocks] if keys else [body.data.vertices]

    def smooth(a, b, x):
        t = min(1.0, max(0.0, (x - a) / (b - a)))
        return t * t * (3.0 - 2.0 * t)

    # The source neck and head are separate connected shells. Find the neck
    # before fitting it, so the jaw and ears retain their original surface.
    parents = list(range(len(body.data.vertices)))
    def find(index):
        while parents[index] != index:
            parents[index] = parents[parents[index]]
            index = parents[index]
        return index
    for edge in body.data.edges:
        a, b = edge.vertices
        parents[find(a)] = find(b)
    components = {}
    for vertex in body.data.vertices:
        components.setdefault(find(vertex.index), []).append(vertex.index)
    neck_indices = set()
    for indices in components.values():
        if len(indices) < 150:
            continue
        mean = sum(sum(g.weight for g in body.data.vertices[i].groups
                       if body.vertex_groups[g.group].name == "neck_01") for i in indices)/len(indices)
        if mean > 0.20:
            neck_indices.update(indices)
    if not neck_indices:
        raise ValueError("Could not identify the retained source neck shell")

    # The retained source component includes a broad shoulder skirt. Draw its
    # lower part inside the shirt opening, leaving the jaw and ears unchanged.
    # Apply the same displacement to every shape key to retain the correction.
    for index, item in enumerate(evaluated):
        if index not in neck_indices:
            continue
        p = item.co.copy()
        if not (1.42 < p.z < 1.62 and abs(p.x) < 0.24 and -0.17 < p.y < 0.18):
            continue
        z = p.z
        if z < 1.49:
            t = smooth(1.42, 1.49, z)
            rx, ry = 0.16 * (1-t) + 0.052*t, 0.095 * (1-t) + 0.041*t
        else:
            t = smooth(1.49, 1.54, z)
            rx, ry = 0.052 + 0.007*t, 0.041 + 0.005*t
        radial = math.sqrt((p.x/rx)**2 + ((p.y-0.038)/ry)**2)
        strength = smooth(1.42, 1.46, z) * (1.0 - smooth(1.54, 1.57, z))
        if radial > 1.0:
            factor = 1.0 + (1.0/radial - 1.0)*strength
            delta = Vector((p.x*(factor-1), (p.y-0.038)*(factor-1), 0))
        else:
            delta = Vector((0, 0, 0))
        # Tuck the upper neck inside the jaw and skull. The overlapping
        # source shells otherwise intersect along the underside of the jaw.
        tuck = 0.55*smooth(1.525, 1.575, z)
        delta.x -= (p.x+delta.x)*tuck
        delta.y -= (p.y+delta.y-0.038)*tuck
        for coordinates in coordinate_sets:
            coordinates[index].co += delta
    body.data.update()
    # Give the lower neck a continuous blend into the upper spine. The source
    # clavicle weights vary sharply around the front of the neck.
    for vertex in body.data.vertices:
        if vertex.index not in neck_indices:
            continue
        p = coordinate_sets[-1][vertex.index].co
        if not (1.465 < p.z < 1.56 and abs(p.x) < 0.09 and -0.035 < p.y < 0.115):
            continue
        strength = smooth(1.465, 1.49, p.z) * (1-smooth(1.535, 1.56, p.z))
        old = {body.vertex_groups[g.group].name: g.weight for g in vertex.groups}
        head = 0.28*smooth(1.49, 1.535, p.z)
        desired = {"Head": head, "neck_01": 0.68, "spine_03": 0.32-head}
        mixed = blend_weights(old, desired, strength)
        for group in body.vertex_groups:
            if group.name in old:
                group.remove([vertex.index])
        for name, weight in mixed.items():
            if weight > 0.0001:
                body.vertex_groups[name].add([vertex.index], weight, "REPLACE")
    sample_skin = make_skin_sampler(body, rig)

    # Replace the narrow conical ring with a stand and turned-down fall.
    for name in ("06 · Turn-down shirt collar", "06 · Shirt collar point -1",
                 "06 · Shirt collar point 1"):
        obj = bpy.data.objects.get(name)
        if obj:
            bpy.data.objects.remove(obj, do_unlink=True)

    verts, faces, weights = [], [], []
    count = 48
    # Lower stand, top fold, and outer fall. The open front frames the tie.
    profiles = [(0.071, 0.056, 1.486), (0.068, 0.054, 1.515),
                (0.069, 0.056, 1.533), (0.072, 0.059, 1.534),
                (0.076, 0.061, 1.507)]
    for row, (rx, ry, z) in enumerate(profiles):
        for col in range(count + 1):
            angle = 0.075 + (2*math.pi - 0.15)*col/count
            back = (1-math.cos(angle))*0.5
            verts.append((rx*math.sin(angle), 0.038-ry*math.cos(angle),
                          z + back*(0.003 if row in (2, 3) else 0.0)
                          - 0.017*max(0.0, math.cos(angle))**4*(0.0, 0.35, 1.0, 1.0, 0.45)[row]))
            fitted = sample_skin(verts[-1])
            # The turned-down edge lies over the shirt and follows the torso.
            weights.append(blend_weights(fitted, {"spine_03": 1.0}, 0.35 if row == 4 else 0.0))
    for row in range(len(profiles)-1):
        for col in range(count):
            a = row*(count+1)+col
            b = a+count+1
            faces.append((a, a+1, b+1, b))
    skinned("06 · Folded shirt collar", verts, faces, weights, shirt_material, 0.0015)
    for side in (-1, 1):
        points = [(side*0.018, -0.017, 1.514), (side*0.047, -0.011, 1.518),
                  (side*0.051, -0.045, 1.493), (side*0.025, -0.081, 1.465),
                  (side*0.014, -0.059, 1.491)]
        skinned("06 · Shirt collar point " + str(side), points,
                [(0, 1, 2), (0, 2, 4), (2, 3, 4)],
                [blend_weights(sample_skin(p), {"spine_03": 1.0}, w)
                 for p, w in zip(points, (0.0, 0.0, 0.35, 0.85, 0.45))],
                shirt_material, 0.0015)

    # Close the shirt front below the open collar. The source neck extends
    # below the collar stand and must remain behind the cotton placket.
    vertices, faces, weights = [], [], []
    for z, width, front_y, torso in ((1.505, 0.024, -0.017, 0.0),
                                     (1.494, 0.026, -0.024, 0.20),
                                     (1.483, 0.029, -0.033, 0.45),
                                     (1.473, 0.030, -0.043, 0.65)):
        for col in range(13):
            u = 2*col/12-1
            point = (width*u, front_y + 0.014*u*u, z)
            vertices.append(point)
            weights.append(blend_weights(sample_skin(point), {"spine_03": 1.0}, torso))
    for row in range(3):
        for col in range(12):
            a = row*13+col
            faces.append((a, a+1, a+14, a+13))
    skinned("06 · Fitted shirt placket", vertices, faces, weights, shirt_material, 0.0015)

    # The sleeve root is buried in the jacket. Round the upper root toward
    # the shoulder slope while preserving the original elbow and cuff fit.
    for name in ("Suit sleeve l", "Suit sleeve r"):
        obj = bpy.data.objects.get(name)
        if not obj:
            continue
        for vertex in obj.data.vertices:
            p = vertex.co
            influence = smooth(1.445, 1.495, p.z) * (1-smooth(0.22, 0.31, abs(p.x)))
            p.z -= 0.009 * influence
            p.x -= math.copysign(0.008 * influence, p.x)
            # Anchor the first sleeve rings to the coat. The arm rotation
            # takes over gradually beyond the armhole.
            row = vertex.index // 16
            anchor = (0.90, 0.78, 0.55, 0.30, 0.12)[row] if row < 5 else 0.0
            if anchor:
                previous = [(g.group, g.weight) for g in vertex.groups]
                for group_index, weight in previous:
                    obj.vertex_groups[group_index].add([vertex.index], weight*(1-anchor), "REPLACE")
                spine = obj.vertex_groups.get("spine_03")
                if spine is None:
                    spine = obj.vertex_groups.new(name="spine_03")
                spine.add([vertex.index], anchor, "REPLACE")
        obj.data.update()

    # Bring the knot up between the collar points and connect it to the tie.
    tie = bpy.data.objects.get("07 · Burgundy necktie")
    if tie:
        for vertex in tie.data.vertices:
            p = vertex.co
            t = smooth(1.38, 1.425, p.z)
            p.z += 0.053*t
            p.y += 0.050*t
        tie.data.update()
    knot = bpy.data.objects.get("Burgundy tie knot")
    if knot:
        for vertex in knot.data.vertices:
            vertex.co.z += 0.048
            vertex.co.y += 0.053
        knot.data.update()

    def material(name, color, roughness):
        mat = bpy.data.materials.new(name)
        mat.diffuse_color = (*color, 1)
        mat.use_nodes = True
        shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = (*color, 1)
        shader.inputs["Roughness"].default_value = roughness
        return mat

    hair_color = (0.42, 0.42, 0.39) if persona == "senior_mediator" else (0.072, 0.049, 0.033)
    hair = material("Hair · natural midtone", hair_color, 0.82)
    strand = material("Hair · subtle strands", tuple(c*1.07 for c in hair_color), 0.87)
    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            continue
        if obj.name.startswith("Hair cap") or "beard" in obj.name.lower():
            obj.data.materials.clear()
            obj.data.materials.append(hair)
        if obj.name == "Eyebrows":
            obj.data.materials.clear()
            obj.data.materials.append(hair)
            center_z = sum(v.co.z for v in obj.data.vertices)/len(obj.data.vertices)
            for vertex in obj.data.vertices:
                vertex.co.z = center_z + (vertex.co.z-center_z)*0.82
                vertex.co.y += 0.001
            obj.data.update()
        if obj.name.startswith(("Brown iris", "Pupil")):
            center = sum((v.co for v in obj.data.vertices), Vector())/len(obj.data.vertices)
            for vertex in obj.data.vertices:
                vertex.co = center + (vertex.co-center)*0.87
                vertex.co.y += 0.0007
            obj.data.update()
        if obj.name == "Eyes":
            for vertex in obj.data.vertices:
                vertex.co.z = 1.697 + (vertex.co.z-1.697)*0.82
                vertex.co.y += 0.001
            obj.data.update()

    from art_source.scripts.refine_delegate_features import refine_features
    refine_features(rig, body, persona, skinned, hair_color, sample_skin)

    # Replace flat back panels with a gently crowned, rounded frame and pad.
    for name in ("Chair · high upholstered back", "Chair · back upholstery"):
        old = bpy.data.objects.get(name)
        if not old:
            continue
        mat = old.data.materials[0]
        is_pad = "upholstery" in name and "high" not in name
        bpy.data.objects.remove(old, do_unlink=True)
        width, height = (0.50, 0.61) if is_pad else (0.59, 0.79)
        y = 0.604 if is_pad else 0.668
        z = 0.98 if is_pad else 0.95
        depth = 0.044 if is_pad else 0.085
        outline = []
        radius = 0.055 if is_pad else 0.065
        for cx, cz, start in ((width/2-radius, height/2-radius, 0),
                              (-width/2+radius, height/2-radius, 90),
                              (-width/2+radius, -height/2+radius, 180),
                              (width/2-radius, -height/2+radius, 270)):
            for j in range(7):
                angle = math.radians(start+j*90/6)
                outline.append((cx+radius*math.cos(angle), cz+radius*math.sin(angle)))
        v, f = [], []
        for scale, offset in ((0.04, -depth/2-0.008), (0.75, -depth/2-0.006),
                              (1.0, -depth/2), (1.0, depth/2), (0.04, depth/2)):
            for x, zz in outline:
                crown = 0.018*(1-(x/(width/2))**2) if is_pad else 0.008*(1-(x/(width/2))**2)
                v.append((x*scale, y+offset+crown*scale, z+zz*scale))
        n = len(outline)
        for row in range(4):
            for j in range(n):
                a, b = row*n+j, row*n+(j+1)%n
                f.append((a, b, b+n, a+n))
        f.extend((tuple(reversed(range(n))), tuple(range(4*n, 5*n))))
        data = bpy.data.meshes.new(name)
        data.from_pydata(v, [], f)
        data.update()
        chair = bpy.data.objects.new(name, data)
        bpy.context.collection.objects.link(chair)
        data.materials.append(mat)
        for poly in data.polygons:
            poly.use_smooth = True
