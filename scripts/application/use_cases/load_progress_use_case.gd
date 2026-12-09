class_name LoadProgressUseCase
extends RefCounted

var _repository: ProgressRepository = null
var _evolver: GeneticEvolver = null


func _init(repository: ProgressRepository, evolver: GeneticEvolver) -> void:
	_repository = repository
	_evolver = evolver


func inspect(map_id: String) -> Dictionary:
	return _repository.inspect_snapshot_meta(map_id)


func execute(map_id: String, population_size: int) -> Dictionary:
	if not _repository.has_snapshot(map_id):
		return {
			"ok": false,
			"error": "Для этой трассы пока нет сохранений",
		}

	var snapshot: TrainingSnapshot = _repository.load_snapshot(map_id)
	if snapshot == null:
		return {
			"ok": false,
			"error": "Файл сохранения повреждён или не содержит весов",
		}

	if not snapshot.is_valid(SimulationConfig.DEFAULT_NETWORK_LAYERS):
		return {
			"ok": false,
			"error": "Несовместимый формат нейросети в файле",
		}

	var assigned_brains: Array[NeuralNetwork] = _evolver.build_seeded_population(
		snapshot.top_brains,
		population_size
	)

	return {
		"ok": true,
		"error": "",
		"snapshot": snapshot,
		"assigned_brains": assigned_brains,
	}
