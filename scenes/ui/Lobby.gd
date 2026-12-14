extends Control

const LOBBY_STAGE_SCENE := preload("res://scenes/lobby_3d/LobbyStage3D.tscn")
const ROUND_OPTIONS := [5, 10, 15]
const COIN_OPTIONS := [10, 15, 20]

var _mode_label: Label
var _ip_selector: OptionButton
var _copy_btn: Button
var _rounds_option: OptionButton
var _coins_option: OptionButton
var _slots_container: HBoxContainer
var _ready_btn: Button
var _start_btn: Button
var _hint_label: Label
var _syncing_settings_ui: bool = false


func _ready() -> void:
	theme = PartyTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# 3D Lobby Stage Background
	var stage := LOBBY_STAGE_SCENE.instantiate()
	stage.pan_camera = false
	stage.show_demo_pawns = false
	add_child(stage)
	move_child(stage, 0)

	_build_ui()

	GameState.players_updated.connect(_refresh_all)
	GameState.settings_updated.connect(_refresh_settings_ui)
	_refresh_all()
	_refresh_settings_ui()


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(root_vbox)

	# ==========================================================================
	# TOP BAR
	# ==========================================================================
	var top_panel := PanelContainer.new()
	root_vbox.add_child(top_panel)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 8)
	top_panel.add_child(top_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 16)
	top_vbox.add_child(top_row)

	# Mode title
	_mode_label = Label.new()
	_mode_label.add_theme_font_size_override("font_size", 22)
	_mode_label.add_theme_color_override("font_color", Color("#FACC15"))
	if GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT:
		_mode_label.text = "CHƠI CHUNG MÁY (LOCAL)"
	elif NetworkManager.is_host():
		_mode_label.text = "PHÒNG ONLINE — CHỦ PHÒNG"
	else:
		_mode_label.text = "PHÒNG ONLINE — KHÁCH"
	top_row.add_child(_mode_label)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)

	# Match Settings
	var rounds_lbl := Label.new()
	rounds_lbl.text = "Số vòng:"
	top_row.add_child(rounds_lbl)

	_rounds_option = OptionButton.new()
	for r in ROUND_OPTIONS:
		_rounds_option.add_item("%d vòng" % r, r)
	_rounds_option.disabled = not NetworkManager.is_host()
	_rounds_option.item_selected.connect(_on_rounds_selected)
	top_row.add_child(_rounds_option)

	var coins_lbl := Label.new()
	coins_lbl.text = "Xu khởi đầu:"
	top_row.add_child(coins_lbl)

	_coins_option = OptionButton.new()
	for c in COIN_OPTIONS:
		_coins_option.add_item("%d Xu" % c, c)
	_coins_option.disabled = not NetworkManager.is_host()
	_coins_option.item_selected.connect(_on_coins_selected)
	top_row.add_child(_coins_option)

	# Host Online IP Row
	if GameState.play_mode == GameState.PlayMode.ONLINE_ENET and NetworkManager.is_host():
		var ip_row := HBoxContainer.new()
		ip_row.add_theme_constant_override("separation", 10)
		top_vbox.add_child(ip_row)

		var ip_lbl := Label.new()
		ip_lbl.text = "IP của bạn:"
		ip_lbl.add_theme_color_override("font_color", Color("#93C5FD"))
		ip_row.add_child(ip_lbl)

		_ip_selector = OptionButton.new()
		_ip_selector.custom_minimum_size = Vector2(200, 0)
		var ips := NetworkManager.get_local_ipv4_list()
		if ips.is_empty():
			_ip_selector.add_item("127.0.0.1")
		else:
			for ip_str in ips:
				_ip_selector.add_item(ip_str)
		ip_row.add_child(_ip_selector)

		_copy_btn = Button.new()
		_copy_btn.text = "Copy IP"
		PartyTheme.style_button(_copy_btn, Color("#0284C7"), Color("#0EA5E9"))
		_copy_btn.pressed.connect(_on_copy_ip_pressed)
		ip_row.add_child(_copy_btn)

		var port_lbl := Label.new()
		port_lbl.text = "Cổng: %d" % NetworkManager.host_port
		port_lbl.add_theme_color_override("font_color", Color("#FDE047"))
		ip_row.add_child(port_lbl)

		var guide_lbl := Label.new()
		guide_lbl.text = "— Gửi IP Radmin VPN / Tailscale / LAN cho bạn bè để vào phòng"
		guide_lbl.add_theme_font_size_override("font_size", 14)
		guide_lbl.add_theme_color_override("font_color", Color("#CBD5E1"))
		guide_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ip_row.add_child(guide_lbl)

	# ==========================================================================
	# MIDDLE SPACER (Keeps 3D Pedestals & Pawns unobstructed!)
	# ==========================================================================
	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(mid_spacer)

	# ==========================================================================
	# 4 PLAYER SLOT CARDS
	# ==========================================================================
	_slots_container = HBoxContainer.new()
	_slots_container.add_theme_constant_override("separation", 12)
	_slots_container.custom_minimum_size = Vector2(0, 195)
	root_vbox.add_child(_slots_container)

	# ==========================================================================
	# BOTTOM ACTION BAR
	# ==========================================================================
	var bottom_panel := PanelContainer.new()
	root_vbox.add_child(bottom_panel)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 14)
	bottom_panel.add_child(bot_row)

	var leave_btn := Button.new()
	leave_btn.text = "Rời phòng"
	leave_btn.custom_minimum_size = Vector2(145, 44)
	PartyTheme.style_button(leave_btn, Color("#DC2626"), Color("#EF4444"))
	leave_btn.pressed.connect(func(): NetworkManager.disconnect_session(""))
	bot_row.add_child(leave_btn)

	_hint_label = Label.new()
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 15)
	_hint_label.add_theme_color_override("font_color", Color("#E2E8F0"))
	bot_row.add_child(_hint_label)

	_ready_btn = Button.new()
	_ready_btn.text = "Sẵn sàng"
	_ready_btn.custom_minimum_size = Vector2(180, 44)
	_ready_btn.pressed.connect(_on_ready_pressed)
	bot_row.add_child(_ready_btn)

	_start_btn = Button.new()
	_start_btn.text = "Bắt đầu trận đấu"
	_start_btn.custom_minimum_size = Vector2(210, 44)
	PartyTheme.style_button(_start_btn, Color("#16A34A"), Color("#22C55E"))
	_start_btn.visible = NetworkManager.is_host()
	_start_btn.pressed.connect(func(): NetworkManager.host_start_match())
	bot_row.add_child(_start_btn)


func _refresh_all() -> void:
	_rebuild_slot_cards()
	_refresh_bottom_controls()


func _refresh_settings_ui() -> void:
	_syncing_settings_ui = true
	var cur_rounds := int(GameState.match_settings.get("total_rounds", 10))
	for i in range(ROUND_OPTIONS.size()):
		if ROUND_OPTIONS[i] == cur_rounds:
			_rounds_option.select(i)
			break

	var cur_coins := int(GameState.match_settings.get("starting_coins", 10))
	for i in range(COIN_OPTIONS.size()):
		if COIN_OPTIONS[i] == cur_coins:
			_coins_option.select(i)
			break
	_syncing_settings_ui = false


func _rebuild_slot_cards() -> void:
	for child in _slots_container.get_children():
		child.queue_free()

	var is_local := GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT
	var am_host := NetworkManager.is_host()
	var my_id := NetworkManager.get_my_peer_id()

	for seat in range(GameState.MAX_PLAYERS):
		var p := GameState.get_player_by_seat(seat)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_slots_container.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8)
		card.add_child(vb)

		if p.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = "Vị trí %d (Trống)" % (seat + 1)
			empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
			vb.add_child(empty_lbl)

			var sp := Control.new()
			sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			vb.add_child(sp)

			if is_local:
				var add_human_btn := Button.new()
				add_human_btn.text = "+ Thêm người chơi"
				PartyTheme.style_button(add_human_btn, Color("#2563EB"), Color("#3B82F6"))
				add_human_btn.pressed.connect(func(): NetworkManager.local_add_human())
				vb.add_child(add_human_btn)

				var add_bot_btn := Button.new()
				add_bot_btn.text = "+ Thêm Bot"
				PartyTheme.style_button(add_bot_btn, Color("#7C3AED"), Color("#8B5CF6"))
				add_bot_btn.pressed.connect(func(): NetworkManager.host_add_bot())
				vb.add_child(add_bot_btn)
			elif am_host:
				var add_bot_btn := Button.new()
				add_bot_btn.text = "+ Thêm Bot"
				PartyTheme.style_button(add_bot_btn, Color("#7C3AED"), Color("#8B5CF6"))
				add_bot_btn.pressed.connect(func(): NetworkManager.host_add_bot())
				vb.add_child(add_bot_btn)
			else:
				var wait_lbl := Label.new()
				wait_lbl.text = "Đang chờ người chơi..."
				wait_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				wait_lbl.add_theme_font_size_override("font_size", 14)
				wait_lbl.add_theme_color_override("font_color", Color("#64748B"))
				vb.add_child(wait_lbl)
			continue

		# Occupied Slot
		var pid := int(p["id"])
		var p_name := str(p["name"])
		var color_idx := int(p["color_index"])
		var is_bot := bool(p["is_bot"])
		var is_ready := bool(p["is_ready"])
		var p_color := GameState.get_player_color(color_idx)

		# Colored border matching player pawn
		var card_sb := StyleBoxFlat.new()
		card_sb.bg_color = Color(0.08, 0.12, 0.22, 0.88)
		card_sb.border_color = p_color
		card_sb.set_border_width_all(3)
		card_sb.set_corner_radius_all(12)
		card_sb.content_margin_left = 10
		card_sb.content_margin_right = 10
		card_sb.content_margin_top = 8
		card_sb.content_margin_bottom = 8
		card.add_theme_stylebox_override("panel", card_sb)

		# Top Badges Row
		var badge_row := HBoxContainer.new()
		badge_row.add_theme_constant_override("separation", 6)
		vb.add_child(badge_row)

		var role_lbl := Label.new()
		role_lbl.add_theme_font_size_override("font_size", 12)
		if is_bot:
			role_lbl.text = "BOT"
			role_lbl.add_theme_color_override("font_color", Color("#C4B5FD"))
		elif pid == 1:
			role_lbl.text = "CHỦ PHÒNG"
			role_lbl.add_theme_color_override("font_color", Color("#FACC15"))
		else:
			role_lbl.text = "NGƯỜI CHƠI"
			role_lbl.add_theme_color_override("font_color", Color("#93C5FD"))
		badge_row.add_child(role_lbl)

		var b_sp := Control.new()
		b_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badge_row.add_child(b_sp)

		var ready_lbl := Label.new()
		ready_lbl.add_theme_font_size_override("font_size", 12)
		if is_ready:
			ready_lbl.text = "ĐÃ SẴN SÀNG"
			ready_lbl.add_theme_color_override("font_color", Color("#4ADE80"))
		else:
			ready_lbl.text = "CHƯA SẴN SÀNG"
			ready_lbl.add_theme_color_override("font_color", Color("#94A3B8"))
		badge_row.add_child(ready_lbl)

		# Name Input or Label
		var can_edit := is_local or (pid == my_id and not is_bot)
		if can_edit:
			var name_edit := LineEdit.new()
			name_edit.text = p_name
			name_edit.max_length = 20
			name_edit.placeholder_text = "Tên..."
			name_edit.text_submitted.connect(func(new_txt: String):
				NetworkManager.request_update_profile(pid, new_txt, color_idx)
			)
			name_edit.focus_exited.connect(func():
				if is_instance_valid(name_edit) and name_edit.text.strip_edges() != p_name:
					NetworkManager.request_update_profile(pid, name_edit.text, color_idx)
			)
			vb.add_child(name_edit)
		else:
			var name_lbl := Label.new()
			name_lbl.text = p_name
			name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_lbl.add_theme_font_size_override("font_size", 18)
			vb.add_child(name_lbl)

		# Color Selector Row (< [Color] >)
		var color_row := HBoxContainer.new()
		color_row.add_theme_constant_override("separation", 6)
		color_row.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_child(color_row)

		var prev_btn := Button.new()
		prev_btn.text = "<"
		prev_btn.custom_minimum_size = Vector2(36, 30)
		prev_btn.disabled = not can_edit
		prev_btn.pressed.connect(func():
			var next_c := GameState.get_next_available_color(color_idx, -1, pid)
			NetworkManager.request_update_profile(pid, p_name, next_c)
		)
		color_row.add_child(prev_btn)

		var swatch := ColorRect.new()
		swatch.color = p_color
		swatch.custom_minimum_size = Vector2(26, 26)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		color_row.add_child(swatch)

		var col_name := Label.new()
		col_name.text = GameState.PLAYER_COLOR_NAMES[color_idx]
		col_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col_name.add_theme_font_size_override("font_size", 14)
		color_row.add_child(col_name)

		var next_btn := Button.new()
		next_btn.text = ">"
		next_btn.custom_minimum_size = Vector2(36, 30)
		next_btn.disabled = not can_edit
		next_btn.pressed.connect(func():
			var next_c := GameState.get_next_available_color(color_idx, 1, pid)
			NetworkManager.request_update_profile(pid, p_name, next_c)
		)
		color_row.add_child(next_btn)

		# Remove / Kick Button
		var can_remove := false
		var remove_text := "Xóa"
		if is_local and GameState.players.size() > 1:
			can_remove = true
			remove_text = "Xóa Bot" if is_bot else "Xóa"
		elif not is_local and am_host and pid != 1:
			can_remove = true
			remove_text = "Xóa Bot" if is_bot else "Kick"

		if can_remove:
			var rm_btn := Button.new()
			rm_btn.text = remove_text
			rm_btn.custom_minimum_size = Vector2(0, 30)
			PartyTheme.style_button(rm_btn, Color("#991B1B"), Color("#DC2626"))
			rm_btn.pressed.connect(func(): NetworkManager.host_remove_slot(pid))
			vb.add_child(rm_btn)


func _refresh_bottom_controls() -> void:
	var is_local := GameState.play_mode == GameState.PlayMode.LOCAL_HOTSEAT
	var my_id := NetworkManager.get_my_peer_id()
	var can_start := GameState.can_start_match()

	if is_local:
		_ready_btn.visible = false
	else:
		_ready_btn.visible = true
		var my_ready := false
		if GameState.players.has(my_id):
			my_ready = bool(GameState.players[my_id].get("is_ready", false))
		if my_ready:
			_ready_btn.text = "Hủy sẵn sàng"
			PartyTheme.style_button(_ready_btn, Color("#B45309"), Color("#D97706"))
		else:
			_ready_btn.text = "Sẵn sàng"
			PartyTheme.style_button(_ready_btn, Color("#0284C7"), Color("#0EA5E9"))

	_start_btn.disabled = not can_start

	if GameState.players.size() < 2:
		_hint_label.text = "Cần ít nhất 2 thành viên (Người hoặc Bot) để bắt đầu."
		_hint_label.add_theme_color_override("font_color", Color("#FDE047"))
	elif not can_start:
		_hint_label.text = "Chờ tất cả người chơi bấm [Sẵn sàng]..."
		_hint_label.add_theme_color_override("font_color", Color("#93C5FD"))
	elif NetworkManager.is_host():
		_hint_label.text = "Mọi người đã sẵn sàng! Bấm [Bắt đầu trận đấu] ngay!"
		_hint_label.add_theme_color_override("font_color", Color("#4ADE80"))
	else:
		_hint_label.text = "Mọi người đã sẵn sàng! Đang chờ Chủ phòng bắt đầu..."
		_hint_label.add_theme_color_override("font_color", Color("#4ADE80"))


func _on_copy_ip_pressed() -> void:
	if _ip_selector == null or _ip_selector.item_count == 0:
		return
	var ip_text := _ip_selector.get_item_text(_ip_selector.selected)
	DisplayServer.clipboard_set(ip_text)
	_copy_btn.text = "Đã copy!"
	get_tree().create_timer(1.5).timeout.connect(func():
		if is_instance_valid(_copy_btn):
			_copy_btn.text = "Copy IP"
	)


func _on_rounds_selected(index: int) -> void:
	if _syncing_settings_ui or not NetworkManager.is_host():
		return
	NetworkManager.host_update_settings({"total_rounds": ROUND_OPTIONS[index]})


func _on_coins_selected(index: int) -> void:
	if _syncing_settings_ui or not NetworkManager.is_host():
		return
	NetworkManager.host_update_settings({"starting_coins": COIN_OPTIONS[index]})


func _on_ready_pressed() -> void:
	NetworkManager.request_toggle_ready()
