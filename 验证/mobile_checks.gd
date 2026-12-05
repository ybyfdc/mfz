extends SceneTree
const Main = preload("res://scripts/main.gd")
const Profile = preload("res://scripts/local_profile.gd")
const Art = preload("res://scripts/ui_style.gd")
var game
var touch
var checks: Dictionary = {}
var out_dir: String = "user://mfz-checks"
var screenshots: bool = false

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="):
			out_dir = arg.trim_prefix("--output-dir=")
		elif arg=="--screenshots":
			screenshots = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	Profile.storage_path = out_dir.path_join("test_profile.cfg")
	Profile.session_nickname = "手机摸鱼同事"
	Main.preferred_map = "shop_small"
	Main.preferred_mode = "practice"
	call_deferred("run")

func settle(frames: int=4) -> void:
	for i in range(frames):
		await process_frame

func record(key: String, value: bool) -> void:
	checks[key] = value
	if not value:
		print("FAILED: ",key)

func point(id: String) -> Vector2:
	return touch.buttons[id]["node"].get_global_rect().get_center()

func finger(index: int, at: Vector2, down: bool, canceled: bool=false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = down
	event.canceled = canceled
	root.push_input(event)

func drag(index: int, at: Vector2, delta: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	event.relative = delta
	root.push_input(event)

func tap(id: String, index: int=3) -> void:
	finger(index,point(id),true)
	finger(index,point(id),false)
	await settle()

func capture(title: String) -> void:
	if screenshots and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out_dir.path_join(title+".png"))

func run() -> void:
	root.size = Vector2i(1280,720)
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	game = scene
	await settle(18)
	root.focus_exited.disconnect(game._on_focus_exited)
	touch = game.touch_controls
	record("actual_mobile_layer_loaded",is_instance_valid(touch))
	record("bundled_chinese_font",Art.body_font() is FontVariation and Art.body_font().has_char("演".unicode_at(0)) and Art._mobile_source.resource_path=="res://assets/NotoSansSC.ttf")
	var text_server=TextServerManager.get_primary_interface()
	var bold_coordinates: Dictionary=text_server.font_get_variation_coordinates(Art.body_font(true).get_rids()[0])
	record("actual_chinese_bold_weight",is_equal_approx(float(bold_coordinates.get(text_server.name_to_tag("wght"),0.0)),750.0))
	record("no_mic_on_launch",not game.singing.microphone_enabled and not game.singing.recording)
	record("controls_hidden_in_lobby",not touch.surface.visible)
	await capture("01_mobile_lobby")
	var start_button = game.ui._lobby._start
	var ui_touch := InputEventScreenTouch.new()
	ui_touch.index = 0
	ui_touch.position = start_button.get_global_rect().get_center()
	ui_touch.pressed = true
	Input.parse_input_event(ui_touch)
	await settle(2)
	ui_touch = ui_touch.duplicate()
	ui_touch.pressed = false
	Input.parse_input_event(ui_touch)
	await settle()
	record("touch_mouse_emulation_starts_from_lobby",game.started)
	if not game.started:
		game._start_round()
	await settle()
	for state in game.bots:
		state["phase"]="work"
		state["wait"]=10000.0
		state["actor"].active=false
		state["actor"].set_physics_process(false)
	record("controls_visible_in_match",touch.surface.visible)
	record("mouse_not_captured",Input.mouse_mode==Input.MOUSE_MODE_VISIBLE)
	record("mobile_hud_replaces_keyboard_hud",not game.ui._hud.visible)
	var center: Vector2 = touch.joystick._base.get_global_rect().get_center()
	var start: Vector3 = game.player.position
	finger(0,center,true)
	drag(0,center+Vector2(70,0),Vector2(70,0))
	await settle(9)
	record("real_touch_stick_moves_player",game.player.position.distance_to(start)>0.15 and Input.get_action_strength("move_right")>0.5)
	var look_at: Vector2 = touch.surface.position+Vector2(touch.surface.size.x*0.58,260)
	var yaw: float = game.player.rotation.y
	finger(1,look_at,true)
	drag(1,look_at+Vector2(72,-20),Vector2(72,-20))
	finger(2,point("guard"),true)
	await settle()
	record("three_finger_move_look_guard",game.player.rotation.y<yaw and game.player.guarding and touch.joystick.is_pressed)
	finger(1,look_at,false)
	record("look_release_keeps_move",Input.is_action_pressed("move_right"))
	finger(2,point("guard"),false)
	finger(0,center,false,true)
	await settle()
	record("cancel_and_release_clear_inputs",not Input.is_action_pressed("move_right") and not Input.is_action_pressed("guard") and touch.look_finger==-1)
	await tap("view")
	record("touch_switches_actual_first_camera",game.player.first_person and game.player._first_camera.current)
	await tap("view")
	record("touch_returns_actual_third_camera",not game.player.first_person and game.player._third_camera.current)
	game.player.position=game.world["pickups"][0]["position"]
	game.player.velocity=Vector3.ZERO
	game.player.recoil=Vector3.ZERO
	game.cooldowns.clear()
	await settle()
	finger(2,point("interact"),true)
	await create_timer(2.35).timeout
	finger(2,point("interact"),false)
	record("hold_touch_collects_voucher",game.bag==1)
	game.player.position=game.world["deposits"][0]["position"]
	await settle()
	finger(2,point("interact"),true)
	await create_timer(2.35).timeout
	finger(2,point("interact"),false)
	record("hold_touch_deposits_for_score",game.bag==0 and game.score==1)
	finger(2,point("interact"),true)
	drag(2,Vector2(600,250),Vector2(-200,-200))
	record("drag_off_button_releases_hold",not Input.is_action_pressed("interact"))
	game.player.position=game.world["spawn"]
	game.player.rotation.y=0.0
	game.player.reaction_time=0.0
	game.player.stagger_time=0.0
	game.player.recoil=Vector3.ZERO
	await settle()
	await tap("cardboard")
	record("touch_places_real_cardboard",game.cardboard.count()==1 and game.cardboard_charges==0)
	await tap("decoy")
	record("touch_places_empty_gift",game.party.decoy_count()==1)
	await create_timer(0.8).timeout
	game.player.position=game.world["spawn"]
	game.player.velocity=Vector3.ZERO
	game.player.reaction_time=0.0
	game.elapsed=35.0
	game.public_events.next_at=35.0
	await settle()
	await tap("clap")
	await create_timer(2.3).timeout
	record("touch_clap_earns_event_reward",game.score==2)
	await tap("actions")
	record("actions_panel_has_touch_emotes",touch.buttons["phone"]["node"].visible)
	await tap("phone")
	record("touch_emote_changes_actor_pose",game.player.reaction_pose=="phone")
	await tap("actions")
	await capture("02_mobile_game_16_9")
	game.player.position=game.singing.stage_position
	game.player.velocity=Vector3.ZERO
	game.singing.progress=0.0
	game.singing.cooldown=0.0
	await settle()
	record("touch_hud_explains_rhythm_timing",touch.hint.text.contains("跟拍") or touch.hint.text.contains("下一拍"))
	var last_beat: int=-1
	for i in range(4):
		while fmod(game.elapsed,1.0)>0.10 or int(game.elapsed)==last_beat:
			await process_frame
		last_beat=int(game.elapsed)
		await tap("beat")
	record("touch_rhythm_completes_real_task",game.singing.completed==1 and game.score==4)
	game.player.position=game.world["spawn"]
	center=touch.joystick._base.get_global_rect().get_center()
	finger(0,center,true)
	drag(0,center+Vector2(0,-70),Vector2(0,-70))
	finger(2,point("interact"),true)
	game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await settle()
	record("background_pauses_offline_match",game.paused)
	record("background_clears_stick_and_hold",not Input.is_action_pressed("move_forward") and not Input.is_action_pressed("interact") and touch.owners.is_empty())
	record("background_stops_audio",not game.singing.recording)
	game._resume()
	await settle()
	record("resume_has_no_stuck_movement",game.player.move_intent==Vector2.ZERO)
	for dimensions in [Vector2i(1600,720),Vector2i(1920,720),Vector2i(1024,600)]:
		root.size=dimensions
		await settle(6)
		var inside: bool = true
		for button in touch.buttons.values():
			if button["node"].visible:
				inside=inside and Rect2(Vector2.ZERO,root.get_visible_rect().size).encloses(button["node"].get_global_rect())
		record("buttons_inside_"+str(dimensions),inside)
		await capture("screen_%dx%d"%[dimensions.x,dimensions.y])
	game.remaining=0.01
	await settle()
	record("result_hides_touch_controls",game.finished and not touch.surface.visible)
	record("result_has_recap",is_instance_valid(game.ui._recap_button))
	game._show_round_recap()
	await settle()
	await capture("03_mobile_recap")
	var passed: bool = not checks.values().has(false)
	var file:=FileAccess.open(out_dir.path_join("mobile-checks.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"count":checks.size(),"checks":checks,"input":"Window.push_input ScreenTouch/ScreenDrag, actual Main scene","android_hardware_tested":false},"\t"))
	print(JSON.stringify({"passed":passed,"count":checks.size(),"output":out_dir}))
	quit(0 if passed else 1)
