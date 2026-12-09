class_name StaticMapRepository
extends MapRepository

var _maps: Array[MapDefinition] = []


func _init() -> void:
	_maps = [
		MapDefinition.new(
			&"nordschleife",
			"Nürburgring Nordschleife",
			"Классическая трасса • 1 развилка • смена на GP-петлю",
			1,
			"res://scenes/maps/map_01_nordschleife.tscn",
			3,
			50
		),
		MapDefinition.new(
			&"coastal_loop",
			"Azure Coastal Sprint",
			"Скоростное побережье • внутренняя срезка • пирс-петля",
			2,
			"res://scenes/maps/map_02_coastal_loop.tscn",
			3,
			50
		),
		MapDefinition.new(
			&"canyon_switch",
			"Redrock Canyon",
			"Парные шлюзы коридоров • динамические ворота • развилка",
			3,
			"res://scenes/maps/map_03_canyon_switch.tscn",
			3,
			50
		),
		MapDefinition.new(
			&"urban_grid",
			"Metro District Circuit",
			"Городские кварталы • 2 аллеи-срезки • плотные переходы",
			4,
			"res://scenes/maps/map_04_urban_grid.tscn",
			3,
			50
		),
		MapDefinition.new(
			&"alpine_pass",
			"Alpine Switchbacks",
			"Горный серпантин • 2 развилки • 3 варианта маршрута",
			5,
			"res://scenes/maps/map_05_alpine_pass.tscn",
			3,
			50
		),
		MapDefinition.new(
			&"apex_gauntlet",
			"Apex Proving Grounds",
			"Финальный полигон • узкие шиканы • 3 маршрута и шлюзы",
			6,
			"res://scenes/maps/map_06_apex_gauntlet.tscn",
			3,
			50
		),
	]


func get_all_maps() -> Array[MapDefinition]:
	return _maps.duplicate()


func get_map_by_index(index: int) -> MapDefinition:
	if _maps.is_empty():
		return null
	var clamped_idx: int = clampi(index, 0, _maps.size() - 1)
	return _maps[clamped_idx]


func get_map_count() -> int:
	return _maps.size()
