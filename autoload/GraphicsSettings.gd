extends Node

enum QualityPreset {
	LOW,
	MEDIUM,
	HIGH,
}

const CONFIG_PATH := "user://graphics_settings.cfg"

const PRESET_NAMES: Array[String] = [
	"Thấp (Máy yếu)",
	"Trung bình (Cân bằng)",
	"Cao (Đồ họa đẹp nhất)",
]

signal settings_changed

var quality_preset: QualityPreset = QualityPreset.MEDIUM
var fullscreen_borderless: bool = false
var vsync_enabled: bool = true
var show_fps_overlay: bool = true

var _active_env: Environment = null


func _ready() -> void:
	load_settings()
	apply_all()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var q := int(cfg.get_value("graphics", "quality_preset", QualityPreset.MEDIUM))
		quality_preset = clampi(q, QualityPreset.LOW, QualityPreset.HIGH) as QualityPreset
		fullscreen_borderless = bool(cfg.get_value("graphics", "fullscreen_borderless", false))
		vsync_enabled = bool(cfg.get_value("graphics", "vsync_enabled", true))
		show_fps_overlay = bool(cfg.get_value("graphics", "show_fps_overlay", true))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality_preset", int(quality_preset))
	cfg.set_value("graphics", "fullscreen_borderless", fullscreen_borderless)
	cfg.set_value("graphics", "vsync_enabled", vsync_enabled)
	cfg.set_value("graphics", "show_fps_overlay", show_fps_overlay)
	cfg.save(CONFIG_PATH)


func set_show_fps_overlay(enabled: bool) -> void:
	show_fps_overlay = enabled
	save_settings()
	settings_changed.emit()


func set_quality_preset(preset: QualityPreset) -> void:
	quality_preset = preset
	save_settings()
	apply_all()
	settings_changed.emit()


func set_fullscreen(enabled: bool) -> void:
	fullscreen_borderless = enabled
	save_settings()
	_apply_window_settings()
	settings_changed.emit()


func set_vsync(enabled: bool) -> void:
	vsync_enabled = enabled
	save_settings()
	_apply_window_settings()
	settings_changed.emit()


func apply_all() -> void:
	_apply_viewport_and_rendering()
	_apply_window_settings()
	if is_instance_valid(_active_env):
		apply_to_environment(_active_env)


func apply_to_environment(env: Environment) -> void:
	if env == null:
		return
	_active_env = env

	match quality_preset:
		QualityPreset.LOW:
			env.glow_enabled = false
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		QualityPreset.MEDIUM:
			env.glow_enabled = true
			env.glow_intensity = 0.35
			env.glow_bloom = 0.08
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		QualityPreset.HIGH:
			env.glow_enabled = true
			env.glow_intensity = 0.5
			env.glow_bloom = 0.12
			env.ssao_enabled = true
			env.ssil_enabled = false
			env.sdfgi_enabled = false
			env.tonemap_mode = Environment.TONE_MAPPER_ACES


func _apply_viewport_and_rendering() -> void:
	var vp := get_viewport()
	if vp == null:
		return

	match quality_preset:
		QualityPreset.LOW:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			vp.scaling_3d_scale = 0.75
			vp.msaa_3d = Viewport.MSAA_DISABLED
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
			Engine.max_fps = 60
		QualityPreset.MEDIUM:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
			Engine.max_fps = 0
		QualityPreset.HIGH:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
			Engine.max_fps = 0


func _apply_window_settings() -> void:
	if DisplayServer.get_name() == "headless":
		return

	if fullscreen_borderless:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

	if vsync_enabled:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
