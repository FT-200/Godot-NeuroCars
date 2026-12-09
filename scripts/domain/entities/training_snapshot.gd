class_name TrainingSnapshot
extends RefCounted

var version: int = 2
var map_id: String = "unknown"
var generation: int = 1
var best_fitness: float = 0.0
var best_lap_time: float = INF
var best_brain_ever: NeuralNetwork = null
var top_brains: Array[NeuralNetwork] = []


func is_valid(expected_layers: Array[int]) -> bool:
	return best_brain_ever != null and best_brain_ever.is_compatible_with(expected_layers)
