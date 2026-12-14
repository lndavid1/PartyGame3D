extends CanvasLayer

signal closed

var _backdrop: ColorRect
var _quality_buttons: Array[Button] = []
var _window_mode_option: OptionButton
var _vsync_check: CheckButton
var _fps_check: CheckButton
var _desc_label: Label
var _syncing: bool = false


func _ready() -> void:
	layer = 50
	visible = false
	_build_ui()
	GraphicsSettings.settings_changed.connect(_sync_ui)
	_sync_ui()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_popup()
		get_viewport().set_input_as_handled()


func open_popup() -> void:
	_sync_ui()
	visible = true


func close_popup() -> void:
	visible = false
	closed.emit()


func toggle_popup() -> void:
	if visible:
		close_popup()
	else:
		open_popup()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = PartyTheme.get_theme()
	add_child(root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.05, 0.12, 0.52)
	root.add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	vbox.add_child(header)

	var title := Label.new()
	title.text = "⚙ CÀI ĐẶT ĐỒ HỌA & HIỆU NĂNG"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("#FACC15"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_x := Button.new()
	close_x.text = "✕"
	close_x.custom_minimum_size = Vector2(38, 34)
	PartyTheme.style_button(close_x, Color("#DC2626"), Color("#EF4444"))
	close_x.pressed.connect(close_popup)
	header.add_child(close_x)

	vbox.add_child(HSeparator.new())

	# Quality Preset
	var q_lbl := Label.new()
	q_lbl.text = "Chất lượng đồ họa (áp dụng tức thì trên nền 3D):"
	q_lbl.add_theme_color_override("font_color", Color("#BAE6FD"))
	vbox.add_child(q_lbl)

	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 10)
	vbox.add_child(q_row)

	var preset_labels := [
		"Máy Yếu (LOW)",
		"Cân Bằng (MEDIUM)",
		"Siêu Đẹp (HIGH)",
	]
	for idx in range(3):
		var b := Button.new()
		b.text = preset_labels[idx]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		var captured_idx := idx
		b.pressed.connect(func(): GraphicsSettings.set_quality_preset(captured_idx as GraphicsSettings.QualityPreset))
		q_row.add_child(b)
		_quality_buttons.append(b)

	_desc_label = Label.new()
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.add_theme_font_size_override("font_size", 13)
	_desc_label.add_theme_color_override("font_color", Color("#CBD5E1"))
	vbox.add_child(_desc_label)

	vbox.add_child(HSeparator.new())

	# Display Mode
	var win_row := HBoxContainer.new()
	win_row.add_theme_constant_override("separation", 12)
	vbox.add_child(win_row)

	var win_lbl := Label.new()
	win_lbl.text = "Chế độ hiển thị:"
	win_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	win_row.add_child(win_lbl)

	_window_mode_option = OptionButton.new()
	_window_mode_option.custom_minimum_size = Vector2(240, 38)
	_window_mode_option.add_item("Cửa sổ (Windowed)", 0)
	_window_mode_option.add_item("Toàn màn hình (Fullscreen)", 1)
	_window_mode_option.item_selected.connect(func(sel: int):
		if not _syncing:
			GraphicsSettings.set_fullscreen(sel == 1)
	)
	win_row.add_child(_window_mode_option)

	# V-Sync
	_vsync_check = CheckButton.new()
	_vsync_check.text = "Đồng bộ khung hình (V-Sync — chống xé hình)"
	_vsync_check.toggled.connect(func(on: bool):
		if not _syncing:
			GraphicsSettings.set_vsync(on)
	)
	vbox.add_child(_vsync_check)

	# FPS & Performance Overlay
	_fps_check = CheckButton.new()
	_fps_check.text = "Hiện FPS & Thông số tối ưu (Draw Calls / Primitives)"
	_fps_check.toggled.connect(func(on: bool):
		if not _syncing:
			GraphicsSettings.set_show_fps_overlay(on)
	)
	vbox.add_child(_fps_check)

	vbox.add_child(HSeparator.new())

	var done_btn := Button.new()
	done_btn.text = "Đóng (Esc)"
	done_btn.custom_minimum_size = Vector2(0, 44)
	PartyTheme.style_button(done_btn, Color("#16A34A"), Color("#22C55E"))
	done_btn.pressed.connect(close_popup)
	vbox.add_child(done_btn)


func _sync_ui() -> void:
	_syncing = true
	var cur := int(GraphicsSettings.quality_preset)
	for i in range(_quality_buttons.size()):
		var btn := _quality_buttons[i]
		if i == cur:
			PartyTheme.style_button(btn, Color("#EA580C"), Color("#F97316"), Color("#FEF08A"))
		else:
			PartyTheme.style_button(btn, Color("#1E3A5F"), Color("#2563EB"), Color(1, 1, 1, 0.25))

	match cur:
		0:
			_desc_label.text = "• LOW: FSR 0.75x, tắt MSAA/Glow/SSAO, bóng 1024 cứng, khóa 60 FPS, shader biển siêu nhẹ."
		1:
			_desc_label.text = "• MEDIUM (Khuyên dùng): Độ phân giải gốc 1.0x, MSAA 2x, bóng mềm 2048, Glow nhẹ mượt mà."
		2:
			_desc_label.text = "• HIGH: Độ phân giải 1.0x, MSAA 4x, bóng sắc nét 4096, đầy đủ Glow + SSAO + ACES Filmic."

	_window_mode_option.select(1 if GraphicsSettings.fullscreen_borderless else 0)
	_vsync_check.button_pressed = GraphicsSettings.vsync_enabled
	_fps_check.button_pressed = GraphicsSettings.show_fps_overlay
	_syncing = false
