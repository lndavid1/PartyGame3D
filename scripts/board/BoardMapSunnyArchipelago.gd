extends Node3D

const PAWN_SCENE := preload("res://assets/models/pawn_base.glb")
const HAT_SCENES: Array[PackedScene] = [
	preload("res://assets/models/hat_pirate.glb"),
	preload("res://assets/models/hat_wizard.glb"),
	preload("res://assets/models/hat_engineer.glb"),
	preload("res://assets/models/hat_jester.glb"),
]
const CHEST_SCENE := preload("res://assets/models/trophy_chest.glb")
const DICE_SCENE := preload("res://assets/models/dice_d6.glb")
const PALM_SCENE := preload("res://assets/models/palm_tree.glb")
const ROCK_SCENE := preload("res://assets/models/tropical_rock.glb")
const GRASS_SCENE := preload("res://assets/models/grass_tuft.glb")
const WATER_SHADER := preload("res://assets/materials/stylized_water.gdshader")
const SETTINGS_POPUP_SCENE := preload("res://scenes/ui/SettingsPopup.tscn")

const HAT_MOUNT_Y := 1.18
const DEFAULT_CAM_TARGET := Vector3(3.0, 0.5, 0.0)
const DEFAULT_CAM_YAW := 0.0
const DEFAULT_CAM_PITCH := -0.68
const DEFAULT_CAM_DIST := 26.5

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var key_light: DirectionalLight3D = $KeyLight
@onready var fill_light: DirectionalLight3D = $FillLight
@onready var camera: Camera3D = $Camera3D
@onready var tiles_root: Node3D = $TilesRoot
@onready var props_root: Node3D = $PropsRoot
@onready var pawns_root: Node3D = $PawnsRoot
@onready var multimesh_root: Node3D = $MultiMeshRoot
@onready var hud_root: Control = $CanvasLayer/HUDRoot

var _lighting_ctrl: BoardLightingController
var _settings_popup: CanvasLayer
var _water_mat: ShaderMaterial

var _tiles: Array[BoardTile] = []
var _spawned_pawns: Array[Node3D] = []
var _chest_node: Node3D = null
var _dice_node: Node3D = null

# Camera orbit/free-roam state
var _cam_target := DEFAULT_CAM_TARGET
var _cam_yaw := DEFAULT_CAM_YAW
var _cam_pitch := DEFAULT_CAM_PITCH
var _cam_dist := DEFAULT_CAM_DIST
var _dragging_rmb := false

# HUD refs
var _round_label: Label
var _players_hud_box: HBoxContainer
var _ping_status_label: Label
var _blood_btn: Button
var _perf_panel: PanelContainer
var _perf_label: Label

var _time := 0.0
var _bounce_energy := 0.0
var _perf_timer := 0.0
var _multimesh_count := 0


func _ready() -> void:
	hud_root.theme = PartyTheme.get_theme()
	_build_water_plane()
	_build_30_board_tiles()
	_build_path_connectors_multimesh()
	_build_environment_multimeshes()
	_spawn_featured_props()
	_spawn_board_pawns()

	_lighting_ctrl = BoardLightingController.new()
	_lighting_ctrl.name = "BoardLightingController"
	add_child(_lighting_ctrl)
	_lighting_ctrl.setup(world_env, key_light, fill_light, _water_mat, _tiles)

	_settings_popup = SETTINGS_POPUP_SCENE.instantiate()
	add_child(_settings_popup)

	_build_hud()
	_refresh_hud()
	_update_camera_transform()

	GameState.players_updated.connect(_refresh_hud)
	GameState.blood_moon_changed.connect(_on_blood_moon_changed)
	NetworkManager.ping_counter_updated.connect(_on_ping_counter_updated)
	GraphicsSettings.settings_changed.connect(_sync_perf_visibility)
	_sync_perf_visibility()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_settings_popup.toggle_popup()
		get_viewport().set_input_as_handled()
		return

	if _settings_popup.visible:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_N:
			NetworkManager.request_toggle_blood_moon()
		elif event.keycode == KEY_R:
			_reset_camera()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_rmb = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_cam_dist = clampf(_cam_dist - 1.8, 7.0, 44.0)
			_update_camera_transform()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_cam_dist = clampf(_cam_dist + 1.8, 7.0, 44.0)
			_update_camera_transform()
	elif event is InputEventMouseMotion and _dragging_rmb:
		_cam_yaw -= event.relative.x * 0.0055
		_cam_pitch = clampf(_cam_pitch - event.relative.y * 0.005, -1.35, -0.22)
		_update_camera_transform()


func _process(delta: float) -> void:
	_time += delta
	_bounce_energy = maxf(0.0, _bounce_energy - delta * 2.5)

	# WASD camera panning (no allocations)
	if not _settings_popup.visible:
		var move_x := 0.0
		var move_z := 0.0
		if Input.is_key_pressed(KEY_W):
			move_z -= 1.0
		if Input.is_key_pressed(KEY_S):
			move_z += 1.0
		if Input.is_key_pressed(KEY_A):
			move_x -= 1.0
		if Input.is_key_pressed(KEY_D):
			move_x += 1.0
		if move_x != 0.0 or move_z != 0.0:
			var speed := 15.0 * delta
			var sin_y := sin(_cam_yaw)
			var cos_y := cos(_cam_yaw)
			var dx := (move_x * cos_y + move_z * sin_y) * speed
			var dz := (-move_x * sin_y + move_z * cos_y) * speed
			_cam_target.x = clampf(_cam_target.x + dx, -18.0, 26.0)
			_cam_target.z = clampf(_cam_target.z + dz, -16.0, 16.0)
			_update_camera_transform()

	# Animate pawns
	for i in range(_spawned_pawns.size()):
		var p := _spawned_pawns[i]
		if is_instance_valid(p):
			var bob := sin(_time * 3.1 + float(i) * 1.3) * 0.04
			var pop := sin(_bounce_energy * PI) * 0.55 if _bounce_energy > 0.0 else 0.0
			p.position.y = 0.35 + bob + pop

	# Animate Trophy Chest & Floating Dice
	if is_instance_valid(_chest_node):
		_chest_node.rotation.y = _time * 0.65
		_chest_node.position.y = 0.48 + sin(_time * 2.2) * 0.08
	if is_instance_valid(_dice_node):
		_dice_node.rotation.x = _time * 0.9
		_dice_node.rotation.y = _time * 1.35
		_dice_node.position.y = 2.15 + sin(_time * 2.6) * 0.16

	# Performance stats update (every 0.25s to avoid per-frame string churn)
	if _perf_panel != null and _perf_panel.visible:
		_perf_timer += delta
		if _perf_timer >= 0.25:
			_perf_timer = 0.0
			var fps := Engine.get_frames_per_second()
			var draw_calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var q_name := GraphicsSettings.PRESET_NAMES[int(GraphicsSettings.quality_preset)]
			_perf_label.text = "FPS: %d  |  %s\nDraw Calls: %d  |  Tris: %d\nMultiMesh Batches: %d" % [
				fps, q_name, draw_calls, prims, _multimesh_count
			]


func _reset_camera() -> void:
	_cam_target = DEFAULT_CAM_TARGET
	_cam_yaw = DEFAULT_CAM_YAW
	_cam_pitch = DEFAULT_CAM_PITCH
	_cam_dist = DEFAULT_CAM_DIST
	_update_camera_transform()


func _update_camera_transform() -> void:
	var cos_p := cos(_cam_pitch)
	var offset := Vector3(
		sin(_cam_yaw) * cos_p * _cam_dist,
		-sin(_cam_pitch) * _cam_dist,
		cos(_cam_yaw) * cos_p * _cam_dist
	)
	camera.position = _cam_target + offset
	camera.look_at(_cam_target, Vector3.UP)


# ==============================================================================
# WATER & 30-TILE SUNNY ARCHIPELAGO BOARD GRAPH
# ==============================================================================

func _build_water_plane() -> void:
	var water_mi := MeshInstance3D.new()
	water_mi.name = "StylizedWater"
	var plane := PlaneMesh.new()
	plane.size = Vector2(180.0, 180.0)
	plane.subdivide_width = 48
	plane.subdivide_depth = 48
	water_mi.mesh = plane
	water_mi.position = Vector3(4.0, -0.78, 0.0)

	_water_mat = ShaderMaterial.new()
	_water_mat.shader = WATER_SHADER
	water_mi.material_override = _water_mat
	add_child(water_mi)


func _build_30_board_tiles() -> void:
	# Exact 30 tiles (0..29) forming a closed main loop (0..21) + 2 strategic shortcut branches:
	# Branch A (22..27): East Shortcut Island across wooden bridges (shortens path by ~5 steps, heavy RED/CHAOS)
	# Branch B (28..29): West Inner Cut (saves 4 steps, RED + CHAOS risk)
	var defs: Array[Dictionary] = [
		# Main Loop (0..21) on Main Island (Y = 0.0)
		{"id": 0,  "type": "START",       "pos": Vector3(-2.0, 0.0,  8.6), "next": [1],      "short": false},
		{"id": 1,  "type": "BLUE",        "pos": Vector3( 1.2, 0.0,  8.4), "next": [2],      "short": false},
		{"id": 2,  "type": "BLUE",        "pos": Vector3( 4.4, 0.0,  7.6), "next": [3],      "short": false},
		{"id": 3,  "type": "ITEM",        "pos": Vector3( 7.2, 0.0,  6.0), "next": [4],      "short": false},
		{"id": 4,  "type": "BLUE",        "pos": Vector3( 9.4, 0.0,  3.6), "next": [5, 22],  "short": false}, # Junction 1 -> East Bridge Shortcut
		{"id": 5,  "type": "BLUE",        "pos": Vector3( 8.6, 0.0,  0.4), "next": [6],      "short": false},
		{"id": 6,  "type": "SHOP",        "pos": Vector3( 6.6, 0.0, -2.2), "next": [7],      "short": false},
		{"id": 7,  "type": "BLUE",        "pos": Vector3( 8.6, 0.0, -4.8), "next": [8],      "short": false},
		{"id": 8,  "type": "ITEM",        "pos": Vector3( 6.8, 0.0, -7.4), "next": [9],      "short": false},
		{"id": 9,  "type": "CHEST_SPAWN", "pos": Vector3( 3.6, 0.0, -8.7), "next": [10],     "short": false},
		{"id": 10, "type": "BLUE",        "pos": Vector3( 0.2, 0.0, -9.1), "next": [11],     "short": false},
		{"id": 11, "type": "RED",         "pos": Vector3(-3.2, 0.0, -9.0), "next": [12],     "short": false},
		{"id": 12, "type": "ITEM",        "pos": Vector3(-6.4, 0.0, -8.2), "next": [13, 28], "short": false}, # Junction 2 -> West Inner Shortcut
		{"id": 13, "type": "BLUE",        "pos": Vector3(-9.4, 0.0, -6.6), "next": [14],     "short": false},
		{"id": 14, "type": "CHAOS",       "pos": Vector3(-11.6, 0.0, -4.2),"next": [15],     "short": false},
		{"id": 15, "type": "BLUE",        "pos": Vector3(-12.9, 0.0, -1.2),"next": [16],     "short": false},
		{"id": 16, "type": "CHEST_SPAWN", "pos": Vector3(-13.0, 0.0,  2.0),"next": [17],     "short": false},
		{"id": 17, "type": "RED",         "pos": Vector3(-11.8, 0.0,  5.0),"next": [18],     "short": false},
		{"id": 18, "type": "BLUE",        "pos": Vector3(-9.4, 0.0,  7.2), "next": [19],     "short": false},
		{"id": 19, "type": "ITEM",        "pos": Vector3(-6.6, 0.0,  8.3), "next": [20],     "short": false},
		{"id": 20, "type": "BLUE",        "pos": Vector3(-4.4, 0.0,  8.7), "next": [21],     "short": false},
		{"id": 21, "type": "BLUE",        "pos": Vector3(-4.0, 0.0,  6.0), "next": [0],      "short": false},

		# Branch A (22..27): East Shortcut Island across bridges (high risk RED/CHAOS)
		{"id": 22, "type": "RED",         "pos": Vector3(16.2, 0.0,  3.6), "next": [23],     "short": true},
		{"id": 23, "type": "CHAOS",       "pos": Vector3(19.6, 0.0,  4.4), "next": [24],     "short": true},
		{"id": 24, "type": "RED",         "pos": Vector3(22.2, 0.0,  1.6), "next": [25],     "short": true},
		{"id": 25, "type": "CHEST_SPAWN", "pos": Vector3(22.2, 0.0, -1.6), "next": [26],     "short": true},
		{"id": 26, "type": "CHAOS",       "pos": Vector3(19.6, 0.0, -4.4), "next": [27],     "short": true},
		{"id": 27, "type": "RED",         "pos": Vector3(16.2, 0.0, -3.6), "next": [7],      "short": true},

		# Branch B (28..29): Inner West Shortcut (high risk cut)
		{"id": 28, "type": "RED",         "pos": Vector3(-7.6, 0.0, -3.2), "next": [29],     "short": true},
		{"id": 29, "type": "CHAOS",       "pos": Vector3(-7.8, 0.0,  2.4), "next": [18],     "short": true},
	]

	_tiles.clear()
	for d in defs:
		var tile := BoardTile.new()
		tile.name = "Tile_%02d" % int(d["id"])
		tile.tile_id = int(d["id"])
		tile.tile_type = str(d["type"])
		tile.is_shortcut_branch = bool(d["short"])
		tile.position = d["pos"]
		tiles_root.add_child(tile)
		_tiles.append(tile)

	# Wire NodePath references for graph edges
	for i in range(defs.size()):
		var tile := _tiles[i]
		var paths: Array[NodePath] = []
		for nxt_id in defs[i]["next"]:
			paths.append(tile.get_path_to(_tiles[int(nxt_id)]))
		tile.next_tiles = paths


func _build_path_connectors_multimesh() -> void:
	# Collect stepping-stone dot transforms along every directed edge
	var dot_transforms: Array[Transform3D] = []
	var dot_colors: Array[Color] = []

	for tile in _tiles:
		for np in tile.next_tiles:
			var target := tile.get_node_or_null(np) as BoardTile
			if target == null:
				continue
			var a := tile.position + Vector3(0.0, 0.14, 0.0)
			var b := target.position + Vector3(0.0, 0.14, 0.0)
			var dist := a.distance_to(b)
			var steps := maxi(2, int(dist / 1.15))
			var col := Color("#FB923C") if (tile.is_shortcut_branch or target.is_shortcut_branch) else Color("#FEF08A")
			for s in range(1, steps):
				var frac := float(s) / float(steps)
				var pos := a.lerp(b, frac)
				# Slight arch over bridges
				if pos.x > 10.5 and pos.x < 15.5:
					pos.y += 0.25
				dot_transforms.append(Transform3D(Basis.IDENTITY, pos))
				dot_colors.append(col)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.26
	cyl.height = 0.10
	cyl.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.86, 0.36)
	mat.emission_energy_multiplier = 0.55
	cyl.material = mat
	mm.mesh = cyl
	mm.instance_count = dot_transforms.size()
	for i in range(dot_transforms.size()):
		mm.set_instance_transform(i, dot_transforms[i])
		mm.set_instance_color(i, dot_colors[i])

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "PathConnectorsMultiMesh"
	mmi.multimesh = mm
	multimesh_root.add_child(mmi)
	_multimesh_count += 1


func _extract_first_mesh(scene: PackedScene) -> Mesh:
	var tmp := scene.instantiate()
	var found := _find_mesh_recursive(tmp)
	tmp.free()
	return found


func _find_mesh_recursive(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for c in node.get_children():
		var m := _find_mesh_recursive(c)
		if m != null:
			return m
	return null


func _is_clear_of_tiles(pos: Vector3, min_dist: float) -> bool:
	# Keep clear of all 30 tiles, bridges, central totem hill, and shop tent
	for tile in _tiles:
		if Vector2(pos.x - tile.position.x, pos.z - tile.position.z).length() < min_dist:
			return false
	if pos.x > 9.5 and pos.x < 16.0 and absf(pos.z) < 5.2:
		return false
	if Vector2(pos.x - 4.0, pos.z + 2.2).length() < 3.0:
		return false
	return true


func _build_environment_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202602

	# 1. Palm Trees (22 trees around island perimeter)
	var palm_spots: Array[Vector3] = [
		Vector3(-12.5, 0.0, -7.8), Vector3(-14.2, 0.0, -1.5), Vector3(-13.8, 0.0, 5.5),
		Vector3(-9.5, 0.0, 9.6), Vector3(-0.5, 0.0, 10.6), Vector3(5.8, 0.0, 9.4),
		Vector3(10.2, 0.0, 6.2), Vector3(10.0, 0.0, -7.0), Vector3(5.2, 0.0, -10.5),
		Vector3(-1.8, 0.0, -11.0), Vector3(-8.2, 0.0, -9.8), Vector3(-4.2, 0.0, -5.2),
		Vector3(2.8, 0.0, -5.4), Vector3(3.4, 0.0, 4.4), Vector3(-4.8, 0.0, 3.8),
		# Shortcut Island palms
		Vector3(17.5, 0.0, 6.4), Vector3(23.2, 0.0, 4.2), Vector3(24.0, 0.0, 0.0),
		Vector3(23.0, 0.0, -4.5), Vector3(17.5, 0.0, -6.4), Vector3(19.4, 0.0, 0.0),
		Vector3(11.0, 0.0, 0.2),
	]
	_spawn_multimesh("PalmTreesMultiMesh", _extract_first_mesh(PALM_SCENE), palm_spots, rng, 0.85, 1.18)

	# 2. Tropical Rocks (24 clusters around shores & central hill)
	var rock_spots: Array[Vector3] = [
		Vector3(-4.8, 0.2, -1.4), Vector3(0.9, 0.2, -1.6), Vector3(-1.8, 0.2, 3.0),
		Vector3(-4.5, 0.2, 2.2), Vector3(1.2, 0.2, 2.4), Vector3(-13.8, -0.1, -6.2),
		Vector3(-14.4, -0.1, 3.2), Vector3(-10.8, -0.1, 8.8), Vector3(-3.0, -0.1, 10.8),
		Vector3(7.6, -0.1, 8.2), Vector3(10.8, -0.1, 1.8), Vector3(10.5, -0.1, -1.8),
		Vector3(8.5, -0.1, -8.8), Vector3(1.8, -0.1, -11.2), Vector3(-5.0, -0.1, -10.8),
		Vector3(-11.2, -0.1, -8.4), Vector3(15.6, -0.1, 5.8), Vector3(21.4, -0.1, 6.0),
		Vector3(24.2, -0.1, 2.2), Vector3(24.2, -0.1, -2.4), Vector3(21.4, -0.1, -6.0),
		Vector3(15.8, -0.1, -5.8), Vector3(18.6, 0.0, 1.4), Vector3(18.6, 0.0, -1.4),
	]
	_spawn_multimesh("TropicalRocksMultiMesh", _extract_first_mesh(ROCK_SCENE), rock_spots, rng, 0.72, 1.25)

	# 3. Grass Tufts (68 clusters scattered on open grass, never overlapping tiles)
	var grass_spots: Array[Vector3] = []
	var attempts := 0
	while grass_spots.size() < 68 and attempts < 600:
		attempts += 1
		var use_shortcut := (attempts % 4 == 0)
		var pos := Vector3.ZERO
		if use_shortcut:
			var ang := rng.randf_range(0.0, TAU)
			var rad := sqrt(rng.randf()) * 4.7
			pos = Vector3(19.5 + cos(ang) * rad * 0.9, 0.0, sin(ang) * rad * 1.15)
		else:
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(3.8, 11.4)
			pos = Vector3(-2.0 + cos(ang) * rad * 1.05, 0.0, sin(ang) * rad * 0.90)
		if _is_clear_of_tiles(pos, 1.75):
			grass_spots.append(pos)
	_spawn_multimesh("GrassTuftsMultiMesh", _extract_first_mesh(GRASS_SCENE), grass_spots, rng, 0.8, 1.35)


func _spawn_multimesh(node_name: String, mesh: Mesh, positions: Array[Vector3], rng: RandomNumberGenerator, min_s: float, max_s: float) -> void:
	if mesh == null or positions.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = positions.size()
	for i in range(positions.size()):
		var rot_y := rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(min_s, max_s)
		var basis := Basis(Vector3.UP, rot_y).scaled(Vector3(sc, sc, sc))
		mm.set_instance_transform(i, Transform3D(basis, positions[i]))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	multimesh_root.add_child(mmi)
	_multimesh_count += 1


func _spawn_featured_props() -> void:
	# Trophy Chest on CHEST_SPAWN tile 9
	var chest_tile := _tiles[9]
	_chest_node = CHEST_SCENE.instantiate()
	_chest_node.name = "PreviewTrophyChest"
	_chest_node.position = chest_tile.position + Vector3(0.0, 0.48, 0.0)
	props_root.add_child(_chest_node)

	# Floating D6 Dice above START tile 0
	var start_tile := _tiles[0]
	_dice_node = DICE_SCENE.instantiate()
	_dice_node.name = "PreviewDiceD6"
	_dice_node.position = start_tile.position + Vector3(0.0, 2.15, 0.0)
	props_root.add_child(_dice_node)


func _spawn_board_pawns() -> void:
	for child in pawns_root.get_children():
		child.queue_free()
	_spawned_pawns.clear()

	var start_tile := _tiles[0]
	var sorted_players := GameState.get_sorted_players()
	if sorted_players.is_empty():
		# Fallback preview when running scene directly in editor
		for s in range(4):
			sorted_players.append(GameState.create_player_dict(s + 1, "Player %d" % (s + 1), s, false, s, true, s))

	for p in sorted_players:
		var seat := clampi(int(p.get("seat_index", 0)), 0, 3)
		var color := GameState.get_player_color(int(p.get("color_index", 0)))
		var hat_idx := clampi(int(p.get("hat_index", seat)), 0, HAT_SCENES.size() - 1)

		var pawn: Node3D = PAWN_SCENE.instantiate()
		pawn.position = start_tile.get_stand_position(seat)
		pawn.rotation_degrees.y = 180.0
		pawns_root.add_child(pawn)
		_apply_pawn_color(pawn, color)

		var hat_mount := Node3D.new()
		hat_mount.name = "HatMount"
		hat_mount.position = Vector3(0.0, HAT_MOUNT_Y, 0.0)
		pawn.add_child(hat_mount)
		var hat_inst := HAT_SCENES[hat_idx].instantiate()
		hat_mount.add_child(hat_inst)

		var lbl := Label3D.new()
		lbl.text = str(p.get("name", "Player")) + (" [BOT]" if bool(p.get("is_bot", false)) else "")
		lbl.position = Vector3(0.0, 1.92, 0.0)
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


# ==============================================================================
# HUD & CONTROLS
# ==============================================================================

func _build_hud() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	hud_root.add_child(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(main_vbox)

	# TOP BAR: Round + 4 Player HUD Cards + Performance Overlay
	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 10)
	main_vbox.add_child(top_hbox)

	var round_panel := PanelContainer.new()
	top_hbox.add_child(round_panel)
	var round_vb := VBoxContainer.new()
	round_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	round_panel.add_child(round_vb)

	var map_lbl := Label.new()
	map_lbl.text = "ĐẢO NHIỆT ĐỚI NỔI"
	map_lbl.add_theme_font_size_override("font_size", 11)
	map_lbl.add_theme_color_override("font_color", Color("#7DD3FC"))
	round_vb.add_child(map_lbl)

	_round_label = Label.new()
	_round_label.text = "Vòng: 1/10"
	_round_label.add_theme_font_size_override("font_size", 20)
	_round_label.add_theme_color_override("font_color", Color("#FACC15"))
	round_vb.add_child(_round_label)

	_players_hud_box = HBoxContainer.new()
	_players_hud_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_hud_box.add_theme_constant_override("separation", 8)
	top_hbox.add_child(_players_hud_box)

	# Top-right Performance Overlay
	_perf_panel = PanelContainer.new()
	_perf_panel.custom_minimum_size = Vector2(235, 0)
	top_hbox.add_child(_perf_panel)
	_perf_label = Label.new()
	_perf_label.text = "FPS: --\nDraw Calls: --"
	_perf_label.add_theme_font_size_override("font_size", 12)
	_perf_label.add_theme_color_override("font_color", Color("#86EFAC"))
	_perf_panel.add_child(_perf_label)

	# Middle Spacer
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(spacer)

	# Camera help hint
	var cam_hint := Label.new()
	cam_hint.text = "Camera: [WASD] Di chuyển  •  [Giữ Chuột Phải] Xoay  •  [Cuộn Chuột] Zoom  •  [R] Toàn cảnh  •  [N] Huyết Nguyệt  •  [Esc] Đồ Họa"
	cam_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cam_hint.add_theme_font_size_override("font_size", 13)
	cam_hint.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 0.9))
	main_vbox.add_child(cam_hint)

	# Bottom Control Bar
	var bottom_panel := PanelContainer.new()
	main_vbox.add_child(bottom_panel)

	var bot_hbox := HBoxContainer.new()
	bot_hbox.add_theme_constant_override("separation", 10)
	bottom_panel.add_child(bot_hbox)

	var ping_btn := Button.new()
	ping_btn.text = "Test Ping Đồng Bộ"
	PartyTheme.style_button(ping_btn, Color("#0284C7"), Color("#0EA5E9"))
	ping_btn.pressed.connect(func(): NetworkManager.request_test_ping())
	bot_hbox.add_child(ping_btn)

	_blood_btn = Button.new()
	_blood_btn.text = "🌙 Đêm Huyết Nguyệt (N)"
	PartyTheme.style_button(_blood_btn, Color("#991B1B"), Color("#DC2626"))
	_blood_btn.pressed.connect(func(): NetworkManager.request_toggle_blood_moon())
	bot_hbox.add_child(_blood_btn)

	var gfx_btn := Button.new()
	gfx_btn.text = "⚙ Đồ Họa (Esc)"
	PartyTheme.style_button(gfx_btn, Color("#0F766E"), Color("#14B8A6"))
	gfx_btn.pressed.connect(func(): _settings_popup.open_popup())
	bot_hbox.add_child(gfx_btn)

	var reset_cam_btn := Button.new()
	reset_cam_btn.text = "Toàn cảnh (R)"
	PartyTheme.style_button(reset_cam_btn, Color("#475569"), Color("#64748B"))
	reset_cam_btn.pressed.connect(_reset_camera)
	bot_hbox.add_child(reset_cam_btn)

	_ping_status_label = Label.new()
	_ping_status_label.text = "Ping: 0"
	_ping_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ping_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ping_status_label.add_theme_font_size_override("font_size", 14)
	bot_hbox.add_child(_ping_status_label)

	var return_btn := Button.new()
	if NetworkManager.is_host():
		return_btn.text = "Quay về Lobby"
		PartyTheme.style_button(return_btn, Color("#D97706"), Color("#F59E0B"))
		return_btn.pressed.connect(func(): NetworkManager.host_return_to_lobby())
	else:
		return_btn.text = "Chờ Chủ phòng"
		return_btn.disabled = true
	bot_hbox.add_child(return_btn)


func _refresh_hud() -> void:
	var total_rounds := int(GameState.match_settings.get("total_rounds", 10))
	_round_label.text = "Vòng: %d/%d" % [GameState.current_round, total_rounds]

	for c in _players_hud_box.get_children():
		c.queue_free()

	for p in GameState.get_sorted_players():
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col := GameState.get_player_color(int(p.get("color_index", 0)))
		var hat_info := GameState.get_hat_perk(int(p.get("hat_index", 0)))

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.14, 0.25, 0.90)
		sb.border_color = col
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		card.add_theme_stylebox_override("panel", sb)
		_players_hud_box.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		card.add_child(vb)

		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 6)
		vb.add_child(header)

		var swatch := ColorRect.new()
		swatch.color = col
		swatch.custom_minimum_size = Vector2(12, 12)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		header.add_child(swatch)

		var name_lbl := Label.new()
		var kind := "BOT" if bool(p.get("is_bot", false)) else "Người"
		name_lbl.text = "%s (%s)" % [str(p.get("name", "Player")), kind]
		name_lbl.add_theme_font_size_override("font_size", 14)
		header.add_child(name_lbl)

		var hat_lbl := Label.new()
		hat_lbl.text = str(hat_info["name"])
		hat_lbl.add_theme_font_size_override("font_size", 11)
		hat_lbl.add_theme_color_override("font_color", Color("#FDE047"))
		vb.add_child(hat_lbl)

		var stats_lbl := Label.new()
		stats_lbl.text = "Xu: %d | Cúp: %d | HP: %d" % [
			int(p.get("coins", 10)),
			int(p.get("trophies", 0)),
			int(p.get("hp", 30)),
		]
		stats_lbl.add_theme_font_size_override("font_size", 12)
		stats_lbl.add_theme_color_override("font_color", Color("#E2E8F0"))
		vb.add_child(stats_lbl)


func _on_blood_moon_changed(enabled: bool) -> void:
	if _blood_btn == null:
		return
	if enabled:
		_blood_btn.text = "☀ Ban Ngày (N)"
		PartyTheme.style_button(_blood_btn, Color("#D97706"), Color("#F59E0B"))
	else:
		_blood_btn.text = "🌙 Đêm Huyết Nguyệt (N)"
		PartyTheme.style_button(_blood_btn, Color("#991B1B"), Color("#DC2626"))


func _on_ping_counter_updated(new_count: int, last_sender_name: String) -> void:
	_ping_status_label.text = "Ping: %d (%s)" % [new_count, last_sender_name]
	_ping_status_label.add_theme_color_override("font_color", Color("#86EFAC"))
	_bounce_energy = 1.0


func _sync_perf_visibility() -> void:
	if _perf_panel != null:
		_perf_panel.visible = GraphicsSettings.show_fps_overlay
