extends CharacterBody3D
## Input is owned by the game root. This actor only receives movement intent.

const CharacterVisual = preload("res://scripts/character_visual.gd")
const Skins = preload("res://scripts/skin_catalog.gd")
const WALK_SPEED: float = 2.3
const LOOK_SENSITIVITY: float = 0.0025
const PATH_ARRIVAL_DISTANCE: float = 0.19

var is_player: bool = false
var remote_controlled: bool = false
var active: bool = false
var move_intent: Vector2 = Vector2.ZERO
var bag_count: int = 0
var first_person: bool = false
var skin_id: String = Skins.selected_id
var crowd: Array[Node3D] = []
var health: int = 100
var out_of_round: bool = false
var guarding: bool = false
var stagger_time: float = 0.0
var reaction_time: float = 0.0
var reaction_pose: String = "idle"
var recoil := Vector3.ZERO
var suspicion: float = 0.0
var exposed_time: float = 0.0
var exposure_grace: float = 0.0
var _exposure_active: bool = false
var _exposure_ring: MeshInstance3D
var _exposure_tag: Label3D
var _exposure_overlay: StandardMaterial3D

var _visual: CharacterVisual
var _path: Array[Vector3] = []
var _path_index: int = 0
var _pitch: float = -0.16
var _pose: String = "idle"
var _gravity: float = 9.8
var _look_pivot: Node3D
var _spring_arm: SpringArm3D
var _first_camera: Camera3D
var _third_camera: Camera3D
var _fp_root: Node3D
var _fp_left: Node3D
var _fp_right: Node3D
var _fp_bag: Node3D
var _fp_mic: Node3D
var _fp_skin_groups: Dictionary = {}
var _motion_clock: float = 0.0
var _steer_clock: float = 0.0
var _steer_direction := Vector3.ZERO
var _shortcut_clock: float = 0.0


func _ready() -> void:
	add_to_group("actors")
	collision_layer = 2
	collision_mask = 3
	floor_snap_length = 0.25
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.33
	capsule.height = 1.85
	var body_shape: CollisionShape3D = CollisionShape3D.new()
	body_shape.name = "BodyCollision"
	body_shape.shape = capsule
	body_shape.position.y = 0.925
	add_child(body_shape)
	_visual = CharacterVisual.new()
	_visual.name = "EmployeeVisual"
	add_child(_visual)
	_visual.set_skin(skin_id)
	_visual.set_carry_count(bag_count)
	_visual.set_pose(_pose)
	if is_player:
		_create_cameras()
	_apply_view()


func _physics_process(delta: float) -> void:
	stagger_time = maxf(0.0, stagger_time - delta)
	reaction_time = maxf(0.0, reaction_time - delta)
	recoil = recoil.move_toward(Vector3.ZERO, delta * 9.0)
	_steer_clock = maxf(0.0, _steer_clock - delta)
	_shortcut_clock = maxf(0.0, _shortcut_clock - delta)
	# Setting is_player before add_child is preferred, but delayed setup works.
	if is_player and not is_instance_valid(_look_pivot):
		_create_cameras()
		_apply_view()
	var direction: Vector3 = Vector3.ZERO
	if active and not out_of_round and stagger_time <= 0.0:
		if is_player or remote_controlled:
			# Input.get_vector(left, right, forward, backward) gives -Y forward.
			var intent: Vector2 = move_intent.limit_length(1.0)
			direction = Basis(Vector3.UP, rotation.y) * Vector3(intent.x, 0.0, intent.y)
		else:
			direction = _path_direction()
			if direction.length_squared() > 0.001:
				var target_yaw: float = atan2(-direction.x, -direction.z)
				rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 8.0, 1.0))
	var pace: float = 0.45 if guarding else 1.0
	velocity.x = direction.x * WALK_SPEED * pace + recoil.x
	velocity.z = direction.z * WALK_SPEED * pace + recoil.z
	if is_on_floor():
		velocity.y = -0.1
	else:
		velocity.y -= _gravity * delta
	move_and_slide()
	if is_instance_valid(_visual) and not (is_player and first_person):
		var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
		_visual.animate_motion(horizontal_speed, delta)
	if is_player and first_person and is_instance_valid(_fp_root):
		_animate_first_person(delta)


func follow_path(points: Array[Vector3]) -> void:
	_path.clear()
	for point: Vector3 in points:
		_path.append(point)
	_path_index = 0
	_steer_clock = 0.0
	_shortcut_clock = 0.0

func stop_path() -> void:
	_path.clear()
	_path_index = 0
	velocity.x = 0.0
	velocity.z = 0.0


func path_finished() -> bool:
	return _path_index >= _path.size()


func look(relative: Vector2) -> void:
	if not is_player:
		return
	rotation.y -= relative.x * LOOK_SENSITIVITY
	_pitch = clampf(_pitch - relative.y * LOOK_SENSITIVITY, -1.05, 0.80)
	if is_instance_valid(_look_pivot):
		_look_pivot.rotation.x = _pitch


func toggle_view() -> void:
	if not is_player:
		return
	first_person = not first_person
	if not is_instance_valid(_look_pivot) and is_inside_tree():
		_create_cameras()
	_apply_view()
	if is_instance_valid(_exposure_tag):
		_exposure_tag.visible = _exposure_active and not first_person

func set_exposure_state(seconds: float, suspicion_value: float = 0.0) -> void:
	exposed_time=clampf(seconds,0.0,12.0)
	suspicion=clampf(suspicion_value,0.0,100.0)
	var active: bool=exposed_time>0.0 and not out_of_round and health>0
	if active==_exposure_active:
		return
	_exposure_active=active
	if active and not is_instance_valid(_exposure_ring):
		_exposure_overlay=StandardMaterial3D.new()
		_exposure_overlay.albedo_color=Color(1.0,0.035,0.02,0.72)
		_exposure_overlay.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_exposure_overlay.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_exposure_ring=MeshInstance3D.new()
		_exposure_ring.name="ExposureRing"
		var torus:=TorusMesh.new()
		torus.inner_radius=0.50
		torus.outer_radius=0.65
		torus.rings=20
		torus.ring_segments=6
		_exposure_ring.mesh=torus
		_exposure_ring.position.y=0.07
		var red:=StandardMaterial3D.new()
		red.albedo_color=Color("ff3020")
		red.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_exposure_ring.material_override=red
		add_child(_exposure_ring)
		_exposure_tag=Label3D.new()
		_exposure_tag.name="ExposureTag"
		_exposure_tag.text="露馅！"
		_exposure_tag.position.y=2.5
		_exposure_tag.font=preload("res://scripts/ui_style.gd").body_font(true)
		_exposure_tag.font_size=42
		_exposure_tag.pixel_size=0.005
		_exposure_tag.modulate=Color("ff5440")
		_exposure_tag.outline_size=8
		_exposure_tag.no_depth_test=false
		_exposure_tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		add_child(_exposure_tag)
	if is_instance_valid(_exposure_ring):
		_exposure_ring.visible=active
		_exposure_tag.visible=active and not (is_player and first_person)
	if is_instance_valid(_visual):
		for node in _visual.find_children("*","MeshInstance3D",true,false):
			node.material_overlay=_exposure_overlay if active else null


func set_pose(pose: String) -> void:
	_pose = "down" if out_of_round else (reaction_pose if reaction_time > 0.0 else ("guard" if guarding else pose))
	if is_instance_valid(_visual):
		_visual.set_pose(_pose)

func react(pose: String, seconds: float, stop_seconds: float = 0.0) -> void:
	reaction_pose = pose
	reaction_time = seconds
	stagger_time = maxf(stagger_time, stop_seconds)
	set_pose(pose)
	if is_instance_valid(_visual):
		_visual.animate_motion(0.0, 0.1)


func set_carry_count(count: int) -> void:
	bag_count = maxi(count, 0)
	if is_instance_valid(_visual):
		_visual.set_carry_count(bag_count)

func set_skin(id: String) -> bool:
	if not Skins.valid(id):
		return false
	skin_id = id
	if is_instance_valid(_visual):
		_visual.set_skin(id)
	_apply_fp_skin()
	return true

func _apply_fp_skin() -> void:
	for id in _fp_skin_groups:
		_fp_skin_groups[id].visible = id == skin_id


func _path_direction() -> Vector3:
	# Waypoints describe a safe corridor, not a spot everyone must stand on.
	# Skip a blocked intermediate turning point when a later segment is clear.
	if _shortcut_clock <= 0.0 and _path_index + 1 < _path.size():
		_shortcut_clock = 0.3
		for next in range(_path.size() - 1, _path_index, -1):
			if _static_path_clear(_path[next]):
				_path_index = next
				_steer_clock = 0.0
				break
	while _path_index < _path.size():
		var offset: Vector3 = _path[_path_index] - global_position
		offset.y = 0.0
		if offset.length_squared() <= PATH_ARRIVAL_DISTANCE * PATH_ARRIVAL_DISTANCE:
			_path_index += 1
			continue
		var desired: Vector3 = offset.normalized()
		if _steer_clock > 0.0:
			return _steer_direction
		var separation: Vector3 = Vector3.ZERO
		# Reserve personal space and pass on the right on head-on approaches.
		# Body collisions remain the final guard against walking through people.
		for neighbor: Node3D in crowd:
			if neighbor == self or not is_instance_valid(neighbor) or neighbor.out_of_round:
				continue
			var away: Vector3 = global_position - neighbor.global_position
			away.y = 0.0
			var distance_squared: float = away.length_squared()
			if distance_squared > 0.0025 and distance_squared < 1.96:
				var distance: float = sqrt(distance_squared)
				var ahead: float = desired.dot(-away / distance)
				if distance < 1.0:
					separation += away / distance * (1.0 - distance) * 2.0
				if ahead > 0.6:
					separation += desired.cross(Vector3.UP) * (1.4 - distance) * 1.5
		var steered: Vector3 = desired + separation.limit_length(1.2)
		_steer_direction = _clear_direction(steered.normalized(), desired)
		_steer_clock = 0.12
		return _steer_direction
	return Vector3.ZERO

func _static_path_clear(target: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = $BodyCollision.shape
	query.collision_mask = 1
	query.margin = 0.025
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.955)
	query.motion = target - global_position
	return get_world_3d().direct_space_state.cast_motion(query)[0] >= 0.999

func _clear_direction(steered: Vector3, desired: Vector3) -> Vector3:
	# Probe the same collision capsule used for movement, including furniture.
	if not test_move(global_transform, steered * 0.55):
		return steered
	var best := Vector3.ZERO
	var best_score := -INF
	for angle: float in [0.0, -0.6, 0.6, -1.2, 1.2, -1.8, 1.8, PI]:
		var candidate := desired.rotated(Vector3.UP, angle)
		if test_move(global_transform, candidate * 0.55):
			continue
		var score := candidate.dot(desired) + candidate.dot(steered) * 0.4
		if score > best_score:
			best = candidate
			best_score = score
	return best


func _create_cameras() -> void:
	if is_instance_valid(_look_pivot):
		return
	_look_pivot = Node3D.new()
	_look_pivot.name = "LookPivot"
	_look_pivot.position.y = 1.68
	_look_pivot.rotation.x = _pitch
	add_child(_look_pivot)

	_first_camera = Camera3D.new()
	_first_camera.name = "FirstPersonCamera"
	_first_camera.position.z = -0.035
	_first_camera.near = 0.06
	_first_camera.far = 120.0
	_first_camera.fov = 75.0
	_look_pivot.add_child(_first_camera)

	_spring_arm = SpringArm3D.new()
	_spring_arm.name = "ThirdPersonSpringArm"
	_spring_arm.spring_length = 3.8
	_spring_arm.position = Vector3(0.22, 0.2, 0)
	_spring_arm.collision_mask = 1
	_spring_arm.margin = 0.12
	var camera_probe: SphereShape3D = SphereShape3D.new()
	camera_probe.radius = 0.18
	_spring_arm.shape = camera_probe
	_look_pivot.add_child(_spring_arm)
	_spring_arm.add_excluded_object(get_rid())
	_third_camera = Camera3D.new()
	_third_camera.name = "ThirdPersonCamera"
	_third_camera.near = 0.06
	_third_camera.far = 120.0
	_third_camera.fov = 70.0
	_spring_arm.add_child(_third_camera)
	_build_first_person()


func _apply_view() -> void:
	if is_instance_valid(_visual):
		_visual.set_first_person(is_player and first_person)
	if not is_player or not is_instance_valid(_first_camera):
		return
	if is_instance_valid(_fp_root):
		_fp_root.visible = first_person
	if first_person:
		_first_camera.make_current()
	else:
		_third_camera.make_current()


func _build_first_person() -> void:
	_fp_root = Node3D.new()
	_fp_root.name = "FirstPersonHands"
	_first_camera.add_child(_fp_root)
	var navy := _hand_material(Color("2b405b"))
	var cuff := _hand_material(Color("fff5dd"))
	var glove := _hand_material(Color("fff2d7"))
	for side: int in [-1, 1]:
		var hand := Node3D.new()
		_fp_root.add_child(hand)
		if side < 0:
			_fp_left = hand
		else:
			_fp_right = hand
		var sleeve := CapsuleMesh.new()
		sleeve.radius = 0.07
		sleeve.height = 0.33
		sleeve.radial_segments = 8
		sleeve.rings = 2
		var arm := _fp_mesh(hand, sleeve, navy, Vector3(0, -0.14, 0.09))
		arm.rotation.x = -0.55
		var wrist := CylinderMesh.new()
		wrist.top_radius = 0.067
		wrist.bottom_radius = 0.067
		wrist.height = 0.045
		wrist.radial_segments = 8
		_fp_mesh(hand, wrist, cuff, Vector3(0, -0.035, 0.02))
		var mitten := SphereMesh.new()
		mitten.radius = 0.077
		mitten.height = 0.14
		mitten.radial_segments = 10
		mitten.rings = 5
		_fp_mesh(hand, mitten, glove, Vector3.ZERO)
	_fp_bag = Node3D.new()
	_fp_mic = Node3D.new()
	_fp_right.add_child(_fp_mic)
	_fp_mic.position = Vector3(0, 0.08, -0.04)
	var mic_handle := CylinderMesh.new()
	mic_handle.top_radius = 0.025
	mic_handle.bottom_radius = 0.025
	mic_handle.height = 0.17
	_fp_mesh(_fp_mic, mic_handle, _hand_material(Color("283641")), Vector3.ZERO)
	var mic_head := SphereMesh.new()
	mic_head.radius = 0.05
	mic_head.height = 0.10
	_fp_mesh(_fp_mic, mic_head, _hand_material(Color("e6bd62")), Vector3(0, 0.11, 0))
	_fp_root.add_child(_fp_bag)
	_fp_bag.position = Vector3(0.06, -0.31, -0.65)
	var bag_box := BoxMesh.new()
	bag_box.size = Vector3(0.25, 0.23, 0.13)
	_fp_mesh(_fp_bag, bag_box, _hand_material(Color("b95942")), Vector3.ZERO)
	var ribbon := BoxMesh.new()
	ribbon.size = Vector3(0.045, 0.232, 0.133)
	_fp_mesh(_fp_bag, ribbon, cuff, Vector3.ZERO)
	for z: float in [-0.04, 0.04]:
		var handle := TorusMesh.new()
		handle.inner_radius = 0.043
		handle.outer_radius = 0.055
		handle.rings = 10
		handle.ring_segments = 5
		var handle_mesh := _fp_mesh(_fp_bag, handle, cuff, Vector3(0, 0.14, z))
		handle_mesh.rotation.x = PI / 2.0
	_build_first_person_skins()
	_animate_first_person(0.0)

func _build_first_person_skins() -> void:
	var duck := Node3D.new()
	duck.name = "DuckWristBuddy"
	duck.position = Vector3(0.0, 0.05, 0.01)
	_fp_left.add_child(duck)
	var head := SphereMesh.new()
	head.radius = 0.038
	head.height = 0.063
	head.radial_segments = 10
	head.rings = 5
	_fp_mesh(duck, head, _hand_material(Color("f5d34d")), Vector3.ZERO)
	var bill := BoxMesh.new()
	bill.size = Vector3(0.052, 0.018, 0.035)
	_fp_mesh(duck, bill, _hand_material(Color("ef8c39")), Vector3(0.0,-0.008,0.038))
	for side: float in [-1.0, 1.0]:
		var eye := SphereMesh.new()
		eye.radius = 0.004
		eye.height = 0.008
		_fp_mesh(duck, eye, _hand_material(Color("28363c")), Vector3(side*0.014,0.012,0.032))
	_fp_skin_groups["duck"] = duck
	var noodle := Node3D.new()
	noodle.name = "NoodlePaperCuff"
	noodle.position = Vector3(0.0,0.065,0.015)
	_fp_left.add_child(noodle)
	var band := CylinderMesh.new()
	band.top_radius = 0.072
	band.bottom_radius = 0.072
	band.height = 0.045
	band.radial_segments = 12
	_fp_mesh(noodle, band, _hand_material(Color("ed865b")), Vector3.ZERO)
	var label := BoxMesh.new()
	label.size = Vector3(0.065,0.035,0.009)
	_fp_mesh(noodle, label, _hand_material(Color("fff0cd")), Vector3(0.0,0.0,0.070))
	_fp_skin_groups["noodle"] = noodle
	_apply_fp_skin()


func _hand_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _fp_mesh(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _animate_first_person(delta: float) -> void:
	_motion_clock += delta
	var speed := Vector2(velocity.x, velocity.z).length()
	var bob := sin(_motion_clock * 8.0) * 0.008 * minf(speed / WALK_SPEED, 1.0)
	_fp_root.position.y = bob
	var spread := 0.29
	var height := -0.28
	var depth := -0.48
	if _pose == "clap":
		spread = 0.075 + absf(sin(_motion_clock * 6.0)) * 0.12
		height = -0.17
		depth = -0.62
	elif bag_count > 0:
		spread = 0.17
		height = -0.28
		depth = -0.61
	_fp_left.position = Vector3(-spread, height, depth)
	_fp_right.position = Vector3(spread, height, depth)
	if _pose == "interact":
		_fp_right.position += Vector3(-0.08, 0.06, -0.09 + sin(_motion_clock * 7.0) * 0.04)
	elif _pose in ["guard", "hurt"]:
		_fp_left.position.y += 0.12
		_fp_right.position.y += 0.12
	elif _pose == "sing":
		_fp_right.position = Vector3(0.12, -0.12, -0.40)
	_fp_bag.visible = bag_count > 0 and _pose != "clap"
	_fp_mic.visible = _pose == "sing"
