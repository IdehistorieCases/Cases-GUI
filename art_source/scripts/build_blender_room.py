"""Build an editable Blender study of the procedural Godot negotiation room.

Run with Blender's Python runner. Texture paths are resolved from this script.
Save the resulting scene with
--python-expr "import bpy; bpy.ops.wm.save_as_mainfile(filepath='...')".
"""
from pathlib import Path
import bpy
import math
from mathutils import Vector, Quaternion

TEXTURE_ROOT = str(Path(__file__).resolve().parents[2] / "godot/assets/versailles/refined") + "/"


def build_room(texture_root):
    scene = bpy.data.scenes.new("CASES · negotiation room")
    bpy.context.window.scene = scene
    collection = scene.collection

    def point(p):
        return (p[0], -p[2], p[1])

    def local(p, origin, yaw):
        c, s = math.cos(yaw), math.sin(yaw)
        return (origin[0]+c*p[0]+s*p[2], origin[1]+p[1], origin[2]-s*p[0]+c*p[2])

    def material(name, color, roughness, image=None):
        mat = bpy.data.materials.new(name)
        mat.diffuse_color = (*color, 1)
        mat.use_nodes = True
        shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = (*color, 1)
        shader.inputs["Roughness"].default_value = roughness
        if image:
            texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
            texture.image = bpy.data.images.load(texture_root+image, check_existing=True)
            texture.image.pack()
            mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
        return mat

    wood = material("Walnut · vertical", (0.18, 0.095, 0.045), 0.78, "walnut_vertical.png")
    rail = material("Walnut · rails", (0.18, 0.095, 0.045), 0.72, "walnut_horizontal.png")
    plaster = material("Warm plaster", (0.58, 0.47, 0.33), 0.97, "warm_plaster.png")
    trim = material("Moulding", (0.23, 0.13, 0.065), 0.73)
    cloth = material("Curtain linen", (0.28, 0.17, 0.085), 0.96)
    daylight = material("Daylight beyond panes", (0.6, 0.7, 0.7), 0.95, "daylight.png")
    rug = material("Burgundy wool", (0.12, 0.018, 0.025), 0.96)
    gold = material("Brass", (0.48, 0.29, 0.09), 0.42)
    leather = material("Olive upholstery", (0.17, 0.22, 0.13), 0.78)
    paper = material("Parchment", (0.64, 0.53, 0.36), 0.97)
    ink = material("Ink", (0.12, 0.075, 0.035), 0.95)
    flag_red = material("Flag · red", (0.65, 0.025, 0.018), 0.92)
    flag_white = material("Flag · white", (0.83, 0.81, 0.74), 0.92)
    flag_blue = material("Flag · blue", (0.015, 0.07, 0.27), 0.92)
    flag_yellow = material("Flag · yellow", (0.85, 0.62, 0.015), 0.92)
    flag_black = material("Flag · black", (0.015, 0.015, 0.015), 0.92)

    def box(name, p, size, mat, yaw=0.0, bevel=0.0):
        bpy.ops.mesh.primitive_cube_add(size=1, location=point(p))
        obj = bpy.context.object
        obj.name = name
        obj.dimensions = (size[0], size[2], size[1])
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        obj.rotation_euler.z = yaw
        obj.data.materials.append(mat)
        if bevel:
            mod = obj.modifiers.new("Soft edges", "BEVEL")
            mod.width = bevel
            mod.segments = 3
            obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
        return obj

    def cylinder(name, p, radius, depth, mat, bevel=0.0):
        bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=radius, depth=depth, location=point(p))
        obj = bpy.context.object
        obj.name = name
        obj.data.materials.append(mat)
        if bevel:
            mod = obj.modifiers.new("Rounded edge", "BEVEL")
            mod.width = bevel
            mod.segments = 3
            obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
        return obj

    def framed_panel(origin, yaw, x, y, width, height, depth, mat):
        for side in (-1, 1):
            box("Panel moulding", local((x+side*(width-0.027)/2, y, depth), origin, yaw),
                (0.027, height, 0.025), mat, yaw, 0.004)
            box("Panel moulding", local((x, y+side*(height-0.027)/2, depth), origin, yaw),
                (width, 0.027, 0.025), mat, yaw, 0.004)

    box("Floor", (0, 0, 0), (8.2, 0.12, 8.2), rail)
    box("Burgundy rug", (0, 0.072, 0), (6.25, 0.014, 6.25), rug)
    for side in (-1, 1):
        origin = (side*4.09, 0, 0)
        yaw = math.pi/2 if side < 0 else -math.pi/2
        box("Side wall", (side*4.09, 2.0, 0), (0.18, 4.0, 8.2), plaster)
        for center in (-2.32, 0, 2.32):
            box("Plaster field", local((center, 2.68, 0.13), origin, yaw), (2.16, 2.35, 0.018), plaster, yaw)
            framed_panel(origin, yaw, center, 2.68, 2.18, 2.39, 0.15, trim)
            framed_panel(origin, yaw, center, 2.68, 2.10, 2.31, 0.16, plaster)
            box("Walnut panel", local((center, 0.69, 0.13), origin, yaw), (2.16, 0.92, 0.025), wood, yaw)
            framed_panel(origin, yaw, center, 0.69, 2.22, 1.02, 0.16, rail)
        for y, h, depth, mat in ((1.33, 0.075, 0.095, rail), (1.38, 0.025, 0.12, trim),
                                  (3.98, 0.11, 0.12, rail), (3.92, 0.035, 0.17, trim)):
            box("Continuous rail", local((0, y, 0.14), origin, yaw), (7.85, h, depth), mat, yaw, 0.005)
        for index, center in enumerate((-2.32, 2.32)):
            image = material("Framed study %s %s" % (side, index), (0.5, 0.4, 0.3), 0.96,
                             "painting_%d.png" % ((0 if side < 0 else 2)+index))
            box("Framed painting", local((center, 2.76, 0.20), origin, yaw), (1.53, 1.12, 0.05), trim, yaw, 0.02)
            box("Painting", local((center, 2.76, 0.235), origin, yaw), (1.40, 0.99, 0.015), image, yaw)

    box("Rear wall", (0, 2.0, -4.25), (8.2, 4.0, 0.15), plaster)
    box("Rear wainscot", (0, 0.65, -4.09), (8.0, 1.3, 0.15), wood)
    for center in (-3.1, -1.55, 0, 1.55, 3.1):
        framed_panel((0, 0, -3.95), 0, center, 0.69, 1.49, 1.02, 0.03, rail)
    for x in (-1.95, 1.95):
        box("Window daylight", (x, 2.45, -4.14), (1.46, 2.06, 0.02), daylight)
        for dx in (-0.73, 0, 0.73):
            box("Window jamb", (x+dx, 2.45, -4.02), (0.06, 2.12, 0.22), rail, bevel=0.008)
        for y in (1.45, 2.65, 3.45):
            box("Window rail", (x, y, -4.02), (1.48, 0.055, 0.22), rail, bevel=0.008)
    for x in (-2.8, -1.1, 1.1, 2.8):
        vertices, faces = [], []
        for row in range(29):
            y = 1.28+2.35*row/28
            gather = math.exp(-((y-2.05)/0.28)**2)
            for col in range(25):
                u = col/24
                p = (x+(1 if x > 0 else -1)*0.045*gather+(u-0.5)*(0.33-0.18*gather),
                     y+0.012*math.cos(u*math.tau*4)*(1-row/28),
                     -3.69+math.sin(u*math.tau*4)*(0.038-0.017*gather))
                vertices.append(point(p))
        for row in range(28):
            for col in range(24):
                a = row*25+col
                faces.append((a, a+1, a+26, a+25))
        mesh = bpy.data.meshes.new("Folded linen")
        mesh.from_pydata(vertices, [], faces)
        mesh.update()
        obj = bpy.data.objects.new("Folded curtain", mesh)
        collection.objects.link(obj)
        mesh.materials.append(cloth)
        for polygon in mesh.polygons:
            polygon.use_smooth = True
        box("Curtain tie", (x, 2.05, -3.62), (0.18, 0.046, 0.10), trim, bevel=0.012)
    for side in (-1, 1):
        box("Entry wall", (side*2.56, 2.0, 4.09), (3.2, 4.0, 0.18), plaster)
    box("Entry header", (0, 3.55, 4.09), (1.9, 0.9, 0.18), plaster)
    cylinder("Round walnut tabletop", (0, 0.825, 0), 1.229, 0.064, rail, 0.012)
    cylinder("Table pedestal", (0, 0.43, 0), 0.17, 0.73, wood, 0.035)
    cylinder("Table foot", (0, 0.13, 0), 0.48, 0.10, rail, 0.028)
    for index in range(3):
        angle = math.tau*index/3
        origin = (math.sin(angle)*1.7, 0, math.cos(angle)*1.7)
        yaw = angle+math.pi
        def part(name, p, size, mat, bevel=0.0):
            return box(name, local(p, origin, yaw), size, mat, yaw, bevel)
        part("Chair seat", (0, 0.475, -0.12), (0.64, 0.10, 0.61), rail, 0.025)
        part("Seat upholstery", (0, 0.535, -0.12), (0.58, 0.035, 0.55), leather, 0.014)
        part("Chair back", (0, 0.95, -0.45), (0.59, 0.79, 0.085), rail, 0.06)
        part("Back upholstery", (0, 0.98, -0.39), (0.50, 0.61, 0.044), leather, 0.045)
        for side in (-1, 1):
            for z in (-0.38, 0.10):
                part("Chair leg", (side*0.265, 0.24, z), (0.065, 0.48, 0.07), rail, 0.01)
            part("Chair arm", (side*0.355, 0.73, -0.09), (0.07, 0.055, 0.60), rail, 0.025)
        part("Place setting", (0, 0.862, 0.63), (0.25, 0.004, 0.30), paper)
        for line in range(5):
            part("Writing", (0, 0.865, 0.55+line*0.035), (0.15, 0.001, 0.002), ink)
        flag_base = local((0, 0.873, 0.63), origin, yaw)
        flag_pole = local((0, 0.99, 0.63), origin, yaw)
        cylinder("Flag base", flag_base, 0.035, 0.025, gold, 0.006)
        cylinder("Flag pole", flag_pole, 0.006, 0.25, gold)
        if index == 1:
            for stripe, mat in enumerate((flag_blue, flag_white, flag_red)):
                part("French flag stripe", ((stripe+0.5)*0.048, 1.035, 0.63),
                     (0.048, 0.094, 0.003), mat)
        elif index == 2:
            for stripe, mat in enumerate((flag_red, flag_yellow, flag_blue, flag_white, flag_black)):
                part("Chinese flag stripe", (0.072, 1.082-(stripe+0.5)*0.0188, 0.63),
                     (0.144, 0.0188, 0.003), mat)
        else:
            part("British flag field", (0.072, 1.035, 0.63), (0.144, 0.094, 0.003), flag_blue)
            for direction in (-1, 1):
                for width, mat, depth in ((0.016, flag_white, 0.633), (0.006, flag_red, 0.635)):
                    diagonal = part("British flag diagonal", (0.072, 1.035, depth),
                                    (0.153, width, 0.001), mat)
                    diagonal.rotation_mode = "QUATERNION"
                    diagonal.rotation_quaternion = (Quaternion((0, 0, 1), yaw)
                                                    @ Quaternion((0, 1, 0), direction*math.atan2(0.094, 0.144)))
            part("British flag white cross", (0.072, 1.035, 0.633), (0.032, 0.094, 0.003), flag_white)
            part("British flag white cross", (0.072, 1.035, 0.633), (0.144, 0.026, 0.003), flag_white)
            part("British flag red cross", (0.072, 1.035, 0.636), (0.014, 0.094, 0.003), flag_red)
            part("British flag red cross", (0.072, 1.035, 0.636), (0.144, 0.012, 0.003), flag_red)
    box("Central document", (0, 0.862, -0.02), (0.23, 0.004, 0.29), paper, 0.1)
    for line in range(6):
        box("Document ink", (0, 0.865, -0.105+line*0.028), (0.14, 0.001, 0.002), ink, 0.1)
    # Preview-only camera and lights live in the Blender study.
    def aim(obj, target):
        obj.rotation_euler = (Vector(point(target))-obj.location).to_track_quat("-Z", "Y").to_euler()

    camera_data = bpy.data.cameras.new("Room review camera")
    camera = bpy.data.objects.new("Room review camera", camera_data)
    collection.objects.link(camera)
    camera.location = point((0.0, 2.25, 2.95))
    camera_data.lens = 40
    aim(camera, (0.0, 1.0, -0.30))
    scene.camera = camera
    for name, position, target, color, energy, size in (
            ("Window key", (0, 3.2, -3.2), (0, 1.0, 0), (0.78, 0.87, 1.0), 650, 3.0),
            ("Room fill", (0, 2.8, 1.0), (0, 1.1, 0), (1.0, 0.84, 0.67), 350, 2.5)):
        light_data = bpy.data.lights.new(name, "AREA")
        light_data.energy = energy
        light_data.color = color
        light_data.shape = "DISK"
        light_data.size = size
        light = bpy.data.objects.new(name, light_data)
        collection.objects.link(light)
        light.location = point(position)
        aim(light, target)
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    return scene


build_room(TEXTURE_ROOT)
