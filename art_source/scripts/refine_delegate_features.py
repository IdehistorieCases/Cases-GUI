"""Fit hair and beard surfaces to the source face in the shared rest space."""
import bpy
import math
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def refine_features(rig, body, persona, skinned, hair_color, sample_skin):
    previous_pose = rig.data.pose_position
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    skin_shader = next(n for n in body.data.materials[0].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    skin = tuple(skin_shader.inputs["Base Color"].default_value[:3])

    def smooth(a, b, x):
        t = min(1.0, max(0.0, (x-a)/(b-a)))
        return t*t*(3-2*t)

    def color_material(name):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        mat.diffuse_color = (*hair_color, 1)
        shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Roughness"].default_value = 0.84
        color = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        color.layer_name = "Color"
        mat.node_tree.links.new(color.outputs["Color"], shader.inputs["Base Color"])
        return mat

    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and (obj.name.startswith("Hair cap") or "beard" in obj.name.lower()):
            bpy.data.objects.remove(obj, do_unlink=True)

    mat = color_material("Hair · graded surface")
    vertices, faces, weights, colors = [], [], [], []
    columns, rows = 96, 28
    for row in range(rows):
        t = row/(rows-1)
        for col in range(columns):
            angle = 2*math.pi*col/columns
            front = math.cos(angle)
            if persona == "senior_mediator":
                edge = 0.32 + 0.22*front + 0.045*math.sin(3*angle)
                edge += 0.055*math.exp(-((abs(math.sin(angle))-0.60)/0.19)**2)*max(0, front)
            else:
                edge = 0.28 + 0.17*front + 0.035*math.sin(5*angle+0.7)
            elevation = edge + (1.555-edge)*t
            direction = Vector((math.sin(angle)*math.cos(elevation),
                                -math.cos(angle)*math.cos(elevation), math.sin(elevation)))
            hit, normal, _, _ = tree.ray_cast(Vector((0, 0.015, 1.66)), direction, 0.30)
            if hit is None:
                raise ValueError("Could not project the scalp onto the source head")
            hit += normal*(0.0012 + 0.0025*smooth(0, 0.25, t))
            vertices.append(hit)
            weights.append(sample_skin(hit))
            blend = smooth(0, 0.035, t)
            streak = 1 + 0.045*math.sin(angle*73 + 2.0*math.sin(t*7+angle*2))
            colors.append(tuple(skin[k]*(1-blend)+hair_color[k]*streak*blend for k in range(3)))
    for row in range(rows-1):
        for col in range(columns):
            a = row*columns+col
            b = row*columns+(col+1)%columns
            faces.append((a, b, b+columns, a+columns))
    faces.append(tuple((rows-1)*columns+i for i in range(columns)))
    cap = skinned("Hair · fitted scalp", vertices, faces, weights, mat)
    attribute = cap.data.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
    for i, color in enumerate(colors):
        attribute.data[i].color = (*color, 1)

    if persona == "scholarly_delegate":
        beard_mat = color_material("Beard · graded surface")
        vertices, faces, weights, colors = [], [], [], []
        columns, rows = 52, 18
        for row in range(rows+1):
            v = row/rows
            for col in range(columns+1):
                u = 2*col/columns-1
                x = 0.049*u*(0.72+0.28*v)
                bottom = 1.541 + 0.022*u*u
                top = 1.583 + 0.017*abs(u)**1.5
                z = bottom + (top-bottom)*v
                hit, normal, _, _ = tree.ray_cast(Vector((x, -0.30, z)), Vector((0, 1, 0)), 0.5)
                if hit is None:
                    raise ValueError(f"Could not project beard onto the source face at {x}, {z}")
                vertices.append(hit+normal*0.0024)
                weights.append(sample_skin(hit))
                blend = 0.78*smooth(0, 0.25, v)*smooth(0, 0.38, 1-v)*smooth(0, 0.27, 1-abs(u))
                grain = 1.10+0.09*math.sin(col*2.7+row*1.1)
                beard_color = (0.15, 0.095, 0.06)
                colors.append(tuple(skin[k]*(1-blend)+beard_color[k]*grain*blend for k in range(3)))
        for row in range(rows):
            for col in range(columns):
                a = row*(columns+1)+col
                faces.append((a, a+1, a+columns+2, a+columns+1))
        beard = skinned("Beard · fitted surface", vertices, faces, weights, beard_mat)
        attribute = beard.data.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
        for i, color in enumerate(colors):
            attribute.data[i].color = (*color, 1)
    # Replace the source brows with thin, fitted arches. The edges fade into
    # the face and follow its skin weights during the seated actions.
    old_brow = bpy.data.objects.get("Eyebrows")
    if old_brow:
        bpy.data.objects.remove(old_brow, do_unlink=True)
    brow_mat = color_material("Brows · graded surface")
    for side in (-1, 1):
        vertices, faces, weights, colors = [], [], [], []
        columns, rows = 32, 6
        for row in range(rows+1):
            v = row/rows
            for col in range(columns+1):
                t = col/columns
                x = side*(0.012+0.048*t)
                center_z = 1.675 + 0.006*math.sin(math.pi*t) - 0.002*t
                width = 0.0005 + 0.0030*math.sin(math.pi*t)**0.65
                z = center_z + (2*v-1)*width
                hit, normal, _, _ = tree.ray_cast(Vector((x, -0.30, z)), Vector((0, 1, 0)), 0.5)
                if hit is None:
                    raise ValueError("Could not project the eyebrow onto the source face")
                vertices.append(hit+normal*0.0013)
                weights.append(sample_skin(hit))
                blend = smooth(0, 0.30, v)*smooth(0, 0.30, 1-v)*smooth(0, 0.12, t)*smooth(0, 0.20, 1-t)
                colors.append(tuple(skin[k]*(1-blend)+hair_color[k]*blend for k in range(3)))
        for row in range(rows):
            for col in range(columns):
                a = row*(columns+1)+col
                faces.append((a, a+1, a+columns+2, a+columns+1))
        brow = skinned("Brow · fitted surface " + str(side), vertices, faces, weights, brow_mat)
        attribute = brow.data.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
        for i, color in enumerate(colors):
            attribute.data[i].color = (*color, 1)

    # The source eyeballs sit behind the facial surface over most of the
    # aperture. Fit shallow almond-shaped surfaces to the eyelids instead.
    for obj in list(bpy.data.objects):
        if obj.name == "Eyes" or obj.name.startswith(("Brown iris", "Pupil")):
            bpy.data.objects.remove(obj, do_unlink=True)

    def plain_material(name, color, roughness):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        mat.diffuse_color = (*color, 1)
        shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = (*color, 1)
        shader.inputs["Roughness"].default_value = roughness
        return mat

    sclera = plain_material("Eyes · warm ivory", (0.63, 0.60, 0.54), 0.52)
    iris = plain_material("Eyes · brown iris", (0.105, 0.065, 0.036), 0.48)
    pupil = plain_material("Eyes · pupil", (0.018, 0.012, 0.009), 0.43)

    def face_point(x, z, offset):
        hit, _, _, _ = tree.ray_cast(Vector((x, -0.30, z)), Vector((0, 1, 0)), 0.5)
        if hit is None:
            raise ValueError("Could not project an eye onto the source face")
        return hit+Vector((0, -offset, 0)), sample_skin(hit)

    for side in (-1, 1):
        vertices, faces, weights = [], [], []
        for row in range(7):
            v = row/6
            for col in range(25):
                t = col/24
                x = side*(0.022+0.027*t)
                middle = 1.6595 + 0.0012*(1-t)
                height = 0.00015+0.0038*math.sin(math.pi*t)**0.8
                z = middle+(2*v-1)*height
                point, weight = face_point(x, z, 0.0014)
                vertices.append(point)
                weights.append(weight)
        for row in range(6):
            for col in range(24):
                a = row*25+col
                faces.append((a, a+1, a+26, a+25))
        skinned("Eye white · fitted " + str(side), vertices, faces, weights, sclera)
        for label, radius, depth, mat in (("Iris", 0.0035, 0.0022, iris), ("Pupil", 0.0016, 0.0029, pupil)):
            vertices, faces, weights = [], [], []
            for row in range(5):
                r = radius*(0.01+0.99*row/4)
                for col in range(32):
                    angle = 2*math.pi*col/32
                    x = side*0.034+r*math.cos(angle)
                    z = 1.660+r*math.sin(angle)
                    point, weight = face_point(x, z, depth)
                    vertices.append(point)
                    weights.append(weight)
            for row in range(4):
                for col in range(32):
                    a = row*32+col
                    b = row*32+(col+1)%32
                    faces.append((a, b, b+32, a+32))
            skinned(label + " · fitted " + str(side), vertices, faces, weights, mat)
    rig.data.pose_position = previous_pose
