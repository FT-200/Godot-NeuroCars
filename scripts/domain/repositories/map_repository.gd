class_name MapRepository
extends RefCounted


func get_all_maps() -> Array[MapDefinition]:
	push_error("MapRepository.get_all_maps() must be implemented by subclass")
	return []


func get_map_by_index(_index: int) -> MapDefinition:
	push_error("MapRepository.get_map_by_index() must be implemented by subclass")
	return null


func get_map_count() -> int:
	push_error("MapRepository.get_map_count() must be implemented by subclass")
	return 0
