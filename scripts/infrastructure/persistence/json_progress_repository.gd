class_name JsonProgressRepository
extends ProgressRepository


func _build_path(map_id: String) -> String:
	var safe_slug: String = map_id if not map_id.is_empty() else "map_0"
	return "user://neurocars_save_" + safe_slug + ".json"


func has_snapshot(map_id: String) -> bool:
	return FileAccess.file_exists(_build_path(map_id))


func get_storage_location(map_id: String) -> String:
	return ProjectSettings.globalize_path(_build_path(map_id))


func inspect_snapshot_meta(map_id: String) -> Dictionary:
	var path: String = _build_path(map_id)
	if not FileAccess.file_exists(path):
		return {"exists": false, "generation": 0, "best_fitness": 0.0}
	var raw_text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		return {"exists": false, "generation": 0, "best_fitness": 0.0}
	var d: Dictionary = parsed as Dictionary
	return {
		"exists": true,
		"generation": int(d.get("generation", 0)),
		"best_fitness": float(d.get("best_fitness", 0.0)),
	}


func save_snapshot(snapshot: TrainingSnapshot) -> bool:
	if snapshot == null or snapshot.best_brain_ever == null:
		return false

	var serialized_pool: Array = []
	for net in snapshot.top_brains:
		if net != null:
			serialized_pool.append(net.to_dict())
	if serialized_pool.is_empty():
		serialized_pool.append(snapshot.best_brain_ever.to_dict())

	var payload: Dictionary = {
		"version": snapshot.version,
		"map_id": snapshot.map_id,
		"generation": snapshot.generation,
		"best_fitness": snapshot.best_fitness,
		"best_lap_time": -1.0 if snapshot.best_lap_time >= 99999.0 else snapshot.best_lap_time,
		"best_brain_ever": snapshot.best_brain_ever.to_dict(),
		"top_brains": serialized_pool,
	}

	var path: String = _build_path(snapshot.map_id)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload))
	f.close()
	return true


func load_snapshot(map_id: String) -> TrainingSnapshot:
	var path: String = _build_path(map_id)
	if not FileAccess.file_exists(path):
		return null

	var raw_text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		return null

	var d: Dictionary = parsed as Dictionary
	var best_dict: Variant = d.get("best_brain_ever", null)
	if not (best_dict is Dictionary):
		return null

	var loaded_best: NeuralNetwork = NeuralNetwork.from_dict(best_dict as Dictionary)
	var snapshot: TrainingSnapshot = TrainingSnapshot.new()
	snapshot.version = int(d.get("version", 2))
	snapshot.map_id = String(d.get("map_id", map_id))
	snapshot.generation = maxi(1, int(d.get("generation", 1)))
	snapshot.best_fitness = float(d.get("best_fitness", 0.0))
	var saved_lap: float = float(d.get("best_lap_time", -1.0))
	snapshot.best_lap_time = saved_lap if saved_lap > 0.0 else INF
	snapshot.best_brain_ever = loaded_best

	var loaded_pool: Array[NeuralNetwork] = []
	var raw_pool: Variant = d.get("top_brains", [])
	if raw_pool is Array:
		for entry in (raw_pool as Array):
			if entry is Dictionary:
				var net: NeuralNetwork = NeuralNetwork.from_dict(entry as Dictionary)
				if net.is_compatible_with(SimulationConfig.DEFAULT_NETWORK_LAYERS):
					loaded_pool.append(net)
	if loaded_pool.is_empty():
		loaded_pool.append(loaded_best)
	snapshot.top_brains = loaded_pool

	return snapshot
