extends Node3D

const PAWN_SCENE := preload("res://assets/models/pawn_base.glb")

@export var pan_camera: bool = false
@export var show_demo_pawns: bool = false

@onready var camera: Camera3D = $Camera3D
@onready var markers: Array[Marker3D] = [
	$PedestalMarker0,
	$PedestalMarker1,
	$PedestalMarker2,
	$PedestalMarker3,
]

var _seat_pawns: Dictionary = {} # seat_index (int) -> Dictionary { "root": Node3D, "model": Node3D, "label": Label3D, "ready": bool, "jump_y": float, "spin_y": float }
var _time: float = 0.0
var _base_cam_pos: Vector3 = Vector3(0.0, 3.1, 7.6)
var _cam_target: Vector3 = Vector3(0.0, 0.9, -0.4)


func _ready() -> void:
	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null:
		GraphicsSettings.apply_to_environment(world_env.environment)
	_base_cam_pos = camera.position
	camera.look_at(_cam_target, Vector3.UP)
	if not GameState.players_updated.is_connected(_refresh_pawns):
		GameState.players_updated.connect(_refresh_pawns)
	_refresh_pawns()


func _process(delta: float) -> void:
	_time += delta

	if pan_camera:
		var angle := sin(_time * 0.35) * 0.32
		var radius := 7.6
		camera.position = Vector3(
			sin(angle) * radius,
			3.1 + sin(_time * 0.5) * 0.18,
			cos(angle) * radius
		)
		camera.look_at(_cam_target, Vector3.UP)

	# Gentle idle bobbing for all active pawns
	for seat_idx in _seat_pawns.keys():
		var info: Dictionary = _seat_pawns[seat_idx]
		var model: Node3D = info["model"]
		var base_rot_y: float = info["base_rot_y"]
		if is_instance_valid(model):
			var bob := sin(_time * 3.2 + float(seat_idx) * 1.35) * 0.045
			var jump_y: float = float(info.get("jump_y", 0.0))
			var spin_y: float = float(info.get("spin_y", 0.0))
			model.position.y = bob + jump_y
			model.rotation.y = base_rot_y + spin_y


func _refresh_pawns() -> void:
	var desired_seats: Dictionary = {}

	if show_demo_pawns and GameState.players.is_empty():
		var demo_names := ["Đỏ", "Xanh", "Vàng", "Lá"]
		for seat in range(4):
			desired_seats[seat] = {
				"name": demo_names[seat],
				"color_index": seat,
				"is_bot": false,
				"is_ready": false,
			}
	else:
		for seat in range(4):
			var p := GameState.get_player_by_seat(seat)
			if not p.is_empty():
				desired_seats[seat] = p

	# Remove pawns from now-empty seats
	for seat in _seat_pawns.keys().duplicate():
		if not desired_seats.has(seat):
			var old_root: Node3D = _seat_pawns[seat]["root"]
			if is_instance_valid(old_root):
				old_root.queue_free()
			_seat_pawns.erase(seat)

	# Spawn or update pawns on occupied seats
	for seat in desired_seats.keys():
		var p: Dictionary = desired_seats[seat]
		var p_name := str(p.get("name", "Player"))
		var color_idx := int(p.get("color_index", 0))
		var is_bot := bool(p.get("is_bot", false))
		var is_ready := bool(p.get("is_ready", false))
		var color := GameState.get_player_color(color_idx)

		var was_ready := false
		if not _seat_pawns.has(seat):
			_spawn_pawn_at_seat(seat)
		else:
			was_ready = bool(_seat_pawns[seat].get("ready", false))

		var info: Dictionary = _seat_pawns[seat]
		_apply_pawn_color(info["model"], color)

		var label: Label3D = info["label"]
		var tag := ""
		if is_bot:
			tag = " [BOT]"
		elif is_ready and not show_demo_pawns:
			tag = " ✓"
		label.text = p_name + tag
		label.modulate = Color("#86EFAC") if (is_ready and not show_demo_pawns) else Color.WHITE

		info["ready"] = is_ready
		if is_ready and not was_ready and not show_demo_pawns:
			_play_celebrate_animation(seat)


func _spawn_pawn_at_seat(seat: int) -> void:
	var marker := markers[seat]
	var holder := Node3D.new()
	holder.name = "PawnHolder_%d" % seat
	marker.add_child(holder)

	var model: Node3D = PAWN_SCENE.instantiate()
	model.name = "PawnModel"
	# Pawn faces -Z in Godot by standard; rotate ~180 deg to face camera (+Z) with slight inward turn
	var angles_deg := [164.0, 174.0, 186.0, 196.0]
	var base_rot_y := deg_to_rad(angles_deg[seat])
	model.rotation.y = base_rot_y
	holder.add_child(model)

	var label := Label3D.new()
	label.name = "NameLabel"
	label.position = Vector3(0.0, 1.52, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 44
	label.outline_size = 10
	label.outline_modulate = Color(0.05, 0.08, 0.14, 0.92)
	label.pixel_size = 0.0055
	var sys_font := SystemFont.new()
	sys_font.font_names = PackedStringArray(["Segoe UI", "Arial", "Tahoma"])
	label.font = sys_font
	holder.add_child(label)

	_seat_pawns[seat] = {
		"root": holder,
		"model": model,
		"label": label,
		"ready": false,
		"base_rot_y": base_rot_y,
		"jump_y": 0.0,
		"spin_y": 0.0,
	}


func _play_celebrate_animation(seat: int) -> void:
	if not _seat_pawns.has(seat):
		return
	var info: Dictionary = _seat_pawns[seat]
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float): info["jump_y"] = v, 0.0, 0.42, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): info["jump_y"] = v, 0.42, 0.0, 0.24).set_delay(0.22).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): info["spin_y"] = v, 0.0, TAU, 0.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func(): info["spin_y"] = 0.0)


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
