extends SceneTree

const Main = preload("res://scripts/main.gd")
const Profile = preload("res://scripts/local_profile.gd")
const Maps = preload("res://scripts/map_catalog.gd")
var game: Node3D
var checks: Dictionary = {}
var details: Dictionary = {}
var output_dir := "user://map-checks"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="):
			output_dir = arg.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(output_dir)
	Profile.session_nickname = "抽象测试员"
	Main.preferred_map = "banquet"
	Main.preferred_duration = 180.0
	call_deferred("run")

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await settle()
	checks["catalog/six_distinct_maps"] = Maps.IDS.size() == 6 and Maps.SMALL_IDS.size() == 3 and Maps.LARGE_IDS.size() == 3
	for map_id: String in Maps.IDS:
		if Main.preferred_map != map_id:
			var buttons: Array[Node] = game.ui.find_children("Map_%s" % map_id, "Button", true, false)
			checks[map_id + "/map_button_exists"] = buttons.size() == 1
			(buttons[0] as Button).button_pressed = true
			(buttons[0] as Button).pressed.emit()
			await settle()
			game = current_scene
		game.capture_dir = output_dir
		game.smoke_mode = true
		checks[map_id + "/world_and_selection_agree"] = game.world.get("map_id", "") == map_id and game.ui.selected_map == map_id
		var map_button: Button = game.ui.find_child("Map_"+map_id,true,false)
		var match_panel: Control = game.ui.find_child("MatchSettings",true,false)
		checks[map_id + "/map_card_inside_panel"] = match_panel.get_global_rect().encloses(map_button.get_global_rect()) and map_button.size.y <= 36.1
		checks[map_id + "/recommendation_matches_map_size"] = Maps.info(map_id)["players"] == ("2–4 人" if map_id in Maps.SMALL_IDS else "5–8 人")
		checks[map_id + "/switch_preserves_identity_and_duration"] = game.ui.player_nickname == "抽象测试员" and game.remaining == 180.0
		checks[map_id + "/exactly_21_actors"] = get_nodes_in_group("actors").size() == 21
		checks[map_id + "/four_pickups_three_deposits"] = game.world["pickups"].size() == 4 and game.world["deposits"].size() == 3
		checks[map_id + "/four_prize_sites"] = game.prize_sites.size() == 4
		var unreachable: Array[String] = []
		var blocked: Array[String] = []
		for kind: String in ["pickups", "deposits", "leisure_points"]:
			for point: Dictionary in game.world[kind]:
				if game._find_path(game.world["spawn"], point["position"]).is_empty():
					unreachable.append(str(point.get("name", point.get("id", kind))))
				if not clear_point(point["position"]):
					blocked.append(str(point.get("name", point.get("id", kind))))
		for i in range(game.prize_sites.size()):
			var point: Vector3 = game.prize_sites[i]["position"]
			if game._find_path(game.world["spawn"], point).is_empty():
				unreachable.append("prize_%d" % i)
			if not clear_point(point):
				blocked.append("prize_%d" % i)
		checks[map_id + "/all_interaction_and_prize_points_reachable"] = unreachable.is_empty()
		checks[map_id + "/all_interaction_and_prize_points_unblocked"] = blocked.is_empty()
		var clear_spawns := clear_point(game.world["spawn"])
		var bot_routes := true
		for pos: Vector3 in game.world["bot_spawns"]:
			clear_spawns = clear_spawns and clear_point(pos)
			bot_routes = bot_routes and not game._find_path(pos, game.world["deposits"][1]["position"]).is_empty()
		checks[map_id + "/spawn_capsules_clear"] = clear_spawns
		checks[map_id + "/all_bot_spawns_connected"] = bot_routes
		details[map_id] = {"unreachable": unreachable, "blocked": blocked, "nav_nodes": game.nav_points.size(), "nav_edge_sets": game.nav_edges.size()}
		root.size = Vector2i(1024, 576)
		await settle(3)
		checks[map_id + "/small_window_menu_fits"] = game.ui._lobby.visible and game.ui._root.get_global_rect().grow(1.0).encloses(game.ui._lobby._layout.get_global_rect())
		await game._capture(map_id + "_menu_small")
		root.size = Vector2i(1280, 720)
		await settle(3)
		await game._capture(map_id + "_lobby")
		game.ui._lobby._show_tab("玩法手册")
		var manual: Label = game.ui.find_child("LobbyManualText",true,false)
		checks[map_id + "/manual_text_fits"] = manual.get_minimum_size().y <= manual.size.y
		if map_id == "shop_small":
			await game._capture("six_maps_manual")
		game.ui._lobby._show_tab("出发")
		game.ui.start_requested.emit()
		checks[map_id + "/start_restores_player_camera"] = root.get_camera_3d() == game.player._third_camera and game._running()
		game._pause()
		game.player.position = game.world["pickups"][0]["position"]
		await physics_frame
		game.nearby = game._nearest_station(game.player.position)
		game._tick_interaction(2.1, true)
		checks[map_id + "/pickup_works"] = game.bag == 1 and game.score == 0
		game.player.position = game.world["deposits"][0]["position"]
		await physics_frame
		game.nearby = game._nearest_station(game.player.position)
		game._tick_interaction(2.1, true)
		checks[map_id + "/redeem_works"] = game.bag == 0 and game.score == 1
		var prize: Dictionary = game._spawn_public_prize()
		game.player.position = prize["position"]
		await physics_frame
		checks[map_id + "/real_prize_works"] = game._resolve_prize(prize["id"], -1) and game.bag == 2
		game.player.position = game.world["test_positions"]["screenshot_spawn"]
		game.player.rotation.y = 0.0
		await physics_frame
		game.nearby = game._nearest_station(game.player.position)
		game.ui.hide_overlay()
		game.ui._notice.hide()
		await game._capture(map_id + "_third")
		game.player.toggle_view()
		checks[map_id + "/first_person_camera_works"] = game.player.first_person and root.get_camera_3d() == game.player._first_camera
		await game._capture(map_id + "_first")
		game.player.toggle_view()
		var camera := Camera3D.new()
		game.add_child(camera)
		var view: Dictionary = game.world["capture_views"]["hall"]
		camera.position = view["position"]
		camera.look_at(view["target"])
		camera.make_current()
		game.ui._hud.hide()
		await game._capture(map_id + "_overview")
		if map_id == "banquet":
			camera.fov = 42.0
			camera.position = game.player.position + Vector3(1.4, 1.3, -2.7)
			camera.look_at(game.player.position + Vector3.UP * 1.0)
			await game._capture("abstract_character")
		camera.queue_free()
		game.player._apply_view()
		var selected_before: String = Main.preferred_map
		game._select_map("laundry" if map_id != "laundry" else "station")
		checks[map_id + "/cannot_switch_during_round"] = Main.preferred_map == selected_before
		game._finish_round()
		checks[map_id + "/result_finishes_and_hides_hud"] = game.finished and game.ui._overlay.visible and not game.ui._hud.visible
		game._restart()
		await settle()
		game = current_scene
		checks[map_id + "/restart_keeps_map_and_actor_count"] = Main.preferred_map == map_id and game.world.get("map_id", "") == map_id and get_nodes_in_group("actors").size() == 21
	var passed := true
	for result in checks.values():
		passed = passed and result
	var report := {"passed": passed, "version": ProjectSettings.get_setting("application/config/version"), "checks": checks, "details": details}
	var file := FileAccess.open(output_dir.path_join("map-checks.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print("MFZ_MAP_CHECKS ", JSON.stringify(report))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	quit(0 if passed else 1)

func clear_point(point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.85
	query.shape = shape
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.955)
	return game.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func settle(frames: int = 16) -> void:
	for i in range(frames):
		await physics_frame
