extends Node
## ENet room owns the connection; Match owns server-authoritative gameplay.
const MatchScript = preload("res://scripts/network_game.gd")
const Profile = preload("res://scripts/local_profile.gd")
const Skins = preload("res://scripts/skin_catalog.gd")
const Maps = preload("res://scripts/map_catalog.gd")
const Art = preload("res://scripts/ui_style.gd")
const Main = preload("res://scripts/main.gd")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and OS.has_feature("android") and phase != "playing":
		close_connection() if phase!="menu" else back_to_offline()
const PROTOCOL: String = "bywy-0.7.2-1"
const DEFAULT_PORT: int = 28770
const MAX_PLAYERS: int = 8
var peer: ENetMultiplayerPeer
var members: Dictionary = {}
var phase: String = "menu"
var config: Dictionary = {}
var match_game
var status: String = "同一局域网内，房主开房，其他人输入房主 IP 加入。"
var connection_age: float = 0.0
var pending_hello: Dictionary = {}
var load_ready: Dictionary = {}
var snapshot_bytes: int = 0
var snapshot_raw_bytes: int = 0
var snapshot_max_bytes: int = 0
var large_snapshots: int = 0
var snapshots_sent: int = 0
var snapshots_received: int = 0
var packets_received: int = 0
var rejected_inputs: int = 0
var test_driver = null
var _canvas: CanvasLayer
var _screen: Control
var _status: Label
var _connection_info: Label
var _roster: Label
var _nick: LineEdit
var _address: LineEdit
var _port: SpinBox
var _map: OptionButton
var _duration: OptionButton
var _skin: OptionButton
var _view: CheckButton
var _host: Button
var _join: Button
var _ready_button: Button
var _start: Button
var _leave: Button

func _ready() -> void:
	if OS.has_feature("android"):
		get_tree().quit_on_go_back=false
	config={"map":Main.preferred_map,"duration":Main.preferred_duration,"mode":Main.preferred_mode,"skin":Skins.selected_id}
	_build_ui()
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_connection_failed)
	multiplayer.server_disconnected.connect(_server_disconnected)
	_refresh()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--net-map=") and Maps.valid(arg.trim_prefix("--net-map=")):
			config["map"]=arg.trim_prefix("--net-map=")
		elif arg.begins_with("--net-nick="):
			_nick.text=arg.trim_prefix("--net-nick=").left(12)
		elif arg=="--net-practice":
			config["mode"]="practice"
		elif arg.begins_with("--net-skin=") and Skins.valid(arg.trim_prefix("--net-skin=")):
			config["skin"]=arg.trim_prefix("--net-skin=")
	if _map != null:
		_map.select(Maps.IDS.find(config["map"]))
		_skin.select(Skins.IDS.find(config["skin"]))
	call_deferred("_command_line_start")

func _command_line_start() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--net-host="):
			host_room(int(arg.trim_prefix("--net-host=")))
		elif arg.begins_with("--net-join="):
			var endpoint: PackedStringArray=arg.trim_prefix("--net-join=").split(",")
			join_room(endpoint[0],int(endpoint[1]) if endpoint.size()>1 else DEFAULT_PORT)
		elif arg.begins_with("--net-test="):
			# This driver runs only when explicitly requested; ordinary rooms have no test actions.
			var script=load("res://验证/network_probe.gd")
			if script != null:
				test_driver=script.new()
				test_driver.room=self
				test_driver.output_dir=arg.trim_prefix("--net-test=")
				add_child(test_driver)

func _process(delta: float) -> void:
	if phase=="connecting":
		connection_age+=delta
		if connection_age>8.0:
			close_connection("连接超时：核对房主 IP、端口和两台电脑的网络。")
	elif phase=="loading":
		connection_age+=delta
		if connection_age>20.0:
			close_connection("场景加载超时，房间已关闭。可重新开房。")
	if is_host():
		for id in pending_hello.keys():
			pending_hello[id]=float(pending_hello[id])+delta
			if float(pending_hello[id])>5.0:
				peer.disconnect_peer(id)
				pending_hello.erase(id)

func is_host() -> bool:
	return peer != null and multiplayer.is_server()

func local_id() -> int:
	return multiplayer.get_unique_id() if peer != null else 0

func host_room(port_number: int=DEFAULT_PORT) -> Error:
	if phase!="menu" or port_number<1024 or port_number>65535:
		return ERR_INVALID_PARAMETER
	var nickname: String=_nick.text.strip_edges()
	if not Profile.validate_nickname(nickname).is_empty():
		set_status("请填写 2—12 字的员工昵称。")
		return ERR_INVALID_PARAMETER
	peer=ENetMultiplayerPeer.new()
	var error: Error=peer.create_server(port_number,MAX_PLAYERS-1,3)
	if error!=OK:
		peer=null
		set_status("开房失败：端口可能已被占用，换一个端口再试。")
		return error
	multiplayer.multiplayer_peer=peer
	Profile.session_nickname=nickname
	members={1:{"nickname":nickname,"ready":true}}
	phase="room"
	_port.value=port_number
	set_status("房间已建立 · UDP %d · %s"%[port_number,_local_addresses()])
	_refresh()
	return OK

func join_room(address: String, port_number: int=DEFAULT_PORT) -> Error:
	if phase!="menu" or port_number<1024 or port_number>65535 or address.strip_edges().is_empty() or address.length()>253:
		return ERR_INVALID_PARAMETER
	var nickname: String=_nick.text.strip_edges()
	if not Profile.validate_nickname(nickname).is_empty():
		set_status("请填写 2—12 字的员工昵称。")
		return ERR_INVALID_PARAMETER
	peer=ENetMultiplayerPeer.new()
	var error: Error=peer.create_client(address.strip_edges(),port_number,3)
	if error!=OK:
		peer=null
		set_status("无法创建连接，请检查地址和端口。")
		return error
	multiplayer.multiplayer_peer=peer
	Profile.session_nickname=nickname
	connection_age=0.0
	phase="connecting"
	_address.text=address.strip_edges()
	_port.value=port_number
	set_status("正在连接 %s:%d……"%[address,port_number])
	_refresh()
	return OK

func _connected() -> void:
	_hello.rpc_id(1,PROTOCOL,Profile.session_nickname)

func _connection_failed() -> void:
	close_connection("连接失败：房主未开房、地址不对，或 UDP 被防火墙阻挡。")

func _server_disconnected() -> void:
	close_connection("房主已离线，房间结束。可以重新加入或自己开房。")

func _peer_connected(id: int) -> void:
	if is_host():
		pending_hello[id]=0.0

@rpc("any_peer","call_remote","reliable",0)
func _hello(protocol: String, nickname: String) -> void:
	if not is_host():
		return
	var sender: int=multiplayer.get_remote_sender_id()
	if members.has(sender):
		return
	if protocol!=PROTOCOL or phase!="room" or members.size()>=MAX_PLAYERS or not Profile.validate_nickname(nickname).is_empty():
		_rejected.rpc_id(sender,"版本不一致、房间已满或比赛已经开始。请返回后重试。")
		return
	pending_hello.erase(sender)
	members[sender]={"nickname":nickname,"ready":false}
	_send_room_state()

@rpc("authority","call_remote","reliable",0)
func _rejected(reason: String) -> void:
	close_connection(reason)

func toggle_ready() -> void:
	if phase!="room" or is_host() or not members.has(local_id()):
		return
	_set_ready.rpc_id(1,not bool(members[local_id()]["ready"]))

@rpc("any_peer","call_remote","reliable",0)
func _set_ready(value: bool) -> void:
	var sender: int=multiplayer.get_remote_sender_id()
	if is_host() and phase=="room" and members.has(sender):
		members[sender]["ready"]=value
		_send_room_state()

func _send_room_state() -> void:
	_room_state.rpc(members,config)
	_refresh()

@rpc("authority","call_remote","reliable",0)
func _room_state(roster: Dictionary, settings: Dictionary) -> void:
	members=roster
	config=settings
	phase="room"
	set_status("已加入房间，准备后由房主开始。地图和全员外观由房主统一。")
	_refresh()

func start_match() -> bool:
	if not is_host() or phase!="room" or members.size()<2:
		set_status("至少需要 2 位真人，等待同事加入并准备。")
		return false
	for member in members.values():
		if not member["ready"]:
			set_status("还有同事没有准备。")
			return false
	load_ready={}
	_load_match.rpc(config,members)
	return true

@rpc("authority","call_local","reliable",0)
func _load_match(settings: Dictionary, roster: Dictionary) -> void:
	config=settings
	members=roster
	phase="loading"
	connection_age=0.0
	set_status("正在布置场景，等待所有同事加载……")
	_refresh()
	Main.preferred_map=config["map"]
	Main.preferred_duration=float(config["duration"])
	Main.preferred_mode=config["mode"]
	Skins.select(config["skin"])
	Main.preferred_first_person=_view.button_pressed
	match_game=MatchScript.new()
	match_game.name="Match"
	match_game.room=self
	match_game.set_meta("network_match",true)
	add_child(match_game)

func notify_loaded() -> void:
	if is_host():
		_accept_loaded(1)
	else:
		_match_loaded.rpc_id(1)

@rpc("any_peer","call_remote","reliable",0)
func _match_loaded() -> void:
	if is_host():
		_accept_loaded(multiplayer.get_remote_sender_id())

func _accept_loaded(id: int) -> void:
	if phase!="loading" or not members.has(id):
		return
	load_ready[id]=true
	if load_ready.size()==members.size():
		_begin_match.rpc()

@rpc("authority","call_local","reliable",0)
func _begin_match() -> void:
	phase="playing"
	_screen.hide()
	match_game.begin_network_round()

@rpc("any_peer","call_remote","unreliable_ordered",1)
func _input_frame(sequence: int, move: Vector2, yaw: float, guard: bool, interact: bool) -> void:
	if is_host() and phase=="playing" and members.has(multiplayer.get_remote_sender_id()):
		packets_received+=1
		match_game.accept_input(multiplayer.get_remote_sender_id(),sequence,move,yaw,guard,interact)

@rpc("any_peer","call_remote","reliable",0)
func _action(sequence: int, action: String) -> void:
	if is_host() and phase=="playing" and members.has(multiplayer.get_remote_sender_id()):
		match_game.accept_action(multiplayer.get_remote_sender_id(),sequence,action)

func send_input(sequence: int, move: Vector2, yaw: float, guard: bool, interact: bool) -> void:
	if peer!=null and phase=="playing":
		_input_frame.rpc_id(1,sequence,move,yaw,guard,interact)

func send_action(sequence: int, action: String) -> void:
	if peer!=null and phase=="playing":
		_action.rpc_id(1,sequence,action)

func send_notice(id: int, message: String, duration: float=3.0) -> void:
	if is_host() and id!=1 and members.has(id):
		_notice.rpc_id(id,message,duration)

func send_round_recap(payload: Dictionary) -> void:
	if is_host() and phase == "playing" and is_instance_valid(match_game) and match_game.finished:
		_round_recap.rpc(payload)

@rpc("authority","call_remote","reliable",0)
func _round_recap(payload: Dictionary) -> void:
	if phase == "playing" and is_instance_valid(match_game):
		match_game.receive_recap(payload)

@rpc("authority","call_remote","reliable",0)
func _notice(message: String, duration: float) -> void:
	if is_instance_valid(match_game):
		match_game.ui.show_notice(message,duration)

func send_snapshot(data: Dictionary) -> void:
	if not is_host():
		return
	var raw: PackedByteArray=var_to_bytes(data)
	var payload:=PackedByteArray()
	payload.resize(4)
	payload.encode_u32(0,raw.size())
	payload.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	snapshot_raw_bytes+=raw.size()
	snapshot_bytes+=payload.size()
	snapshot_max_bytes=maxi(snapshot_max_bytes,payload.size())
	snapshots_sent+=1
	if payload.size()<=1200:
		_snapshot.rpc(payload)
	else:
		# Bursts of loot must not turn a fragmented unreliable packet into missing state.
		large_snapshots+=1
		_large_snapshot.rpc(payload)

@rpc("authority","call_remote","unreliable_ordered",2)
func _snapshot(payload: PackedByteArray) -> void:
	_receive_payload(payload)

@rpc("authority","call_remote","reliable",2)
func _large_snapshot(payload: PackedByteArray) -> void:
	_receive_payload(payload)

func _receive_payload(payload: PackedByteArray) -> void:
	if phase=="playing" and is_instance_valid(match_game):
		if payload.size()<5 or payload.size()>32768:
			return
		var length: int=payload.decode_u32(0)
		if length<4 or length>262144:
			return
		var unpacked: PackedByteArray=payload.slice(4).decompress(length,FileAccess.COMPRESSION_ZSTD)
		if unpacked.size()!=length:
			return
		var data=bytes_to_var(unpacked)
		if data is Dictionary:
			snapshots_received+=1
			match_game.receive_snapshot(data)

func _peer_disconnected(id: int) -> void:
	pending_hello.erase(id)
	if not is_host() or not members.has(id):
		return
	if is_instance_valid(match_game):
		match_game.remove_human(id)
	members.erase(id)
	load_ready.erase(id)
	if phase=="room":
		_send_room_state()
	elif phase=="loading":
		close_connection("同事在加载时离线，请重新开房。")

func close_connection(message: String="已退出房间。") -> void:
	if peer!=null:
		peer.close()
		peer=null
	multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
	if is_instance_valid(match_game):
		match_game.queue_free()
	match_game=null
	members.clear()
	pending_hello.clear()
	load_ready.clear()
	phase="menu"
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	_screen.show()
	set_status(message)
	_refresh()

func back_to_offline() -> void:
	close_connection()
	Main.network_bootstrap_consumed=true
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func set_status(message: String) -> void:
	status=message
	if is_instance_valid(_status):
		_status.text=message

func _local_addresses() -> String:
	var addresses: PackedStringArray=[]
	for address in IP.get_local_addresses():
		if address.contains(".") and not address.begins_with("127.") and not address.begins_with("169.254."):
			addresses.append(address)
	return "房主 IP："+", ".join(addresses) if not addresses.is_empty() else "本机测试地址 127.0.0.1"

func _settings_changed(_value: int=0) -> void:
	if phase=="menu" or is_host() and phase=="room":
		config["map"]=Maps.IDS[_map.selected]
		config["duration"]=[180.0,300.0,480.0][_duration.selected]
		config["skin"]=Skins.IDS[_skin.selected]
		if is_host():
			for id in members:
				members[id]["ready"]=id==1
			_send_room_state()

func _refresh() -> void:
	if not is_instance_valid(_screen):
		return
	var connected: bool=phase!="menu"
	_connection_info.text=("%s · UDP %d"%[_local_addresses(),int(_port.value)]) if is_host() else ("房主地址 %s:%d"%[_address.text,int(_port.value)] if connected else "同机测试填 127.0.0.1；两台电脑联机，请填写房主显示的局域网 IP。")
	_nick.editable=not connected
	_address.editable=not connected
	_port.editable=not connected
	_host.disabled=connected
	_join.disabled=connected
	_start.disabled=not is_host() or phase!="room"
	_ready_button.disabled=not connected or is_host() or phase!="room"
	_ready_button.text="取消准备" if members.has(local_id()) and members[local_id()]["ready"] and not is_host() else "我准备好了"
	_leave.text="离开房间" if connected else "返回大厅"
	_map.disabled=connected and not is_host() or phase=="loading"
	_duration.disabled=_map.disabled
	_skin.disabled=_map.disabled
	_map.select(Maps.IDS.find(config["map"]))
	_duration.select([180.0,300.0,480.0].find(float(config["duration"])))
	_skin.select(Skins.IDS.find(config["skin"]))
	var lines: PackedStringArray=[]
	for id in members:
		lines.append("%s  %s%s"%[members[id]["nickname"],"房主" if id==1 else ("已准备" if members[id]["ready"] else "等待准备")," · 你" if id==local_id() else ""])
	_roster.text="同事名单  %d / %d\n\n%s"%[members.size(),MAX_PLAYERS,"\n\n".join(lines)]

func _build_ui() -> void:
	_canvas=CanvasLayer.new()
	_canvas.layer=10
	add_child(_canvas)
	_screen=Control.new()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.add_child(_screen)
	var bg:=ColorRect.new()
	bg.color=Color("182c30")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(bg)
	var center:=CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(center)
	var panel:=PanelContainer.new()
	panel.custom_minimum_size=Vector2(940,550)
	panel.add_theme_stylebox_override("panel",Art.box(Art.PAPER,6,24))
	center.add_child(panel)
	var rows:=VBoxContainer.new()
	rows.add_theme_constant_override("separation",12)
	panel.add_child(rows)
	_label(rows,"同事拼桌局",32)
	_label(rows,"2—8 位真人 + 20 位 AI · 全员同款外观 · V 切换视角",16)
	_connection_info=_label(rows,"",14)
	_connection_info.custom_minimum_size=Vector2(860,22)
	_connection_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var body:=HBoxContainer.new()
	body.add_theme_constant_override("separation",28)
	rows.add_child(body)
	var fields:=VBoxContainer.new()
	fields.custom_minimum_size.x=490
	fields.add_theme_constant_override("separation",10)
	body.add_child(fields)
	_nick=LineEdit.new()
	_nick.name="NetworkNickname"
	_nick.text=Profile.session_nickname if not Profile.session_nickname.is_empty() else "临时同事"
	_nick.max_length=12
	_nick.placeholder_text="员工昵称（2—12 字）"
	_style_edit(_nick)
	fields.add_child(_nick)
	var endpoint:=HBoxContainer.new()
	fields.add_child(endpoint)
	_address=LineEdit.new()
	_address.name="NetworkAddress"
	_address.text="127.0.0.1"
	_address.placeholder_text="房主 IP，例如 192.168.1.10"
	_address.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_style_edit(_address)
	endpoint.add_child(_address)
	_port=SpinBox.new()
	_port.name="NetworkPort"
	_port.min_value=1024
	_port.max_value=65535
	_port.value=DEFAULT_PORT
	_port.custom_minimum_size.x=112
	endpoint.add_child(_port)
	var settings:=HBoxContainer.new()
	fields.add_child(settings)
	_map=_option(settings,"地图",Maps.IDS.map(func(id):return Maps.info(id)["name"]))
	_duration=_option(settings,"时长",["3 分钟","5 分钟","8 分钟"])
	_skin=_option(settings,"全员外观",Skins.IDS.map(func(id):return Skins.info(id)["name"]))
	_view=CheckButton.new()
	_view.text="我用第一人称开局（对局中随时按 V）"
	_view.button_pressed=Main.preferred_first_person
	_view.add_theme_color_override("font_color",Art.INK)
	fields.add_child(_view)
	var buttons:=HBoxContainer.new()
	fields.add_child(buttons)
	_host=_button(buttons,"我来开房",func():host_room(int(_port.value)),true)
	_join=_button(buttons,"加入房间",func():join_room(_address.text,int(_port.value)))
	var actions:=HBoxContainer.new()
	fields.add_child(actions)
	_ready_button=_button(actions,"我准备好了",toggle_ready)
	_start=_button(actions,"房主开始",start_match,true)
	_roster=_label(body,"",17)
	_roster.custom_minimum_size=Vector2(305,280)
	_roster.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_status=_label(rows,status,16)
	_status.custom_minimum_size=Vector2(860,56)
	_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_label(rows,"联机时 Esc 只打开自己的菜单，比赛继续。先用 H 跟拍；实时语音尚未接入。",14)
	_leave=_button(rows,"返回大厅",func():close_connection() if phase!="menu" else back_to_offline())

func _label(parent: Node, text_value: String, font_size: int) -> Label:
	var label:=Label.new()
	label.text=text_value
	label.add_theme_font_override("font",Art.body_font())
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",Art.INK)
	parent.add_child(label)
	return label

func _button(parent: Node, title: String, action: Callable, primary: bool=false) -> Button:
	var button:=Button.new()
	button.text=title
	button.custom_minimum_size=Vector2(150,42)
	Art.set_button(button,primary)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _option(parent: Node, caption: String, values: Array) -> OptionButton:
	var column:=VBoxContainer.new()
	parent.add_child(column)
	_label(column,caption,14)
	var option:=OptionButton.new()
	for text_value in values:
		option.add_item(text_value)
	Art.set_button(option)
	column.add_child(option)
	option.item_selected.connect(_settings_changed)
	return option

func _style_edit(edit: LineEdit) -> void:
	edit.custom_minimum_size.y=38
	edit.add_theme_font_override("font",Art.body_font())
	edit.add_theme_color_override("font_color",Art.INK)
	edit.add_theme_stylebox_override("normal",Art.box(Color("fffdf3"),3,7,false))

func _exit_tree() -> void:
	if peer!=null:
		peer.close()
