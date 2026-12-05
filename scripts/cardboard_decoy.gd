extends Node3D
## Host-owned, short-lived standees. This node holds no player identity and
## performs no network, audio, physics-body or player-stat operations.
## The game must validate inventory, cooldown, placement reach and authority.

const CharacterVisual = preload("res://scripts/character_visual.gd")
const Skins = preload("res://scripts/skin_catalog.gd")
const MAX_STANDEES: int = 4
const MAX_LIFETIME: float = 10.0
const MIN_LIFETIME: float = 1.0
const DEFAULT_LIFETIME: float = 8.0
const POSES: Array[String] = ["phone", "tie", "clap", "shrug"]
const THICKNESS: float = 0.36
var _entries: Dictionary = {}
var _serial: int = 0
var _shape: CapsuleShape3D

func _ready() -> void:
	_shape = CapsuleShape3D.new()
	_shape.radius = 0.32
	_shape.height = 1.85

func can_place(at: Vector3) -> bool:
	if not is_inside_tree() or _shape == null or not at.is_finite():
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.collision_mask = 1
	query.margin = 0.015
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.955)
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func spawn(at: Vector3, yaw: float, skin_id: String, pose: String = "phone", lifetime: float = DEFAULT_LIFETIME) -> String:
	if not is_inside_tree() or _entries.size() >= MAX_STANDEES:
		return ""
	if not at.is_finite() or not is_finite(yaw) or not is_finite(lifetime) or lifetime <= 0.0:
		return ""
	if not Skins.valid(skin_id) or not POSES.has(pose) or not can_place(at):
		return ""
	_serial += 1
	var id := "cardboard_%d" % _serial
	var duration := clampf(lifetime, MIN_LIFETIME, MAX_LIFETIME)
	_create(id, at, wrapf(yaw, -PI, PI), skin_id, pose, duration, 0.0)
	return id

func _create(id: String, at: Vector3, yaw: float, skin_id: String, pose: String, ttl: float, age: float) -> void:
	var standee := Node3D.new()
	standee.name = "StandeeVisual"
	add_child(standee)
	standee.global_position = at
	standee.rotation.y = yaw
	var visual := CharacterVisual.new()
	visual.name = "SharedEmployeeVisual"
	visual.skin_id = skin_id
	visual.scale.z = THICKNESS
	standee.add_child(visual)
	_entries[id] = {"node": standee, "visual": visual, "pose": pose, "ttl": ttl, "age": age, "skin": skin_id}
	_apply_pose(_entries[id], 0.1)

func tick(delta: float, authoritative: bool = true) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	for id in _entries.keys():
		var entry: Dictionary = _entries[id]
		entry["ttl"] = maxf(0.0, float(entry["ttl"]) - delta)
		entry["age"] = minf(MAX_LIFETIME, float(entry["age"]) + delta)
		if float(entry["ttl"]) <= 0.0:
			# Client expiry is visual only. Future authoritative snapshots can restore it.
			remove(id)
			continue
		_apply_pose(entry, delta)

func _apply_pose(entry: Dictionary, delta: float) -> void:
	var visual: CharacterVisual = entry["visual"]
	var age: float = entry["age"]
	# A short ordinary gesture followed by a still interval gives observant
	# players a clue without a label, shimmer, voice or identity marker.
	var active_pose: String = str(entry["pose"]) if fmod(age, 4.0) < 1.35 else "idle"
	visual.set_pose(active_pose)
	visual.animate_motion(0.0, delta)
	entry["node"].rotation.z = sin(age * 2.0) * 0.025

func remove(id: String) -> bool:
	if not _entries.has(id):
		return false
	var node: Node3D = _entries[id]["node"]
	_entries.erase(id)
	if is_instance_valid(node):
		node.queue_free()
	return true

func count() -> int:
	return _entries.size()

func snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in _entries:
		var entry: Dictionary = _entries[id]
		result.append({"id": id, "position": entry["node"].global_position,
			"yaw": entry["node"].rotation.y, "skin": entry["skin"],
			"pose": entry["pose"], "ttl": entry["ttl"], "age": entry["age"]})
	return result

func apply_snapshot(items: Array) -> bool:
	# Validate the entire authoritative state before touching any live props.
	if not is_inside_tree() or items.size() > MAX_STANDEES:
		return false
	var seen: Dictionary = {}
	for item in items:
		if not item is Dictionary or not _valid_item(item) or seen.has(item["id"]):
			return false
		seen[item["id"]] = true
	for item: Dictionary in items:
		var id: String = item["id"]
		if not _entries.has(id):
			_create(id, item["position"], item["yaw"], item["skin"], item["pose"], item["ttl"], item["age"])
		else:
			var entry: Dictionary = _entries[id]
			entry["node"].global_position = item["position"]
			entry["node"].rotation.y = item["yaw"]
			entry["skin"] = item["skin"]
			entry["pose"] = item["pose"]
			entry["ttl"] = item["ttl"]
			entry["age"] = item["age"]
			entry["visual"].set_skin(item["skin"])
			_apply_pose(entry, 0.1)
	for id: String in _entries.keys():
		if not seen.has(id):
			remove(id)
	return true

func _valid_item(item: Dictionary) -> bool:
	if not item.has_all(["id", "position", "yaw", "skin", "pose", "ttl", "age"]):
		return false
	if not item["id"] is String or not item["position"] is Vector3 or not item["skin"] is String or not item["pose"] is String:
		return false
	if not (item["yaw"] is float or item["yaw"] is int) or not (item["ttl"] is float or item["ttl"] is int) or not (item["age"] is float or item["age"] is int):
		return false
	var id: String = item["id"]
	var position_value: Vector3 = item["position"]
	var yaw: float = item["yaw"]
	var ttl: float = item["ttl"]
	var age: float = item["age"]
	return id.begins_with("cardboard_") and id.length() <= 32 and position_value.is_finite() and is_finite(yaw) and is_finite(ttl) and is_finite(age) and ttl > 0.0 and ttl <= MAX_LIFETIME and age >= 0.0 and age <= MAX_LIFETIME and Skins.valid(item["skin"]) and POSES.has(item["pose"])

func observe_candidates(from: Vector3, radius: float) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	if not from.is_finite() or not is_finite(radius) or radius <= 0.0:
		return candidates
	for id: String in _entries:
		var at: Vector3 = _entries[id]["node"].global_position
		var distance := Vector2(from.x - at.x, from.z - at.z).length()
		if distance <= radius:
			# Use as an opaque target; never tell AI that this is a standee.
			candidates.append({"id": id, "position": at, "distance": distance})
	return candidates
