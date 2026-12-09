class_name ElitistSelectionStrategy
extends SelectionStrategy


func get_strategy_id() -> StringName:
	return &"elitist"


func get_display_name() -> String:
	return "Элитарный отбор (Топ-3)"


func get_short_label() -> String:
	return "Элита"


func select_parent(pool: Array[NeuralNetwork]) -> NeuralNetwork:
	if pool.is_empty():
		return null
	if pool.size() == 1:
		return pool[0]
	var top_limit: int = mini(3, pool.size())
	var base_weights: Array[float] = [0.60, 0.27, 0.13]
	var total_weight: float = 0.0
	for i in range(top_limit):
		total_weight += base_weights[i]
	var roll: float = randf() * maxf(total_weight, 0.001)
	var acc: float = 0.0
	for i in range(top_limit):
		acc += base_weights[i]
		if roll <= acc:
			return pool[i]
	return pool[0]
