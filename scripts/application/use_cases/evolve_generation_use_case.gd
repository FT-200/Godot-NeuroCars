class_name EvolveGenerationUseCase
extends RefCounted

var _evolver: GeneticEvolver = null


func _init(evolver: GeneticEvolver) -> void:
	_evolver = evolver


func execute(
	ranked_brains: Array[NeuralNetwork],
	top_fitness: float,
	current_best_fitness: float,
	current_best_brain: NeuralNetwork,
	population_size: int,
	stagnation_count: int
) -> Dictionary:
	var new_record: bool = top_fitness > current_best_fitness
	var next_best_fitness: float = top_fitness if new_record else current_best_fitness
	var next_best_brain: NeuralNetwork = current_best_brain
	var next_stagnation: int = stagnation_count + 1

	if new_record:
		next_stagnation = 0
		if not ranked_brains.is_empty() and ranked_brains[0] != null:
			next_best_brain = ranked_brains[0].clone()

	var top_pool: Array[NeuralNetwork] = []
	for i in range(mini(6, ranked_brains.size())):
		if ranked_brains[i] != null:
			top_pool.append(ranked_brains[i].clone())

	var evo_result: Dictionary = _evolver.build_next_population_brains(
		ranked_brains,
		next_best_brain,
		population_size,
		next_stagnation
	)

	return {
		"new_record": new_record,
		"best_fitness": next_best_fitness,
		"best_brain_ever": next_best_brain,
		"stagnation_count": next_stagnation,
		"top_pool": top_pool,
		"next_brains": evo_result["brains"],
		"elite_count": evo_result["elite_count"],
		"strategy_name": evo_result["strategy_name"],
	}
