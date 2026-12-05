extends CanvasLayer
## A small painted menu and a compact game HUD, using the title screen's fonts.

signal start_requested
signal resume_requested
signal restart_requested
signal quit_requested
signal duration_selected(seconds: float)
signal login_submitted(nickname: String, remember: bool)
signal guest_requested
signal switch_employee_requested
signal map_selected(map_id: String)
signal mode_selected(mode_id: String)
signal view_selected(first_person: bool)
signal skin_selected(skin_id: String)
signal network_requested
var notice_router: Callable

const LoginScreen = preload("res://scripts/login_screen.gd")
const LobbyScreen = preload("res://scripts/lobby_screen.gd")
const Art = preload("res://scripts/ui_style.gd")
const Maps = preload("res://scripts/map_catalog.gd")
const INK := Art.INK
const PAPER := Art.PAPER
const GOLD := Art.YELLOW
const MUTED := Color("c8d6c6")
const DESIGN_SIZE := Vector2(1280, 720)

var _root: Control
var _hud: Control
var _overlay: Control
var _menu_layout: Control
var _modal_content: VBoxContainer
var _time_label: Label
var _bag_label: Label
var _score_label: Label
var _view_label: Label
var _map_route_label: Label
var _menu_map_route: Label
var _event_label: Label
var _hint_label: Label
var _progress: ProgressBar
var _notice: PanelContainer
var _notice_label: Label
var _notice_timer: Timer
var _help: PanelContainer
var _help_prompt: Label
var _party_card: PanelContainer
var _rank_label: Label
var _decoy_label: Label
var _trick_label: Label
var _health_label: Label
var _health_bar: ProgressBar
var _voice_label: Label
var _song_label: Label
var _singing_help: Label
var _help_controls: Label
var _keys_label: Label
var _recap_button: Button
var _song_card: PanelContainer
var _song_bar: ProgressBar
var _state: Dictionary = {}
var selected_duration: float = 300.0
var selected_map: String = "banquet"
var _timer_urgent: int = -1
var _login: LoginScreen
var _lobby: LobbyScreen
var selected_mode: String = "party"
var selected_first_person: bool = false
var _identity_label: Label
var player_nickname: String = "临时同事"
var profile_note: String = ""


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_theme()
	_build_hud()
	_build_overlay()
	_login = LoginScreen.new()
	_root.add_child(_login)
	_login.login_submitted.connect(func(nickname: String, remember: bool) -> void: login_submitted.emit(nickname, remember))
	_login.guest_requested.connect(func() -> void: guest_requested.emit())
	_login.quit_requested.connect(func() -> void: quit_requested.emit())
	_login.hide_entry()
	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.timeout.connect(func() -> void: _notice.hide())
	add_child(_notice_timer)
	update_state({
		"time": selected_duration, "score": 0, "bag": 0, "capacity": 3,
		"view": "第三人称", "event": "欢迎来到年会", "hint": "靠近福利台，按住 E 领券",
		"progress": 0.0, "delivered": 0, "npc_count": 20,
	})
	show_start()


func _build_theme() -> void:
	_root = Control.new()
	_root.name = "Interface"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ui_theme := Theme.new()
	ui_theme.default_font = Art.body_font()
	ui_theme.default_font_size = 18
	ui_theme.set_color("font_color", "Label", PAPER)
	_root.theme = ui_theme
	add_child(_root)


func _build_hud() -> void:
	_hud = Control.new()
	_hud.name = "HUD"
	_hud.size = DESIGN_SIZE
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hud)
	_root.resized.connect(_fit_hud)
	_fit_hud()

	var identity := _card(_hud, Vector2(24, 22), Vector2(258, 72), PAPER)
	var identity_box := _vbox(identity, 1)
	_identity_label = _label(player_nickname, 20, INK, true)
	identity_box.add_child(_identity_label)
	_view_label = _label("第三人称 · 歪歪宴会厅", 13, Color("59645a"))
	identity_box.add_child(_view_label)

	_party_card = _card(_hud, Vector2(24, 111), Vector2(290, 98), Color(0, 0, 0, 0))
	_party_card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var party_box := _vbox(_party_card, 5)
	_rank_label = _label("第 1 名 / 21", 22, GOLD, true, true)
	_decoy_label = _label("Q  空福袋  2 / 3", 18, PAPER, true, true)
	_trick_label = _label("真福袋 0 · 骗到同事 0", 13, MUTED, false, true)
	party_box.add_child(_rank_label)
	party_box.add_child(_decoy_label)
	party_box.add_child(_trick_label)
	_map_route_label = _label(str(Maps.info(selected_map)["route"]), 13, MUTED, false, true)
	_map_route_label.name = "MapRoute"
	_map_route_label.position = Vector2(24, 230)
	_map_route_label.size = Vector2(282, 72)
	_map_route_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_map_route_label)

	var timer_card := _card(_hud, Vector2.ZERO, Vector2(142, 73), INK)
	_place_anchored(timer_card, Vector2(0.5, 0), Vector2(-71, 22), Vector2(142, 73))
	var timer_box := _vbox(timer_card, -5)
	var timer_caption := _label("剩余时间", 11, MUTED)
	timer_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_box.add_child(timer_caption)
	_time_label = _label("05:00", 35, PAPER, true)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_box.add_child(_time_label)

	var scores := _card(_hud, Vector2.ZERO, Vector2(248, 72), PAPER)
	_place_anchored(scores, Vector2(1, 0), Vector2(-272, 22), Vector2(248, 72))
	var scores_row := HBoxContainer.new()
	scores_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scores_row.add_theme_constant_override("separation", 20)
	scores.add_child(scores_row)
	var bag_box := _vbox(scores_row, -2)
	bag_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_box.add_child(_label("随身福利券", 12, Color("59645a")))
	_bag_label = _label("0 / 3", 29, INK, true)
	bag_box.add_child(_bag_label)
	var score_box := _vbox(scores_row, -2)
	score_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_box.add_child(_label("兑奖积分", 12, Color("59645a")))
	_score_label = _label("0", 29, Color("b3452c"), true)
	score_box.add_child(_score_label)
	var health_card := _card(_hud, Vector2(1008, 108), Vector2(248, 77), PAPER)
	var health_box := _vbox(health_card, 5)
	_health_label = _label("血量 100 / 100", 17, INK, true)
	health_box.add_child(_health_label)
	_health_bar = ProgressBar.new()
	_health_bar.max_value = 100.0
	_health_bar.value = 100.0
	_health_bar.custom_minimum_size.y = 9
	_health_bar.show_percentage = false
	_health_bar.add_theme_stylebox_override("background", Art.box(Color("d8d4c6"), 1, 0, false, Color(0,0,0,0)))
	_health_bar.add_theme_stylebox_override("fill", Art.box(Color("ad503d"), 1, 0, false, Color(0,0,0,0)))
	health_box.add_child(_health_bar)
	_song_card = _card(_hud, Vector2(24, 440), Vector2(292, 158), Color(0.10, 0.15, 0.15, 0.94))
	var song_box := _vbox(_song_card, 7)
	_voice_label = _label("F8 开麦 · F9 变声", 14, PAPER, true)
	song_box.add_child(_voice_label)
	_song_label = _label("去金色圈内唱摸鱼小调\nT 演唱 / H 跟拍 · 奖励 2 分", 13, MUTED)
	song_box.add_child(_song_label)
	_song_bar = ProgressBar.new()
	_song_bar.max_value = 1.0
	_song_bar.custom_minimum_size.y = 7
	_song_bar.show_percentage = false
	song_box.add_child(_song_bar)
	_singing_help = _label("F10 耳机试听（默认关闭）\n仅本地发声检测，不识别歌词", 12, MUTED)
	song_box.add_child(_singing_help)

	var event_card := _card(_hud, Vector2.ZERO, Vector2(510, 39), Color(0.10, 0.15, 0.15, 0.88))
	_place_anchored(event_card, Vector2(0.5, 0), Vector2(-255, 109), Vector2(510, 39))
	event_card.add_theme_stylebox_override("panel", Art.box(Color(0.10, 0.15, 0.15, 0.88), 2, 7, false, Color(0, 0, 0, 0)))
	_event_label = _label("欢迎来到年会", 15, PAPER)
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	event_card.add_child(_event_label)

	var crosshair := _label("·", 31, PAPER, true, true)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud.add_child(crosshair)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -12
	crosshair.offset_top = -24
	crosshair.offset_right = 12
	crosshair.offset_bottom = 24

	var task_card := _card(_hud, Vector2.ZERO, Vector2(560, 69), Color(0.10, 0.15, 0.15, 0.94))
	_place_anchored(task_card, Vector2(0.5, 1), Vector2(-280, -104), Vector2(560, 69))
	var task_box := _vbox(task_card, 7)
	_hint_label = _label("靠近福利台，按住 E 领券", 18, PAPER, true)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	task_box.add_child(_hint_label)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 6
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.min_value = 0.0
	_progress.max_value = 1.0
	_progress.show_percentage = false
	_progress.add_theme_stylebox_override("background", Art.box(Color("53635c"), 1, 0, false, Color(0, 0, 0, 0)))
	_progress.add_theme_stylebox_override("fill", Art.box(GOLD, 1, 0, false, Color(0, 0, 0, 0)))
	task_box.add_child(_progress)

	_keys_label = _label("WASD 移动   V 视角   Esc 暂停", 13, PAPER, false, true)
	_hud.add_child(_keys_label)
	_place_anchored(_keys_label, Vector2(0, 1), Vector2(24, -32), Vector2(320, 24))
	_help_prompt = _label("Tab  按键说明", 13, PAPER, false, true)
	_help_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_help_prompt)
	_place_anchored(_help_prompt, Vector2(1, 1), Vector2(-224, -32), Vector2(200, 24))

	_help = _card(_hud, Vector2(24, 111), Vector2(360, 500), PAPER)
	var help_box := _vbox(_help, 13)
	help_box.add_child(_title("怎么混进年会", 25, INK, false))
	_help_controls=_label("WASD 移动 · 鼠标看向 · V 视角\nE 按住 领券 / 兑奖 / 拾取\nQ 空福袋 · C 纸板替身\nG 假交互 · B 鼓掌\nF 踢一脚 · R 按住护住\n1–5 看手机 / 整领带等动作\nF8 开关麦 · T 按住演唱\nF9 变声 · F10 耳机试听\nH 每秒跟拍（无需麦克风）\nEsc 暂停 · F5 返回准备", 15, INK)
	help_box.add_child(_help_controls)
	var help_note := _label("血量归零当局失败，扣 30% 积分，\n掉落所扣积分、随身券和道具。\n唱歌台完成任务 +2 分、+10 血。", 13, Color("59645a"))
	help_box.add_child(help_note)
	_help.hide()

	_notice = _card(_hud, Vector2.ZERO, Vector2(560, 52), Art.ORANGE)
	_place_anchored(_notice, Vector2(0.5, 0), Vector2(-280, 164), Vector2(560, 52))
	_notice_label = _label("", 16, INK, true)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_child(_notice_label)
	_notice.hide()


func _fit_hud() -> void:
	var factor := minf(_root.size.x / DESIGN_SIZE.x, _root.size.y / DESIGN_SIZE.y)
	_hud.scale = Vector2.ONE * factor
	_hud.position = (_root.size - DESIGN_SIZE * factor) * 0.5


func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.name = "ModalOverlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_overlay)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
void fragment() {
	float left = 1.0 - smoothstep(0.25, 0.78, UV.x);
	COLOR = vec4(vec3(0.06, 0.11, 0.12), 0.16 + left * 0.76);
}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	shade.material = material
	_overlay.add_child(shade)
	_menu_layout = Control.new()
	_menu_layout.name = "MenuLayout"
	_menu_layout.size = DESIGN_SIZE
	_menu_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_menu_layout)
	_modal_content = VBoxContainer.new()
	_modal_content.position = Vector2(62, 68)
	_modal_content.custom_minimum_size.x = 464
	_modal_content.size.x = 464
	_modal_content.add_theme_constant_override("separation", 14)
	_modal_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_layout.add_child(_modal_content)
	_overlay.resized.connect(_fit_menu)
	_fit_menu()
	_lobby = LobbyScreen.new()
	_overlay.add_child(_lobby)
	_lobby.start_requested.connect(func() -> void: start_requested.emit())
	_lobby.map_selected.connect(_select_map)
	_lobby.duration_selected.connect(_select_duration)
	_lobby.mode_selected.connect(_select_mode)
	_lobby.view_selected.connect(_select_initial_view)
	_lobby.skin_selected.connect(func(id: String) -> void: skin_selected.emit(id))
	_lobby.switch_employee_requested.connect(func() -> void: switch_employee_requested.emit())
	_lobby.quit_requested.connect(func() -> void: quit_requested.emit())
	_lobby.network_requested.connect(func() -> void: network_requested.emit())


func _fit_menu() -> void:
	if not is_instance_valid(_menu_layout):
		return
	var factor := minf(_overlay.size.x / DESIGN_SIZE.x, _overlay.size.y / DESIGN_SIZE.y)
	_menu_layout.scale = Vector2.ONE * factor
	_menu_layout.position = (_overlay.size - DESIGN_SIZE * factor) * 0.5


func update_state(data: Dictionary) -> void:
	_state.merge(data, true)
	if not is_instance_valid(_time_label):
		return
	var remaining := maxi(0, int(ceil(float(_state.get("time", selected_duration)))))
	_set_label_text(_time_label, "%02d:%02d" % [remaining / 60, remaining % 60])
	var urgent: int = int(remaining <= 20)
	if urgent != _timer_urgent:
		_timer_urgent = urgent
		_time_label.add_theme_color_override("font_color", Art.ORANGE if urgent else PAPER)
	_set_label_text(_bag_label, "%d / %d" % [int(_state.get("bag", 0)), int(_state.get("capacity", 3))])
	_set_label_text(_score_label, str(int(_state.get("score", 0))))
	var health: int = int(_state.get("health", 100))
	_health_bar.value = health
	_set_label_text(_health_label, "血量 %d / 100%s" % [health, " · 护住" if _state.get("guarding", false) else ""])
	var mic_text: String = "采集中" if _state.get("recording", false) else ("待按 T" if _state.get("mic_enabled", false) else "已关麦")
	_set_label_text(_voice_label, "%s · %s · %d dB" % [mic_text, _state.get("voice", "鸭嗓"), int(_state.get("voice_level", -80.0))])
	_song_bar.value = float(_state.get("song_progress", 0.0))
	var song_wait: int = int(ceilf(float(_state.get("song_cooldown", 0.0))))
	var song_text: String = "去金色圈内唱摸鱼小调\nT 演唱 / H 跟拍 · 奖励 2 分"
	if song_wait > 0:
		song_text = "任务已完成 · %d 秒后再来\n恢复 10 血量，最多 100" % song_wait
	elif _state.get("song_near", false):
		var beat: float = float(_state.get("beat", 0.0))
		song_text = "摸—鱼—也—要—排—好—队\n" + ("● 现在按 H！" if beat < 0.22 or beat > 0.78 else "○ 等下一拍；或按住 T 唱")
	_set_label_text(_song_label, song_text)
	var map_info := Maps.info(selected_map)
	_set_label_text(_view_label, "%s · %s" % [str(_state.get("view", "第三人称")), str(_state.get("map_name", map_info["name"]))])
	_set_label_text(_map_route_label, str(_state.get("map_route", map_info["route"])))
	_set_label_text(_rank_label, "第 %d 名 / %d    最高 %d 分" % [int(_state.get("rank", 1)), int(_state.get("participants", 21)), int(_state.get("best_score", 0))])
	var cooldown: int = int(ceilf(float(_state.get("decoy_cooldown", 0.0))))
	_set_label_text(_decoy_label, "Q 福袋 %d/3%s  ·  C 替身 %d/2" % [int(_state.get("decoys", 2)), " %d秒" % cooldown if cooldown > 0 else "", int(_state.get("cardboards", 1))])
	_set_label_text(_trick_label, "真福袋 %d · 骗到同事 %d" % [int(_state.get("prizes", 0)), int(_state.get("fooled", 0))])
	_set_label_text(_event_label, str(_state.get("event", "领券、兑奖，争取积分第一")))
	_set_label_text(_hint_label, str(_state.get("hint", "靠近福利台，按住 E 领券")))
	_progress.value = clampf(float(_state.get("progress", 0.0)), 0.0, 1.0)
	_progress.modulate.a = 1.0 if _progress.value > 0.0 else 0.35
	_event_label.add_theme_color_override("font_color",PAPER)
	var exposed: float=float(_state.get("exposed_time",0.0))
	var suspicion: int=int(ceilf(float(_state.get("suspicion",0.0))))
	if exposed>0.0:
		_event_label.text="露馅！还剩 %d 秒 · 其他玩家可见，避开 AI 围攻" % int(ceilf(exposed))
		_event_label.add_theme_color_override("font_color",Color("ff6754"))
	elif suspicion>0:
		_event_label.text="被观察 · 怀疑 %d%% · 做正常动作或离开视线" % suspicion
		_event_label.add_theme_color_override("font_color",GOLD)
	elif float(_state.get("exposure_grace",0.0))>0.0:
		_event_label.text="伪装恢复 · 趁现在换一条路线"


func _set_label_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


func set_notice_paused(value: bool) -> void:
	_notice_timer.paused = value


func show_start() -> void:
	if not is_instance_valid(_modal_content):
		return
	_clear_modal()
	_login.hide_entry()
	_hud.hide()
	_menu_layout.hide()
	_lobby.configure(player_nickname, selected_map, selected_duration, selected_mode, selected_first_person, profile_note)
	_overlay.show()
	_lobby.show_lobby()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func show_pause() -> void:
	if not is_instance_valid(_modal_content):
		return
	_clear_modal()
	_modal_content.position = Vector2(62, 154)
	_modal_content.add_theme_constant_override("separation", 17)
	_modal_content.add_child(_title("歇会儿", 60))
	_modal_text("年会已暂停", 20, MUTED)
	_space(20)
	var resume_button := _button("继续年会", true)
	resume_button.name = "PrimaryAction"
	resume_button.custom_minimum_size.y = 64
	resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_modal_content.add_child(resume_button)
	var restart_button := _button("返回准备界面", false)
	restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_modal_content.add_child(restart_button)
	var quit_button := _text_button("退出游戏")
	quit_button.pressed.connect(func() -> void: quit_requested.emit())
	_modal_content.add_child(quit_button)
	_show_overlay()


func hide_overlay() -> void:
	_lobby.close_lobby()
	if is_instance_valid(_overlay):
		_overlay.hide()
	if is_instance_valid(_login):
		_login.hide_entry()
	if is_instance_valid(_hud):
		_hud.show()


func show_login(nickname: String, remember: bool) -> void:
	_lobby.close_lobby()
	_overlay.hide()
	_hud.hide()
	_login.show_entry(nickname, remember)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_player_name(nickname: String) -> void:
	player_nickname = nickname
	if is_instance_valid(_identity_label):
		_identity_label.text = nickname

func refresh_skin() -> void:
	_lobby.refresh_skin()
	_login.refresh_skin()


func show_result(score: int, delivered: int, remaining_vouchers: int, stats: Dictionary = {}) -> void:
	if not is_instance_valid(_modal_content):
		return
	_clear_modal()
	_modal_content.position = Vector2(62, 59)
	_modal_content.add_theme_constant_override("separation", 13)
	var defeated: bool = bool(stats.get("defeated", false))
	_modal_content.add_child(_title("露馅下班！" if defeated else "年会散场！", 54))
	_modal_text(player_nickname, 20, PAPER, true)
	_modal_content.add_child(_title("本局失败 · 血量归零" if defeated else "第 %d 名 / %d 人" % [int(stats.get("rank", 1)), int(stats.get("participants", 21))], 33, GOLD))
	_space(4)
	var score_strip := PanelContainer.new()
	score_strip.add_theme_stylebox_override("panel", Art.box(PAPER, 2, 15))
	_modal_content.add_child(score_strip)
	var score_row := HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 14)
	score_strip.add_child(score_row)
	var score_caption := _label("本场\n兑奖积分", 19, INK, true)
	score_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	score_row.add_child(score_caption)
	var score_value := _label(str(score), 65, Color("b3452c"), true)
	score_row.add_child(score_value)
	var point := _label("分", 21, INK, true)
	point.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	score_row.add_child(point)
	var results := HBoxContainer.new()
	results.mouse_filter = Control.MOUSE_FILTER_IGNORE
	results.add_theme_constant_override("separation", 18)
	_modal_content.add_child(results)
	_result_stat(results, "交付福利券", str(delivered), PAPER)
	_result_stat(results, "随身未兑奖", str(remaining_vouchers), PAPER)
	_result_stat(results, "全场最高分", str(int(stats.get("best", score))), GOLD)
	_modal_text("抢到真福袋 %d 个    骗到同事 %d 位" % [int(stats.get("prizes", 0)), int(stats.get("fooled", 0))], 16, MUTED)
	_modal_text("失败扣除 %d 分，已掉落所扣积分、随身券和道具。" % int(stats.get("loss", 0)) if defeated else "只有交付的券、捡到的积分和任务奖励计入成绩。", 14, MUTED)
	_space(5)
	_modal_buttons("再开一场", func() -> void: restart_requested.emit(), "退出游戏", func() -> void: quit_requested.emit())
	_show_overlay()


func show_notice(message: String, duration: float = 3.0) -> void:
	if notice_router.is_valid() and notice_router.call(message,duration):
		return
	if not is_instance_valid(_notice):
		return
	_notice_label.text = message
	_notice.show()
	_notice_timer.start(maxf(duration, 0.1))


func set_help_visible(flag: bool) -> void:
	if is_instance_valid(_help):
		_help.visible = flag
		_party_card.visible = not flag
		_song_card.visible = not flag
		_map_route_label.visible = not flag
		_help_prompt.text = "Tab  收起说明" if flag else "Tab  按键说明"


func _show_overlay() -> void:
	_hud.hide()
	_overlay.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var first_button := _modal_content.find_children("PrimaryAction", "Button", true, false)
	if first_button.is_empty():
		first_button = _modal_content.find_children("", "Button", true, false)
	if not first_button.is_empty():
		(first_button[0] as Button).grab_focus()


func _clear_modal() -> void:
	if is_instance_valid(_recap_button):
		_recap_button.queue_free()
		_recap_button = null
	if is_instance_valid(_lobby):
		_lobby.close_lobby()
	_menu_layout.show()
	_menu_map_route = null
	for child in _modal_content.get_children():
		_modal_content.remove_child(child)
		child.queue_free()
	_modal_content.size.y = 0

func set_recap_ready(action: Callable) -> void:
	if is_instance_valid(_recap_button) or not is_instance_valid(_menu_layout):
		return
	_recap_button = _button("查看本局真相", true)
	_recap_button.name = "OpenRoundRecap"
	_recap_button.position = Vector2(908, 552)
	_recap_button.size = Vector2(270, 56)
	_recap_button.pressed.connect(action)
	_menu_layout.add_child(_recap_button)


func _modal_text(text: String, font_size: int, color: Color, bold: bool = false) -> void:
	var label := _label(text, font_size, color, bold)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 464
	label.add_theme_constant_override("line_spacing", 6)
	_modal_content.add_child(label)


func _build_duration_selector() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_content.add_child(box)
	box.add_child(_label("这场玩多久？", 16, PAPER, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for minutes: int in [3, 5, 8]:
		var seconds := float(minutes * 60)
		var button := _button("%d 分钟" % minutes, false)
		button.name = "Duration%d" % minutes
		button.custom_minimum_size.y = 44
		button.add_theme_font_size_override("font_size", 18)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = is_equal_approx(selected_duration, seconds)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_stylebox_override("pressed", Art.box(GOLD, 3, 12, false))
		button.pressed.connect(_select_duration.bind(seconds))
		row.add_child(button)


func _build_map_selector() -> void:
	var box := VBoxContainer.new()
	box.name = "MapSelector"
	box.add_theme_constant_override("separation", 7)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_content.add_child(box)
	box.add_child(_label("去哪儿上班？", 16, PAPER, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for map_id: String in Maps.IDS:
		var info := Maps.info(map_id)
		var button := _button(str(info["name"]), false)
		button.name = "Map_%s" % map_id
		button.custom_minimum_size = Vector2(0, 47)
		button.add_theme_font_size_override("font_size", 16)
		button.add_theme_font_override("font", Art.body_font(true))
		button.add_theme_stylebox_override("pressed", Art.box(info["color"], 3, 8, false))
		button.add_theme_stylebox_override("normal", Art.box(PAPER, 3, 8))
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = map_id == selected_map
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_map.bind(map_id))
		row.add_child(button)
	_menu_map_route = _label("", 13, MUTED)
	_menu_map_route.name = "SelectedMapDetails"
	_menu_map_route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_map_route.custom_minimum_size = Vector2(464, 44)
	_menu_map_route.add_theme_constant_override("line_spacing", 3)
	box.add_child(_menu_map_route)
	_update_map_details()


func set_map(map_id: String) -> void:
	selected_map = map_id if Maps.valid(map_id) else "banquet"
	var info := Maps.info(selected_map)
	update_state({"map_name": info["name"], "map_route": info["route"]})
	if is_instance_valid(_modal_content):
		for candidate: String in Maps.IDS:
			var found := _modal_content.find_children("Map_%s" % candidate, "Button", true, false)
			if not found.is_empty():
				(found[0] as Button).set_pressed_no_signal(candidate == selected_map)
	_update_map_details()
	if is_instance_valid(_lobby):
		_lobby.configure(player_nickname, selected_map, selected_duration, selected_mode, selected_first_person, profile_note)


func _update_map_details() -> void:
	if not is_instance_valid(_menu_map_route):
		return
	var info := Maps.info(selected_map)
	_menu_map_route.text = "%s\n%s" % [str(info["tag"]), str(info["route"])]


func _select_map(map_id: String) -> void:
	set_map(map_id)
	map_selected.emit(selected_map)


func _select_duration(seconds: float) -> void:
	selected_duration = seconds
	update_state({"time": selected_duration})
	duration_selected.emit(selected_duration)

func _select_mode(mode_id: String) -> void:
	if mode_id not in ["party", "practice"]:
		return
	selected_mode = mode_id
	mode_selected.emit(mode_id)

func _select_initial_view(first_person: bool) -> void:
	selected_first_person = first_person
	view_selected.emit(first_person)


func _modal_buttons(primary_text: String, primary_action: Callable, secondary_text: String, secondary_action: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_content.add_child(row)
	var primary := _button(primary_text, true)
	primary.name = "PrimaryAction"
	primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary.pressed.connect(primary_action)
	row.add_child(primary)
	var secondary := _button(secondary_text, false)
	secondary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	secondary.pressed.connect(secondary_action)
	row.add_child(secondary)


func _result_stat(parent: HBoxContainer, caption: String, value: String, color: Color) -> void:
	var box := _vbox(parent, 3)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_label(caption, 13, MUTED))
	box.add_child(_label(value, 31, color, true))


func _button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 54
	button.add_theme_font_size_override("font_size", 21)
	Art.set_button(button, primary)
	return button


func _text_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 35
	button.add_theme_font_override("font", Art.body_font())
	button.add_theme_font_size_override("font_size", 16)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state_name in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state_name, StyleBoxEmpty.new())
	for color_name in ["font_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, PAPER)
	button.add_theme_color_override("font_hover_color", GOLD)
	button.add_theme_stylebox_override("focus", Art.box(Color(0, 0, 0, 0), 2, 1, false, GOLD))
	return button


func _label(text: String, font_size: int = 18, color: Color = PAPER, bold: bool = false, outline: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Art.body_font(bold))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if outline:
		label.add_theme_color_override("font_outline_color", INK)
		label.add_theme_constant_override("outline_size", 4)
	return label


func _title(text: String, font_size: int, color: Color = PAPER, outline: bool = true) -> Label:
	var label := _label(text, font_size, color)
	label.add_theme_font_override("font", Art.title_font())
	if outline:
		label.add_theme_color_override("font_outline_color", INK)
		label.add_theme_constant_override("outline_size", 8)
		label.add_theme_color_override("font_shadow_color", Color("a84933"))
		label.add_theme_constant_override("shadow_offset_x", 3)
		label.add_theme_constant_override("shadow_offset_y", 4)
	return label


func _card(parent: Control, position: Vector2, dimensions: Vector2, color: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.position = position
	card.size = dimensions
	card.add_theme_stylebox_override("panel", Art.box(color, 3, 11))
	parent.add_child(card)
	return card


func _vbox(parent: Control, separation: int = 6) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box


func _place_anchored(control: Control, anchor: Vector2, position: Vector2, dimensions: Vector2) -> void:
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = position.x
	control.offset_top = position.y
	control.offset_right = position.x + dimensions.x
	control.offset_bottom = position.y + dimensions.y


func _space(height: float) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_content.add_child(spacer)
