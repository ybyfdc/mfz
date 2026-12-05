extends RefCounted
## Costume-only meshes attached to the shared employee rig.
## Front is -Z. No collision, gameplay state or external assets are created.
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}

static func build(skin_id: String, upper: Node3D, head: Node3D) -> Dictionary:
	var roots: Array[Node3D] = []
	var wobblers: Array[Node3D] = []
	if skin_id not in ["duck", "noodle"]:
		return {"roots": roots, "wobblers": wobblers}
	var body_root := _node(upper, "DuckFloatCostume" if skin_id == "duck" else "NoodleCupCostume", Vector3.ZERO)
	var head_root := _node(head, "DuckHoodCostume" if skin_id == "duck" else "NoodleHatCostume", Vector3.ZERO)
	roots.assign([body_root, head_root])
	if skin_id == "duck":
		_build_duck(body_root, head_root, wobblers)
	else:
		_build_noodle(body_root, head_root, wobblers)
	return {"roots": roots, "wobblers": wobblers}

static func _build_duck(body: Node3D, head: Node3D, wobblers: Array[Node3D]) -> void:
	var yellow := _mat(Color("f5c84a"))
	var light := _mat(Color("ffe385"))
	var orange := _mat(Color("ec8540"))
	var ink := _mat(Color("293842"))
	var blush := _mat(Color("ed9963"))
	# The hood surrounds the original mask without replacing its printed face.
	_part(head, "DuckHoodCrown", _sphere(0.38), yellow, Vector3(0, 0.325, 0.055), Vector3(1.0, 0.48, 0.80))
	for side: float in [-1.0, 1.0]:
		_part(head, "HoodSide" + str(side), _sphere(0.16), yellow,
			Vector3(side * 0.285, 0.04, 0.075), Vector3(0.50, 1.25, 0.85))
		_part(head, "HoodEye" + str(side), _sphere(0.033), ink,
			Vector3(side * 0.118, 0.392, -0.214), Vector3(0.85, 1.05, 0.48))
		_part(head, "HoodEyeGlint" + str(side), _sphere(0.009), light,
			Vector3(side * 0.118 - 0.007, 0.402, -0.232))
	_part(head, "HoodBill", _sphere(0.18), orange, Vector3(0.0, 0.287, -0.273), Vector3(1.10, 0.24, 0.95))
	_part(head, "BillSmile", _box(Vector3(0.135, 0.008, 0.015)), ink, Vector3(0.0, 0.279, -0.422))
	# A soft-looking, asymmetrical duck swim ring. Its extra head sits off-centre
	# so the ordinary gift bag remains readable in the carry pose.
	var buoy := _node(body, "WobblyDuckFloat", Vector3(0.0, 0.695, 0.035))
	_part(buoy, "SwimRing", _torus(0.29, 0.47), yellow, Vector3.ZERO, Vector3(1.0, 0.85, 1.0))
	for side: float in [-1.0, 1.0]:
		var wing := _part(buoy, "FloatWing" + str(side), _sphere(0.13), light,
			Vector3(side * 0.35, 0.035, 0.015), Vector3(0.95, 0.50, 1.45))
		wing.rotation.z = side * 0.16
	_part(buoy, "FloatDuckNeck", _sphere(0.115), yellow, Vector3(-0.295, 0.105, -0.225), Vector3(0.90, 1.45, 0.90))
	_part(buoy, "FloatDuckHead", _sphere(0.135), yellow, Vector3(-0.295, 0.218, -0.245), Vector3(0.90, 1.0, 0.88))
	_part(buoy, "FloatDuckBill", _sphere(0.12), orange, Vector3(-0.295, 0.19, -0.373), Vector3(0.95, 0.28, 0.95))
	for side: float in [-1.0, 1.0]:
		_part(buoy, "FloatEye" + str(side), _sphere(0.018), ink,
			Vector3(-0.295 + side * 0.051, 0.246, -0.350))
		_part(buoy, "FloatBlush" + str(side), _sphere(0.026), blush,
			Vector3(-0.295 + side * 0.088, 0.195, -0.330), Vector3(1.0, 0.50, 0.35))
	var tail := _part(buoy, "UpturnedDuckTail", _sphere(0.14), yellow,
		Vector3(0.08, 0.06, 0.36), Vector3(0.85, 0.65, 1.0))
	tail.rotation.x = -0.35
	wobblers.append(buoy)

static func _build_noodle(body: Node3D, head: Node3D, wobblers: Array[Node3D]) -> void:
	var cream := _mat(Color("f6e6b9"))
	var lid_cream := _mat(Color("fff4d0"))
	var red := _mat(Color("ce614c"))
	var red_dark := _mat(Color("98483e"))
	var noodle := _mat(Color("ecc75d"))
	var ink := _mat(Color("334443"))
	var metal := _mat(Color("526f73"), 0.47)
	var green := _mat(Color("75a37a"))
	# The cup stops below the shoulders; the original arms and collar stay free.
	var cup := _node(body, "InstantCupBody", Vector3(0.0, 0.865, 0.035))
	_part(cup, "PaperCup", _cylinder(0.375, 0.285, 0.50), cream, Vector3.ZERO)
	_part(cup, "CupTopRedBand", _cylinder(0.379, 0.366, 0.09), red, Vector3(0, 0.193, 0))
	_part(cup, "CupBottomRedBand", _cylinder(0.296, 0.281, 0.055), red, Vector3(0, -0.223, 0))
	_part(cup, "CupPaperRim", _torus(0.349, 0.384), lid_cream, Vector3(0, 0.249, 0))
	# A little crooked tie is printed on the package because the original tie
	# is inside the costume. This preserves the character's costume signature.
	var tie := _part(cup, "PrintedCrookedTie", _box(Vector3(0.055, 0.135, 0.012)), red_dark,
		Vector3(0.145, 0.025, -0.337))
	tie.rotation.z = -0.26
	_part(cup, "PrintedTieKnot", _box(Vector3(0.060, 0.045, 0.015)), red,
		Vector3(0.124, 0.111, -0.353), Vector3.ONE, Vector3(0, 0, -0.30))
	var label := Label3D.new()
	label.name = "CupJokeLabel"
	label.text = "加班泡面"
	label.font_size = 25
	label.pixel_size = 0.0037
	label.outline_size = 0
	label.modulate = Color("6f3f36")
	label.position = Vector3(-0.035, 0.015, -0.351)
	label.rotation.y = PI
	label.no_depth_test = false
	cup.add_child(label)
	# Printed noodle waves on the cup use short rounded strips.
	for row in range(3):
		for column in range(3):
			var strip := _part(cup, "NoodlePrint_%d_%d" % [row, column], _box(Vector3(0.065, 0.012, 0.012)),
				noodle, Vector3(-0.135 + float(column) * 0.065, -0.085 - float(row) * 0.027, -0.325))
			strip.rotation.z = 0.10 if column % 2 == 0 else -0.10
	# The hat is a bowl of noodles, a half-peeled lid and a bent fork.
	_part(head, "NoodleHatBase", _cylinder(0.34, 0.30, 0.12), red, Vector3(0, 0.332, 0.03))
	_part(head, "HatRim", _torus(0.30, 0.35), lid_cream, Vector3(0, 0.393, 0.03))
	for i in range(5):
		var loop := _part(head, "NoodleLoop_%d" % i, _torus(0.038, 0.065), noodle,
			Vector3(-0.18 + float(i) * 0.085, 0.403 + float(i % 2) * 0.015, -0.015 + float(i % 3) * 0.04),
			Vector3(1.0, 0.70, 1.0))
		loop.rotation.z = float(i - 2) * 0.08
	for side: float in [-1.0, 1.0]:
		var x: float = side * 0.245
		_beam(head, "HangingNoodleA" + str(side), Vector3(x, 0.38, -0.225), Vector3(x - side * 0.025, 0.23, -0.252), 0.012, noodle)
		_beam(head, "HangingNoodleB" + str(side), Vector3(x - side * 0.025, 0.23, -0.252), Vector3(x + side * 0.015, 0.12, -0.248), 0.012, noodle)
	var lid := _node(head, "HalfPeeledLid", Vector3(-0.08, 0.435, 0.045))
	lid.rotation = Vector3(0.13, 0.0, 0.70)
	var lid_paper := _mat(Color("fff4d0"), 0.83)
	lid_paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	_part(lid, "PeeledPaper", _half_disc(0.34), lid_paper, Vector3(-0.09, 0, 0))
	_part(lid, "LidRedStripe", _box(Vector3(0.25, 0.007, 0.075)), red, Vector3(-0.12, 0.007, -0.02))
	# A deliberately crooked, still attached fork. Its pivot is the only
	# noodle head wobbler; host code adds a small offset to this rest rotation.
	var fork := _node(head, "WobblyBentFork", Vector3(0.225, 0.32, 0.06))
	fork.rotation.z = -0.20
	_part(fork, "ForkHandle", _cylinder(0.014, 0.014, 0.255), metal, Vector3(0, 0.11, 0))
	_part(fork, "ForkShoulder", _box(Vector3(0.12, 0.025, 0.025)), metal, Vector3(0, 0.25, 0))
	for i in range(3):
		_part(fork, "ForkProng_%d" % i, _cylinder(0.008, 0.008, 0.105), metal,
			Vector3(-0.045 + float(i) * 0.045, 0.305, 0))
	_beam(fork, "ForkNoodleA", Vector3(0, 0.29, 0), Vector3(0.02, 0.18, -0.07), 0.012, noodle)
	_beam(fork, "ForkNoodleB", Vector3(0.02, 0.18, -0.07), Vector3(0.04, 0.08, -0.10), 0.012, noodle)
	_beam(fork, "ForkNoodleC", Vector3(0.04, 0.08, -0.10), Vector3(0.02, -0.015, -0.12), 0.012, noodle)
	_part(head, "Scallion", _box(Vector3(0.065, 0.035, 0.055)), green,
		Vector3(-0.04, 0.43, -0.065), Vector3.ONE, Vector3(0.0, 0.3, 0.1))
	wobblers.append(fork)

static func _node(parent: Node3D, node_name: String, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.position = at
	parent.add_child(root)
	return root

static func _part(parent: Node3D, node_name: String, shape: Mesh, mat: Material, at: Vector3,
		mesh_scale: Vector3 = Vector3.ONE, angles: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = node_name
	part.mesh = shape
	part.material_override = mat
	part.position = at
	part.scale = mesh_scale
	part.rotation = angles
	parent.add_child(part)
	return part

static func _beam(parent: Node3D, node_name: String, from: Vector3, to: Vector3, radius: float, mat: Material) -> void:
	var offset: Vector3 = to - from
	var part := _part(parent, node_name, _cylinder(radius, radius, offset.length()), mat, (from + to) * 0.5)
	part.quaternion = Quaternion(Vector3.UP, offset.normalized())

static func _mat(tint: Color, roughness: float = 0.84) -> StandardMaterial3D:
	var key: String = tint.to_html() + ":" + str(roughness)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = roughness
		_materials[key] = mat
	return _materials[key]

static func _box(size: Vector3) -> BoxMesh:
	var key: String = "box:" + str(size)
	if not _meshes.has(key):
		var shape := BoxMesh.new()
		shape.size = size
		_meshes[key] = shape
	return _meshes[key]

static func _sphere(radius: float) -> SphereMesh:
	var key: String = "sphere:" + str(radius)
	if not _meshes.has(key):
		var shape := SphereMesh.new()
		shape.radius = radius
		shape.height = radius * 2.0
		shape.radial_segments = 16
		shape.rings = 8
		_meshes[key] = shape
	return _meshes[key]

static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var key: String = "cylinder:" + str(Vector3(top, bottom, height))
	if not _meshes.has(key):
		var shape := CylinderMesh.new()
		shape.top_radius = top
		shape.bottom_radius = bottom
		shape.height = height
		shape.radial_segments = 18
		_meshes[key] = shape
	return _meshes[key]

static func _torus(inner: float, outer: float) -> TorusMesh:
	var key: String = "torus:" + str(Vector2(inner, outer))
	if not _meshes.has(key):
		var shape := TorusMesh.new()
		shape.inner_radius = inner
		shape.outer_radius = outer
		shape.rings = 24
		shape.ring_segments = 8
		_meshes[key] = shape
	return _meshes[key]

static func _half_disc(radius: float) -> ArrayMesh:
	var key: String = "half_disc:" + str(radius)
	if not _meshes.has(key):
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var indices := PackedInt32Array()
		vertices.append(Vector3.ZERO)
		normals.append(Vector3.UP)
		for i in range(17):
			var angle: float = PI * float(i) / 16.0
			vertices.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
			normals.append(Vector3.UP)
		for i in range(16):
			indices.append(0)
			indices.append(i + 2)
			indices.append(i + 1)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		var shape := ArrayMesh.new()
		shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_meshes[key] = shape
	return _meshes[key]

