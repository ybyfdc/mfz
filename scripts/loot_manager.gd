extends Node3D
## Finite world bundles. Currency is created only from a defeated actor's loss.
var items: Array[Dictionary] = []
var _serial: int = 0

func spawn_bundle(at: Vector3, category: String, amount: int, owner_id: int) -> Dictionary:
	if amount <= 0:
		return {}
	_serial += 1
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.35, 0.25, 0.35)
	mesh.mesh = shape
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("f3c65b") if category == "score" else (Color("e78361") if category == "voucher" else (Color("ab94cd") if category == "cardboard" else Color("8fc6b3")))
	mesh.material_override = mat
	mesh.position = Vector3({"score": -0.54, "voucher": -0.18, "decoy": 0.18, "cardboard": 0.54}.get(category, 0.0), 0.25, 0.0)
	root.add_child(mesh)
	var label := Label3D.new()
	var caption: String = {"score": "积分", "voucher": "福利券", "decoy": "空福袋", "cardboard": "纸板替身"}.get(category, "")
	label.text = "%s ×%d" % [caption, amount]
	label.font_size = 32
	label.pixel_size = 0.009
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(mesh.position.x, 0.7 if category == "score" else (1.3 if category == "decoy" else 1.0), 0.0)
	root.add_child(label)
	var item := {"id": "loot_%d" % _serial, "kind": "loot", "category": category,
		"amount": amount, "owner": owner_id, "position": at, "node": root, "ttl": 45.0}
	items.append(item)
	return item

func find_item(id: String) -> Dictionary:
	for item in items:
		if item["id"] == id:
			return item
	return {}

func consume(id: String, requested: int) -> int:
	var item := find_item(id)
	if item.is_empty() or requested <= 0:
		return 0
	var taken := mini(requested, int(item["amount"]))
	item["amount"] = int(item["amount"]) - taken
	if int(item["amount"]) <= 0:
		item["node"].queue_free()
		items.erase(item)
	else:
		var label: Label3D = item["node"].get_child(1)
		var caption: String = {"score": "积分", "voucher": "福利券", "decoy": "空福袋", "cardboard": "纸板替身"}.get(item["category"], "")
		label.text = "%s ×%d" % [caption, item["amount"]]
	return taken

func tick(delta: float) -> void:
	for item in items.duplicate():
		item["ttl"] = float(item["ttl"]) - delta
		item["node"].get_child(0).rotation.y += delta
		if float(item["ttl"]) <= 0.0:
			item["node"].queue_free()
			items.erase(item)

