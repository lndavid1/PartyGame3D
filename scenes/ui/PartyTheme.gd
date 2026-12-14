class_name PartyTheme
extends RefCounted

static var _cached_theme: Theme = null


static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()

	# System font with full Vietnamese diacritics support on Windows
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Arial", "Tahoma", "Noto Sans", "DejaVu Sans"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	t.default_font = font
	t.default_font_size = 16

	# PanelContainer style (bright semi-transparent party card)
	var panel_sb := _make_box(Color(0.08, 0.12, 0.22, 0.86), Color(1.0, 1.0, 1.0, 0.22), 2, 14, 14)
	t.set_stylebox("panel", "PanelContainer", panel_sb)

	# Button styles (Primary vibrant blue)
	var btn_normal := _make_box(Color("#2563EB"), Color("#60A5FA"), 2, 10, 10)
	var btn_hover := _make_box(Color("#3B82F6"), Color("#93C5FD"), 2, 10, 10)
	var btn_pressed := _make_box(Color("#1D4ED8"), Color("#BFDBFE"), 2, 10, 10)
	var btn_disabled := _make_box(Color(0.28, 0.32, 0.40, 0.72), Color(0.45, 0.50, 0.60, 0.5), 1, 10, 10)

	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("disabled", "Button", btn_disabled)
	t.set_stylebox("focus", "Button", btn_hover)

	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color("#E0F2FE"))
	t.set_color("font_disabled_color", "Button", Color(0.75, 0.78, 0.84, 0.75))

	# OptionButton inherits Button styles cleanly
	t.set_stylebox("normal", "OptionButton", btn_normal)
	t.set_stylebox("hover", "OptionButton", btn_hover)
	t.set_stylebox("pressed", "OptionButton", btn_pressed)
	t.set_stylebox("disabled", "OptionButton", btn_disabled)

	# LineEdit styles
	var input_normal := _make_box(Color(0.12, 0.17, 0.28, 0.95), Color("#60A5FA"), 2, 8, 8)
	var input_focus := _make_box(Color(0.15, 0.22, 0.36, 0.98), Color("#FACC15"), 2, 8, 8)
	var input_ro := _make_box(Color(0.10, 0.14, 0.22, 0.75), Color(1, 1, 1, 0.15), 1, 8, 8)
	t.set_stylebox("normal", "LineEdit", input_normal)
	t.set_stylebox("focus", "LineEdit", input_focus)
	t.set_stylebox("read_only", "LineEdit", input_ro)
	t.set_color("font_color", "LineEdit", Color.WHITE)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.68, 0.75, 0.88, 0.8))

	# Label default color
	t.set_color("font_color", "Label", Color.WHITE)

	_cached_theme = t
	return _cached_theme


static func style_button(btn: Button, bg: Color, hover_bg: Color, border: Color = Color(1, 1, 1, 0.3)) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 2, 10, 10))
	btn.add_theme_stylebox_override("hover", _make_box(hover_bg, Color.WHITE, 2, 10, 10))
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.18), Color.WHITE, 2, 10, 10))


static func _make_box(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = int(pad * 0.65)
	sb.content_margin_bottom = int(pad * 0.65)
	return sb
