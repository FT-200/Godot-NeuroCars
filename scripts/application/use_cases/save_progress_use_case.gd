class_name SaveProgressUseCase
extends RefCounted

var _repository: ProgressRepository = null


func _init(repository: ProgressRepository) -> void:
	_repository = repository


func execute(
	map_id: String,
	generation: int,
	best_fitness: float,
	best_lap_time: float,
	best_brain: NeuralNetwork,
	top_pool: Array[NeuralNetwork]
) -> Dictionary:
	if best_brain == null:
		return {
			"ok": false,
			"message": "Пока нечего сохранять",
			"storage_path": "",
		}

	var snapshot: TrainingSnapshot = TrainingSnapshot.new()
	snapshot.version = 2
	snapshot.map_id = map_id if not map_id.is_empty() else "unknown"
	snapshot.generation = maxi(1, generation)
	snapshot.best_fitness = best_fitness
	snapshot.best_lap_time = best_lap_time
	snapshot.best_brain_ever = best_brain.clone()

	var pool_copy: Array[NeuralNetwork] = []
	for net in top_pool:
		if net != null:
			pool_copy.append(net.clone())
	if pool_copy.is_empty():
		pool_copy.append(best_brain.clone())
	snapshot.top_brains = pool_copy

	var saved: bool = _repository.save_snapshot(snapshot)
	return {
		"ok": saved,
		"message": ("Сохранено! (Поколение %d)" % snapshot.generation) if saved else "Ошибка записи файла сохранения!",
		"storage_path": _repository.get_storage_location(snapshot.map_id),
	}
