class_name Dice3DController
extends Node3D

const DICE_SCENE := preload("res://assets/models/dice_d6.glb")

var _dice_model: Node3D
var _is_idle_spinning: bool = false
var _is_rolling: bool = false
var _roll_elapsed: float = 0.0
var _roll_duration: float = 0.75
var _start_pos: Vector3 = Vector3.ZERO
var _target_basis: Basis = Basis.IDENTITY
var _time: float = 0.0


func _ready() -> void:
	_dice_model = DICE_SCENE.instantiate()
	_dice_model.name = "DiceModel"
	add_child(_dice_model)
	visible = false


func _process(delta: float) -> void:
	_time += delta
	if _is_idle_spinning:
		_dice_model.rotation.y += delta * 2.2
		_dice_model.rotation.x = sin(_time * 2.4) * 0.25
		_dice_model.position.y = sin(_time * 3.5) * 0.12
	elif _is_rolling:
		_roll_elapsed += delta
		var t := clampf(_roll_elapsed / _roll_duration, 0.0, 1.0)
		# Parabolic pop up & settle
		var arc_y := sin(t * PI) * 1.45
		_dice_model.position.y = arc_y
		if t < 0.72:
			_dice_model.rotation.x += delta * 19.0
			_dice_model.rotation.y += delta * 23.0
			_dice_model.rotation.z += delta * 14.0
		else:
			var settle_t := clampf((t - 0.72) / 0.28, 0.0, 1.0)
			_dice_model.transform.basis = _dice_model.transform.basis.orthonormalized().slerp(_target_basis, settle_t)
		if t >= 1.0:
			_is_rolling = false
			_dice_model.position.y = 0.0
			_dice_model.transform.basis = _target_basis


func show_idle_above(world_pos: Vector3) -> void:
	global_position = world_pos + Vector3(0.0, 2.4, 0.0)
	_dice_model.position = Vector3.ZERO
	_dice_model.scale = Vector3.ONE
	visible = true
	_is_idle_spinning = true
	_is_rolling = false


func roll_to_result(result: int, camera_yaw: float = 0.0) -> void:
	_is_idle_spinning = false
	_is_rolling = true
	_roll_elapsed = 0.0
	_target_basis = _get_basis_for_face(clampi(result, 1, 6), camera_yaw)
	visible = true


func hide_dice() -> void:
	_is_idle_spinning = false
	_is_rolling = false
	visible = false


func _get_basis_for_face(face: int, camera_yaw: float) -> Basis:
	# Exact orientation verified against tools/blender_gen_phase2.py (export_yup=True):
	# Local +Y = 1 (Red), -Y = 6, -Z = 2, +Z = 5, +X = 3, -X = 4.
	var face_up := Basis.IDENTITY
	match face:
		1:
			face_up = Basis.IDENTITY
		2:
			face_up = Basis(Vector3.RIGHT, PI * 0.5)
		3:
			face_up = Basis(Vector3.BACK, PI * 0.5)
		4:
			face_up = Basis(Vector3.BACK, -PI * 0.5)
		5:
			face_up = Basis(Vector3.RIGHT, -PI * 0.5)
		6:
			face_up = Basis(Vector3.RIGHT, PI)

	# Align yaw to camera and tilt 28 deg toward camera so winning face is unmistakably readable!
	var tilt := Basis(Vector3.UP, camera_yaw) * Basis(Vector3.RIGHT, 0.48)
	return (tilt * face_up).orthonormalized()
