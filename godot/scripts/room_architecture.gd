extends Node3D
## Architectural finishes and table details for the negotiation room.

const WOOD := preload("res://assets/versailles/refined/walnut_vertical.png")
const WOOD_CROSS := preload("res://assets/versailles/refined/walnut_horizontal.png")
const PLASTER := preload("res://assets/versailles/refined/warm_plaster.png")
const DAYLIGHT := preload("res://assets/versailles/refined/daylight.png")

var _wood: StandardMaterial3D
var _rail: StandardMaterial3D
var _plaster: StandardMaterial3D
var _trim: StandardMaterial3D
var _cloth: StandardMaterial3D

func build(room: Node3D) -> void:
	_wood = _textured(WOOD, 0.78)
	_wood.uv1_scale = Vector3(0.35, 1.0, 1.0)
	_rail = _textured(WOOD_CROSS, 0.72)
	_plaster = _textured(PLASTER, 0.97)
	_trim = _solid(Color8(115, 84, 55), 0.73)
	_cloth = _solid(Color8(145, 113, 77), 0.96)
	_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shell := room.get_node("Shell") as Node3D
	for node in shell.get_children():
		if not node is MeshInstance3D or not node.mesh is BoxMesh:
			continue
		var box := node.mesh as BoxMesh
		var size := box.size
		# The original straight curtain strips and thin mouldings.
		if (size.is_equal_approx(Vector3(0.3, 2.34, 0.1))
			or size.is_equal_approx(Vector3(0.035, 2.32, 0.045))
			or size.is_equal_approx(Vector3(0.35, 0.07, 0.15))
			or size.is_equal_approx(Vector3(1.34, 2.04, 0.045))
			or size.is_equal_approx(Vector3(0.26, 0.88, 0.055))
			or size.is_equal_approx(Vector3(0.28, 2.35, 0.035))):
			node.visible = false
		elif absf(node.position.x) > 4.0 and size.y > 2.5 and size.z > 8.0:
			node.material_override = _plaster
		elif (absf(node.position.x) > 4.0 or absf(node.position.z) > 4.0) and is_equal_approx(size.y, 1.3):
			node.material_override = _wood
		elif absf(node.position.z) > 4.0 and size.y >= 2.2:
			node.material_override = _plaster
		if str(node.name).contains("Cornice"):
			node.material_override = _rail

	for side in [-1.0, 1.0]:
		var wall := Node3D.new()
		wall.name = "WestPanels" if side < 0 else "EastPanels"
		wall.position.x = side * 3.955
		wall.rotation.y = PI * 0.5 if side < 0 else -PI * 0.5
		add_child(wall)
		for center in [-2.32, 0.0, 2.32]:
			# Recessed fields sit behind three stepped moulding profiles.
			_box(wall, Vector3(2.16, 2.35, 0.018), Vector3(center, 2.68, 0.005), _plaster)
			_frame(wall, center, 2.68, 2.18, 2.39, 0.027, _trim)
			_frame(wall, center, 2.68, 2.10, 2.31, 0.042, _plaster)
			_box(wall, Vector3(2.16, 0.92, 0.025), Vector3(center, 0.69, 0.008), _wood)
			_frame(wall, center, 0.69, 2.22, 1.02, 0.035, _rail)
			_frame(wall, center, 0.69, 2.12, 0.91, 0.047, _trim)
		_box(wall, Vector3(7.85, 0.075, 0.095), Vector3(0, 1.33, 0.025), _rail)
		_box(wall, Vector3(7.85, 0.025, 0.12), Vector3(0, 1.38, 0.03), _trim)
		_box(wall, Vector3(7.85, 0.11, 0.12), Vector3(0, 3.98, 0.03), _rail)
		_box(wall, Vector3(7.85, 0.035, 0.17), Vector3(0, 3.92, 0.04), _trim)

	var daylight := _textured(DAYLIGHT, 0.95)
	daylight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for x in [-1.95, 1.95]:
		var pane := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.46, 2.06)
		pane.mesh = quad
		pane.material_override = daylight
		pane.position = Vector3(x, 2.45, -4.145)
		add_child(pane)
		for edge in [-0.73, 0.73]:
			_box(self, Vector3(0.06, 2.12, 0.22), Vector3(x+edge, 2.45, -4.02), _rail)
		for edge in [-1.0, 1.0]:
			_box(self, Vector3(1.48, 0.055, 0.22), Vector3(x, 2.45+edge, -4.02), _rail)
	for x in [-2.8, -1.1, 1.1, 2.8]:
		_curtain(x)
	var rear := Node3D.new()
	rear.name = "RearWainscotPanels"
	rear.position.z = -3.95
	add_child(rear)
	for center in [-3.1, -1.55, 0.0, 1.55, 3.1]:
		_box(rear, Vector3(1.43, 0.91, 0.025), Vector3(center, 0.69, 0.005), _wood)
		_frame(rear, center, 0.69, 1.49, 1.02, 0.026, _rail)
		_frame(rear, center, 0.69, 1.39, 0.91, 0.040, _trim)
	_box(rear, Vector3(7.85, 0.075, 0.095), Vector3(0, 1.33, 0.025), _rail)

	var table := room.get_node("Furniture/NegotiationTable") as Node3D
	_finish_table(table)
	for name in ["TreatyPaperA", "TreatyPaperB", "TreatyPaperC"]:
		var paper := room.get_node_or_null("Furniture/" + name) as Node3D
		if paper:
			paper.visible = false
	_table_documents()

func _frame(parent: Node3D, x: float, y: float, width: float, height: float, depth: float, mat: StandardMaterial3D) -> void:
	var rail := 0.027
	for sign_value in [-1.0, 1.0]:
		_box(parent, Vector3(rail, height, 0.025), Vector3(x+sign_value*(width-rail)*0.5, y, depth), mat)
		_box(parent, Vector3(width, rail, 0.025), Vector3(x, y+sign_value*(height-rail)*0.5, depth), mat)

func _curtain(x: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 24
	var rows := 28
	for row in range(rows):
		for col in range(columns):
			var a := _curtain_point(x, float(col)/columns, float(row)/rows)
			var b := _curtain_point(x, float(col+1)/columns, float(row)/rows)
			var c := _curtain_point(x, float(col+1)/columns, float(row+1)/rows)
			var d := _curtain_point(x, float(col)/columns, float(row+1)/rows)
			for point in [a, b, c, a, c, d]:
				surface.add_vertex(point)
	surface.generate_normals()
	var curtain := MeshInstance3D.new()
	curtain.name = "FoldedCurtain"
	curtain.mesh = surface.commit()
	curtain.material_override = _cloth
	add_child(curtain)
	_box(self, Vector3(0.18, 0.046, 0.10), Vector3(x, 2.05, -3.62), _trim)

func _curtain_point(x: float, u: float, v: float) -> Vector3:
	var y := 1.28 + v*2.35
	var gather := exp(-pow((y-2.05)/0.28, 2.0))
	var width := 0.33 - 0.18*gather
	var offset := signf(x)*0.045*gather
	var fold := sin(u*TAU*4.0) * (0.038-0.017*gather)
	return Vector3(x + offset + (u-0.5)*width, y + 0.012*cos(u*TAU*4.0)*(1.0-v), -3.69+fold)

func _finish_table(table: Node3D) -> void:
	for mesh_node in table.find_children("*", "MeshInstance3D", true, false):
		if mesh_node is MeshInstance3D and not str(mesh_node.name).to_lower().contains("bolt"):
			mesh_node.material_override = _rail
	# A shallow, rounded edge covers the original high-gloss tabletop.
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 96
	var radii := [0.0, 1.19, 1.218, 1.229, 1.229, 1.216]
	var heights := [0.857, 0.857, 0.855, 0.846, 0.809, 0.796]
	for row in range(radii.size()-1):
		for i in range(steps):
			var a := _table_point(radii[row], heights[row], TAU*float(i)/steps)
			var b := _table_point(radii[row], heights[row], TAU*float(i+1)/steps)
			var c := _table_point(radii[row+1], heights[row+1], TAU*float(i+1)/steps)
			var d := _table_point(radii[row+1], heights[row+1], TAU*float(i)/steps)
			for p in [a, b, c, a, c, d]:
				top.set_uv(Vector2(p.z/2.46+0.5, p.x/2.46+0.5))
				top.add_vertex(p)
	top.generate_normals()
	var cap := MeshInstance3D.new()
	cap.name = "WalnutTabletop"
	cap.mesh = top.commit()
	var top_material := _textured(WOOD, 0.68)
	top_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	cap.material_override = top_material
	add_child(cap)

func _table_point(radius: float, height: float, angle: float) -> Vector3:
	return Vector3(radius*cos(angle), height, radius*sin(angle))

func _table_documents() -> void:
	var paper := _solid(Color8(203, 188, 155), 0.97)
	var ink := _solid(Color8(100, 79, 56), 0.95)
	var document := Node3D.new()
	document.position = Vector3(0.0, 0.862, -0.02)
	document.rotation.y = 0.10
	add_child(document)
	_box(document, Vector3(0.23, 0.003, 0.29), Vector3.ZERO, paper)
	_box(document, Vector3(0.225, 0.002, 0.282), Vector3(0.006, 0.003, 0.004), paper)
	for i in range(6):
		_box(document, Vector3(0.14 if i < 4 else 0.09, 0.001, 0.002),
			Vector3(0.0, 0.005, -0.085+float(i)*0.028), ink)

func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: StandardMaterial3D) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = pos
	parent.add_child(instance)

func _solid(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat

func _textured(texture: Texture2D, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.roughness = roughness
	return mat
