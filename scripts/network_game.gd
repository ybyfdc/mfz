extends "res://scripts/main.gd"
## Host simulates every collision, NPC, timer, reward and hit. Clients send intent only.
const NetworkMischief=preload("res://scripts/network_mischief.gd")
const HUMAN_FIELDS: Array[String]=["score","bag","delivered","interaction_progress","interaction_id","nearby","cooldowns","clap_time","fake_time","throw_time","decoy_charges","decoy_cooldown","cardboard_charges","cardboard_cooldown","prizes_won","colleagues_fooled"]
var room
var humans: Dictionary={}
var local_peer: int=1
var server: bool=false
var input_sequence: int=0
var action_sequence: int=0
var snapshot_sequence: int=0
var last_snapshot: int=-1
var input_clock: float=0.0
var snapshot_clock: float=0.0
var received_targets: Dictionary={}
var local_result_shown: bool=false
var snapshots_applied: int=0
var automation_input: Dictionary={}
var _initializing: bool=true

func _ready() -> void:
	local_peer=room.local_id()
	server=room.is_host()
	super._ready()
	# Keep single-player rules intact; only the network match uses individual defeat.
	mischief.loot.free()
	mischief.free()
	mischief=NetworkMischief.new()
	add_child(mischief)
	mischief.setup(self)
	mischief.damage_dealt.connect(_recap_damage)
	mischief.actor_defeated.connect(_recap_defeated)
	mischief.damage_dealt.connect(exposure.on_damage)
	mischief.actor_defeated.connect(exposure.on_defeated)
	var ids: Array=room.members.keys()
	ids.sort()
	for id in ids:
		var actor=player if id==local_peer else Actor.new()
		if id!=local_peer:
			actor.remote_controlled=server
			actor.name="Human_%d"%id
			add_child(actor)
		var state: Dictionary=_new_human(actor)
		humans[id]=state
		actor.position=world["spawn"]
		actor.visible=false
		actor.set_physics_process(false)
		actor.active=false
		actor.set_skin(room.config["skin"])
	var crowd: Array[Node3D]=[]
	for state in humans.values():
		crowd.append(state["actor"])
	for state in bots:
		crowd.append(state["actor"])
		state["actor"].set_physics_process(false)
	for actor in crowd:
		actor.crowd=crowd
	_initializing=false
	ui.notice_router=_route_notice
	ui._singing_help.text="按 H 跟拍完成任务\n联机实时语音尚未接入"
	ui._keys_label.text="WASD 移动   V 视角   Esc 菜单"
	ui._help_controls.text="WASD 移动 · 鼠标看向 · V 视角\nE 按住 领券 / 兑奖 / 拾取\nQ 空福袋 · C 纸板替身 · G 假交互 · B 鼓掌\nF 踢一脚 · R 按住护住\n1 看手机 · 2 整领带 · 3 摊手\n4 怪舞 · 5 喷嚏\nH 每秒跟拍（无需麦克风）\n实时语音尚未接入\nEsc 菜单 · F5 离开比赛"
	for label in singing._marker.find_children("*","Label3D"):
		label.text="摸鱼台\n点跟拍"
	_load_context(local_peer)
	ui.hide_overlay()
	ui._hud.hide()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	call_deferred("_await_navigation")

func _await_navigation() -> void:
	# Navigation is built by Main after physics objects enter the world.
	while nav_edges.size()<nav_points.size():
		await get_tree().physics_frame
	# Static collision bodies are registered now; earlier overlap queries can
	# otherwise report a table as empty on the first scene frame.
	var placed: Array[Vector3]=[]
	var ids: Array=humans.keys()
	ids.sort()
	for id in ids:
		var point: Vector3=_spawn_position(placed)
		humans[id]["actor"].position=point
		placed.append(point)
	room.notify_loaded()

func _new_human(actor) -> Dictionary:
	return {"actor":actor,"score":0,"bag":0,"delivered":0,"interaction_progress":0.0,"interaction_id":"","nearby":{},"cooldowns":{},"clap_time":0.0,"fake_time":0.0,"throw_time":0.0,"decoy_charges":2,"decoy_cooldown":0.0,"cardboard_charges":1,"cardboard_cooldown":0.0,"prizes_won":0,"colleagues_fooled":0,"loss":0,"song_progress":0.0,"song_cooldown":0.0,"songs":0,"last_beat":-1,"move":Vector2.ZERO,"yaw":0.0,"guard":false,"interact":false,"last_input":-100.0,"sequence":-1,"action_sequence":-1,"actions":[],"action_bucket":0.0,"action_tokens":12.0}

func _spawn_position(placed: Array[Vector3]) -> Vector3:
	var candidates: Array[Vector3]=[world["spawn"]]
	# Prefer a wide row so teammates do not fill one another's opening view.
	for offset: float in [2.2,-2.2,4.4,-4.4,6.6,-6.6,8.8,-8.8]:
		candidates.append(world["spawn"]+Vector3(offset,0,0))
	for radius: float in [2.2,4.4,6.6,8.8]:
		for step in range(12):
			candidates.append(world["spawn"]+Vector3(cos(step*TAU/12.0),0,sin(step*TAU/12.0))*radius)
	var nearby_points: Array[Vector3]=nav_points.duplicate()
	nearby_points.sort_custom(func(a: Vector3,b: Vector3) -> bool: return a.distance_squared_to(world["spawn"])<b.distance_squared_to(world["spawn"]))
	candidates.append_array(nearby_points)
	for point in candidates:
		var taken: bool=false
		for previous in placed:
			if _flat_distance(point,previous)<2.0:
				taken=true
		for state in bots:
			if _flat_distance(point,state["actor"].position)<0.8:
				taken=true
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=nav_capsule
		query.collision_mask=1
		query.transform=Transform3D(Basis.IDENTITY,point+Vector3.UP*0.955)
		if not taken and get_world_3d().direct_space_state.intersect_shape(query,1).is_empty() and _walk_clear(point,point+Vector3.FORWARD*1.2) and _walk_clear(point,point+Vector3.BACK*2.0):
			return point
	return world["spawn"]

func begin_network_round() -> void:
	_initialize_recap()
	started=true
	finished=false
	paused=false
	get_node("BanquetHall").show()
	party.show()
	singing.show()
	mischief.loot.show()
	for state in humans.values():
		var actor=state["actor"]
		actor.show()
		actor.active=true
		actor.set_physics_process(server or actor==player)
	for state in bots:
		state["actor"].show()
		state["actor"].active=server
		state["actor"].set_physics_process(server)
	if player.first_person!=preferred_first_person:
		player.toggle_view()
	player._apply_view()
	ui.hide_overlay()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if MobileControls.enabled() else Input.MOUSE_MODE_CAPTURED
	ui.show_notice("联机开始！V 切视角 · F 踢 / R 护住 · H 跟拍。Esc 菜单不会暂停比赛。",6.0)

func _running() -> bool:
	return started and not finished

func _local_controls() -> bool:
	return _running() and not paused and is_instance_valid(player) and not player.out_of_round

func _physics_process(delta: float) -> void:
	if _initializing or not started:
		return
	if not server:
		_update_client(delta)
		_update_ui()
		return
	if not finished:
		remaining=maxf(0.0,remaining-delta)
		elapsed+=delta
		cardboard.tick(delta)
		_sample_local_input()
		for id in humans:
			_tick_human(id,delta)
		_load_context(local_peer)
		mischief.tick(delta)
		_update_broadcast(delta)
		_update_party(delta)
		exposure.tick(delta)
		_update_bots(delta)
		if fun_enabled:
			_observe_public_bots(delta)
		_load_context(local_peer)
		if remaining<=0.0:
			_finish_round()
	snapshot_clock+=delta
	if snapshot_clock>=0.1:
		snapshot_clock=fmod(snapshot_clock,0.1)
		room.send_snapshot(make_snapshot())
	_update_ui()
	_show_local_result_if_needed()

func _sample_local_input() -> void:
	input_sequence+=1
	var packet: Dictionary=_local_input()
	accept_input(local_peer,input_sequence,packet["move"],packet["yaw"],packet["guard"],packet["interact"])

func _local_input() -> Dictionary:
	if not automation_input.is_empty():
		return automation_input
	var enabled: bool=_local_controls()
	return {"move":Input.get_vector("move_left","move_right","move_forward","move_back") if enabled else Vector2.ZERO,"yaw":player.rotation.y,"guard":enabled and Input.is_action_pressed("guard"),"interact":enabled and Input.is_action_pressed("interact")}

func accept_input(id: int, sequence: int, move: Vector2, yaw: float, guard: bool, interact: bool) -> void:
	if not server or not humans.has(id) or not _running():
		return
	var state: Dictionary=humans[id]
	if sequence<=int(state["sequence"]) or not move.is_finite() or move.length()>1.01 or not is_finite(yaw):
		room.rejected_inputs+=1
		return
	state["sequence"]=sequence
	state["move"]=move.limit_length(1.0)
	state["yaw"]=wrapf(yaw,-PI,PI)
	state["guard"]=guard
	state["interact"]=interact
	state["last_input"]=Time.get_ticks_msec()/1000.0

func accept_action(id: int, sequence: int, action: String) -> void:
	if not server or not humans.has(id) or not _running():
		return
	var state: Dictionary=humans[id]
	var now: float=Time.get_ticks_msec()/1000.0
	state["action_tokens"]=minf(12.0,float(state["action_tokens"])+(now-float(state["action_bucket"]))*8.0)
	state["action_bucket"]=now
	if sequence<=int(state["action_sequence"]) or not action in ["kick","decoy","cardboard","beat","clap","fake","phone","tie","shrug","dance","sneeze"] or float(state["action_tokens"])<1.0:
		room.rejected_inputs+=1
		return
	state["action_sequence"]=sequence
	state["action_tokens"]-=1.0
	if not state["actor"].out_of_round:
		state["actions"].append(action)

func request_action(action: String) -> void:
	if not _local_controls():
		return
	action_sequence+=1
	if server:
		accept_action(local_peer,action_sequence,action)
	else:
		room.send_action(action_sequence,action)

func _load_context(id: int) -> void:
	if not humans.has(id):
		return
	var state: Dictionary=humans[id]
	player=state["actor"]
	for field in HUMAN_FIELDS:
		set(field,state[field])

func _store_context(id: int) -> void:
	for field in HUMAN_FIELDS:
		humans[id][field]=get(field)

func _route_notice(message: String, duration: float) -> bool:
	if server:
		var recipient: int=human_id(player)
		if recipient>0 and recipient!=local_peer:
			room.send_notice(recipient,message,duration)
			return true
	return false

func _initialize_recap() -> void:
	for id in humans:
		recap.register_actor("h_%d" % id, true, str(room.members[id]["nickname"]))
	for index in range(bots.size()):
		recap.register_actor("ai_%02d" % index, false)

func _recap_actor_id(actor) -> String:
	var id: int=human_id(actor)
	if id>0:
		return "h_%d" % id
	for index in range(bots.size()):
		if bots[index]["actor"]==actor:
			return "ai_%02d" % index
	return ""

func _recap_owner_id(owner: int) -> String:
	if owner<=-101:
		return "h_%d" % (-owner-100)
	return super._recap_owner_id(owner)

func _spawn_public_prize() -> Dictionary:
	var prize: Dictionary=super._spawn_public_prize()
	for id in humans:
		room.send_notice(id,"广播：%s 有限时年终福袋！留出 2 格，按住 E 拆开。"%prize["location"],5.0)
	return prize

func _throw_decoy(actor: Actor, owner: int) -> bool:
	return super._throw_decoy(actor,-100-human_id(actor) if owner==-1 else owner)

func _resolve_prize(id: String, participant: int) -> bool:
	var prize: Dictionary=party.find_prize(id)
	var owner: int=int(prize.get("owner",0))
	var resolved: bool=super._resolve_prize(id,participant)
	var person: int=-owner-100
	if resolved and participant>=0 and owner<=-101 and humans.has(person):
		humans[person]["colleagues_fooled"]+=1
		if person==local_peer:
			colleagues_fooled=humans[person]["colleagues_fooled"]
		else:
			room.send_notice(person,"你的空福袋骗到一位同事，趁现在换路线！",3.0)
	return resolved

func _tick_human(id: int, delta: float) -> void:
	var state: Dictionary=humans[id]
	var actor=state["actor"]
	if actor.out_of_round:
		actor.active=false
		state["actions"].clear()
		return
	_load_context(id)
	var fresh: bool=Time.get_ticks_msec()/1000.0-float(state["last_input"])<0.35
	actor.move_intent=state["move"] if fresh else Vector2.ZERO
	actor.guarding=state["guard"] and fresh
	actor.rotation.y=float(state["yaw"])
	for field in ["clap_time","fake_time","throw_time","decoy_cooldown","cardboard_cooldown"]:
		set(field,maxf(0.0,float(get(field))-delta))
	for key in cooldowns:
		cooldowns[key]=maxf(0.0,float(cooldowns[key])-delta)
	state["song_cooldown"]=maxf(0.0,float(state["song_cooldown"])-delta)
	for action in state["actions"]:
		match action:
			"kick": mischief.request_kick(actor)
			"decoy":
				if not actor.guarding and actor.stagger_time<=0.0:
					_try_player_decoy()
			"cardboard": _try_player_cardboard()
			"beat": _beat_for(state)
			"clap": clap_time=3.0
			"fake": fake_time=2.0
			_:
				if actor.stagger_time<=0.0:
					actor.react(action,1.6)
	state["actions"].clear()
	nearby=_nearest_station(actor.position)
	_tick_interaction(delta,fresh and state["interact"])
	if actor.move_intent.length()>0.1:
		clap_time=0.0
		fake_time=0.0
	actor.set_pose("interact" if interaction_progress>0.0 or fake_time>0.0 or throw_time>0.0 else ("clap" if clap_time>0.0 else ("carry" if bag>0 else "idle")))
	if fun_enabled:
		_observe_public_player(delta)
	_store_context(id)

func _beat_for(state: Dictionary) -> void:
	if not singing.near_stage() or state["song_cooldown"]>0.0 or player.stagger_time>0.0 or player.guarding or player.move_intent.length()>0.1:
		return
	var beat: int=int(floor(elapsed))
	var phase_value: float=fmod(elapsed,1.0)
	if beat==state["last_beat"] or phase_value>0.22 and phase_value<0.78:
		return
	state["last_beat"]=beat
	state["song_progress"]+=1.0
	player.react("sing",0.45,0.15)
	if state["song_progress"]>=Singing.TARGET_SECONDS:
		score+=Singing.REWARD
		player.health=mini(100,player.health+10)
		state["songs"]+=1
		state["song_progress"]=0.0
		state["song_cooldown"]=Singing.TASK_COOLDOWN

func human_id(actor) -> int:
	for id in humans:
		if humans[id]["actor"]==actor:
			return id
	return 0

func knock_out_human(id: int) -> void:
	var state: Dictionary=humans[id]
	var actor=state["actor"]
	if actor.out_of_round:
		return
	actor.health=0
	actor.out_of_round=true
	actor.set_exposure_state(0.0,0.0)
	actor.guarding=false
	actor.move_intent=Vector2.ZERO
	actor.active=false
	actor.collision_layer=0
	actor.recoil=Vector3.ZERO
	actor.stop_path()
	actor.set_pose("down")
	actor._visual.animate_motion(0.0,1.0)
	var loss: int=Mischief.penalty(state["score"])
	recap.record_event("defeated", _recap_actor_id(actor), "", loss, elapsed)
	for entry in [["score",loss],["voucher",state["bag"]],["decoy",state["decoy_charges"]],["cardboard",state["cardboard_charges"]]]:
		mischief.loot.spawn_bundle(actor.position,entry[0],int(entry[1]),id)
	state["score"]-=loss
	state["loss"]=loss
	state["bag"]=0
	state["decoy_charges"]=0
	state["cardboard_charges"]=0
	state["interaction_progress"]=0.0
	state["interaction_id"]=""
	state["song_progress"]=0.0
	actor.set_carry_count(0)
	_load_context(local_peer)

func remove_human(id: int) -> void:
	if not humans.has(id):
		return
	if server and started and not finished:
		knock_out_human(id)
	var actor=humans[id]["actor"]
	humans.erase(id)
	for other in get_tree().get_nodes_in_group("actors"):
		other.crowd.erase(actor)
	actor.queue_free()
	ui.show_notice("一位同事已离线，其余人继续比赛。",3.0)

func _update_client(delta: float) -> void:
	input_clock+=delta
	var packet: Dictionary=_local_input()
	player.move_intent=packet["move"]
	player.guarding=packet["guard"]
	if input_clock>=0.05:
		input_clock=fmod(input_clock,0.05)
		input_sequence+=1
		room.send_input(input_sequence,packet["move"],packet["yaw"],packet["guard"],packet["interact"])
	for key in received_targets:
		var target: Dictionary=received_targets[key]
		var actor=target["actor"]
		if not is_instance_valid(actor):
			continue
		if actor!=player:
			actor.position=actor.position.lerp(target["position"],minf(1.0,delta*16.0))
			actor.rotation.y=lerp_angle(actor.rotation.y,target["yaw"],minf(1.0,delta*16.0))
			actor._visual.animate_motion(target["speed"],delta)
	party.tick(delta)
	cardboard.tick(delta,false)
	mischief.loot.tick(delta)
	_show_local_result_if_needed()

func _pack_actor(actor) -> Dictionary:
	return {"p":actor.position,"y":actor.rotation.y,"h":actor.health,"o":actor.out_of_round,"g":actor.guarding,"pose":actor._pose,"bag":actor.bag_count,"v":Vector2(actor.velocity.x,actor.velocity.z).length(),"stagger":actor.stagger_time,"exposed":actor.exposed_time,"suspicion":actor.suspicion,"grace":actor.exposure_grace}

func make_snapshot() -> Dictionary:
	snapshot_sequence+=1
	var people: Dictionary={}
	for id in humans:
		var state: Dictionary=humans[id]
		var data: Dictionary=_pack_actor(state["actor"])
		for field in HUMAN_FIELDS:
			if field!="nearby":
				data[field]=state[field]
		for field in ["loss","song_progress","song_cooldown","songs"]:
			data[field]=state[field]
		people[id]=data
	var ai: Array=[]
	for state in bots:
		var data: Dictionary=_pack_actor(state["actor"])
		data["score"]=state["score"]
		data["charges"]=state["charges"]
		ai.append(data)
	var gifts: Array=[]
	for prize in party.prizes:
		gifts.append({"id":prize["id"],"p":prize["position"],"owner":prize["owner"],"left":prize["remaining"],"location":prize["location"]})
	var drops: Array=[]
	for item in mischief.loot.items:
		drops.append({"id":item["id"],"p":item["position"],"category":item["category"],"amount":item["amount"],"owner":item["owner"],"ttl":item["ttl"]})
	return {"seq":snapshot_sequence,"time":remaining,"elapsed":elapsed,"finished":finished,"people":people,"ai":ai,"gifts":gifts,"drops":drops,"broadcast":broadcast_time,"prize_next":prize_next,"public_event":public_events.snapshot(),"cardboards":cardboard.snapshot()}

func receive_snapshot(data: Dictionary) -> void:
	if server or int(data["seq"])<=last_snapshot:
		return
	last_snapshot=data["seq"]
	snapshots_applied+=1
	remaining=data["time"]
	elapsed=data["elapsed"]
	finished=data["finished"]
	broadcast_time=data["broadcast"]
	prize_next=data["prize_next"]
	public_events.apply_snapshot(data.get("public_event", {}))
	cardboard.apply_snapshot(data.get("cardboards", []))
	var people: Dictionary=data["people"]
	for id in humans.keys():
		if not people.has(id):
			remove_human(id)
	for id in people:
		if not humans.has(id):
			continue
		var state: Dictionary=humans[id]
		var actor=state["actor"]
		var item: Dictionary=people[id]
		for field in HUMAN_FIELDS:
			if field!="nearby":
				state[field]=item[field]
		for field in ["loss","song_progress","song_cooldown","songs"]:
			state[field]=item[field]
		_apply_actor_snapshot(actor,item,"h%d"%id)
		if id==local_peer:
			var error: Vector3=item["p"]-actor.position
			actor.position+=error if error.length()>0.75 else error*0.4
	for i in range(mini(bots.size(),data["ai"].size())):
		var item: Dictionary=data["ai"][i]
		bots[i]["score"]=item["score"]
		bots[i]["charges"]=item["charges"]
		_apply_actor_snapshot(bots[i]["actor"],item,"b%d"%i)
	_sync_prizes(data["gifts"])
	_sync_loot(data["drops"])
	_load_context(local_peer)
	nearby=_nearest_station(player.position)
	if finished:
		for state in humans.values():
			state["actor"].active=false

func _apply_actor_snapshot(actor, data: Dictionary, key: String) -> void:
	actor.health=data["h"]
	actor.out_of_round=data["o"]
	actor.collision_layer=0 if actor.out_of_round else 2
	actor.stagger_time=data["stagger"]
	actor.guarding=data["g"]
	actor.set_exposure_state(float(data.get("exposed",0.0)),float(data.get("suspicion",0.0)))
	actor.exposure_grace=float(data.get("grace",0.0))
	actor.set_carry_count(data["bag"])
	actor.set_pose(data["pose"])
	actor.active=not actor.out_of_round and not finished
	received_targets[key]={"actor":actor,"position":data["p"],"yaw":data["y"],"speed":data["v"]}

func _sync_prizes(data: Array) -> void:
	var ids: Array=[]
	for item in data:
		ids.append(item["id"])
		var prize: Dictionary=party.find_prize(item["id"])
		if prize.is_empty():
			prize=party.spawn_prize(item["p"],item["owner"]==-2,item["owner"],item["left"],item["location"])
			prize["id"]=item["id"]
		prize["remaining"]=item["left"]
	for prize in party.prizes.duplicate():
		if not ids.has(prize["id"]):
			party.remove_prize(prize["id"])

func _sync_loot(data: Array) -> void:
	var ids: Array=[]
	for item in data:
		ids.append(item["id"])
		var drop: Dictionary=mischief.loot.find_item(item["id"])
		if drop.is_empty():
			drop=mischief.loot.spawn_bundle(item["p"],item["category"],item["amount"],item["owner"])
			drop["id"]=item["id"]
		elif int(drop["amount"])>int(item["amount"]):
			mischief.loot.consume(item["id"],int(drop["amount"])-int(item["amount"]))
		drop["ttl"]=item["ttl"]
	for drop in mischief.loot.items.duplicate():
		if not ids.has(drop["id"]):
			mischief.loot.consume(drop["id"],drop["amount"])

func _unhandled_input(event: InputEvent) -> void:
	if _initializing:
		return
	if event is InputEventMouseMotion and _local_controls() and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		player.look(event.relative)
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode==KEY_ESCAPE and started and not local_result_shown:
		_resume() if paused else _pause()
	elif event.physical_keycode==KEY_F5:
		_restart()
	elif _local_controls():
		match event.physical_keycode:
			KEY_V: player.toggle_view()
			KEY_TAB:
				help_visible=not help_visible
				ui.set_help_visible(help_visible)
			KEY_F: request_action("kick")
			KEY_Q: request_action("decoy")
			KEY_C: request_action("cardboard")
			KEY_B: request_action("clap")
			KEY_G: request_action("fake")
			KEY_H: request_action("beat")
			KEY_F8,KEY_T:
				ui.show_notice("联机任务先用 H 跟拍；实时麦克风传输尚未接入。",3.0)
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:
				request_action(["phone","tie","shrug","dance","sneeze"][event.physical_keycode-KEY_1])

func _pause() -> void:
	paused=true
	player.move_intent=Vector2.ZERO
	ui.show_pause()
	# This is a local menu. The host keeps simulating even when its window loses focus.
	var labels=ui._modal_content.find_children("*","Label",true,false)
	for label in labels:
		if label.text=="年会已暂停":
			label.text="联机仍在继续，角色会留在场上"

func _resume() -> void:
	paused=false
	ui.hide_overlay()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if MobileControls.enabled() else Input.MOUSE_MODE_CAPTURED

func _on_focus_exited() -> void:
	if room!=null and room.test_driver!=null:
		return
	if _local_controls():
		_pause()

func _restart() -> void:
	room.close_connection("已离开比赛，重新开房或加入即可再玩。")

func _quit() -> void:
	room.close_connection()
	get_tree().quit()

func _finish_round() -> void:
	if server:
		finished=true
		recap.seal(true)
		recap_payload=recap.reveal()
		room.send_round_recap(recap_payload)
		for state in humans.values():
			state["actor"].active=false
		for state in bots:
			state["actor"].active=false

func receive_recap(payload: Dictionary) -> void:
	if not server and payload.get("available", false):
		recap_payload=payload
		_show_local_result_if_needed()

func _rank() -> int:
	var rank_value: int=1
	for state in bots:
		if not state["actor"].out_of_round and int(state["score"])>score:
			rank_value+=1
	for state in humans.values():
		if state["actor"]!=player and not state["actor"].out_of_round and state["score"]>score:
			rank_value+=1
	return rank_value

func _best_score() -> int:
	var best: int=super._best_score()
	for state in humans.values():
		best=maxi(best,state["score"])
	return best

func _update_ui() -> void:
	if _initializing or not is_instance_valid(ui) or not is_instance_valid(singing):
		return
	super._update_ui()
	if humans.has(local_peer):
		var state: Dictionary=humans[local_peer]
		ui.update_state({"participants":bots.size()+humans.size(),"song_progress":float(state["song_progress"])/Singing.TARGET_SECONDS,"song_cooldown":state["song_cooldown"]})
		ui._voice_label.text="联机 · H 跟拍任务 · 实时语音未接入"
		var wait: int=int(ceilf(float(state["song_cooldown"])))
		if wait>0:
			ui._song_label.text="任务已完成 · %d 秒后再来\n恢复 10 血量，最多 100"%wait
		elif singing.near_stage():
			ui._song_label.text="摸—鱼—也—要—排—好—队\n"+("● 现在按 H！" if fmod(elapsed,1.0)<0.22 or fmod(elapsed,1.0)>0.78 else "○ 等下一拍")
		else:
			ui._song_label.text="去金色圈内跟拍摸鱼小调\nH 跟拍 · 奖励 2 分"
		if singing.near_stage():
			ui._hint_label.text="金色圈内，跟着节拍按 H，完成任务得 2 分并恢复 10 血量。"
		elif not nearby.is_empty() and nearby["kind"]=="prize" and int(nearby["owner"])==-100-local_peer:
			ui._hint_label.text="这是你放的空福袋，附近同事可能会过来查看。"

func _show_local_result_if_needed() -> void:
	if not humans.has(local_peer):
		return
	if local_result_shown:
		if finished and recap_payload.get("available", false):
			ui.set_recap_ready(_show_round_recap)
		return
	if not (finished or player.out_of_round):
		return
	local_result_shown=true
	var state: Dictionary=humans[local_peer]
	ui.show_result(state["score"],state["delivered"],state["bag"],{"rank":_rank(),"best":_best_score(),"participants":bots.size()+humans.size(),"defeated":player.out_of_round,"loss":state["loss"],"prizes":state["prizes_won"],"fooled":state["colleagues_fooled"]})
	if finished and recap_payload.get("available", false):
		ui.set_recap_ready(_show_round_recap)
