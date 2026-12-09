class_name SimulationHUD
extends CanvasLayer

const PipCameraPanelScript = preload("res://scripts/presentation/ui/pip_camera_panel.gd")

signal map_selected(index: int)
signal camera_mode_toggled
signal route_switch_requested
signal gates_toggle_requested
signal brain_transfer_toggled(enabled: bool)
signal next_gen_requested
signal save_requested
signal load_requested
signal pip_toggle_requested
signal strategy_cycle_requested

const BASE_PHYSICS_TICKS: int = 60
const SPEEDS: Array = [1, 2, 5, 10, 20, 50, 100]

var speed_index: int = 0
var _alert_timer: float = 0.0

@onready var map_title_label: Label = $StatsPanel/Margin/VBox/MapTitleLabel
@onready var stats_label: Label = $StatsPanel/Margin/VBox/StatsLabel
@onready var route_label: Label = $StatsPanel/Margin/VBox/RouteLabel
@onready var obstacles_label: Label = $StatsPanel/Margin/VBox/ObstaclesLabel

@onready var top_bar: PanelContainer = $TopBar
@onready var map_selector: OptionButton = $TopBar/HBox/MapSelector
@onready var transfer_check: CheckButton = $TopBar/HBox/TransferCheck
@onready var speed_button: Button = $TopBar/HBox/SpeedButton
@onready var camera_button: Button = $TopBar/HBox/CameraButton
@onready var route_button: Button = $TopBar/HBox/RouteButton

@onready var alert_banner: PanelContainer = $AlertBanner
@onready var alert_label: Label = $AlertBanner/Margin/AlertLabel
@onready var circuit_badge: Label = $CircuitBadge

var load_button: Button = null
var strategy_button: Button = null
var pip_panel: PanelContainer = null


func _ready() -> void:
	_build_action_bar()
	_build_pip_panel()
	_apply_speed()
	if alert_banner:
		alert_banner.visible = false
	if map_selector:
		map_selector.item_selected.connect(_on_map_selected)
	if transfer_check:
		transfer_check.toggled.connect(_on_transfer_toggled)
	if speed_button:
		speed_button.pressed.connect(_on_speed_button_pressed)
		speed_button.gui_input.connect(_on_speed_button_gui_input)
	if camera_button:
		camera_button.pressed.connect(_on_camera_button_pressed)
	if route_button:
		route_button.pressed.connect(_on_route_button_pressed)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = BASE_PHYSICS_TICKS
	Engine.max_physics_steps_per_frame = 8


func _process(delta: float) -> void:
	if _alert_timer > 0.0:
		var real_delta: float = delta / maxf(Engine.time_scale, 0.001)
		_alert_timer -= real_delta
		if _alert_timer <= 0.0 and alert_banner:
			alert_banner.visible = false


func _build_action_bar() -> void:
	var bar: PanelContainer = PanelContainer.new()
	bar.anchor_left = 1.0
	bar.anchor_right = 1.0
	bar.offset_left = -742.0
	bar.offset_top = 64.0
	bar.offset_right = -14.0
	bar.offset_bottom = 104.0
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if top_bar and top_bar.theme:
		bar.theme = top_bar.theme
	add_child(bar)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	bar.add_child(hbox)

	strategy_button = _make_action_btn("Отбор: Турнир [T]", 158.0)
	strategy_button.pressed.connect(func() -> void: strategy_cycle_requested.emit())
	hbox.add_child(strategy_button)

	var next_btn: Button = _make_action_btn("След. пок.", 116.0)
	next_btn.pressed.connect(func() -> void: next_gen_requested.emit())
	hbox.add_child(next_btn)

	var save_btn: Button = _make_action_btn("Сохранить [S]", 134.0)
	save_btn.pressed.connect(func() -> void: save_requested.emit())
	hbox.add_child(save_btn)

	load_button = _make_action_btn("Загрузить [L]", 158.0)
	load_button.pressed.connect(func() -> void: load_requested.emit())
	hbox.add_child(load_button)

	var pip_btn: Button = _make_action_btn("PiP [Tab]", 102.0)
	pip_btn.pressed.connect(func() -> void: pip_toggle_requested.emit())
	hbox.add_child(pip_btn)


func _make_action_btn(label_text: String, min_w: float) -> Button:
	var btn: Button = Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(min_w, 30.0)
	btn.text = label_text
	return btn


func _build_pip_panel() -> void:
	pip_panel = PipCameraPanelScript.new() as PanelContainer
	if top_bar and top_bar.theme:
		pip_panel.theme = top_bar.theme
	add_child(pip_panel)


func toggle_pip() -> void:
	if pip_panel != null and pip_panel.has_method("toggle_pip"):
		pip_panel.toggle_pip()


func watch_car(car: Car) -> void:
	if pip_panel != null and pip_panel.has_method("watch_car"):
		pip_panel.watch_car(car)


func set_available_maps(maps: Array[MapDefinition]) -> void:
	if map_selector == null:
		return
	map_selector.clear()
	for i in range(maps.size()):
		var map_def: MapDefinition = maps[i]
		var stars: String = "*".repeat(map_def.difficulty_stars)
		map_selector.add_item("%d. %s [%s]" % [i + 1, map_def.title, stars], i)


func set_selected_map(index: int, map_def: MapDefinition) -> void:
	if map_selector and index >= 0 and index < map_selector.item_count:
		map_selector.select(index)
	if map_def == null:
		return
	var stars_count: int = map_def.difficulty_stars
	var stars_text: String = "★".repeat(stars_count) + "☆".repeat(maxi(0, 6 - stars_count))
	if map_title_label:
		map_title_label.text = "%s  %s" % [map_def.title, stars_text]
	if circuit_badge:
		circuit_badge.text = "%s  •  %d AGENTS" % [map_def.title.to_upper(), map_def.recommended_population]


func update_strategy_label(short_label: String) -> void:
	if strategy_button != null:
		strategy_button.text = "Отбор: %s [T]" % short_label


func set_saved_gen_hint(saved_gen: int) -> void:
	if load_button == null:
		return
	if saved_gen > 0:
		load_button.text = "Загрузить (П.%d)" % saved_gen
	else:
		load_button.text = "Загрузить [L]"


func update_telemetry(
	gen: int,
	alive: int,
	total: int,
	best: float,
	leader_lap: int,
	switch_lap: int,
	active_route: String,
	obs_summary: Dictionary,
	time_left: float,
	best_lap_time: float = INF
) -> void:
	var lap_str: String = "—" if best_lap_time >= 99999.0 else ("%.2fс" % best_lap_time)
	if stats_label:
		stats_label.text = "Поколение: %d   |   Таймер: %ds\nЖивых: %d / %d   |   Рекорд: %.0f\nЛучший круг: %s\nКруг лидера: %d (смена на %d)" % [
			gen,
			int(ceilf(maxf(time_left, 0.0))),
			alive,
			total,
			best,
			lap_str,
			leader_lap,
			switch_lap,
		]
	if route_label:
		route_label.text = "Маршрут: %s" % active_route
	if obstacles_label:
		obstacles_label.text = "Преграды: %d (К:%d П:%d С:%d Б:%d)" % [
			int(obs_summary.get("total", 0)),
			int(obs_summary.get("rocks", 0)),
			int(obs_summary.get("pedestrians", 0)),
			int(obs_summary.get("stop_signs", 0)),
			int(obs_summary.get("barriers", 0)),
		]


func update_camera_label(label_text: String) -> void:
	if camera_button:
		camera_button.text = label_text


func show_alert(text: String, duration: float = 3.2) -> void:
	if alert_label:
		alert_label.text = text
	if alert_banner:
		alert_banner.visible = true
	_alert_timer = duration


func _apply_speed() -> void:
	var s: int = int(SPEEDS[speed_index])
	# Масштабируем И physics_ticks_per_second, И time_scale синхронно, чтобы шаг delta не ломался!
	Engine.physics_ticks_per_second = BASE_PHYSICS_TICKS * s
	Engine.time_scale = float(s)
	Engine.max_physics_steps_per_frame = clampi(s + 8, 16, 128)
	if speed_button:
		speed_button.text = "Сим: x%d" % s


func _on_map_selected(index: int) -> void:
	map_selected.emit(index)


func _on_transfer_toggled(pressed: bool) -> void:
	brain_transfer_toggled.emit(pressed)


func _on_speed_button_pressed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()
	_apply_speed()


func _on_speed_button_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			speed_index = (speed_index - 1 + SPEEDS.size()) % SPEEDS.size()
			_apply_speed()


func _on_camera_button_pressed() -> void:
	camera_mode_toggled.emit()


func _on_route_button_pressed() -> void:
	route_switch_requested.emit()
