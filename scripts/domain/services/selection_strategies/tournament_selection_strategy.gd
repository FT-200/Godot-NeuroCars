class_name TournamentSelectionStrategy
extends SelectionStrategy


func get_strategy_id() -> StringName:
	return &"tournament"


func get_display_name() -> String:
	return "Турнирный отбор"


func get_short_label() -> String:
	return "Турнир"


func select_parent(pool: Array[NeuralNetwork]) -> NeuralNetwork:
	if pool.is_empty():
		return null
	if pool.size() == 1:
		return pool[0]
	var a_idx: int = int(pow(randf(), 1.8) * float(pool.size()))
	var b_idx: int = int(pow(randf(), 1.8) * float(pool.size()))
	a_idx = clampi(a_idx, 0, pool.size() - 1)
	b_idx = clampi(b_idx, 0, pool.size() - 1)
	return pool[mini(a_idx, b_idx)]
