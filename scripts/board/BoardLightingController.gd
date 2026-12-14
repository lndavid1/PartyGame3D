class_name BoardLightingController
extends Node

@export var world_environment: WorldEnvironment
@export var key_light: DirectionalLight3D
@export var fill_light: DirectionalLight3D
@export var water_material: ShaderMaterial

var _blood_blend: float = 0.0
var _tween: Tween = null
var _tiles_ref: Array[BoardTile] = []

# Daylight palette
const DAY_SKY_TOP := Color(0.16, 0.60, 0.96)
const DAY_SKY_HORIZON := Color(0.70, 0.90, 1.0)
const DAY_GROUND_HORIZON := Color(0.28, 0.72, 0.92)
const DAY_KEY_COLOR := Color(1.0, 0.96, 0.86)
const DAY_KEY_ENERGY := 1.32
const DAY_FILL_COLOR := Color(0.68, 0.88, 1.0)
const DAY_FILL_ENERGY := 0.38
const DAY_FOG_COLOR := Color(0.72, 0.90, 0.98)

# Blood Moon palette
const BLOOD_SKY_TOP := Color(0.12, 0.03, 0.20)
const BLOOD_SKY_HORIZON := Color(0.58, 0.10, 0.22)
const BLOOD_GROUND_HORIZON := Color(0.24, 0.05, 0.16)
const BLOOD_KEY_COLOR := Color(1.0, 0.30, 0.34)
const BLOOD_KEY_ENERGY := 1.12
const BLOOD_FILL_COLOR := Color(0.45, 0.18, 0.68)
const BLOOD_FILL_ENERGY := 0.44
const BLOOD_FOG_COLOR := Color(0.32, 0.08, 0.20)


func setup(env_node: WorldEnvironment, main_light: DirectionalLight3D, sec_light: DirectionalLight3D, water_mat: ShaderMaterial, tiles: Array[BoardTile]) -> void:
	world_environment = env_node
	key_light = main_light
	fill_light = sec_light
	water_material = water_mat
	_tiles_ref = tiles

	if not GraphicsSettings.settings_changed.is_connected(_on_graphics_changed):
		GraphicsSettings.settings_changed.connect(_on_graphics_changed)
	if not GameState.blood_moon_changed.is_connected(set_blood_moon):
		GameState.blood_moon_changed.connect(set_blood_moon)

	_apply_graphics_settings()
	_apply_blend(1.0 if GameState.is_blood_moon else 0.0)


func set_blood_moon(enabled: bool) -> void:
	var target := 1.0 if enabled else 0.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_apply_blend, _blood_blend, target, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _on_graphics_changed() -> void:
	_apply_graphics_settings()
	_apply_blend(_blood_blend)


func _apply_graphics_settings() -> void:
	if world_environment != null and world_environment.environment != null:
		GraphicsSettings.apply_to_environment(world_environment.environment)
	if water_material != null:
		water_material.set_shader_parameter("low_quality_mode", GraphicsSettings.quality_preset == GraphicsSettings.QualityPreset.LOW)


func _apply_blend(t: float) -> void:
	_blood_blend = clampf(t, 0.0, 1.0)

	if world_environment != null and world_environment.environment != null:
		var env := world_environment.environment
		env.fog_enabled = true
		env.fog_light_color = DAY_FOG_COLOR.lerp(BLOOD_FOG_COLOR, _blood_blend)
		env.fog_density = lerpf(0.0028, 0.0068, _blood_blend)
		env.ambient_light_sky_contribution = lerpf(0.75, 0.55, _blood_blend)

		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var sky_mat: ProceduralSkyMaterial = env.sky.sky_material
			sky_mat.sky_top_color = DAY_SKY_TOP.lerp(BLOOD_SKY_TOP, _blood_blend)
			sky_mat.sky_horizon_color = DAY_SKY_HORIZON.lerp(BLOOD_SKY_HORIZON, _blood_blend)
			sky_mat.ground_horizon_color = DAY_GROUND_HORIZON.lerp(BLOOD_GROUND_HORIZON, _blood_blend)
			sky_mat.ground_bottom_color = Color(0.06, 0.30, 0.56).lerp(Color(0.08, 0.02, 0.14), _blood_blend)

	if key_light != null:
		key_light.light_color = DAY_KEY_COLOR.lerp(BLOOD_KEY_COLOR, _blood_blend)
		key_light.light_energy = lerpf(DAY_KEY_ENERGY, BLOOD_KEY_ENERGY, _blood_blend)

	if fill_light != null:
		fill_light.light_color = DAY_FILL_COLOR.lerp(BLOOD_FILL_COLOR, _blood_blend)
		fill_light.light_energy = lerpf(DAY_FILL_ENERGY, BLOOD_FILL_ENERGY, _blood_blend)

	if water_material != null:
		water_material.set_shader_parameter("blood_moon_blend", _blood_blend)

	for tile in _tiles_ref:
		if is_instance_valid(tile):
			tile.set_blood_moon_boost(_blood_blend)
