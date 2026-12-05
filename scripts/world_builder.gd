extends RefCounted
## All returned positions are safe floor targets. Shared meshes and static
## MultiMeshes keep this enlarged asset-free venue inexpensive to render.

const Art = preload("res://scripts/ui_style.gd")
const SurrealMaps = preload("res://scripts/surreal_maps.gd")
const CompactMaps = preload("res://scripts/compact_maps.gd")

const NAVY := Color("29444d")
const INK := Color("243038")
const PURPLE := Color("ae8daf")
const GOLD := Color("f3bd5b")
const TEAL := Color("88cbb3")
const CORAL := Color("ed9877")
const CREAM := Color("f7dfac")
const WOOD := Color("97655e")

var _materials: Dictionary = {}
var _meshes: Dictionary = {}
var _batches: Dictionary = {}
var _font: Font

func build(parent: Node3D, map_id: String = "banquet") -> Dictionary:
	_materials.clear()
	_meshes.clear()
	_batches.clear()
	_font = Art.body_font()
	var hall := Node3D.new()
	hall.name = "BanquetHall"
	parent.add_child(hall)
	if map_id in ["shop_small", "laundry_small", "station_small"]:
		var data: Dictionary = CompactMaps.new().build(self, hall, map_id)
		_batch_static(hall)
		return data
	if map_id == "laundry" or map_id == "station":
		var data: Dictionary = SurrealMaps.new().build(self, hall, map_id)
		_batch_static(hall)
		return data
	_lighting(hall)
	_room(hall)
	_stage(hall)
	var pickups: Array[Dictionary] = []
	var deposits: Array[Dictionary] = []
	var leisure: Array[Dictionary] = []
	var specs: Array[Dictionary] = [
		{"id": "dessert", "name": "甜品补给", "x": -16.8, "color": CORAL, "theme": "dessert"},
		{"id": "gift", "name": "神秘福利", "x": -9.2, "color": TEAL, "theme": "gift"},
		{"id": "raffle", "name": "幸运抽奖", "x": 9.2, "color": Color("a494c5"), "theme": "raffle"},
		{"id": "bonus", "name": "加班补贴", "x": 16.8, "color": GOLD, "theme": "gift"},
	]
	for spec: Dictionary in specs:
		var p := Vector3(float(spec["x"]), 0, -13.7)
		var station := _pickup_station(hall, str(spec["name"]), p, spec["color"], str(spec["theme"]))
		pickups.append({"id": spec["id"], "name": spec["name"], "position": p + Vector3(0, 0, 1.6), "node": station})
	for x: float in [-15.0, 0.0, 15.0]:
		var title := "西侧兑奖" if x < 0 else ("接待兑奖" if x == 0 else "东侧兑奖")
		var p := Vector3(x, 0, 15.25)
		var station := _deposit_station(hall, title, p)
		deposits.append({"id": "deposit_" + str(int(x)), "name": title, "position": p + Vector3(0, 0, -1.6), "node": station})
	for x: float in [-13.2, -4.4, 4.4, 13.2]:
		for z: float in [-5.0, 2.0, 9.0]:
			_banquet_table(hall, Vector3(x, 0, z), int(abs(x) + z) % 2 == 0)
	_tea_corner(hall)
	_lounge(hall)
	_photo_corner(hall)
	_entrance(hall)
	_ceiling_decor(hall)
	_abstract_banquet(hall)
	leisure.append({"id": "tea", "name": "茶歇区", "position": Vector3(-18.1, 0, 0)})
	leisure.append({"id": "coffee", "name": "咖啡角", "position": Vector3(-18.1, 0, 4.1)})
	leisure.append({"id": "lounge", "name": "休息区", "position": Vector3(18.0, 0, -1.5)})
	leisure.append({"id": "photo", "name": "合影留念", "position": Vector3(18.0, 0, 10.8)})
	leisure.append({"id": "welcome", "name": "接待区", "position": Vector3(-8.8, 0, 13.65)})
	leisure.append({"id": "stage", "name": "舞台前排", "position": Vector3(0, 0, -11.0)})
	# Cross aisles avoid chair footprints; <=7m edge lengths keep all zones joined.
	var waypoints: Array[Vector3] = []
	for z: float in [-12.1, -8.5, -1.5, 5.5, 12.5, 13.65]:
		for x: float in [-18.0, -13.2, -8.8, -4.4, 0.0, 4.4, 8.8, 13.2, 18.0]:
			waypoints.append(Vector3(x, 0, z))
	for z: float in [-5.0, 2.0, 9.0]:
		for x: float in [-18.0, -8.8, 0.0, 8.8, 18.0]:
			waypoints.append(Vector3(x, 0, z))
	for station: Dictionary in pickups + deposits:
		waypoints.append(station["position"])
	for point: Dictionary in leisure:
		waypoints.append(point["position"])
	var spawns: Array[Vector3] = []
	for z: float in [-8.5, -1.5, 5.5, 12.5]:
		for x: float in [-18.0, -13.2, -8.8, -4.4, 4.4, 8.8, 13.2, 18.0]:
			spawns.append(Vector3(x, 0, z))
	_batch_static(hall)
	return {
		"map_id": "banquet", "map_name": "歪歪宴会厅",
		"lobby_view": {"position": Vector3(2.2, 2.6, 9.0), "target": Vector3(-0.4, 1.3, -3.0)},
		"prize_sites": [
			{"position": Vector3(-8.8, 0, -8.5), "location": "西侧歪花走廊"},
			{"position": Vector3(8.8, 0, -1.5), "location": "东侧餐桌过道"},
			{"position": Vector3(0, 0, 5.5), "location": "中央红毯"},
			{"position": Vector3(-8.8, 0, 12.5), "location": "入口彩屑区"},
		],
		"pickups": pickups, "deposits": deposits, "leisure_points": leisure,
		# Keep the initial third-person boom in front of the reception desk/signs.
		"waypoints": waypoints, "spawn": Vector3(0, 0, 10.0),
		"bot_spawns": spawns, "stage_position": Vector3(0, 0, -11),
		"bounds": Vector2(22, 17),
		"test_positions": {
			"wall_start": Vector3(11.5, 0, 15.65), "wall_limit": 16.52,
			"table_start": Vector3(-4.4, 0, 5.5), "table_limit": 4.6,
			"screenshot_spawn": Vector3(0, 0, 6.3),
		},
		"capture_views": {
			"hall": {"position": Vector3(-18, 10.8, 15), "target": Vector3(0, 0.8, -1)},
			"stage": {"position": Vector3(3.2, 2.8, -8.3), "target": Vector3(0, 2.4, -15)},
			"tables": {"position": Vector3(-8.8, 2.2, 5.5), "target": Vector3(-4.4, 0.9, 2)},
			"photo": {"position": Vector3(15, 2.2, 7), "target": Vector3(20, 1.5, 10)},
		},
	}

func _lighting(parent: Node3D) -> void:
	var world := WorldEnvironment.new()
	world.name = "WarmEveningAtmosphere"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("20283d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c5c0d7")
	environment.ambient_light_energy = 0.30
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	parent.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "WarmSoftbox"
	sun.rotation_degrees = Vector3(-62, -28, 0)
	sun.light_color = Color("ffe4bc")
	sun.light_energy = 0.52
	sun.shadow_enabled = false
	sun.directional_shadow_max_distance = 70.0
	sun.shadow_bias = 0.06
	parent.add_child(sun)
	for x: float in [-14.0, 0.0, 14.0]:
		for z: float in [-8.0, 8.0]:
			var fill := OmniLight3D.new()
			fill.position = Vector3(x, 4.6, z)
			fill.light_color = Color("e0bde8") if x < 0 else Color("ffe1b3")
			fill.light_energy = 0.28
			fill.omni_range = 12.0
			fill.shadow_enabled = false
			parent.add_child(fill)

func _room(parent: Node3D) -> void:
	_box(parent, "Foundation", Vector3(0, -0.22, 0), Vector3(44, 0.44, 34), Color("b69a83"), true)
	for x: int in range(-10, 11):
		_box(parent, "ParquetSeam", Vector3(x * 2.0, 0.006, 0), Vector3(0.014, 0.008, 33.6), Color("987c6a"))
	for z: int in range(-8, 9):
		_box(parent, "ParquetSeam", Vector3(0, 0.006, z * 2.0), Vector3(43.6, 0.008, 0.014), Color("987c6a"))
	_box(parent, "CentralCarpet", Vector3(0, 0.018, 0), Vector3(3.1, 0.025, 30.1), Color("b65f70"))
	for x: float in [-1.58, 1.58]:
		_box(parent, "CarpetPiping", Vector3(x, 0.035, 0), Vector3(0.055, 0.016, 30.1), GOLD)
	for z: float in [-8.5, 5.5, 12.5]:
		_box(parent, "CrossAisleCarpet", Vector3(0, 0.016, z), Vector3(38.5, 0.02, 1.5), Color("826581"))
		for edge: float in [-0.77, 0.77]:
			_box(parent, "CrossCarpetPiping", Vector3(0, 0.03, z + edge), Vector3(38.5, 0.012, 0.025), GOLD.darkened(0.35))
	_box(parent, "NorthWall", Vector3(0, 3.0, -17), Vector3(44.4, 6.0, 0.4), NAVY, true)
	_box(parent, "SouthWall", Vector3(0, 2.7, 17), Vector3(44.4, 5.4, 0.4), NAVY, true)
	for side: int in [-1, 1]:
		_box(parent, "SideWall", Vector3(side * 22, 3.0, 0), Vector3(0.4, 6.0, 34), NAVY, true)
		_box(parent, "LowerWallPanelling", Vector3(side * 21.76, 0.75, 0), Vector3(0.1, 1.5, 33.6), Color("353247"))
		for y: float in [0.16, 1.51, 4.8]:
			_box(parent, "WallMoulding", Vector3(side * 21.69, y, 0), Vector3(0.15, 0.075, 33.6), GOLD.darkened(0.22))
		for z: float in [-14.5, -8.0, -1.5, 5.0, 11.5]:
			_box(parent, "RecessedWallPanel", Vector3(side * 21.68, 3.1, z), Vector3(0.07, 2.35, 4.3), Color("2e334d"))
			for dz: float in [-2.22, 2.22]:
				_box(parent, "PanelFrame", Vector3(side * 21.62, 3.1, z + dz), Vector3(0.08, 2.5, 0.04), GOLD.darkened(0.35))
			_box(parent, "PanelFrame", Vector3(side * 21.62, 4.35, z), Vector3(0.08, 0.04, 4.48), GOLD.darkened(0.35))
			_wall_sconce(parent, Vector3(side * 21.45, 2.8, z), side)
		for z: float in [-15.7, -9.8, -3.1, 3.8, 10.6, 15.7]:
			_column(parent, Vector3(side * 21.35, 0, z))
	for z: float in [-16.72, 16.72]:
		_box(parent, "EndWallDado", Vector3(0, 0.75, z), Vector3(43.5, 1.5, 0.12), Color("353247"))
		for y: float in [0.16, 1.51, 5.0]:
			_box(parent, "EndWallMoulding", Vector3(0, y, z), Vector3(43.5, 0.075, 0.17), GOLD.darkened(0.22))
	# Open ceiling frame preserves useful sightlines for both cameras.
	for z: float in [-12.0, -1.5, 9.0]:
		_box(parent, "CeilingCrossBeam", Vector3(0, 5.9, z), Vector3(43.7, 0.23, 0.34), Color("42384d"))
		_box(parent, "CeilingBeamTrim", Vector3(0, 5.75, z), Vector3(43.7, 0.04, 0.45), GOLD.darkened(0.35))

func _stage(parent: Node3D) -> void:
	_round_box(parent, "MainStage", Vector3(0, 0.34, -15.2), Vector3(12.6, 0.68, 2.8), 0.18, Color("493b60"), true)
	_round_box(parent, "StageFrontStep", Vector3(0, 0.12, -13.55), Vector3(5.2, 0.24, 0.55), 0.1, Color("67516e"), true)
	_box(parent, "StageGoldLip", Vector3(0, 0.56, -13.77), Vector3(12.2, 0.08, 0.045), GOLD)
	_round_box(parent, "ScreenSurround", Vector3(0, 3.25, -16.55), Vector3(11.45, 4.35, 0.3), 0.12, Color("101729"))
	_round_box(parent, "StageScreen", Vector3(0, 3.25, -16.36), Vector3(11.1, 3.98, 0.06), 0.1, Color("483955"))
	_label(parent, "别演我呀", Vector3(0, 3.95, -16.29), 0.018, GOLD.lightened(0.1))
	_label(parent, "年度福利大会", Vector3(0, 2.92, -16.28), 0.0085, CREAM)
	_label(parent, "认真营业  ·  自然微笑", Vector3(0, 2.05, -16.27), 0.0047, Color("afa5bf"))
	for side: int in [-1, 1]:
		for index: int in range(7):
			_cylinder(parent, "VelvetCurtainFold", Vector3(side * (6.45 + index * 0.23), 3.05, -16.1), 0.2, 5.45, Color("70435e") if index % 2 == 0 else Color("62394f"))
		_box(parent, "CurtainValance", Vector3(side * 7.15, 5.5, -16.05), Vector3(2.1, 0.3, 0.4), GOLD.darkened(0.2))
		_round_box(parent, "StageSpeaker", Vector3(side * 5.65, 1.35, -14.7), Vector3(0.66, 1.35, 0.7), 0.08, Color("151d2c"), true)
		for y: float in [1.02, 1.62]:
			var driver := _cylinder(parent, "SpeakerDriver", Vector3(side * 5.65, y, -14.337), 0.21, 0.018, Color("353645"))
			driver.rotation_degrees.x = 90
			var center := _cylinder(parent, "SpeakerCone", Vector3(side * 5.65, y, -14.32), 0.105, 0.02, Color("1e2534"))
			center.rotation_degrees.x = 90
	for x: float in [-4.65, -3.75, 3.75, 4.65]:
		_box(parent, "ScreenGraphicLine", Vector3(x, 3.2, -16.26), Vector3(0.035, 2.7, 0.022), TEAL.darkened(0.2))
	_round_box(parent, "PodiumBase", Vector3(3.9, 0.77, -14.65), Vector3(1.05, 0.18, 0.86), 0.08, WOOD)
	_round_box(parent, "PodiumBody", Vector3(3.9, 1.38, -14.65), Vector3(0.8, 1.05, 0.64), 0.07, WOOD.lightened(0.06), true)
	_round_box(parent, "PodiumTop", Vector3(3.9, 1.95, -14.65), Vector3(1.02, 0.13, 0.84), 0.06, GOLD)
	_label(parent, "再讲两句", Vector3(3.9, 1.45, -14.31), 0.0036, CREAM)
	_beam(parent, "PodiumMicrophone", Vector3(3.9, 2.0, -14.65), Vector3(3.9, 2.45, -14.5), 0.025, INK)
	_sphere(parent, "MicrophoneHead", Vector3(3.9, 2.46, -14.5), 0.06, INK)
	for x: float in [-2.6, 2.6]:
		_round_box(parent, "Footlight", Vector3(x, 0.76, -13.95), Vector3(1.2, 0.1, 0.12), 0.03, GOLD, false, 0.7)

func _pickup_station(parent: Node3D, title: String, pos: Vector3, tint: Color, theme: String) -> Node3D:
	var station := Node3D.new()
	station.name = "Pickup_" + theme
	station.position = pos
	parent.add_child(station)
	_round_box(station, "CounterPlinth", Vector3(0, 0.12, 0), Vector3(3.25, 0.24, 1.3), 0.08, NAVY)
	_round_box(station, "CounterBody", Vector3(0, 0.67, 0), Vector3(3.05, 1.06, 1.18), 0.13, tint.darkened(0.48), true)
	_round_box(station, "CounterTop", Vector3(0, 1.25, 0), Vector3(3.3, 0.16, 1.38), 0.14, CREAM, true)
	_box(station, "CounterApron", Vector3(0, 0.76, 0.6), Vector3(2.7, 0.59, 0.035), NAVY)
	_box(station, "ApronTrim", Vector3(0, 1.08, 0.625), Vector3(2.78, 0.055, 0.04), tint, false, 0.35)
	for x: float in [-1.35, 1.35]:
		_box(station, "CounterFluting", Vector3(x, 0.66, 0.61), Vector3(0.055, 0.9, 0.04), GOLD)
	_label(station, "福利券领取", Vector3(0, 0.78, 0.635), 0.0044, CREAM)
	for x: float in [-1.4, 1.4]:
		_cylinder(station, "SignPost", Vector3(x, 2.08, -0.5), 0.035, 1.68, GOLD)
	_round_box(station, "StationCanopy", Vector3(0, 2.95, -0.38), Vector3(3.4, 0.83, 0.19), 0.11, tint.darkened(0.58))
	_box(station, "CanopyLip", Vector3(0, 3.39, -0.38), Vector3(3.44, 0.06, 0.26), GOLD)
	_label(station, title, Vector3(0, 2.97, -0.266), 0.0071, tint.lightened(0.23))
	if theme == "dessert":
		for x: float in [-0.94, 0.0, 0.94]:
			_cylinder(station, "DessertStandFoot", Vector3(x, 1.37, 0), 0.2, 0.08, GOLD)
			_cylinder(station, "DessertStandStem", Vector3(x, 1.5, 0), 0.035, 0.22, GOLD)
			_cylinder(station, "DessertStand", Vector3(x, 1.62, 0), 0.37, 0.045, CREAM)
			for index: int in range(3):
				_cupcake(station, Vector3(x + (index - 1) * 0.2, 1.66, 0.03), CORAL if index % 2 == 0 else GOLD)
	elif theme == "raffle":
		_round_box(station, "RaffleBox", Vector3(0, 1.77, 0.02), Vector3(0.88, 0.85, 0.8), 0.09, PURPLE)
		_box(station, "RaffleSlot", Vector3(0, 2.205, 0.02), Vector3(0.45, 0.017, 0.075), NAVY)
		_label(station, "好运", Vector3(0, 1.8, 0.435), 0.0041, GOLD)
		for x: float in [-1.0, 1.0]:
			_cylinder(station, "TicketRoll", Vector3(x, 1.49, 0), 0.22, 0.3, CREAM)
	else:
		for x: float in [-0.95, 0.0, 0.95]:
			_gift(station, Vector3(x, 1.62, 0.02), 0.52, tint if x != 0 else CORAL)
	_floor_marker(station, Vector3(0, 0.035, 1.6), tint)
	return station

func _deposit_station(parent: Node3D, title: String, pos: Vector3) -> Node3D:
	var station := Node3D.new()
	station.name = "DepositCounter"
	station.position = pos
	station.rotation.y = PI
	parent.add_child(station)
	_round_box(station, "DeskPlinth", Vector3(0, 0.12, 0), Vector3(3.4, 0.24, 1.4), 0.1, NAVY)
	_round_box(station, "ReceptionDesk", Vector3(0, 0.7, 0), Vector3(3.25, 1.15, 1.3), 0.15, WOOD, true)
	_round_box(station, "DeskTop", Vector3(0, 1.31, 0), Vector3(3.5, 0.14, 1.46), 0.15, GOLD, true)
	_box(station, "DeskInset", Vector3(0, 0.72, 0.666), Vector3(2.85, 0.68, 0.025), Color("2c3046"))
	for x: float in [-1.32, 1.32]:
		_box(station, "DeskGoldUpright", Vector3(x, 0.72, 0.69), Vector3(0.04, 0.76, 0.025), GOLD)
	_label(station, "福利兑奖处", Vector3(0, 0.78, 0.698), 0.0055, CREAM)
	_round_box(station, "SmallDeskSign", Vector3(0.05, 1.63, 0.1), Vector3(1.35, 0.45, 0.1), 0.05, NAVY)
	_label(station, "交付 · 计分", Vector3(0.05, 1.65, 0.166), 0.0034, GOLD)
	_gift(station, Vector3(-1.0, 1.68, 0), 0.55, TEAL)
	_gift(station, Vector3(1.0, 1.61, 0), 0.42, CORAL)
	for x: float in [-1.4, 1.4]:
		_cylinder(station, "StationPost", Vector3(x, 2.25, -0.5), 0.03, 1.65, GOLD)
	_round_box(station, "ReceptionSign", Vector3(0, 3.06, -0.5), Vector3(3.4, 0.7, 0.15), 0.1, Color("4c405f"))
	_label(station, title, Vector3(0, 3.08, -0.407), 0.0064, GOLD)
	_floor_marker(station, Vector3(0, 0.035, 1.6), GOLD)
	return station

func _banquet_table(parent: Node3D, pos: Vector3, alternate: bool) -> void:
	var table := Node3D.new()
	table.name = "BanquetTable"
	table.position = pos
	parent.add_child(table)
	_cylinder(table, "TableFoot", Vector3(0, 0.09, 0), 0.68, 0.18, Color("453c4a"))
	_cylinder(table, "TableStem", Vector3(0, 0.51, 0), 0.19, 0.8, GOLD.darkened(0.25))
	_cylinder(table, "TableLowerLip", Vector3(0, 0.93, 0), 1.44, 0.16, WOOD)
	_cylinder(table, "TableSurface", Vector3(0, 1.04, 0), 1.48, 0.08, Color("a89a91") if alternate else Color("b1a191"), true)
	_cylinder(table, "TableclothEdge", Vector3(0, 0.99, 0), 1.5, 0.1, Color("8b7483") if alternate else Color("a49189"))
	_cylinder(table, "LazySusanTrim", Vector3(0, 1.105, 0), 0.66, 0.045, GOLD.darkened(0.12))
	_cylinder(table, "LazySusan", Vector3(0, 1.132, 0), 0.62, 0.025, Color("73717a"))
	_cylinder(table, "VaseBase", Vector3(0, 1.21, 0), 0.15, 0.14, GOLD)
	_cylinder(table, "Vase", Vector3(0, 1.39, 0), 0.12, 0.3, Color("bea46e"))
	for index: int in range(5):
		var angle := index * TAU / 5.0
		var flower := Vector3(sin(angle) * 0.13, 1.8 + (index % 2) * 0.06, cos(angle) * 0.13)
		_beam(table, "FlowerStem", Vector3(0, 1.5, 0), flower, 0.015, Color("587a66"))
		_sphere(table, "FlowerBloom", flower, 0.115, CORAL if alternate else CREAM)
	for index: int in range(6):
		var angle := index * TAU / 6.0
		var radial := Vector3(sin(angle), 0, cos(angle))
		var setting := Node3D.new()
		setting.name = "PlaceSetting"
		setting.position = radial * 1.03 + Vector3.UP * 1.1
		setting.rotation.y = angle
		table.add_child(setting)
		_cylinder(setting, "ChargerPlate", Vector3.ZERO, 0.25, 0.027, GOLD)
		_cylinder(setting, "DinnerPlate", Vector3(0, 0.02, 0), 0.218, 0.025, CREAM)
		_round_box(setting, "FoldedNapkin", Vector3(0, 0.055, 0), Vector3(0.2, 0.04, 0.3), 0.02, PURPLE)
		_box(setting, "Fork", Vector3(-0.32, 0.015, 0), Vector3(0.024, 0.018, 0.3), GOLD)
		_box(setting, "Knife", Vector3(0.32, 0.015, 0), Vector3(0.025, 0.018, 0.3), GOLD)
		_cylinder(setting, "GlassStem", Vector3(0.22, 0.095, -0.28), 0.013, 0.13, CREAM)
		_cylinder(setting, "GlassBowl", Vector3(0.22, 0.21, -0.28), 0.065, 0.13, Color("9c9eab"))
		_chair(table, radial * 2.08, angle)

func _chair(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var chair := Node3D.new()
	chair.name = "UpholsteredChair"
	chair.position = pos
	chair.rotation.y = yaw
	parent.add_child(chair)
	_round_box(chair, "ChairSeatFrame", Vector3(0, 0.47, 0), Vector3(0.71, 0.12, 0.71), 0.1, GOLD.darkened(0.25))
	_round_box(chair, "ChairCushion", Vector3(0, 0.56, 0), Vector3(0.68, 0.15, 0.66), 0.12, PURPLE)
	var lean := sin(yaw * 2.0 + 0.7) * 0.22
	var frame := _round_box(chair, "CrookedChairBackFrame", Vector3(0.06, 1.11, 0.28), Vector3(0.73, 1.1, 0.17), 0.08, GOLD)
	frame.rotation.z = lean
	var pad := _round_box(chair, "CrookedChairBackPad", Vector3(0.06, 1.11, 0.17), Vector3(0.61, 0.94, 0.11), 0.05, PURPLE)
	pad.rotation.z = lean
	var fin := _sphere(chair, "ChairBackEar", Vector3(0.27, 1.78, 0.27), 0.16, CORAL)
	fin.scale = Vector3(0.6, 1.65, 0.55)
	for x: float in [-0.26, 0.26]:
		for z: float in [-0.26, 0.26]:
			_box(chair, "ChairLeg", Vector3(x, 0.23, z), Vector3(0.045, 0.46, 0.045), GOLD.darkened(0.22))
	_box_collider(chair, Vector3(0, 0.72, 0.03), Vector3(0.73, 1.44, 0.74))

func _tea_corner(parent: Node3D) -> void:
	var tea := Node3D.new()
	tea.name = "TeaBreakCorner"
	tea.position = Vector3(-20.6, 0, 0)
	tea.rotation.y = PI * 0.5
	parent.add_child(tea)
	_round_box(tea, "TeaCarpet", Vector3(0, 0.02, 1.0), Vector3(7.4, 0.035, 3.25), 0.2, Color("4b4d59"))
	_round_box(tea, "TeaCabinet", Vector3(0, 0.68, 0), Vector3(5.7, 1.36, 0.9), 0.1, WOOD, true)
	_round_box(tea, "TeaWorktop", Vector3(0, 1.42, 0), Vector3(5.9, 0.14, 1.05), 0.1, CREAM)
	for x: float in [-2.0, -0.7, 0.7, 2.0]:
		_box(tea, "CabinetPanel", Vector3(x, 0.73, 0.465), Vector3(1.08, 1.03, 0.04), Color("5c4643"))
		_box(tea, "CabinetHandle", Vector3(x + 0.3, 0.88, 0.505), Vector3(0.04, 0.25, 0.04), GOLD)
	_round_box(tea, "CoffeeMachine", Vector3(-1.8, 1.91, 0), Vector3(0.8, 0.85, 0.62), 0.08, NAVY)
	_box(tea, "CoffeeMachineFace", Vector3(-1.8, 1.95, 0.33), Vector3(0.64, 0.5, 0.03), Color("4d4e59"))
	_cylinder(tea, "CoffeeNozzle", Vector3(-1.8, 1.74, 0.36), 0.04, 0.2, GOLD)
	for x: float in [-0.6, 0.1, 0.8, 1.5, 2.2]:
		_cylinder(tea, "TeaCup", Vector3(x, 1.59, 0.05), 0.095, 0.19, CREAM)
		_cylinder(tea, "TeaCupCoffee", Vector3(x, 1.69, 0.05), 0.074, 0.012, Color("5b392b"))
	_label(tea, "茶歇时间", Vector3(0, 3.1, -0.2), 0.007, GOLD)
	_label(tea, "咖啡管够 · 工作另说", Vector3(0, 2.65, -0.2), 0.0038, CREAM)
	_plant(parent, Vector3(-20.4, 0, -6.8), 1.1)
	_plant(parent, Vector3(-20.4, 0, 7.3), 1.0)

func _lounge(parent: Node3D) -> void:
	var area := Node3D.new()
	area.name = "QuietLounge"
	area.position = Vector3(20.25, 0, -1.5)
	area.rotation.y = -PI * 0.5
	parent.add_child(area)
	_round_box(area, "LoungeRug", Vector3(0, 0.018, 1.0), Vector3(7.1, 0.03, 3.5), 0.28, Color("49445c"))
	for x: float in [-1.85, 1.85]:
		_round_box(area, "SofaBase", Vector3(x, 0.35, 0), Vector3(2.6, 0.5, 1.0), 0.15, Color("473d58"), true)
		_round_box(area, "SofaCushion", Vector3(x, 0.62, 0.07), Vector3(2.4, 0.23, 0.94), 0.16, PURPLE)
		_round_box(area, "SofaBack", Vector3(x, 1.02, -0.41), Vector3(2.55, 0.9, 0.25), 0.12, Color("5f4e72"))
		for side: float in [-1.2, 1.2]:
			_round_box(area, "SofaArm", Vector3(x + side, 0.77, 0.02), Vector3(0.2, 0.45, 1.02), 0.08, Color("5f4e72"))
		for offset: float in [-0.65, 0.65]:
			var cushion := _round_box(area, "ThrowCushion", Vector3(x + offset, 0.93, -0.17), Vector3(0.43, 0.44, 0.16), 0.07, CORAL if offset < 0 else TEAL)
			cushion.rotation.z = offset * 0.2
	_round_box(area, "CoffeeTable", Vector3(0, 0.52, 1.30), Vector3(1.8, 0.14, 0.85), 0.22, WOOD, true)
	for x: float in [-0.62, 0.62]:
		_box(area, "CoffeeTableLeg", Vector3(x, 0.26, 1.30), Vector3(0.08, 0.52, 0.55), GOLD.darkened(0.3))
	_round_box(area, "Magazine", Vector3(0, 0.61, 1.30), Vector3(0.42, 0.035, 0.32), 0.02, CORAL)
	_label(area, "短暂休息", Vector3(0, 2.9, -0.3), 0.0067, GOLD)
	_plant(parent, Vector3(20.3, 0, -7.0), 1.1)

func _photo_corner(parent: Node3D) -> void:
	var photo := Node3D.new()
	photo.name = "EmployeePhotoCorner"
	photo.position = Vector3(20.8, 0, 10.5)
	photo.rotation.y = -PI * 0.5
	parent.add_child(photo)
	_round_box(photo, "PhotoRug", Vector3(0, 0.02, 1.0), Vector3(6.0, 0.03, 3.2), 0.2, Color("664558"))
	_round_box(photo, "PhotoBackdrop", Vector3(0, 1.85, 0), Vector3(5.6, 3.7, 0.2), 0.1, Color("76536c"), true)
	for x: float in [-2.6, 2.6]:
		_box(photo, "BackdropTrim", Vector3(x, 1.85, 0.12), Vector3(0.045, 3.25, 0.03), GOLD)
	for y: float in [0.28, 3.42]:
		_box(photo, "BackdropTrim", Vector3(0, y, 0.12), Vector3(5.2, 0.045, 0.03), GOLD)
	_label(photo, "年度营业微笑", Vector3(0, 2.92, 0.145), 0.0078, GOLD)
	_label(photo, "今天也很像优秀员工", Vector3(0, 0.67, 0.146), 0.0044, CREAM)
	for x: float in [-1.15, 1.15]:
		_sphere(photo, "PhotoSmiley", Vector3(x, 1.85, 0.2), 0.66, GOLD if x < 0 else CORAL)
		for eye: float in [-0.2, 0.2]:
			_sphere(photo, "PhotoEye", Vector3(x + eye, 2.0, 0.81), 0.055, NAVY)
		for index: int in range(7):
			var angle := (index / 6.0) * PI
			_sphere(photo, "PhotoSmile", Vector3(x + cos(angle) * 0.26, 1.72 - sin(angle) * 0.16, 0.82), 0.035, NAVY)
	for index: int in range(8):
		var x := -3.0 if index < 4 else 3.0
		var y := 0.7 + (index % 4) * 0.7
		_sphere(photo, "Balloon", Vector3(x, y, 0.2), 0.32, TEAL if index % 3 == 0 else (CORAL if index % 3 == 1 else GOLD))
	_plant(parent, Vector3(20.5, 0, 15.0), 0.9)

func _entrance(parent: Node3D) -> void:
	_round_box(parent, "EntrancePortal", Vector3(0, 2.7, 16.55), Vector3(5.2, 5.2, 0.38), 0.15, GOLD.darkened(0.2))
	_box(parent, "EntranceDoors", Vector3(0, 2.5, 16.29), Vector3(4.7, 4.8, 0.08), Color("493b53"))
	for x: float in [-1.15, 1.15]:
		_box(parent, "DoorInset", Vector3(x, 2.5, 16.23), Vector3(1.8, 3.8, 0.035), Color("393348"))
		_box(parent, "DoorHandle", Vector3(signf(x) * 0.22, 2.25, 16.17), Vector3(0.055, 0.68, 0.08), GOLD)
	_label(parent, "年度欢乐大会", Vector3(0, 5.0, 16.1), 0.008, GOLD, PI)
	for x: float in [-7.2, 7.2]:
		_round_box(parent, "ReceptionPartition", Vector3(x, 0.88, 15.6), Vector3(4.3, 1.76, 0.22), 0.07, Color("554559"), true)
		_box(parent, "PartitionCap", Vector3(x, 1.8, 15.6), Vector3(4.36, 0.075, 0.29), GOLD)
		_label(parent, "欢迎入场", Vector3(x, 1.13, 15.45), 0.0055, CREAM, PI)
		_plant(parent, Vector3(x * 1.32, 0, 15.8), 1.0)
	for index: int in range(36):
		var x := sin(index * 2.399) * (3.0 + (index % 6) * 1.5)
		var z := 11.4 + (index % 7) * 0.4
		var confetti := _box(parent, "FloorConfetti", Vector3(x, 0.04, z), Vector3(0.08, 0.01, 0.17), GOLD if index % 2 == 0 else CORAL)
		confetti.rotation.y = index * 0.71

func _ceiling_decor(parent: Node3D) -> void:
	for x: float in [-8.8, 8.8]:
		for z: float in [-5.0, 5.5]:
			_chandelier(parent, Vector3(x, 4.75, z))
	for z: float in [-9.6, 10.8]:
		var previous := Vector3(-21, 5.35, z)
		for index: int in range(1, 29):
			var current := Vector3(-21.0 + index * 1.5, 5.35 - sin(index / 28.0 * PI) * 0.42, z)
			_beam(parent, "FestoonWire", previous, current, 0.014, Color("302b3c"))
			_sphere(parent, "FestoonBulb", current + Vector3.DOWN * 0.07, 0.065, GOLD if index % 3 else CORAL, 0.65)
			previous = current

func _abstract_banquet(parent: Node3D) -> void:
	# Oversized food and flowers stay above or inside existing solid footprints.
	# Navigation and chair collision envelopes remain unchanged.
	for side: int in [-1, 1]:
		var flower := Node3D.new()
		flower.name = "GiantCrookedWelcomeFlower"
		flower.position = Vector3(side * 8.4, 0, -15.25)
		parent.add_child(flower)
		_beam(flower, "BentFlowerStalk", Vector3.ZERO, Vector3(side * -0.4, 2.7, 0), 0.15, TEAL)
		_beam(flower, "BentFlowerNeck", Vector3(side * -0.4, 2.7, 0), Vector3(side * 0.45, 4.4, 0), 0.14, TEAL)
		var face := Vector3(side * 0.45, 4.65, 0)
		for index: int in range(7):
			var angle := index * TAU / 7.0
			var petal := _sphere(flower, "BigUnequalPetal", face + Vector3(sin(angle) * 0.95, cos(angle) * 0.95, 0), 0.6, CORAL if index % 2 == 0 else GOLD)
			petal.scale = Vector3(0.75, 1.15 + (index % 3) * 0.13, 0.3)
			petal.rotation.z = -angle
		_sphere(flower, "FlowerFace", face + Vector3(0, 0, 0.13), 0.69, CREAM)
		for eye: int in [-1, 1]:
			var eyeball := _sphere(flower, "UnequalEye", face + Vector3(eye * 0.23, 0.15 + eye * 0.08, 0.76), 0.085 if eye < 0 else 0.12, INK)
			eyeball.scale.y = 1.5
		var mouth := _round_box(flower, "DeadpanMouth", face + Vector3(0, -0.22, 0.78), Vector3(0.35, 0.055, 0.04), 0.02, INK)
		mouth.rotation.z = side * 0.16
		var leaf := _sphere(flower, "GiantLeaf", Vector3(-side * 0.7, 1.95, 0), 0.6, TEAL)
		leaf.scale = Vector3(1.5, 0.45, 0.32)
		leaf.rotation.z = side * 0.5
	for x: float in [-13.2, -4.4, 4.4, 13.2]:
		for z: float in [-5.0, 2.0, 9.0]:
			var a := x + z
			var stem := Vector3(x + sin(a) * 0.2, 2.3 + absf(sin(a)) * 0.45, z)
			_beam(parent, "TableNoodleStem", Vector3(x, 1.45, z), stem, 0.045, TEAL)
			var bloom := _sphere(parent, "TableDumplingFlower", stem, 0.3, CORAL if sin(a) < 0 else GOLD)
			bloom.scale = Vector3(1.2, 0.8, 0.65)
			for eye: float in [-0.095, 0.095]:
				_sphere(parent, "TinyFoodEye", stem + Vector3(eye, 0.02, 0.23), 0.027, INK)
	for index: int in range(3):
		var noodle := Node3D.new()
		noodle.name = "FloatingNoodleChandelier"
		noodle.position = Vector3((index - 1) * 7.2, 5.1, -4.0)
		noodle.rotation.z = (index - 1) * 0.16
		parent.add_child(noodle)
		var previous := Vector3(-1.7, 0, 0)
		for segment: int in range(1, 21):
			var current := Vector3(-1.7 + segment * 0.17, sin(segment * 0.52) * 0.25, cos(segment * 0.52) * 0.25)
			_beam(noodle, "NoodleTube", previous, current, 0.12, CREAM)
			previous = current
		for side: int in [-1, 1]:
			_beam(noodle, "FloatingChopstick", Vector3(side * 0.35, 0.45, -0.65), Vector3(side * 0.65, 0.2, 0.75), 0.055, CORAL)

func _chandelier(parent: Node3D, pos: Vector3) -> void:
	_cylinder(parent, "ChandelierStem", pos + Vector3.UP * 0.5, 0.035, 1.0, GOLD.darkened(0.2))
	_cylinder(parent, "ChandelierHub", pos, 0.2, 0.22, GOLD)
	for index: int in range(8):
		var angle := index * TAU / 8.0
		var radial := Vector3(sin(angle), 0, cos(angle))
		_beam(parent, "ChandelierArm", pos, pos + radial, 0.026, GOLD)
		_cylinder(parent, "LampShade", pos + radial + Vector3.UP * 0.1, 0.18, 0.33, Color("b8a17e"))
		_cylinder(parent, "LampGlow", pos + radial + Vector3.DOWN * 0.075, 0.16, 0.035, Color("e4bc7b"), false, 0.7)
	_sphere(parent, "ChandelierDrop", pos + Vector3.DOWN * 0.3, 0.1, GOLD)

func _column(parent: Node3D, pos: Vector3) -> void:
	_round_box(parent, "ColumnFoot", pos + Vector3.UP * 0.15, Vector3(1, 0.3, 1), 0.08, WOOD)
	_box(parent, "Pilaster", pos + Vector3.UP * 2.8, Vector3(0.64, 5.3, 0.66), Color("474052"), true)
	for x: float in [-0.21, 0.21]:
		_box(parent, "ColumnFlute", pos + Vector3(x, 2.8, 0.34), Vector3(0.035, 4.85, 0.025), GOLD.darkened(0.25))
	_round_box(parent, "ColumnCapital", pos + Vector3.UP * 5.45, Vector3(0.98, 0.24, 1), 0.06, GOLD.darkened(0.18))

func _wall_sconce(parent: Node3D, pos: Vector3, side: int) -> void:
	_round_box(parent, "SconceBackplate", pos, Vector3(0.08, 0.7, 0.26), 0.04, GOLD)
	var inward := Vector3(-side * 0.2, 0, 0)
	_cylinder(parent, "SconceShade", pos + inward, 0.19, 0.42, Color("a68c76"))
	_cylinder(parent, "SconceGlow", pos + inward + Vector3.DOWN * 0.22, 0.17, 0.025, Color("e6ba7c"), false, 0.5)

func _plant(parent: Node3D, pos: Vector3, scale_factor: float = 1.0) -> void:
	var plant := Node3D.new()
	plant.name = "PottedPalm"
	plant.position = pos
	plant.scale = Vector3.ONE * scale_factor
	parent.add_child(plant)
	_cylinder(plant, "PlanterFoot", Vector3(0, 0.08, 0), 0.4, 0.16, Color("65514a"))
	_cylinder(plant, "Planter", Vector3(0, 0.38, 0), 0.43, 0.65, Color("9b7864"), true)
	_cylinder(plant, "PlanterRim", Vector3(0, 0.71, 0), 0.455, 0.09, GOLD.darkened(0.2))
	_cylinder(plant, "Soil", Vector3(0, 0.76, 0), 0.39, 0.025, Color("493c35"))
	for index: int in range(7):
		var angle := index * TAU / 7.0
		var leaf_pos := Vector3(sin(angle) * 0.35, 1.35 + (index % 3) * 0.22, cos(angle) * 0.35)
		_beam(plant, "PlantStem", Vector3(0, 0.75, 0), leaf_pos, 0.022, Color("4f7258"))
		var leaf := _sphere(plant, "PalmLeaf", leaf_pos, 0.31, Color("5f886c") if index % 2 else Color("719075"))
		leaf.scale = Vector3(0.55, 1.65, 0.42)
		leaf.rotation = Vector3(cos(angle) * 0.6, 0, -sin(angle) * 0.6)

func _gift(parent: Node3D, pos: Vector3, size: float, tint: Color) -> void:
	_round_box(parent, "GiftBox", pos, Vector3.ONE * size, size * 0.07, tint)
	_round_box(parent, "GiftLid", pos + Vector3.UP * size * 0.46, Vector3(size * 1.06, size * 0.12, size * 1.06), size * 0.05, tint.lightened(0.08))
	_box(parent, "GiftRibbonA", pos + Vector3.UP * size * 0.53, Vector3(size * 0.14, size * 0.035, size * 1.065), GOLD)
	_box(parent, "GiftRibbonB", pos + Vector3.UP * size * 0.54, Vector3(size * 1.065, size * 0.035, size * 0.14), GOLD)
	_box(parent, "GiftFrontRibbon", pos + Vector3(0, 0, size * 0.508), Vector3(size * 0.14, size, size * 0.025), GOLD)
	for side: int in [-1, 1]:
		var bow := _sphere(parent, "GiftBow", pos + Vector3(side * size * 0.12, size * 0.62, 0), size * 0.12, GOLD)
		bow.scale = Vector3(1.15, 0.45, 0.7)

func _cupcake(parent: Node3D, pos: Vector3, tint: Color) -> void:
	_cylinder(parent, "CupcakePaper", pos + Vector3.UP * 0.08, 0.075, 0.16, tint)
	_sphere(parent, "CupcakeIcing", pos + Vector3.UP * 0.17, 0.085, CREAM)
	_sphere(parent, "CupcakeCherry", pos + Vector3.UP * 0.25, 0.025, CORAL)

func _floor_marker(parent: Node3D, pos: Vector3, tint: Color) -> void:
	_cylinder(parent, "InteractionMarkerEdge", pos, 0.63, 0.018, tint.darkened(0.1))
	_cylinder(parent, "InteractionMarkerInset", pos + Vector3.UP * 0.011, 0.56, 0.014, Color("3f3d4d"))
	for x: float in [-0.14, 0.14]:
		_round_box(parent, "FootprintMarker", pos + Vector3(x, 0.025, 0), Vector3(0.12, 0.01, 0.3), 0.04, tint)

func _label(parent: Node3D, value: String, pos: Vector3, pixels: float, tint: Color, yaw: float = 0.0) -> Label3D:
	var label := Label3D.new()
	label.name = "VenueSign"
	label.text = value
	label.font = _font
	label.font_size = 64
	label.outline_size = 3
	label.outline_modulate = NAVY.darkened(0.2)
	label.pixel_size = pixels
	label.modulate = tint
	label.position = pos
	label.rotation.y = yaw
	label.no_depth_test = false
	label.double_sided = true
	parent.add_child(label)
	return label

func _material(tint: Color, glow: float = 0.0) -> StandardMaterial3D:
	var key := tint.to_html() + ":" + str(glow)
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.76
	if glow > 0:
		material.emission_enabled = true
		material.emission = tint
		material.emission_energy_multiplier = glow
	_materials[key] = material
	return material

func _instance(parent: Node3D, label: String, pos: Vector3, key: String, mesh: Mesh, tint: Color, glow: float = 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.position = pos
	instance.mesh = mesh
	instance.material_override = _material(tint, glow)
	parent.add_child(instance)
	var batch_key := key + ":" + tint.to_html() + ":" + str(glow)
	if not _batches.has(batch_key):
		_batches[batch_key] = []
	_batches[batch_key].append(instance)
	return instance

func _box(parent: Node3D, label: String, pos: Vector3, size: Vector3, tint: Color, solid: bool = false, glow: float = 0.0) -> MeshInstance3D:
	var key := "box:" + str(size)
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		_meshes[key] = mesh
	var instance := _instance(parent, label, pos, key, _meshes[key], tint, glow)
	if solid:
		_box_collider(instance, Vector3.ZERO, size)
	return instance

func _round_box(parent: Node3D, label: String, pos: Vector3, size: Vector3, radius: float, tint: Color, solid: bool = false, glow: float = 0.0) -> MeshInstance3D:
	var key := "round:" + str(size) + ":" + str(radius)
	if not _meshes.has(key):
		_meshes[key] = _rounded_mesh(size, radius)
	var instance := _instance(parent, label, pos, key, _meshes[key], tint, glow)
	if solid:
		_box_collider(instance, Vector3.ZERO, size)
	return instance

func _rounded_mesh(size: Vector3, radius: float) -> ArrayMesh:
	# Rounded footprint and four vertical rings produce genuine bevel geometry.
	var r := minf(radius, minf(size.x, size.z) * 0.48)
	var bevel := minf(0.035, size.y * 0.18)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var hy := size.y * 0.5
	var outline: Array[Vector3] = []
	var normals: Array[Vector3] = []
	for corner: int in range(4):
		var cx := hx - r if corner == 0 or corner == 3 else -hx + r
		var cz := hz - r if corner < 2 else -hz + r
		for step: int in range(5):
			var angle := corner * PI * 0.5 + step * PI * 0.125
			var normal := Vector3(cos(angle), 0, sin(angle))
			outline.append(Vector3(cx + normal.x * r, 0, cz + normal.z * r))
			normals.append(normal)
	var vertices := PackedVector3Array()
	var vertex_normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var count := outline.size()
	for ring: int in range(4):
		var y := -hy if ring == 0 else (-hy + bevel if ring == 1 else (hy - bevel if ring == 2 else hy))
		var inset := bevel if ring == 0 or ring == 3 else 0.0
		for index: int in range(count):
			vertices.append(outline[index] - normals[index] * inset + Vector3.UP * y)
			var normal := normals[index]
			if ring == 0:
				normal = (normal + Vector3.DOWN).normalized()
			elif ring == 3:
				normal = (normal + Vector3.UP).normalized()
			vertex_normals.append(normal)
	for ring: int in range(3):
		for index: int in range(count):
			var nxt := (index + 1) % count
			var a := ring * count + index
			var b := ring * count + nxt
			var c := (ring + 1) * count + index
			var d := (ring + 1) * count + nxt
			indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	for top: int in [0, 1]:
		var center := vertices.size()
		var y := hy if top == 1 else -hy
		var normal := Vector3.UP if top == 1 else Vector3.DOWN
		vertices.append(Vector3(0, y, 0))
		vertex_normals.append(normal)
		var start := vertices.size()
		for index: int in range(count):
			vertices.append(outline[index] - normals[index] * bevel + Vector3.UP * y)
			vertex_normals.append(normal)
		for index: int in range(count):
			var nxt := (index + 1) % count
			if top == 1:
				indices.append_array(PackedInt32Array([center, start + index, start + nxt]))
			else:
				indices.append_array(PackedInt32Array([center, start + nxt, start + index]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = vertex_normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

func _box_collider(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "SolidBody"
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)

func _cylinder(parent: Node3D, label: String, pos: Vector3, radius: float, height: float, tint: Color, solid: bool = false, glow: float = 0.0) -> MeshInstance3D:
	var key := "cylinder:" + str(radius) + ":" + str(height)
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 24
		_meshes[key] = mesh
	var instance := _instance(parent, label, pos, key, _meshes[key], tint, glow)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var collision := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		collision.shape = shape
		body.add_child(collision)
		instance.add_child(body)
	return instance

func _sphere(parent: Node3D, label: String, pos: Vector3, radius: float, tint: Color, glow: float = 0.0) -> MeshInstance3D:
	var key := "sphere:" + str(radius)
	if not _meshes.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 16
		mesh.rings = 8
		_meshes[key] = mesh
	return _instance(parent, label, pos, key, _meshes[key], tint, glow)

func _beam(parent: Node3D, label: String, start: Vector3, end: Vector3, radius: float, tint: Color) -> void:
	var beam := _cylinder(parent, label, (start + end) * 0.5, radius, start.distance_to(end), tint)
	beam.quaternion = Quaternion(Vector3.UP, (end - start).normalized())

func _batch_static(parent: Node3D) -> void:
	var inverse := parent.global_transform.affine_inverse()
	for key: String in _batches:
		var instances: Array = _batches[key]
		if instances.size() < 3:
			continue
		var first: MeshInstance3D = instances[0]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = first.mesh
		multi.instance_count = instances.size()
		for index: int in range(instances.size()):
			var instance: MeshInstance3D = instances[index]
			multi.set_instance_transform(index, inverse * instance.global_transform)
			# Rendering now belongs to MultiMesh; preserve collision bodies and
			# attached decorations in world space before freeing the source mesh.
			for child in instance.get_children():
				child.reparent(parent, true)
			instance.queue_free()
		var batch := MultiMeshInstance3D.new()
		batch.name = "StaticBatch"
		batch.multimesh = multi
		batch.material_override = first.material_override
		parent.add_child(batch)
