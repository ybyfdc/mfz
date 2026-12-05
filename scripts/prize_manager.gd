extends Node3D
## Identical public prizes and decoys. Rules are resolved by the game root.

var prizes: Array[Dictionary] = []
var _serial: int = 0
var _clock: float = 0.0
var _red: StandardMaterial3D
var _gold: StandardMaterial3D
var _glow: StandardMaterial3D
var _font: Font

func _ready() -> void:
	_red = _material(Color("bf4d54"))
	_gold = _material(Color("f4ce76"))
	_glow = _material(Color(1.0, 0.78, 0.3, 0.12))
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_font = preload("res://scripts/ui_style.gd").body_font()

func spawn_prize(at: Vector3, real: bool, owner: int, lifetime: float, location: String) -> Dictionary:
	_serial += 1
	var prop := Node3D.new()
	prop.name = "PartyPrize_%d" % _serial
	add_child(prop)
	prop.position = at
	var model := Node3D.new()
	model.name = "Gift"
	model.position.y = 0.62
	prop.add_child(model)
	_box(model, Vector3(0.52, 0.42, 0.42), Vector3.ZERO, _red)
	_box(model, Vector3(0.08, 0.44, 0.44), Vector3.ZERO, _gold)
	_box(model, Vector3(0.54, 0.08, 0.44), Vector3.ZERO, _gold)
	for side: int in [-1, 1]:
		var bow := _box(model, Vector3(0.24, 0.08, 0.13), Vector3(side * 0.11, 0.27, 0), _gold)
		bow.rotation.z = side * 0.35
	var beacon := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.35
	cylinder.bottom_radius = 0.68
	cylinder.height = 1.5
	cylinder.radial_segments = 16
	beacon.mesh = cylinder
	beacon.material_override = _glow
	beacon.position.y = 0.76
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(beacon)
	var label := Label3D.new()
	label.text = "年终福袋"
	label.font = _font
	label.font_size = 64
	label.pixel_size = 0.004
	label.position.y = 1.65
	label.modulate = Color("ffe2a1")
	label.outline_modulate = Color("242c45")
	label.outline_size = 12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prop.add_child(label)
	var prize := {"id": "prize_%d" % _serial, "kind": "prize", "name": "年终福袋",
		"position": at, "real": real, "owner": owner, "remaining": lifetime,
		"location": location, "node": prop, "model": model}
	prizes.append(prize)
	return prize

func tick(delta: float) -> void:
	_clock += delta
	for i in range(prizes.size() - 1, -1, -1):
		var prize := prizes[i]
		prize["remaining"] = float(prize["remaining"]) - delta
		if float(prize["remaining"]) <= 0.0:
			remove_prize(str(prize["id"]))
			continue
		var model: Node3D = prize["model"]
		model.position.y = 0.62 + sin(_clock * 2.5 + i) * 0.08
		model.rotation.y += delta * 0.7

func find_prize(id: String) -> Dictionary:
	for prize in prizes:
		if prize["id"] == id:
			return prize
	return {}

func remove_prize(id: String) -> void:
	for i in range(prizes.size()):
		if prizes[i]["id"] == id:
			prizes[i]["node"].queue_free()
			prizes.remove_at(i)
			return

func real_prize() -> Dictionary:
	for prize in prizes:
		if prize["real"]:
			return prize
	return {}

func decoy_count() -> int:
	var count := 0
	for prize in prizes:
		if not prize["real"]:
			count += 1
	return count

func _material(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.7
	return mat

func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance
