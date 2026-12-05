extends Node3D
## Offline foundation: every participant shares the same actor and visual.
const WorldBuilder = preload("res://scripts/world_builder.gd")
const Actor = preload("res://scripts/actor.gd")
const GameUI = preload("res://scripts/game_ui.gd")
const PrizeManager = preload("res://scripts/prize_manager.gd")
const Profile = preload("res://scripts/local_profile.gd")
const MapCatalog = preload("res://scripts/map_catalog.gd")
const Mischief = preload("res://scripts/mischief_controller.gd")
const Singing = preload("res://scripts/singing_controller.gd")
const Skins = preload("res://scripts/skin_catalog.gd")
const PublicEvents = preload("res://scripts/public_events.gd")
const RoundRecap = preload("res://scripts/round_recap.gd")
const CardboardDecoys = preload("res://scripts/cardboard_decoy.gd")
const ExposureController = preload("res://scripts/exposure_controller.gd")
const MobileControls = preload("res://scripts/mobile_controls.gd")
const ROUND_SECONDS: float = 300.0
const CAPACITY: int = 3
const INTERACTION_SECONDS: float = 2.0
const NPC_COUNT: int = 20
const PRIZE_REWARD: int = 2
const DECOY_COOLDOWN: float = 12.0

static var preferred_duration: float = ROUND_SECONDS
static var preferred_map: String = "shop_small"
static var preferred_mode: String = "party"
static var preferred_first_person: bool = false
static var network_bootstrap_consumed: bool = false

var world: Dictionary
var player: Actor
var ui: GameUI
var bots: Array[Dictionary] = []
var nav_points: Array[Vector3] = []
var nav_edges: Dictionary = {}
var nav_capsule: CapsuleShape3D
var cooldowns: Dictionary = {}
var rng := RandomNumberGenerator.new()
var started := false
var paused := false
var finished := false
var remaining := ROUND_SECONDS
var score := 0
var delivered := 0
var bag := 0
var interaction_progress := 0.0
var interaction_id := ""
var nearby: Dictionary = {}
var clap_time := 0.0
var fake_time := 0.0
var broadcast_time := 0.0
var broadcast_next := 24.0
var elapsed := 0.0
var help_visible := false
var smoke_mode := false
var capture_dir := ""
var party: PrizeManager
var prize_next: float = 18.0
var next_prize_site: int = 0
var prize_sites: Array[Dictionary] = []
var decoy_charges: int = 2
var decoy_cooldown: float = 0.0
var throw_time: float = 0.0
var prizes_won: int = 0
var colleagues_fooled: int = 0
var npc_prizes_won: int = 0
var npc_decoys_used: int = 0
var _menu_camera: Camera3D
var mischief: Mischief
var singing: Singing
var fun_enabled: bool = true
var practice_mode: bool = false
var public_events: PublicEvents
var recap: RoundRecap
var recap_payload: Dictionary = {}
var cardboard: CardboardDecoys
var cardboard_charges: int = 1
var cardboard_cooldown: float = 0.0
var exposure: ExposureController
var touch_controls

func _ready() -> void:
	if MobileControls.enabled():
		get_tree().quit_on_go_back = false
		ThemeDB.fallback_font = GameUI.Art.body_font()
		Engine.max_fps = 30
		get_viewport().scaling_3d_scale = 0.8
	if "--network" in OS.get_cmdline_user_args() and not network_bootstrap_consumed and not has_meta("network_match"):
		call_deferred("_open_network")
		return
	rng.randomize()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile-path="):
			Profile.storage_path = arg.trim_prefix("--profile-path=")
		elif arg.begins_with("--map="):
			var map_arg := arg.trim_prefix("--map=")
			if MapCatalog.valid(map_arg):
				preferred_map = map_arg
	if "--smoke-test" in OS.get_cmdline_user_args():
		rng.seed = 20261023
	remaining = preferred_duration
	practice_mode = preferred_mode == "practice"
	nav_capsule = CapsuleShape3D.new()
	nav_capsule.radius = 0.36
	nav_capsule.height = 1.85
	_setup_input()
	fun_enabled = not ("--smoke-test" in OS.get_cmdline_user_args() or "--legacy-check" in OS.get_cmdline_user_args())
	world = WorldBuilder.new().build(self, preferred_map)
	nav_points.assign(world["waypoints"])
	player = Actor.new()
	player.name = "Player"
	player.is_player = true
	add_child(player)
	player.position = world["spawn"]
	for i in range(NPC_COUNT):
		var actor = Actor.new()
		actor.name = "Employee_%02d" % i
		add_child(actor)
		actor.position = world["bot_spawns"][i]
		actor.rotation.y = rng.randf_range(-PI, PI)
		bots.append({"actor": actor, "phase": "wait", "wait": rng.randf_range(0.1, 2.2),
			"bag": 0, "kind": "", "target": Vector3.ZERO, "still": 0.0,
			"last": actor.position, "progress_clock": 0.0, "clapper": i % 3 != 0,
			"score": 0, "charges": 2, "next_decoy": rng.randf_range(25.0, 50.0),
			"throw_time": 0.0, "prize_id": "", "seen_prizes": {},
			"station_id": "", "pickup_cooldowns": {}, "cardboard_charges": 1,
			"next_cardboard": rng.randf_range(30.0, 50.0)})
	var crowd: Array[Node3D] = [player]
	for state in bots:
		crowd.append(state["actor"])
	for actor in crowd:
		actor.crowd = crowd
	party = PrizeManager.new()
	party.name = "PartyPrizes"
	add_child(party)
	cardboard = CardboardDecoys.new()
	cardboard.name = "CardboardDecoys"
	add_child(cardboard)
	var default_prize_sites: Array[Dictionary] = [
		{"position": Vector3(0, 0, -8.5), "location": "舞台前"},
		{"position": Vector3(-8.8, 0, -1.5), "location": "西侧宴席通道"},
		{"position": Vector3(8.8, 0, 5.5), "location": "东侧宴席通道"},
		{"position": Vector3(0, 0, 9.0), "location": "入口红毯"}]
	prize_sites.assign(world.get("prize_sites", default_prize_sites))
	next_prize_site = rng.randi_range(0, prize_sites.size() - 1)
	mischief = Mischief.new()
	add_child(mischief)
	mischief.setup(self)
	mischief.damage_dealt.connect(_recap_damage)
	mischief.actor_defeated.connect(_recap_defeated)
	public_events = PublicEvents.new()
	public_events.event_started.connect(_public_event_started)
	exposure=ExposureController.new()
	exposure.setup(self)
	mischief.damage_dealt.connect(exposure.on_damage)
	mischief.actor_defeated.connect(exposure.on_defeated)
	recap = RoundRecap.new()
	recap.name = "RoundRecap"
	add_child(recap)
	singing = Singing.new()
	add_child(singing)
	singing.setup(self)
	_menu_camera = Camera3D.new()
	_menu_camera.name = "LobbyCamera"
	var lobby_view: Dictionary = world.get("lobby_view", {"position": Vector3(2.2, 2.6, 9.0), "target": Vector3(-0.4, 1.3, -3.0)})
	_menu_camera.position = lobby_view["position"]
	_menu_camera.fov = 57.0
	add_child(_menu_camera)
	_menu_camera.look_at(lobby_view["target"])
	ui = GameUI.new()
	ui.selected_duration = preferred_duration
	ui.selected_map = preferred_map
	ui.selected_mode = preferred_mode
	ui.selected_first_person = preferred_first_person
	add_child(ui)
	ui.duration_selected.connect(_select_duration)
	ui.map_selected.connect(_select_map)
	ui.mode_selected.connect(_select_mode)
	ui.view_selected.connect(_select_initial_view)
	ui.skin_selected.connect(_select_skin)
	ui.start_requested.connect(_start_round)
	ui.resume_requested.connect(_resume)
	ui.restart_requested.connect(_restart)
	ui.quit_requested.connect(_quit)
	ui.login_submitted.connect(_login_employee)
	ui.guest_requested.connect(_login_guest)
	ui.switch_employee_requested.connect(_switch_employee)
	ui.network_requested.connect(_open_network)
	if MobileControls.enabled():
		touch_controls = MobileControls.new()
		touch_controls.setup(self)
		add_child(touch_controls)
	if Profile.session_nickname.is_empty():
		_show_login()
	else:
		ui.set_player_name(Profile.session_nickname)
		_set_login_world(false)
		ui.show_start()
	_update_ui()
	for arg in OS.get_cmdline_user_args():
		if arg == "--smoke-test":
			smoke_mode = true
		elif arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	get_window().focus_exited.connect(_on_focus_exited)
	call_deferred("_initialize_paths")

func _open_network() -> void:
	network_bootstrap_consumed=true
	get_tree().change_scene_to_file("res://scenes/network_room.tscn")

func _setup_input() -> void:
	var keys := {"move_left": KEY_A, "move_right": KEY_D, "move_forward": KEY_W,
		"move_back": KEY_S, "interact": KEY_E, "guard": KEY_R, "sing": KEY_T}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var key := InputEventKey.new()
		key.physical_keycode = keys[action]
		InputMap.action_add_event(action, key)

func _initialize_paths() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	await get_tree().physics_frame
	if not is_inside_tree() or is_queued_for_deletion():
		return
	await get_tree().physics_frame
	if not is_inside_tree() or is_queued_for_deletion():
		return
	# Sweep the whole actor volume so both coffee tables and taller dining
	# tables block routes, independently of the height of their tabletops.
	for i in range(nav_points.size()):
		nav_edges[i] = []
	for i in range(nav_points.size()):
		for j in range(i + 1, nav_points.size()):
			if nav_points[i].distance_to(nav_points[j]) <= 7.0 and _walk_clear(nav_points[i], nav_points[j]):
				nav_edges[i].append(j)
				nav_edges[j].append(i)
	if "--smoke-test" in OS.get_cmdline_user_args():
		call_deferred("_run_smoke_test")

func _running() -> bool:
	return started and not paused and not finished

func _unhandled_input(event: InputEvent) -> void:
	if smoke_mode:
		return
	if event is InputEventMouseMotion and _running() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.look(event.relative)
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			if started and not finished:
				if paused:
					_resume()
				else:
					_pause()
		KEY_F5:
			_restart()
		KEY_V:
			if _running():
				player.toggle_view()
		KEY_TAB:
			if _running():
				help_visible = not help_visible
				ui.set_help_visible(help_visible)
		KEY_B:
			if _running():
				clap_time = 3.0
				fake_time = 0.0
		KEY_G:
			if _running() and not nearby.is_empty():
				fake_time = 2.0
				clap_time = 0.0
				ui.show_notice("假装操作中……不会领取或交出福利券。", 2.0)
		KEY_Q:
			if _running():
				_try_player_decoy()
		KEY_C:
			if _running():
				_try_player_cardboard()
		KEY_F:
			if _running():
				mischief.request_kick(player)
		KEY_F8:
			if _running():
				singing.toggle_microphone()
		KEY_F9:
			if _running():
				singing.cycle_preset()
		KEY_F10:
			if _running():
				singing.toggle_monitor()
		KEY_H:
			if _running():
				singing.tap_rhythm()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if _running() and player.stagger_time <= 0.0:
				var poses: Array[String] = ["phone", "tie", "shrug", "dance", "sneeze"]
				player.react(poses[event.physical_keycode - KEY_1], 1.6)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(ui):
		return
	if _running():
		remaining = maxf(0.0, remaining - delta)
		if remaining <= 0.0:
			_finish_round()
			_update_ui()
			return
		elapsed += delta
		player.move_intent = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		player.guarding = Input.is_action_pressed("guard")
		if fun_enabled:
			mischief.tick(delta)
			if finished:
				_update_ui()
				return
			singing.tick(delta, Input.is_action_pressed("sing"))
		clap_time = maxf(0.0, clap_time - delta)
		fake_time = maxf(0.0, fake_time - delta)
		throw_time = maxf(0.0, throw_time - delta)
		decoy_cooldown = maxf(0.0, decoy_cooldown - delta)
		cardboard_cooldown = maxf(0.0, cardboard_cooldown - delta)
		cardboard.tick(delta)
		if player.move_intent.length() > 0.1:
			clap_time = 0.0
			fake_time = 0.0
		for key in cooldowns.keys():
			cooldowns[key] = maxf(0.0, float(cooldowns[key]) - delta)
		_update_broadcast(delta)
		_update_party(delta)
		exposure.tick(delta)
		_update_bots(delta)
		nearby = _nearest_station(player.global_position)
		_tick_interaction(delta, Input.is_action_pressed("interact") and not player.guarding and player.stagger_time <= 0.0 and not singing.recording)
		if interaction_progress > 0.0 or fake_time > 0.0 or throw_time > 0.0:
			player.set_pose("interact")
		elif clap_time > 0.0:
			player.set_pose("clap")
		else:
			player.set_pose("carry" if bag > 0 else "idle")
		if fun_enabled:
			_observe_public_player(delta)
			_observe_public_bots(delta)
	else:
		player.move_intent = Vector2.ZERO
	_update_ui()

func _start_round() -> void:
	if Profile.session_nickname.is_empty() and not smoke_mode:
		return
	_initialize_recap()
	started = true
	singing.visible = true
	mischief.loot.visible = true
	_set_login_world(false)
	paused = false
	finished = false
	if player.first_person != preferred_first_person:
		player.toggle_view()
	_set_actors_active(true)
	ui.hide_overlay()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if smoke_mode or MobileControls.enabled() else Input.MOUSE_MODE_CAPTURED
	ui.show_notice("练习开场：不触发识破与围攻，可以熟悉领券、动作和唱歌任务。" if practice_mode else "小心被同事识破！露馅变红 12 秒，避开视线或做动作可降低怀疑。", 6.0)

func _show_login() -> void:
	var preferences := Profile.load_preferences()
	_set_actors_active(false)
	_set_login_world(true)
	ui.show_login(str(preferences["nickname"]), bool(preferences["remember"]))

func _login_employee(nickname: String, remember: bool) -> void:
	if started:
		return
	var clean := nickname.strip_edges()
	var error := Profile.validate_nickname(clean)
	if not error.is_empty():
		ui._login.show_error(error)
		return
	Profile.session_nickname = clean
	var save_error := Profile.save_preferences(clean, remember)
	ui.profile_note = "昵称暂未记住，下次需重新输入。" if save_error != OK else ""
	ui.set_player_name(clean)
	_set_login_world(false)
	ui.show_start()

func _login_guest() -> void:
	if started:
		return
	Profile.session_nickname = "临时同事"
	ui.profile_note = "本次以临时员工身份体验。"
	ui.set_player_name(Profile.session_nickname)
	_set_login_world(false)
	ui.show_start()

func _switch_employee() -> void:
	if started:
		return
	Profile.session_nickname = ""
	ui.profile_note = ""
	_show_login()

func _set_login_world(login_visible: bool) -> void:
	var show_game: bool = not login_visible and started
	get_node("BanquetHall").visible = show_game
	player.visible = show_game
	party.visible = show_game
	if is_instance_valid(singing):
		singing.visible = not login_visible and started
		mischief.loot.visible = show_game
	for state in bots:
		state["actor"].visible = show_game
	if not login_visible and not started:
		_menu_camera.make_current()
	else:
		player._apply_view()

func _select_duration(seconds: float) -> void:
	if started:
		return
	if seconds not in [180.0, 300.0, 480.0]:
		return
	preferred_duration = seconds
	remaining = seconds
	_update_ui()

func _select_mode(mode_id: String) -> void:
	if started or mode_id not in ["party", "practice"]:
		return
	preferred_mode = mode_id
	practice_mode = mode_id == "practice"

func _select_initial_view(first_person: bool) -> void:
	if not started:
		preferred_first_person = first_person

func _select_skin(skin_id: String) -> void:
	if started or not Skins.select(skin_id):
		return
	player.set_skin(skin_id)
	for state in bots:
		state["actor"].set_skin(skin_id)
	ui.refresh_skin()

func _select_map(map_id: String) -> void:
	if started or Profile.session_nickname.is_empty() or not MapCatalog.valid(map_id) or map_id == preferred_map:
		return
	preferred_map = map_id
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()

func _pause() -> void:
	paused = true
	singing.stop_audio()
	interaction_progress = 0.0
	_set_actors_active(false)
	ui.set_notice_paused(true)
	ui.show_pause()

func _on_focus_exited() -> void:
	if not smoke_mode and _running():
		_pause()

func _notification(what: int) -> void:
	if not MobileControls.enabled():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if is_instance_valid(touch_controls):
			touch_controls.reset_touches()
		if is_instance_valid(singing):
			singing.stop_audio()
		if started and not finished and not paused:
			_pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if has_meta("network_match") and not started:
			return
		if started and not finished:
			_resume() if paused else _pause()
		else:
			_quit()

func _resume() -> void:
	paused = false
	_set_actors_active(true)
	ui.set_notice_paused(false)
	ui.hide_overlay()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if smoke_mode or MobileControls.enabled() else Input.MOUSE_MODE_CAPTURED

func _restart() -> void:
	singing.stop_audio()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()

func _quit() -> void:
	singing.stop_audio()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().quit()

func _set_actors_active(value: bool) -> void:
	player.active = value
	player.set_physics_process(value)
	for state in bots:
		state["actor"].active = value and not state["actor"].out_of_round
		state["actor"].set_physics_process(value and not state["actor"].out_of_round)

func _finish_round() -> void:
	if finished:
		return
	finished = true
	recap.seal(true)
	recap_payload = recap.reveal()
	singing.stop_audio()
	interaction_progress = 0.0
	interaction_id = ""
	player.move_intent = Vector2.ZERO
	_set_actors_active(false)
	ui.set_help_visible(false)
	ui.show_result(score, delivered, bag, {"rank": _rank(), "best": _best_score(),
		"prizes": prizes_won, "fooled": colleagues_fooled, "participants": NPC_COUNT + 1,
		"defeated": player.out_of_round, "loss": mischief.death_loss, "songs": singing.completed})
	ui.set_recap_ready(_show_round_recap)

func _initialize_recap() -> void:
	if not is_instance_valid(recap):
		return
	recap.register_actor("h_1", true, Profile.session_nickname)
	for index in range(bots.size()):
		recap.register_actor("ai_%02d" % index, false)

func _recap_actor_id(actor) -> String:
	if actor == player:
		return "h_1"
	for index in range(bots.size()):
		if bots[index]["actor"] == actor:
			return "ai_%02d" % index
	return ""

func _recap_owner_id(owner: int) -> String:
	if owner == -1:
		return "h_1"
	if owner >= 0 and owner < bots.size():
		return "ai_%02d" % owner
	return ""

func _recap_damage(attacker, target, amount: int) -> void:
	if is_instance_valid(recap):
		recap.record_event("kick", _recap_actor_id(attacker), _recap_actor_id(target), amount, elapsed)

func _recap_defeated(actor, loss: int) -> void:
	if is_instance_valid(recap):
		recap.record_event("defeated", _recap_actor_id(actor), "", loss, elapsed)

func _show_round_recap() -> void:
	if finished and is_instance_valid(recap):
		recap.present_ui(recap_payload, ui)

func _public_event_started(_id: int, message: String, duration: float) -> void:
	broadcast_time = duration
	ui.show_notice(message, 5.0)

func _observe_public_player(delta: float) -> void:
	if public_events.observe(player, player._pose == "clap", delta):
		score += PublicEvents.REWARD
		recap.record_event("applause", _recap_actor_id(player), "", PublicEvents.REWARD, elapsed)
		ui.show_notice("认真鼓掌，积分 +1。", 2.0)

func _observe_public_bots(delta: float) -> void:
	for state in bots:
		var actor = state["actor"]
		if public_events.observe(actor, actor._pose == "clap", delta):
			state["score"] = int(state["score"]) + PublicEvents.REWARD
			recap.record_event("applause", _recap_actor_id(actor), "", PublicEvents.REWARD, elapsed)

func _nearest_station(from: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var distance := 1.65
	for kind: String in ["pickups", "deposits"]:
		for station: Dictionary in world[kind]:
			var d := _flat_distance(from, station["position"])
			if d < distance and _line_clear(from + Vector3.UP, station["position"] + Vector3.UP):
				distance = d
				best = station.duplicate()
				best["kind"] = kind
	for prize in party.prizes:
		var d := _flat_distance(from, prize["position"])
		if d < distance and _line_clear(from + Vector3.UP, prize["position"] + Vector3.UP):
			distance = d
			best = prize.duplicate()
	for item in mischief.loot.items:
		var d := _flat_distance(from, item["position"])
		if d < distance and mischief.can_collect(item, bag, decoy_charges, cardboard_charges) and _line_clear(from + Vector3.UP, item["position"] + Vector3.UP):
			distance = d
			best = item.duplicate()
	return best

func _can_interact(station: Dictionary) -> bool:
	if station.is_empty() or fake_time > 0.0:
		return false
	if player.out_of_round or player.guarding or player.stagger_time > 0.0 or singing.recording:
		return false
	if station["kind"] == "loot":
		return mischief.can_collect(mischief.loot.find_item(str(station["id"])), bag, decoy_charges, cardboard_charges)
	if station["kind"] == "pickups":
		return bag < CAPACITY and float(cooldowns.get(station["id"], 0.0)) <= 0.0
	if station["kind"] == "prize":
		return not party.find_prize(str(station["id"])).is_empty() and bag <= CAPACITY - PRIZE_REWARD
	return bag > 0

func _tick_interaction(delta: float, held: bool) -> void:
	if finished:
		return
	if not held or not _can_interact(nearby) or player.move_intent.length() > 0.1:
		interaction_progress = 0.0
		interaction_id = ""
		return
	if interaction_id != nearby["id"]:
		interaction_progress = 0.0
		interaction_id = nearby["id"]
	clap_time = 0.0
	interaction_progress += delta
	if interaction_progress >= INTERACTION_SECONDS:
		_complete_interaction(nearby)
		interaction_progress = 0.0

func _complete_interaction(station: Dictionary) -> void:
	if not _can_interact(station):
		return
	if station["kind"] == "loot":
		var recovered := mischief.collect(str(station["id"]))
		ui.show_notice("捡回掉落物 ×%d。" % recovered, 2.0)
	elif station["kind"] == "prize":
		_resolve_prize(str(station["id"]), -1)
	elif station["kind"] == "pickups":
		bag = mini(CAPACITY, bag + 1)
		cooldowns[station["id"]] = 5.0
		ui.show_notice("拿到 1 张福利券！同一柜台需稍等 5 秒。", 2.5)
	else:
		var count := bag
		score += count
		delivered += count
		recap.record_event("score", _recap_actor_id(player), "", count, elapsed)
		bag = 0
		decoy_charges = mini(3, decoy_charges + 1)
		ui.show_notice("兑奖成功！积分 +%d，空福袋补充 1 个。" % count, 2.5)
	player.set_carry_count(bag)

func _update_broadcast(delta: float) -> void:
	if fun_enabled:
		public_events.tick(delta, elapsed)
		broadcast_time = public_events.remaining
		broadcast_next = public_events.next_at
		return
	broadcast_time = maxf(0.0, broadcast_time - delta)
	if elapsed >= broadcast_next:
		broadcast_time = 6.0
		broadcast_next += 28.0
		ui.show_notice("广播：领导再讲两句，请大家鼓掌！按 B 跟上节奏。", 5.0)

func _update_bots(delta: float) -> void:
	for i in range(bots.size()):
		var state: Dictionary = bots[i]
		var actor = state["actor"]
		if actor.out_of_round:
			actor.active = false
			continue
		if fun_enabled and exposure.tick_bot(state,delta):
			continue
		if fun_enabled and elapsed >= float(state["next_cardboard"]):
			state["next_cardboard"] = elapsed + rng.randf_range(28.0, 42.0)
			if state["phase"] != "work" and int(state["cardboard_charges"]) > 0 and rng.randf() < 0.45:
				if _place_cardboard(actor):
					state["cardboard_charges"] = int(state["cardboard_charges"]) - 1
		if actor.stagger_time > 0.0:
			actor.set_pose("idle")
			continue
		if state["kind"] == "loot" and mischief.loot.find_item(str(state["prize_id"])).is_empty():
			state["kind"] = ""
			state["phase"] = "wait"
			state["wait"] = 0.2
			actor.stop_path()
		state["throw_time"] = maxf(0.0, float(state["throw_time"]) - delta)
		if state["kind"] == "prize" and party.find_prize(str(state["prize_id"])).is_empty():
			state["kind"] = ""
			state["phase"] = "wait"
			state["wait"] = rng.randf_range(0.1, 0.4)
			actor.stop_path()
		if broadcast_time > 0.0 and state["clapper"] and state["phase"] != "work":
			actor.active = false
			actor.set_pose("clap")
			continue
		actor.active = true
		if state["phase"] == "move":
			actor.set_pose("interact" if float(state["throw_time"]) > 0.0 else ("carry" if int(state["bag"]) > 0 else "idle"))
			if actor.path_finished():
				state["phase"] = "work" if _flat_distance(actor.position, state["target"]) < 0.7 else "wait"
				state["wait"] = Singing.TARGET_SECONDS if state["kind"] == "song" else 2.0
			state["progress_clock"] = float(state["progress_clock"]) + delta
			if float(state["progress_clock"]) >= 0.5:
				if _flat_distance(actor.position, state["last"]) < 0.2:
					state["still"] = float(state["still"]) + float(state["progress_clock"])
				else:
					state["still"] = 0.0
				state["progress_clock"] = 0.0
				state["last"] = actor.position
				if float(state["still"]) >= 1.5:
					actor.stop_path()
					_choose_bot_target(state, i)
					state["still"] = 0.0
		elif state["phase"] == "work":
			actor.set_pose("sing" if state["kind"] == "song" else ("idle" if state["kind"] == "leisure" else "interact"))
			if state["kind"] == "song" and fun_enabled and float(state["wait"]) > 0.0 and int(float(state["wait"]) * 2.0) != int((float(state["wait"]) - delta) * 2.0):
				singing.play_note(actor.position)
			state["wait"] = float(state["wait"]) - delta
			if float(state["wait"]) <= 0.0:
				if state["kind"] == "loot":
					mischief.collect(str(state["prize_id"]), i)
				elif state["kind"] == "song":
					state["score"] = int(state["score"]) + Singing.REWARD
					actor.health = mini(100, actor.health + 10)
					state["song_next"] = elapsed + Singing.TASK_COOLDOWN
				elif state["kind"] == "prize":
					_resolve_prize(str(state["prize_id"]), i)
				elif state["kind"] == "deposits":
					recap.record_event("score", _recap_actor_id(actor), "", int(state["bag"]), elapsed)
					state["score"] = int(state["score"]) + int(state["bag"])
					state["bag"] = 0
					state["charges"] = mini(3, int(state["charges"]) + 1)
				elif state["kind"] == "pickups":
					state["bag"] = mini(3, int(state["bag"]) + 1)
					state["pickup_cooldowns"][state["station_id"]] = elapsed + 5.0
				actor.set_carry_count(state["bag"])
				state["phase"] = "wait"
				state["wait"] = rng.randf_range(0.4, 1.8)
		else:
			actor.set_pose("interact" if float(state["throw_time"]) > 0.0 else ("carry" if int(state["bag"]) > 0 else "idle"))
			state["wait"] = float(state["wait"]) - delta
			if float(state["wait"]) <= 0.0:
				_choose_bot_target(state, i)

func _choose_bot_target(state: Dictionary, index: int) -> void:
	if state["actor"].out_of_round:
		return
	if fun_enabled and rng.randf() < 0.12 and _assign_figure_observation(state):
		return
	if fun_enabled and mischief.assign_loot(state, index):
		return
	if int(state["bag"]) <= CAPACITY - PRIZE_REWARD:
		for prize in party.prizes:
			if _flat_distance(state["actor"].position, prize["position"]) <= 11.0 and _assign_prize_target(state, index, prize):
				return
	if fun_enabled and singing.assign_npc_song(state):
		return
	var kind := "deposits" if int(state["bag"]) >= 2 else "pickups"
	if int(state["bag"]) < 2 and rng.randf() < 0.22 and not world.get("leisure_points", []).is_empty():
		kind = "leisure"
	var options: Array = world["leisure_points"] if kind == "leisure" else world[kind]
	var start: int = rng.randi_range(0, options.size() - 1)
	# Keep a reservation while walking, working and waiting at a counter.
	# Slots run along its front, never behind the counter or into the furniture.
	for step in range(options.size()):
		var station: Dictionary = options[(start + step) % options.size()]
		if kind == "pickups" and float(state["pickup_cooldowns"].get(station["id"], 0.0)) > elapsed:
			continue
		for slot in range(1 if kind == "leisure" else 3):
			var target: Vector3 = station["position"]
			if kind != "leisure":
				var queue_axis: Vector3 = station.get("queue_axis", Vector3.RIGHT)
				target += queue_axis * float((slot + index) % 3 - 1) * 0.95
			if not _bot_slot_available(target, state["actor"]):
				continue
			var route := _find_path(state["actor"].position, target)
			if route.is_empty():
				continue
			state["kind"] = kind
			state["station_id"] = str(station.get("id", ""))
			state["target"] = target
			state["phase"] = "move"
			state["still"] = 0.0
			state["actor"].follow_path(route)
			return
	state["phase"] = "wait"
	state["wait"] = rng.randf_range(0.7, 1.3)
	state["actor"].stop_path()

func _assign_figure_observation(state: Dictionary) -> bool:
	# Treat nearby people and cardboard silhouettes identically: decisions use
	# visible positions only, never a human/AI or decoy identity flag.
	var actor: Actor = state["actor"]
	var figures: Array[Vector3] = []
	for other in actor.crowd:
		if other != actor and is_instance_valid(other) and not other.out_of_round and _flat_distance(actor.position, other.position) < 6.0:
			figures.append(other.position)
	for candidate in cardboard.observe_candidates(actor.position, 6.0):
		figures.append(candidate["position"])
	figures.shuffle()
	for position_value in figures:
		if not _line_clear(actor.position + Vector3.UP, position_value + Vector3.UP):
			continue
		var direction := actor.position - position_value
		direction.y = 0.0
		if direction.length() < 0.1:
			continue
		var target: Vector3 = position_value + direction.normalized() * 1.2
		if not _bot_slot_available(target, actor):
			continue
		var route := _find_path(actor.position, target)
		if route.is_empty():
			continue
		state["kind"] = "observe"
		state["target"] = target
		state["phase"] = "move"
		actor.follow_path(route)
		return true
	return false

func _bot_slot_available(target: Vector3, actor: Actor) -> bool:
	if _flat_distance(player.position, target) < 0.85:
		return false
	for other in bots:
		if other["actor"] == actor or other["actor"].out_of_round:
			continue
		if _flat_distance(other["actor"].position, target) < 0.85:
			return false
		if not str(other["kind"]).is_empty() and _flat_distance(other["target"], target) < 0.85:
			return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = nav_capsule
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY, target + Vector3.UP * 0.955)
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _update_party(delta: float) -> void:
	party.tick(delta)
	if elapsed >= prize_next:
		_spawn_public_prize()
		prize_next = elapsed + 40.0
	for i in range(bots.size()):
		var state := bots[i]
		if state["actor"].out_of_round:
			continue
		if elapsed < float(state["next_decoy"]):
			continue
		state["next_decoy"] = elapsed + rng.randf_range(22.0, 42.0)
		if broadcast_time <= 0.0 and state["phase"] != "work" and int(state["charges"]) > 0:
			if _throw_decoy(state["actor"], i):
				state["charges"] = int(state["charges"]) - 1
				state["throw_time"] = 0.7
				npc_decoys_used += 1

func _spawn_public_prize() -> Dictionary:
	# Cycle across open areas, away from counters and dining furniture.
	var site := prize_sites[next_prize_site]
	next_prize_site = (next_prize_site + 1) % prize_sites.size()
	var prize := party.spawn_prize(site["position"], true, -2, 20.0, str(site["location"]))
	ui.show_notice("广播：%s 有限时年终福袋！留出 2 格，按住 E 拆开。" % site["location"], 5.0)
	_attract_to_prize(prize)
	return prize

func _try_player_decoy() -> bool:
	if decoy_charges <= 0:
		ui.show_notice("空福袋用完了，成功兑奖可补充 1 个。", 2.5)
		return false
	if decoy_cooldown > 0.0:
		ui.show_notice("空福袋再等 %d 秒可用。" % int(ceilf(decoy_cooldown)), 2.0)
		return false
	if not _throw_decoy(player, -1):
		ui.show_notice("前方空间不足，或场上空福袋太多；换个位置再试。", 2.5)
		return false
	decoy_charges -= 1
	decoy_cooldown = DECOY_COOLDOWN
	throw_time = 0.7
	ui.show_notice("空福袋放好了！附近同事可能被引开，趁机去抢真福袋。", 3.5)
	return true

func _try_player_cardboard() -> bool:
	if cardboard_charges <= 0 or cardboard_cooldown > 0.0 or player.guarding or player.stagger_time > 0.0:
		ui.show_notice("纸板替身用完、冷却中或暂时无法放置。", 2.0)
		return false
	if not _place_cardboard(player):
		ui.show_notice("前方空间不足，或纸板替身已达到上限。", 2.0)
		return false
	cardboard_charges -= 1
	cardboard_cooldown = 18.0
	throw_time = 0.7
	ui.show_notice("纸板同事就位！侧面较薄，靠近观察可能发现。", 3.0)
	return true

func _place_cardboard(actor: Actor) -> bool:
	if not _running() or actor.out_of_round or actor.guarding or actor.stagger_time > 0.0:
		return false
	var at: Vector3 = actor.position - actor.global_basis.z * 1.8
	at.y = 0.0
	if not _walk_clear(actor.position, at):
		return false
	for other in actor.crowd:
		if other != actor and is_instance_valid(other) and not other.out_of_round and _flat_distance(at, other.position) < 0.85:
			return false
	var id: String = cardboard.spawn(at, actor.rotation.y, actor.skin_id)
	if id.is_empty():
		return false
	recap.record_event("cardboard_placed", _recap_actor_id(actor), "", 0, elapsed)
	actor.react("phone", 0.7)
	return true

func _throw_decoy(actor: Actor, owner: int) -> bool:
	if party.decoy_count() >= (2 if owner >= 0 else 4):
		return false
	var forward: Vector3 = Basis(Vector3.UP, actor.rotation.y) * Vector3.FORWARD
	for reach: float in [3.0, 2.5, 2.0, 1.5]:
		var at: Vector3 = actor.position + forward * reach
		at.y = 0.0
		if absf(at.x) > 20.8 or absf(at.z) > 15.5 or not _walk_clear(actor.position, at):
			continue
		var prize := party.spawn_prize(at, false, owner, 9.0, "人群附近")
		recap.record_event("decoy_placed", _recap_actor_id(actor), "", 0, elapsed)
		_attract_to_prize(prize)
		return true
	return false

func _attract_to_prize(prize: Dictionary) -> void:
	var candidates: Array[int] = []
	for i in range(bots.size()):
		if not bots[i]["actor"].out_of_round and bots[i]["phase"] != "work" and bots[i]["kind"] != "prize":
			candidates.append(i)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		return _flat_distance(bots[a]["actor"].position, prize["position"]) < _flat_distance(bots[b]["actor"].position, prize["position"]))
	var attracted := 0
	for index in candidates:
		var state := bots[index]
		if int(state["bag"]) > CAPACITY - PRIZE_REWARD or _flat_distance(state["actor"].position, prize["position"]) > 11.0:
			continue
		if _assign_prize_target(state, index, prize):
			attracted += 1
			if attracted >= 3:
				break

func _assign_prize_target(state: Dictionary, index: int, prize: Dictionary) -> bool:
	if state["actor"].out_of_round:
		return false
	if int(prize["owner"]) == index or state["seen_prizes"].has(prize["id"]):
		return false
	for slot in range(6):
		var angle := float((slot + index) % 6) * TAU / 6.0
		var target: Vector3 = prize["position"] + Vector3(cos(angle), 0, sin(angle)) * 1.0
		if not _bot_slot_available(target, state["actor"]):
			continue
		var route := _find_path(state["actor"].position, target)
		if route.is_empty():
			continue
		state["kind"] = "prize"
		state["prize_id"] = prize["id"]
		state["seen_prizes"][prize["id"]] = true
		state["target"] = target
		state["phase"] = "move"
		state["still"] = 0.0
		state["actor"].follow_path(route)
		return true
	return false

func _resolve_prize(id: String, participant: int) -> bool:
	var prize := party.find_prize(id)
	if prize.is_empty() or finished:
		return false
	var actor: Actor = player if participant < 0 else bots[participant]["actor"]
	var carried: int = bag if participant < 0 else int(bots[participant]["bag"])
	if carried > CAPACITY - PRIZE_REWARD or _flat_distance(actor.position, prize["position"]) >= 1.65:
		return false
	party.remove_prize(id)
	if prize["real"]:
		recap.record_event("prize", _recap_actor_id(actor), "", 0, elapsed)
		if participant < 0:
			bag += PRIZE_REWARD
			prizes_won += 1
			ui.show_notice("抢到真福袋！福利券 +2，快到金色柜台兑奖。", 3.5)
		else:
			bots[participant]["bag"] = carried + PRIZE_REWARD
			npc_prizes_won += 1
			ui.show_notice("一位同事抢先拆走了真福袋，继续领券兑奖追上积分！", 3.0)
	else:
		var owner_id := _recap_owner_id(int(prize["owner"]))
		if not owner_id.is_empty():
			recap.record_event("decoy_deceived", owner_id, _recap_actor_id(actor), 0, elapsed)
		if int(prize["owner"]) == -1 and participant >= 0:
			colleagues_fooled += 1
			ui.show_notice("你的空福袋骗到一位同事，趁现在换路线！", 3.0)
		elif participant < 0:
			ui.show_notice("空的！有人放了诱饵，记住刚才是谁在附近操作。", 3.5)
	actor.set_carry_count(bag if participant < 0 else int(bots[participant]["bag"]))
	return true

func _rank() -> int:
	var rank := 1
	for state in bots:
		if not state["actor"].out_of_round and int(state["score"]) > score:
			rank += 1
	return rank

func _best_score() -> int:
	var best := score
	for state in bots:
		if not state["actor"].out_of_round:
			best = maxi(best, int(state["score"]))
	return best

func _line_clear(a: Vector3, b: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _walk_clear(a: Vector3, b: Vector3) -> bool:
	var direction := b - a
	if direction.length() < 0.01:
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = nav_capsule
	query.collision_mask = 1
	query.margin = 0.015
	query.transform = Transform3D(Basis.IDENTITY, a + Vector3.UP * 0.955)
	query.motion = direction
	var travel := get_world_3d().direct_space_state.cast_motion(query)
	return travel[0] >= 0.999

func _find_path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	if _walk_clear(from, to):
		result.append(to)
		return result
	var start := _nearest_visible_nav(from)
	var goal := _nearest_visible_nav(to)
	if start < 0 or goal < 0:
		return result
	var distances: Dictionary = {start: 0.0}
	var previous: Dictionary = {}
	var open: Array[int] = [start]
	while not open.is_empty():
		var current: int = open[0]
		for candidate in open:
			if float(distances[candidate]) < float(distances[current]):
				current = candidate
		open.erase(current)
		if current == goal:
			break
		for next: int in nav_edges.get(current, []):
			var cost: float = float(distances[current]) + nav_points[current].distance_to(nav_points[next])
			if not distances.has(next) or cost < float(distances[next]):
				distances[next] = cost
				previous[next] = current
				if not open.has(next):
					open.append(next)
	if not distances.has(goal):
		return result
	var chain: Array[int] = [goal]
	var cursor: int = goal
	while cursor != start:
		cursor = int(previous[cursor])
		chain.push_front(cursor)
	for point_index in chain:
		result.append(nav_points[point_index])
	result.append(to)
	return result

func _nearest_visible_nav(point: Vector3) -> int:
	var best := -1
	var distance := INF
	for i in range(nav_points.size()):
		var d := point.distance_to(nav_points[i])
		if d < distance and _walk_clear(point, nav_points[i]):
			distance = d
			best = i
	return best

func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _update_ui() -> void:
	var map_info := MapCatalog.info(preferred_map)
	var hint: String = map_info["route"]
	if fake_time > 0.0:
		hint = "正在假装操作……可以移动取消。"
	elif not nearby.is_empty():
		if nearby["kind"] == "loot":
			hint = "掉落物 · 按住 E 两秒拾取，背包已满时保留剩余部分。"
		elif nearby["kind"] == "prize":
			if bag > CAPACITY - PRIZE_REWARD:
				hint = "拆福袋需要空出 2 格，先把手里的福利券拿去兑奖。"
			elif int(nearby["owner"]) == -1:
				hint = "这是你放的空福袋，附近同事可能会过来查看。"
			else:
				hint = "按住 E 两秒拆福袋 · 真假拆开才知道，小心同事抢先！"
		elif nearby["kind"] == "pickups":
			if bag >= CAPACITY:
				hint = "礼品袋已满（3/3），先去金色柜台兑奖。"
			elif float(cooldowns.get(nearby["id"], 0.0)) > 0.0:
				hint = "%s · 再等 %.0f 秒，或换一个领取点。" % [nearby["name"], ceilf(cooldowns[nearby["id"]])]
			else:
				hint = "%s · 按住 E 两秒领取 1 张券；G 假装操作。" % nearby["name"]
		else:
			hint = "按住 E 两秒交出 %d 张券，获得 %d 积分。" % [bag, bag] if bag > 0 else "还没有福利券，先去领取台。"
	var current_prize := party.real_prize()
	var event_text := "下轮福袋 %d 秒 · 领券兑奖冲榜" % int(ceilf(maxf(0.0, prize_next - elapsed)))
	if not current_prize.is_empty():
		event_text = "%s · 福袋剩 %d 秒 · 留出 2 格" % [current_prize["location"], int(ceilf(current_prize["remaining"]))]
	elif broadcast_time > 0.0:
		event_text = "领导发言 · B 鼓掌 2 秒得 1 分，也可以趁机行动" if fun_enabled else "领导发言 · B 鼓掌，也可以趁机行动"
	if singing.near_stage() and nearby.is_empty():
		hint = "摸鱼小调：F8 启用麦克风后按住 T 唱；也可每秒跟拍按 H。"
	ui.update_state({"time": remaining, "score": score, "bag": bag, "capacity": CAPACITY,
		"map_name": map_info["name"], "map_route": map_info["route"],
		"view": "第一人称" if player.first_person else "第三人称", "npc_count": NPC_COUNT,
		"event": event_text, "rank": _rank(), "best_score": _best_score(),
		"decoys": decoy_charges, "decoy_cooldown": decoy_cooldown,
		"cardboards": cardboard_charges, "cardboard_cooldown": cardboard_cooldown,
		"prizes": prizes_won, "fooled": colleagues_fooled,
		"suspicion": player.suspicion, "exposed_time": player.exposed_time, "exposure_grace": player.exposure_grace,
		"health": player.health, "guarding": player.guarding, "kick_cooldown": mischief.cooldowns.get(player.get_instance_id(), 0.0),
		"mic_enabled": singing.microphone_enabled, "recording": singing.recording, "voice": Singing.PRESETS[singing.preset],
		"monitor": singing.monitor, "voice_level": singing.level_db, "song_progress": singing.progress / Singing.TARGET_SECONDS,
		"song_near": singing.near_stage(), "song_cooldown": singing.cooldown, "beat": fmod(elapsed, 1.0),
		"hint": hint, "progress": interaction_progress / INTERACTION_SECONDS, "delivered": delivered})

func _capture(name_suffix: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	_update_ui()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(capture_dir)
	var picture := get_viewport().get_texture().get_image()
	picture.save_png(capture_dir.path_join(name_suffix + ".png"))

func _run_smoke_test() -> void:
	# Integration checks exercise the same progress/score functions as live input.
	var checks: Dictionary = {}
	# Bypass identity only for gameplay checks; never write a real user's profile.
	Profile.session_nickname = "自检同事"
	ui.set_player_name(Profile.session_nickname)
	_set_login_world(false)
	ui.show_start()
	await get_tree().create_timer(0.8).timeout
	checks["default_five_minutes"] = is_equal_approx(remaining, 300.0)
	for minutes: int in [3, 8, 5]:
		var duration_buttons := ui.find_children("Duration_%d" % (minutes * 60), "Button", true, false)
		if not duration_buttons.is_empty():
			var duration_button: Button = duration_buttons[0]
			duration_button.button_pressed = true
			duration_button.pressed.emit()
		checks["duration_%d_minutes" % minutes] = is_equal_approx(remaining, float(minutes * 60))
	await _capture("01_start")
	_start_round()
	var bot_initial: Vector3 = bots[3]["actor"].position
	var player_initial: Vector3 = player.position
	Input.action_press("move_forward")
	await get_tree().create_timer(0.65).timeout
	Input.action_release("move_forward")
	checks["player_movement"] = player.position.distance_to(player_initial) > 1.0
	await get_tree().create_timer(5.0).timeout
	checks["npc_moved"] = bots[3]["actor"].position.distance_to(bot_initial) > 0.5
	checks["nav_graph"] = not _find_path(world["spawn"], world["pickups"][0]["position"]).is_empty()
	var all_stations_reachable := true
	for kind: String in ["pickups", "deposits"]:
		for station: Dictionary in world[kind]:
			if _find_path(world["spawn"], station["position"]).is_empty():
				all_stations_reachable = false
	checks["all_stations_reachable"] = all_stations_reachable
	var leisure_reachable := true
	for leisure: Dictionary in world.get("leisure_points", []):
		if _find_path(world["spawn"], leisure["position"]).is_empty():
			leisure_reachable = false
	checks["leisure_areas_reachable"] = leisure_reachable
	var spawn_query := PhysicsShapeQueryParameters3D.new()
	var spawn_capsule := CapsuleShape3D.new()
	spawn_capsule.radius = 0.33
	spawn_capsule.height = 1.85
	spawn_query.shape = spawn_capsule
	spawn_query.collision_mask = 1
	var spawns_clear := true
	for spawn_position: Vector3 in world["bot_spawns"]:
		spawn_query.transform = Transform3D(Basis.IDENTITY, spawn_position + Vector3.UP * 0.955)
		if not get_world_3d().direct_space_state.intersect_shape(spawn_query, 1).is_empty():
			spawns_clear = false
	checks["npc_spawns_clear"] = spawns_clear
	var positions: Dictionary = world.get("test_positions", {})
	player.position = positions.get("wall_start", Vector3(0, 0, 10.15))
	player.rotation.y = 0.0
	await get_tree().physics_frame
	Input.action_press("move_back")
	await get_tree().create_timer(0.7).timeout
	Input.action_release("move_back")
	checks["wall_collision"] = player.position.z < float(positions.get("wall_limit", 10.55))
	checks["camera_avoids_wall"] = player.get_node("LookPivot/ThirdPersonSpringArm").get_hit_length() < 1.0
	player.position = positions.get("table_start", Vector3(-6, 0, -0.1))
	Input.action_press("move_forward")
	await get_tree().create_timer(1.2).timeout
	Input.action_release("move_forward")
	checks["table_collision"] = player.position.z > float(positions.get("table_limit", -1.6))
	player.position = positions.get("screenshot_spawn", Vector3(0, 0, 5.0))
	player.toggle_view()
	checks["first_person"] = player.first_person
	checks["first_person_hands"] = player.get_node("LookPivot/FirstPersonCamera/FirstPersonHands").visible
	await get_tree().process_frame
	await _capture("02_first_person")
	player.toggle_view()
	checks["third_person"] = not player.first_person
	# Pause simulation while testing deterministic held interaction steps.
	paused = true
	_set_actors_active(false)
	player.move_intent = Vector2.ZERO
	player.position = world["pickups"][0]["position"]
	await get_tree().physics_frame
	nearby = _nearest_station(player.position)
	checks["pickup_reachable"] = not nearby.is_empty()
	_tick_interaction(0.8, true)
	_tick_interaction(0.1, false)
	checks["release_cancels_interaction"] = interaction_progress == 0.0 and bag == 0
	for i in range(121):
		_tick_interaction(1.0 / 60.0, true)
	checks["pickup"] = bag == 1
	var previous_bag := bag
	for i in range(130):
		_tick_interaction(1.0 / 60.0, true)
	checks["cooldown_blocks_repeat"] = bag == previous_bag
	for pickup_index in [1, 2]:
		player.position = world["pickups"][pickup_index]["position"]
		await get_tree().physics_frame
		nearby = _nearest_station(player.position)
		for i in range(121):
			_tick_interaction(1.0 / 60.0, true)
	checks["capacity"] = bag == 3
	player.position = world["deposits"][0]["position"]
	await get_tree().physics_frame
	nearby = _nearest_station(player.position)
	for i in range(121):
		_tick_interaction(1.0 / 60.0, true)
	checks["deposit"] = score == 3 and delivered == 3 and bag == 0
	var blocker: Actor = bots[1]["actor"]
	var blocker_saved := blocker.position
	blocker.position = Vector3(0, 0, 10.8)
	player.position = Vector3(0, 0, 12.3)
	player.rotation.y = 0.0
	player.move_intent = Vector2(0, -1)
	player.active = true
	player.set_physics_process(true)
	# The paused root clears live input; exercise the actor directly.
	set_physics_process(false)
	await get_tree().create_timer(1.0).timeout
	checks["player_cannot_walk_through_npc"] = player.position.z > blocker.position.z + 0.6
	player.move_intent = Vector2.ZERO
	player.active = false
	player.set_physics_process(false)
	set_physics_process(true)
	blocker.position = blocker_saved
	var walking_actor: Actor = bots[0]["actor"]
	walking_actor.position = world["spawn"]
	var far_target: Vector3 = world["pickups"][world["pickups"].size() - 1]["position"]
	var full_route := _find_path(walking_actor.position, far_target)
	var route_length := 0.0
	var last_route_point: Vector3 = walking_actor.position
	for route_point in full_route:
		route_length += _flat_distance(last_route_point, route_point)
		last_route_point = route_point
	walking_actor.follow_path(full_route)
	walking_actor.active = true
	walking_actor.set_physics_process(true)
	var walk_ticks := 0
	var max_walk_ticks := int(ceil((route_length / Actor.WALK_SPEED + 8.0) * 4.0))
	while not walking_actor.path_finished() and walk_ticks < max_walk_ticks:
		await get_tree().create_timer(0.25).timeout
		walk_ticks += 1
	checks["npc_crosses_expanded_hall"] = _flat_distance(walking_actor.position, far_target) < 0.75
	var cross_hall_debug := {"position": str(walking_actor.position), "target": str(far_target),
		"waypoint": walking_actor._path_index, "path": str(walking_actor._path)}
	walking_actor.active = false
	walking_actor.set_physics_process(false)
	player.position = positions.get("screenshot_spawn", Vector3(0, 0, 4.5))
	player.rotation.y = 0.0
	_resume()
	broadcast_next = elapsed
	await get_tree().create_timer(0.3).timeout
	checks["broadcast"] = broadcast_time > 0.0
	await _capture("03_gameplay")
	smoke_mode = false
	get_window().focus_exited.emit()
	smoke_mode = true
	checks["focus_loss_pauses"] = paused
	var time_before := remaining
	var motion_before: float = bots[3]["actor"]._visual._clock
	var notice_before: float = ui._notice_timer.time_left
	await get_tree().create_timer(0.2).timeout
	checks["pause_freezes_clock"] = is_equal_approx(time_before, remaining)
	checks["pause_freezes_animation"] = is_equal_approx(motion_before, bots[3]["actor"]._visual._clock)
	checks["pause_freezes_notice"] = is_equal_approx(notice_before, ui._notice_timer.time_left)
	_resume()
	bag = 1
	player.set_carry_count(bag)
	player.position = world["deposits"][0]["position"]
	nearby = _nearest_station(player.position)
	interaction_id = nearby["id"]
	interaction_progress = 1.995
	remaining = 0.001
	Input.action_press("interact")
	_physics_process(1.0 / 60.0)
	Input.action_release("interact")
	await get_tree().create_timer(0.15).timeout
	checks["round_ends"] = finished
	checks["unbanked_not_scored"] = score == 3 and bag == 1
	checks["expiry_blocks_late_deposit"] = score == 3 and interaction_progress == 0.0
	_tick_interaction(3.0, true)
	checks["finished_round_blocks_interaction"] = score == 3 and bag == 1
	await _capture("04_result")
	if not capture_dir.is_empty() and DisplayServer.get_name() != "headless":
		ui.get_node("Interface").visible = false
		var showcase := Camera3D.new()
		showcase.fov = 64.0
		add_child(showcase)
		var overview: Dictionary = world.get("capture_views", {}).get("hall", {"position": Vector3(21, 18, 24), "target": Vector3(0, 0, -2)})
		showcase.global_position = overview["position"]
		showcase.look_at(overview["target"])
		showcase.make_current()
		await _capture("05_hall_overview")
		player.position = world["spawn"]
		player.set_carry_count(1)
		player.set_pose("carry")
		showcase.global_position = player.position + Vector3(1.5, 1.35, -2.5)
		showcase.look_at(player.position + Vector3(0, 1.0, 0))
		await get_tree().create_timer(0.25).timeout
		await _capture("06_employee_detail")
	var passed := true
	for key in checks:
		if not checks[key]:
			passed = false
	var report := {"passed": passed, "checks": checks, "score": score, "delivered": delivered,
		"engine": Engine.get_version_info()["string"], "npc_count": bots.size(), "version": ProjectSettings.get_setting("application/config/version", "unknown"),
		"default_seconds": ROUND_SECONDS, "pickup_count": world["pickups"].size(),
		"deposit_count": world["deposits"].size(), "navigation_nodes": nav_points.size()}
	if not checks["npc_crosses_expanded_hall"]:
		report["cross_hall_debug"] = cross_hall_debug
	var report_file := FileAccess.open("user://smoke-test.json", FileAccess.WRITE)
	if report_file:
		report_file.store_string(JSON.stringify(report, "\t"))
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
		var local_report := FileAccess.open(capture_dir.path_join("smoke-test.json"), FileAccess.WRITE)
		if local_report:
			local_report.store_string(JSON.stringify(report, "\t"))
	print("MFZ_SMOKE_TEST ", JSON.stringify(report))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().quit(0 if passed else 1)
