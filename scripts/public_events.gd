extends RefCounted
## Authoritative public ceremony. Every participant uses the same rules.
## The caller owns scores and should run tick/observe on the host only.

signal event_started(event_id: int, message: String, duration: float)
signal event_ended(event_id: int)

const FIRST_EVENT_AT: float = 35.0
const EVENT_INTERVAL: float = 65.0
const EVENT_DURATION: float = 8.0
const CLAP_SECONDS: float = 2.0
const REWARD: int = 1
const MESSAGE: String = "广播：领导发言！按 B 持续鼓掌 2 秒得 1 分，也可以趁机行动。"

var event_id: int = 0
var active: bool = false
var remaining: float = 0.0
var next_at: float = FIRST_EVENT_AT
var _progress: Dictionary = {}
var _awarded: Dictionary = {}

func tick(delta: float, elapsed: float) -> void:
	if not is_finite(delta) or not is_finite(elapsed) or delta < 0.0 or elapsed < 0.0:
		return
	if active:
		remaining = maxf(0.0, remaining - delta)
		if remaining <= 0.0:
			active = false
			_progress.clear()
			event_ended.emit(event_id)
	if not active and elapsed >= next_at:
		active = true
		remaining = EVENT_DURATION
		event_id += 1
		next_at = elapsed + EVENT_INTERVAL
		_progress.clear()
		_awarded.clear()
		event_started.emit(event_id, MESSAGE, EVENT_DURATION)

## `is_clapping` is based on the actor's actual authoritative pose. Call once
## per participant per simulation tick, including AI. A true return grants one
## point; this component never modifies score or knows who is a human.
func observe(actor, is_clapping: bool, delta: float) -> bool:
	if not active or not is_instance_valid(actor) or not is_finite(delta) or delta <= 0.0:
		return false
	var id: int = actor.get_instance_id()
	if _awarded.has(id):
		return false
	var moving: bool = actor.move_intent.length() > 0.1 or Vector2(actor.velocity.x, actor.velocity.z).length() > 0.25
	if not is_clapping or actor._pose != "clap" or actor.out_of_round or actor.health <= 0 or actor.guarding or actor.stagger_time > 0.0 or moving:
		_progress.erase(id)
		return false
	_progress[id] = float(_progress.get(id, 0.0)) + delta
	if float(_progress[id]) < CLAP_SECONDS:
		return false
	_awarded[id] = true
	_progress.erase(id)
	return true

func progress(actor) -> float:
	if not active or not is_instance_valid(actor):
		return 0.0
	return clampf(float(_progress.get(actor.get_instance_id(), 0.0)) / CLAP_SECONDS, 0.0, 1.0)

## Snapshot contains public timing only: no names, participant IDs or actions.
func snapshot() -> Dictionary:
	return {"id": event_id, "active": active, "remaining": remaining, "next_at": next_at}

## Client presentation mirrors the host. Clients never call observe for credit.
func apply_snapshot(data: Dictionary) -> void:
	var incoming_id: int = maxi(0, int(data.get("id", 0)))
	if incoming_id < event_id:
		return
	var was_active: bool = active
	var previous_id: int = event_id
	var is_active: bool = bool(data.get("active", false))
	var time_left: float = float(data.get("remaining", 0.0))
	var next_time: float = float(data.get("next_at", FIRST_EVENT_AT))
	if not is_finite(time_left) or not is_finite(next_time):
		return
	event_id = incoming_id
	active = is_active
	remaining = clampf(time_left, 0.0, EVENT_DURATION) if active else 0.0
	next_at = maxf(0.0, next_time)
	_progress.clear()
	_awarded.clear()
	if was_active and (not active or event_id != previous_id):
		event_ended.emit(previous_id)
	if active and (not was_active or event_id != previous_id):
		event_started.emit(event_id, MESSAGE, remaining)
