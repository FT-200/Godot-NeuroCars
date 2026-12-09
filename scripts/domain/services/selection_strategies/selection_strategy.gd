class_name SelectionStrategy
extends RefCounted


func get_strategy_id() -> StringName:
	return &"base"


func get_display_name() -> String:
	return "Базовая стратегия"


func get_short_label() -> String:
	return "База"


func select_parent(pool: Array[NeuralNetwork]) -> NeuralNetwork:
	if pool.is_empty():
		return null
	return pool[0]
