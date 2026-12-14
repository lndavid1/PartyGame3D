extends Control

const LOBBY_STAGE_SCENE := preload("res://scenes/lobby_3d/LobbyStage3D.tscn")
const SETTINGS_POPUP_SCENE := preload("res://scenes/ui/SettingsPopup.tscn")

var _name_input: LineEdit
var _settings_popup: CanvasLayer
var _host_port_input: LineEdit
var _join_ip_input: LineEdit
var _join_port_input: LineEdit
var _host_panel: VBoxContainer
var _join_panel: VBoxContainer
var _status_label: Label
var _cancel_connect_btn: Button
var _main_buttons: Array[Button] = []
var _is_connecting: bool = false


func _ready() -> void:
	theme = PartyTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# 3D Background Stage with gently panning camera
	var stage := LOBBY_STAGE_SCENE.instantiate()
	stage.pan_camera = true
	stage.show_demo_pawns = true
	add_child(stage)
	move_child(stage, 0)

	_build_ui()

	_settings_popup = SETTINGS_POPUP_SCENE.instantiate()
	add_child(_settings_popup)

	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.connection_failed.connect(_on_connection_failed)

	if not GameState.last_status_message.is_empty():
		_set_status(GameState.last_status_message, Color("#FDE047"))
		GameState.last_status_message = ""


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_BEGIN
	margin.add_child(hbox)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(450, 0)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	# Title
	var title := Label.new()
	title.text = "PARTY ROYALE 3D"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("#FACC15"))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Chơi cùng bạn bè: Chung máy • LAN • Radmin VPN • Tailscale"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color("#CBD5E1"))
	vbox.add_child(subtitle)

	vbox.add_child(HSeparator.new())

	# Player Name Input
	var name_lbl := Label.new()
	name_lbl.text = "Tên người chơi:"
	name_lbl.add_theme_font_size_override("font_size", 15)
	vbox.add_child(name_lbl)

	_name_input = LineEdit.new()
	_name_input.text = GameState.local_player_name
	_name_input.placeholder_text = "Nhập tên của bạn..."
	_name_input.max_length = 20
	_name_input.text_changed.connect(func(t: String): GameState.save_profile(t))
	vbox.add_child(_name_input)

	vbox.add_child(HSeparator.new())

	# 1. Local Hotseat
	var btn_local := Button.new()
	btn_local.text = "Chơi chung máy (Local / Parsec)"
	btn_local.custom_minimum_size = Vector2(0, 44)
	PartyTheme.style_button(btn_local, Color("#16A34A"), Color("#22C55E"))
	btn_local.pressed.connect(_on_local_pressed)
	vbox.add_child(btn_local)
	_main_buttons.append(btn_local)

	# 2. Host Online
	var btn_host := Button.new()
	btn_host.text = "Tạo phòng Online (Host)"
	btn_host.custom_minimum_size = Vector2(0, 44)
	PartyTheme.style_button(btn_host, Color("#2563EB"), Color("#3B82F6"))
	btn_host.pressed.connect(_toggle_host_panel)
	vbox.add_child(btn_host)
	_main_buttons.append(btn_host)

	# Inline Host Panel
	_host_panel = VBoxContainer.new()
	_host_panel.visible = false
	_host_panel.add_theme_constant_override("separation", 8)
	vbox.add_child(_host_panel)

	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 8)
	_host_panel.add_child(host_row)

	var hp_lbl := Label.new()
	hp_lbl.text = "Cổng (Port):"
	host_row.add_child(hp_lbl)

	_host_port_input = LineEdit.new()
	_host_port_input.text = str(NetworkManager.DEFAULT_PORT)
	_host_port_input.custom_minimum_size = Vector2(100, 0)
	_host_port_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_row.add_child(_host_port_input)

	var btn_host_go := Button.new()
	btn_host_go.text = "Mở phòng ngay"
	PartyTheme.style_button(btn_host_go, Color("#0284C7"), Color("#0EA5E9"))
	btn_host_go.pressed.connect(_on_confirm_host)
	host_row.add_child(btn_host_go)

	# 3. Join Online
	var btn_join := Button.new()
	btn_join.text = "Vào phòng bạn bè (Join)"
	btn_join.custom_minimum_size = Vector2(0, 44)
	PartyTheme.style_button(btn_join, Color("#7C3AED"), Color("#8B5CF6"))
	btn_join.pressed.connect(_toggle_join_panel)
	vbox.add_child(btn_join)
	_main_buttons.append(btn_join)

	# Inline Join Panel
	_join_panel = VBoxContainer.new()
	_join_panel.visible = false
	_join_panel.add_theme_constant_override("separation", 8)
	vbox.add_child(_join_panel)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_join_panel.add_child(join_row)

	_join_ip_input = LineEdit.new()
	_join_ip_input.text = "127.0.0.1"
	_join_ip_input.placeholder_text = "IP chủ phòng (VD: 26.x.x.x)"
	_join_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_join_ip_input)

	_join_port_input = LineEdit.new()
	_join_port_input.text = str(NetworkManager.DEFAULT_PORT)
	_join_port_input.custom_minimum_size = Vector2(84, 0)
	join_row.add_child(_join_port_input)

	var btn_join_go := Button.new()
	btn_join_go.text = "Kết nối"
	PartyTheme.style_button(btn_join_go, Color("#9333EA"), Color("#A855F7"))
	btn_join_go.pressed.connect(_on_confirm_join)
	_join_panel.add_child(btn_join_go)

	# 4. Graphics Settings
	var btn_settings := Button.new()
	btn_settings.text = "⚙ Cài Đặt Đồ Họa"
	btn_settings.custom_minimum_size = Vector2(0, 40)
	PartyTheme.style_button(btn_settings, Color("#0F766E"), Color("#14B8A6"))
	btn_settings.pressed.connect(func(): _settings_popup.open_popup())
	vbox.add_child(btn_settings)
	_main_buttons.append(btn_settings)

	# 5. Quit Game
	var btn_quit := Button.new()
	btn_quit.text = "Thoát game"
	btn_quit.custom_minimum_size = Vector2(0, 40)
	PartyTheme.style_button(btn_quit, Color("#DC2626"), Color("#EF4444"))
	btn_quit.pressed.connect(func(): get_tree().quit())
	vbox.add_child(btn_quit)
	_main_buttons.append(btn_quit)

	# Cancel connection button (shown only while connecting)
	_cancel_connect_btn = Button.new()
	_cancel_connect_btn.text = "Hủy kết nối"
	_cancel_connect_btn.visible = false
	PartyTheme.style_button(_cancel_connect_btn, Color("#B45309"), Color("#D97706"))
	_cancel_connect_btn.pressed.connect(_on_cancel_connect)
	vbox.add_child(_cancel_connect_btn)

	# Status Label
	_status_label = Label.new()
	_status_label.text = ""
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_status_label)


func _save_current_name() -> String:
	var n := _name_input.text.strip_edges()
	if n.is_empty():
		n = "Người chơi"
		_name_input.text = n
	GameState.save_profile(n)
	return n


func _on_local_pressed() -> void:
	_save_current_name()
	NetworkManager.start_local_mode()
	get_tree().change_scene_to_file(NetworkManager.LOBBY_SCENE)


func _toggle_host_panel() -> void:
	_host_panel.visible = not _host_panel.visible
	if _host_panel.visible:
		_join_panel.visible = false


func _toggle_join_panel() -> void:
	_join_panel.visible = not _join_panel.visible
	if _join_panel.visible:
		_host_panel.visible = false


func _on_confirm_host() -> void:
	var p_name := _save_current_name()
	var port := int(_host_port_input.text.strip_edges())
	if port < 1024 or port > 65535:
		_set_status("Cổng không hợp lệ (hãy chọn từ 1024 đến 65535).", Color("#FCA5A5"))
		return
	var err := NetworkManager.host_game(port, p_name)
	if err != OK:
		_set_status("Không thể mở phòng trên cổng %d (mã lỗi %d). Cổng có thể đang bị chiếm." % [port, err], Color("#FCA5A5"))
		return
	get_tree().change_scene_to_file(NetworkManager.LOBBY_SCENE)


func _on_confirm_join() -> void:
	var p_name := _save_current_name()
	var ip := _join_ip_input.text.strip_edges()
	var port := int(_join_port_input.text.strip_edges())
	if ip.is_empty():
		_set_status("Vui lòng nhập địa chỉ IP của chủ phòng.", Color("#FCA5A5"))
		return
	if port < 1024 or port > 65535:
		_set_status("Cổng không hợp lệ (1024 - 65535).", Color("#FCA5A5"))
		return

	var err := NetworkManager.join_game(ip, port, p_name)
	if err != OK:
		_set_status("Không thể khởi tạo kết nối tới %s:%d (mã lỗi %d)." % [ip, port, err], Color("#FCA5A5"))
		return

	_set_connecting_ui(true)
	_set_status("Đang kết nối tới %s:%d..." % [ip, port], Color("#93C5FD"))


func _on_cancel_connect() -> void:
	NetworkManager.disconnect_session("")
	_set_connecting_ui(false)
	_set_status("Đã hủy kết nối.", Color("#FDE047"))


func _on_connection_succeeded() -> void:
	_set_connecting_ui(false)
	get_tree().change_scene_to_file(NetworkManager.LOBBY_SCENE)


func _on_connection_failed(reason: String) -> void:
	_set_connecting_ui(false)
	_set_status(reason, Color("#FCA5A5"))


func _set_connecting_ui(connecting: bool) -> void:
	_is_connecting = connecting
	for b in _main_buttons:
		b.disabled = connecting
	_host_panel.visible = false
	_join_panel.visible = not connecting and _join_panel.visible
	_cancel_connect_btn.visible = connecting


func _set_status(msg: String, color: Color) -> void:
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", color)
