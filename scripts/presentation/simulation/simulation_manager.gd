class_name SimulationManager
extends Node2D

const CrashHeatmapScript = preload("res://scripts/presentation/ui/crash_heatmap.gd")

@export var car_scene: PackedScene = preload("res://scenes/agents/car.tscn")
@export var population_size: int = 50

var current_map_index: int = 0
var current_map: TrackMap = null
var generation: int = 1
var cars: Array[Car] = []
var alive_count: int = 0
var best_fitness: float = 0.0
var best_lap_time: float = INF
var best_brain_ever: NeuralNetwork = null
var last_top_brains: Array[NeuralNetwork] = []
var stagnation_count: int = 0
var generation_timer: float = 0.0
var dynamic_time_limit: float = SimulationConfig.BASE_GENERATION_TIME
var show_all_rays: bool = false
var transfer_brains_on_map_switch: bool = false
var _ending_generation: bool = false
var _last_hud_sync: float = 0.0

var _saved_best_fitness: float = -1.0
var _session_owns_save: bool = false
var crash_heatmap = null

var _map_repository: MapRepository = null
var _progress_repository: ProgressRepository = null
var _selection_strategies: Array[SelectionStrategy] = []
var _strategy_index: int = 0
var _evolver: GeneticEvolver = null
var _evolve_use_case: EvolveGenerationUseCase = null
var _save_use_case: SaveProgressUseCase = null
var _load_use_case: LoadProgressUseCase = null

@onready var map_container: Node2D = $MapContainer
@onready var cars_container: Node2D = $CarsContainer
@onready var camera: CameraController = $CameraController as CameraController
@onready var hud: SimulationHUD = $HUD as SimulationHUD


func _ready() -> void:
	_wire_architecture()

	crash_heatmap = CrashHeatmapScript.new()
	crash_heatmap.z_index = 15
	add_child(crash_heatmap)

	if hud:
		hud.set_available_maps(_map_repository.get_all_maps())
		hud.update_strategy_label(_evolver.get_selection_strategy().get_short_label())
		hud.map_selected.connect(_on_hud_map_selected)
		hud.camera_mode_toggled.connect(_on_camera_toggle_requested)
		hud.route_switch_requested.connect(_on_manual_route_switch)
		hud.gates_toggle_requested.connect(_on_manual_gates_toggle)
		hud.brain_transfer_toggled.connect(_on_brain_transfer_toggled)
		hud.next_gen_requested.connect(_force_end_generation)
		hud.save_requested.connect(_on_manual_save_requested)
		hud.load_requested.connect(load_progress)
		hud.pip_toggle_requested.connect(_on_pip_toggle_requested)
		hud.strategy_cycle_requested.connect(_on_strategy_cycle_requested)
	load_map(0)


func _wire_architecture() -> void:
	_map_repository = StaticMapRepository.new()
	_progress_repository = JsonProgressRepository.new()
	_selection_strategies = [
		TournamentSelectionStrategy.new(),
		RouletteSelectionStrategy.new(),
		ElitistSelectionStrategy.new(),
	]
	_strategy_index = 0
	_evolver = GeneticEvolver.new(_selection_strategies[_strategy_index])
	_evolve_use_case = EvolveGenerationUseCase.new(_evolver)
	_save_use_case = SaveProgressUseCase.new(_progress_repository)
	_load_use_case = LoadProgressUseCase.new(_progress_repository, _evolver)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_try_autosave()


func _exit_tree() -> void:
	_try_autosave()


func load_map(index: int) -> void:
	_try_autosave()
	var map_count: int = _map_repository.get_map_count()
	if map_count == 0:
		return
	current_map_index = clampi(index, 0, map_count - 1)
	var map_def: MapDefinition = _map_repository.get_map_by_index(current_map_index)
	if map_def == null:
		return
	var packed_map: PackedScene = load(map_def.scene_path) as PackedScene
	if packed_map == null:
		return

	_clear_cars()
	if current_map != null and is_instance_valid(current_map):
		current_map.queue_free()
		current_map = null

	current_map = packed_map.instantiate() as TrackMap
	map_container.add_child(current_map)
	current_map.route_switched.connect(_on_map_route_switched)
	current_map.lap_completed.connect(_on_map_lap_completed)

	population_size = map_def.recommended_population
	if camera:
		camera.configure_for_map(current_map.default_camera_center, current_map.default_camera_zoom)
		if hud:
			hud.update_camera_label(camera.get_mode_label())

	if hud:
		hud.set_selected_map(current_map_index, map_def)

	best_lap_time = INF
	last_top_brains.clear()
	_saved_best_fitness = -1.0
	_session_owns_save = false
	if crash_heatmap != null:
		crash_heatmap.clear_all()

	if not transfer_brains_on_map_switch:
		generation = 1
		best_fitness = 0.0
		best_brain_ever = null
		stagnation_count = 0
		_inspect_existing_save()
		spawn_generation([])
	else:
		generation = 1
		stagnation_count = 0
		_inspect_existing_save()
		var seed_brains: Array = []
		if best_brain_ever != null:
			seed_brains.append(best_brain_ever.clone())
		spawn_generation(seed_brains)


func spawn_generation(assigned_brains: Array) -> void:
	_clear_cars()
	if current_map == null:
		return

	current_map.reset_for_new_generation(generation)
	var spawn_tf: Transform2D = current_map.get_spawn_transform()

	alive_count = population_size
	generation_timer = 0.0
	dynamic_time_limit = SimulationConfig.BASE_GENERATION_TIME
	_ending_generation = false

	for i in range(population_size):
		var car: Car = car_scene.instantiate() as Car
		car.global_transform = spawn_tf
		if i < assigned_brains.size() and assigned_brains[i] != null:
			car.brain = assigned_brains[i]
			if i < GeneticEvolver.ELITE_SLOTS:
				car.is_elite = true
				car.show_rays = true
		car.crashed.connect(_on_car_crashed)
		car.lap_finished.connect(_on_car_lap_finished)
		cars_container.add_child(car)
		current_map.initialize_car_routing(car)
		cars.append(car)

	_update_leader_and_hud(true)


func _physics_process(delta: float) -> void:
	if current_map == null or alive_count <= 0 or _ending_generation:
		return

	generation_timer += delta
	if generation_timer >= dynamic_time_limit:
		_force_end_generation()
		return

	_last_hud_sync += delta
	var refresh_hud: bool = _last_hud_sync >= 0.25
	if refresh_hud:
		_last_hud_sync = 0.0
	_update_leader_and_hud(refresh_hud)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.keycode >= KEY_1 and key_ev.keycode <= KEY_6:
			var target_map: int = int(key_ev.keycode - KEY_1)
			load_map(target_map)
		elif key_ev.keycode == KEY_R:
			show_all_rays = not show_all_rays
			_update_leader_and_hud(false)
		elif key_ev.keycode == KEY_C:
			_on_camera_toggle_requested()
		elif key_ev.keycode == KEY_M:
			_on_manual_route_switch()
		elif key_ev.keycode == KEY_G:
			_on_manual_gates_toggle()
		elif key_ev.keycode == KEY_SPACE:
			_force_end_generation()
		elif key_ev.keycode == KEY_S:
			save_progress(true)
		elif key_ev.keycode == KEY_L:
			load_progress()
		elif key_ev.keycode == KEY_T:
			_on_strategy_cycle_requested()
		elif key_ev.keycode == KEY_H and crash_heatmap != null:
			crash_heatmap.visible = not crash_heatmap.visible
			if hud:
				hud.show_alert("Карта аварий: ВКЛ" if crash_heatmap.visible else "Карта аварий: ВЫКЛ", 2.0)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_try_watch_nearest_car(get_global_mouse_position())


func _try_watch_nearest_car(world_pos: Vector2) -> void:
	if hud == null:
		return
	var nearest: Car = null
	var best_dist: float = 38.0
	for c in cars:
		if is_instance_valid(c) and c.is_alive:
			var d: float = c.global_position.distance_to(world_pos)
			if d < best_dist:
				best_dist = d
				nearest = c
	if nearest != null:
		hud.watch_car(nearest)


func _update_leader_and_hud(update_hud_text: bool) -> void:
	var leader: Car = null
	var top_fit: float = -1.0
	for c in cars:
		if is_instance_valid(c) and c.is_alive and c.fitness > top_fit:
			top_fit = c.fitness
			leader = c

	for c in cars:
		if is_instance_valid(c) and c.is_alive:
			c.update_visual_state(c == leader, show_all_rays)

	if camera:
		camera.set_follow_target(leader)

	if update_hud_text and hud and current_map:
		var leader_lap: int = leader.laps_completed if leader != null else current_map.highest_lap_in_generation
		hud.update_telemetry(
			generation,
			alive_count,
			population_size,
			best_fitness,
			leader_lap,
			current_map.get_next_switch_lap(),
			current_map.get_active_route_label(),
			current_map.get_obstacle_summary(),
			dynamic_time_limit - generation_timer,
			best_lap_time
		)


func _on_car_crashed(car: Car) -> void:
	if car != null and car.crashed_into_wall and crash_heatmap != null:
		crash_heatmap.add_crash(car.last_crash_pos, generation)
	if _ending_generation:
		return
	alive_count = maxi(0, alive_count - 1)
	_update_leader_and_hud(true)
	if alive_count <= 0:
		_ending_generation = true
		next_generation.call_deferred()


func _on_car_lap_finished(_car: Car, lap_time: float) -> void:
	if lap_time > 0.0 and lap_time < best_lap_time:
		best_lap_time = lap_time
		_update_leader_and_hud(true)


func _force_end_generation() -> void:
	if _ending_generation:
		return
	_ending_generation = true
	alive_count = 0
	for c in cars:
		if is_instance_valid(c) and c.is_alive:
			c.die()
	next_generation.call_deferred()


func next_generation() -> void:
	if cars.is_empty():
		return
	var sorted_cars: Array = cars.duplicate()
	sorted_cars.sort_custom(func(a: Car, b: Car) -> bool: return a.fitness > b.fitness)

	var top_fit: float = sorted_cars[0].fitness
	var ranked_brains: Array[NeuralNetwork] = []
	for c in sorted_cars:
		if is_instance_valid(c) and c.brain != null:
			ranked_brains.append(c.brain)

	var evo_result: Dictionary = _evolve_use_case.execute(
		ranked_brains,
		top_fit,
		best_fitness,
		best_brain_ever,
		population_size,
		stagnation_count
	)

	var new_record: bool = bool(evo_result["new_record"])
	best_fitness = float(evo_result["best_fitness"])
	best_brain_ever = evo_result["best_brain_ever"] as NeuralNetwork
	stagnation_count = int(evo_result["stagnation_count"])
	last_top_brains = evo_result["top_pool"]
	if new_record and best_fitness > _saved_best_fitness:
		_session_owns_save = true

	generation += 1
	if crash_heatmap != null:
		crash_heatmap.set_generation(generation)

	if (new_record and best_fitness > _saved_best_fitness) or (_session_owns_save and generation % 25 == 0):
		save_progress(false)

	spawn_generation(evo_result["next_brains"])


func _get_current_map_id() -> String:
	if current_map != null:
		return String(current_map.map_id)
	return "map_0"


func _inspect_existing_save() -> void:
	var meta: Dictionary = _load_use_case.inspect(_get_current_map_id())
	if not bool(meta.get("exists", false)):
		if hud:
			hud.set_saved_gen_hint(0)
		return
	var saved_gen: int = int(meta.get("generation", 0))
	_saved_best_fitness = float(meta.get("best_fitness", 0.0))
	if hud:
		hud.set_saved_gen_hint(saved_gen)
		if saved_gen > 0:
			hud.show_alert("Есть сохранение (Пок. %d) — нажмите Загрузить [L]" % saved_gen, 3.0)


func _on_manual_save_requested() -> void:
	save_progress(true)


func _try_autosave() -> void:
	if best_brain_ever == null or generation <= 1:
		return
	if _session_owns_save or best_fitness > _saved_best_fitness:
		save_progress(false)


func save_progress(manual: bool) -> void:
	var brain_to_save: NeuralNetwork = best_brain_ever
	var pool_to_save: Array[NeuralNetwork] = last_top_brains.duplicate()
	if brain_to_save == null and not cars.is_empty():
		var sorted_cars: Array = cars.duplicate()
		sorted_cars.sort_custom(func(a: Car, b: Car) -> bool: return a.fitness > b.fitness)
		if sorted_cars[0].brain != null:
			brain_to_save = sorted_cars[0].brain.clone()
		pool_to_save.clear()
		for i in range(mini(6, sorted_cars.size())):
			if sorted_cars[i].brain != null:
				pool_to_save.append(sorted_cars[i].brain)

	var result: Dictionary = _save_use_case.execute(
		_get_current_map_id(),
		generation,
		best_fitness,
		best_lap_time,
		brain_to_save,
		pool_to_save
	)
	if not bool(result.get("ok", false)):
		if manual and is_instance_valid(hud):
			hud.show_alert(String(result.get("message", "Ошибка сохранения")), 2.5)
		return

	_saved_best_fitness = best_fitness
	if manual:
		_session_owns_save = true
		if is_instance_valid(hud):
			hud.set_saved_gen_hint(generation)
			hud.show_alert(String(result.get("message", "Сохранено!")), 2.5)
		print("[NeuroCars] Прогресс сохранён: ", String(result.get("storage_path", "")))
	else:
		if is_instance_valid(hud):
			hud.set_saved_gen_hint(generation)


func load_progress() -> void:
	var result: Dictionary = _load_use_case.execute(_get_current_map_id(), population_size)
	if not bool(result.get("ok", false)):
		if hud:
			hud.show_alert(String(result.get("error", "Ошибка загрузки")), 2.6)
		return

	var snapshot: TrainingSnapshot = result["snapshot"] as TrainingSnapshot
	best_brain_ever = snapshot.best_brain_ever
	generation = snapshot.generation
	best_fitness = snapshot.best_fitness
	best_lap_time = snapshot.best_lap_time
	stagnation_count = 0
	last_top_brains = snapshot.top_brains.duplicate()

	_saved_best_fitness = best_fitness
	_session_owns_save = true
	if crash_heatmap != null:
		crash_heatmap.clear_all()
		crash_heatmap.set_generation(generation)

	spawn_generation(result["assigned_brains"])
	if hud:
		hud.set_saved_gen_hint(generation)
		hud.show_alert("Загружено! (Поколение %d)" % generation, 2.8)
	print("[NeuroCars] Прогресс загружен: поколение ", generation, ", рекорд ", best_fitness)


func _on_map_lap_completed(_car: Node2D, lap_count: int) -> void:
	if current_map == null:
		return
	dynamic_time_limit = minf(
		SimulationConfig.MAX_GENERATION_TIME,
		SimulationConfig.BASE_GENERATION_TIME + float(lap_count) * SimulationConfig.EXTRA_TIME_PER_LAP
	)
	var switch_period: int = maxi(current_map.laps_per_route_switch, 1)
	if lap_count > 0 and lap_count >= current_map._next_switch_lap:
		current_map._next_switch_lap += switch_period
		current_map.advance_route_variant(cars)


func _on_map_route_switched(_route_index: int, route_label: String) -> void:
	if hud:
		hud.show_alert("СМЕНА МАРШРУТА: %s" % route_label, 3.6)
	_update_leader_and_hud(true)


func _on_hud_map_selected(index: int) -> void:
	if index != current_map_index:
		load_map(index)


func _on_camera_toggle_requested() -> void:
	if camera:
		camera.toggle_mode()
		if hud:
			hud.update_camera_label(camera.get_mode_label())


func _on_pip_toggle_requested() -> void:
	if hud:
		hud.toggle_pip()


func _on_strategy_cycle_requested() -> void:
	if _selection_strategies.is_empty() or _evolver == null:
		return
	_strategy_index = (_strategy_index + 1) % _selection_strategies.size()
	var next_strategy: SelectionStrategy = _selection_strategies[_strategy_index]
	_evolver.set_selection_strategy(next_strategy)
	if hud:
		hud.update_strategy_label(next_strategy.get_short_label())
		hud.show_alert("Стратегия отбора: %s" % next_strategy.get_display_name(), 2.6)


func _on_manual_route_switch() -> void:
	if current_map:
		var label: String = current_map.advance_route_variant(cars)
		if hud:
			hud.show_alert("РУЧНАЯ СМЕНА МАРШРУТА: %s" % label, 2.8)
		_update_leader_and_hud(true)


func _on_manual_gates_toggle() -> void:
	if current_map:
		var status_text: String = current_map.toggle_auto_gates_manual()
		if hud:
			hud.show_alert(status_text, 2.2)


func _on_brain_transfer_toggled(enabled: bool) -> void:
	transfer_brains_on_map_switch = enabled


func _clear_cars() -> void:
	for c in cars:
		if is_instance_valid(c):
			c.queue_free()
	cars.clear()
