class_name PartyTheme
extends RefCounted

const THEME_RES := preload("res://assets/ui/party_theme.tres")


static func get_theme() -> Theme:
	return THEME_RES


static func style_button(btn: Button, bg: Color, hover_bg: Color, border: Color = Color(1, 0.96, 0.82, 0.45)) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(bg, border, 2, 12, 12, 4))
	btn.add_theme_stylebox_override("hover", _make_box(hover_bg, Color.WHITE, 2, 12, 12, 5))
	btn.add_theme_stylebox_override("pressed", _make_box(bg.darkened(0.18), Color.WHITE, 2, 12, 12, 2))


static func _make_box(bg: Color, border: Color, border_w: int, radius: int, pad: int, shadow: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = int(pad * 0.65)
	sb.content_margin_bottom = int(pad * 0.65)
	sb.shadow_color = Color(0, 0, 0, 0.28)
	sb.shadow_size = shadow
	sb.shadow_offset = Vector2(0, 2)
	return sb
