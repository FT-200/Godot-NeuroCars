class_name ProgressRepository
extends RefCounted


func save_snapshot(_snapshot: TrainingSnapshot) -> bool:
	push_error("ProgressRepository.save_snapshot() must be implemented by subclass")
	return false


func load_snapshot(_map_id: String) -> TrainingSnapshot:
	push_error("ProgressRepository.load_snapshot() must be implemented by subclass")
	return null


func inspect_snapshot_meta(_map_id: String) -> Dictionary:
	push_error("ProgressRepository.inspect_snapshot_meta() must be implemented by subclass")
	return {"exists": false, "generation": 0, "best_fitness": 0.0}


func has_snapshot(_map_id: String) -> bool:
	push_error("ProgressRepository.has_snapshot() must be implemented by subclass")
	return false


func get_storage_location(_map_id: String) -> String:
	push_error("ProgressRepository.get_storage_location() must be implemented by subclass")
	return ""
