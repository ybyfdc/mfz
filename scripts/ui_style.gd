extends RefCounted
## Native game UI: warm paper, flat paint and hard ink outlines.

const INK := Color("242d30")
const PAPER := Color("fff2d6")
const ORANGE := Color("ee744d")
const YELLOW := Color("f7c454")
static var _body: Font
static var _bold: Font
static var _title: Font
static var _mobile_source: FontFile

static func body_font(bold: bool = false) -> Font:
	if OS.has_feature("android") or "--mobile-preview" in OS.get_cmdline_user_args():
		if _body == null:
			_mobile_source = load("res://assets/NotoSansSC.ttf")
			var regular := FontVariation.new()
			regular.base_font = _mobile_source
			regular.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):450.0}
			_body = regular
		if bold:
			if _bold == null:
				var variation := FontVariation.new()
				variation.base_font = _mobile_source
				variation.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):750.0}
				_bold = variation
			return _bold
		return _body
	if bold:
		if _bold == null:
			_bold = SystemFont.new()
			(_bold as SystemFont).font_names = PackedStringArray(["MiSans", "Noto Sans SC", "Microsoft YaHei", "sans-serif"])
			(_bold as SystemFont).font_weight = 750
		return _bold
	if _body == null:
		_body = SystemFont.new()
		(_body as SystemFont).font_names = PackedStringArray(["MiSans", "Noto Sans SC", "Microsoft YaHei", "sans-serif"])
		(_body as SystemFont).font_weight = 450
	return _body

static func title_font() -> Font:
	if OS.has_feature("android") or "--mobile-preview" in OS.get_cmdline_user_args():
		return body_font(true)
	if _title == null:
		_title = SystemFont.new()
		(_title as SystemFont).font_names = PackedStringArray(["华文琥珀", "STHupo", "Noto Sans SC Black", "Microsoft YaHei"])
		(_title as SystemFont).font_weight = 800
	return _title

static func box(fill: Color, radius: int = 3, padding: int = 12, shadow: bool = true, border: Color = INK) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	style.border_color = border
	style.set_border_width_all(3 if border.a > 0.0 else 0)
	if shadow:
		style.shadow_color = Color(0.06, 0.09, 0.10, 0.7)
		style.shadow_size = 0
		style.shadow_offset = Vector2(4, 5)
	return style

static func set_button(button: Button, primary: bool = false) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", body_font(true))
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_focus_color", INK)
	button.add_theme_color_override("font_disabled_color", Color("626c67"))
	button.add_theme_stylebox_override("normal", box(ORANGE if primary else PAPER))
	button.add_theme_stylebox_override("hover", box(Color("ff9563") if primary else Color("fffdf0")))
	button.add_theme_stylebox_override("pressed", box(YELLOW, 3, 12, false))
	button.add_theme_stylebox_override("disabled", box(Color("a7b4a8"), 3, 12, false))
	button.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), 3, 12, false, YELLOW))
