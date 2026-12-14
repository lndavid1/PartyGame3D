extends Node3D

const PAWN_SCENE := preload("res://assets/models/pawn_base.glb")
const HAT_SCENES: Array[PackedScene] = [
	preload("res://assets/models/hat_pirate.glb"),
	preload("res://assets/models/hat_wizard.glb"),
	preload("res://assets/models/hat_engineer.glb"),
	preload("res://assets/models/hat_jester.glb"),
]
const CHEST_SCENE := preload("res://assets/models/trophy_chest.glb")
const PALM_SCENE := preload("res://assets/models/palm_tree.glb")
const ROCK_SCENE := preload("res://assets/models/tropical_rock.glb")
const GRASS_SCENE := preload("res://assets/models/grass_tuft.glb")
const WATER_SHADER := preload("res://assets/materials/stylized_water.gdshader")
const SETTINGS_POPUP_SCENE := preload("res://scenes/ui/SettingsPopup.tscn")
const BOARD_HUD_SCENE := preload("res://scenes/ui/BoardHUD.tscn")
const QUICK_DRAW_SCENE := preload("res://scenes/ui/QuickDrawOverlay.tscn")

const HAT_MOUNT_Y := 1.18

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var key_light: DirectionalLight3D = $KeyLight
@onready var fill_light: DirectionalLight3D = $FillLight
@onready var camera: Camera3D = $Camera3D
@onready var tiles_root: Node3D = $TilesRoot
@onready var props_root: Node3D = $PropsRoot
@onready var pawns_root: Node3D = $PawnsRoot
@onready var multimesh_root: Node3D = $MultiMeshRoot

var _lighting_ctrl: BoardLightingController
var _cam_rig: BoardCameraRig
var _dice_ctrl: Dice3DController
var _game_mgr: BoardGameManager
var _hud: CanvasLayer
var _quick_draw: CanvasLayer
var _settings_popup: CanvasLayer
var _water_mat: ShaderMaterial

var _tiles: Array[BoardTile] = []
var _pawns_by_id: Dictionary = {}
var _step_labels_by_id: Dictionary = {}
var _chest_node: Node3D = null

var _time := 0.0
var _perf_timer := 0.0
var _multimesh_count := 0


func _ready() -> void:
	_build_water_plane()
	_build_30_board_tiles()
	_build_path_connectors_multimesh()
	_build_environment_multimeshes()
	_spawn_chest_and_dice()
	_spawn_board_pawns()

	_lighting_ctrl = BoardLightingController.new()
	_lighting_ctrl.name = "BoardLightingController"
	add_child(_lighting_ctrl)
	_lighting_ctrl.setup(world_env, key_light, fill_light, _water_mat, _tiles)

	_cam_rig = BoardCameraRig.new()
	_cam_rig.name = "BoardCameraRig"
	add_child(_cam_rig)
	_cam_rig.setup(camera)

	_hud = BOARD_HUD_SCENE.instantiate()
	add_child(_hud)

	_quick_draw = QUICK_DRAW_SCENE.instantiate()
	add_child(_quick_draw)

	_settings_popup = SETTINGS_POPUP_SCENE.instantiate()
	add_child(_settings_popup)

	_hud.overview_toggled.connect(_on_toggle_overview)
	_hud.settings_pressed.connect(func(): _settings_popup.open_popup())

	_game_mgr = BoardGameManager.new()
	_game_mgr.name = "BoardGameManager"
	add_child(_game_mgr)
	_game_mgr.setup({
		"map": self,
		"tiles": _tiles,
		"pawns": _pawns_by_id,
		"step_labels": _step_labels_by_id,
		"chest": _chest_node,
		"dice": _dice_ctrl,
		"cam_rig": _cam_rig,
		"hud": _hud,
		"quick_draw": _quick_draw,
		"lighting": _lighting_ctrl,
	})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_settings_popup.toggle_popup()
		get_viewport().set_input_as_handled()
		return

	if _settings_popup.visible:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			_on_toggle_overview()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_R and _cam_rig.is_overview_mode:
			_cam_rig.reset_overview()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_F9:
			# Hidden dev shortcut for testing Blood Moon lighting
			NetworkManager.request_toggle_blood_moon()
			return

	_cam_rig.handle_input(event)
	_game_mgr.handle_input(event, _settings_popup.visible or _quick_draw.visible)


func _process(delta: float) -> void:
	_time += delta
	_cam_rig.update(delta, _settings_popup.visible or _quick_draw.visible)

	if is_instance_valid(_chest_node):
		_chest_node.rotation.y = _time * 0.65

	_perf_timer += delta
	if _perf_timer >= 0.25:
		_perf_timer = 0.0
		_hud.update_perf_stats(
			Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			_multimesh_count
		)


func _on_toggle_overview() -> void:
	_cam_rig.toggle_overview_mode()
	_hud.set_overview_state(_cam_rig.is_overview_mode)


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
	var defs: Array[Dictionary] = [
		{"id": 0,  "type": "START",       "pos": Vector3(-2.0, 0.0,  8.6), "next": [1],      "short": false},
		{"id": 1,  "type": "BLUE",        "pos": Vector3( 1.2, 0.0,  8.4), "next": [2],      "short": false},
		{"id": 2,  "type": "BLUE",        "pos": Vector3( 4.4, 0.0,  7.6), "next": [3],      "short": false},
		{"id": 3,  "type": "ITEM",        "pos": Vector3( 7.2, 0.0,  6.0), "next": [4],      "short": false},
		{"id": 4,  "type": "BLUE",        "pos": Vector3( 9.4, 0.0,  3.6), "next": [5, 22],  "short": false},
		{"id": 5,  "type": "BLUE",        "pos": Vector3( 8.6, 0.0,  0.4), "next": [6],      "short": false},
		{"id": 6,  "type": "SHOP",        "pos": Vector3( 6.6, 0.0, -2.2), "next": [7],      "short": false},
		{"id": 7,  "type": "BLUE",        "pos": Vector3( 8.6, 0.0, -4.8), "next": [8],      "short": false},
		{"id": 8,  "type": "ITEM",        "pos": Vector3( 6.8, 0.0, -7.4), "next": [9],      "short": false},
		{"id": 9,  "type": "CHEST_SPAWN", "pos": Vector3( 3.6, 0.0, -8.7), "next": [10],     "short": false},
		{"id": 10, "type": "BLUE",        "pos": Vector3( 0.2, 0.0, -9.1), "next": [11],     "short": false},
		{"id": 11, "type": "RED",         "pos": Vector3(-3.2, 0.0, -9.0), "next": [12],     "short": false},
		{"id": 12, "type": "ITEM",        "pos": Vector3(-6.4, 0.0, -8.2), "next": [13, 28], "short": false},
		{"id": 13, "type": "BLUE",        "pos": Vector3(-9.4, 0.0, -6.6), "next": [14],     "short": false},
		{"id": 14, "type": "CHAOS",       "pos": Vector3(-11.6, 0.0, -4.2),"next": [15],     "short": false},
		{"id": 15, "type": "BLUE",        "pos": Vector3(-12.9, 0.0, -1.2),"next": [16],     "short": false},
		{"id": 16, "type": "CHEST_SPAWN", "pos": Vector3(-13.0, 0.0,  2.0),"next": [17],     "short": false},
		{"id": 17, "type": "RED",         "pos": Vector3(-11.8, 0.0,  5.0),"next": [18],     "short": false},
		{"id": 18, "type": "BLUE",        "pos": Vector3(-9.4, 0.0,  7.2), "next": [19],     "short": false},
		{"id": 19, "type": "ITEM",        "pos": Vector3(-6.6, 0.0,  8.3), "next": [20],     "short": false},
		{"id": 20, "type": "BLUE",        "pos": Vector3(-4.4, 0.0,  8.7), "next": [21],     "short": false},
		{"id": 21, "type": "BLUE",        "pos": Vector3(-4.0, 0.0,  6.0), "next": [0],      "short": false},
		# Branch A (22..27): East Shortcut Island
		{"id": 22, "type": "RED",         "pos": Vector3(16.2, 0.0,  3.6), "next": [23],     "short": true},
		{"id": 23, "type": "CHAOS",       "pos": Vector3(19.6, 0.0,  4.4), "next": [24],     "short": true},
		{"id": 24, "type": "RED",         "pos": Vector3(22.2, 0.0,  1.6), "next": [25],     "short": true},
		{"id": 25, "type": "CHEST_SPAWN", "pos": Vector3(22.2, 0.0, -1.6), "next": [26],     "short": true},
		{"id": 26, "type": "CHAOS",       "pos": Vector3(19.6, 0.0, -4.4), "next": [27],     "short": true},
		{"id": 27, "type": "RED",         "pos": Vector3(16.2, 0.0, -3.6), "next": [7],      "short": true},
		# Branch B (28..29): West Inner Cut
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

	for i in range(defs.size()):
		var tile := _tiles[i]
		var paths: Array[NodePath] = []
		for nxt_id in defs[i]["next"]:
			paths.append(tile.get_path_to(_tiles[int(nxt_id)]))
		tile.next_tiles = paths


func _build_path_connectors_multimesh() -> void:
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

	var palm_spots: Array[Vector3] = [
		Vector3(-12.5, 0.0, -7.8), Vector3(-14.2, 0.0, -1.5), Vector3(-13.8, 0.0, 5.5),
		Vector3(-9.5, 0.0, 9.6), Vector3(-0.5, 0.0, 10.6), Vector3(5.8, 0.0, 9.4),
		Vector3(10.2, 0.0, 6.2), Vector3(10.0, 0.0, -7.0), Vector3(5.2, 0.0, -10.5),
		Vector3(-1.8, 0.0, -11.0), Vector3(-8.2, 0.0, -9.8), Vector3(-4.2, 0.0, -5.2),
		Vector3(2.8, 0.0, -5.4), Vector3(3.4, 0.0, 4.4), Vector3(-4.8, 0.0, 3.8),
		Vector3(17.5, 0.0, 6.4), Vector3(23.2, 0.0, 4.2), Vector3(24.0, 0.0, 0.0),
		Vector3(23.0, 0.0, -4.5), Vector3(17.5, 0.0, -6.4), Vector3(19.4, 0.0, 0.0),
		Vector3(11.0, 0.0, 0.2),
	]
	_spawn_multimesh("PalmTreesMultiMesh", _extract_first_mesh(PALM_SCENE), palm_spots, rng, 0.85, 1.18)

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


func _spawn_chest_and_dice() -> void:
	var chest_tile := _tiles[GameState.active_chest_tile_id]
	_chest_node = CHEST_SCENE.instantiate()
	_chest_node.name = "ActiveTrophyChest"
	_chest_node.position = chest_tile.position + Vector3(0.0, 0.45, 0.0)
	props_root.add_child(_chest_node)

	_dice_ctrl = Dice3DController.new()
	_dice_ctrl.name = "Dice3DController"
	props_root.add_child(_dice_ctrl)


func _spawn_board_pawns() -> void:
	for child in pawns_root.get_children():
		child.queue_free()
	_pawns_by_id.clear()
	_step_labels_by_id.clear()

	if GameState.players.is_empty():
		NetworkManager.start_local_mode()

	var start_tile := _tiles[0]
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray(["Segoe UI", "Arial", "Tahoma"])

	for p in GameState.get_sorted_players():
		var pid := int(p["id"])
		var seat := clampi(int(p.get("seat_index", 0)), 0, 3)
		var color := GameState.get_player_color(int(p.get("color_index", 0)))
		var hat_idx := clampi(int(p.get("hat_index", seat)), 0, HAT_SCENES.size() - 1)

		var pawn: Node3D = PAWN_SCENE.instantiate()
		pawn.name = "Pawn_%d" % pid
		pawn.position = start_tile.get_stand_position(seat)
		pawn.rotation_degrees.y = 180.0
		pawns_root.add_child(pawn)
		_apply_pawn_color(pawn, color)

		var hat_mount := Node3D.new()
		hat_mount.name = "HatMount"
		hat_mount.position = Vector3(0.0, HAT_MOUNT_Y, 0.0)
		pawn.add_child(hat_mount)
		hat_mount.add_child(HAT_SCENES[hat_idx].instantiate())

		var name_lbl := Label3D.new()
		name_lbl.text = str(p.get("name", "Player"))
		name_lbl.position = Vector3(0.0, 1.92, 0.0)
		name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_lbl.font_size = 38
		name_lbl.outline_size = 9
		name_lbl.outline_modulate = Color(0.04, 0.06, 0.12, 0.94)
		name_lbl.pixel_size = 0.0052
		name_lbl.font = sys_font
		pawn.add_child(name_lbl)

		var step_lbl := Label3D.new()
		step_lbl.text = ""
		step_lbl.visible = false
		step_lbl.position = Vector3(0.0, 2.38, 0.0)
		step_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		step_lbl.font_size = 76
		step_lbl.outline_size = 16
		step_lbl.modulate = Color("#FACC15")
		step_lbl.outline_modulate = Color(0.05, 0.05, 0.10, 0.98)
		step_lbl.pixel_size = 0.0068
		step_lbl.font = sys_font
		pawn.add_child(step_lbl)

		_pawns_by_id[pid] = pawn
		_step_labels_by_id[pid] = step_lbl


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
