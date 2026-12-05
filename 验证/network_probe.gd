extends Node
## Explicit multiprocess test driver. Not loaded in ordinary play.
var room
var output_dir: String
var role: String="host"
var expected: int=3
var command_seq: int=-1
var write_clock: float=0.0
var auto_start: bool=true
var auto_beat: bool=false
var last_beat: int=-1
var sample_count: int=0
var process_sum: float=0.0
var process_max: float=0.0
var physics_sum: float=0.0
var physics_max: float=0.0
var began: float=0.0
var first_bot_position: Vector3=Vector3.ZERO
var first_bot_positions: Array[Vector3]=[]
var bot_moved: bool=false
var invalid_until: float=0.0
var initial_spawn_clear: bool=true

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--net-role="):
			role=arg.trim_prefix("--net-role=")
		elif arg.begins_with("--net-expected="):
			expected=int(arg.trim_prefix("--net-expected="))
		elif arg=="--net-manual-start":
			auto_start=false
	DirAccess.make_dir_recursive_absolute(output_dir)

func _process(delta: float) -> void:
	if room.phase=="room":
		if room.is_host() and auto_start and room.members.size()>=expected:
			var all_ready: bool=true
			for member in room.members.values():
				all_ready=all_ready and member["ready"]
			if all_ready:
				room.start_match()
		elif not room.is_host() and room.members.has(room.local_id()) and not room.members[room.local_id()]["ready"]:
			room.toggle_ready()
	var game=room.match_game
	if room.phase=="playing" and is_instance_valid(game):
		if began==0.0:
			began=Time.get_ticks_msec()/1000.0
			first_bot_position=game.bots[0]["actor"].position
			for state in game.bots:
				first_bot_positions.append(state["actor"].position)
			if room.is_host():
				for state in game.humans.values():
					var point: Vector3=state["actor"].position
					point.y=0.0
					var query:=PhysicsShapeQueryParameters3D.new()
					query.shape=game.nav_capsule
					query.collision_mask=1
					query.transform=Transform3D(Basis.IDENTITY,point+Vector3.UP*0.955)
					initial_spawn_clear=initial_spawn_clear and game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty() and game._walk_clear(point,point+Vector3.FORWARD*1.2) and game._walk_clear(point,point+Vector3.BACK*2.0)
		for i in range(mini(first_bot_positions.size(),game.bots.size())):
			bot_moved=bot_moved or game.bots[i]["actor"].position.distance_to(first_bot_positions[i])>0.3
		var cost: float=Performance.get_monitor(Performance.TIME_PROCESS)*1000.0
		process_sum+=cost
		process_max=maxf(process_max,cost)
		var physics_cost: float=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0
		physics_sum+=physics_cost
		physics_max=maxf(physics_max,physics_cost)
		sample_count+=1
		if auto_beat and fmod(game.elapsed,1.0)<0.15 and int(game.elapsed)!=last_beat:
			last_beat=int(game.elapsed)
			press(KEY_H)
		if not room.is_host() and Time.get_ticks_msec()/1000.0<invalid_until:
			room.send_input(game.input_sequence+1000,Vector2(500,0),NAN,false,false)
	write_clock+=delta
	if write_clock>=0.1:
		write_clock=0.0
		_read_command()
		_write_state()

func _read_command() -> void:
	var path: String=output_dir.path_join(role+"_command.json")
	if not FileAccess.file_exists(path):
		return
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:
		return
	var raw: String=file.get_as_text()
	file.close()
	var data=JSON.parse_string(raw)
	if not data is Dictionary or int(data.get("seq",-1))<=command_seq:
		return
	command_seq=data["seq"]
	var game=room.match_game
	match str(data.get("cmd","")):
		"input":
			if is_instance_valid(game):
				game.automation_input={"move":Vector2(float(data.get("x",0.0)),float(data.get("z",0.0))),"yaw":float(data.get("yaw",0.0)),"guard":bool(data.get("guard",false)),"interact":bool(data.get("interact",false))}
		"key": press(int(data["key"]))
		"touch_button":
			if is_instance_valid(game) and is_instance_valid(game.touch_controls):
				var button=game.touch_controls.buttons[str(data["id"])]["node"]
				mobile_finger(12,button.get_global_rect().get_center(),true)
				mobile_finger(12,button.get_global_rect().get_center(),false)
		"touch_move":
			if is_instance_valid(game) and is_instance_valid(game.touch_controls):
				var center: Vector2=game.touch_controls.joystick._base.get_global_rect().get_center()
				mobile_finger(10,center,true)
				var drag:=InputEventScreenDrag.new()
				drag.index=10
				drag.position=center+Vector2(float(data.get("x",0)),float(data.get("z",0)))*70.0
				drag.relative=drag.position-center
				get_tree().root.push_input(drag,true)
		"touch_stop": mobile_finger(10,Vector2.ZERO,false)
		"action":
			if is_instance_valid(game):
				game.request_action(data["action"])
		"invalid":
			if is_instance_valid(game) and not room.is_host():
				invalid_until=Time.get_ticks_msec()/1000.0+0.6
		"duplicate":
			if is_instance_valid(game) and not room.is_host():
				game.action_sequence+=1
				room.send_action(game.action_sequence,"shrug")
				room.send_action(game.action_sequence,"shrug")
		"stale":
			if is_instance_valid(game):
				game.set_physics_process(not bool(data.get("stop",true)))
		"beat": auto_beat=bool(data["enabled"])
		"setup":
			if room.is_host() and is_instance_valid(game):
				_setup(game,data)
		"start": room.start_match()
		"close": room.close_connection("测试主动离开。")
		"quit": get_tree().quit()
		"capture":
			if is_instance_valid(game):
				game.capture_dir=output_dir
				game._capture(role+"_"+str(data.get("name","view")))

func press(key: int) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.physical_keycode=key
	event.pressed=true
	get_tree().root.push_input(event)
	var release:=InputEventKey.new()
	release.keycode=key
	release.physical_keycode=key
	get_tree().root.push_input(release)

func mobile_finger(index: int, at: Vector2, down: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=index
	event.position=at
	event.pressed=down
	get_tree().root.push_input(event,true)

func _setup(game, data: Dictionary) -> void:
	var ids: Array=game.humans.keys()
	ids.sort()
	var alpha: int=int(data.get("attacker",ids[1] if ids.size()>1 else 1))
	var beta: int=int(data.get("target",ids[2] if ids.size()>2 else alpha))
	# Freeze NPC locomotion only for deterministic contact/interaction fixtures.
	for state in game.bots:
		state["actor"].set_physics_process(false)
		state["actor"].position=Vector3(18,0,-12)
		state["actor"].stop_path()
		state["actor"].velocity=Vector3.ZERO
		state["actor"].recoil=Vector3.ZERO
		state["actor"].stagger_time=0.0
		state["actor"].reaction_time=0.0
		state["kick_next"]=INF
		state["gag_next"]=INF
		state["phase"]="work"
		state["wait"]=10000.0
	game.mischief.pending.clear()
	game.mischief.protections.clear()
	game.mischief.cooldowns.clear()
	for id in ids:
		var actor=game.humans[id]["actor"]
		actor.velocity=Vector3.ZERO
		actor.recoil=Vector3.ZERO
		actor.stagger_time=0.0
		actor.reaction_time=0.0
		game.humans[id]["actions"].clear()
	var target: int=int(data.get("id",alpha))
	if not game.humans.has(target):
		target=alpha
	var state: Dictionary=game.humans[target]
	var actor=state["actor"]
	match str(data["kind"]):
		"pickup":
			actor.position=game.world["pickups"][0]["position"]
			state["bag"]=0
			state["cooldowns"]={}
		"deposit": actor.position=game.world["deposits"][0]["position"]
		"combat":
			game.humans[alpha]["actor"].position=Vector3(0,0,8)
			game.humans[beta]["actor"].position=Vector3(0,0,7)
			game.humans[beta]["actor"].health=int(data.get("health",100))
			game.humans[beta]["score"]=10
			game.humans[beta]["bag"]=2
			game.humans[beta]["decoy_charges"]=2
		"decoy": actor.position=Vector3(0,0,8)
		"cardboard":
			actor.position=Vector3(0,0,8)
			actor.rotation.y=0.0
			state["cardboard_charges"]=1
			state["cardboard_cooldown"]=0.0
		"applause":
			actor.position=Vector3(0,0,8)
			state["score"]=0
			state["clap_time"]=0.0
			game.elapsed=34.95
			game.public_events.next_at=35.0
		"song":
			actor.position=game.singing.stage_position
			state["song_progress"]=0.0
			state["song_cooldown"]=0.0
			actor.health=70
		"loot":
			if not game.mischief.loot.items.is_empty():
				game.humans[1]["actor"].position=game.mischief.loot.items[0]["position"]+Vector3(0,0,0.8)
		"movement": actor.position=game.world["spawn"]-Vector3(0,0,1)
		"exposure_observe":
			game.practice_mode=false
			game.elapsed=maxf(20.0,game.elapsed)
			actor.position=Vector3(0,0,8)
			actor.health=100
			actor.set_exposure_state(0.0,0.0)
			actor.exposure_grace=0.0
			state["clap_time"]=0.0
			state["fake_time"]=0.0
			state["throw_time"]=0.0
			state["interaction_progress"]=0.0
			actor.reaction_time=0.0
			actor.set_pose("idle")
			game.humans[beta]["actor"].position=Vector3(3,0,11)
			game.humans[beta]["yaw"]=0.0
			for i in range(2):
				var pursuer=game.bots[i]["actor"]
				pursuer.position=Vector3(0,0,5.5) if i==0 else Vector3(-2,0,7.8)
				pursuer.rotation.y=PI
				pursuer.set_physics_process(true)
				game.bots[i]["kind"]="leisure"
		"exposure_escape":
			# Move the pursuers away without changing exposure or its natural timer.
			actor.position=Vector3(0,0,8)
		"exposure_cleanup":
			game.practice_mode=true
			for id in ids:
				game.humans[id]["actor"].set_exposure_state(0.0,0.0)
				game.humans[id]["actor"].exposure_grace=0.0
			actor.health=100
		"finish": game.remaining=0.3
	game._load_context(game.local_peer)

func _write_state() -> void:
	var data: Dictionary={"phase":room.phase,"id":room.local_id(),"status":room.status,"members":room.members.size(),"command_seq":command_seq,"sent":room.snapshots_sent,"received":room.snapshots_received,"input_packets":room.packets_received,"rejected":room.rejected_inputs,"snapshot_bytes":room.snapshot_bytes,"snapshot_raw_bytes":room.snapshot_raw_bytes,"snapshot_max_bytes":room.snapshot_max_bytes,"large_snapshots":room.large_snapshots,"bot_moved":bot_moved,"initial_spawn_clear":initial_spawn_clear,"process_ms_avg":process_sum/maxi(1,sample_count),"process_ms_max":process_max,"physics_ms_avg":physics_sum/maxi(1,sample_count),"physics_ms_max":physics_max}
	var game=room.match_game
	if is_instance_valid(game) and not game._initializing:
		var people: Dictionary={}
		for id in game.humans:
			var state: Dictionary=game.humans[id]
			var actor=state["actor"]
			people[str(id)]={"p":[actor.position.x,actor.position.y,actor.position.z],"yaw":actor.rotation.y,"health":actor.health,"out":actor.out_of_round,"guard":actor.guarding,"bag":state["bag"],"score":state["score"],"tools":state["decoy_charges"],"cards":state["cardboard_charges"],"card_cooldown":state["cardboard_cooldown"],"loss":state["loss"],"songs":state["songs"],"pose":actor._pose,"skin":actor.skin_id,"remote_controlled":actor.remote_controlled,"exposed":actor.exposed_time,"suspicion":actor.suspicion,"grace":actor.exposure_grace,"red":actor._exposure_active and _has_red_overlay(actor),"tag_visible":is_instance_valid(actor._exposure_tag) and actor._exposure_tag.visible}
		data.merge({"cardboards":game.cardboard.count(),"event_active":game.public_events.active,"recap_available":not game.recap_payload.is_empty(),"recap_button":is_instance_valid(game.ui._recap_button)})
		var red_bots: int=0
		var interactions: Dictionary={}
		for id in game.humans:
			var hs: Dictionary=game.humans[id]
			interactions[str(id)]={"progress":hs["interaction_progress"],"nearby":hs["nearby"].get("kind",""),"input":hs["interact"],"move":str(hs["move"]),"cooldowns":hs["cooldowns"]}
		data["interactions"]=interactions
		for bot_state in game.bots:
			if bot_state["actor"]._exposure_active or _has_red_overlay(bot_state["actor"]):
				red_bots+=1
		data.merge({"chasers":game.exposure.chaser_count(),"red_bots":red_bots,"hud_exposure":game.ui._event_label.text})
		var drops: Array=[]
		for item in game.mischief.loot.items:
			drops.append({"category":item["category"],"amount":item["amount"]})
		data.merge({"people":people,"map":game.preferred_map,"time":game.remaining,"elapsed":game.elapsed,"finished":game.finished,"paused":game.paused,"first_person":game.player.first_person,"camera_first":game.player._first_camera.current,"camera_third":game.player._third_camera.current,"body_visible":game.player._visual._model_root.visible,"hands_visible":game.player._fp_root.visible,"npc_count":game.bots.size(),"npc_skin":game.bots[0]["actor"].skin_id,"bot_p":[game.bots[0]["actor"].position.x,game.bots[0]["actor"].position.y,game.bots[0]["actor"].position.z],"gifts":game.party.prizes.size(),"decoys":game.party.decoy_count(),"drops":drops,"snapshots_applied":game.snapshots_applied,"result_shown":game.local_result_shown,"hud_score":game.ui._score_label.text,"hud_view":game.ui._view_label.text,"hud_rank":game.ui._rank_label.text,"hud_song":game.ui._song_label.text,"hud_song_help":game.ui._singing_help.text,"hud_controls":game.ui._help_controls.text,"hud_keys":game.ui._keys_label.text})
	var file:=FileAccess.open(output_dir.path_join(role+"_state.json"),FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify(data))

func _has_red_overlay(actor) -> bool:
	for node in actor._visual.find_children("*","MeshInstance3D",true,false):
		if node.material_overlay!=null:
			return true
	return false
