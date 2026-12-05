extends RefCounted
## Only the simulation authority observes, exposes and assigns pursuit.
const OBSERVE_INTERVAL: float = 0.2
const OPENING_GRACE: float = 12.0
const VISION_RANGE: float = 7.5
const CLOSE_RANGE: float = 4.2
const EXPOSE_SECONDS: float = 12.0
const RECOVERY_GRACE: float = 6.0
const MAX_CHASERS_PER_PLAYER: int = 2
const MAX_CHASERS: int = 6
const NORMAL_POSES := ["phone","tie","shrug","dance","sneeze","clap","interact","sing"]
var game
var _clock: float = 0.0
var _last_yaw: Dictionary = {}

func setup(root) -> void:
	game = root

func authoritative() -> bool:
	return not game.has_meta("network_match") or game.server

func humans() -> Array:
	var result: Array = []
	if game.has_meta("network_match"):
		for state in game.humans.values():
			result.append(state["actor"])
	elif is_instance_valid(game.player):
		result.append(game.player)
	return result

func tick(delta: float) -> void:
	if not authoritative() or not game._running() or delta<=0.0:
		return
	var people: Array = humans()
	if game.practice_mode or not game.fun_enabled or game.elapsed<OPENING_GRACE:
		for person in people:
			person.set_exposure_state(0.0,0.0)
		for state in game.bots:
			release_chaser(state)
		return
	for person in people:
		if person.out_of_round or person.health<=0:
			person.set_exposure_state(0.0,0.0)
			continue
		if person.exposed_time>0.0:
			person.set_exposure_state(maxf(0.0,person.exposed_time-delta),100.0)
			if person.exposed_time<=0.0:
				person.exposure_grace=RECOVERY_GRACE
				person.suspicion=0.0
				_notice(person,"重新混入人群！短暂免于识破，换条路线。",3.0)
		else:
			person.exposure_grace=maxf(0.0,person.exposure_grace-delta)
	_clock+=delta
	if _clock>=OBSERVE_INTERVAL:
		var step: float=minf(_clock,0.4)
		_clock=fmod(_clock,OBSERVE_INTERVAL)
		_observe(people,step)
		_assign_chasers(people)

func can_see(observer, person, radius: float=VISION_RANGE) -> bool:
	if not is_instance_valid(observer) or not is_instance_valid(person) or observer.out_of_round or person.out_of_round or observer.health<=0 or person.health<=0:
		return false
	var offset: Vector3=person.position-observer.position
	offset.y=0.0
	if offset.length()>radius or offset.length()<0.01:
		return false
	if (-observer.global_basis.z).dot(offset.normalized())<0.5:
		return false
	return game._line_clear(observer.position+Vector3.UP*1.25,person.position+Vector3.UP*1.25)

func nearest_observer(person) -> float:
	var nearest: float=INF
	for index in range(0,game.bots.size(),4):
		var observer=game.bots[index]["actor"]
		if observer.stagger_time<=0.0 and can_see(observer,person):
			nearest=minf(nearest,game._flat_distance(observer.position,person.position))
	return nearest

func _observe(people: Array, step: float) -> void:
	var live_ids: Array=[]
	for person in people:
		var id: int=person.get_instance_id()
		live_ids.append(id)
		var old_yaw: float=float(_last_yaw.get(id,person.rotation.y))
		_last_yaw[id]=person.rotation.y
		if person.out_of_round or person.exposed_time>0.0 or person.exposure_grace>0.0:
			continue
		var nearest: float=nearest_observer(person)
		var rate: float=-12.0
		if nearest<INF:
			var moving: bool=person.move_intent.length()>0.1 or Vector2(person.velocity.x,person.velocity.z).length()>0.25
			if not moving and person._pose in NORMAL_POSES:
				rate=-24.0
			else:
				rate=22.0 if nearest<=CLOSE_RANGE else 0.0
				if absf(angle_difference(old_yaw,person.rotation.y))/step>5.0:
					rate+=18.0
		person.suspicion=clampf(person.suspicion+rate*step,0.0,100.0)
		if person.suspicion>=100.0:
			expose(person)
	for id in _last_yaw.keys():
		if id not in live_ids:
			_last_yaw.erase(id)

func on_damage(attacker, _target, _amount: int) -> void:
	if not authoritative() or game.practice_mode or not game.fun_enabled or game.elapsed<OPENING_GRACE or attacker not in humans():
		return
	if attacker.out_of_round or attacker.exposed_time>0.0 or attacker.exposure_grace>0.0:
		return
	if nearest_observer(attacker)<INF:
		attacker.suspicion=minf(100.0,attacker.suspicion+65.0)
		if attacker.suspicion>=100.0:
			expose(attacker)
		else:
			_notice(attacker,"这一脚被同事看到了！怀疑上升，快换路线或做正常动作。",3.0)

func on_defeated(actor, _loss: int) -> void:
	actor.set_exposure_state(0.0,0.0)
	for state in game.bots:
		if state.get("exposure_target")==actor:
			release_chaser(state)

func expose(person) -> bool:
	if not authoritative() or not game._running() or game.practice_mode or not game.fun_enabled or game.elapsed<OPENING_GRACE or person not in humans() or person.out_of_round or person.health<=0 or person.exposed_time>0.0 or person.exposure_grace>0.0:
		return false
	person.set_exposure_state(EXPOSE_SECONDS,100.0)
	game.recap.record_event("exposed",game._recap_actor_id(person),"",0,game.elapsed)
	_notice(person,"露馅了！红色状态会被其他玩家看到，附近 AI 正在靠近。",4.0)
	_assign_chasers(humans())
	return true

func _notice(person, message: String, duration: float) -> void:
	if game.has_meta("network_match"):
		var id: int=game.human_id(person)
		if id!=game.local_peer:
			game.room.send_notice(id,message,duration)
			return
	game.ui.show_notice(message,duration)

func _assign_chasers(people: Array) -> void:
	var counts: Dictionary={}
	var total: int=0
	for state in game.bots:
		var target=state.get("exposure_target")
		if not is_instance_valid(target) or target.out_of_round or target.health<=0 or target.exposed_time<=0.0 or state["actor"].out_of_round or state["actor"].health<=0:
			release_chaser(state)
		else:
			counts[target.get_instance_id()]=int(counts.get(target.get_instance_id(),0))+1
			total+=1
	for person in people:
		if person.out_of_round or person.exposed_time<=0.0:
			continue
		var options: Array=game.bots.duplicate()
		options.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return game._flat_distance(a["actor"].position,person.position)<game._flat_distance(b["actor"].position,person.position))
		for state in options:
			if total>=MAX_CHASERS or int(counts.get(person.get_instance_id(),0))>=MAX_CHASERS_PER_PLAYER:
				break
			var actor=state["actor"]
			if actor.out_of_round or actor.health<=0 or is_instance_valid(state.get("exposure_target")) or game._flat_distance(actor.position,person.position)>8.5:
				continue
			if not game._line_clear(actor.position+Vector3.UP,person.position+Vector3.UP):
				continue
			var route: Array[Vector3]=game._find_path(actor.position,person.position)
			if route.is_empty():
				continue
			state["exposure_target"]=person
			state["exposure_route_clock"]=0.7
			state["exposure_lost"]=0.0
			state["phase"]="pursue"
			actor.follow_path(route)
			counts[person.get_instance_id()]=int(counts.get(person.get_instance_id(),0))+1
			total+=1

func release_chaser(state: Dictionary) -> void:
	if not state.has("exposure_target"):
		return
	state.erase("exposure_target")
	state.erase("exposure_route_clock")
	state.erase("exposure_lost")
	state["actor"].stop_path()
	if not state["actor"].out_of_round:
		state["phase"]="wait"
		state["kind"]=""
		state["wait"]=0.35

func tick_bot(state: Dictionary, delta: float) -> bool:
	if not state.has("exposure_target"):
		return false
	var target=state["exposure_target"]
	var actor=state["actor"]
	if not is_instance_valid(target) or target.out_of_round or target.exposed_time<=0.0 or game.practice_mode:
		release_chaser(state)
		return false
	if not game._line_clear(actor.position+Vector3.UP,target.position+Vector3.UP):
		state["exposure_lost"]=float(state["exposure_lost"])+delta
	else:
		state["exposure_lost"]=0.0
	if float(state["exposure_lost"])>=2.0:
		release_chaser(state)
		return false
	actor.active=actor.stagger_time<=0.0
	actor.set_pose("carry" if int(state["bag"])>0 else "idle")
	if actor.stagger_time>0.0:
		return true
	var offset: Vector3=target.position-actor.position
	offset.y=0.0
	if offset.length()<1.55:
		actor.stop_path()
		if offset.length()>0.01:
			actor.rotation.y=lerp_angle(actor.rotation.y,atan2(-offset.x,-offset.z),minf(1.0,delta*12.0))
		if game.mischief._near_target(actor)==target and game.mischief.request_kick(actor):
			game.mischief.cooldowns[actor.get_instance_id()]=3.0
	else:
		state["exposure_route_clock"]=float(state["exposure_route_clock"])-delta
		if float(state["exposure_route_clock"])<=0.0:
			state["exposure_route_clock"]=0.7
			actor.follow_path(game._find_path(actor.position,target.position))
	return true

func chaser_count(person=null) -> int:
	var count: int=0
	for state in game.bots:
		var target=state.get("exposure_target")
		if is_instance_valid(target) and (person==null or person==target):
			count+=1
	return count
