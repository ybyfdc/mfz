extends Node3D
## Small private preview world; no collision, AI or live-game state.
const Employee = preload("res://scripts/character_visual.gd")
const Art = preload("res://scripts/ui_style.gd")
const Maps = preload("res://scripts/map_catalog.gd")
var hero: Node3D
var camera: Camera3D
var sign_text: Label3D
var _groups: Dictionary = {}
var _accent: StandardMaterial3D
var _clock: float = 0.0
var _pose: String = "idle"
var _pose_left: float = 0.0
var _target_yaw: float = PI - 0.14

func _ready() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("263e43")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e7edd9")
	env.ambient_light_energy = 0.30
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	add_child(world_env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, -30, 0)
	light.light_color = Color("ffedc5")
	light.light_energy = 0.58
	light.shadow_enabled = false
	add_child(light)
	var rim := OmniLight3D.new()
	rim.position = Vector3(3.0, 2.8, -1.0)
	rim.light_color = Color("96ddd1")
	rim.light_energy = 0.42
	rim.omni_range = 7.0
	add_child(rim)
	var floor_mat := material(Color("647d74"))
	mesh(self, box(Vector3(28,0.15,20)), floor_mat, Vector3(0,-0.14,0))
	for i in range(-8,9):
		mesh(self,box(Vector3(0.018,0.012,16)),material(Color("83978b")),Vector3(i*1.3,-0.055,0))
	for i in range(-6,7):
		mesh(self,box(Vector3(24,0.012,0.018)),material(Color("83978b")),Vector3(0,-0.05,i*1.3))
	mesh(self,box(Vector3(24,6.5,0.2)),material(Color("2e4d4c")),Vector3(0,3,-4))
	_accent = material(Color("d5ae62"))
	for x: float in [-5,-2.8,2.8,5]:
		mesh(self,box(Vector3(0.08,4.5,0.10)),_accent,Vector3(x,2,-3.8))
	# A hanging, crooked company sign and oversized light fixtures.
	var board := Node3D.new()
	board.position = Vector3(0,3.4,-3.7)
	board.rotation.z = -0.025
	add_child(board)
	mesh(board,box(Vector3(4.8,0.9,0.15)),material(Color("e9d9ae")),Vector3.ZERO)
	sign_text = Label3D.new()
	sign_text.text = "福利候场区"
	sign_text.font_size = 48
	sign_text.font = Art.body_font(true)
	sign_text.outline_size = 0
	sign_text.pixel_size = 0.006
	sign_text.modulate = Color("2b4141")
	sign_text.position = Vector3(0,0,0.09)
	sign_text.no_depth_test = false
	board.add_child(sign_text)
	for x: float in [-3.6,3.6]:
		mesh(self,box(Vector3(0.025,1.9,0.025)),material(Color("1f3036")),Vector3(x,4.6,-0.6))
		mesh(self,cylinder(0.45,0.62,0.20),material(Color("d7b45b")),Vector3(x,3.65,-0.6))
	# Stage is a physical-looking prop, independent from game navigation.
	mesh(self,cylinder(1.35,1.45,0.14),material(Color("314e4b")),Vector3(0,0.02,0))
	mesh(self,cylinder(1.27,1.30,0.035),material(Color("edcc7a")),Vector3(0,0.11,0))
	var ring := TorusMesh.new()
	ring.inner_radius = 1.30
	ring.outer_radius = 1.34
	ring.rings = 48
	ring.ring_segments = 8
	mesh(self,ring,material(Color("fff0bb")),Vector3(0,0.14,0))
	for side: int in [-1,1]:
		for j in range(3):
			var crate := Node3D.new()
			crate.position = Vector3(side*(3.1+float(j)*0.7),0.35+float(j%2)*0.35,-1.8-float(j)*0.6)
			crate.rotation.y = float(side)*0.12
			add_child(crate)
			mesh(crate,box(Vector3(0.9,0.75,0.7)),material(Color("a88455")),Vector3.ZERO)
			mesh(crate,box(Vector3(0.08,0.76,0.72)),material(Color("ead4a3")),Vector3.ZERO)
	hero = Employee.new()
	hero.name = "LobbyEmployee"
	hero.position = Vector3(0,0.15,0)
	hero.scale = Vector3.ONE * 1.22
	hero.rotation.y = _target_yaw
	add_child(hero)
	_build_theme_props()
	camera = Camera3D.new()
	camera.position = Vector3(0,1.65,5.7)
	camera.fov = 48
	add_child(camera)
	camera.look_at(Vector3(0,1.05,0))
	camera.make_current()

func _build_theme_props() -> void:
	for theme: String in ["banquet","laundry","station","shop_small"]:
		var group := Node3D.new()
		add_child(group)
		_groups[theme] = group
	var banquet: Node3D = _groups["banquet"]
	for x: float in [-2.8,2.9]:
		mesh(banquet,cylinder(0.23,0.30,0.42),material(Color("d9956a")),Vector3(x,0.25,-0.9))
		mesh(banquet,cylinder(0.035,0.035,1.9),material(Color("94b69a")),Vector3(x,1.1,-0.9))
		for j in range(6):
			var angle: float = float(j)*TAU/6.0
			mesh(banquet,sphere(0.23),material(Color("edc96c")),Vector3(x+cos(angle)*0.32,2.1+sin(angle)*0.32,-0.9))
		mesh(banquet,sphere(0.25),material(Color("f0dda1")),Vector3(x,2.1,-0.72))
	var laundry: Node3D = _groups["laundry"]
	for x: float in [-2.9,2.9]:
		mesh(laundry,box(Vector3(1.1,1.2,0.9)),material(Color("b0d3bd")),Vector3(x,0.6,-1.3))
		var opening := TorusMesh.new()
		opening.inner_radius=0.30
		opening.outer_radius=0.41
		var hoop := mesh(laundry,opening,material(Color("355a5c")),Vector3(x,0.6,-0.82))
		hoop.rotation.x=PI/2
		mesh(laundry,box(Vector3(0.15,1.3,0.35)),material(Color("edb65d")),Vector3(x,1.8,-1.1))
		mesh(laundry,box(Vector3(0.50,0.25,0.35)),material(Color("edb65d")),Vector3(x+0.17,1.18,-1.1))
	var station: Node3D = _groups["station"]
	for x: float in [-2.8,2.8]:
		mesh(station,cylinder(0.04,0.04,2.7),material(Color("e0d5b8")),Vector3(x,1.4,-1.2))
		mesh(station,box(Vector3(1.15,0.7,0.16)),material(Color("809fb7")),Vector3(x,2.45,-1.2))
		for j in range(2):
			mesh(station,box(Vector3(0.65,0.12,0.55)),material(Color("d9c89f")),Vector3(x+float(j)*0.7-0.35,0.5,-1.1))
			mesh(station,box(Vector3(0.10,0.5,0.10)),material(Color("354b50")),Vector3(x+float(j)*0.7-0.35,0.24,-1.1))
	var shop: Node3D = _groups["shop_small"]
	for x: float in [-2.9,2.9]:
		mesh(shop,box(Vector3(1.1,1.7,0.6)),material(Color("344e4c")),Vector3(x,0.85,-1.3))
		for y: float in [0.4,0.95,1.5]:
			mesh(shop,box(Vector3(1.25,0.08,0.7)),material(Color("e9d9ae")),Vector3(x,y,-1.3))
			for dx: float in [-0.35,0.0,0.35]:
				mesh(shop,box(Vector3(0.24,0.35,0.3)),material(Color("ef9564") if dx==0 else Color("8acbb3")),Vector3(x+dx,y+0.22,-1.25))
	set_map("banquet")

func set_map(id: String) -> void:
	var theme: String={"laundry_small":"laundry","station_small":"station"}.get(id,id)
	for key in _groups:
		_groups[key].visible = key == theme
	if sign_text != null:
		sign_text.text = Maps.info(id)["name"]+" / 候场"
	if _accent != null:
		_accent.albedo_color = Maps.info(id)["color"]

func animate(delta: float) -> void:
	_clock += delta
	_pose_left = maxf(0.0,_pose_left-delta)
	if _pose_left <= 0.0:
		_pose="idle"
	hero.set_pose(_pose)
	hero.animate_motion(0.0,delta)
	hero.rotation.y = lerp_angle(hero.rotation.y,_target_yaw,minf(12.0*delta,1.0))

func rotate_employee(amount: float) -> void:
	_target_yaw += amount

func preview_pose(pose: String) -> void:
	_pose=pose
	_pose_left=3.0
	hero.set_pose(pose)
	hero.animate_motion(0.0,0.1)

func set_skin(id: String) -> void:
	hero.set_skin(id)

func reset_employee() -> void:
	_target_yaw=PI-0.14
	_pose="idle"
	_pose_left=0.0

func material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=0.85
	return m

func mesh(parent: Node3D, shape: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh=shape
	node.material_override=mat
	node.position=at
	parent.add_child(node)
	return node

func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size=size
	return m

func cylinder(top: float,bottom: float,height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius=top
	m.bottom_radius=bottom
	m.height=height
	m.radial_segments=24
	return m

func sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius=radius
	m.height=radius*2
	m.radial_segments=16
	m.rings=8
	return m

