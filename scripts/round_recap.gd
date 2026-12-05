extends Node
## Memory-only, server-owned event cards. No audio, video, disk or networking.
## Call seal(true) only after the whole round has ended. Before that reveal()
## returns no identities or events. The caller must not transmit the ledger.

const Art = preload("res://scripts/ui_style.gd")
const MAX_EVENTS: int = 96
const MAX_MOMENTS: int = 8
const KINDS: Array[String] = ["decoy_placed", "decoy_deceived", "cardboard_placed", "kick", "score", "prize", "defeated", "applause", "exposed"]
var _actors: Dictionary = {}
var _events: Array[Dictionary] = []
var _sealed: bool = false
var _published: Dictionary = {}
var _bot_count: int = 0

func register_actor(id: String, is_human: bool, nickname: String = "") -> bool:
	if _sealed or id.is_empty() or id.length() > 64 or _actors.has(id):
		return false
	var label: String = nickname.strip_edges().replace("\n", " ").replace("\r", " ").left(24)
	if is_human:
		if label.is_empty():
			label = "未署名同事"
	else:
		_bot_count += 1
		label = "同事 %02d" % _bot_count
	_actors[id] = {"human": is_human, "name": label}
	return true

func record_event(kind: String, actor_id: String, target_id: String = "", amount: int = 0, at_seconds: float = 0.0) -> bool:
	if _sealed or not KINDS.has(kind) or not _actors.has(actor_id) or not is_finite(at_seconds):
		return false
	if kind in ["decoy_deceived", "kick"] and (target_id.is_empty() or not _actors.has(target_id)):
		return false
	if not target_id.is_empty() and not _actors.has(target_id):
		return false
	_events.append({"kind": kind, "actor": actor_id, "target": target_id,
		"amount": clampi(amount, 0, 100000), "time": maxf(0.0, at_seconds)})
	if _events.size() > MAX_EVENTS:
		_events.pop_front()
	return true

func seal(round_over: bool) -> bool:
	if not round_over:
		return false
	if _sealed:
		return true
	_sealed = true
	var people: Array[Dictionary] = []
	var humans: int = 0
	for id: String in _actors:
		var actor: Dictionary = _actors[id]
		people.append({"id": id, "human": actor["human"], "name": actor["name"]})
		if actor["human"]:
			humans += 1
	var moments: Array[Dictionary] = []
	var first: int = maxi(0, _events.size() - MAX_MOMENTS)
	for i in range(first, _events.size()):
		var event: Dictionary = _events[i]
		moments.append({"kind": event["kind"], "time": event["time"], "text": _describe(event)})
	_published = {"available": true, "people": people, "moments": moments,
		"human_count": humans, "ai_count": _actors.size() - humans,
		"event_count": _events.size(), "audio_recorded": false, "video_recorded": false}
	return true

func reveal() -> Dictionary:
	if not _sealed:
		return {"available": false}
	return _published.duplicate(true)

func _who(id: String) -> String:
	var actor: Dictionary = _actors.get(id, {})
	if actor.is_empty():
		return "某位同事"
	return ("真人「%s」" % actor["name"]) if actor["human"] else ("AI「%s」" % actor["name"])

func _describe(event: Dictionary) -> String:
	var actor: String = _who(event["actor"])
	var target: String = _who(event["target"])
	var amount: int = event["amount"]
	match str(event["kind"]):
		"exposed": return "%s 被同事识破，露馅后遭到围攻。" % actor
		"decoy_placed": return "%s 悄悄放下一个空福袋。" % actor
		"cardboard_placed": return "%s 放出了一个纸板同事。" % actor
		"decoy_deceived": return "%s 的空福袋骗到了 %s。" % [actor, target]
		"kick": return "%s 踢中了 %s，造成 %d 点伤害。" % [actor, target, amount]
		"score": return "%s 成功兑奖，获得 %d 分。" % [actor, amount]
		"prize": return "%s 抢到了真正的福袋。" % actor
		"defeated": return "%s 血量归零，掉落了 %d 分。" % [actor, amount]
		"applause": return "%s 跟着大家一起鼓掌。" % actor
	return ""

func present_ui(payload: Dictionary, parent: Node) -> bool:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or not payload.get("available", false):
		return false
	if not payload.has("people") or not payload.has("moments"):
		return false
	var layer := CanvasLayer.new()
	layer.name = "RoundRecapOverlay"
	layer.layer = 40
	parent.add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.055, 0.06, 0.92)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(870, 580)
	panel.add_theme_stylebox_override("panel", Art.box(Art.PAPER, 5, 22))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	column.add_child(_label("下班真相", 34, true))
	column.add_child(_label("全场散场，现在揭晓：%d 位真人 · %d 位 AI" % [int(payload.get("human_count", 0)), int(payload.get("ai_count", 0))], 18))
	var names: PackedStringArray = []
	for actor in payload["people"]:
		if actor.get("human", false):
			names.append(str(actor.get("name", "未署名同事")))
	var roster := _label("真人同事：" + ("、".join(names) if not names.is_empty() else "无"), 17)
	roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(roster)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(810, 300)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var cards := VBoxContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 9)
	scroll.add_child(cards)
	if payload["moments"].is_empty():
		cards.add_child(_label("这局没有记录到可展示的事件。", 18))
	for moment in payload["moments"]:
		var seconds: int = maxi(0, int(float(moment.get("time", 0.0))))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Art.box(Color("fffaf0"), 3, 10, false))
		cards.add_child(card)
		var line := _label("%02d:%02d   %s" % [seconds / 60, seconds % 60, str(moment.get("text", ""))], 17)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(line)
	column.add_child(_label("这是事件记录，不含语音和录像。", 13))
	var close := Button.new()
	close.text = "返回结算"
	close.custom_minimum_size.y = 44
	Art.set_button(close, true)
	close.pressed.connect(func() -> void: layer.queue_free())
	column.add_child(close)
	close.grab_focus()
	return true

func _label(value: String, font_size: int, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", Art.body_font(bold))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Art.INK)
	return label
