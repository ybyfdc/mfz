extends Control
signal start_requested
signal map_selected(map_id: String)
signal duration_selected(seconds: float)
signal mode_selected(mode_id: String)
signal view_selected(first_person: bool)
signal switch_employee_requested
signal quit_requested
signal skin_selected(skin_id: String)
signal network_requested
const Art = preload("res://scripts/ui_style.gd")
const Maps = preload("res://scripts/map_catalog.gd")
const Stage = preload("res://scripts/lobby_scene.gd")
const MapCard = preload("res://scripts/lobby_map_card.gd")
const Skins = preload("res://scripts/skin_catalog.gd")
const DESIGN := Vector2(1280,720)
const CREAM := Color("fff2d6")
const SOFT := Color("bdcfc5")
var _layout: Control
var _preview: SubViewport
var _stage: Stage
var _start: Button
var _name_label: Label
var _profile_name: Label
var _profile_skin_name: Label
var _hero_skin_label: Label
var _skin_tag: Label
var _skin_buttons: Dictionary = {}
var _status_label: Label
var _rule_label: Label
var _mode_label: Label
var _tab_buttons: Dictionary = {}
var _map_buttons: Dictionary = {}
var _mode_buttons: Dictionary = {}
var _duration_buttons: Dictionary = {}
var _view_buttons: Dictionary = {}
var _panels: Dictionary = {}
var _settings_layer: Control
var _volume: HSlider
var _volume_label: Label
var _fullscreen: CheckButton
var _tab: String = "出发"
var _nickname: String = "临时同事"
var _selected_map: String = "banquet"
var _duration: float = 300.0
var _mode: String = "party"
var _first_person: bool = false
var _dragging: bool = false
var _elapsed: float = 0.0

func _ready() -> void:
	name="GameLobby"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	_layout=Control.new()
	_layout.name="LobbyLayout"
	_layout.size=DESIGN
	_layout.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_layout)
	_build_preview()
	_build_shading()
	_build_navigation()
	_build_match_panel()
	_build_profile_panel()
	_build_manual_panel()
	_build_right_panel()
	_build_employee_controls()
	_build_seats()
	_build_settings()
	resized.connect(_fit)
	visibility_changed.connect(_sync_preview)
	_fit()
	hide()

func configure(nickname: String, map_id: String, seconds: float, mode_id: String, first_person: bool, note: String = "") -> void:
	_nickname=nickname
	_selected_map=map_id
	_duration=seconds
	_mode=mode_id
	_first_person=first_person
	_name_label.text=nickname
	_name_label.tooltip_text=nickname
	_profile_name.text=nickname
	_status_label.text=note if not note.is_empty() else "福利候场区"
	_stage.set_map(map_id)
	for id in _map_buttons:
		_map_buttons[id].set_pressed_no_signal(id==map_id)
		_map_buttons[id].queue_redraw()
	_refresh_selection()
	refresh_skin()
	_show_tab("出发")

func show_lobby() -> void:
	show()
	_sync_preview()
	call_deferred("_focus_start")

func _focus_start() -> void:
	if is_inside_tree() and is_visible_in_tree() and is_instance_valid(_start) and _start.is_inside_tree():
		_start.grab_focus()

func close_lobby() -> void:
	_dragging=false
	_settings_layer.hide()
	hide()
	_sync_preview()

func _fit() -> void:
	if _layout==null:
		return
	var factor: float=minf(size.x/DESIGN.x,size.y/DESIGN.y)
	_layout.scale=Vector2.ONE*factor
	_layout.position=(size-DESIGN*factor)*0.5

func _build_preview() -> void:
	var container:=SubViewportContainer.new()
	container.name="LobbyPreview"
	container.position=Vector2.ZERO
	container.size=DESIGN
	container.stretch=true
	container.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_layout.add_child(container)
	_preview=SubViewport.new()
	_preview.size=Vector2i(1280,720)
	_preview.own_world_3d=true
	_preview.msaa_3d=Viewport.MSAA_2X
	container.add_child(_preview)
	_stage=Stage.new()
	_preview.add_child(_stage)

func _build_shading() -> void:
	var shade:=ColorRect.new()
	shade.size=DESIGN
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader:=Shader.new()
	shader.code="""shader_type canvas_item;
void fragment() {
	float sides = max(1.0-smoothstep(0.12,0.40,UV.x),smoothstep(0.68,0.96,UV.x));
	float bottom = smoothstep(0.74,1.0,UV.y);
	COLOR=vec4(vec3(0.045,0.09,0.10), max(sides*0.64,bottom*0.76));
}"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	shade.material=mat
	_layout.add_child(shade)
	var strip:=ColorRect.new()
	strip.position=Vector2(0,0)
	strip.size=Vector2(1280,78)
	strip.color=Color(0.05,0.10,0.11,0.87)
	strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_layout.add_child(strip)
	_label(_layout,"别演我呀",Vector2(30,19),Vector2(268,44),29,CREAM,true,true)
	_status_label=_label(_layout,"福利候场区",Vector2(32,91),Vector2(600,28),14,SOFT)

func _build_navigation() -> void:
	var x: float=354.0
	for title: String in ["出发","同事档案","玩法手册"]:
		var button:=_flat_button(_layout,title,Vector2(x,21),Vector2(130,38))
		button.name="Tab_"+title
		button.pressed.connect(_show_tab.bind(title))
		_tab_buttons[title]=button
		x+=140
	var offline:=_label(_layout,"离线试玩",Vector2(827,28),Vector2(104,28),13,Color("e4bf71"))
	offline.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_name_label=_label(_layout,_nickname,Vector2(955,25),Vector2(200,30),17,CREAM,true)
	_name_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var change:=_flat_button(_layout,"更换",Vector2(1171,24),Vector2(77,32))
	change.name="SwitchEmployee"
	change.pressed.connect(func() -> void: switch_employee_requested.emit())
	var settings:=_flat_button(_layout,"设置",Vector2(1157,91),Vector2(90,32))
	settings.name="LobbySettings"
	settings.pressed.connect(_open_settings)
	var network:=_button(_layout,"联机开房 / 加入",Vector2(960,593),Vector2(288,48),true)
	network.name="NetworkRoomButton"
	network.pressed.connect(func() -> void: network_requested.emit())

func _build_match_panel() -> void:
	var panel:=_panel(_layout,Vector2(32,129),Vector2(302,437),Color(0.055,0.11,0.12,0.91))
	panel.name="MatchSettings"
	_panels["出发"]=panel
	_label(panel,"工作安排",Vector2(16,13),Vector2(260,28),21,CREAM,true)
	for i in range(2):
		var mode_id: String="party" if i==0 else "practice"
		var button:=_flat_button(panel,"福利乱斗" if i==0 else "摸鱼练习",Vector2(16+i*136,53),Vector2(130,34))
		button.name="Mode_"+mode_id
		button.pressed.connect(_choose_mode.bind(mode_id))
		_mode_buttons[mode_id]=button
	var map_group:=ButtonGroup.new()
	map_group.allow_unpress=false
	for i in range(Maps.IDS.size()):
		var id: String=Maps.IDS[i]
		var info: Dictionary=Maps.info(id)
		var button:=MapCard.new()
		button.name="Map_"+id
		button.map_id=id
		button.position=Vector2(15,102+i*39)
		button.size=Vector2(272,36)
		button.toggle_mode=true
		button.button_group=map_group
		panel.add_child(button)
		_label(button,info["name"],Vector2(56,1),Vector2(208,21),15,Art.INK,true)
		_label(button,info["players"]+"推荐 · "+("紧凑场景" if id in Maps.SMALL_IDS else "宽阔场景"),Vector2(56,21),Vector2(208,13),10,Color("4b635e"))
		button.tooltip_text=info["tag"]+"\n"+info["route"]
		button.pressed.connect(_choose_map.bind(id))
		_map_buttons[id]=button
	_label(panel,"本局时长",Vector2(16,341),Vector2(100,22),13,SOFT)
	for i in range(3):
		var seconds: float=[180.0,300.0,480.0][i]
		var button:=_flat_button(panel,"%d 分钟" % int(seconds/60),Vector2(16+i*91,367),Vector2(84,30))
		button.name="Duration_%d"%int(seconds)
		button.pressed.connect(_choose_duration.bind(seconds))
		_duration_buttons[seconds]=button
	_label(panel,"开局视角",Vector2(16,407),Vector2(80,22),12,SOFT)
	for i in range(2):
		var fp: bool=i==1
		var button:=_flat_button(panel,"第一人称" if fp else "第三人称",Vector2(103+i*88,404),Vector2(84,27))
		button.name="View_first" if fp else "View_third"
		button.add_theme_font_size_override("font_size",12)
		button.pressed.connect(_choose_view.bind(fp))
		_view_buttons[fp]=button
	_start=_button(_layout,"开始游戏",Vector2(32,612),Vector2(302,62),true)
	_start.name="PrimaryAction"
	_start.add_theme_font_size_override("font_size",28)
	_start.pressed.connect(func() -> void: start_requested.emit())
	_label(_layout,"1 位真人 + 20 位 AI · 无需等待匹配",Vector2(34,582),Vector2(316,24),13,CREAM)
	_label(_layout,"准备好了，就去装个正常人。",Vector2(35,682),Vector2(310,22),12,SOFT)

func _build_profile_panel() -> void:
	var panel:=_panel(_layout,Vector2(32,129),Vector2(302,437),Color(0.055,0.11,0.12,0.94))
	_panels["同事档案"]=panel
	_label(panel,"员工衣柜",Vector2(18,15),Vector2(260,34),24,CREAM,true)
	_profile_name=_label(panel,_nickname,Vector2(18,67),Vector2(264,32),21,Art.YELLOW,true)
	_label(panel,"当前造型",Vector2(18,119),Vector2(260,24),13,SOFT)
	_profile_skin_name=_label(panel,"歪领带打工豆",Vector2(18,147),Vector2(260,34),24,CREAM,true)
	for i in range(Skins.IDS.size()):
		var skin_id: String=Skins.IDS[i]
		var button:=_flat_button(panel,Skins.info(skin_id)["name"],Vector2(18,200+i*54),Vector2(264,45))
		button.name="Skin_"+skin_id
		button.tooltip_text=Skins.info(skin_id)["tag"]
		button.pressed.connect(_choose_skin.bind(skin_id))
		_skin_buttons[skin_id]=button
	_skin_tag=_label(panel,"",Vector2(18,374),Vector2(264,50),12,SOFT)
	_skin_tag.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _build_manual_panel() -> void:
	var panel:=_panel(_layout,Vector2(32,129),Vector2(302,437),Color(0.055,0.11,0.12,0.94))
	_panels["玩法手册"]=panel
	_label(panel,"今天怎么摸鱼",Vector2(18,15),Vector2(267,34),23,CREAM,true)
	var text:=_label(panel,"领券兑奖争第一，血量归零失败\n淘汰扣分并掉落；散场看真相\n小心露馅！做动作降低怀疑\n\n左侧摇杆移动\n右侧空白处滑动转向\n点上方按钮切换两种视角\n按住交互：领券 / 兑奖 / 拾取\n踢一脚 · 按住护住\n空福袋与纸板同事制造误判\n动作菜单：手机、怪舞等\n广播时鼓掌2秒，积分+1\n\n金色圈内点「跟拍」完成任务\n单人可在动作菜单开麦演唱\n默认关麦；联机暂用跟拍",Vector2(18,67),Vector2(268,350),14,SOFT)
	text.name="LobbyManualText"
	text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _build_right_panel() -> void:
	var panel:=_panel(_layout,Vector2(960,141),Vector2(288,324),Color(0.055,0.11,0.12,0.85))
	_label(panel,"本局须知",Vector2(18,14),Vector2(250,27),20,CREAM,true)
	_mode_label=_label(panel,"福利乱斗",Vector2(18,58),Vector2(250,28),19,Art.YELLOW,true)
	_rule_label=_label(panel,"",Vector2(18,105),Vector2(252,200),16,SOFT)
	_rule_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var notice:=_panel(_layout,Vector2(960,483),Vector2(288,100),Color(0.12,0.18,0.18,0.82))
	_label(notice,"候场广播",Vector2(16,10),Vector2(250,23),13,Art.YELLOW,true)
	_label(notice,"工作可以摸，福利不能少。\n不要在领导讲话时踢同事。",Vector2(16,41),Vector2(253,50),15,CREAM)
	var quit:=_flat_button(_layout,"退出游戏",Vector2(1128,654),Vector2(120,31))
	quit.name="LobbyQuit"
	quit.pressed.connect(func() -> void: quit_requested.emit())
	_label(_layout,"本地大厅 · v%s"%ProjectSettings.get_setting("application/config/version","0.5.3"),Vector2(1000,687),Vector2(246,20),12,SOFT).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

func _build_employee_controls() -> void:
	var drag:=Control.new()
	drag.name="EmployeeRotateArea"
	drag.position=Vector2(355,112)
	drag.size=Vector2(585,413)
	drag.mouse_filter=Control.MOUSE_FILTER_STOP
	drag.mouse_default_cursor_shape=Control.CURSOR_DRAG
	drag.gui_input.connect(_drag_employee)
	_layout.add_child(drag)
	_panel(_layout,Vector2(514,525),Vector2(252,35),Color(0.06,0.12,0.13,0.82))
	_hero_skin_label=_label(_layout,"歪领带打工豆",Vector2(475,525),Vector2(330,33),24,CREAM,true,true)
	_hero_skin_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_label(_layout,"拖动角色区域旋转 · 点击下方试试演技",Vector2(424,562),Vector2(432,22),12,SOFT).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var labels: Array[String]=["看手机","整领带","怪舞"]
	var poses: Array[String]=["phone","tie","dance"]
	var wardrobe:=_flat_button(_layout,"换皮肤",Vector2(382,591),Vector2(98,29))
	wardrobe.name="OpenWardrobe"
	wardrobe.pressed.connect(_show_tab.bind("同事档案"))
	for i in range(3):
		var button:=_flat_button(_layout,labels[i],Vector2(488+i*104,591),Vector2(96,29))
		button.name="Preview_"+poses[i]
		button.pressed.connect(_stage.preview_pose.bind(poses[i]))
	var reset:=_flat_button(_layout,"转正",Vector2(846,591),Vector2(62,29))
	reset.name="ResetEmployeeRotation"
	reset.pressed.connect(_stage.reset_employee)

func _build_seats() -> void:
	for i in range(4):
		var panel:=_panel(_layout,Vector2(382+i*143,639),Vector2(132,48),Color(0.07,0.12,0.13,0.82))
		panel.name="LobbySeat_%d"%i
		_label(panel,"本人已就绪" if i==0 else "同场席位 %02d"%(i+1),Vector2(10,5),Vector2(112,22),13,Art.YELLOW if i==0 else SOFT,i==0)
		_label(panel,"离线试玩" if i==0 else "联机席位预留",Vector2(10,28),Vector2(112,16),10,SOFT)

func _build_settings() -> void:
	_settings_layer=Control.new()
	_settings_layer.name="LobbySettingsLayer"
	_settings_layer.size=DESIGN
	_settings_layer.mouse_filter=Control.MOUSE_FILTER_STOP
	_layout.add_child(_settings_layer)
	var dim:=ColorRect.new()
	dim.size=DESIGN
	dim.color=Color(0.03,0.07,0.08,0.85)
	_settings_layer.add_child(dim)
	var panel:=_panel(_settings_layer,Vector2(374,163),Vector2(532,394),Art.PAPER)
	_label(panel,"候场设置",Vector2(24,20),Vector2(420,42),29,Art.INK,true,true)
	_volume_label=_label(panel,"主音量",Vector2(24,92),Vector2(460,25),18,Art.INK,true)
	_volume=HSlider.new()
	_volume.name="MasterVolume"
	_volume.position=Vector2(24,137)
	_volume.size=Vector2(470,28)
	_volume.min_value=0.0
	_volume.max_value=1.0
	_volume.step=0.01
	_volume.value=clampf(db_to_linear(AudioServer.get_bus_volume_db(0)),0.0,1.0)
	panel.add_child(_volume)
	_volume.value_changed.connect(_set_volume)
	_set_volume(_volume.value)
	_fullscreen=CheckButton.new()
	_fullscreen.name="FullscreenToggle"
	_fullscreen.position=Vector2(24,184)
	_fullscreen.size=Vector2(470,42)
	_fullscreen.text="全屏显示"
	_fullscreen.add_theme_color_override("font_color",Art.INK)
	_fullscreen.button_pressed=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
	_fullscreen.toggled.connect(_toggle_fullscreen)
	panel.add_child(_fullscreen)
	_label(panel,"在动作菜单点开麦后，按住演唱。\n试听默认关闭，戴上耳机后再开启。",Vector2(24,249),Vector2(470,55),15,Color("52665f"))
	var close:=_button(panel,"回到大厅",Vector2(24,326),Vector2(470,46),true)
	close.name="CloseLobbySettings"
	close.pressed.connect(func() -> void: _settings_layer.hide(); _start.grab_focus())
	# Keep keyboard navigation inside the open settings panel.
	_volume.focus_next = _volume.get_path_to(_fullscreen)
	_volume.focus_previous = _volume.get_path_to(close)
	_fullscreen.focus_next = _fullscreen.get_path_to(close)
	_fullscreen.focus_previous = _fullscreen.get_path_to(_volume)
	close.focus_next = close.get_path_to(_volume)
	close.focus_previous = close.get_path_to(_fullscreen)
	var settings_controls: Array[Control] = [_volume, _fullscreen, close]
	for i in range(settings_controls.size()):
		var control: Control = settings_controls[i]
		control.focus_neighbor_top = control.get_path_to(settings_controls[(i + 2) % 3])
		control.focus_neighbor_bottom = control.get_path_to(settings_controls[(i + 1) % 3])
		control.focus_neighbor_left = NodePath(".")
		control.focus_neighbor_right = NodePath(".")
	_settings_layer.hide()

func _show_tab(title: String) -> void:
	_tab=title
	for key in _panels:
		_panels[key].visible=key==title
	for key in _tab_buttons:
		_tab_buttons[key].add_theme_color_override("font_color",Art.YELLOW if key==title else SOFT)
		_tab_buttons[key].add_theme_stylebox_override("normal",Art.box(Color(0.1,0.16,0.17,0.8) if key==title else Color(0,0,0,0),0,4,false,Color(0,0,0,0)))

func _choose_map(id: String) -> void:
	if id==_selected_map:
		return
	_selected_map=id
	_stage.set_map(id)
	map_selected.emit(id)

func _choose_skin(id: String) -> void:
	if Skins.valid(id) and is_visible_in_tree() and not _settings_layer.visible:
		skin_selected.emit(id)

func refresh_skin() -> void:
	var info: Dictionary=Skins.info(Skins.selected_id)
	_stage.set_skin(Skins.selected_id)
	_profile_skin_name.text=info["name"]
	_hero_skin_label.text=info["name"]
	_skin_tag.text=info["tag"]+"\n全场同款 · 造型不影响属性"
	for id in _skin_buttons:
		_mark(_skin_buttons[id],id==Skins.selected_id)

func _choose_duration(seconds: float) -> void:
	_duration=seconds
	_refresh_selection()
	duration_selected.emit(seconds)

func _choose_mode(id: String) -> void:
	_mode=id
	_refresh_selection()
	mode_selected.emit(id)

func _choose_view(first: bool) -> void:
	_first_person=first
	_refresh_selection()
	view_selected.emit(first)

func _refresh_selection() -> void:
	for key in _duration_buttons:
		_mark(_duration_buttons[key],is_equal_approx(float(key),_duration))
	for key in _mode_buttons:
		_mark(_mode_buttons[key],key==_mode)
	for key in _view_buttons:
		_mark(_view_buttons[key],key==_first_person)
	_mode_label.text="摸鱼练习" if _mode=="practice" else "福利乱斗"
	_rule_label.text="领券、兑奖，积分最高者获胜。\n\n血量归零即失败，扣分并掉落随身物品。\n\n同事也会捣乱，留意身后。" if _mode=="party" else "AI 会照常领券、做动作和哼唱，但不会主动踢人。\n\n适合熟悉地图、交互和唱歌任务。\n\n玩家仍可练习踢击与护住。"

func _mark(button: Button, active: bool) -> void:
	button.add_theme_color_override("font_color",Art.INK if active else SOFT)
	button.add_theme_stylebox_override("normal",Art.box(Art.YELLOW if active else Color(0.10,0.17,0.18,0.85),2,4,false,Color(0,0,0,0)))

func _drag_employee(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		_dragging=event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_stage.rotate_employee(event.relative.x*0.012)
		accept_event()

func _open_settings() -> void:
	_settings_layer.show()
	_settings_layer.find_child("CloseLobbySettings",true,false).grab_focus()

func _set_volume(value: float) -> void:
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(value,0.00001)))
	_volume_label.text="主音量  %d%%"%int(round(value*100))

func _toggle_fullscreen(enabled: bool) -> void:
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED)

func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE and _settings_layer.visible:
		_settings_layer.hide()
		_start.grab_focus()
		get_viewport().set_input_as_handled()

func _sync_preview() -> void:
	if _preview==null:
		return
	var active: bool=is_visible_in_tree()
	_preview.render_target_update_mode=SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	set_process(active)
	if not active:
		_dragging=false

func _process(delta: float) -> void:
	_elapsed+=delta
	_stage.animate(delta)

func _panel(parent: Node, at: Vector2, dimensions: Vector2, color: Color) -> Panel:
	var panel:=Panel.new()
	panel.position=at
	panel.size=dimensions
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",Art.box(color,2,0,false,Color(0.63,0.73,0.67,0.22)))
	parent.add_child(panel)
	return panel

func _label(parent: Node,text: String,at: Vector2,dimensions: Vector2,font_size: int,color: Color,bold: bool=false,title: bool=false) -> Label:
	var label:=Label.new()
	label.text=text
	label.position=at
	label.size=dimensions
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",Art.title_font() if title else Art.body_font(bold))
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label

func _button(parent: Node,text: String,at: Vector2,dimensions: Vector2,primary: bool=false) -> Button:
	var button:=Button.new()
	button.text=text
	button.position=at
	button.size=dimensions
	Art.set_button(button,primary)
	button.add_theme_font_size_override("font_size",16)
	parent.add_child(button)
	return button

func _flat_button(parent: Node,text: String,at: Vector2,dimensions: Vector2) -> Button:
	var button:=_button(parent,text,at,dimensions)
	button.add_theme_stylebox_override("normal",Art.box(Color(0.10,0.17,0.18,0.85),2,4,false,Color(0,0,0,0)))
	button.add_theme_stylebox_override("hover",Art.box(Color("35514f"),2,4,false,Art.YELLOW))
	button.add_theme_stylebox_override("pressed",Art.box(Color("e6bd62"),2,4,false,Art.YELLOW))
	button.add_theme_color_override("font_color",SOFT)
	button.add_theme_color_override("font_hover_color",CREAM)
	return button

