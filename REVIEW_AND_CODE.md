# NeuroCars — Разбор проекта, найденные ошибки и референс-код (Code Bullet Edition)

> **Важно:** ни один из ваших скриптов (`scripts/*.gd`), ни оригинальная карта (`scenes/main.tscn`), ни `project.godot` **не перезаписывались**.
> В проекте обновлены только визуал машины (`scenes/car.tscn`) и добавлена новая альтернативная карта (`scenes/track_v2.tscn`) — она сразу работает с вашим текущим кодом (просто откройте `scenes/track_v2.tscn` в Godot и нажмите **F6**).

---

## 1. Критические ошибки, которые мешают проекту работать прямо сейчас

### 1.1. Главная поломка старой карты (`scenes/main.tscn`) — машина физически шире трассы
Мы проверили геометрию полигонов в `scenes/main.tscn` (кстати, респект за попытку обвести **Нюрбургринг**!):
- Хитбокс вашей машины (`RectangleShape2D`): **40 × 20 px** (полуширина = **10 px**).
- Расстояние от `SpawnPoint` `(611, 408)` до внешней стены (`CollisionPolygon2D`): **9.66 px**.
- Расстояние до внутренней стены (`CollisionPolygon2D3`): **8.16 px**.
- Полная ширина коридора на старте: **~17.8 px**.

Итог: машина **уже в момент спавна торчит внутри обеих стен** и должна умирать на 1-м кадре.

### 1.2. На корневом узле `Main` в `scenes/main.tscn` не прикреплён скрипт `main.gd`
В `scenes/main.tscn` скрипт `hud.gd` прикреплён к `HUD`, а `res://scripts/main.gd` **не висит вообще ни на одном узле**. Из-за этого при запуске `main.tscn` машины даже не спавнятся.
- **Аналогия с Unity:** как создать `GameManager.cs`, но забыть перетащить его на объект в иерархии сцены.

### 1.3. Непропорциональный скейл физического тела (`Walls`) + сдвинутый `Main`
В `scenes/main.tscn`:
- `Main` сдвинут в `position = Vector2(587, 348)` — корень сцены уровня в Godot всегда лучше держать в `(0, 0)`.
- `Walls` (`StaticBody2D`) имеет `scale = Vector2(1.34, 0.173)` — **почти в 8 раз сплющен по Y**!
  - В Godot (как и в Unity с `Collider2D`) **никогда нельзя непропорционально скейлить физические тела и коллайдеры**: ломаются нормали столкновений, искажаются лучи `RayCast2D`, а полигоны превращаются в кошмар при редактировании. Всегда держите `scale = (1, 1)` у `StaticBody2D`, `CharacterBody2D`, `CollisionPolygon2D` и `SpawnPoint`.
- Все `CollisionPolygon2D` на старой карте имеют `build_mode = 1` (`BUILD_SEGMENTS` — бесконечно тонкая линия без толщины) и **не имеют визуала** (без режима `Debug -> Visible Collision Shapes` трасса вообще невидима). На высокой скорости (`time_scale = 5`) машина может пролетать сквозь тонкую линию.
- В `project.godot` не задана главная сцена (`run/main_scene`), поэтому `F5` будет спрашивать, что запускать.

### 1.4. Битые поля `null` и дублирующийся `HUD` в `scenes/car.tscn` *(уже почищено при ремоделе)*
В оригинальном `scenes/car.tscn` были две скрытые мины:
1. В файле сцены сохранились строки:
   ```ini
   max_speed = null
   turn_speed = null
   ```
   Такое случается в Godot, если поменять тип `@export`-переменной в скрипте после сохранения сцены — при спавне это ломает типизированные `float`-поля.
2. Внутри префаба `car.tscn` лежал лишний `CanvasLayer` (`HUD/StatsLabel` с текстом `"Поколение 1"`). При спавне 40–50 машин на экране рисовалось **50 одинаковых надписей друг поверх друга** поверх настоящего HUD.

### 1.5. Уязвимости фитнес-функции в `scripts/car.gd`
Посмотрите на строки 25–30 вашего `car.gd`:
```gdscript
fitness += velocity.length() * delta * 0.1

if time_alive > 3.0 and fitness < 50.0:
    die()
    return
```
Здесь сразу **три проблемы**:
1. **Бесконечная накрутка кругами:** машина может просто крутиться на пятачке по кругу или развернуться и поехать **назад** — и наберёт бесконечный `fitness`, а поколение **никогда не закончится** (нет лимита времени на поколение!).
2. **Несправедливая смерть на 3-й секунде:** при `max_speed = 350` и `throttle = 0.45` машина едет `157.5 px/s`, за 3 секунды наберёт `157.5 * 3 * 0.1 = 47.25 < 50.0` и **умрёт просто за то, что ехала аккуратно**.
3. **Мёртвые машины жрут CPU:** после `die()` у машины все 5 `RayCast2D` продолжают просчитывать физику каждый тик, хотя машина уже мертва.

### 1.6. Проблемы эволюции и безопасности дерева в `scripts/main.gd`
1. **Небезопасный респавн внутри физического коллбэка:** `move_and_collide()` → `die()` → `crashed.emit()` → `_on_car_crashed()` → `next_generation()` → `queue_free()` + `add_child()` вызываются прямо внутри `_physics_process`. В Godot смену поколения нужно откладывать через `next_generation.call_deferred()`.
2. **Слабый отбор родителей:** `parent_brains[randi() % parent_brains.size()]` даёт 5-му месту (которое могло разбиться на 1-м повороте) **точно такой же шанс на потомство**, как и 1-му месту! Нужен взвешенный отбор (пропорционально `fitness²`) + **кроссовер** (скрещивание двух родителей) + **5–10% случайных "иммигрантов"** (свежие случайные мозги, чтобы не застревать в локальном минимуме).
3. **Одинаковая мутация для всех:** `mutate(0.2, 0.35)` с равномерным шумом `randf_range` слишком грубая для тонкой полировки траектории. Лучше гауссовский шум `randfn(0.0, strength)` и разделение потомства: часть с малой мутацией (дотачивают рекорд), часть с крупной (ищут новые повороты).
4. **Нет `Engine.max_physics_steps_per_frame` и сброса `time_scale`:** в `hud.gd` при `Engine.time_scale = 5.0` (и особенно при x10) нужно поднимать `Engine.max_physics_steps_per_frame`, иначе на просадке FPS физика начнёт замедляться. А при выходе из сцены стоит возвращать `Engine.time_scale = 1.0`.
5. **Отрисовка лучей у всех 50 машин сразу:** 50 × 5 = 250 линий превращают экран в кашу. В стиле **Code Bullet** лучи и подсветку показывают только **текущему лидеру** (или по кнопке `R`).
6. **Нет сохранения лучшего мозга:** закрыли окно после 50 поколений — весь прогресс исчез. Сохранение весов в `user://best_brain.json` занимает ~20 строк.

---

## 2. Памятка Unity → Godot (чтобы не наступать на грабли)

| Привычка из Unity | Как правильно в Godot 4 |
|---|---|
| `GameObject` + `Component` | Узел (`Node`) + дочерние узлы. Один скрипт = один узел (композиция через детей) |
| `Prefab` | Отдельная сцена `.tscn`, спавнится через `PackedScene.instantiate()` |
| `FixedUpdate(Time.fixedDeltaTime)` | `_physics_process(delta)` (60 тиков/сек по умолчанию) |
| `Destroy(go)` внутри физики | `queue_free()`, а перестройку сцены из физики — через `.call_deferred()` |
| `Physics2D.Raycast` + `LayerMask` | Узел `RayCast2D` (слои 1..32). У вас уже правильно: `Walls` = слой 1, `Car` = слой 2, `Checkpoints` на `track_v2` = слой 4 (маска 2) |
| `Start()` / `Awake()` | `_ready()` (вызывается после добавления в дерево; осторожно: `position`/`brain` задавайте **до** `add_child()` или внутри init-метода!) |
| `Time.timeScale = 5f` | `Engine.time_scale = 5.0` + увеличить `Engine.max_physics_steps_per_frame` |
| `OnTriggerEnter2D` | Сигнал `body_entered` у `Area2D` (именно так работают чекпоинты на `track_v2.tscn`!) |

---

## 3. Roadmap фич для настоящего вайба Code Bullet

1. **Чекпоинты + бонус за скорость** — уже готовы на `scenes/track_v2.tscn` (`Checkpoints/Checkpoint_00..23`, слой 4 / маска 2, финишная линия = `Checkpoint_23`).
2. **Живая визуализация нейросети на HUD** — граф нейронов текущего лидера в углу экрана: линии зелёные/красные по знаку веса, нейроны загораются в реальном времени (код ниже!).
3. **Визуальный поворот передних колёс** — в новом `scenes/car.tscn` колёса вынесены отдельными узлами `$CarModel/Wheels/WheelFL` и `WheelFR`, достаточно крутить им `rotation = steer * 0.45`.
4. **Плавная физика газа + лёгкий дрифт + следы шин (`Line2D` skidmarks)** — делает гонку зрелищнее в разы.
5. **Кнопки управления эволюцией:**
   - Скорость: `x1 / x2 / x5 / x10`
   - `Пробел` — принудительно завершить поколение (если осталась 1 медленная машина)
   - `R` — показать/скрыть лучи сенсоров (только лидер / все / выкл)
   - `S` / `L` — сохранить и загрузить чемпиона в JSON
6. **График прогресса рекорда по поколениям** — маленькая `Line2D` внизу HUD, как в видео Code Bullet!
7. **Режим "Игрок против ИИ"** — добавьте флаг `@export var is_player: bool = false` в `car.gd`, и сможете сами погонять против своего чемпиона 50-го поколения на WASD!

---

## 4. Готовый референс-код (НЕ применён к проекту — изучайте и переносите сами)

Весь код ниже совместим с новым `scenes/car.tscn` и новой картой `scenes/track_v2.tscn` (включая все 24 чекпоинта и поворотные передние колёса).

### 4.1. `scripts/neural_network.gd`
Что улучшено: гауссовская мутация `randfn`, скрещивание (`crossover`), расширенный диапазон весов `[-5, 5]`, сохранение активаций для визуализатора и экспорт/импорт в JSON.

```gdscript
class_name NeuralNetwork
extends RefCounted

var input_nodes: int
var hidden_nodes: int
var output_nodes: int

var weights_ih: Array = []
var weights_ho: Array = []
var bias_h: Array = []
var bias_o: Array = []

# Сохраняем последние активации для Code Bullet визуализатора на HUD
var last_inputs: Array = []
var last_hidden: Array = []
var last_outputs: Array = []

func _init(inputs: int = 6, hidden: int = 8, outputs: int = 2) -> void:
	input_nodes = inputs
	hidden_nodes = hidden
	output_nodes = outputs
	weights_ih = _create_matrix(hidden_nodes, input_nodes)
	weights_ho = _create_matrix(output_nodes, hidden_nodes)
	bias_h = _create_array(hidden_nodes)
	bias_o = _create_array(output_nodes)

func _create_matrix(rows: int, cols: int) -> Array:
	var mat: Array = []
	for i in range(rows):
		var row: Array = []
		for j in range(cols):
			row.append(randf_range(-1.0, 1.0))
		mat.append(row)
	return mat

func _create_array(size: int) -> Array:
	var arr: Array = []
	for i in range(size):
		arr.append(randf_range(-1.0, 1.0))
	return arr

func predict(inputs: Array) -> Array:
	last_inputs = inputs.duplicate()
	var hidden: Array = []
	for i in range(hidden_nodes):
		var sum: float = bias_h[i]
		for j in range(input_nodes):
			sum += inputs[j] * weights_ih[i][j]
		hidden.append(tanh(sum))
	last_hidden = hidden

	var outputs: Array = []
	for i in range(output_nodes):
		var sum: float = bias_o[i]
		for j in range(hidden_nodes):
			sum += hidden[j] * weights_ho[i][j]
		outputs.append(tanh(sum))
	last_outputs = outputs

	return outputs

func clone() -> NeuralNetwork:
	var copy := NeuralNetwork.new(input_nodes, hidden_nodes, output_nodes)
	copy.weights_ih = weights_ih.duplicate(true)
	copy.weights_ho = weights_ho.duplicate(true)
	copy.bias_h = bias_h.duplicate(true)
	copy.bias_o = bias_o.duplicate(true)
	return copy

# Скрещивание двух родителей (uniform crossover)
func crossover(other: NeuralNetwork) -> NeuralNetwork:
	var child := clone()
	for i in range(hidden_nodes):
		if randf() < 0.5:
			child.bias_h[i] = other.bias_h[i]
		for j in range(input_nodes):
			if randf() < 0.5:
				child.weights_ih[i][j] = other.weights_ih[i][j]

	for i in range(output_nodes):
		if randf() < 0.5:
			child.bias_o[i] = other.bias_o[i]
		for j in range(hidden_nodes):
			if randf() < 0.5:
				child.weights_ho[i][j] = other.weights_ho[i][j]
	return child

# Гауссовская мутация: в основном плавная подстройка, иногда резкий скачок
func mutate(rate: float = 0.15, strength: float = 0.3) -> void:
	for i in range(weights_ih.size()):
		for j in range(weights_ih[i].size()):
			weights_ih[i][j] = _mutate_val(weights_ih[i][j], rate, strength)
	for i in range(weights_ho.size()):
		for j in range(weights_ho[i].size()):
			weights_ho[i][j] = _mutate_val(weights_ho[i][j], rate, strength)
	for i in range(bias_h.size()):
		bias_h[i] = _mutate_val(bias_h[i], rate, strength)
	for i in range(bias_o.size()):
		bias_o[i] = _mutate_val(bias_o[i], rate, strength)

func _mutate_val(val: float, rate: float, strength: float) -> float:
	var r := randf()
	if r < rate * 0.08:
		return randf_range(-2.0, 2.0) # Редкий полный сброс веса (выход из тупика)
	elif r < rate:
		return clampf(val + randfn(0.0, strength), -5.0, 5.0)
	return val

func to_dict() -> Dictionary:
	return {
		"input_nodes": input_nodes,
		"hidden_nodes": hidden_nodes,
		"output_nodes": output_nodes,
		"weights_ih": weights_ih,
		"weights_ho": weights_ho,
		"bias_h": bias_h,
		"bias_o": bias_o,
	}

static func from_dict(d: Dictionary) -> NeuralNetwork:
	var nn := NeuralNetwork.new(int(d["input_nodes"]), int(d["hidden_nodes"]), int(d["output_nodes"]))
	nn.weights_ih = d["weights_ih"].duplicate(true)
	nn.weights_ho = d["weights_ho"].duplicate(true)
	nn.bias_h = d["bias_h"].duplicate(true)
	nn.bias_o = d["bias_o"].duplicate(true)
	return nn
```

---

### 4.2. `scripts/car.gd`
Что улучшено: чекпоинт-фитнес + бонус за скорость, защита от кружения на месте (`checkpoint_timeout`), плавный разгон, поворот передних колёс новой модели, отключение лучей после смерти и отрисовка лучей только для лидера.

```gdscript
extends CharacterBody2D

signal crashed(car)

@export var max_speed: float = 380.0
@export var min_speed: float = 70.0
@export var acceleration: float = 420.0
@export var turn_speed: float = 3.8
@export var checkpoint_timeout: float = 5.0
@export var is_player: bool = false # Включи true, чтобы самому погонять на WASD против ИИ!

var brain: NeuralNetwork
var is_alive: bool = true
var fitness: float = 0.0
var current_speed: float = 120.0

var next_checkpoint: int = 0
var checkpoints_passed: int = 0
var laps: int = 0
var time_since_checkpoint: float = 0.0

var show_rays: bool = false
var is_elite: bool = false

@onready var sensors: Array = $Sensors.get_children()
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var wheel_fl: Polygon2D = $CarModel/Wheels/WheelFL
@onready var wheel_fr: Polygon2D = $CarModel/Wheels/WheelFR

func _ready() -> void:
	if brain == null:
		# Входы: 5 лучей + текущая нормализованная скорость = 6 входов
		brain = NeuralNetwork.new(sensors.size() + 1, 8, 2)

func _physics_process(delta: float) -> void:
	if not is_alive:
		return

	time_since_checkpoint += delta
	# Если за 5 секунд не доехала до следующего чекпоинта — крутится или застряла
	if not is_player and time_since_checkpoint > checkpoint_timeout:
		die()
		return

	var steer: float = 0.0
	var target_throttle: float = 1.0

	if is_player:
		steer = Input.get_axis("ui_left", "ui_right")
		target_throttle = 1.0 if Input.is_action_pressed("ui_up") else (0.2 if Input.is_action_pressed("ui_down") else 0.5)
	else:
		# 1. Собираем данные с 5 лучей + текущую скорость
		var inputs: Array = []
		for ray: RayCast2D in sensors:
			if ray.is_colliding():
				var dist := ray.global_position.distance_to(ray.get_collision_point())
				var max_len := ray.target_position.length()
				inputs.append(clampf(dist / max_len, 0.0, 1.0))
			else:
				inputs.append(1.0)
		inputs.append(current_speed / max_speed)

		# 2. Запрашиваем действие у нейросети
		var outputs := brain.predict(inputs)
		steer = outputs[0] # [-1..1]
		target_throttle = (outputs[1] + 1.0) * 0.5 # [0..1]

	# 3. Плавная физика разгона и поворота
	var target_speed := lerpf(min_speed, max_speed, target_throttle)
	current_speed = move_toward(current_speed, target_speed, acceleration * delta)

	rotation += steer * turn_speed * delta
	velocity = transform.x * current_speed

	# Бонус к внешке: поворачиваем передние колёса новой 2D-модели!
	if wheel_fl and wheel_fr:
		wheel_fl.rotation = steer * 0.45
		wheel_fr.rotation = steer * 0.45

	# Микро-бонус за движение (для ранжирования между чекпоинтами)
	fitness += (current_speed / max_speed) * delta * 2.0

	var collision := move_and_collide(velocity * delta)
	if collision:
		die()
		return

	if show_rays:
		queue_redraw()

# Вызывается из main.gd, когда машина пересекает Area2D чекпоинта
func on_checkpoint_reached(index: int, total_checkpoints: int) -> void:
	if not is_alive:
		return
	if index != next_checkpoint:
		return

	checkpoints_passed += 1
	# Главная награда: +100 за чекпоинт + бонус за скорость прохождения!
	var speed_bonus := maxf(0.0, checkpoint_timeout - time_since_checkpoint) * 18.0
	fitness += 100.0 + speed_bonus
	time_since_checkpoint = 0.0

	next_checkpoint = (next_checkpoint + 1) % total_checkpoints
	if next_checkpoint == 0:
		laps += 1
		fitness += 500.0 # Бонус за полный круг!

func set_leader_highlight(is_leader: bool) -> void:
	if not is_alive:
		return
	show_rays = is_leader
	z_index = 10 if is_leader else (3 if is_elite else 1)
	if is_leader:
		modulate = Color(0.25, 1.0, 0.35, 1.0) # Ярко-зелёный лидер
	elif is_elite:
		modulate = Color(1.0, 0.85, 0.25, 1.0) # Золотой элитный клон прошлого поколения
	else:
		modulate = Color(1.0, 1.0, 1.0, 0.88) # Обычная машина
	queue_redraw()

func die() -> void:
	if not is_alive:
		return
	is_alive = false
	show_rays = false
	z_index = 0
	modulate = Color(1.0, 1.0, 1.0, 0.18)

	# Отключаем лучи и коллайдер мёртвой машины — огромная экономия CPU!
	for ray: RayCast2D in sensors:
		ray.enabled = false
	collision_shape.set_deferred("disabled", true)

	queue_redraw()
	crashed.emit(self)

func _draw() -> void:
	if not is_alive or not show_rays:
		return
	for ray: RayCast2D in sensors:
		var end_pos: Vector2
		var line_color: Color
		if ray.is_colliding():
			end_pos = to_local(ray.get_collision_point())
			line_color = Color(1.0, 0.25, 0.25, 0.85)
		else:
			end_pos = to_local(ray.to_global(ray.target_position))
			line_color = Color(0.2, 1.0, 0.45, 0.4)
		draw_line(to_local(ray.global_position), end_pos, line_color, 1.6)
```

---

### 4.3. `scripts/main.gd`
Что улучшено: автоматическое подключение всех 24 чекпоинтов с `track_v2.tscn`, 50 машин, взвешенный отбор `fitness²` + кроссовер + элита + случайные иммигранты, лимит времени поколения, живая подсветка лидера, безопасный `call_deferred`, сохранение/загрузка чемпиона (`S` / `L`) и принудительный скип поколения (`Пробел`).

```gdscript
extends Node2D

const SAVE_PATH := "user://best_brain.json"

@export var car_scene: PackedScene = preload("res://scenes/car.tscn")
@export var population_size: int = 50
@export var max_generation_time: float = 45.0

var generation: int = 1
var cars: Array = []
var alive_count: int = 0
var best_fitness: float = 0.0
var best_brain_ever: NeuralNetwork = null
var generation_timer: float = 0.0
var total_checkpoints: int = 0
var current_leader: Node2D = null
var show_all_rays: bool = false

@onready var spawn_point: Marker2D = $SpawnPoint
@onready var hud: CanvasLayer = $HUD
@onready var checkpoints_root: Node2D = get_node_or_null("Checkpoints")

func _ready() -> void:
	_setup_checkpoints()
	spawn_generation([])

func _setup_checkpoints() -> void:
	if checkpoints_root == null:
		return
	var cps := checkpoints_root.get_children()
	total_checkpoints = cps.size()
	for i in range(total_checkpoints):
		var area := cps[i] as Area2D
		if area:
			area.body_entered.connect(_on_checkpoint_body_entered.bind(i))

func _on_checkpoint_body_entered(body: Node2D, cp_index: int) -> void:
	if body.has_method("on_checkpoint_reached"):
		body.on_checkpoint_reached(cp_index, total_checkpoints)

func _physics_process(delta: float) -> void:
	if alive_count <= 0:
		return

	generation_timer += delta
	if generation_timer >= max_generation_time:
		_force_end_generation()
		return

	_update_leader()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				_force_end_generation()
			KEY_R:
				show_all_rays = not show_all_rays
			KEY_S:
				save_best_brain()
			KEY_L:
				load_best_brain()

func _update_leader() -> void:
	var best_alive: Node2D = null
	var best_val: float = -1.0
	for c in cars:
		if c.is_alive and c.fitness > best_val:
			best_val = c.fitness
			best_alive = c

	if best_alive != current_leader or show_all_rays:
		current_leader = best_alive
		for c in cars:
			if c.is_alive:
				c.set_leader_highlight(c == current_leader)
				if show_all_rays:
					c.show_rays = true

	if current_leader and hud.has_method("update_live_leader"):
		hud.update_live_leader(current_leader.fitness, current_leader.laps, generation_timer, current_leader.brain)

func spawn_generation(scored_parents: Array) -> void:
	for c in cars:
		if is_instance_valid(c):
			c.queue_free()
	cars.clear()

	alive_count = population_size
	generation_timer = 0.0
	current_leader = null

	for i in range(population_size):
		var car := car_scene.instantiate()
		car.global_position = spawn_point.global_position
		car.global_rotation = spawn_point.global_rotation

		if scored_parents.size() > 0:
			if i < 3:
				# 3 лучших чемпиона без мутаций (элитизм — рекорд не падает!)
				car.brain = scored_parents[i % scored_parents.size()].brain.clone()
				car.is_elite = true
			elif i < 10:
				# Тонкая полировка лучшего чемпиона
				car.brain = scored_parents[0].brain.clone()
				car.brain.mutate(0.12, 0.14)
			elif i < population_size - 5:
				# Кроссовер двух взвешенных родителей + средняя мутация
				var p1: NeuralNetwork = _pick_weighted_parent(scored_parents)
				var p2: NeuralNetwork = _pick_weighted_parent(scored_parents)
				car.brain = p1.crossover(p2)
				car.brain.mutate(0.18, 0.35)
			else:
				# 5 свежих случайных машин (генетическое разнообразие)
				car.brain = null

		car.crashed.connect(_on_car_crashed)
		add_child(car)
		cars.append(car)

	hud.update_stats(generation, alive_count, population_size, best_fitness)

func _pick_weighted_parent(scored_parents: Array) -> NeuralNetwork:
	# Квадратичный вес (fitness^2): лидер получает гораздо больше потомков!
	var total_weight: float = 0.0
	for p in scored_parents:
		total_weight += pow(maxf(p.fitness, 1.0), 2.0)

	var roll := randf() * total_weight
	var acc: float = 0.0
	for p in scored_parents:
		acc += pow(maxf(p.fitness, 1.0), 2.0)
		if acc >= roll:
			return p.brain
	return scored_parents[0].brain

func _on_car_crashed(_car) -> void:
	alive_count -= 1
	hud.update_stats(generation, alive_count, population_size, best_fitness)
	if alive_count <= 0:
		next_generation.call_deferred()

func _force_end_generation() -> void:
	for c in cars:
		if is_instance_valid(c) and c.is_alive:
			c.is_alive = false
	alive_count = 0
	next_generation.call_deferred()

func next_generation() -> void:
	if cars.is_empty():
		return
	cars.sort_custom(func(a, b): return a.fitness > b.fitness)

	if cars[0].fitness > best_fitness:
		best_fitness = cars[0].fitness
		best_brain_ever = cars[0].brain.clone()

	var top_parents: Array = []
	for i in range(mini(8, cars.size())):
		top_parents.append({"brain": cars[i].brain, "fitness": cars[i].fitness})

	# Всегда страхуем лучшим мозгом за всю историю
	if best_brain_ever != null:
		top_parents[0] = {"brain": best_brain_ever, "fitness": best_fitness}

	generation += 1
	spawn_generation(top_parents)

func save_best_brain() -> void:
	if best_brain_ever == null:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(best_brain_ever.to_dict()))
		print("Чемпион сохранён в ", ProjectSettings.globalize_path(SAVE_PATH))

func load_best_brain() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if parsed is Dictionary:
		best_brain_ever = NeuralNetwork.from_dict(parsed)
		spawn_generation([{"brain": best_brain_ever, "fitness": maxf(best_fitness, 100.0)}])
		print("Чемпион загружен!")
```

---

### 4.4. `scripts/hud.gd`
Что улучшено: ступенчатое ускорение `x1 → x2 → x5 → x10`, корректный `max_physics_steps_per_frame`, сброс `time_scale` при выходе и передача мозга лидера в визуализатор.

```gdscript
extends CanvasLayer

const SPEEDS := [1.0, 2.0, 5.0, 10.0]

var speed_index: int = 0
var _gen: int = 1
var _alive: int = 50
var _total: int = 50
var _best: float = 0.0
var _leader_fit: float = 0.0
var _leader_laps: int = 0
var _timer: float = 0.0

@onready var stats_label: Label = $StatsLabel
@onready var speed_button: Button = $SpeedButton
@onready var nn_visualizer: Control = get_node_or_null("NNVisualizer")

func _ready() -> void:
	Engine.max_physics_steps_per_frame = 16
	speed_button.pressed.connect(_on_speed_button_pressed)

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func update_stats(gen: int, alive: int, total: int, best: float) -> void:
	_gen = gen
	_alive = alive
	_total = total
	_best = best
	_refresh_text()

func update_live_leader(fit: float, laps: int, timer: float, brain: NeuralNetwork) -> void:
	_leader_fit = fit
	_leader_laps = laps
	_timer = timer
	_refresh_text()
	if nn_visualizer and nn_visualizer.has_method("set_brain"):
		nn_visualizer.set_brain(brain)

func _refresh_text() -> void:
	stats_label.text = "Поколение: %d  (%.1fс)\nЖивых: %d / %d  |  Кругов: %d\nЛидер: %.0f  |  Рекорд: %.0f" % [
		_gen, _timer, _alive, _total, _leader_laps, _leader_fit, _best
	]

func _on_speed_button_pressed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()
	var s: float = SPEEDS[speed_index]
	Engine.time_scale = s
	speed_button.text = "Скорость: x%d" % int(s)
```

---

### 4.5. БОНУС: `scripts/nn_visualizer.gd` (живой граф нейросети в стиле Code Bullet!)
Как подключить: добавьте внутри `HUD` узел `Control`, назовите его `NNVisualizer`, поставьте в правый нижний угол (размер `260 × 170`) и повесьте на него этот скрипт:

```gdscript
extends Control

var current_brain: NeuralNetwork = null

func set_brain(brain: NeuralNetwork) -> void:
	current_brain = brain
	queue_redraw()

func _draw() -> void:
	# Полупрозрачная подложка
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.11, 0.78), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.14, 0.62, 0.98, 0.6), false, 2.0)

	if current_brain == null or current_brain.last_inputs.is_empty():
		return

	var pad := 22.0
	var xs := [pad, size.x * 0.5, size.x - pad]
	var layers := [current_brain.last_inputs, current_brain.last_hidden, current_brain.last_outputs]
	var positions := [[], [], []]

	for l in range(3):
		var count: int = layers[l].size()
		for i in range(count):
			var y := size.y * 0.5 if count == 1 else lerpf(pad, size.y - pad, float(i) / float(count - 1))
			positions[l].append(Vector2(xs[l], y))

	# Связи Input -> Hidden
	for h in range(current_brain.hidden_nodes):
		for inp in range(current_brain.input_nodes):
			var w: float = current_brain.weights_ih[h][inp]
			var col := Color(0.2, 0.95, 0.5, clampf(absf(w) * 0.35, 0.08, 0.85)) if w >= 0 else Color(1.0, 0.25, 0.3, clampf(absf(w) * 0.35, 0.08, 0.85))
			draw_line(positions[0][inp], positions[1][h], col, clampf(absf(w) * 0.9, 0.6, 3.0))

	# Связи Hidden -> Output
	for o in range(current_brain.output_nodes):
		for h in range(current_brain.hidden_nodes):
			var w: float = current_brain.weights_ho[o][h]
			var col := Color(0.2, 0.95, 0.5, clampf(absf(w) * 0.4, 0.1, 0.9)) if w >= 0 else Color(1.0, 0.25, 0.3, clampf(absf(w) * 0.4, 0.1, 0.9))
			draw_line(positions[1][h], positions[2][o], col, clampf(absf(w) * 1.1, 0.7, 3.5))

	# Сами нейроны (яркость = текущая активация)
	for l in range(3):
		for i in range(layers[l].size()):
			var act: float = layers[l][i]
			var fill := Color(0.15, 0.9, 0.45) if act >= 0 else Color(0.95, 0.25, 0.3)
			fill = fill.lerp(Color(0.12, 0.15, 0.2), 1.0 - clampf(absf(act), 0.15, 1.0))
			draw_circle(positions[l][i], 7.0, fill)
			draw_arc(positions[l][i], 7.0, 0.0, TAU, 16, Color(0.92, 0.95, 1.0, 0.9), 1.5)
```

---

## 5. Что именно изменено в проекте

| Файл | Статус | Что сделано |
|---|---|---|
| `scenes/car.tscn` | **Обновлён (только модель/сцена)** | Заменён белый `ColorRect` на векторную модель GT3-суперкара `CarModel` (кузов, спойлер, фары с лучами, 4 отдельных колеса, стекло с бликом, воздухозаборники, тень). Почищены битые `max_speed/turn_speed = null` и лишний дубль `HUD`. Хитбокс `40×20` и 5 `RayCast2D` сохранены. |
| `scenes/track_v2.tscn` | **Создан (новая карта)** | Новая Гран-При трасса `1600×900` (под `Camera2D` с `zoom = 0.8` идеально ложится в `1280×720`): ширина `110 px`, минимальный радиус `103 px`, сплошные непробиваемые стены с `scale = (1, 1)`, 0 самопересечений, скошенная трава, гравийные ловушки, красно-белые поребрики, паддок с вертолётной площадкой, трибуна, деревья, стилизованный HUD и 24 готовых `Area2D`-чекпоинта. |
| `scenes/main.tscn` | **Не тронут** | Ваша старая карта полностью сохранена. |
| `scripts/*.gd` | **Не тронуты** | Все 4 ваших скрипта остались без единой правки. |
| `project.godot` | **Не тронут** | Настройки проекта не менялись. |
