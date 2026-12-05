extends RefCounted
## Two purpose-built layouts share the same collision and static batching kit.
## Decorative distortion never changes the safe walking surface.

const INK := Color("273f48")
const PAPER := Color("f8e9bd")
const MINT := Color("83cbb8")
const ORANGE := Color("ed9162")
const LAVENDER := Color("b5a4d5")
const SKY := Color("9bbfd7")

func build(kit, parent: Node3D, map_id: String) -> Dictionary:
	if map_id == "station":
		return _station(kit, parent)
	return _laundry(kit, parent)

func _atmosphere(kit, parent: Node3D, open_sky: bool) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("b5d7e0") if open_sky else Color("94c8bd")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("d4e6ef") if open_sky else Color("e0f0d7")
	environment.ambient_light_energy = 0.20
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.name = "CloudDaylight" if open_sky else "LaundryDaylight"
	world.environment = environment
	parent.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "AfternoonSun"
	sun.rotation_degrees = Vector3(-55, -28, 0)
	sun.light_color = Color("fff0cf")
	sun.light_energy = 0.28
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	sun.shadow_bias = 0.06
	parent.add_child(sun)
	kit._box(parent, "SafeContinuousFoundation", Vector3(0, -0.24, 0), Vector3(44, 0.48, 34), Color("89a594") if not open_sky else Color("8e849c"), true)
	for side: int in [-1, 1]:
		kit._box(parent, "SafeSideBoundary", Vector3(side * 22, 0.8, 0), Vector3(0.4, 1.6, 34.4), MINT if not open_sky else LAVENDER, true)
		kit._box(parent, "SafeEndBoundary", Vector3(0, 0.8, side * 17), Vector3(44.4, 1.6, 0.4), MINT if not open_sky else LAVENDER, true)
		kit._box(parent, "BoundaryCreamCap", Vector3(side * 21.96, 1.64, 0), Vector3(0.5, 0.12, 34.4), PAPER)
		kit._box(parent, "BoundaryCreamCap", Vector3(0, 1.64, side * 16.96), Vector3(44.4, 0.12, 0.5), PAPER)

func _laundry(kit, parent: Node3D) -> Dictionary:
	_atmosphere(kit, parent, false)
	# Broad checker tiles and orange ducts give the factory its own silhouette.
	for x: int in range(-5, 6):
		for z: int in range(-4, 5):
			kit._box(parent, "LaundryFloorTile", Vector3(x * 4.0, 0.008, z * 4.0), Vector3(3.97, 0.012, 3.97), Color("85ac9b") if (x + z) % 2 == 0 else Color("9fb6a7"))
	for x: float in [-8.5, 8.5]:
		for z: float in [-5.0, 5.5]:
			_washer(kit, parent, Vector3(x, 0, z), 1 if z < 0 else -1)
	for side: int in [-1, 1]:
		for z: float in [-13.5, -1.0, 11.5]:
			kit._cylinder(parent, "OrangeDrainPipe", Vector3(side * 21.25, 2.9, z), 0.18, 5.8, ORANGE)
			kit._sphere(parent, "DrainElbow", Vector3(side * 21.25, 5.85, z), 0.23, ORANGE)
		kit._beam(parent, "OverheadOrangeDuct", Vector3(side * 21.25, 5.85, -13.5), Vector3(side * 21.25, 5.85, 11.5), 0.2, ORANGE)
	for z: float in [-8.8, 9.5]:
		kit._beam(parent, "GiantClothesline", Vector3(-21, 5.9, z), Vector3(21, 5.9, z), 0.045, INK)
		for index: int in range(7):
			_sock(kit, parent, Vector3(-16.0 + index * 5.2, 5.65, z), MINT if index % 3 == 0 else (ORANGE if index % 3 == 1 else LAVENDER), index)
	# The sign and mascot are outside the walking lanes, behind the north kiosks.
	kit._round_box(parent, "LaundryBillboard", Vector3(0, 4.3, -16.5), Vector3(12.8, 2.6, 0.28), 0.2, INK)
	var sign: Label3D = kit._label(parent, "摸鱼洗衣厂", Vector3(0, 4.62, -16.3), 0.016, PAPER)
	sign.font = kit.Art.title_font()
	kit._label(parent, "袜子洗丢了，年终奖不能丢", Vector3(0, 3.68, -16.29), 0.0058, MINT)
	for side: int in [-1, 1]:
		kit._beam(parent, "BillboardStilt", Vector3(side * 5.4, 0, -16.5), Vector3(side * 5.6, 3.2, -16.5), 0.13, ORANGE)
	for index: int in range(23):
		var x := sin(index * 2.399) * (14.0 + (index % 3) * 3.5)
		var z := cos(index * 2.399) * (10.0 + (index % 4))
		var y := 4.0 + (index % 5) * 0.67
		_bubble(kit, parent, Vector3(x, y, z), 0.23 + (index % 4) * 0.13)
	var pickups: Array[Dictionary] = []
	var colors := [ORANGE, MINT, LAVENDER, PAPER]
	var specs := [
		{"id": "soap", "name": "泡泡补贴", "p": Vector3(-17, 0, -12.8), "yaw": 0.0},
		{"id": "socks", "name": "袜子失物处", "p": Vector3(17, 0, -12.8), "yaw": 0.0},
		{"id": "spin", "name": "甩干奖金", "p": Vector3(-17, 0, 7.6), "yaw": PI},
		{"id": "soft", "name": "柔顺津贴", "p": Vector3(17, 0, 7.6), "yaw": PI},
	]
	for index: int in range(specs.size()):
		var spec: Dictionary = specs[index]
		pickups.append(_ticket_kiosk(kit, parent, spec["id"], spec["name"], spec["p"], float(spec["yaw"]), colors[index], "laundry"))
	var deposits := _deposits(kit, parent, "出厂兑奖", [-13.0, 0.0, 13.0], ORANGE)
	var leisure: Array[Dictionary] = [
		{"id": "bubble", "name": "泡泡观察点", "position": Vector3(0, 0, -8.0)},
		{"id": "rest", "name": "甩干休息区", "position": Vector3(-13.0, 0, -1.5)},
		{"id": "dry", "name": "晾袜走廊", "position": Vector3(13, 0, 2.0)},
		{"id": "clock", "name": "厂长摸鱼区", "position": Vector3(0, 0, 9.0)},
	]
	var xs: Array[float] = [-18, -13, -6.5, 0, 6.5, 13, 18]
	var zs: Array[float] = [-12, -8, -1.5, 2, 9, 13.3]
	var data := _layout_data("laundry", "摸鱼洗衣厂", xs, zs, pickups, deposits, leisure)
	data["spawn"] = Vector3(0, 0, 10.5)
	data["stage_position"] = Vector3(0, 0, -12)
	data["lobby_view"] = {"position": Vector3(3.4, 2.5, 14.8), "target": Vector3(-0.4, 1.15, 9.6)}
	data["prize_sites"] = [
		{"position": Vector3(-13, 0, -8), "location": "西侧大滚筒前"},
		{"position": Vector3(13, 0, -1.5), "location": "东侧泡泡走廊"},
		{"position": Vector3(0, 0, 2), "location": "洗衣厂中央通道"},
		{"position": Vector3(0, 0, 9), "location": "晾袜绳下"},
	]
	data["capture_views"] = {
		"hall": {"position": Vector3(-18, 12, 15), "target": Vector3(0, 1.7, -1.0)},
		"stage": {"position": Vector3(-2, 3.0, -8), "target": Vector3(-8.5, 2.0, -5)},
		"tables": {"position": Vector3(0, 2.6, 10), "target": Vector3(8.5, 2.0, 5.5)},
		"photo": {"position": Vector3(7, 3, 8), "target": Vector3(1, 4.6, 9.5)},
	}
	return data

func _washer(kit, parent: Node3D, pos: Vector3, facing: int) -> void:
	var machine := Node3D.new()
	machine.name = "GiantWonkyWashingMachine"
	machine.position = pos
	machine.rotation.y = 0 if facing > 0 else PI
	parent.add_child(machine)
	kit._round_box(machine, "HeavyMachineIsland", Vector3(0, 1.64, 0), Vector3(5.9, 3.28, 3.2), 0.26, MINT, true)
	kit._round_box(machine, "OrangeControlBrow", Vector3(-0.15, 3.2, 0.1), Vector3(6.25, 0.72, 3.4), 0.17, ORANGE)
	kit._round_box(machine, "CreamMachineFace", Vector3(0, 1.63, 1.64), Vector3(5.25, 2.45, 0.12), 0.12, PAPER)
	var outer: MeshInstance3D = kit._cylinder(machine, "BigDrumRim", Vector3(-0.8, 1.6, 1.78), 1.12, 0.22, INK)
	outer.rotation_degrees.x = 90
	var drum: MeshInstance3D = kit._cylinder(machine, "BigDrumWindow", Vector3(-0.8, 1.6, 1.92), 0.93, 0.09, Color("5e9d9e"))
	drum.rotation_degrees.x = 90
	for index: int in range(8):
		var angle := index * TAU / 8.0
		kit._sphere(machine, "DrumBolt", Vector3(-0.8 + cos(angle) * 1.025, 1.6 + sin(angle) * 1.025, 1.94), 0.065, PAPER)
	var sock: MeshInstance3D = kit._round_box(machine, "SockInDrum", Vector3(-0.9, 1.55, 2.0), Vector3(0.62, 0.85, 0.04), 0.1, LAVENDER)
	sock.rotation.z = -0.35
	for index: int in range(3):
		var knob: MeshInstance3D = kit._cylinder(machine, "OversizedControlKnob", Vector3(1.35 + index * 0.56, 2.3 - index * 0.18, 1.8), 0.2 if index != 1 else 0.29, 0.16, ORANGE if index % 2 else MINT)
		knob.rotation_degrees.x = 90
	kit._label(machine, "转着呢", Vector3(1.62, 1.3, 1.88), 0.0052, INK)
	for eye: int in [-1, 1]:
		kit._sphere(machine, "WasherEye", Vector3(eye * 0.42, 3.8 + (0.12 if eye > 0 else 0), 0.6), 0.3, PAPER)
		kit._sphere(machine, "WasherPupil", Vector3(eye * 0.42 - 0.05, 3.81 + (0.12 if eye > 0 else 0), 0.87), 0.1, INK)
	kit._beam(machine, "CrookedExhaust", Vector3(1.7, 3.55, -0.6), Vector3(2.25, 4.5, -0.5), 0.16, ORANGE)
	_bubble(kit, machine, Vector3(2.25, 4.85, -0.5), 0.38)
	_bubble(kit, machine, Vector3(2.0, 5.5, -0.4), 0.24)

func _sock(kit, parent: Node3D, pos: Vector3, tint: Color, index: int) -> void:
	var sock := Node3D.new()
	sock.name = "EnormousLostSock"
	sock.position = pos
	sock.rotation.z = sin(index * 1.7) * 0.25
	parent.add_child(sock)
	kit._round_box(sock, "SockLeg", Vector3(0, -0.67, 0), Vector3(0.85, 1.5, 0.2), 0.12, tint)
	kit._round_box(sock, "SockToe", Vector3(0.26, -1.42, 0), Vector3(1.36, 0.65, 0.23), 0.18, tint)
	for y: float in [-0.1, -0.28]:
		kit._box(sock, "SockStripe", Vector3(0, y, 0.13), Vector3(0.86, 0.075, 0.025), PAPER)
	kit._round_box(sock, "WoodenPeg", Vector3(0, 0.06, 0.04), Vector3(0.18, 0.44, 0.26), 0.03, ORANGE)
	for eye: float in [-0.16, 0.16]:
		kit._sphere(sock, "SockDeadpanEye", Vector3(eye, -0.8, 0.13), 0.055, INK)

func _bubble(kit, parent: Node3D, pos: Vector3, radius: float) -> void:
	kit._sphere(parent, "SolidSoapBubble", pos, radius, Color("cee9d9"))
	var shine: MeshInstance3D = kit._sphere(parent, "BubbleCreamGlint", pos + Vector3(-radius * 0.29, radius * 0.34, radius * 0.8), radius * 0.22, PAPER)
	shine.scale = Vector3(0.65, 1.25, 0.35)

func _station(kit, parent: Node3D) -> Dictionary:
	_atmosphere(kit, parent, true)
	# Painted platforms are level with the continuous floor; there are no gaps.
	for x: float in [-15.4, 0, 15.4]:
		kit._round_box(parent, "PastelPlatform", Vector3(x, 0.012, 0), Vector3(10.3, 0.02, 32.7), 0.5, Color("8d9db7") if x != 0 else Color("b89d78"))
		for edge: float in [-4.65, 4.65]:
			kit._box(parent, "PlatformSafetyStripe", Vector3(x + edge, 0.035, 0), Vector3(0.13, 0.025, 31.7), ORANGE)
	for z: int in range(-7, 8):
		for x: float in [-10.1, 10.1]:
			kit._box(parent, "PaintedSleeper", Vector3(x, 0.02, z * 2.0), Vector3(0.8, 0.02, 0.22), Color("94a8bb"))
	for x: float in [-7, 7]:
		_waiting_island(kit, parent, Vector3(x, 0, 1.5), -1 if x < 0 else 1)
	_clock(kit, parent, Vector3(0, 0, -14.25))
	for index: int in range(14):
		var angle := index * TAU / 14.0
		_cloud(kit, parent, Vector3(cos(angle) * 28, 0.7 + (index % 4) * 1.3, sin(angle) * 23), 1.8 + (index % 3) * 0.45)
	_cloud_tram(kit, parent, Vector3(26.5, 1.4, -1.0))
	for x: float in [-16, 16]:
		for z: float in [-15, 14.8]:
			kit._beam(parent, "CrookedStationLamp", Vector3(x, 0, z), Vector3(x + (0.7 if x < 0 else -0.7), 5.2, z), 0.1, INK)
			var lampshade: MeshInstance3D = kit._sphere(parent, "OversizedStationLamp", Vector3(x + (0.7 if x < 0 else -0.7), 5.12, z), 0.55, ORANGE)
			lampshade.scale = Vector3(1.25, 0.45, 0.8)
	var pickups: Array[Dictionary] = []
	var specs := [
		{"id": "west_cloud", "name": "西云台津贴", "p": Vector3(-19.2, 0, -9), "yaw": PI * 0.5, "tint": MINT},
		{"id": "west_late", "name": "晚点安慰奖", "p": Vector3(-19.2, 0, 5), "yaw": PI * 0.5, "tint": ORANGE},
		{"id": "east_cloud", "name": "东云台津贴", "p": Vector3(19.2, 0, -9), "yaw": -PI * 0.5, "tint": LAVENDER},
		{"id": "east_dream", "name": "白日梦补贴", "p": Vector3(19.2, 0, 5), "yaw": -PI * 0.5, "tint": PAPER},
	]
	for spec: Dictionary in specs:
		pickups.append(_ticket_kiosk(kit, parent, spec["id"], spec["name"], spec["p"], float(spec["yaw"]), spec["tint"], "station"))
	var deposits := _deposits(kit, parent, "出站兑奖", [-13.0, 0.0, 13.0], LAVENDER)
	var leisure: Array[Dictionary] = [
		{"id": "clock", "name": "永远差五分", "position": Vector3(0, 0, -10.5)},
		{"id": "west", "name": "西侧候车区", "position": Vector3(-4, 0, 1.5)},
		{"id": "east", "name": "东侧发呆区", "position": Vector3(4, 0, 1.5)},
		{"id": "cloud", "name": "云海观察点", "position": Vector3(0, 0, 7.5)},
	]
	var xs: Array[float] = [-18, -13, -10.2, -4, 0, 4, 10.2, 13, 18]
	var zs: Array[float] = [-12, -8, -4, 0, 5.5, 9, 13.3]
	var data := _layout_data("station", "云端候车站", xs, zs, pickups, deposits, leisure)
	data["spawn"] = Vector3(0, 0, 10.5)
	data["stage_position"] = Vector3(0, 0, -10.5)
	data["lobby_view"] = {"position": Vector3(3.4, 2.5, 14.8), "target": Vector3(-0.4, 1.15, 9.6)}
	data["prize_sites"] = [
		{"position": Vector3(-13, 0, -4), "location": "西侧晚点站台"},
		{"position": Vector3(13, 0, 0), "location": "东侧行李岛旁"},
		{"position": Vector3(0, 0, -8), "location": "巨钟下的主通道"},
		{"position": Vector3(0, 0, 7.5), "location": "云海观景走廊"},
	]
	data["capture_views"] = {
		"hall": {"position": Vector3(-18, 12.0, 15), "target": Vector3(0, 1.7, -1.0)},
		"stage": {"position": Vector3(5, 3.2, -7), "target": Vector3(0, 4.0, -14)},
		"tables": {"position": Vector3(1, 2.6, 8.5), "target": Vector3(7, 1.6, 1.5)},
		"photo": {"position": Vector3(12, 3.0, 9), "target": Vector3(24, 2.0, 3)},
	}
	return data

func _waiting_island(kit, parent: Node3D, pos: Vector3, side: int) -> void:
	var island := Node3D.new()
	island.name = "SurrealWaitingIsland"
	island.position = pos
	parent.add_child(island)
	kit._round_box(island, "SolidBenchIsland", Vector3(0, 0.68, 0), Vector3(3.5, 1.36, 6.4), 0.3, LAVENDER if side < 0 else MINT, true)
	for z: float in [-2.0, 0.0, 2.0]:
		kit._round_box(island, "PillowBenchSeat", Vector3(0, 1.43, z), Vector3(3.1, 0.25, 1.6), 0.3, PAPER)
		var back: MeshInstance3D = kit._round_box(island, "BananaBenchBack", Vector3(side * 1.18, 1.95, z), Vector3(0.28, 1.2, 1.65), 0.15, ORANGE)
		back.rotation.z = side * -0.18
	kit._beam(island, "BentCanopyStem", Vector3(0, 1.4, 0), Vector3(side * 0.5, 4.0, 0), 0.14, INK)
	var canopy: MeshInstance3D = kit._sphere(island, "CloudUmbrellaCanopy", Vector3(side * 0.5, 4.15, 0), 1.65, ORANGE if side < 0 else LAVENDER)
	canopy.scale = Vector3(1.4, 0.3, 2.15)
	canopy.rotation.z = side * 0.13
	for eye: int in [-1, 1]:
		kit._sphere(island, "CanopyEye", Vector3(side * 0.5 + eye * 0.4, 4.08, 3.1), 0.1, INK)
	# Suitcases sit on the solid island, preserving the four surrounding routes.
	for index: int in range(2):
		var z := -2.1 + index * 4.2
		kit._round_box(island, "WonkySuitcase", Vector3(-side * 0.65, 1.92, z), Vector3(1.0, 1.0, 0.6), 0.12, MINT if side < 0 else LAVENDER)
		kit._round_box(island, "SuitcaseHandle", Vector3(-side * 0.65, 2.52, z), Vector3(0.45, 0.16, 0.12), 0.03, INK)
		for x: float in [-0.28, 0.28]:
			kit._sphere(island, "SuitcaseFoot", Vector3(-side * 0.65 + x, 1.42, z), 0.1, INK)

func _clock(kit, parent: Node3D, pos: Vector3) -> void:
	var clock := Node3D.new()
	clock.name = "EnormousNeverOnTimeClock"
	clock.position = pos
	parent.add_child(clock)
	kit._round_box(clock, "ClockPedestal", Vector3(0, 0.7, 0), Vector3(2.0, 1.4, 1.5), 0.2, INK, true)
	kit._beam(clock, "CrookedClockStem", Vector3(0, 1.4, 0), Vector3(-0.5, 3.5, 0), 0.24, ORANGE)
	var rim: MeshInstance3D = kit._cylinder(clock, "GiantClockRim", Vector3(0, 5.1, 0), 2.7, 0.45, INK)
	rim.rotation_degrees.x = 90
	var face: MeshInstance3D = kit._cylinder(clock, "GiantClockFace", Vector3(0, 5.1, 0.27), 2.43, 0.12, PAPER)
	face.rotation_degrees.x = 90
	for index: int in range(12):
		var angle := index * TAU / 12.0
		var mark: MeshInstance3D = kit._box(clock, "UnequalClockMark", Vector3(sin(angle) * 2.06, 5.1 + cos(angle) * 2.06, 0.36), Vector3(0.13, 0.36 + (index % 3) * 0.05, 0.035), ORANGE if index % 3 == 0 else INK)
		mark.rotation.z = -angle
	kit._beam(clock, "LongClockHand", Vector3(0, 5.1, 0.42), Vector3(-1.5, 6.1, 0.42), 0.075, INK)
	kit._beam(clock, "ShortClockHand", Vector3(0, 5.1, 0.46), Vector3(0.7, 5.95, 0.46), 0.1, ORANGE)
	kit._sphere(clock, "ClockHandPivot", Vector3(0, 5.1, 0.5), 0.18, INK)
	kit._round_box(clock, "ClockDepartureBoard", Vector3(0, 2.8, 0.5), Vector3(8.6, 0.8, 0.22), 0.12, LAVENDER)
	kit._label(clock, "云端候车站 · 车还没来", Vector3(0, 2.82, 0.64), 0.0091, INK)

func _cloud_tram(kit, parent: Node3D, pos: Vector3) -> void:
	var tram := Node3D.new()
	tram.name = "SleepingCloudTramOutsideBoundary"
	tram.position = pos
	parent.add_child(tram)
	_cloud(kit, tram, Vector3(0, -0.7, 0), 2.5)
	kit._round_box(tram, "CloudTramBody", Vector3(0, 1.4, 0), Vector3(4.0, 2.7, 11.5), 0.8, ORANGE)
	kit._round_box(tram, "CloudTramRoof", Vector3(0, 2.85, -0.2), Vector3(4.2, 0.55, 11.3), 0.4, PAPER)
	for side: int in [-1, 1]:
		for z: float in [-3.6, -1.2, 1.2, 3.6]:
			kit._round_box(tram, "TramWindow", Vector3(side * 2.02, 1.85, z), Vector3(0.08, 1.05, 1.75), 0.22, SKY)
	var nose: MeshInstance3D = kit._sphere(tram, "BigTramNose", Vector3(0, 1.3, 5.65), 1.85, ORANGE)
	nose.scale = Vector3(1.05, 0.85, 0.55)
	for eye: float in [-0.72, 0.72]:
		var sleeping: MeshInstance3D = kit._box(tram, "SleepyTramEye", Vector3(eye, 1.95, 6.55), Vector3(0.53, 0.09, 0.08), INK)
		sleeping.rotation.z = eye * 0.18
	kit._label(tram, "等会儿出发", Vector3(0, 0.9, 6.63), 0.005, INK)

func _cloud(kit, parent: Node3D, pos: Vector3, size: float) -> void:
	var cloud := Node3D.new()
	cloud.name = "LowPolyCloudIsland"
	cloud.position = pos
	parent.add_child(cloud)
	for index: int in range(5):
		var puff: MeshInstance3D = kit._sphere(cloud, "CloudPuff", Vector3((index - 2) * size * 0.75, sin(index * 1.7) * size * 0.16, 0), size * (0.8 + (index % 3) * 0.2), Color("edf0dc") if index % 2 else Color("d7dfed"))
		puff.scale = Vector3(1.1, 0.65, 0.9)

func _ticket_kiosk(kit, parent: Node3D, id: String, title: String, pos: Vector3, yaw: float, tint: Color, theme: String) -> Dictionary:
	var kiosk := Node3D.new()
	kiosk.name = "TicketKiosk_" + id
	kiosk.position = pos
	kiosk.rotation.y = yaw
	parent.add_child(kiosk)
	kit._round_box(kiosk, "KioskSolidBody", Vector3(0, 0.68, 0), Vector3(2.8, 1.36, 1.25), 0.16, tint, true)
	kit._round_box(kiosk, "KioskCreamTop", Vector3(0, 1.43, 0), Vector3(3.1, 0.16, 1.43), 0.17, PAPER, true)
	kit._round_box(kiosk, "TicketSlot", Vector3(0, 0.82, 0.65), Vector3(0.9, 0.13, 0.04), 0.025, INK)
	kit._round_box(kiosk, "HangingTicket", Vector3(0.1, 0.62, 0.69), Vector3(0.46, 0.45, 0.025), 0.025, PAPER)
	kit._beam(kiosk, "CrookedKioskSignPole", Vector3(-1.05, 1.5, -0.35), Vector3(-0.85, 2.75, -0.35), 0.07, INK)
	var board: MeshInstance3D = kit._round_box(kiosk, "UnevenKioskSign", Vector3(0, 2.75, -0.35), Vector3(3.3, 0.88, 0.18), 0.13, INK)
	board.rotation.z = -0.04 if theme == "laundry" else 0.04
	kit._label(kiosk, title, Vector3(0, 2.76, -0.24), 0.0066, PAPER)
	kit._label(kiosk, "取 券", Vector3(0.85, 0.84, 0.66), 0.0044, INK)
	if theme == "laundry":
		kit._sphere(kiosk, "SoapMound", Vector3(0.4, 1.7, 0), 0.3, MINT)
		_bubble(kit, kiosk, Vector3(-0.3, 1.8, 0), 0.23)
	else:
		kit._round_box(kiosk, "TicketMachineFace", Vector3(0.5, 1.88, 0), Vector3(0.82, 0.76, 0.55), 0.12, LAVENDER)
		kit._box(kiosk, "MachineEye", Vector3(0.5, 1.98, 0.29), Vector3(0.45, 0.1, 0.025), INK)
	kit._floor_marker(kiosk, Vector3(0, 0.035, 1.7), tint)
	var basis := Basis(Vector3.UP, yaw)
	return {"id": id, "name": title, "position": pos + basis * Vector3(0, 0, 1.7), "queue_axis": basis * Vector3.RIGHT, "node": kiosk}

func _deposits(kit, parent: Node3D, title: String, xs: Array, tint: Color) -> Array[Dictionary]:
	var deposits: Array[Dictionary] = []
	for index: int in range(xs.size()):
		var pos := Vector3(float(xs[index]), 0, 15.25)
		var name := ("西侧" if index == 0 else ("东侧" if index == xs.size() - 1 else "中央")) + title
		var kiosk := _ticket_kiosk(kit, parent, "deposit_" + str(index), name, pos, PI, tint, "station")
		deposits.append(kiosk)
	return deposits

func _layout_data(id: String, title: String, xs: Array[float], zs: Array[float], pickups: Array[Dictionary], deposits: Array[Dictionary], leisure: Array[Dictionary]) -> Dictionary:
	var points: Array[Vector3] = []
	var spawns: Array[Vector3] = []
	for z: float in zs:
		for x: float in xs:
			points.append(Vector3(x, 0, z))
			if absf(x) > 2 and z > -10 and z < 12:
				spawns.append(Vector3(x, 0, z))
	for target: Dictionary in pickups + deposits + leisure:
		points.append(target["position"])
	return {
		"map_id": id, "map_name": title, "pickups": pickups, "deposits": deposits,
		"leisure_points": leisure, "waypoints": points, "bot_spawns": spawns,
		"bounds": Vector2(22, 17),
		"test_positions": {"wall_start": Vector3(11.5, 0, 15.65), "wall_limit": 16.52, "table_start": Vector3(-4, 0, 5.5), "table_limit": 4.6, "screenshot_spawn": Vector3(0, 0, 6.3)},
	}
