extends SceneTree
## Real Main integration, with frozen actors for repeatable perception fixtures.
const Main=preload("res://scripts/main.gd")
const Profile=preload("res://scripts/local_profile.gd")
const Catalog=preload("res://scripts/map_catalog.gd")
var game
var checks: Dictionary={}
var details: Dictionary={}
var output_dir: String="user://mfz-checks"
var screenshots: bool=false
var player
var observer
var spectator
var pair: Array[Vector3]=[]

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="):output_dir=arg.trim_prefix("--output-dir=")
		elif arg=="--screenshots":screenshots=true
	DirAccess.make_dir_recursive_absolute(output_dir)
	Profile.session_nickname="被同事盯上的玩家"
	Profile.storage_path=output_dir.path_join("isolated-profile.cfg")
	call_deferred("run")

func check(map_id: String, key: String, value: bool) -> void:
	checks[map_id+"/"+key]=value
	if not value:print("FAILED: ",map_id,"/",key)

func settle(frames: int=3) -> void:
	for i in range(frames):await physics_frame

func still(actor, pose: String="idle") -> void:
	actor.move_intent=Vector2.ZERO
	actor.velocity=Vector3.ZERO
	actor.recoil=Vector3.ZERO
	actor.guarding=false
	actor.stagger_time=0.0
	actor.reaction_time=0.0
	actor.set_pose(pose)

func face(actor, at: Vector3) -> void:
	var offset: Vector3=at-actor.position
	actor.rotation.y=atan2(-offset.x,-offset.z)

func advance(seconds: float) -> void:
	var left: float=seconds
	while left>0.0001:
		var delta: float=minf(0.1,left)
		game.elapsed+=delta
		game.exposure.tick(delta)
		left-=delta

func find_pair() -> Array[Vector3]:
	var points: Array[Vector3]=[game.world["spawn"]]
	points.append_array(game.nav_points)
	for at in points:
		for direction: Vector3 in [Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT]:
			var to: Vector3=at+direction*2.8
			if game._walk_clear(at,to) and game._line_clear(at+Vector3.UP,to+Vector3.UP) and not game._find_path(at,to).is_empty():
				return [at,to]
	return []

func reset_fixture() -> void:
	game.practice_mode=false
	game.elapsed=20.0
	game.player.exposure_grace=0.0
	game.player.set_exposure_state(0.0,0.0)
	game.exposure._clock=0.0
	game.exposure._last_yaw.clear()
	game.mischief.pending.clear()
	game.mischief.cooldowns.clear()
	game.mischief.protections.clear()
	for state in game.bots:
		game.exposure.release_chaser(state)
		state["actor"].set_physics_process(false)
		state["actor"].position=Vector3(150,0,150)
		state["actor"].out_of_round=true
		state["actor"].health=100
		state["phase"]="work"
		state["kind"]="leisure"
		state["wait"]=10000.0
		state["kick_next"]=10000.0
		state["gag_next"]=10000.0
		still(state["actor"])
	observer.out_of_round=false
	spectator.out_of_round=false
	observer.position=pair[0]
	player.position=pair[1]
	spectator.position=pair[0]+Vector3.RIGHT*1.0
	still(player)
	player.health=100
	face(observer,player.position)
	face(player,observer.position)

func overlay_count(actor) -> int:
	var count: int=0
	for mesh in actor._visual.find_children("*","MeshInstance3D",true,false):
		if mesh.material_overlay!=null:count+=1
	return count

func capture(name_value: String) -> void:
	if not screenshots or DisplayServer.get_name()=="headless":return
	game._update_ui()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output_dir.path_join(name_value+".png"))

func run() -> void:
	root.size=Vector2i(1280,720)
	for map_id: String in Catalog.IDS:
		Main.preferred_map=map_id
		Main.preferred_mode="party"
		Main.preferred_first_person=false
		game=load("res://scenes/main.tscn").instantiate()
		root.add_child(game)
		current_scene=game
		await settle(16)
		game.smoke_mode=true
		game._start_round()
		game.set_physics_process(false)
		game._set_actors_active(false)
		game.player.set_physics_process(false)
		game.paused=false
		player=game.player
		observer=game.bots[0]["actor"]
		spectator=game.bots[1]["actor"]
		pair=find_pair()
		check(map_id,"clear_observation_and_chase_fixture",pair.size()==2)
		if pair.is_empty():
			game.queue_free();await process_frame;continue
		reset_fixture()
		await settle()
		check(map_id,"starts_without_identity_indicator",player.exposed_time==0.0 and overlay_count(player)==0 and not is_instance_valid(player._exposure_tag))
		check(map_id,"pre_end_recap_keeps_roster_private",game.recap.reveal()=={"available":false})
		game.elapsed=0.0
		advance(5.0)
		check(map_id,"opening_grace_prevents_accidental_spawn_exposure",player.suspicion==0.0 and player.exposed_time==0.0)
		reset_fixture()
		observer.out_of_round=true
		spectator.position=pair[0]
		face(spectator,player.position)
		advance(5.5)
		check(map_id,"ordinary_ai_cannot_identify_by_proximity",player.suspicion==0.0 and player.exposed_time==0.0)
		reset_fixture()
		observer.health=0
		player.suspicion=40.0
		game.exposure.on_damage(player,observer,20)
		check(map_id,"zero_health_observer_cannot_witness_last_blow",not game.exposure.can_see(observer,player) and player.suspicion==40.0)
		game.exposure.expose(player)
		check(map_id,"zero_health_ai_cannot_join_pursuit",not game.bots[0].has("exposure_target"))
		reset_fixture()
		check(map_id,"observer_front_has_line_of_sight",game.exposure.can_see(observer,player))
		observer.rotation.y+=PI
		player.suspicion=60.0
		advance(5.5)
		check(map_id,"observer_cannot_see_behind_itself",player.exposed_time==0.0 and player.suspicion==0.0)
		reset_fixture()
		player.suspicion=65.0
		still(player,"phone")
		advance(1.0)
		check(map_id,"normal_stationary_action_lowers_suspicion",player.suspicion<45.0 and player.exposed_time==0.0)
		reset_fixture()
		var wall:=StaticBody3D.new()
		wall.collision_layer=1
		wall.collision_mask=0
		wall.position=(pair[0]+pair[1])*0.5+Vector3.UP*1.5
		face(wall,player.position+Vector3.UP*1.5)
		var shape:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=Vector3(2.0,3.0,0.35)
		shape.shape=box
		wall.add_child(shape)
		game.add_child(wall)
		await settle()
		check(map_id,"static_wall_occludes_inspector",not game.exposure.can_see(observer,player))
		advance(5.5)
		check(map_id,"wall_blocks_suspicion_and_exposure",player.exposed_time==0.0 and player.suspicion==0.0)
		wall.queue_free()
		await settle()
		reset_fixture()
		var forward: Vector3=-player.global_basis.z
		spectator.position=player.position+forward*0.9
		face(spectator,observer.position)
		var victim_health: int=spectator.health
		var accepted: bool=game.mischief.request_kick(player)
		game.mischief.tick(0.51)
		check(map_id,"witnessed_real_kick_increases_suspicion",accepted and spectator.health<victim_health and player.suspicion>=65.0)
		reset_fixture()
		advance(4.8)
		game._update_ui()
		check(map_id,"visible_observation_reaches_exposure",player.exposed_time>0.0 and player.suspicion==100.0)
		check(map_id,"exposed_body_gets_red_overlay",overlay_count(player)>0 and player._exposure_overlay.albedo_color.r>0.9 and player._exposure_overlay.albedo_color.g<0.1)
		check(map_id,"other_ai_keeps_original_materials",overlay_count(observer)==0 and overlay_count(spectator)==0)
		check(map_id,"world_indicator_uses_depth_test",is_instance_valid(player._exposure_tag) and player._exposure_tag.visible and not player._exposure_tag.no_depth_test and player._exposure_ring.visible)
		check(map_id,"local_hud_reports_exposure",game.ui._event_label.text.contains("露馅"))
		check(map_id,"nearby_ai_assigned_bounded_chase",game.exposure.chaser_count(player)>0 and game.exposure.chaser_count(player)<=2)
		check(map_id,"ai_cannot_be_exposed_as_a_human",not game.exposure.expose(observer) and observer.exposed_time==0.0)
		if map_id=="shop_small":await capture("01_red_exposure")
		player.toggle_view()
		game._update_ui()
		check(map_id,"first_person_keeps_warning_without_self_tag",player.first_person and game.ui._event_label.text.contains("露馅") and not player._exposure_tag.visible)
		if map_id=="shop_small":await capture("02_first_person_warning")
		player.toggle_view()
		advance(12.4)
		check(map_id,"exposure_expires_and_stops_chase",player.exposed_time==0.0 and game.exposure.chaser_count(player)==0)
		check(map_id,"exposure_expiry_restores_body_and_tag",overlay_count(player)==0 and not player._exposure_tag.visible and not player._exposure_ring.visible)
		check(map_id,"post_exposure_grace_prevents_immediate_reveal",player.exposure_grace>0.0 and not game.exposure.expose(player))
		reset_fixture()
		game.practice_mode=true
		advance(8.0)
		check(map_id,"practice_disables_identification_and_chase",player.suspicion==0.0 and player.exposed_time==0.0 and game.exposure.chaser_count()==0 and not game.exposure.expose(player))
		reset_fixture()
		if map_id=="banquet":
			# A real moving NPC must traverse Main->_update_bots->tick_bot,
			# CharacterBody3D physics, windup and ordinary damage handling.
			for state in game.bots:state["actor"].set_physics_process(false)
			spectator.out_of_round=true
			observer.set_physics_process(true)
			player.set_physics_process(true)
			player.active=true
			game.exposure.expose(player)
			var start: Vector3=observer.position
			game.set_physics_process(true)
			var deadline: float=Time.get_ticks_msec()/1000.0+5.0
			while player.health==100 and Time.get_ticks_msec()/1000.0<deadline:
				await physics_frame
			game.set_physics_process(false)
			player.set_physics_process(false)
			observer.set_physics_process(false)
			check(map_id,"real_ai_moves_toward_exposed_player",observer.position.distance_to(start)>0.25)
			check(map_id,"real_ai_chase_causes_valid_damage",player.health<100 and player.health>0 and game.mischief.kicked>0)
			details[map_id]={"chaser_distance":observer.position.distance_to(start),"health_after_chase":player.health}
			await capture("03_actual_ai_attack")
		reset_fixture()
		game.exposure.expose(player)
		game.score=10
		game.bag=2
		game.decoy_charges=1
		game.cardboard_charges=1
		game.mischief.knock_out(player)
		check(map_id,"elimination_clears_exposure_and_pursuit",player.out_of_round and player.exposed_time==0.0 and overlay_count(player)==0 and game.exposure.chaser_count(player)==0)
		check(map_id,"exposure_does_not_change_penalty_or_loot",game.score==7 and game.mischief.loot.items.size()==4)
		check(map_id,"ended_recap_records_identification",game.recap_payload.get("available",false) and game.recap_payload["moments"].any(func(moment):return str(moment.get("text","")).contains("识破")))
		game.queue_free()
		await process_frame
	var passed: bool=not checks.values().has(false)
	var file:=FileAccess.open(output_dir.path_join("exposure-checks.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"version":"0.7.2","passed":passed,"count":checks.size(),"checks":checks,"details":details,"scope":"Real Main on six maps; deterministic perception fixtures plus actual AI/physics/damage on banquet","physical_android_tested":false},"\t"))
	print(JSON.stringify({"passed":passed,"count":checks.size(),"output":output_dir}))
	quit(0 if passed else 1)
