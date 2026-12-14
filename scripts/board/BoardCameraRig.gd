class_name BoardCameraRig
extends Node

const OVERVIEW_TARGET := Vector3(3.0, 0.5, 0.0)
const OVERVIEW_YAW := 0.0
const OVERVIEW_PITCH := -0.68
const OVERVIEW_DIST := 27.5

var camera: Camera3D
var is_overview_mode: bool = false

var _target_pos := OVERVIEW_TARGET
var _cur_pos := OVERVIEW_TARGET
var _target_yaw := 0.0
var _cur_yaw := 0.0
var _target_pitch := -0.72
var _cur_pitch := -0.72
var _target_dist := 11.5
var _cur_dist := 11.5

var _saved_follow_pos := OVERVIEW_TARGET
var _saved_follow_dist := 11.5
var _saved_follow_pitch := -0.72

var _dragging_rmb := false
var _shake_trauma := 0.0
var _rng := RandomNumberGenerator.new()


func setup(cam: Camera3D) -> void:
	camera = cam
	_rng.randomize()
	_apply_transform(1.0)


func focus_on(world_pos: Vector3, dist: float = 11.5, pitch: float = -0.72, yaw: float = 0.0) -> void:
	_saved_follow_pos = world_pos
	_saved_follow_dist = dist
	_saved_follow_pitch = pitch
	if not is_overview_mode:
		_target_pos = world_pos
		_target_dist = dist
		_target_pitch = pitch
		_target_yaw = yaw


func toggle_overview_mode() -> void:
	is_overview_mode = not is_overview_mode
	if is_overview_mode:
		_target_pos = OVERVIEW_TARGET
		_target_yaw = OVERVIEW_YAW
		_target_pitch = OVERVIEW_PITCH
		_target_dist = OVERVIEW_DIST
	else:
		_target_pos = _saved_follow_pos
		_target_yaw = 0.0
		_target_pitch = _saved_follow_pitch
		_target_dist = _saved_follow_dist


func reset_overview() -> void:
	if is_overview_mode:
		_target_pos = OVERVIEW_TARGET
		_target_yaw = OVERVIEW_YAW
		_target_pitch = OVERVIEW_PITCH
		_target_dist = OVERVIEW_DIST


func add_shake(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)


func handle_input(event: InputEvent) -> void:
	if not is_overview_mode:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_rmb = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_target_dist = clampf(_target_dist - 2.0, 7.0, 44.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_target_dist = clampf(_target_dist + 2.0, 7.0, 44.0)
	elif event is InputEventMouseMotion and _dragging_rmb:
		_target_yaw -= event.relative.x * 0.0055
		_target_pitch = clampf(_target_pitch - event.relative.y * 0.005, -1.35, -0.22)


func update(delta: float, input_blocked: bool) -> void:
	if camera == null:
		return

	if is_overview_mode and not input_blocked:
		var mx := 0.0
		var mz := 0.0
		if Input.is_key_pressed(KEY_W):
			mz -= 1.0
		if Input.is_key_pressed(KEY_S):
			mz += 1.0
		if Input.is_key_pressed(KEY_A):
			mx -= 1.0
		if Input.is_key_pressed(KEY_D):
			mx += 1.0
		if mx != 0.0 or mz != 0.0:
			var speed := 16.0 * delta
			var sy := sin(_target_yaw)
			var cy := cos(_target_yaw)
			_target_pos.x = clampf(_target_pos.x + (mx * cy + mz * sy) * speed, -18.0, 26.0)
			_target_pos.z = clampf(_target_pos.z + (-mx * sy + mz * cy) * speed, -16.0, 16.0)

	var weight := 1.0 - exp(-6.5 * delta)
	_apply_transform(weight)
	_shake_trauma = maxf(0.0, _shake_trauma - delta * 2.2)


func get_current_yaw() -> float:
	return _cur_yaw


func _apply_transform(weight: float) -> void:
	_cur_pos = _cur_pos.lerp(_target_pos, weight)
	_cur_yaw = lerp_angle(_cur_yaw, _target_yaw, weight)
	_cur_pitch = lerpf(_cur_pitch, _target_pitch, weight)
	_cur_dist = lerpf(_cur_dist, _target_dist, weight)

	var cos_p := cos(_cur_pitch)
	var offset := Vector3(
		sin(_cur_yaw) * cos_p * _cur_dist,
		-sin(_cur_pitch) * _cur_dist,
		cos(_cur_yaw) * cos_p * _cur_dist
	)
	var shake_off := Vector3.ZERO
	if _shake_trauma > 0.001:
		var s := _shake_trauma * _shake_trauma * 0.45
		shake_off = Vector3(_rng.randf_range(-s, s), _rng.randf_range(-s, s), _rng.randf_range(-s, s))

	camera.position = _cur_pos + offset + shake_off
	camera.look_at(_cur_pos, Vector3.UP)
