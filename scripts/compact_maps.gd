extends RefCounted
## Three compact, independently laid-out venues for 2–4 human players.
## Geometry is made with WorldBuilder's shared meshes and material cache.

const INK := Color("273b40")
const PAPER := Color("f7e8c5")
const MINT := Color("8acbb3")
const ORANGE := Color("ef9564")
const LILAC := Color("b5a0d0")
const GOLD := Color("f3c35e")

func build(kit, hall: Node3D, map_id: String) -> Dictionary:
	assert(map_id in ["shop_small", "laundry_small", "station_small"])
	var color: Color = MINT if map_id == "shop_small" else (LILAC if map_id == "laundry_small" else Color("9ebad1"))
	var title: String = {"shop_small": "加班便利店", "laundry_small": "一只袜子洗衣房", "station_small": "末班车候车室"}[map_id]
	kit._lighting(hall)
	_room(kit, hall, title, color)
	match map_id:
		"shop_small": _shop(kit, hall)
		"laundry_small": _laundry(kit, hall)
		"station_small": _station(kit, hall)
	return _layout(kit, hall, map_id, title, color)

func _room(kit, hall: Node3D, title: String, color: Color) -> void:
	kit._box(hall, "CompactSolidFloor", Vector3(0, -0.22, 0), Vector3(30, 0.44, 26), color.darkened(0.13), true)
	for x in range(-7, 8):
		kit._box(hall, "FloorTileSeam", Vector3(x * 2.0, 0.012, 0), Vector3(0.025, 0.012, 25.5), INK.lightened(0.25))
	for z in range(-6, 7):
		kit._box(hall, "FloorTileSeam", Vector3(0, 0.014, z * 2.0), Vector3(29.5, 0.012, 0.025), INK.lightened(0.25))
	kit._box(hall, "MainAisle", Vector3(0, 0.022, 0), Vector3(2.5, 0.018, 24.2), PAPER.darkened(0.14))
	for x: float in [-1.28, 1.28]:
		kit._box(hall, "AisleEdge", Vector3(x, 0.035, 0), Vector3(0.065, 0.016, 24.1), GOLD)
	for z: float in [-6, 4]:
		kit._box(hall, "CrossAisle", Vector3(0, 0.02, z), Vector3(28.8, 0.018, 1.55), color.lightened(0.28))
	for x: float in [-15.0, 15.0]:
		kit._box(hall, "SideWall", Vector3(x, 2.8, 0), Vector3(0.4, 5.6, 26.4), INK, true)
		kit._box(hall, "SideWallStripe", Vector3(x-signf(x)*0.23, 2.65, 0), Vector3(0.08, 0.18, 25.8), color)
	for z: float in [-13.0, 13.0]:
		kit._box(hall, "EndWall", Vector3(0, 2.8, z), Vector3(30.4, 5.6, 0.4), INK, true)
		kit._box(hall, "WallTrim", Vector3(0, 4.8, z-signf(z)*0.23), Vector3(29.5, 0.1, 0.07), GOLD)
	# High signs remain above heads and the spawn camera corridor.
	kit._round_box(hall, "VenueSign", Vector3(0, 4.88, -12.72), Vector3(8.1, 0.68, 0.16), 0.10, PAPER)
	kit._label(hall, title, Vector3(0, 4.9, -12.6), 0.007, INK)
	for x: float in [-12.5, 12.5]:
		for z: float in [-8.0, 0.0, 8.0]:
			kit._round_box(hall, "WallNotice", Vector3(x, 3.4, z), Vector3(0.10, 1.0, 1.5), 0.08, PAPER)
	for x: float in [-9.0, 0.0, 9.0]:
		kit._box(hall, "CeilingBeam", Vector3(x, 5.45, 0), Vector3(0.22, 0.16, 25.5), GOLD.darkened(0.25))
		for z: float in [-6.0, 5.0]:
			var lamp: MeshInstance3D = kit._sphere(hall, "SoftCeilingLamp", Vector3(x, 5.15, z), 0.48, PAPER, 0.12)
			lamp.scale = Vector3(1.1, 0.42, 0.8)

func _counter(kit, hall: Node3D, id: String, title: String, at: Vector3, color: Color, deposit: bool) -> Dictionary:
	var node := Node3D.new()
	node.name = ("Deposit_" if deposit else "Pickup_") + id
	node.position = at
	node.rotation.y = PI if deposit else 0.0
	hall.add_child(node)
	kit._round_box(node, "SolidCounter", Vector3(0, 0.68, 0), Vector3(2.6, 1.36, 1.15), 0.14, color, true)
	kit._round_box(node, "CreamCounterTop", Vector3(0, 1.43, 0), Vector3(2.85, 0.15, 1.35), 0.12, PAPER, true)
	kit._box(node, "CounterFace", Vector3(0, 0.75, 0.6), Vector3(2.1, 0.62, 0.04), INK)
	kit._label(node, "兑 奖" if deposit else "领 券", Vector3(0, 0.77, 0.63), 0.0047, PAPER)
	kit._beam(node, "UnevenSignPost", Vector3(-0.9, 1.5, -0.2), Vector3(-0.72, 2.8, -0.2), 0.055, INK)
	var board: MeshInstance3D = kit._round_box(node, "WonkyCounterSign", Vector3(0, 2.78, -0.2), Vector3(2.8, 0.66, 0.15), 0.10, INK)
	board.rotation.z = 0.035 if deposit else -0.035
	kit._label(node, title, Vector3(0, 2.8, -0.11), 0.0055, PAPER)
	var duck: MeshInstance3D = kit._sphere(node, "CounterBean", Vector3(0.72, 1.68, 0), 0.22, GOLD)
	duck.scale = Vector3(1.1, 0.85, 1.0)
	kit._sphere(node, "CounterBeanEye", Vector3(0.72, 1.72, 0.2), 0.055, INK)
	kit._floor_marker(node, Vector3(0, 0.035, 1.6), color)
	return {"id": id, "name": title, "position": at + Vector3(0, 0, -1.6 if deposit else 1.6), "queue_axis": Vector3.RIGHT, "node": node}

func _shop(kit, hall: Node3D) -> void:
	for side: int in [-1, 1]:
		var shelf := Node3D.new()
		shelf.name = "CrookedSnackShelf"
		shelf.position = Vector3(side * 5.0, 0, -1.0)
		hall.add_child(shelf)
		kit._round_box(shelf, "ShelfSolidCore", Vector3(0, 1.2, 0), Vector3(3.2, 2.4, 4.0), 0.18, INK, true)
		for y: float in [0.5, 1.15, 1.8]:
			kit._box(shelf, "ShelfLedge", Vector3(0, y, 0), Vector3(3.5, 0.12, 4.15), PAPER)
			for z: float in [-1.3, -0.4, 0.5, 1.4]:
				var box: MeshInstance3D = kit._round_box(shelf, "LeaningSnackBox", Vector3(side * 1.5, y + 0.25, z), Vector3(0.38, 0.46, 0.48), 0.06, ORANGE if int(y*10+z*10)%2==0 else MINT)
				box.rotation.z = side * 0.08
				kit._sphere(shelf, "SnackBoxEye", Vector3(side * 1.72, y + 0.31, z), 0.055, INK)
			for x: float in [-1.0, 0.0, 1.0]:
				var package: MeshInstance3D = kit._round_box(shelf, "FrontSnackPackage", Vector3(x, y + 0.28, 2.11), Vector3(0.64, 0.50, 0.18), 0.06, GOLD if x==0 else (MINT if x<0 else ORANGE))
				package.rotation.z = side * (x+0.5) * 0.08
				kit._box(shelf, "SnackLabel", Vector3(x, y + 0.28, 2.22), Vector3(0.31, 0.19, 0.025), PAPER)
		kit._round_box(shelf, "ShelfTopSign", Vector3(0, 2.8, 0), Vector3(3.5, 0.6, 1.3), 0.15, ORANGE)
		kit._label(shelf, "临期快乐" if side < 0 else "加班补给", Vector3(0, 2.8, 0.72), 0.006, INK)
	# A grumpy takeaway cup leans above the central aisle; it has no collision.
	var cup := Node3D.new()
	cup.name = "GiantGrumpyDrink"
	cup.position = Vector3(0, 4.1, -6.2)
	hall.add_child(cup)
	var body: MeshInstance3D = kit._cylinder(cup, "CupBody", Vector3.ZERO, 0.85, 1.5, PAPER)
	body.rotation.z = 0.17
	kit._cylinder(cup, "CupLid", Vector3(-0.12, 0.73, 0), 0.95, 0.13, ORANGE)
	kit._beam(cup, "BentStraw", Vector3(0, 0.8, 0), Vector3(0.55, 1.8, 0), 0.10, MINT)
	for eye: float in [-0.26, 0.26]:
		kit._sphere(cup, "CupUnhappyEye", Vector3(eye, 0.2, 0.8), 0.08, INK)
	kit._box(cup, "CupMouth", Vector3(0, -0.19, 0.83), Vector3(0.42, 0.07, 0.04), INK)
	for side: int in [-1, 1]:
		var fridge := Node3D.new()
		fridge.name = "SighingColdCabinet"
		fridge.position = Vector3(side*14.0, 0, 1.5)
		hall.add_child(fridge)
		kit._round_box(fridge, "ColdCabinetSolid", Vector3(0, 1.45, 0), Vector3(1.2, 2.9, 4.8), 0.16, LILAC, true)
		kit._round_box(fridge, "GlassCabinetFront", Vector3(-side*0.63, 1.55, 0), Vector3(0.08, 2.1, 4.25), 0.04, Color("c8e5da"))
		for z: float in [-1.4, -0.5, 0.4, 1.3]:
			for y: float in [0.75, 1.5, 2.2]:
				kit._round_box(fridge, "CabinetDrink", Vector3(-side*0.7, y, z), Vector3(0.1, 0.38, 0.32), 0.05, ORANGE if y<1.0 else MINT)
		kit._sphere(fridge, "CabinetEye", Vector3(-side*0.67, 2.75, 0), 0.12, INK)

func _laundry(kit, hall: Node3D) -> void:
	for side: int in [-1, 1]:
		var machine := Node3D.new()
		machine.name = "SmallWonkyWasher"
		machine.position = Vector3(side * 5.0, 0, -1.0)
		hall.add_child(machine)
		kit._round_box(machine, "WasherSolidBody", Vector3(0, 1.35, 0), Vector3(3.2, 2.7, 4.0), 0.25, MINT if side < 0 else LILAC, true)
		kit._round_box(machine, "WasherBrow", Vector3(0, 2.75, 0), Vector3(3.45, 0.48, 4.2), 0.15, ORANGE)
		var rim: MeshInstance3D = kit._cylinder(machine, "WasherFaceRim", Vector3(0, 1.4, 2.08), 0.9, 0.16, INK)
		rim.rotation_degrees.x = 90
		var window: MeshInstance3D = kit._cylinder(machine, "WasherWindow", Vector3(0, 1.4, 2.18), 0.73, 0.07, Color("86bcb6"))
		window.rotation_degrees.x = 90
		var sock: MeshInstance3D = kit._round_box(machine, "LostSockInWindow", Vector3(0, 1.42, 2.23), Vector3(0.44, 0.8, 0.04), 0.08, PAPER)
		sock.rotation.z = side * 0.32
		for eye: int in [-1, 1]:
			kit._sphere(machine, "WasherEye", Vector3(eye * 0.42, 3.1, 0.7), 0.24, PAPER)
			kit._sphere(machine, "WasherPupil", Vector3(eye * 0.42, 3.1, 0.91), 0.08, INK)
		kit._label(machine, "袜子去哪了", Vector3(0, 2.55, 2.12), 0.0048, INK)
	for index in range(12):
		var at := Vector3(-12.0 + index * 2.2, 4.0 + (index % 3) * 0.48, -4.8 + (index % 4) * 2.6)
		var bubble: MeshInstance3D = kit._sphere(hall, "HangingSoapBubble", at, 0.19 + (index % 3)*0.08, PAPER)
		bubble.scale = Vector3(1.0, 0.86, 1.05)
	kit._beam(hall, "CrookedClothesLine", Vector3(-12, 4.8, 1), Vector3(12, 4.35, 1), 0.055, INK)
	for side: int in [-1, 1]:
		var sock := Node3D.new()
		sock.name = "GiganticHangingSock"
		sock.position = Vector3(side * 10.0, 4.3, 1.0)
		sock.rotation.z = side * 0.18
		hall.add_child(sock)
		kit._round_box(sock, "SockLeg", Vector3(0, -0.55, 0), Vector3(0.75, 1.3, 0.18), 0.12, ORANGE)
		kit._round_box(sock, "SockToe", Vector3(side * 0.23, -1.15, 0), Vector3(1.2, 0.5, 0.2), 0.12, ORANGE)
		kit._sphere(sock, "SockEye", Vector3(0, -0.52, 0.12), 0.06, INK)

func _station(kit, hall: Node3D) -> void:
	for side: int in [-1, 1]:
		var bench := Node3D.new()
		bench.name = "NeverDepartingBench"
		bench.position = Vector3(side * 5.0, 0, -1.0)
		hall.add_child(bench)
		kit._round_box(bench, "SolidBench", Vector3(0, 0.68, 0), Vector3(3.2, 1.36, 4.0), 0.24, LILAC if side < 0 else MINT, true)
		for z: float in [-1.25, 0.0, 1.25]:
			kit._round_box(bench, "SeatCushion", Vector3(0, 1.4, z), Vector3(2.9, 0.2, 1.05), 0.12, PAPER)
			var back: MeshInstance3D = kit._round_box(bench, "BentSeatBack", Vector3(side * 1.1, 1.9, z), Vector3(0.28, 1.0, 1.1), 0.09, ORANGE)
			back.rotation.z = side * -0.14
		kit._beam(bench, "BentCanopyPole", Vector3(0, 1.4, 0), Vector3(side * 0.3, 3.6, 0), 0.12, INK)
		var cloud: MeshInstance3D = kit._sphere(bench, "SleepyCanopy", Vector3(side * 0.3, 3.75, 0), 1.3, PAPER)
		cloud.scale = Vector3(1.1, 0.32, 1.55)
		for eye: float in [-0.3, 0.3]:
			kit._sphere(bench, "CanopyEye", Vector3(eye, 3.8, 1.8), 0.09, INK)
	# The clock is wall-mounted, leaving all queue and navigation positions open.
	var clock := Node3D.new()
	clock.name = "FiveMinutesLateClock"
	clock.position = Vector3(0, 3.1, -12.45)
	clock.rotation.z = -0.12
	hall.add_child(clock)
	var rim: MeshInstance3D = kit._cylinder(clock, "ClockRim", Vector3.ZERO, 1.25, 0.18, ORANGE)
	rim.rotation_degrees.x = 90
	var face: MeshInstance3D = kit._cylinder(clock, "ClockFace", Vector3(0, 0, 0.12), 1.06, 0.08, PAPER)
	face.rotation_degrees.x = 90
	kit._beam(clock, "ShortClockHand", Vector3(0, 0, 0.19), Vector3(-0.5, 0.1, 0.19), 0.05, INK)
	kit._beam(clock, "LongClockHand", Vector3(0, 0, 0.2), Vector3(0.15, 0.77, 0.2), 0.035, INK)
	kit._label(clock, "永远晚点", Vector3(0, -0.58, 0.22), 0.0041, INK)
	for x: float in [-10.5, 10.5]:
		var board: MeshInstance3D = kit._round_box(hall, "DepartureBoard", Vector3(x, 4.0, -9.0), Vector3(4.0, 0.9, 0.18), 0.10, INK)
		board.rotation.z = -0.09 if x < 0 else 0.09
		kit._label(hall, "末班：再等等" if x < 0 else "站台：也许是这边", Vector3(x, 4.02, -8.86), 0.0048, GOLD)

func _layout(kit, hall: Node3D, id: String, title: String, color: Color) -> Dictionary:
	var pickup_names: Array = {"shop_small": ["泡面福利", "热食补贴", "临期快乐", "加班饮料"], "laundry_small": ["泡泡补贴", "袜子失物", "洗衣奖金", "柔顺津贴"], "station_small": ["晚点安慰", "候车补贴", "末班车票", "云朵零食"]}[id]
	var pickups: Array[Dictionary] = []
	var deposits: Array[Dictionary] = []
	for i in range(4):
		var x: float = [-10.5, -3.5, 3.5, 10.5][i]
		pickups.append(_counter(kit, hall, "pickup_%d"%i, pickup_names[i], Vector3(x, 0, -11.0), color if i%2==0 else ORANGE, false))
	for i in range(3):
		var x: float = [-9.0, 0.0, 9.0][i]
		deposits.append(_counter(kit, hall, "deposit_%d"%i, "下班兑奖", Vector3(x, 0, 11.2), GOLD, true))
	var leisure: Array[Dictionary] = [
		{"id": "left", "name": "左侧发呆区", "position": Vector3(-12, 0, 1)},
		{"id": "right", "name": "右侧歇脚区", "position": Vector3(12, 0, 1)},
		{"id": "front", "name": "活动公告前", "position": Vector3(0, 0, -6)},
		{"id": "back", "name": "下班等候区", "position": Vector3(0, 0, 8)},
	]
	var points: Array[Vector3] = []
	for z: float in [-9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0]:
		for x: float in [-12.0, -8.0, -4.0, 0.0, 4.0, 8.0, 12.0]:
			if absf(absf(x)-5.0)<2.0 and z>=-3.4 and z<=1.4:
				continue
			points.append(Vector3(x, 0, z))
	for target: Dictionary in pickups + deposits + leisure:
		points.append(target["position"])
	var spawns: Array[Vector3] = []
	for z: float in [-7.0, -3.0, 1.0, 5.0, 8.0]:
		for x: float in [-12.0, -8.0, 0.0, 8.0, 12.0]:
			if x==0.0 and z==5.0:
				continue
			spawns.append(Vector3(x, 0, z))
	return {
		"map_id": id, "map_name": title, "pickups": pickups, "deposits": deposits,
		"leisure_points": leisure, "waypoints": points, "bot_spawns": spawns,
		"spawn": Vector3(0, 0, 5.5), "stage_position": Vector3(0, 0, -6),
		"bounds": Vector2(15, 13),
		"lobby_view": {"position": Vector3(2.2, 2.6, 7.0), "target": Vector3(-0.4, 1.3, -3.0)},
		"prize_sites": [
			{"position": Vector3(0, 0, -6), "location": "公告旁的中央通道"},
			{"position": Vector3(-8, 0, -6), "location": "西侧过道"},
			{"position": Vector3(8, 0, 4), "location": "东侧过道"},
			{"position": Vector3(0, 0, 8), "location": "下班等候区"}],
		"test_positions": {"wall_start": Vector3(11.8, 0, 11.7), "wall_limit": 12.52, "table_start": Vector3(5, 0, 3), "table_limit": 1.25, "screenshot_spawn": Vector3(0, 0, 5.5)},
		"capture_views": {"hall": {"position": Vector3(-12, 10.0, 11), "target": Vector3(0, 0.8, -1)}, "stage": {"position": Vector3(1, 3.0, -5), "target": Vector3(0, 3.5, -12)}, "tables": {"position": Vector3(0, 2.6, 7), "target": Vector3(5, 1.5, -1)}, "photo": {"position": Vector3(-9, 3, 7), "target": Vector3(0, 2, -4)}}
	}
