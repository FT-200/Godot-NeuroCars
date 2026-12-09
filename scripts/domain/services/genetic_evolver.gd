class_name GeneticEvolver
extends RefCounted

const ELITE_SLOTS: int = 4
const RANDOM_SLOTS: int = 3
const PARENT_POOL_LIMIT: int = 10

var _selection_strategy: SelectionStrategy = null


func _init(strategy: SelectionStrategy = null) -> void:
	if strategy != null:
		_selection_strategy = strategy
	else:
		_selection_strategy = TournamentSelectionStrategy.new()


func set_selection_strategy(strategy: SelectionStrategy) -> void:
	if strategy != null:
		_selection_strategy = strategy


func get_selection_strategy() -> SelectionStrategy:
	return _selection_strategy


func build_next_population_brains(
	ranked_brains: Array[NeuralNetwork],
	champion_brain: NeuralNetwork,
	population_size: int,
	stagnation_count: int
) -> Dictionary:
	var pool: Array[NeuralNetwork] = []
	if champion_brain != null:
		pool.append(champion_brain.clone())

	for candidate in ranked_brains:
		if candidate != null:
			var duplicate_found: bool = false
			for existing in pool:
				if existing == candidate:
					duplicate_found = true
					break
			if not duplicate_found:
				pool.append(candidate.clone())
		if pool.size() >= PARENT_POOL_LIMIT:
			break

	var brains: Array[NeuralNetwork] = []
	if pool.is_empty():
		for _i in range(population_size):
			brains.append(NeuralNetwork.new(SimulationConfig.DEFAULT_NETWORK_LAYERS))
		return {
			"brains": brains,
			"elite_count": 0,
			"strategy_name": _selection_strategy.get_display_name(),
		}

	var elite_count: int = mini(ELITE_SLOTS, mini(pool.size(), population_size))
	for i in range(elite_count):
		brains.append(pool[i].clone())

	var random_tail: int = mini(RANDOM_SLOTS, maxi(0, population_size - elite_count))
	var offspring_count: int = maxi(0, population_size - elite_count - random_tail)
	var stagnation_boost: bool = stagnation_count >= 3

	for idx in range(offspring_count):
		var parent_a: NeuralNetwork = _selection_strategy.select_parent(pool)
		if parent_a == null:
			parent_a = pool[0]
		var child: NeuralNetwork
		if pool.size() > 1 and randf() < 0.70:
			var parent_b: NeuralNetwork = _selection_strategy.select_parent(pool)
			if parent_b == null:
				parent_b = pool[0]
			child = parent_a.crossover(parent_b)
		else:
			child = parent_a.clone()

		var mut_rate: float = 0.16
		var mut_strength: float = 0.28
		if stagnation_boost and idx % 2 == 0:
			mut_rate = 0.28
			mut_strength = 0.48
		child.mutate(mut_rate, mut_strength)
		brains.append(child)

	for _r in range(random_tail):
		brains.append(NeuralNetwork.new(SimulationConfig.DEFAULT_NETWORK_LAYERS))

	return {
		"brains": brains,
		"elite_count": elite_count,
		"strategy_name": _selection_strategy.get_display_name(),
	}


func build_seeded_population(seed_pool: Array[NeuralNetwork], population_size: int) -> Array[NeuralNetwork]:
	var assigned_brains: Array[NeuralNetwork] = []
	if seed_pool.is_empty():
		for _i in range(population_size):
			assigned_brains.append(NeuralNetwork.new(SimulationConfig.DEFAULT_NETWORK_LAYERS))
		return assigned_brains

	for i in range(population_size):
		if i < ELITE_SLOTS:
			assigned_brains.append(seed_pool[i % seed_pool.size()].clone())
		elif i >= population_size - RANDOM_SLOTS:
			assigned_brains.append(NeuralNetwork.new(SimulationConfig.DEFAULT_NETWORK_LAYERS))
		else:
			var parent_a: NeuralNetwork = _selection_strategy.select_parent(seed_pool)
			if parent_a == null:
				parent_a = seed_pool[i % seed_pool.size()]
			var parent_b: NeuralNetwork = _selection_strategy.select_parent(seed_pool)
			if parent_b == null:
				parent_b = seed_pool[randi() % seed_pool.size()]
			var child: NeuralNetwork = parent_a.crossover(parent_b) if seed_pool.size() > 1 and randf() < 0.65 else parent_a.clone()
			child.mutate(0.14, 0.22)
			assigned_brains.append(child)

	return assigned_brains
