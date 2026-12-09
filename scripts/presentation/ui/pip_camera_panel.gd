class_name PipCameraPanel
extends PanelContainer

# Улучшенный мини-экран слежки (PiP) на основе ветки feature/pip-camera от Санжара
var target: Car = null
var sub_viewport: SubViewport = null
var pip_camera: Camera2D = null
var title_label: Label = null


func _ready() -> void:
	add_to_group("pip_screen")
	_build_ui()
	if sub_viewport != null:
		sub_viewport.world_2d = get_tree().root.world_2d
	if pip_camera != null:
		pip_camera.zoom = Vector2(1.4, 1.4)
		pip_camera.enabled = true
	hide()


func _build_ui() -> void:
	anchor_left = 0.0
	anchor_top = 1.0
	anchor_right = 0.0
	anchor_bottom = 1.0
	offset_left = 14.0
	offset_top = -246.0
	offset_right = 294.0
	offset_bottom = -42.0
	grow_vertical = Control.GROW_DIRECTION_BEGIN

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	margin.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	vbox.add_child(header)

	title_label = Label.new()
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_size_override("font_size", 12)
	title_label.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0, 1.0))
	title_label.text = "PiP: Слежка [Tab]"
	header.add_child(title_label)

	var next_btn: Button = Button.new()
	next_btn.focus_mode = Control.FOCUS_NONE
	next_btn.text = "Tab"
	next_btn.custom_minimum_size = Vector2(42.0, 22.0)
	next_btn.add_theme_font_size_override("font_size", 11)
	next_btn.pressed.connect(switch_to_next_alive_car)
	header.add_child(next_btn)

	var close_btn: Button = Button.new()
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(24.0, 22.0)
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.pressed.connect(stop_watching)
	header.add_child(close_btn)

	var sv_container: SubViewportContainer = SubViewportContainer.new()
	sv_container.stretch = true
	sv_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv_container.custom_minimum_size = Vector2(264.0, 162.0)
	vbox.add_child(sv_container)

	sub_viewport = SubViewport.new()
	sub_viewport.handle_input_locally = false
	sub_viewport.size = Vector2i(264, 162)
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv_container.add_child(sub_viewport)

	pip_camera = Camera2D.new()
	pip_camera.zoom = Vector2(1.4, 1.4)
	sub_viewport.add_child(pip_camera)


func _process(delta: float) -> void:
	if not visible:
		return
	if is_instance_valid(target):
		var real_delta: float = delta / maxf(Engine.time_scale, 0.001)
		if pip_camera != null:
			var lerp_t: float = clampf(real_delta * 14.0, 0.0, 1.0)
			pip_camera.global_position = pip_camera.global_position.lerp(target.global_position, lerp_t)
		if title_label != null:
			var role: String = "Лидер" if target.is_leader else ("Элита" if target.is_elite else "Агент")
			title_label.text = "PiP: %s • %d px/s • Кр.%d" % [role, int(target.current_speed), target.laps_completed]
		if not target.is_alive:
			switch_to_next_alive_car()
	else:
		switch_to_next_alive_car()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		stop_watching()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_focus_next"):
		switch_to_next_alive_car()
		get_viewport().set_input_as_handled()


func toggle_pip() -> void:
	if visible:
		stop_watching()
	else:
		watch_leader_or_next()


func watch_car(car: Car) -> void:
	if car == null or not is_instance_valid(car):
		return
	target = car
	if pip_camera != null:
		pip_camera.global_position = car.global_position
	show()


func stop_watching() -> void:
	target = null
	hide()


func watch_leader_or_next() -> void:
	var all_cars: Array = get_tree().get_nodes_in_group("cars")
	var best_car: Car = null
	var best_fit: float = -1.0
	for node in all_cars:
		var c: Car = node as Car
		if c != null and is_instance_valid(c) and c.is_alive and c.fitness > best_fit:
			best_fit = c.fitness
			best_car = c
	if best_car != null:
		watch_car(best_car)
	else:
		stop_watching()


func switch_to_next_alive_car() -> void:
	var all_cars: Array = get_tree().get_nodes_in_group("cars")
	var alive_cars: Array[Car] = []
	for node in all_cars:
		var c: Car = node as Car
		if c != null and is_instance_valid(c) and c.is_alive:
			alive_cars.append(c)

	if alive_cars.is_empty():
		stop_watching()
		return

	var current_idx: int = alive_cars.find(target)
	var next_idx: int = (current_idx + 1) % alive_cars.size()
	watch_car(alive_cars[next_idx])
