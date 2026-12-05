extends Node
signal damage_dealt(attacker, target, amount: int)
signal actor_defeated(actor, loss: int)
const MAX_HEALTH: int = 100
const FRONT_DAMAGE: int = 12
const BACK_DAMAGE: int = 20
const HIT_PROTECTION: float = 2.0
const KICK_REACH: float = 1.75
const WINDUP: float = 0.5
const LootManager = preload("res://scripts/loot_manager.gd")
var game
var rng := RandomNumberGenerator.new()
var loot: LootManager
var cooldowns: Dictionary = {}
var protections: Dictionary = {}
var pending: Array[Dictionary] = []
var kicked: int = 0
var gags: int = 0
var death_loss: int = 0

func setup(root) -> void:
	game = root
	rng.seed = game.rng.seed
	loot = LootManager.new()
	loot.name = "DroppedLoot"
	game.add_child(loot)
	for state in game.bots:
		state["gag_next"] = rng.randf_range(5.0, 18.0)
		state["kick_next"] = rng.randf_range(15.0, 30.0)

func tick(delta: float) -> void:
	loot.tick(delta)
	for key in cooldowns:
		cooldowns[key] = maxf(0.0, float(cooldowns[key]) - delta)
	for key in protections:
		protections[key] = maxf(0.0, float(protections[key]) - delta)
	for action in pending.duplicate():
		action["left"] = float(action["left"]) - delta
		if float(action["left"]) <= 0.0:
			pending.erase(action)
			if not action["actor"].out_of_round:
				_resolve_kick(action["actor"])
				if game.finished:
					return
	for i in range(game.bots.size()):
		var state: Dictionary = game.bots[i]
		var actor = state["actor"]
		if actor.out_of_round:
			continue
		if state.has("exposure_target"):
			continue
		if game.elapsed >= float(state["kick_next"]):
			state["kick_next"] = game.elapsed + 1.5
			if not game.practice_mode and i % 3 == 0 and state["phase"] != "work" and _near_target(actor) != null:
				if request_kick(actor):
					state["kick_next"] = game.elapsed + rng.randf_range(20.0, 34.0)
		if game.elapsed >= float(state["gag_next"]) and actor.stagger_time <= 0.0 and state["phase"] != "work":
			state["gag_next"] = game.elapsed + rng.randf_range(14.0, 27.0)
			var poses: Array[String] = ["phone", "tie", "shrug", "dance", "sneeze"]
			var pose: String = poses[rng.randi_range(0, poses.size() - 1)]
			actor.react(pose, 1.6, 1.2)
			gags += 1

func request_kick(actor) -> bool:
	if not game._running() or actor.out_of_round or actor.guarding or actor.stagger_time > 0.0 or float(cooldowns.get(actor.get_instance_id(), 0.0)) > 0.0:
		return false
	cooldowns[actor.get_instance_id()] = 2.4 if actor.is_player else 20.0
	actor.react("kick", 0.75, 0.65)
	pending.append({"actor": actor, "left": WINDUP})
	var delta_pos: Vector3 = actor.position - game.player.position
	var player_forward: Vector3 = -game.player.global_basis.z
	if actor != game.player and delta_pos.length() < 2.4 and delta_pos.normalized().dot(player_forward) < -0.2:
		game.ui.show_notice("身后有人抬脚！快侧移，或转身按住 R 护住。", 1.5)
	return true

func _near_target(actor):
	var nearest = null
	var distance: float = KICK_REACH
	var forward: Vector3 = -actor.global_basis.z
	for target in actor.crowd:
		if target == actor or target.out_of_round:
			continue
		var offset: Vector3 = target.position - actor.position
		offset.y = 0.0
		var length: float = offset.length()
		if length < distance and length > 0.01 and forward.dot(offset / length) >= 0.45 and game._line_clear(actor.position + Vector3.UP, target.position + Vector3.UP):
			nearest = target
			distance = length
	return nearest

func _resolve_kick(actor) -> bool:
	var target = _near_target(actor)
	if target == null:
		if actor.is_player:
			game.ui.show_notice("这一脚踢空了。", 1.2)
		return false
	return damage(actor, target)

func damage(attacker, target) -> bool:
	if not game._running() or attacker.out_of_round or target.out_of_round or float(protections.get(target.get_instance_id(), 0.0)) > 0.0:
		return false
	var toward_attacker: Vector3 = attacker.position - target.position
	toward_attacker.y = 0.0
	var facing: float = (-target.global_basis.z).dot(toward_attacker.normalized())
	var behind: bool = facing < -0.35
	var amount: int = BACK_DAMAGE if behind else FRONT_DAMAGE
	if target.guarding and facing > 0.25:
		amount = 4
	target.health = maxi(0, target.health - amount)
	damage_dealt.emit(attacker, target, amount)
	for action in pending.duplicate():
		if action["actor"] == target:
			pending.erase(action)
	protections[target.get_instance_id()] = HIT_PROTECTION
	target.react("hurt", 0.65, 0.35)
	target.recoil = -toward_attacker.normalized() * 1.6
	kicked += 1
	if target.is_player:
		game.interaction_progress = 0.0
		game.interaction_id = ""
		game.singing.interrupt()
		game.ui.show_notice("%s -%d 血量；短暂保护 2 秒。" % ["被从后面踢中！" if behind else "被踢中了", amount], 2.0)
	if target.health == 0:
		knock_out(target)
	return true

static func penalty(points: int) -> int:
	return mini(maxi(points, 0), maxi(1, int(ceil(maxi(points, 0) * 0.3)))) if points > 0 else 0

func knock_out(actor) -> void:
	if actor.out_of_round:
		return
	actor.health = 0
	actor.out_of_round = true
	actor.set_exposure_state(0.0,0.0)
	actor.guarding = false
	actor.stop_path()
	actor.collision_layer = 0
	actor.recoil = Vector3.ZERO
	actor.set_pose("down")
	actor._visual.animate_motion(0.0, 1.0)
	var points: int = game.score if actor.is_player else 0
	var vouchers: int = game.bag if actor.is_player else 0
	var tools: int = game.decoy_charges if actor.is_player else 0
	var cardboards: int = game.cardboard_charges if actor.is_player else 0
	var state: Dictionary = {}
	if not actor.is_player:
		for entry in game.bots:
			if entry["actor"] == actor:
				state = entry
				break
		points = int(state.get("score", 0))
		vouchers = int(state.get("bag", 0))
		tools = int(state.get("charges", 0))
		cardboards = int(state.get("cardboard_charges", 0))
	var loss: int = penalty(points)
	actor_defeated.emit(actor, loss)
	var values: Array = [["score", loss], ["voucher", vouchers], ["decoy", tools], ["cardboard", cardboards]]
	for entry in values:
		# Bundles share a checked reachable ground point; spreading can put them inside furniture.
		loot.spawn_bundle(actor.position, entry[0], int(entry[1]), actor.get_instance_id())
	if actor.is_player:
		death_loss = loss
		game.score = maxi(0, game.score - loss)
		game.bag = 0
		game.decoy_charges = 0
		game.cardboard_charges = 0
		actor.set_carry_count(0)
		game._finish_round()
	else:
		state["score"] = maxi(0, points - loss)
		state["bag"] = 0
		state["charges"] = 0
		state["cardboard_charges"] = 0
		state["phase"] = "out"
		state["kind"] = ""
		actor.set_carry_count(0)
		actor.active = false
		actor.set_physics_process(false)

func can_collect(item: Dictionary, bag_count: int, tools: int, cardboards: int = 0) -> bool:
	if item.is_empty():
		return false
	if item["category"] == "voucher":
		return bag_count < game.CAPACITY
	if item["category"] == "decoy":
		return tools < 3
	if item["category"] == "cardboard":
		return cardboards < 2
	return true

func collect(id: String, index: int = -1) -> int:
	if not game._running():
		return 0
	var item := loot.find_item(id)
	if item.is_empty():
		return 0
	var actor = game.player if index < 0 else game.bots[index]["actor"]
	if actor.out_of_round or game._flat_distance(actor.position, item["position"]) > 1.65 or not game._line_clear(actor.position + Vector3.UP, item["position"] + Vector3.UP):
		return 0
	var bag_count: int = game.bag if index < 0 else int(game.bots[index]["bag"])
	var tools: int = game.decoy_charges if index < 0 else int(game.bots[index]["charges"])
	var cardboards: int = game.cardboard_charges if index < 0 else int(game.bots[index].get("cardboard_charges", 0))
	var category: String = item["category"]
	var requested: int = int(item["amount"])
	if category == "voucher":
		requested = mini(requested, game.CAPACITY - bag_count)
	elif category == "decoy":
		requested = mini(requested, 3 - tools)
	elif category == "cardboard":
		requested = mini(requested, 2 - cardboards)
	var amount: int = loot.consume(id, requested)
	if index < 0:
		if category == "score":
			game.score += amount
		elif category == "voucher":
			game.bag += amount
		elif category == "cardboard":
			game.cardboard_charges += amount
		else:
			game.decoy_charges += amount
		game.player.set_carry_count(game.bag)
	else:
		if category == "score":
			game.bots[index]["score"] += amount
		elif category == "voucher":
			game.bots[index]["bag"] += amount
		elif category == "cardboard":
			game.bots[index]["cardboard_charges"] += amount
		else:
			game.bots[index]["charges"] += amount
		actor.set_carry_count(game.bots[index]["bag"])
	return amount

func assign_loot(state: Dictionary, index: int) -> bool:
	for item in loot.items:
		if game._flat_distance(state["actor"].position, item["position"]) > 7.0 or not can_collect(item, int(state["bag"]), int(state["charges"]), int(state.get("cardboard_charges", 0))):
			continue
		var route: Array[Vector3] = game._find_path(state["actor"].position, item["position"])
		if route.is_empty():
			continue
		state["kind"] = "loot"
		state["prize_id"] = item["id"]
		state["target"] = item["position"]
		state["phase"] = "move"
		state["actor"].follow_path(route)
		return true
	return false

