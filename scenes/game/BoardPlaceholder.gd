extends Node3D

const PAWN_SCENE := preload("res://assets/models/pawn_base.glb")

@onready var hud_root: Control = $CanvasLayer/HUDRoot
@onready var pawn_container: Node3D = $PawnContainer

var _round_label: Label
var _players_hud_box: HBoxContainer
var _ping_status_label: Label
var _return_btn: Button
var _spawned_pawns: Array[Node3D] = []
var _time: float = 0.0
var _bounce_energy: float = 0.0


func _ready() -> void:
	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null:
		GraphicsSettings.apply_to_environment(world_env.environment)
	hud_root.theme = PartyTheme.get_theme()
	_build_hud()
	_spawn_board_pawns()
	_refresh_hud()

	GameState.players_updated.connect(_refresh_hud)
	NetworkManager.ping_counter_updated.connect(_on_ping_counter_updated)


func _process(delta: float) -> void:
	_time += delta
	_bounce_energy = maxf(0.0, _bounce_energy - delta * 2.5)
	for i in range(_spawned_pawns.size()):
		var p := _spawned_pawns[i]
		if is_instance_valid(p):
			var bob := sin(_time * 3.0 + float(i) * 1.2) * 0.04
			var pop := sin(_bounce_energy * PI) * 0.55 if _bounce_energy > 0.0 else 0.0
			p.position.y = 0.35 + bob + pop


func _spawn_board_pawns() -> void:
	for child in pawn_container.get_children():
		child.queue_free()
	_spawned_pawns.clear()

	var sorted_players := GameState.get_sorted_players()
	var positions := [
		Vector3(-3.0, 0.35, -0.4),
		Vector3(-1.0, 0.35, -0.9),
		Vector3(1.0, 0.35, -0.9),
		Vector3(3.0, 0.35, -0.4),
	]

	for p in sorted_players:
		var seat := clampi(int(p.get("seat_index", 0)), 0, 3)
		var color := GameState.get_player_color(int(p.get("color_index", 0)))
		var pawn: Node3D = PAWN_SCENE.instantiate()
		pawn.position = positions[seat]
		pawn.rotation_degrees.y = 180.0
		pawn_container.add_child(pawn)
		_apply_pawn_color(pawn, color)

		var lbl := Label3D.new()
		lbl.text = str(p.get("name", "Player")) + (" [BOT]" if bool(p.get("is_bot", false)) else "")
		lbl.position = Vector3(0.0, 1.52, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 42
		lbl.outline_size = 10
		lbl.outline_modulate = Color(0.05, 0.08, 0.14, 0.92)
		lbl.pixel_size = 0.0055
		var sys_font := SystemFont.new()
		sys_font.font_names = PackedStringArray(["Segoe UI", "Arial", "Tahoma"])
		lbl.font = sys_font
		pawn.add_child(lbl)

		_spawned_pawns.append(pawn)


func _build_hud() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	hud_root.add_child(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(main_vbox)

	# Top Bar: Round badge + Player HUD strip
	var top_panel := PanelContainer.new()
	main_vbox.add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 16)
	top_panel.add_child(top_hbox)

	var round_box := VBoxContainer.new()
	round_box.custom_minimum_size = Vector2(150, 0)
	round_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top_hbox.add_child(round_box)

	var stage_title := Label.new()
	stage_title.text = "BÀN CỜ THỬ NGHIỆM"
	stage_title.add_theme_font_size_override("font_size", 12)
	stage_title.add_theme_color_override("font_color", Color("#93C5FD"))
	round_box.add_child(stage_title)

	_round_label = Label.new()
	_round_label.text = "Vòng: 1/10"
	_round_label.add_theme_font_size_override("font_size", 22)
	_round_label.add_theme_color_override("font_color", Color("#FACC15"))
	round_box.add_child(_round_label)

	_players_hud_box = HBoxContainer.new()
	_players_hud_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_hud_box.add_theme_constant_override("separation", 10)
	top_hbox.add_child(_players_hud_box)

	# Spacer so 3D board & pawns are clearly visible in the middle
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(spacer)

	# Bottom Bar: Sync Ping Test + Return to Lobby
	var bottom_panel := PanelContainer.new()
	main_vbox.add_child(bottom_panel)

	var bot_hbox := HBoxContainer.new()
	bot_hbox.add_theme_constant_override("separation", 16)
	bot_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_panel.add_child(bot_hbox)

	var ping_btn := Button.new()
	ping_btn.text = "Test Ping Đồng Bộ"
	ping_btn.custom_minimum_size = Vector2(200, 44)
	PartyTheme.style_button(ping_btn, Color("#0284C7"), Color("#0EA5E9"))
	ping_btn.pressed.connect(func(): NetworkManager.request_test_ping())
	bot_hbox.add_child(ping_btn)

	_ping_status_label = Label.new()
	_ping_status_label.text = "Ping đồng bộ: 0 (Bấm nút để kiểm tra RPC 2 chiều)"
	_ping_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ping_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ping_status_label.add_theme_font_size_override("font_size", 16)
	bot_hbox.add_child(_ping_status_label)

	_return_btn = Button.new()
	_return_btn.custom_minimum_size = Vector2(210, 44)
	if NetworkManager.is_host():
		_return_btn.text = "Quay về Lobby"
		PartyTheme.style_button(_return_btn, Color("#D97706"), Color("#F59E0B"))
		_return_btn.pressed.connect(func(): NetworkManager.host_return_to_lobby())
	else:
		_return_btn.text = "Chờ Chủ phòng về Lobby"
		_return_btn.disabled = true
	bot_hbox.add_child(_return_btn)


func _refresh_hud() -> void:
	var total_rounds := int(GameState.match_settings.get("total_rounds", 10))
	_round_label.text = "Vòng: %d/%d" % [GameState.current_round, total_rounds]

	for c in _players_hud_box.get_children():
		c.queue_free()

	for p in GameState.get_sorted_players():
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col := GameState.get_player_color(int(p.get("color_index", 0)))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.17, 0.28, 0.9)
		sb.border_color = col
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		card.add_theme_stylebox_override("panel", sb)
		_players_hud_box.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		card.add_child(vb)

		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 6)
		vb.add_child(header)

		var swatch := ColorRect.new()
		swatch.color = col
		swatch.custom_minimum_size = Vector2(14, 14)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		header.add_child(swatch)

		var name_lbl := Label.new()
		var kind := "BOT" if bool(p.get("is_bot", false)) else "Người"
		name_lbl.text = "%s (%s)" % [str(p.get("name", "Player")), kind]
		name_lbl.add_theme_font_size_override("font_size", 15)
		header.add_child(name_lbl)

		var stats_lbl := Label.new()
		stats_lbl.text = "Xu: %d  |  Cúp: %d  |  HP: %d" % [
			int(p.get("coins", 10)),
			int(p.get("trophies", 0)),
			int(p.get("hp", 30)),
		]
		stats_lbl.add_theme_font_size_override("font_size", 14)
		stats_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
		vb.add_child(stats_lbl)


func _on_ping_counter_updated(new_count: int, last_sender_name: String) -> void:
	_ping_status_label.text = "Ping đồng bộ: %d  —  Vừa bấm: %s" % [new_count, last_sender_name]
	_ping_status_label.add_theme_color_override("font_color", Color("#86EFAC"))
	_bounce_energy = 1.0


func _apply_pawn_color(root: Node, color: Color) -> void:
	for child in root.get_children():
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child
			var mesh: Mesh = mi.mesh
			if mesh != null:
				for s_idx in range(mesh.get_surface_count()):
					var mat: Material = mesh.surface_get_material(s_idx)
					if mat != null and "BodyColor" in mat.resource_name:
						var override_mat := StandardMaterial3D.new()
						override_mat.albedo_color = color
						override_mat.roughness = 0.36
						mi.set_surface_override_material(s_idx, override_mat)
		_apply_pawn_color(child, color)
