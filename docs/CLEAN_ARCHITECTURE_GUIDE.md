# Чистая архитектура (Clean Architecture) и паттерны проектирования в NeuroCars (ПМ-7)

Этот документ — полный разбор рефакторинга проекта **Godot NeuroCars** под стандарты **Clean Architecture** (Роберт Мартин) и паттерна проектирования **Strategy** (плюс архитектурный паттерн **Repository**).

---

## 1. Структура папок проекта (в Проводнике)

```text
Gadot-NeiroCars/
├── project.godot                     # Конфиг движка, слои физики (1..5), главная сцена main.tscn
├── scenes/                           # Визуальные сцены и префабы (.tscn) — часть Presentation
│   ├── main.tscn                     # Корневая сцена (Composition Root)
│   ├── agents/car.tscn               # Префаб машины + 9 RayCast2D
│   ├── ui/hud.tscn                   # Статический каркас HUD (TopBar, StatsPanel, HotkeysLabel)
│   ├── maps/map_01..06.tscn          # 6 трасс (стены, чекпоинты, ворота, спавнеры)
│   ├── obstacles/*.tscn              # Префабы препятствий
│   └── track/dynamic_gate.tscn       # Подвижные ворота маршрута
├── scripts/                          # Вся логика разделена по 4 слоям Clean Architecture:
│   ├── domain/                       # [СЛОЙ 1] Чистая бизнес-логика (extends RefCounted, НОЛЬ движка/ФС)
│   │   ├── config/
│   │   │   └── simulation_config.gd  # Константы физики, штрафы, награды, слои нейросети [13,14,8,2]
│   │   ├── entities/
│   │   │   ├── neural_network.gd     # Сущность «Мозг» (MLP, predict, crossover, mutate, to/from_dict)
│   │   │   ├── map_definition.gd     # Сущность «Карта» (типизированный DTO/Entity вместо словаря)
│   │   │   └── training_snapshot.gd  # Сущность «Снимок обучения» для сохранения/загрузки
│   │   ├── repositories/             # Абстрактные интерфейсы (контракты) хранилищ — принцип DIP
│   │   │   ├── progress_repository.gd
│   │   │   └── map_repository.gd
│   │   └── services/
│   │       ├── genetic_evolver.gd    # Сервис эволюции (работает с NeuralNetwork, а не с Car!)
│   │       └── selection_strategies/ # Паттерн STRATEGY (отбор родителей)
│   │           ├── selection_strategy.gd
│   │           ├── tournament_selection_strategy.gd
│   │           ├── roulette_selection_strategy.gd
│   │           └── elitist_selection_strategy.gd
│   ├── application/                  # [СЛОЙ 2] Сценарии использования (Use Cases)
│   │   └── use_cases/
│   │       ├── evolve_generation_use_case.gd  # Переход к новому поколению, рекорды, пул топов
│   │       ├── save_progress_use_case.gd      # Валидация + создание TrainingSnapshot + запись через Repo
│   │       └── load_progress_use_case.gd      # Загрузка TrainingSnapshot + засев популяции через Evolver
│   ├── infrastructure/               # [СЛОЙ 3] Реализации контрактов (JSON/диск, каталоги)
│   │   ├── persistence/
│   │   │   └── json_progress_repository.gd    # Реализация ProgressRepository через FileAccess + JSON
│   │   └── maps/
│   │       └── static_map_repository.gd       # Реализация MapRepository (реестр 6 карт)
│   └── presentation/                 # [СЛОЙ 4] Godot-ноды, физика, ввод, рендер, UI
│       ├── simulation/
│       │   └── simulation_manager.gd          # Оркестратор сцен + Composition Root (DI-сборка)
│       ├── agents/car.gd
│       ├── track/{track_map,checkpoint_node,dynamic_track_gate,obstacle_spawner,track_geometry_builder}.gd
│       ├── obstacles/{obstacle_base,rock_obstacle,stop_sign_obstacle,barrier_obstacle,pedestrian_obstacle}.gd
│       └── ui/{hud,camera_controller,pip_camera_panel,crash_heatmap}.gd
└── docs/
    ├── DEFENSE_GUIDE.md              # Шпаргалка по обработчикам событий и сигналам
    └── CLEAN_ARCHITECTURE_GUIDE.md   # Этот файл
```

---

## 2. Правило зависимостей (Dependency Rule) и зачем мы перенесли файлы

Главный закон Clean Architecture: **зависимости направлены только внутрь** (`Presentation` → `Application` → `Domain`; `Infrastructure` → `Domain`). Внутренние слои **ничего не знают** о внешних.

```text
+---------------------------------------------------------------+
| Presentation (SimulationManager, Car, HUD, TrackMap, Camera)  |
|   знает сцены Godot, физику, кнопки, клавиши, сигналы         |
+------------------------------+--------------------------------+
                               | вызывает Use Cases и DI-сборку
                               v
+---------------------------------------------------------------+
| Application (Use Cases: EvolveGeneration, Save/LoadProgress)  |
|   знает ТОЛЬКО Domain-сущности, сервисы и интерфейсы Repo     |
+------------------------------+--------------------------------+
                               | использует
                               v
+---------------------------------------------------------------+
| Domain (NeuralNetwork, MapDefinition, TrainingSnapshot,       |
|         GeneticEvolver, SelectionStrategy, Repo Interfaces)   |
|   НОЛЬ Node2D, НОЛЬ FileAccess/JSON, НОЛЬ HUD/Car             |
+------------------------------^--------------------------------+
                               | реализует интерфейсы (DIP)
+------------------------------+--------------------------------+
| Infrastructure (JsonProgressRepository, StaticMapRepository)  |
|   знает детали хранения: FileAccess, JSON, user://, .tscn     |
+---------------------------------------------------------------+
```

### Конкретные нарушения архитектуры, которые мы исправили:
1. **`GeneticEvolver` зависел от ноды `Car`**: раньше `scripts/ai/genetic_evolver.gd` принимал `sorted_cars: Array` (физические ноды `CharacterBody2D` из слоя Presentation) и читал `car.brain`. Теперь `GeneticEvolver` находится в `scripts/domain/services/genetic_evolver.gd` и принимает чистые доменные сущности `ranked_brains: Array[NeuralNetwork]`. Прослойку «вытащить мозги из машин» делает `SimulationManager` перед вызовом `EvolveGenerationUseCase`.
2. **`SimulationManager` сам работал с диском и JSON**: раньше `save_progress()` и `load_progress()` внутри `SimulationManager` напрямую дергали `FileAccess.open`, `JSON.stringify`, `JSON.parse_string`. Теперь это инкапсулировано в `JsonProgressRepository` (Infrastructure), а менеджер вызывает только `SaveProgressUseCase` / `LoadProgressUseCase`. Если завтра захотим сохранять веса в SQLite или на облачный API — заменим одну реализацию `ProgressRepository`, не трогая ни `SimulationManager`, ни `UseCase`, ни `Domain`.
3. **`HUD` напрямую обращался к статическому `MapRegistry`**: раньше UI сам лез в глобальный реестр карт. Теперь список `Array[MapDefinition]` приходит сверху из `SimulationManager` через метод `hud.set_available_maps(maps)`, то есть UI работает только с готовой моделью отображения.

---

## 3. Реализованные паттерны проектирования

### Паттерн 1: Strategy (Стратегия — поведенческий паттерн GoF)
- **Проблема:** в генетическом алгоритме отбор родителей (`_select_parent`) был зашит жёстко в `static func` внутри `GeneticEvolver`. Чтобы поэкспериментировать с другим способом отбора, приходилось бы переписывать `GeneticEvolver` или городить `if/elif` по строкам.
- **Решение:**
  - Базовый контракт [`SelectionStrategy`](../scripts/domain/services/selection_strategies/selection_strategy.gd) объявляет `select_parent(pool: Array[NeuralNetwork]) -> NeuralNetwork`, `get_strategy_id()`, `get_display_name()`, `get_short_label()`.
  - 3 взаимозаменяемые реализации:
    1. [`TournamentSelectionStrategy`](../scripts/domain/services/selection_strategies/tournament_selection_strategy.gd) (`Турнир`) — берёт двух случайных кандидатов со смещением к топу и выбирает лучшего (баланс скорости обучения и разнообразия).
    2. [`RouletteSelectionStrategy`](../scripts/domain/services/selection_strategies/roulette_selection_strategy.gd) (`Рулетка`) — взвешивает шансы пропорционально `(N - i)^2`, давая шанс средним особям для поиска объездных путей.
    3. [`ElitistSelectionStrategy`](../scripts/domain/services/selection_strategies/elitist_selection_strategy.gd) (`Элита`) — скрещивает строго Топ-3 (`60% / 27% / 13%`), максимально быстро закрепляя найденный маршрут.
  - [`GeneticEvolver`](../scripts/domain/services/genetic_evolver.gd) хранит `_selection_strategy: SelectionStrategy` и меняет её на лету через `set_selection_strategy(...)`.
  - В интерфейсе (кнопка `Отбор: Турнир [T]` и клавиша **`T`**) стратегию можно переключать прямо во время заезда без перезапуска симуляции!

### Паттерн 2: Repository + Dependency Inversion Principle (DIP)
- **Контракты в Domain:** [`ProgressRepository`](../scripts/domain/repositories/progress_repository.gd) и [`MapRepository`](../scripts/domain/repositories/map_repository.gd).
- **Реализации в Infrastructure:** [`JsonProgressRepository`](../scripts/infrastructure/persistence/json_progress_repository.gd) и [`StaticMapRepository`](../scripts/infrastructure/maps/static_map_repository.gd).
- **Composition Root (`_wire_architecture()`):** в [`SimulationManager`](../scripts/presentation/simulation/simulation_manager.gd) создаются конкретные репозитории и передаются через конструктор `_init(...)` внутрь Use Cases (Dependency Injection без фреймворков).

---

## 4. Почему кнопка лежит в `presentation/ui/` и почему `Button.new()`, а не префаб `.tscn`?

### Почему кнопки находятся в `scripts/presentation/ui/` (`hud.gd` и `pip_camera_panel.gd`)?
- Любая кнопка — это элемент ввода/вывода пользователя (`Control` / `Button` из движка Godot), поэтому по Clean Architecture она обязана жить в самом внешнем слое **Presentation**.
- Причём **UI-компонент не выполняет бизнес-логику сам**: кнопка в `hud.gd` только **испускает сигнал** (`strategy_cycle_requested.emit()`, `save_requested.emit()`), а `SimulationManager` переводит это событие в вызов Use Case или смену стратегии.

### Почему часть кнопок в `hud.tscn` (визуально), а `ActionBar` и `PiP` созданы кодом (`Button.new()`)?
1. **Визуальные кнопки в `scenes/ui/hud.tscn` (`TopBar`)** — статический каркас, который редко меняется (селектор карт, чекбокс переноса, скорость, камера, маршрут). Их удобно выравнивать в 2D-редакторе Godot и просматривать ещё до запуска.
2. **Кнопки в `ActionBar` (`hud.gd:_make_action_btn`) и в мини-экране `PiP` (`pip_camera_panel.gd:_build_ui`)** созданы программно через `Button.new()` по трём практическим причинам:
   - **Однотипность (DRY):** `ActionBar` — это ряд из 5 одинаковых по стилю кнопок (`Отбор`, `След. пок.`, `Сохранить`, `Загрузить`, `PiP`), отличающихся только текстом, шириной и сигналом. Вызов хелпера `_make_action_btn("...", width)` избавляет от копипаста настроек `focus_mode = FOCUS_NONE`, `custom_minimum_size` и стилей в редакторе.
   - **Безболезненный Git-мердж командной работы:** `.tscn` — текстовый файл со строгими индексами нод и sub_resource; когда два разработчика правят одну `.tscn`-сцену в разных ветках (как было с `hud.tscn` и `feature/pip-camera`), возникают сложные merge-конфликты. Создание панели `PiP` или второго ряда кнопок в `.gd`-скрипте изолировано в коде и мержится гораздо чище.
   - **Самодостаточный виджет (`PipCameraPanel`):** мини-экран слежки оформлен как переиспользуемый компонент (`class_name PipCameraPanel extends PanelContainer`): достаточно сделать `PipCameraPanelScript.new()`, и вся внутренняя иерархия (`MarginContainer` → `VBoxContainer` → шапка с `Tab`/`✕` + `SubViewport`) гарантированно соберётся с нужными параметрами, даже без отдельного `.tscn`-файла.
- **Компромисс (когда лучше префаб `.tscn`):** сложные формы с десятками контролов, анимациями и адаптивной вёрсткой лучше выносить в отдельный `.tscn`-префаб, а динамические тулбары и компактные виджеты без сложной графики удобнее генерировать через фабричный метод вроде `_make_action_btn()`.

---

## 5. Важные нюансы и частые ошибки в Godot 4 (чтобы не наступить на грабли)

1. **Никогда не пишите `:=` при работе с `Array`, `Dictionary`, `Variant`:** в Godot 4.x конструкции вроде `var x := arr[0] > best` или `var d := dict.get(...)` вызывают ошибку компиляции `Cannot infer the type ... because the value doesn't have a set type`. Всегда указывайте тип явно: `var x: bool = ...`.
2. **Никогда не дублируйте `class_name`:** при перемещении скрипта обязательно удаляйте старый файл, иначе Godot упадёт с ошибкой конфликта глобальных классов.
3. **Пути в `.tscn` и `.uid`-файлы:** при переносе `.gd`-скрипта между папками обязательно обновляйте `ext_resource ... path="res://..."` во всех `.tscn`-сценах и переносите `.gd.uid` рядом со скриптом, чтобы ссылки в инспекторе не бились.
4. **Типизированные массивы `Array[T]`:** передавать `Array` в функцию с параметром `Array[NeuralNetwork]` в рантайме нельзя без явного создания `var typed: Array[NeuralNetwork] = []` — движок бросит runtime type mismatch. Именно поэтому `EvolveGenerationUseCase` и `StaticMapRepository` возвращают строго типизированные массивы.
5. **Синхронизация ускорения симуляции (`x1..x100`):** нельзя менять только `Engine.time_scale` без увеличения `Engine.physics_ticks_per_second`, иначе физический `delta` вырастет, и машины начнут «телепортироваться» сквозь стены.
