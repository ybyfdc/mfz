extends Control
## A game title screen in the banquet hall, with a small local nickname entry.

signal login_submitted(nickname: String, remember: bool)
signal guest_requested
signal quit_requested

const Profile = preload("res://scripts/local_profile.gd")
const Employee = preload("res://scripts/character_visual.gd")
const Venue = preload("res://scripts/world_builder.gd")
const Art = preload("res://scripts/ui_style.gd")
const Skins = preload("res://scripts/skin_catalog.gd")
const DESIGN_SIZE := Vector2(1280, 720)

var _layout: Control
var _nickname: LineEdit
var _remember: CheckBox
var _submit: Button
var _guest: Button
var _shuffle: Button
var _message: Label
var _counter: Label
var _preview: SubViewport
var _cast: Array[Node3D] = []
var _all_employees: Array[Node3D] = []
var _cast_yaw: Array[float] = []
var _clock: float = 0.0
var _name_index: int = 0

func _ready() -> void:
	name = "EmployeeLogin"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var fonts := Theme.new()
	fonts.default_font = Art.body_font()
	fonts.default_font_size = 18
	theme = fonts
	var background := ColorRect.new()
	background.color = Color("213238")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	_layout = Control.new()
	_layout.name = "LoginLayout"
	_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout.size = DESIGN_SIZE
	add_child(_layout)
	_build_cast()
	_build_title()
	_build_form()
	resized.connect(_fit_layout)
	_fit_layout()
	_name_index = randi_range(0, 6)
	visibility_changed.connect(_sync_preview)
	_on_name_changed("")

func show_entry(nickname: String, remember: bool) -> void:
	_nickname.text = nickname
	_remember.button_pressed = remember
	_on_name_changed(nickname)
	show()
	_sync_preview()
	call_deferred("_focus_nickname")
	_nickname.caret_column = nickname.length()

func _focus_nickname() -> void:
	if OS.has_feature("android") or "--mobile-preview" in OS.get_cmdline_user_args():
		return
	if is_inside_tree() and is_visible_in_tree() and is_instance_valid(_nickname) and _nickname.is_inside_tree():
		_nickname.grab_focus()

func hide_entry() -> void:
	hide()
	_sync_preview()

func refresh_skin() -> void:
	for employee in _all_employees:
		employee.set_skin(Skins.selected_id)

func show_error(message: String) -> void:
	_message.text = message
	_message.add_theme_color_override("font_color", Color("ffd16d"))

func _fit_layout() -> void:
	if not is_instance_valid(_layout):
		return
	var factor := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_layout.scale = Vector2.ONE * factor
	_layout.position = (size - DESIGN_SIZE * factor) * 0.5

func _build_cast() -> void:
	var container := SubViewportContainer.new()
	container.name = "BanquetTitleScene"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.size = DESIGN_SIZE
	_layout.add_child(container)
	_preview = SubViewport.new()
	_preview.name = "TitleSceneViewport"
	_preview.size = Vector2i(1280, 720)
	_preview.own_world_3d = true
	_preview.msaa_3d = Viewport.MSAA_4X
	container.add_child(_preview)
	var stage := Node3D.new()
	_preview.add_child(stage)
	Venue.new().build(stage)
	var camera := Camera3D.new()
	camera.fov = 49.0
	camera.position = Vector3(2.6, 2.45, 11.0)
	stage.add_child(camera)
	camera.look_at(Vector3(-1.0, 1.05, 6.3))
	camera.make_current()
	var positions: Array[Vector3] = [Vector3(-0.4, 0, 7.2), Vector3(1.0, 0, 6.6), Vector3(1.1, 0, 2.8)]
	for i in range(3):
		var employee := Employee.new()
		stage.add_child(employee)
		employee.position = positions[i]
		employee.scale = Vector3.ONE * (1.07 if i == 0 else 1.0)
		var toward := camera.position - employee.position
		var yaw := atan2(-toward.x, -toward.z)
		employee.rotation.y = yaw
		employee.set_pose("carry" if i == 0 else ("clap" if i == 1 else "idle"))
		employee.set_carry_count(1 if i == 0 else 0)
		_cast.append(employee)
		_all_employees.append(employee)
		_cast_yaw.append(yaw)
	for spot: Vector3 in [Vector3(-8.8, 0, -1.5), Vector3(0, 0, -8.5), Vector3(8.8, 0, -1.5), Vector3(-1.0, 0, -1.5)]:
		var colleague := Employee.new()
		stage.add_child(colleague)
		_all_employees.append(colleague)
		colleague.position = spot
		colleague.rotation.y = PI * 0.7
	var shade := ColorRect.new()
	shade.size = DESIGN_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
void fragment() {
	float left = 1.0 - smoothstep(0.22, 0.65, UV.x);
	float edge = smoothstep(0.7, 1.0, UV.y) * 0.24;
	COLOR = vec4(vec3(0.06, 0.11, 0.12), max(left * 0.85, edge));
}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	shade.material = material
	_layout.add_child(shade)

func _build_title() -> void:
	var logo := _label("别演我呀", 80, Art.PAPER, true)
	logo.position = Vector2(48, 64)
	logo.size = Vector2(600, 120)
	logo.rotation = deg_to_rad(-3.0)
	logo.add_theme_constant_override("outline_size", 12)
	logo.add_theme_color_override("font_outline_color", Art.INK)
	logo.add_theme_color_override("font_shadow_color", Color("b34e3d"))
	logo.add_theme_constant_override("shadow_offset_x", 4)
	logo.add_theme_constant_override("shadow_offset_y", 7)
	_layout.add_child(logo)
	var subtitle := PanelContainer.new()
	subtitle.position = Vector2(61, 194)
	subtitle.size = Vector2(276, 43)
	subtitle.rotation = deg_to_rad(-3.0)
	subtitle.add_theme_stylebox_override("panel", Art.box(Art.ORANGE, 2, 6))
	_layout.add_child(subtitle)
	var tagline := _label("年终奖争夺战", 25, Art.INK, true)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.add_theme_constant_override("outline_size", 0)
	subtitle.add_child(tagline)
	var close := Button.new()
	close.name = "ExitGame"
	close.text = "×"
	close.tooltip_text = "退出游戏"
	close.position = Vector2(1184, 30)
	close.size = Vector2(52, 48)
	close.add_theme_font_size_override("font_size", 26)
	Art.set_button(close)
	close.pressed.connect(func() -> void: quit_requested.emit())
	_layout.add_child(close)
	var version := _label("离线试玩 · 0.4.0", 14, Art.PAPER)
	version.position = Vector2(1050, 675)
	version.size = Vector2(182, 24)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_layout.add_child(version)

func _build_form() -> void:
	var form := PanelContainer.new()
	form.name = "LoginCard"
	form.position = Vector2(60, 307)
	form.size = Vector2(393, 328)
	form.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_layout.add_child(form)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	form.add_child(column)
	var name_row := HBoxContainer.new()
	column.add_child(name_row)
	var caption := _label("员工昵称", 22, Art.PAPER)
	caption.add_theme_font_override("font", Art.body_font(true))
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(caption)
	_shuffle = Button.new()
	_shuffle.name = "ShuffleNickname"
	_shuffle.text = "换一个"
	_shuffle.tooltip_text = "随机取个昵称"
	_shuffle.add_theme_font_size_override("font_size", 15)
	_shuffle.custom_minimum_size = Vector2(83, 35)
	Art.set_button(_shuffle)
	_shuffle.pressed.connect(_shuffle_name)
	name_row.add_child(_shuffle)
	_space(column, 9)
	_nickname = LineEdit.new()
	_nickname.name = "NicknameInput"
	_nickname.placeholder_text = "你叫什么？"
	_nickname.max_length = 12
	_nickname.keep_editing_on_text_submit = true
	_nickname.custom_minimum_size.y = 58
	_nickname.add_theme_font_override("font", Art.body_font(true))
	_nickname.add_theme_font_size_override("font_size", 22)
	_nickname.add_theme_color_override("font_color", Art.INK)
	_nickname.add_theme_color_override("font_placeholder_color", Color("747e75"))
	_nickname.add_theme_color_override("caret_color", Art.INK)
	_nickname.add_theme_color_override("selection_color", Art.YELLOW)
	_nickname.add_theme_stylebox_override("normal", Art.box(Art.PAPER, 3, 14))
	_nickname.add_theme_stylebox_override("focus", Art.box(Art.PAPER, 3, 14, true, Art.YELLOW))
	_nickname.text_changed.connect(_on_name_changed)
	_nickname.text_submitted.connect(func(_text: String) -> void: _attempt_submit())
	column.add_child(_nickname)
	_space(column, 7)
	var helper := HBoxContainer.new()
	column.add_child(helper)
	_message = _label("2～12 个字", 14, Color("d3dfce"))
	_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	helper.add_child(_message)
	_counter = _label("0 / 12", 14, Color("d3dfce"))
	helper.add_child(_counter)
	_space(column, 10)
	_remember = CheckBox.new()
	_remember.name = "RememberNickname"
	_remember.text = "记住昵称"
	_remember.button_pressed = true
	_remember.custom_minimum_size.y = 30
	_remember.add_theme_font_size_override("font_size", 17)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_remember.add_theme_color_override(color_name, Art.PAPER)
	_remember.add_theme_icon_override("checked", _check_icon(true))
	_remember.add_theme_icon_override("unchecked", _check_icon(false))
	column.add_child(_remember)
	_space(column, 14)
	_submit = Button.new()
	_submit.name = "EmployeeLoginAction"
	_submit.text = "进入年会  →"
	_submit.custom_minimum_size.y = 63
	_submit.add_theme_font_size_override("font_size", 25)
	Art.set_button(_submit, true)
	_submit.pressed.connect(_attempt_submit)
	column.add_child(_submit)
	_space(column, 13)
	_guest = Button.new()
	_guest.name = "GuestEntry"
	_guest.text = "先用临时昵称玩"
	_guest.custom_minimum_size.y = 36
	_guest.add_theme_font_size_override("font_size", 17)
	_guest.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style_name in ["normal", "hover", "pressed"]:
		_guest.add_theme_stylebox_override(style_name, StyleBoxEmpty.new())
	_guest.add_theme_stylebox_override("focus", Art.box(Color(0, 0, 0, 0), 2, 0, false, Art.YELLOW))
	for color_name in ["font_color", "font_pressed_color", "font_focus_color"]:
		_guest.add_theme_color_override(color_name, Art.PAPER)
	_guest.add_theme_color_override("font_hover_color", Art.YELLOW)
	_guest.pressed.connect(func() -> void: guest_requested.emit())
	column.add_child(_guest)

func _on_name_changed(value: String) -> void:
	var nickname := value.strip_edges()
	var error := Profile.validate_nickname(nickname)
	_submit.disabled = not error.is_empty()
	_counter.text = "%d / 12" % value.length()
	_message.text = "2～12 个字" if nickname.is_empty() or error.is_empty() else error
	_message.add_theme_color_override("font_color", Color("d3dfce") if nickname.is_empty() or error.is_empty() else Art.YELLOW)

func _attempt_submit() -> void:
	var nickname := _nickname.text.strip_edges()
	var error := Profile.validate_nickname(nickname)
	if not error.is_empty():
		show_error(error)
		return
	login_submitted.emit(nickname, _remember.button_pressed)

func _shuffle_name() -> void:
	var names := ["带薪摸鱼", "认真干饭", "福袋观察员", "茶歇小王", "低调拿奖", "隔壁同事", "会场路人"]
	_name_index = (_name_index + 1) % names.size()
	_nickname.text = names[_name_index]
	_on_name_changed(_nickname.text)
	_nickname.grab_focus()
	_nickname.caret_column = _nickname.text.length()

func _sync_preview() -> void:
	var showing := is_visible_in_tree()
	set_process(showing)
	if is_instance_valid(_preview):
		_preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS if showing else SubViewport.UPDATE_DISABLED

func _process(delta: float) -> void:
	_clock += minf(delta, 0.1)
	for i in range(_cast.size()):
		_cast[i].animate_motion(0.0, delta)
		if i == 0:
			_cast[i].rotation.y = _cast_yaw[i] + sin(_clock * 0.45) * 0.10

func _label(text: String, size: int, color: Color, title: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Art.title_font() if title else Art.body_font())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.08, 0.09, 0.75))
	label.add_theme_constant_override("outline_size", 4 if title else 2)
	return label

func _space(parent: Control, height: float) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(spacer)

func _check_icon(checked: bool) -> ImageTexture:
	var drawing := '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22"><rect x="2" y="2" width="18" height="18" rx="2" fill="%s" stroke="#242d30" stroke-width="3"/>' % ("#f7c454" if checked else "#fff2d6")
	if checked:
		drawing += '<path d="M6 11L9.5 14.5L16 7" fill="none" stroke="#242d30" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>'
	drawing += '</svg>'
	var picture := Image.new()
	picture.load_svg_from_string(drawing)
	return ImageTexture.create_from_image(picture)
