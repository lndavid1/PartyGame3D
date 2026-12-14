extends CanvasLayer

signal roll_pressed
signal overview_toggled
signal settings_pressed
signal branch_selected(tile_id: int)
signal chest_decision(buy: bool)
signal shop_action_selected(action_id: String)

var _root: Control
var _players_box: HBoxContainer
var _round_lbl: Label
var _cycle_lbl: Label
var _perf_panel: PanelContainer
var _perf_lbl: Label

var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_tween: Tween = null

var _toast_lbl: Label
var _toast_tween: Tween = null

var _roll_btn: Button
var _overview_btn: Button
var _turn_hint_lbl: Label

var _branch_panel: PanelContainer
var _branch_buttons_box: HBoxContainer
var _branch_hint_lbl: Label

var _chest_panel: PanelContainer
var _chest_msg_lbl: Label

var _shop_panel: PanelContainer
var _shop_heal_btn: Button
var _shop_dice_btn: Button

var _float_layer: Control


func _ready() -> void:
	layer = 20
	_build_ui()
	GraphicsSettings.settings_changed.connect(_sync_perf_visibility)
	_sync_perf_visibility()


func refresh_players(active_player_id: int) -> void:
	for c in _players_box.get_children():
		c.queue_free()

	for p in GameState.get_sorted_players():
		var pid := int(p["id"])
		var is_active := (pid == active_player_id)
		var col := GameState.get_player_color(int(p.get("color_index", 0)))
		var hat_info := GameState.get_hat_perk(int(p.get("hat_index", 0)))
		var hp := int(p.get("hp", 30))
		var max_hp := maxi(1, int(p.get("max_hp", 30)))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.18, 0.32, 0.94) if is_active else Color(0.05, 0.12, 0.22, 0.86)
		sb.border_color = Color("#FACC15") if is_active else col
		sb.set_border_width_all(4 if is_active else 2)
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		if is_active:
			sb.shadow_color = Color(0.98, 0.80, 0.16, 0.45)
			sb.shadow_size = 7
		card.add_theme_stylebox_override("panel", sb)
		_players_box.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		card.add_child(vb)

		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 6)
		vb.add_child(top_r)

		var sw := ColorRect.new()
		sw.color = col
		sw.custom_minimum_size = Vector2(12, 12)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_r.add_child(sw)

		var name_l := Label.new()
		name_l.text = str(p.get("name", "Player")) + (" [BOT]" if bool(p.get("is_bot", false)) else "")
		name_l.add_theme_font_size_override("font_size", 14)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(name_l)

		var hat_l := Label.new()
		hat_l.text = str(hat_info["name"])
		hat_l.add_theme_font_size_override("font_size", 11)
		hat_l.add_theme_color_override("font_color", Color("#FDE047"))
		top_r.add_child(hat_l)

		# Trophy + Coins row
		var stat_l := Label.new()
		stat_l.text = "🏆 Cúp: %d   •   🪙 Xu: %d" % [int(p.get("trophies", 0)), int(p.get("coins", 0))]
		stat_l.add_theme_font_size_override("font_size", 13)
		stat_l.add_theme_color_override("font_color", Color("#FEF08A"))
		vb.add_child(stat_l)

		# HP Bar (Green -> Yellow -> Red)
		var hp_row := HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 6)
		vb.add_child(hp_row)

		var bar := ProgressBar.new()
		bar.max_value = max_hp
		bar.value = hp
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var ratio := float(hp) / float(max_hp)
		var hp_col := Color("#22C55E") if ratio > 0.55 else (Color("#FACC15") if ratio > 0.28 else Color("#EF4444"))
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = hp_col
		fill_sb.set_corner_radius_all(5)
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(0.12, 0.16, 0.24, 0.9)
		bg_sb.set_corner_radius_all(5)
		bar.add_theme_stylebox_override("fill", fill_sb)
		bar.add_theme_stylebox_override("background", bg_sb)
		hp_row.add_child(bar)

		var hp_lbl := Label.new()
		hp_lbl.text = "%d/%d" % [hp, max_hp]
		hp_lbl.add_theme_font_size_override("font_size", 11)
		hp_row.add_child(hp_lbl)


func refresh_round_status(round_num: int, total_rounds: int, is_blood_moon: bool) -> void:
	_round_lbl.text = "VÒNG %d / %d" % [round_num, total_rounds]
	if is_blood_moon:
		_cycle_lbl.text = "🌙 ĐÊM HUYẾT NGUYỆT • Ô Xanh khóa • Sát thương x1.5 • Gặp nhau = Quick-Draw!"
		_cycle_lbl.add_theme_color_override("font_color", Color("#FCA5A5"))
	else:
		var rem := 4 - (round_num % 4)
		if rem == 4:
			rem = 0
		_cycle_lbl.text = "☀ Ban Ngày • Còn %d vòng tới Đêm Huyết Nguyệt" % rem
		_cycle_lbl.add_theme_color_override("font_color", Color("#7DD3FC"))


func set_roll_controls(can_roll: bool, turn_text: String) -> void:
	_roll_btn.disabled = not can_roll
	_turn_hint_lbl.text = turn_text


func set_overview_state(is_overview: bool) -> void:
	_overview_btn.text = "↩ Về Nhân Vật [TAB]" if is_overview else "🗺 Xem Bản Đồ [TAB]"


func show_banner(title_text: String, sub_text: String, accent: Color, duration: float = 2.0) -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_title.text = title_text
	_banner_title.add_theme_color_override("font_color", accent)
	_banner_sub.text = sub_text
	_banner_panel.visible = true
	_banner_panel.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.22)
	_banner_tween.tween_interval(duration)
	_banner_tween.tween_property(_banner_panel, "modulate:a", 0.0, 0.3)
	_banner_tween.tween_callback(func(): _banner_panel.visible = false)


func show_toast(msg: String, color: Color = Color("#FEF08A")) -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_lbl.text = msg
	_toast_lbl.add_theme_color_override("font_color", color)
	_toast_lbl.visible = true
	_toast_lbl.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.4)
	_toast_tween.tween_property(_toast_lbl, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func(): _toast_lbl.visible = false)


func show_floating_text(camera: Camera3D, world_pos: Vector3, text: String, color: Color) -> void:
	if camera == null or camera.is_position_behind(world_pos):
		return
	var screen_pos := camera.unproject_position(world_pos)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.12, 0.95))
	lbl.add_theme_constant_override("outline_size", 6)
	lbl.position = screen_pos - Vector2(60, 20)
	_float_layer.add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 65.0, 1.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.45).set_delay(0.70)
	tw.chain().tween_callback(lbl.queue_free)


func show_branch_prompt(options_info: Array[Dictionary], highlighted_idx: int) -> void:
	for c in _branch_buttons_box.get_children():
		c.queue_free()
	for i in range(options_info.size()):
		var info := options_info[i]
		var tid := int(info["tile_id"])
		var btn := Button.new()
		btn.text = "%s\nCách Rương Cúp: %d bước" % [str(info["label"]), int(info["dist"])]
		btn.custom_minimum_size = Vector2(215, 56)
		if i == highlighted_idx:
			PartyTheme.style_button(btn, Color("#EA580C"), Color("#F97316"), Color("#FEF08A"))
		else:
			PartyTheme.style_button(btn, Color("#1E3A5F"), Color("#2563EB"), Color(1, 1, 1, 0.3))
		btn.pressed.connect(func(): branch_selected.emit(tid))
		_branch_buttons_box.add_child(btn)
	_branch_panel.visible = true


func hide_branch_prompt() -> void:
	_branch_panel.visible = false


func show_chest_prompt(player_name: String, coins: int) -> void:
	_chest_msg_lbl.text = "%s đang có %d Xu.\nMở Rương Cúp (-20 Xu → +1 Cúp Vàng)?" % [player_name, coins]
	_chest_panel.visible = true


func hide_chest_prompt() -> void:
	_chest_panel.visible = false


func show_shop_prompt(coins: int, hp: int, max_hp: int) -> void:
	_shop_heal_btn.disabled = (coins < 5 or hp >= max_hp)
	_shop_dice_btn.disabled = (coins < 8)
	_shop_panel.visible = true


func hide_shop_prompt() -> void:
	_shop_panel.visible = false


func update_perf_stats(fps: int, draw_calls: int, prims: int, multimesh_count: int) -> void:
	if _perf_panel.visible:
		var q_name := GraphicsSettings.PRESET_NAMES[int(GraphicsSettings.quality_preset)]
		_perf_lbl.text = "FPS: %d | %s\nDraw Calls: %d | Tris: %d\nMultiMesh: %d" % [fps, q_name, draw_calls, prims, multimesh_count]


func _sync_perf_visibility() -> void:
	if _perf_panel != null:
		_perf_panel.visible = GraphicsSettings.show_fps_overlay


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = PartyTheme.get_theme()
	add_child(_root)

	_float_layer = Control.new()
	_float_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_float_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_float_layer)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_root.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# TOP ROW: 4 Player Cards + FPS Overlay
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	_players_box = HBoxContainer.new()
	_players_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_box.add_theme_constant_override("separation", 8)
	top_row.add_child(_players_box)

	_perf_panel = PanelContainer.new()
	_perf_panel.custom_minimum_size = Vector2(215, 0)
	top_row.add_child(_perf_panel)
	_perf_lbl = Label.new()
	_perf_lbl.text = "FPS: --"
	_perf_lbl.add_theme_font_size_override("font_size", 11)
	_perf_lbl.add_theme_color_override("font_color", Color("#86EFAC"))
	_perf_panel.add_child(_perf_lbl)

	# ROUND & CYCLE STATUS PILL
	var round_center := CenterContainer.new()
	round_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(round_center)

	var round_panel := PanelContainer.new()
	round_center.add_child(round_panel)
	var round_hb := HBoxContainer.new()
	round_hb.add_theme_constant_override("separation", 14)
	round_panel.add_child(round_hb)

	_round_lbl = Label.new()
	_round_lbl.text = "VÒNG 1 / 10"
	_round_lbl.add_theme_font_size_override("font_size", 16)
	_round_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	round_hb.add_child(_round_lbl)

	_cycle_lbl = Label.new()
	_cycle_lbl.text = "☀ Ban Ngày"
	_cycle_lbl.add_theme_font_size_override("font_size", 14)
	round_hb.add_child(_cycle_lbl)

	# TOAST MESSAGE
	_toast_lbl = Label.new()
	_toast_lbl.visible = false
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 18)
	_toast_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.10, 0.95))
	_toast_lbl.add_theme_constant_override("outline_size", 5)
	vbox.add_child(_toast_lbl)

	# MIDDLE SPACER
	var mid_sp := Control.new()
	mid_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(mid_sp)

	# BRANCH PROMPT (above bottom bar)
	var branch_center := CenterContainer.new()
	branch_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(branch_center)
	_branch_panel = PanelContainer.new()
	_branch_panel.visible = false
	branch_center.add_child(_branch_panel)
	var br_vb := VBoxContainer.new()
	br_vb.add_theme_constant_override("separation", 8)
	_branch_panel.add_child(br_vb)
	_branch_hint_lbl = Label.new()
	_branch_hint_lbl.text = "CHỌN NGÃ RẼ — Click nút / Mũi tên 3D hoặc bấm [A / D] + [SPACE]"
	_branch_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_branch_hint_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	br_vb.add_child(_branch_hint_lbl)
	_branch_buttons_box = HBoxContainer.new()
	_branch_buttons_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_branch_buttons_box.add_theme_constant_override("separation", 12)
	br_vb.add_child(_branch_buttons_box)

	# BOTTOM ACTION BAR
	var bot_panel := PanelContainer.new()
	vbox.add_child(bot_panel)
	var bot_hb := HBoxContainer.new()
	bot_hb.add_theme_constant_override("separation", 12)
	bot_panel.add_child(bot_hb)

	_overview_btn = Button.new()
	_overview_btn.text = "🗺 Xem Bản Đồ [TAB]"
	_overview_btn.custom_minimum_size = Vector2(185, 44)
	PartyTheme.style_button(_overview_btn, Color("#1E3A5F"), Color("#2563EB"))
	_overview_btn.pressed.connect(func(): overview_toggled.emit())
	bot_hb.add_child(_overview_btn)

	_turn_hint_lbl = Label.new()
	_turn_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_turn_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_hint_lbl.add_theme_font_size_override("font_size", 16)
	bot_hb.add_child(_turn_hint_lbl)

	_roll_btn = Button.new()
	_roll_btn.text = "🎲 TUNG XÚC XẮC [SPACE]"
	_roll_btn.custom_minimum_size = Vector2(245, 48)
	_roll_btn.add_theme_font_size_override("font_size", 17)
	PartyTheme.style_button(_roll_btn, Color("#EA580C"), Color("#F97316"), Color("#FEF08A"))
	_roll_btn.pressed.connect(func(): roll_pressed.emit())
	bot_hb.add_child(_roll_btn)

	var gfx_btn := Button.new()
	gfx_btn.text = "⚙ Cài Đặt [ESC]"
	gfx_btn.custom_minimum_size = Vector2(150, 44)
	PartyTheme.style_button(gfx_btn, Color("#0F766E"), Color("#14B8A6"))
	gfx_btn.pressed.connect(func(): settings_pressed.emit())
	bot_hb.add_child(gfx_btn)

	# DRAMATIC CENTER BANNER (Blood Moon / Round Start)
	var ban_center := CenterContainer.new()
	ban_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	ban_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(ban_center)
	_banner_panel = PanelContainer.new()
	_banner_panel.visible = false
	_banner_panel.custom_minimum_size = Vector2(640, 0)
	ban_center.add_child(_banner_panel)
	var ban_vb := VBoxContainer.new()
	ban_vb.add_theme_constant_override("separation", 6)
	_banner_panel.add_child(ban_vb)
	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_size_override("font_size", 32)
	ban_vb.add_child(_banner_title)
	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_sub.add_theme_font_size_override("font_size", 16)
	_banner_sub.add_theme_color_override("font_color", Color("#F1F5F9"))
	ban_vb.add_child(_banner_sub)

	# CHEST PURCHASE MODAL
	var chest_center := CenterContainer.new()
	chest_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	chest_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(chest_center)
	_chest_panel = PanelContainer.new()
	_chest_panel.visible = false
	_chest_panel.custom_minimum_size = Vector2(440, 0)
	chest_center.add_child(_chest_panel)
	var ch_vb := VBoxContainer.new()
	ch_vb.add_theme_constant_override("separation", 12)
	_chest_panel.add_child(ch_vb)
	var ch_title := Label.new()
	ch_title.text = "🏆 RƯƠNG CÚP VÀNG!"
	ch_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ch_title.add_theme_font_size_override("font_size", 24)
	ch_title.add_theme_color_override("font_color", Color("#FACC15"))
	ch_vb.add_child(ch_title)
	_chest_msg_lbl = Label.new()
	_chest_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chest_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ch_vb.add_child(_chest_msg_lbl)
	var ch_row := HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 12)
	ch_vb.add_child(ch_row)
	var buy_btn := Button.new()
	buy_btn.text = "MỞ RƯƠNG (-20 Xu)"
	buy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_btn.custom_minimum_size = Vector2(0, 44)
	PartyTheme.style_button(buy_btn, Color("#16A34A"), Color("#22C55E"))
	buy_btn.pressed.connect(func(): chest_decision.emit(true))
	ch_row.add_child(buy_btn)
	var skip_btn := Button.new()
	skip_btn.text = "BỎ QUA"
	skip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skip_btn.custom_minimum_size = Vector2(0, 44)
	PartyTheme.style_button(skip_btn, Color("#475569"), Color("#64748B"))
	skip_btn.pressed.connect(func(): chest_decision.emit(false))
	ch_row.add_child(skip_btn)

	# SHOP MODAL
	var shop_center := CenterContainer.new()
	shop_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shop_center)
	_shop_panel = PanelContainer.new()
	_shop_panel.visible = false
	_shop_panel.custom_minimum_size = Vector2(460, 0)
	shop_center.add_child(_shop_panel)
	var sh_vb := VBoxContainer.new()
	sh_vb.add_theme_constant_override("separation", 10)
	_shop_panel.add_child(sh_vb)
	var sh_title := Label.new()
	sh_title.text = "⛺ CỬA HÀNG ĐẢO NHIỆT ĐỚI"
	sh_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sh_title.add_theme_font_size_override("font_size", 22)
	sh_title.add_theme_color_override("font_color", Color("#4ADE80"))
	sh_vb.add_child(sh_title)

	_shop_heal_btn = Button.new()
	_shop_heal_btn.text = "🧪 Bình Hồi Máu (5 Xu) — Hồi +12 HP"
	_shop_heal_btn.custom_minimum_size = Vector2(0, 44)
	PartyTheme.style_button(_shop_heal_btn, Color("#16A34A"), Color("#22C55E"))
	_shop_heal_btn.pressed.connect(func(): shop_action_selected.emit("heal"))
	sh_vb.add_child(_shop_heal_btn)

	_shop_dice_btn = Button.new()
	_shop_dice_btn.text = "⚡ Xúc Xắc Tốc Hành (8 Xu) — Cộng ngay +3 bước!"
	_shop_dice_btn.custom_minimum_size = Vector2(0, 44)
	PartyTheme.style_button(_shop_dice_btn, Color("#2563EB"), Color("#3B82F6"))
	_shop_dice_btn.pressed.connect(func(): shop_action_selected.emit("speed_dice"))
	sh_vb.add_child(_shop_dice_btn)

	var leave_shop_btn := Button.new()
	leave_shop_btn.text = "Rời đi"
	leave_shop_btn.custom_minimum_size = Vector2(0, 40)
	PartyTheme.style_button(leave_shop_btn, Color("#475569"), Color("#64748B"))
	leave_shop_btn.pressed.connect(func(): shop_action_selected.emit("leave"))
	sh_vb.add_child(leave_shop_btn)
