extends CanvasLayer

signal duel_press_triggered(player_id: int)

var _left_id: int = -1
var _right_id: int = -1
var _is_local_hotseat: bool = false
var _left_is_bot: bool = false
var _right_is_bot: bool = false
var _my_peer_id: int = 1
var _active: bool = false

var _left_name_lbl: Label
var _left_key_lbl: Label
var _right_name_lbl: Label
var _right_key_lbl: Label
var _center_panel: PanelContainer
var _center_btn: Button
var _status_lbl: Label


func _ready() -> void:
	layer = 35
	visible = false
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _is_local_hotseat:
			if not _left_is_bot and not _right_is_bot:
				if event.keycode == KEY_A or event.keycode == KEY_Q:
					duel_press_triggered.emit(_left_id)
					get_viewport().set_input_as_handled()
				elif event.keycode == KEY_L or event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
					duel_press_triggered.emit(_right_id)
					get_viewport().set_input_as_handled()
			elif not _left_is_bot:
				if event.keycode == KEY_SPACE or event.keycode == KEY_A or event.keycode == KEY_Q:
					duel_press_triggered.emit(_left_id)
					get_viewport().set_input_as_handled()
			elif not _right_is_bot:
				if event.keycode == KEY_SPACE or event.keycode == KEY_L or event.keycode == KEY_ENTER:
					duel_press_triggered.emit(_right_id)
					get_viewport().set_input_as_handled()
		else:
			if (_my_peer_id == _left_id or _my_peer_id == _right_id) and event.keycode == KEY_SPACE:
				duel_press_triggered.emit(_my_peer_id)
				get_viewport().set_input_as_handled()


func start_duel_ui(left_p: Dictionary, right_p: Dictionary) -> void:
	_left_id = int(left_p["id"])
	_right_id = int(right_p["id"])
	_left_is_bot = bool(left_p.get("is_bot", false))
	_right_is_bot = bool(right_p.get("is_bot", false))
	_is_local_hotseat = (GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT)
	_my_peer_id = NetworkManager.get_my_peer_id()
	_active = true

	var l_hat := str(GameState.get_hat_perk(int(left_p.get("hat_index", 0)))["name"])
	var r_hat := str(GameState.get_hat_perk(int(right_p.get("hat_index", 0)))["name"])
	_left_name_lbl.text = "%s\n(%s)" % [str(left_p["name"]), l_hat]
	_left_name_lbl.add_theme_color_override("font_color", GameState.get_player_color(int(left_p["color_index"])).lightened(0.25))
	_right_name_lbl.text = "%s\n(%s)" % [str(right_p["name"]), r_hat]
	_right_name_lbl.add_theme_color_override("font_color", GameState.get_player_color(int(right_p["color_index"])).lightened(0.25))

	if _is_local_hotseat:
		if not _left_is_bot and not _right_is_bot:
			_left_key_lbl.text = "Bấm phím [A] hoặc [Q]"
			_right_key_lbl.text = "Bấm phím [L] hoặc [ENTER]"
			_center_btn.disabled = true
		elif not _left_is_bot:
			_left_key_lbl.text = "Bấm [SPACE] hoặc Click"
			_right_key_lbl.text = "BOT đang ngắm..."
			_center_btn.disabled = false
		elif not _right_is_bot:
			_left_key_lbl.text = "BOT đang ngắm..."
			_right_key_lbl.text = "Bấm [SPACE] hoặc Click"
			_center_btn.disabled = false
		else:
			_left_key_lbl.text = "BOT đang ngắm..."
			_right_key_lbl.text = "BOT đang ngắm..."
			_center_btn.disabled = true
	else:
		_left_key_lbl.text = "Bạn bấm [SPACE] / Click" if _my_peer_id == _left_id else ("BOT" if _left_is_bot else "Đấu thủ")
		_right_key_lbl.text = "Bạn bấm [SPACE] / Click" if _my_peer_id == _right_id else ("BOT" if _right_is_bot else "Đấu thủ")
		_center_btn.disabled = not (_my_peer_id == _left_id or _my_peer_id == _right_id)

	_center_btn.text = "CHUẨN BỊ...\n(ĐỪNG BẤM SỚM!)"
	PartyTheme.style_button(_center_btn, Color("#B45309"), Color("#D97706"), Color("#FEF08A"))
	_status_lbl.text = "ĐẤU TAY ĐÔI HUYẾT NGUYỆT — Thắng cướp 5 Xu & gây 3 sát thương!"
	_status_lbl.add_theme_color_override("font_color", Color("#FCA5A5"))
	visible = true


func show_fire_signal() -> void:
	_center_btn.text = "BẤM NGAY!!!"
	PartyTheme.style_button(_center_btn, Color("#DC2626"), Color("#EF4444"), Color("#FFFFFF"))
	_status_lbl.text = "KHAI HỎA! AI NHANH HƠN SẼ THẮNG!"
	_status_lbl.add_theme_color_override("font_color", Color("#FEF08A"))


func show_result(msg: String) -> void:
	_active = false
	_center_btn.disabled = true
	_center_btn.text = "KẾT THÚC!"
	PartyTheme.style_button(_center_btn, Color("#15803D"), Color("#16A34A"), Color("#BBF7D0"))
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override("font_color", Color("#86EFAC"))


func close_duel_ui() -> void:
	_active = false
	visible = false


func _on_center_btn_pressed() -> void:
	if not _active:
		return
	if _is_local_hotseat:
		if not _left_is_bot and _right_is_bot:
			duel_press_triggered.emit(_left_id)
		elif _left_is_bot and not _right_is_bot:
			duel_press_triggered.emit(_right_id)
	elif _my_peer_id == _left_id or _my_peer_id == _right_id:
		duel_press_triggered.emit(_my_peer_id)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = PartyTheme.get_theme()
	add_child(root)

	# Cinematic letterbox bars
	var top_bar := ColorRect.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_bottom = 84.0
	top_bar.color = Color(0.04, 0.02, 0.08, 0.90)
	root.add_child(top_bar)

	var bot_bar := ColorRect.new()
	bot_bar.anchor_left = 0.0
	bot_bar.anchor_right = 1.0
	bot_bar.anchor_top = 1.0
	bot_bar.anchor_bottom = 1.0
	bot_bar.offset_top = -84.0
	bot_bar.color = Color(0.04, 0.02, 0.08, 0.90)
	root.add_child(bot_bar)

	_status_lbl = Label.new()
	_status_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_status_lbl.offset_top = 24.0
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 22)
	root.add_child(_status_lbl)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 28)
	center.add_child(hbox)

	# Left Duelist Card
	var l_card := PanelContainer.new()
	l_card.custom_minimum_size = Vector2(230, 150)
	hbox.add_child(l_card)
	var l_vb := VBoxContainer.new()
	l_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	l_card.add_child(l_vb)
	_left_name_lbl = Label.new()
	_left_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_name_lbl.add_theme_font_size_override("font_size", 19)
	l_vb.add_child(_left_name_lbl)
	_left_key_lbl = Label.new()
	_left_key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_key_lbl.add_theme_font_size_override("font_size", 14)
	_left_key_lbl.add_theme_color_override("font_color", Color("#FDE047"))
	l_vb.add_child(_left_key_lbl)

	# Center Fire Button
	_center_panel = PanelContainer.new()
	hbox.add_child(_center_panel)
	_center_btn = Button.new()
	_center_btn.custom_minimum_size = Vector2(260, 120)
	_center_btn.add_theme_font_size_override("font_size", 24)
	_center_btn.pressed.connect(_on_center_btn_pressed)
	_center_panel.add_child(_center_btn)

	# Right Duelist Card
	var r_card := PanelContainer.new()
	r_card.custom_minimum_size = Vector2(230, 150)
	hbox.add_child(r_card)
	var r_vb := VBoxContainer.new()
	r_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	r_card.add_child(r_vb)
	_right_name_lbl = Label.new()
	_right_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_right_name_lbl.add_theme_font_size_override("font_size", 19)
	r_vb.add_child(_right_name_lbl)
	_right_key_lbl = Label.new()
	_right_key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_right_key_lbl.add_theme_font_size_override("font_size", 14)
	_right_key_lbl.add_theme_color_override("font_color", Color("#FDE047"))
	r_vb.add_child(_right_key_lbl)
