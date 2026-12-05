extends "res://scripts/mischief_controller.gd"
## Human defeat is per participant; other players and AI continue the round.
func request_kick(actor) -> bool:
	var accepted: bool=super.request_kick(actor)
	if accepted and actor.remote_controlled:
		cooldowns[actor.get_instance_id()]=2.4
	return accepted

func damage(attacker,target) -> bool:
	var applied: bool=super.damage(attacker,target)
	if applied and not target.out_of_round:
		var id: int=game.human_id(target)
		if id>0:
			var state: Dictionary=game.humans[id]
			state["interaction_progress"]=0.0
			state["interaction_id"]=""
			state["song_progress"]=0.0
			if id!=game.local_peer:
				game.room.send_notice(id,"被踢中了！短暂保护 2 秒，可转身按住 R 护住。",2.0)
	return applied

func knock_out(actor) -> void:
	var id: int=game.human_id(actor)
	if id>0:
		game.knock_out_human(id)
	else:
		super.knock_out(actor)
