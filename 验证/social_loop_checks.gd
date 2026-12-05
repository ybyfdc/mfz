extends SceneTree
## Loads the shipped Main scene and exercises the connected social loop.
const Main = preload("res://scripts/main.gd")
const Profile = preload("res://scripts/local_profile.gd")
const Catalog = preload("res://scripts/map_catalog.gd")
var checks: Dictionary = {}
var output_dir: String = "user://social-loop-checks"
var screenshots: bool = false
var game

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="):
			output_dir = arg.trim_prefix("--output-dir=")
		elif arg == "--screenshots":
			screenshots = true
	DirAccess.make_dir_recursive_absolute(output_dir)
	Profile.session_nickname = "认真鼓掌的同事"
	call_deferred("run")

func check(map_id: String, key: String, passed: bool) -> void:
	checks[map_id + "/" + key] = passed
	if not passed:
		print("FAILED: ", map_id, "/", key)

func still(actor, pose: String = "clap") -> void:
	actor.move_intent = Vector2.ZERO
	actor.velocity = Vector3.ZERO
	actor.guarding = false
	actor.stagger_time = 0.0
	actor.reaction_time = 0.0
	actor.set_pose(pose)

func placement() -> bool:
	# Pick actual reachable ground, rather than assuming every map has an
	# empty room at one hard-coded coordinate.
	var candidates: Array[Vector3] = [game.world["spawn"]]
	candidates.append_array(game.nav_points)
	for point: Vector3 in candidates:
		for yaw: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
			game.player.position = point
			game.player.rotation.y = yaw
			var at: Vector3 = point - game.player.global_basis.z * 1.8
			at.y = 0.0
			if game._walk_clear(point, at) and game.cardboard.can_place(at):
				return true
	return false

func run() -> void:
	for map_id: String in Catalog.IDS:
		Main.preferred_map = map_id
		Main.preferred_mode = "party"
		game = load("res://scenes/main.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		for i in range(5):
			await physics_frame
		game.smoke_mode = true
		game._start_round()
		game.set_physics_process(false)
		game._set_actors_active(false)
		game.paused = false
		var player = game.player
		var bot = game.bots[0]["actor"]
		for state in game.bots:
			state["actor"].out_of_round = true
		bot.out_of_round = false
		check(map_id, "live_recap_has_no_roster", game.recap.reveal() == {"available": false})
		check(map_id, "live_recap_has_no_ui_button", game.ui.find_child("OpenRoundRecap", true, false) == null)
		game._show_round_recap()
		check(map_id, "live_recap_cannot_open_overlay", game.ui.find_child("RoundRecapOverlay", true, false) == null)
		# Public event is reached through Main's authoritative broadcast path.
		game.elapsed = 35.0
		game._update_broadcast(0.0)
		check(map_id, "broadcast_starts_public_event", game.public_events.active and game.public_events.event_id == 1 and game.broadcast_time == 8.0)
		still(player)
		still(bot)
		var human_before: int = game.score
		var bot_before: int = game.bots[0]["score"]
		game._observe_public_player(1.0)
		game._observe_public_bots(1.0)
		check(map_id, "one_second_is_not_enough", game.score == human_before and game.bots[0]["score"] == bot_before)
		player.move_intent = Vector2(1.0, 0.0)
		game._observe_public_player(0.2)
		check(map_id, "movement_resets_clap_progress", game.public_events.progress(player) == 0.0)
		still(player)
		game._observe_public_player(1.1)
		game._observe_public_bots(1.1)
		check(map_id, "ai_gets_one_point_after_two_seconds", game.bots[0]["score"] == bot_before + 1)
		check(map_id, "interrupted_human_needs_fresh_two_seconds", game.score == human_before)
		game._observe_public_player(1.0)
		check(map_id, "human_gets_same_one_point", game.score == human_before + 1)
		game._observe_public_player(5.0)
		game._observe_public_bots(5.0)
		check(map_id, "event_rewards_each_actor_once", game.score == human_before + 1 and game.bots[0]["score"] == bot_before + 1)
		# Prevent an actor at the placement candidate from blocking the prop.
		bot.out_of_round = true
		still(player, "idle")
		game.cardboard_charges = 2
		check(map_id, "map_has_reachable_prop_placement", placement())
		await physics_frame
		var before_count: int = game.cardboard.count()
		check(map_id, "cardboard_placement_spends_one", game._try_player_cardboard() and game.cardboard_charges == 1 and game.cardboard.count() == before_count + 1)
		check(map_id, "cardboard_cooldown_blocks_repeat", not game._try_player_cardboard() and game.cardboard_charges == 1 and game.cardboard.count() == before_count + 1)
		var props: Array = game.cardboard.snapshot()
		check(map_id, "prop_uses_same_skin_and_no_identity", not props.is_empty() and props[0]["skin"] == player.skin_id and not props[0].has("human") and not props[0].has("owner"))
		game._update_ui()
		check(map_id, "hud_shows_cardboard_inventory", game.ui._decoy_label.text.contains("C 替身 1/2"))
		game.cardboard.tick(8.1)
		check(map_id, "cardboard_expires", game.cardboard.count() == 0)
		# Bot elimination must move resources to finite ground loot exactly once.
		bot.out_of_round = false
		bot.position = player.position
		game.bots[0]["score"] = 10
		game.bots[0]["bag"] = 2
		game.bots[0]["charges"] = 1
		game.bots[0]["cardboard_charges"] = 2
		game.mischief.knock_out(bot)
		check(map_id, "bot_death_drops_four_categories", game.mischief.loot.items.size() == 4)
		check(map_id, "bot_death_clears_cardboard_inventory", game.bots[0]["cardboard_charges"] == 0 and game.bots[0]["score"] == 7)
		var drop: Dictionary = {}
		for item in game.mischief.loot.items:
			if item["category"] == "cardboard":
				drop = item
		check(map_id, "cardboard_drop_preserves_quantity", not drop.is_empty() and drop["amount"] == 2)
		if not drop.is_empty():
			check(map_id, "pickup_fills_only_free_slot", game.mischief.collect(drop["id"]) == 1 and game.cardboard_charges == 2 and drop["amount"] == 1)
			check(map_id, "full_inventory_preserves_remaining_drop", game.mischief.collect(drop["id"]) == 0 and drop["amount"] == 1)
			game.cardboard_charges = 0
			check(map_id, "remaining_drop_can_be_collected", game.mischief.collect(drop["id"]) == 1 and game.cardboard_charges == 1 and game.mischief.loot.find_item(drop["id"]).is_empty())
		var loot_count: int = game.mischief.loot.items.size()
		game.mischief.knock_out(bot)
		check(map_id, "repeated_knockout_does_not_duplicate_loot", game.mischief.loot.items.size() == loot_count)
		check(map_id, "bot_death_does_not_reveal_round", not game.finished and game.recap.reveal() == {"available": false})
		# Player elimination closes the offline round, applies the same penalty,
		# drops inventory and only then makes the truth page available.
		game.score = 10
		game.bag = 2
		game.decoy_charges = 1
		game.cardboard_charges = 1
		game.mischief.knock_out(player)
		check(map_id, "player_zero_health_fails_and_loses_points", player.out_of_round and game.finished and game.score == 7 and game.mischief.death_loss == 3)
		check(map_id, "player_failure_drops_all_cardboards", game.cardboard_charges == 0 and game.mischief.loot.items.size() == loot_count + 4)
		var payload: Dictionary = game.recap_payload
		check(map_id, "round_end_reveals_roster", payload.get("available", false) and payload.get("human_count", 0) == 1 and payload.get("ai_count", 0) == Main.NPC_COUNT)
		check(map_id, "recap_records_connected_actions", payload.get("event_count", 0) >= 5 and not payload.get("audio_recorded", true) and not payload.get("video_recorded", true))
		var button = game.ui.find_child("OpenRoundRecap", true, false)
		check(map_id, "round_end_exposes_recap_button", is_instance_valid(button))
		if is_instance_valid(button):
			button.pressed.emit()
		check(map_id, "recap_button_opens_truth_overlay", game.ui.find_child("RoundRecapOverlay", true, false) != null)
		if screenshots and map_id == "banquet":
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output_dir.path_join("social-recap.png"))
		game.queue_free()
		await process_frame
		await process_frame
	var failed: Array[String] = []
	for key: String in checks:
		if not checks[key]:
			failed.append(key)
	var file := FileAccess.open(output_dir.path_join("social-loop-checks.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks": checks, "passed": checks.size() - failed.size(), "total": checks.size(), "failed": failed}, "\t"))
	file.close()
	print("SOCIAL_LOOP_CHECKS ", checks.size() - failed.size(), "/", checks.size())
	quit(0 if failed.is_empty() else 1)
