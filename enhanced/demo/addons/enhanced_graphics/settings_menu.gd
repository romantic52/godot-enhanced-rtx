extends CanvasLayer

const MANAGER = preload("graphics_manager.gd")
var manager: GraphicsManager
var panel := PanelContainer.new()
var rows := VBoxContainer.new()
var button_position := Vector2(16,16)
var status := Label.new()

func _ready() -> void:
	layer = 10
	var toggle := Button.new()
	toggle.text = "Графика   F2"
	toggle.position = button_position
	toggle.pressed.connect(_toggle)
	add_child(toggle)
	panel.position = Vector2(16, 58)
	panel.custom_minimum_size.x = 340
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["top","bottom","left","right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(330, 350)
	margin.add_child(scroll)
	scroll.add_child(rows)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.hide()
	_rebuild()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		_toggle()

func _toggle() -> void:
	panel.visible = not panel.visible
	if panel.visible:
		_rebuild()

func _changed(key: String, value: Variant) -> void:
	manager.profile.set(key, value)
	manager.apply()
	var err := manager.save_settings()
	status.text = "Сохранено" if err == OK else error_string(err)
	call_deferred("_rebuild")

func _row(title: String, control: Control) -> void:
	var row := HBoxContainer.new()
	rows.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(control)

func _check(title: String, key: String) -> void:
	var box := CheckButton.new()
	box.button_pressed = manager.profile.get(key)
	box.toggled.connect(func(value: bool): _changed(key, value))
	_row(title, box)

func _spin(title: String, key: String, low: int, high: int) -> void:
	var box := SpinBox.new()
	box.min_value = low
	box.max_value = high
	box.value = manager.profile.get(key)
	box.value_changed.connect(func(value: float): _changed(key, int(value)))
	_row(title, box)

func _rebuild() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		if child != status:
			child.queue_free()
	var gpu := Label.new()
	gpu.text = manager.caps.gpu
	rows.add_child(gpu)
	var presets := OptionButton.new()
	for name in ["Производительность", "Баланс", "Качество"]:
		presets.add_item(name)
	presets.selected = -1
	presets.item_selected.connect(func(index: int):
		manager.apply_preset(index)
		var err := manager.save_settings()
		status.text = "Сохранено" if err == OK else error_string(err)
		call_deferred("_rebuild"))
	_row("Пресет", presets)
	var scaling := OptionButton.new()
	for mode in manager.available_upscalers():
		scaling.add_item(MANAGER.NAMES[mode], mode)
	scaling.select(scaling.get_item_index(manager.profile.upscaler))
	scaling.item_selected.connect(func(index: int): _changed("upscaler", scaling.get_item_id(index)))
	_row("Рендеринг", scaling)
	if manager.can_generate():
		_check("FSR Frame Generation X2", "frame_generation_x2")
	if manager.caps.rt:
		_check("Разрешить трассировку лучей", "ray_tracing")
		if manager.profile.ray_tracing:
			_check("Path Tracing", "path_tracing")
			if manager.profile.path_tracing:
				_spin("Отскоки луча", "max_bounces", 0, 8)
				_spin("Семплы на пиксель", "samples", 1, 16)
				if manager.caps.rr and manager.profile.upscaler in [1,2,3,4,5]:
					_check("Ray Reconstruction", "ray_reconstruction")
	if manager.caps.reflex:
		var reflex := OptionButton.new()
		for value in ["Off", "On", "Boost"]:
			reflex.add_item(value)
		reflex.select(clampi(manager.profile.reflex, 0, 2))
		reflex.item_selected.connect(func(index: int): _changed("reflex", index))
		_row("NVIDIA Reflex", reflex)
	_spin("Лимит FPS (0 = без лимита)", "fps_limit", 0, 500)
	rows.add_child(status)
