extends Node3D

const PAWN_SCENE := preload("res://assets/models/pawn_base.glb")
const HAT_SCENES: Array[PackedScene] = [
	preload("res://assets/models/hat_pirate.glb"),
	preload("res://assets/models/hat_wizard.glb"),
	preload("res://assets/models/hat_engineer.glb"),
	preload("res://assets/models/hat_jester.glb"),
]
const TROPHY_CUP_SCENE := preload("res://assets/models/trophy_cup.glb")
const SETTINGS_POPUP_SCENE := preload("res://scenes/ui/SettingsPopup.tscn")

const HAT_MOUNT_Y := 1.18
const PODIUM_SPOTS: Array[Vector3] = [
	Vector3(0.0, 1.35, 0.0),   # Rank 1
	Vector3(-1.65, 0.95, 0.0), # Rank 2
	Vector3(1.65, 0.65, 0.0),  # Rank 3
	Vector3(3.15, 0.30, 0.35), # Rank 4
]

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var camera: Camera3D = $Camera3D
@onready var pawns_root: Node3D = $PawnsRoot
@onready var ui_root: Control = $CanvasLayer/UIRoot

var _settings_popup: CanvasLayer
var _confetti: GPUParticles3D
var _winner_cup: Node3D
var _pawns_by_id: Dictionary = {}
var _winner_pawn: Node3D = null
var _displayed_trophies: Dictionary = {}

var _title_lbl: Label
var _award_lbl: Label
var _table_box: VBoxContainer
var _buttons_row: HBoxContainer
var _time: float = 0.0
var _celebrating: bool = false


func _ready() -> void:
	if world_env != null and world_env.environment != null:
		GraphicsSettings.apply_to_environment(world_env.environment)

	ui_root.theme = PartyTheme.get_theme()
	_settings_popup = SETTINGS_POPUP_SCENE.instantiate()
	add_child(_settings_popup)

	_build_confetti_particles()
	_build_ui()
	_spawn_podium_pawns()
	_run_awards_ceremony()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_settings_popup.toggle_popup()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_time += delta
	camera.position.x = 0.4 + sin(_time * 0.45) * 0.65
	camera.look_at(Vector3(0.4, 1.45, 0.0), Vector3.UP)

	if is_instance_valid(_winner_cup) and _winner_cup.visible:
		_winner_cup.rotation.y = _time * 1.4
		_winner_cup.position.y = 1.60 + sin(_time * 2.8) * 0.08

	if _celebrating and is_instance_valid(_winner_pawn):
		_winner_pawn.position.y = PODIUM_SPOTS[0].y + absf(sin(_time * 4.5)) * 0.35


func _build_confetti_particles() -> void:
	_confetti = GPUParticles3D.new()
	_confetti.name = "ConfettiParticles"
	_confetti.position = Vector3(0.4, 5.2, 0.2)
	_confetti.emitting = false
	_confetti.lifetime = 3.2
	_confetti.amount = 24 if GraphicsSettings.quality_preset == GraphicsSettings.QualityPreset.LOW else 64

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(4.2, 0.3, 2.2)
	pmat.direction = Vector3(0.0, -1.0, 0.0)
	pmat.spread = 28.0
	pmat.initial_velocity_min = 1.2
	pmat.initial_velocity_max = 2.6
	pmat.gravity = Vector3(0.0, -2.4, 0.0)
	pmat.angular_velocity_min = -180.0
	pmat.angular_velocity_max = 180.0

	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color("#FACC15"), Color("#F43F5E"), Color("#38BDF8"), Color("#4ADE80")])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	pmat.color_initial_ramp = grad_tex
	_confetti.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.12)
	var qmat := StandardMaterial3D.new()
	qmat.vertex_color_use_as_albedo = true
	qmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = qmat
	_confetti.draw_pass_1 = quad
	add_child(_confetti)


func _spawn_podium_pawns() -> void:
	var rankings := _get_rankings()
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray(["Segoe UI", "Arial", "Tahoma"])

	for idx in range(rankings.size()):
		var p: Dictionary = rankings[idx]
		var pid := int(p["id"])
		_displayed_trophies[pid] = int(p.get("trophies", 0))

		var pawn: Node3D = PAWN_SCENE.instantiate()
		var spot := PODIUM_SPOTS[mini(idx, PODIUM_SPOTS.size() - 1)]
		pawn.position = spot
		pawn.rotation_degrees.y = 180.0
		pawns_root.add_child(pawn)
		_apply_pawn_color(pawn, GameState.get_player_color(int(p.get("color_index", 0))))

		var hat_mount := Node3D.new()
		hat_mount.name = "HatMount"
		hat_mount.position = Vector3(0.0, HAT_MOUNT_Y, 0.0)
		pawn.add_child(hat_mount)
		var hat_idx := clampi(int(p.get("hat_index", 0)), 0, HAT_SCENES.size() - 1)
		hat_mount.add_child(HAT_SCENES[hat_idx].instantiate())

		var lbl := Label3D.new()
		lbl.text = "#%d %s" % [idx + 1, str(p["name"])]
		lbl.position = Vector3(0.0, 1.92, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 44
		lbl.outline_size = 10
		lbl.outline_modulate = Color(0.04, 0.06, 0.12, 0.94)
		lbl.pixel_size = 0.0055
		lbl.font = sys_font
		pawn.add_child(lbl)

		_pawns_by_id[pid] = pawn
		if idx == 0:
			_winner_pawn = pawn

	_winner_cup = TROPHY_CUP_SCENE.instantiate()
	_winner_cup.position = Vector3(0.0, 1.60, 0.92)
	_winner_cup.visible = false
	add_child(_winner_cup)


func _run_awards_ceremony() -> void:
	_refresh_table(false)
	_buttons_row.visible = false

	_title_lbl.text = "🎉 LỄ TRAO GIẢI CÚP PHỤ BÍ MẬT!"
	_award_lbl.text = "2 Cúp Vàng bí mật có thể lật ngược thứ hạng chung cuộc..."
	await get_tree().create_timer(1.4).timeout

	for award in GameState.bonus_awards:
		var wid := int(award.get("winner_id", -1))
		_title_lbl.text = "🏆 %s (+1 CÚP VÀNG!)" % str(award.get("title", "Giải Phụ"))
		_award_lbl.text = "Thuộc về: %s  (%s)" % [str(award.get("winner_name", "")), str(award.get("detail", ""))]
		if _displayed_trophies.has(wid):
			_displayed_trophies[wid] = int(_displayed_trophies[wid]) + 1
		_refresh_table(false)

		var wp: Node3D = _pawns_by_id.get(wid)
		if wp != null:
			var base_y := wp.position.y
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(wp, "position:y", base_y + 0.65, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(wp, "position:y", base_y, 0.28).set_delay(0.25).set_trans(Tween.TRANS_BOUNCE)
			tw.tween_property(wp, "rotation_degrees:y", wp.rotation_degrees.y + 360.0, 0.55)
		await get_tree().create_timer(2.3).timeout

	# Final Champion Reveal!
	var rankings := _get_rankings()
	var champ_name := str(rankings[0]["name"]) if not rankings.is_empty() else "Nhà Vô Địch"
	_title_lbl.text = "👑 NHÀ VÔ ĐỊCH: %s!" % champ_name
	_award_lbl.text = "Chúc mừng chiến thắng chung cuộc trên Đảo Nhiệt Đới Nổi!"
	_winner_cup.visible = true
	_confetti.emitting = true
	_celebrating = true
	_refresh_table(true)
	_buttons_row.visible = true


func _get_rankings() -> Array:
	if not GameState.final_rankings.is_empty():
		return GameState.final_rankings
	var fallback := GameState.get_sorted_players()
	for p in fallback:
		p["final_trophies"] = int(p.get("trophies", 0))
	return fallback


func _refresh_table(show_final: bool) -> void:
	for c in _table_box.get_children():
		c.queue_free()

	var rankings := _get_rankings()
	for idx in range(rankings.size()):
		var p: Dictionary = rankings[idx]
		var pid := int(p["id"])
		var trophies := int(p.get("final_trophies", p.get("trophies", 0))) if show_final else int(_displayed_trophies.get(pid, 0))
		var hat_name := str(GameState.get_hat_perk(int(p.get("hat_index", 0)))["name"])
		var st: Dictionary = p.get("stats", {})

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_table_box.add_child(row)

		var rank_l := Label.new()
		rank_l.text = "#%d" % (idx + 1)
		rank_l.custom_minimum_size = Vector2(36, 0)
		rank_l.add_theme_color_override("font_color", Color("#FACC15") if idx == 0 else Color.WHITE)
		row.add_child(rank_l)

		var sw := ColorRect.new()
		sw.color = GameState.get_player_color(int(p.get("color_index", 0)))
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)

		var info_l := Label.new()
		info_l.text = "%s (%s)" % [str(p["name"]), hat_name]
		info_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_l)

		var score_l := Label.new()
		score_l.text = "🏆 %d Cúp  |  🪙 %d Xu  |  ❤ %d HP  |  👣 %d bước" % [
			trophies, int(p.get("coins", 0)), int(p.get("hp", 30)), int(st.get("steps_walked", 0))
		]
		score_l.add_theme_color_override("font_color", Color("#FEF08A"))
		row.add_child(score_l)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	ui_root.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# Top Banner
	var top_panel := PanelContainer.new()
	vbox.add_child(top_panel)
	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 4)
	top_panel.add_child(top_vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 28)
	_title_lbl.add_theme_color_override("font_color", Color("#FACC15"))
	top_vb.add_child(_title_lbl)

	_award_lbl = Label.new()
	_award_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_award_lbl.add_theme_font_size_override("font_size", 16)
	_award_lbl.add_theme_color_override("font_color", Color("#BAE6FD"))
	top_vb.add_child(_award_lbl)

	# Middle Spacer (keeps 3D podium & pawns center stage!)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sp)

	# Bottom Scoreboard + Action Buttons
	var bot_panel := PanelContainer.new()
	vbox.add_child(bot_panel)
	var bot_vb := VBoxContainer.new()
	bot_vb.add_theme_constant_override("separation", 10)
	bot_panel.add_child(bot_vb)

	_table_box = VBoxContainer.new()
	_table_box.add_theme_constant_override("separation", 6)
	bot_vb.add_child(_table_box)

	_buttons_row = HBoxContainer.new()
	_buttons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons_row.add_theme_constant_override("separation", 16)
	bot_vb.add_child(_buttons_row)

	var lobby_btn := Button.new()
	lobby_btn.custom_minimum_size = Vector2(230, 46)
	if NetworkManager.is_host():
		lobby_btn.text = "Quay Về Phòng Chờ"
		PartyTheme.style_button(lobby_btn, Color("#16A34A"), Color("#22C55E"))
		lobby_btn.pressed.connect(func(): NetworkManager.host_return_to_lobby())
	else:
		lobby_btn.text = "Chờ Chủ Phòng về Lobby"
		lobby_btn.disabled = true
	_buttons_row.add_child(lobby_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Về Menu Chính"
	menu_btn.custom_minimum_size = Vector2(200, 46)
	PartyTheme.style_button(menu_btn, Color("#2563EB"), Color("#3B82F6"))
	menu_btn.pressed.connect(func(): NetworkManager.disconnect_session(""))
	_buttons_row.add_child(menu_btn)


func _apply_pawn_color(root: Node, color: Color) -> void:
	for child in root.get_children():
		if child.name == "HatMount":
			continue
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child
			var mesh: Mesh = mi.mesh
			if mesh != null:
				for s_idx in range(mesh.get_surface_count()):
					var mat: Material = mesh.surface_get_material(s_idx)
					if mat != null and "BodyColor" in mat.resource_name:
						var override_mat := StandardMaterial3D.new()
						override_mat.albedo_color = color
						override_mat.roughness = 0.35
						mi.set_surface_override_material(s_idx, override_mat)
		_apply_pawn_color(child, color)
