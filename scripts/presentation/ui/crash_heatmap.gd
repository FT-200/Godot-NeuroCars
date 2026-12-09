class_name CrashHeatmap
extends Node2D

# Сколько поколений держится каждая точка аварии (текущее + ещё 2 = 3 поколения)
@export var lifetime_generations: int = 3
@export var max_points: int = 500

var current_generation: int = 1
var crashes: Array = [] # Каждый элемент: {"pos": Vector2, "gen": int}


func add_crash(world_pos: Vector2, gen: int) -> void:
	current_generation = gen
	crashes.append({"pos": world_pos, "gen": gen})
	if crashes.size() > max_points:
		crashes.pop_front()
	queue_redraw()


func set_generation(gen: int) -> void:
	current_generation = gen
	var kept: Array = []
	for item in crashes:
		var age: int = current_generation - int(item["gen"])
		if age >= 0 and age < lifetime_generations:
			kept.append(item)
	crashes = kept
	queue_redraw()


func clear_all() -> void:
	crashes.clear()
	queue_redraw()


func _draw() -> void:
	for item in crashes:
		var age: int = current_generation - int(item["gen"])
		if age < 0 or age >= lifetime_generations:
			continue
		var fade: float = float(lifetime_generations - age) / float(lifetime_generations)
		var local_pos: Vector2 = to_local(item["pos"])
		# Многослойное свечение: частые аварии в одном месте складываются в яркий красный очаг
		draw_circle(local_pos, 26.0, Color(1.0, 0.12, 0.08, 0.11 * fade))
		draw_circle(local_pos, 14.0, Color(1.0, 0.22, 0.10, 0.24 * fade))
		draw_circle(local_pos, 5.0, Color(1.0, 0.35, 0.18, 0.85 * fade))
