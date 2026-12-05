extends CanvasLayer
## Touch ownership stays with one finger until release/cancel. Menus keep native GUI input.
const Art = preload("res://scripts/ui_style.gd")
const Stick = preload("res://addons/virtual_joystick/virtual_joystick.gd")
var game
var surface: Control
var joystick
var buttons: Dictionary = {}
var owners: Dictionary = {}
var look_finger: int = -1
var actions_open: bool = false
var status: Label
var timer: Label
var hint: Label
var event_label: Label
var notice: Label
var progress: ProgressBar
var previous_size := Vector2.ZERO

static func enabled() -> bool:
	return OS.has_feature("android") or "--mobile-preview" in OS.get_cmdline_user_args()

func setup(root) -> void:
	game = root
	name = "MobileControls"
	layer = 16

func _ready() -> void:
	surface = Control.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	joystick = Stick.new()
	joystick.name = "MoveJoystick"
	joystick.size = Vector2(250, 250)
	joystick.use_input_actions = true
	joystick.action_left = "move_left"
	joystick.action_right = "move_right"
	joystick.action_up = "move_forward"
	joystick.action_down = "move_back"
	joystick.deadzone_size = 12.0
	joystick.clampzone_size = 73.0
	joystick.pressed_color = Art.YELLOW
	joystick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := Panel.new()
	base.name = "Base"
	base.position = Vector2(25, 25)
	base.size = Vector2(190, 190)
	base.pivot_offset = base.size * 0.5
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.add_theme_stylebox_override("panel", Art.box(Color(0.1,0.17,0.17,0.50), 95, 0, false, Color("d7d7b7")))
	joystick.add_child(base)
	var tip := Panel.new()
	tip.name = "Tip"
	tip.position = Vector2(55,55)
	tip.size = Vector2(80,80)
	tip.pivot_offset = tip.size * 0.5
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.add_theme_stylebox_override("panel", Art.box(Color("e8e3c9"), 40, 0, false))
	base.add_child(tip)
	surface.add_child(joystick)
	status = label(22, Art.PAPER)
	timer = label(30, Art.YELLOW)
	hint = label(20, Art.PAPER)
	event_label = label(19, Art.YELLOW)
	notice = label(19, Art.PAPER)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_theme_stylebox_override("background", Art.box(Color("26332f"), 5, 0, false))
	progress.add_theme_stylebox_override("fill", Art.box(Art.YELLOW, 5, 0, false))
	surface.add_child(progress)
	add_button("interact", "按住交互", KEY_E, "interact", true)
	add_button("kick", "踢一脚", KEY_F)
	add_button("guard", "按住护住", KEY_R, "guard")
	add_button("decoy", "空福袋", KEY_Q)
	add_button("cardboard", "纸板同事", KEY_C)
	add_button("clap", "鼓掌", KEY_B)
	add_button("beat", "跟拍", KEY_H)
	add_button("view", "第三人称", KEY_V)
	add_button("menu", "菜单", KEY_ESCAPE)
	add_button("actions", "动作", 0)
	for item in [["phone","手机",KEY_1],["tie","领带",KEY_2],["shrug","摊手",KEY_3],["dance","怪舞",KEY_4],["sneeze","喷嚏",KEY_5],["fake","假操作",KEY_G],["mic","开麦",KEY_F8],["voice","变声",KEY_F9]]:
		add_button(item[0],item[1],item[2],"",false,true)
	add_button("sing", "按住演唱", KEY_T,"sing",false,true)
	add_button("monitor", "耳机试听", KEY_F10,"",false,true)
	_layout()
	set_active(false)

func label(font_size: int, color: Color) -> Label:
	var node := Label.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", Art.body_font(true))
	node.add_theme_font_size_override("font_size",font_size)
	node.add_theme_color_override("font_color",color)
	node.add_theme_color_override("font_shadow_color",Color("15201e"))
	node.add_theme_constant_override("shadow_offset_x",2)
	node.add_theme_constant_override("shadow_offset_y",2)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	surface.add_child(node)
	return node

func add_button(id: String, caption: String, key: int, hold: String="", primary: bool=false, extra: bool=false) -> void:
	var panel := Panel.new()
	panel.name = "Touch_"+id
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", Art.box(Art.ORANGE if primary else Color(0.13,0.20,0.20,0.86),14,0,false,Color("bfc4a9")))
	var text := Label.new()
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_override("font",Art.body_font(true))
	text.add_theme_font_size_override("font_size",23 if primary else 20)
	text.add_theme_color_override("font_color",Art.INK if primary else Art.PAPER)
	text.text = caption
	panel.add_child(text)
	surface.add_child(panel)
	buttons[id] = {"node":panel,"label":text,"key":key,"hold":hold,"extra":extra}

func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var inset := Vector4(16,12,16,12)
	if OS.has_feature("android"):
		var window := Vector2(DisplayServer.window_get_size())
		var safe := DisplayServer.get_display_safe_area()
		if window.x>0 and window.y>0:
			inset.x += clampf(float(safe.position.x)/window.x*view.x,0,150)
			inset.z += clampf(float(window.x-safe.end.x)/window.x*view.x,0,150)
			inset.y += clampf(float(safe.position.y)/window.y*view.y,0,80)
			inset.w += clampf(float(window.y-safe.end.y)/window.y*view.y,0,80)
	surface.position = Vector2(inset.x,inset.y)
	surface.size = view-Vector2(inset.x+inset.z,inset.y+inset.w)
	var w := surface.size.x
	var h := surface.size.y
	joystick.position = Vector2(12,h-258)
	status.position = Vector2(10,4)
	status.size = Vector2(450,72)
	timer.position = Vector2(w*0.5-70,2)
	timer.size = Vector2(140,50)
	timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	event_label.position = Vector2(10,82)
	event_label.size = Vector2(w-30,30)
	notice.position = Vector2(w*0.22,121)
	notice.size = Vector2(w*0.56,60)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(w*0.25,h-66)
	hint.size = Vector2(w*0.45,48)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress.position = Vector2(w*0.36,h-85)
	progress.size = Vector2(w*0.28,13)
	place("interact",Vector2(w-140,h-236),Vector2(128,94))
	place("guard",Vector2(w-140,h-130),Vector2(128,84))
	place("kick",Vector2(w-280,h-130),Vector2(128,84))
	place("decoy",Vector2(w-368,h-236),Vector2(102,78))
	place("cardboard",Vector2(w-254,h-236),Vector2(102,78))
	place("clap",Vector2(w-394,h-140),Vector2(102,76))
	place("beat",Vector2(w-508,h-140),Vector2(102,76))
	place("menu",Vector2(w-80,0),Vector2(80,60))
	place("view",Vector2(w-224,0),Vector2(132,60))
	place("actions",Vector2(w-330,0),Vector2(94,60))
	var extras := ["phone","tie","shrug","dance","sneeze","fake","mic","voice","sing","monitor"]
	for i in range(extras.size()):
		place(extras[i],Vector2(w-570+(i%5)*114,76+floori(i/5.0)*64),Vector2(106,56))
	previous_size = view

func place(id: String, at: Vector2, dimensions: Vector2) -> void:
	buttons[id]["node"].position = at
	buttons[id]["node"].size = dimensions

func _process(_delta: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.ui):
		return
	if get_viewport().get_visible_rect().size!=previous_size:
		reset_touches()
		_layout()
	var active: bool = game.started and not game.finished and not game.paused and not game.player.out_of_round
	set_active(active)
	# The mobile HUD replaces keyboard hints; the original state stays intact for rules/tests.
	game.ui._hud.hide()
	if not active:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var state: Dictionary = game.ui._state
	status.text = "血量 %d   积分 %d   福利券 %d/3\n空袋 %d   纸板 %d" % [game.player.health,game.score,game.bag,game.decoy_charges,game.cardboard_charges]
	timer.text = "%02d:%02d" % [int(ceilf(game.remaining))/60,int(ceilf(game.remaining))%60]
	buttons["view"]["label"].text = "切第三人称" if game.player.first_person else "切第一人称"
	buttons["decoy"]["label"].text = "空福袋 %d" % int(ceilf(game.decoy_cooldown)) if game.decoy_cooldown>0.0 else "空福袋"
	buttons["cardboard"]["label"].text = "纸板 %d" % int(ceilf(game.cardboard_cooldown)) if game.cardboard_cooldown>0.0 else "纸板同事"
	progress.value = game.interaction_progress/game.INTERACTION_SECONDS*100.0
	progress.visible = game.interaction_progress>0.0
	hint.text = "靠近柜台按住交互，或在人群中混一混"
	if not game.nearby.is_empty():
		hint.text = "按住交互："+str(game.nearby.get("label",game.nearby.get("name","领取 / 兑奖 / 拾取")))
	if game.singing.near_stage():
		var task_wait: float = float(state.get("song_cooldown",0.0))
		var phase_value: float = fmod(game.elapsed,1.0)
		var beat_ready: bool = phase_value<0.22 or phase_value>0.78
		hint.text = "任务冷却 %d 秒" % int(ceilf(task_wait)) if task_wait>0.0 else ("● 现在点跟拍！" if beat_ready else "○ 等下一拍")
		var task_progress: float = float(state.get("song_progress",0.0))
		if task_wait<=0.0:
			hint.text += "   %d / 4 拍" % int(roundf(task_progress*4.0))
		if game.interaction_progress<=0.0 and task_progress>0.0:
			progress.visible = true
			progress.value = task_progress*100.0
	event_label.text = "领导发言：点鼓掌，原地完成 2 秒得 1 分" if game.public_events.active else "右侧空白处滑动转向 · 左侧摇杆移动"
	event_label.add_theme_color_override("font_color",Art.YELLOW)
	if game.player.exposed_time>0.0:
		event_label.text="露馅！剩 %d 秒 · 红色状态可见，小心 AI 围攻" % int(ceilf(game.player.exposed_time))
		event_label.add_theme_color_override("font_color",Color("ff6754"))
	elif game.player.suspicion>0.0:
		event_label.text="被观察 · 怀疑 %d%% · 做正常动作或躲开视线" % int(ceilf(game.player.suspicion))
	elif game.player.exposure_grace>0.0:
		event_label.text="伪装恢复 · 趁现在换条路线"
	notice.text = game.ui._notice_label.text if game.ui._notice.visible else ""
	buttons["mic"]["label"].text = "关麦" if game.singing.microphone_enabled else "开麦"
	buttons["voice"]["label"].text = "音色："+game.singing.PRESETS[game.singing.preset]
	buttons["monitor"]["label"].text = "关闭试听" if game.singing.monitor else "耳机试听"
	for id in buttons:
		var button: Dictionary = buttons[id]
		if button["extra"]:
			button["node"].visible = actions_open and not (game.has_meta("network_match") and id in ["mic","voice","sing","monitor"])

func set_active(active: bool) -> void:
	if surface.visible and not active:
		reset_touches()
	surface.visible = active
	joystick.set_process_input(active)

func reset_touches() -> void:
	for id in owners.values():
		if buttons.has(id) and not str(buttons[id]["hold"]).is_empty():
			Input.action_release(buttons[id]["hold"])
	owners.clear()
	look_finger = -1
	if is_instance_valid(joystick) and is_instance_valid(joystick._tip):
		joystick._reset()
	for button in buttons.values():
		button["node"].modulate = Color.WHITE

func _input(event: InputEvent) -> void:
	if not is_instance_valid(surface) or not surface.visible:
		return
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			_release(event.index)
			return
		for id in buttons:
			var item: Dictionary = buttons[id]
			if item["node"].visible and item["node"].get_global_rect().has_point(event.position):
				if not owners.values().has(id):
					owners[event.index] = id
					item["node"].modulate = Art.YELLOW
					if id=="actions":
						actions_open = not actions_open
					elif not str(item["hold"]).is_empty():
						Input.action_press(item["hold"])
					else:
						press_key(item["key"])
				get_viewport().set_input_as_handled()
				return
		if look_finger<0 and event.position.x>surface.position.x+surface.size.x*0.32 and event.position.y>surface.position.y+72:
			look_finger = event.index
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index==look_finger:
			game.player.look(event.relative*1.6)
			get_viewport().set_input_as_handled()
		elif owners.has(event.index):
			var id: String = owners[event.index]
			if not buttons[id]["node"].get_global_rect().grow(24).has_point(event.position):
				_release(event.index)
			get_viewport().set_input_as_handled()

func _release(index: int) -> void:
	if index==look_finger:
		look_finger = -1
	if owners.has(index):
		var item: Dictionary = buttons[owners[index]]
		if not str(item["hold"]).is_empty():
			Input.action_release(item["hold"])
		item["node"].modulate = Color.WHITE
		owners.erase(index)

func press_key(key: int) -> void:
	if key==KEY_F8 and OS.has_feature("android") and not game.has_meta("network_match"):
		if "android.permission.RECORD_AUDIO" not in OS.get_granted_permissions():
			OS.request_permission("android.permission.RECORD_AUDIO")
			game.ui.show_notice("允许麦克风后，再点一次开麦；也可以继续跟拍。",4.0)
			return
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	game._unhandled_input(event)

func _exit_tree() -> void:
	reset_touches()
