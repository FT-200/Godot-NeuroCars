class_name MapDefinition
extends RefCounted

var id: StringName = &""
var title: String = ""
var subtitle: String = ""
var difficulty_stars: int = 1
var scene_path: String = ""
var laps_per_route_switch: int = 3
var recommended_population: int = 50


func _init(
	p_id: StringName = &"",
	p_title: String = "",
	p_subtitle: String = "",
	p_difficulty_stars: int = 1,
	p_scene_path: String = "",
	p_laps_per_route_switch: int = 3,
	p_recommended_population: int = 50
) -> void:
	id = p_id
	title = p_title
	subtitle = p_subtitle
	difficulty_stars = p_difficulty_stars
	scene_path = p_scene_path
	laps_per_route_switch = p_laps_per_route_switch
	recommended_population = p_recommended_population
