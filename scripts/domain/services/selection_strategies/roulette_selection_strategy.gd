class_name RouletteSelectionStrategy
extends SelectionStrategy


func get_strategy_id() -> StringName:
	return &"roulette"


func get_display_name() -> String:
	return "Рулеточный отбор"


func get_short_label() -> String:
	return "Рулетка"


func select_parent(pool: Array[NeuralNetwork]) -> NeuralNetwork:
	if pool.is_empty():
		return null
	if pool.size() == 1:
		return pool[0]
	var n: int = pool.size()
	var total_weight: float = 0.0
	for i in range(n):
		var rank: float = float(n - i)
		total_weight += rank * rank
	var roll: float = randf() * maxf(total_weight, 0.001)
	var acc: float = 0.0
	for i in range(n):
		var rank: float = float(n - i)
		acc += rank * rank
		if roll <= acc:
			return pool[i]
	return pool[n - 1]
