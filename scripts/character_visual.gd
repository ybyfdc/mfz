extends Node3D
## The crooked-tie bean employee: one identical, deliberately wonky costume.
## Front -Z, soles Y = 0; shared geometry keeps a whole crowd inexpensive.

static var _shared_meshes: Dictionary = {}
static var _shared_materials: Dictionary = {}
const Skins = preload("res://scripts/skin_catalog.gd")
const Accessories = preload("res://scripts/skin_accessories.gd")

var _model_root: Node3D
var _upper_root: Node3D
var _head_root: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _left_elbow: Node3D
var _right_elbow: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _gift_bag: Node3D
var _phone_prop: MeshInstance3D
var _mic_prop: Node3D
var _pose: String = "idle"
var _carry_count: int = 0
var _first_person: bool = false
var _built: bool = false
var _clock: float = 0.0
var _walk_phase: float = 0.0
var _motion_weight: float = 0.0
var skin_id: String = Skins.selected_id
var _skin_parts: Dictionary = {}
var _skin_angles: Dictionary = {}


func _ready() -> void:
	_build_employee()
	_built = true
	set_skin(skin_id)
	_apply_visibility()
	animate_motion(0.0, 0.0)


func animate_motion(speed: float, delta: float) -> void:
	if not _built:
		return
	var safe_delta: float = clampf(delta, 0.0, 0.1)
	_clock += safe_delta
	var pace: float = clampf(absf(speed) / 2.3, 0.0, 1.5)
	var smoothing: float = minf(safe_delta * 13.0, 1.0)
	_motion_weight = lerpf(_motion_weight, minf(pace, 1.0), smoothing)
	_walk_phase += safe_delta * 9.0 * pace
	var stride: float = sin(_walk_phase) * 0.46 * _motion_weight
	_upper_root.rotation.x = lerpf(_upper_root.rotation.x, 0.0, smoothing)
	_model_root.rotation.z = lerpf(_model_root.rotation.z, 0.0, smoothing)
	_left_leg.rotation.x = stride
	_right_leg.rotation.x = -stride
	_upper_root.position.y = absf(sin(_walk_phase)) * 0.032 * _motion_weight
	_upper_root.position.y += sin(_clock * 2.0) * 0.004 * (1.0 - _motion_weight)
	_upper_root.rotation.z = sin(_walk_phase) * 0.032 * _motion_weight
	_head_root.rotation.z = -0.12 + sin(_clock * 1.6) * 0.016
	_head_root.rotation.y = sin(_clock * 1.1) * 0.018 * (1.0 - _motion_weight)
	var active_pose: String = _pose
	if active_pose == "idle" and _carry_count > 0:
		active_pose = "carry"
	var left_angles: Vector3 = Vector3(-stride * 0.73, 0.0, 0.075)
	var right_angles: Vector3 = Vector3(stride * 0.73, 0.0, -0.075)
	var left_bend: float = 0.10 + absf(stride) * 0.15
	var right_bend: float = left_bend
	match active_pose:
		"carry":
			left_angles = Vector3(0.44, -0.05, 0.36)
			right_angles = Vector3(0.44, 0.05, -0.36)
			left_bend = 1.20
			right_bend = 1.20
		"clap":
			var close_amount: float = sin(_clock * 11.5) * 0.5 + 0.5
			var clap_angle: float = lerpf(0.25, 0.72, close_amount)
			left_angles = Vector3(0.58, -0.08, clap_angle)
			right_angles = Vector3(0.58, 0.08, -clap_angle)
			left_bend = 1.12
			right_bend = 1.12
		"interact":
			left_angles = Vector3(0.08, 0.0, 0.09)
			right_angles = Vector3(0.73 + sin(_clock * 7.0) * 0.08, 0.0, -0.12)
			left_bend = 0.17
			right_bend = 0.65 + sin(_clock * 7.0 + 0.5) * 0.10
		"phone":
			right_angles = Vector3(0.8, 0.0, -0.25)
			right_bend = 1.3
			_head_root.rotation.x = 0.22
		"tie":
			right_angles = Vector3(0.45, 0.0, -0.42)
			right_bend = 1.6 + sin(_clock * 8.0) * 0.15
		"shrug":
			left_angles = Vector3(0.15, 0.0, 0.85)
			right_angles = Vector3(0.15, 0.0, -0.85)
			left_bend = 1.0
			right_bend = 1.0
		"dance":
			left_angles = Vector3(0.1, 0.0, 0.8 + sin(_clock * 6.0) * 0.3)
			right_angles = Vector3(0.1, 0.0, -0.8 + sin(_clock * 6.0) * 0.3)
			_upper_root.rotation.z = sin(_clock * 6.0) * 0.16
			_left_leg.rotation.x = sin(_clock * 6.0) * 0.4
			_right_leg.rotation.x = -sin(_clock * 6.0) * 0.4
		"sneeze":
			right_angles = Vector3(0.9, 0.0, -0.35)
			right_bend = 1.8
			_upper_root.rotation.x = -0.2 + sin(_clock * 8.0) * 0.1
		"sing":
			right_angles = Vector3(0.8, 0.0, -0.30)
			right_bend = 1.7
			left_angles = Vector3(0.3, 0.0, 0.6)
			_upper_root.rotation.z = sin(_clock * 4.0) * 0.09
		"kick":
			_right_leg.rotation.x = 1.1
			_upper_root.rotation.x = -0.18
		"hurt":
			_upper_root.rotation.x = -0.3
			left_angles = Vector3(0.4, 0.0, 0.7)
			right_angles = Vector3(0.4, 0.0, -0.7)
		"guard":
			left_angles = Vector3(0.8, 0.0, 0.4)
			right_angles = Vector3(0.8, 0.0, -0.4)
			left_bend = 1.4
			right_bend = 1.4
		"down":
			_model_root.rotation.z = 1.25
			_upper_root.rotation.x = -0.3
	if active_pose != "phone":
		_head_root.rotation.x = lerpf(_head_root.rotation.x, 0.0, smoothing)
	# Positive X rotates a downward arm toward the character's -Z front.
	_left_arm.rotation = _left_arm.rotation.lerp(left_angles, smoothing)
	_right_arm.rotation = _right_arm.rotation.lerp(right_angles, smoothing)
	_left_elbow.rotation.x = lerpf(_left_elbow.rotation.x, left_bend, smoothing)
	_right_elbow.rotation.x = lerpf(_right_elbow.rotation.x, right_bend, smoothing)
	_gift_bag.rotation.z = sin(_walk_phase) * 0.026 * _motion_weight
	_gift_bag.rotation.x = sin(_walk_phase * 2.0) * 0.018 * _motion_weight
	if _skin_parts.has(skin_id):
		var wobble: float = sin(_clock * (6.0 if active_pose == "dance" else 3.5))
		var strength: float = 0.11 if active_pose == "dance" else (0.045 + _motion_weight * 0.045)
		for part: Node3D in _skin_parts[skin_id]["wobblers"]:
			var rest: Vector3 = _skin_angles[part.get_instance_id()]
			part.rotation = rest + Vector3(wobble * strength * 0.6, 0.0, wobble * strength)

func set_skin(id: String) -> bool:
	if not Skins.valid(id):
		return false
	skin_id = id
	if not _built:
		return true
	if id != "classic" and not _skin_parts.has(id):
		var parts: Dictionary = Accessories.build(id, _upper_root, _head_root)
		_skin_parts[id] = parts
		for part: Node3D in parts["wobblers"]:
			_skin_angles[part.get_instance_id()] = part.rotation
	for key in _skin_parts:
		for root: Node3D in _skin_parts[key]["roots"]:
			root.visible = key == id
	return true


func set_pose(pose: String) -> void:
	_pose = pose if pose in ["idle", "carry", "clap", "interact", "phone", "tie", "shrug", "dance", "sneeze", "sing", "kick", "hurt", "guard", "down"] else "idle"
	if _built:
		_phone_prop.visible = _pose == "phone"
		_mic_prop.visible = _pose == "sing"


func set_carry_count(count: int) -> void:
	_carry_count = maxi(count, 0)
	_apply_visibility()


func set_first_person(enabled: bool) -> void:
	_first_person = enabled
	_apply_visibility()


func _apply_visibility() -> void:
	if not _built:
		return
	_model_root.visible = not _first_person
	_gift_bag.visible = _carry_count > 0


func _build_employee() -> void:
	var suit: StandardMaterial3D = _material(Color("455d70"))
	var lapel: StandardMaterial3D = _material(Color("72938f"))
	var trousers: StandardMaterial3D = _material(Color("303c53"))
	var seam: StandardMaterial3D = _material(Color("24313f"))
	var face: StandardMaterial3D = _material(Color("ffe4ab"))
	var gloves: StandardMaterial3D = _material(Color("fff3d0"))
	var shirt: StandardMaterial3D = _material(Color("fff7df"))
	var gold: StandardMaterial3D = _material(Color("f5c65b"))
	var ink: StandardMaterial3D = _material(Color("293342"))
	var shoe: StandardMaterial3D = _material(Color("31465b"), 0.78)
	var sole: StandardMaterial3D = _material(Color("eab65a"))
	var cheeks: StandardMaterial3D = _material(Color("ec9071"))
	var tie: StandardMaterial3D = _material(Color("f27650"))
	var bag_material: StandardMaterial3D = _material(Color("ed815a"))
	var bag_side: StandardMaterial3D = _material(Color("bb654a"))
	_model_root = _node(self, "EmployeeCostume", Vector3.ZERO)
	_upper_root = _node(_model_root, "UpperBody", Vector3.ZERO)
	# A squat pear-shaped jacket and tiny legs make the silhouette readable at range.
	_mesh(_upper_root, "TailoredJacket", _trapezoid_jacket(), Vector3(0.0, 0.94, 0.0), suit)
	_mesh(_upper_root, "JacketHem", _chamfered_box(Vector3(0.59, 0.055, 0.37), 0.060), Vector3(0.0, 0.655, 0.0), suit)
	_mesh(_upper_root, "ShirtFront", _flat_shape(PackedVector2Array([Vector2(-0.13, 0.16), Vector2(0.13, 0.16), Vector2(0.06, -0.16), Vector2(-0.06, -0.16)]), 0.022), Vector3(0.0, 1.075, -0.185), shirt)
	for side: float in [-1.0, 1.0]:
		var side_name: String = "Left" if side < 0.0 else "Right"
		_mesh(_upper_root, side_name + "Lapel", _box(Vector3(0.104, 0.29, 0.026)), Vector3(side * 0.119, 1.09, -0.190), lapel, Vector3.ONE, Vector3(0.0, 0.0, side * 0.39))
		_mesh(_upper_root, side_name + "Collar", _box(Vector3(0.09, 0.07, 0.030)), Vector3(side * 0.063, 1.221, -0.185), shirt, Vector3.ONE, Vector3(0.0, 0.0, side * 0.42))
	# The oversized diagonal tie almost reaches the knees: the costume's signature.
	_mesh(_upper_root, "TieKnot", _chamfered_box(Vector3(0.082, 0.080, 0.040), 0.014), Vector3(-0.047, 1.185, -0.222), tie, Vector3.ONE, Vector3(0.0, 0.0, 0.64))
	_mesh(_upper_root, "SilkTie", _flat_shape(PackedVector2Array([Vector2(-0.045, 0.29), Vector2(0.045, 0.29), Vector2(0.073, -0.20), Vector2(0.0, -0.30), Vector2(-0.073, -0.20)]), 0.028), Vector3(0.0, 0.89, -0.220), tie, Vector3.ONE, Vector3(0.0, 0.0, 0.16))
	_mesh(_upper_root, "TieStripe", _box(Vector3(0.09, 0.035, 0.008)), Vector3(0.028, 0.728, -0.239), gold, Vector3.ONE, Vector3(0.0, 0.0, -0.20))
	_mesh(_upper_root, "BreastPocket", _box(Vector3(0.108, 0.021, 0.026)), Vector3(-0.184, 0.96, -0.195), seam, Vector3.ONE, Vector3(0.0, 0.0, -0.12))
	_mesh(_upper_root, "PocketSquare", _box(Vector3(0.052, 0.057, 0.018)), Vector3(-0.184, 0.990, -0.200), shirt, Vector3.ONE, Vector3(0.0, 0.0, -0.30))
	_mesh(_upper_root, "EmployeeBadge", _chamfered_box(Vector3(0.11, 0.080, 0.023), 0.011), Vector3(0.183, 1.106, -0.186), gold, Vector3.ONE, Vector3(0.0, 0.0, 0.12))
	_mesh(_upper_root, "BadgeInk", _box(Vector3(0.061, 0.013, 0.009)), Vector3(0.183, 1.107, -0.202), ink, Vector3.ONE, Vector3(0.0, 0.0, 0.12))
	for button_index: int in range(2):
		_mesh(_upper_root, "BrassButton%d" % button_index, _cylinder(0.022, 0.022, 0.012), Vector3(-0.073, 0.846 - float(button_index) * 0.111, -0.199), gold, Vector3.ONE, Vector3(PI * 0.5, 0.0, 0.0))
	_mesh(_upper_root, "Neck", _cylinder(0.074, 0.081, 0.15), Vector3(0.0, 1.276, 0.0), face)
	_head_root = _node(_upper_root, "SmilingHead", Vector3(0.0, 1.540, -0.006))
	# A softly bevelled block with mismatched printed features, not a human face.
	_mesh(_head_root, "SoftHead", _chamfered_box(Vector3(0.58, 0.62, 0.40), 0.088), Vector3.ZERO, face)
	_mesh(_head_root, "MaskBackSeam", _box(Vector3(0.45, 0.027, 0.012)), Vector3(0.0, 0.040, 0.204), gold, Vector3.ONE, Vector3(0.0, 0.0, 0.08))
	_mesh(_head_root, "LeftEye", _chamfered_box(Vector3(0.057, 0.103, 0.020), 0.009), Vector3(-0.117, 0.060, -0.210), ink, Vector3.ONE, Vector3(0.0, 0.0, -0.08))
	_mesh(_head_root, "RightEye", _cylinder(0.036, 0.036, 0.022), Vector3(0.124, 0.020, -0.211), ink, Vector3.ONE, Vector3(PI * 0.5, 0.0, 0.0))
	_mesh(_head_root, "LeftEyebrow", _box(Vector3(0.110, 0.025, 0.021)), Vector3(-0.119, 0.167, -0.210), ink, Vector3.ONE, Vector3(0.0, 0.0, 0.20))
	_mesh(_head_root, "RightEyebrow", _box(Vector3(0.101, 0.025, 0.021)), Vector3(0.127, 0.139, -0.211), ink, Vector3.ONE, Vector3(0.0, 0.0, -0.31))
	_mesh(_head_root, "LeftRosyCheek", _chamfered_box(Vector3(0.097, 0.041, 0.014), 0.009), Vector3(-0.184, -0.070, -0.209), cheeks, Vector3.ONE, Vector3(0.0, 0.0, -0.10))
	_mesh(_head_root, "RightRosyCheek", _chamfered_box(Vector3(0.083, 0.049, 0.014), 0.008), Vector3(0.186, -0.098, -0.209), cheeks, Vector3.ONE, Vector3(0.0, 0.0, 0.14))
	_mesh(_head_root, "LongWonkNose", _cylinder(0.019, 0.063, 0.235), Vector3(-0.023, -0.018, -0.319), gold, Vector3.ONE, Vector3(-PI * 0.5, -0.11, -0.07))
	_mesh(_head_root, "FriendlySmile", _box(Vector3(0.150, 0.024, 0.020)), Vector3(0.027, -0.173, -0.211), ink, Vector3.ONE, Vector3(0.0, 0.0, -0.11))
	_mesh(_head_root, "SmileCorner", _box(Vector3(0.023, 0.052, 0.020)), Vector3(0.102, -0.149, -0.211), ink, Vector3.ONE, Vector3(0.0, 0.0, -0.11))
	_mesh(_head_root, "FoldedCorner", _flat_shape(PackedVector2Array([Vector2(-0.073, 0.057), Vector2(0.073, 0.057), Vector2(0.073, -0.057)]), 0.018), Vector3(0.197, 0.249, -0.210), shirt)
	_left_arm = _build_arm(_upper_root, "LeftArm", -1.0, suit, shirt, gloves, gold)
	_right_arm = _build_arm(_upper_root, "RightArm", 1.0, suit, shirt, gloves, gold)
	_left_elbow = _left_arm.get_node("Elbow") as Node3D
	_right_elbow = _right_arm.get_node("Elbow") as Node3D
	_phone_prop = _mesh(_right_elbow, "Phone", _box(Vector3(0.10, 0.16, 0.025)), Vector3(0.0, -0.28, -0.09), ink)
	_phone_prop.visible = false
	_mic_prop = _node(_right_elbow, "SingingMicrophone", Vector3(0.0, -0.30, -0.08))
	_mesh(_mic_prop, "Handle", _cylinder(0.027, 0.027, 0.18), Vector3.ZERO, ink)
	_mesh(_mic_prop, "Head", _sphere(0.052), Vector3(0.0, 0.12, 0.0), gold)
	_mic_prop.visible = false
	_left_leg = _build_leg(_model_root, "LeftLeg", -0.152, trousers, seam, shoe, sole, lapel)
	_right_leg = _build_leg(_model_root, "RightLeg", 0.152, trousers, seam, shoe, sole, lapel)
	_mesh(_model_root, "Waist", _chamfered_box(Vector3(0.46, 0.13, 0.28), 0.025), Vector3(0.0, 0.610, 0.0), trousers)
	# A too-large lunch bag, held in front; hands meet its handles in the carry pose.
	_gift_bag = _node(_upper_root, "GiftBag", Vector3(0.0, 0.835, -0.405))
	_mesh(_gift_bag, "PaperBag", _chamfered_box(Vector3(0.36, 0.325, 0.205), 0.028), Vector3.ZERO, bag_material, Vector3.ONE, Vector3(0.0, 0.0, -0.045))
	for side: float in [-1.0, 1.0]:
		_mesh(_gift_bag, "SideFold" + str(side), _box(Vector3(0.012, 0.270, 0.125)), Vector3(side * 0.172, -0.008, 0.013), bag_side)
	_mesh(_gift_bag, "FoldedRim", _chamfered_box(Vector3(0.368, 0.037, 0.211), 0.028), Vector3(0.0, 0.149, 0.0), gold)
	_mesh(_gift_bag, "CreamRibbon", _box(Vector3(0.061, 0.327, 0.009)), Vector3(-0.035, -0.002, -0.110), shirt, Vector3.ONE, Vector3(0.0, 0.0, 0.045))
	_mesh(_gift_bag, "GoldSeal", _cylinder(0.055, 0.055, 0.012), Vector3(0.053, 0.010, -0.116), gold, Vector3.ONE, Vector3(PI * 0.5, 0.0, 0.0))
	_mesh(_gift_bag, "SealSmile", _box(Vector3(0.039, 0.010, 0.008)), Vector3(0.054, 0.005, -0.125), ink, Vector3.ONE, Vector3(0.0, 0.0, -0.18))
	for handle_z: float in [-0.065, 0.065]:
		_mesh(_gift_bag, "RopeHandle" + str(handle_z), _bag_handle(), Vector3(0.0, 0.177, handle_z), shirt, Vector3(1.25, 1.0, 1.20), Vector3(PI * 0.5, 0.0, 0.0))


func _build_arm(parent: Node3D, arm_name: String, side: float, suit: Material, cuff: Material, glove: Material, button: Material) -> Node3D:
	var arm: Node3D = _node(parent, arm_name, Vector3(side * 0.283, 1.192, 0.0))
	_mesh(arm, "UpperSleeve", _capsule(0.072, 0.265), Vector3(0.0, -0.095, 0.0), suit)
	var elbow: Node3D = _node(arm, "Elbow", Vector3(0.0, -0.205, 0.0))
	_mesh(elbow, "LowerSleeve", _capsule(0.063, 0.235), Vector3(0.0, -0.090, 0.0), suit)
	_mesh(elbow, "ShirtCuff", _cylinder(0.066, 0.066, 0.048), Vector3(0.0, -0.185, 0.0), cuff)
	_mesh(elbow, "CuffButton", _sphere(0.014), Vector3(side * 0.059, -0.181, -0.020), button)
	_mesh(elbow, "Mitten", _chamfered_box(Vector3(0.145, 0.157, 0.126), 0.036), Vector3(0.0, -0.254, -0.012), glove)
	_mesh(elbow, "Thumb", _sphere(0.033), Vector3(-side * 0.060, -0.238, -0.042), glove, Vector3(0.95, 1.17, 0.92))
	_mesh(elbow, "GloveCrease", _box(Vector3(0.066, 0.010, 0.007)), Vector3(0.0, -0.280, -0.079), button)
	return arm


func _build_leg(parent: Node3D, leg_name: String, x: float, trouser: Material, seam: Material, shoe: Material, sole: Material, stitch: Material) -> Node3D:
	var leg: Node3D = _node(parent, leg_name, Vector3(x, 0.610, 0.0))
	_mesh(leg, "TaperedTrouser", _cylinder(0.090, 0.070, 0.405), Vector3(0.0, -0.205, 0.0), trouser)
	_mesh(leg, "PressedCrease", _box(Vector3(0.010, 0.310, 0.008)), Vector3(0.0, -0.223, -0.077), seam)
	_mesh(leg, "TrouserCuff", _cylinder(0.075, 0.075, 0.041), Vector3(0.0, -0.403, 0.0), trouser)
	_mesh(leg, "OddSock", _cylinder(0.059, 0.059, 0.110), Vector3(0.0, -0.458, 0.0), stitch)
	_mesh(leg, "RubberSole", _chamfered_box(Vector3(0.235, 0.033, 0.407), 0.048), Vector3(0.0, -0.5935, -0.085), sole)
	_mesh(leg, "LeatherShoe", _chamfered_box(Vector3(0.225, 0.094, 0.395), 0.050), Vector3(0.0, -0.547, -0.085), shoe)
	_mesh(leg, "VampSeam", _box(Vector3(0.136, 0.010, 0.015)), Vector3(0.0, -0.495, -0.066), stitch)
	return leg


func _node(parent: Node3D, node_name: String, at: Vector3) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = node_name
	node.position = at
	parent.add_child(node)
	return node


func _mesh(parent: Node3D, mesh_name: String, geometry: Mesh, at: Vector3, material: Material, mesh_scale: Vector3 = Vector3.ONE, angles: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = geometry
	instance.material_override = material
	instance.position = at
	instance.scale = mesh_scale
	instance.rotation = angles
	parent.add_child(instance)
	return instance


func _material(color: Color, roughness: float = 0.86) -> StandardMaterial3D:
	var cache_key: String = color.to_html() + ":" + str(roughness)
	if _shared_materials.has(cache_key):
		return _shared_materials[cache_key]
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	_shared_materials[cache_key] = material
	return material


func _box(size: Vector3) -> BoxMesh:
	var key: String = "box:" + str(size)
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var primitive: BoxMesh = BoxMesh.new()
	primitive.size = size
	_shared_meshes[key] = primitive
	return primitive


func _sphere(radius: float) -> SphereMesh:
	var key: String = "sphere:" + str(radius)
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var primitive: SphereMesh = SphereMesh.new()
	primitive.radius = radius
	primitive.height = radius * 2.0
	primitive.radial_segments = 14
	primitive.rings = 8
	_shared_meshes[key] = primitive
	return primitive


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var key: String = "capsule:" + str(radius) + ":" + str(height)
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var primitive: CapsuleMesh = CapsuleMesh.new()
	primitive.radius = radius
	primitive.height = height
	primitive.radial_segments = 10
	primitive.rings = 4
	_shared_meshes[key] = primitive
	return primitive


func _cylinder(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var key: String = "cylinder:" + str(top_radius) + ":" + str(bottom_radius) + ":" + str(height)
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var primitive: CylinderMesh = CylinderMesh.new()
	primitive.top_radius = top_radius
	primitive.bottom_radius = bottom_radius
	primitive.height = height
	primitive.radial_segments = 12
	_shared_meshes[key] = primitive
	return primitive


func _chamfered_box(size: Vector3, bevel: float) -> ArrayMesh:
	var key: String = "chamfer:" + str(size) + ":" + str(bevel)
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var hx: float = size.x * 0.5
	var hz: float = size.z * 0.5
	var hy: float = size.y * 0.5
	var b: float = minf(bevel, minf(hx, hz) * 0.8)
	var outline: Array[Vector2] = [Vector2(-hx + b, -hz), Vector2(hx - b, -hz), Vector2(hx, -hz + b), Vector2(hx, hz - b), Vector2(hx - b, hz), Vector2(-hx + b, hz), Vector2(-hx, hz - b), Vector2(-hx, -hz + b)]
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	for index: int in range(8):
		var a: Vector2 = outline[index]
		var next: Vector2 = outline[(index + 1) % 8]
		var normal: Vector3 = Vector3(next.y - a.y, 0.0, -(next.x - a.x)).normalized()
		_append_quad(vertices, normals, Vector3(a.x, -hy, a.y), Vector3(next.x, -hy, next.y), Vector3(next.x, hy, next.y), Vector3(a.x, hy, a.y), normal)
		_append_triangle(vertices, normals, Vector3(0.0, hy, 0.0), Vector3(a.x, hy, a.y), Vector3(next.x, hy, next.y), Vector3.UP)
		_append_triangle(vertices, normals, Vector3(0.0, -hy, 0.0), Vector3(next.x, -hy, next.y), Vector3(a.x, -hy, a.y), Vector3.DOWN)
	var geometry: ArrayMesh = _array_mesh(vertices, normals)
	_shared_meshes[key] = geometry
	return geometry


func _trapezoid_jacket() -> ArrayMesh:
	if _shared_meshes.has("bean_jacket"):
		return _shared_meshes["bean_jacket"]
	var bottom: PackedVector3Array = PackedVector3Array()
	var top: PackedVector3Array = PackedVector3Array()
	var outline: PackedVector2Array = PackedVector2Array([Vector2(-1.0, -0.67), Vector2(-0.67, -1.0), Vector2(0.67, -1.0), Vector2(1.0, -0.67), Vector2(1.0, 0.67), Vector2(0.67, 1.0), Vector2(-0.67, 1.0), Vector2(-1.0, 0.67)])
	for point: Vector2 in outline:
		bottom.append(Vector3(point.x * 0.30, -0.30, point.y * 0.19))
		top.append(Vector3(point.x * 0.235, 0.30, point.y * 0.15))
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	for index: int in range(8):
		var next: int = (index + 1) % 8
		var normal: Vector3 = (top[next] - bottom[index]).cross(bottom[next] - bottom[index]).normalized()
		_append_quad(vertices, normals, bottom[index], bottom[next], top[next], top[index], normal)
		_append_triangle(vertices, normals, Vector3(0.0, 0.30, 0.0), top[index], top[next], Vector3.UP)
		_append_triangle(vertices, normals, Vector3(0.0, -0.30, 0.0), bottom[next], bottom[index], Vector3.DOWN)
	var geometry: ArrayMesh = _array_mesh(vertices, normals)
	_shared_meshes["bean_jacket"] = geometry
	return geometry


func _flat_shape(outline: PackedVector2Array, depth: float) -> ArrayMesh:
	var key: String = "flat_shape:" + str(outline) + ":" + str(depth)
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var points: PackedVector2Array = outline.duplicate()
	var signed_area: float = 0.0
	for index: int in range(points.size()):
		var next: Vector2 = points[(index + 1) % points.size()]
		signed_area += points[index].x * next.y - next.x * points[index].y
	if signed_area < 0.0:
		points.reverse()
	var center: Vector2 = Vector2.ZERO
	for point: Vector2 in points:
		center += point
	center /= float(points.size())
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var half_depth: float = depth * 0.5
	for index: int in range(points.size()):
		var a: Vector2 = points[index]
		var b: Vector2 = points[(index + 1) % points.size()]
		var a_front: Vector3 = Vector3(a.x, a.y, -half_depth)
		var b_front: Vector3 = Vector3(b.x, b.y, -half_depth)
		var a_back: Vector3 = Vector3(a.x, a.y, half_depth)
		var b_back: Vector3 = Vector3(b.x, b.y, half_depth)
		_append_triangle(vertices, normals, Vector3(center.x, center.y, -half_depth), a_front, b_front, Vector3.FORWARD)
		_append_triangle(vertices, normals, Vector3(center.x, center.y, half_depth), b_back, a_back, Vector3.BACK)
		var edge: Vector2 = (b - a).normalized()
		_append_quad(vertices, normals, a_front, a_back, b_back, b_front, Vector3(edge.y, -edge.x, 0.0))
	var geometry: ArrayMesh = _array_mesh(vertices, normals)
	_shared_meshes[key] = geometry
	return geometry


func _bag_handle() -> TorusMesh:
	if _shared_meshes.has("bag_handle"):
		return _shared_meshes["bag_handle"]
	var handle: TorusMesh = TorusMesh.new()
	handle.inner_radius = 0.052
	handle.outer_radius = 0.063
	handle.rings = 14
	handle.ring_segments = 5
	_shared_meshes["bag_handle"] = handle
	return handle


func _append_triangle(vertices: PackedVector3Array, normals: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	vertices.append_array(PackedVector3Array([a, b, c]))
	normals.append_array(PackedVector3Array([normal, normal, normal]))


func _append_quad(vertices: PackedVector3Array, normals: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_append_triangle(vertices, normals, a, b, c, normal)
	_append_triangle(vertices, normals, a, c, d, normal)


func _array_mesh(vertices: PackedVector3Array, normals: PackedVector3Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var geometry: ArrayMesh = ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return geometry
