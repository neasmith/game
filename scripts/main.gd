extends Node3D
## Прототип: отряд, враги, панели с числами.
##
## Дорога разделена стенкой. Слева узкая полоса с панелями, справа широкая с врагами.
## Отряд стреляет сам. Стреляет только первый ряд, но чем больше бойцов, тем сильнее пуля.
## Панель меняет размер отряда, когда отряд проходит сквозь неё по левой полосе.
## Каждый залп, попавший в панель, прибавляет к её числу единицу.
## Враг, дошедший до линии отряда, убивает бойцов. Бойцы кончились — забег окончен.
##
## Числа ниже можно менять в инспекторе: выдели узел Main и смотри справа.

@export_group("Отряд")
@export var start_count := 4
## Насколько сильно отряд сдвигается за движение пальца.
@export var move_sensitivity := 0.007
## Пауза между залпами, в секундах.
@export var fire_interval := 0.3
@export var bullet_speed := 45.0
## Сколько бойцов рисуем. Остальные считаются, но не видны.
@export var max_visible_soldiers := 36

@export_group("Враги")
@export var enemy_hp := 3.0
@export var enemy_speed := 5.0
## Пауза между появлениями врагов в начале забега.
@export var spawn_interval := 1.0
## Меньше этой паузы интервал не станет.
@export var spawn_interval_min := 0.2
## Как быстро растёт сложность. 0.03 значит: вдвое сложнее через 33 секунды.
@export var difficulty_ramp := 0.03

@export_group("Панели")
## Пауза между панелями, в секундах.
@export var gate_interval := 5.0
## Самое маленькое и самое большое число на новой панели (со знаком минус).
@export var gate_start_min := 2
@export var gate_start_max := 6
## На сколько хуже становится новая панель за каждую секунду забега.
@export var gate_ramp := 0.1
## Сколько прибавляет один залп, попавший в панель.
@export var gate_gain_per_hit := 1

const ROAD_HALF_WIDTH := 3.0
const WALL_X := -1.0
const WALL_END_Z := -5.0
const SPAWN_Z := -55.0
const SQUAD_Z := 0.0
const COLUMNS := 6
const SOLDIER_SPACING := 0.45
const ENEMY_HIT_HALF_WIDTH := 0.5
const RESTART_DELAY := 0.6
const RECORD_PATH := "user://record.cfg"

@onready var squad: Node3D = $Squad
@onready var score_label: Label = $UI/Score
@onready var game_over_label: Label = $UI/GameOver

var soldiers: Array[MeshInstance3D] = []
var bullets: Array[MeshInstance3D] = []
var enemies: Array[MeshInstance3D] = []
var gates: Array[Node3D] = []

var soldier_mesh: CapsuleMesh
var bullet_mesh: SphereMesh
var enemy_mesh: CapsuleMesh
var gate_mesh: BoxMesh
var squad_label: Label3D

var count := 0
var elapsed := 0.0
var kills := 0
var record := 0
var fire_timer := 0.0
var spawn_timer := 1.5
var gate_timer := 2.0
var game_over := false
var game_over_time := 0.0


func _ready() -> void:
	_make_meshes()
	_load_record()

	squad_label = _make_label3d(140)
	squad_label.position = Vector3(0.0, 1.6, 0.0)
	squad.add_child(squad_label)

	for i in max_visible_soldiers:
		var soldier := MeshInstance3D.new()
		soldier.mesh = soldier_mesh
		soldier.hide()
		squad.add_child(soldier)
		soldiers.append(soldier)

	game_over_label.hide()
	_set_count(start_count)
	_update_score()


func _make_meshes() -> void:
	soldier_mesh = CapsuleMesh.new()
	soldier_mesh.radius = 0.17
	soldier_mesh.height = 0.7
	soldier_mesh.material = _flat_material(Color(0.2, 0.5, 0.95))

	bullet_mesh = SphereMesh.new()
	bullet_mesh.radius = 0.1
	bullet_mesh.height = 0.2
	var bullet_material := _flat_material(Color(1.0, 0.85, 0.2))
	bullet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_mesh.material = bullet_material

	enemy_mesh = CapsuleMesh.new()
	enemy_mesh.radius = 0.3
	enemy_mesh.height = 1.2
	enemy_mesh.material = _flat_material(Color(0.9, 0.25, 0.2))

	gate_mesh = BoxMesh.new()
	gate_mesh.size = Vector3(ROAD_HALF_WIDTH + WALL_X - 0.1, 1.5, 0.12)


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


func _make_label3d(font_size: int) -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = font_size
	label.outline_size = 24
	label.pixel_size = 0.005
	return label


# ---------- ввод ----------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and not game_over:
		squad.position.x += event.relative.x * move_sensitivity
		_clamp_squad()
	elif event is InputEventScreenTouch and event.pressed and game_over:
		if game_over_time >= RESTART_DELAY:
			get_tree().reload_current_scene()


func _clamp_squad() -> void:
	var limit := ROAD_HALF_WIDTH - _formation_half_width() - 0.2
	squad.position.x = clampf(squad.position.x, -limit, limit)


# ---------- главный цикл ----------

func _process(delta: float) -> void:
	if game_over:
		game_over_time += delta
		return

	elapsed += delta
	var difficulty := 1.0 + elapsed * difficulty_ramp
	var speed := enemy_speed * sqrt(difficulty)

	fire_timer -= delta
	if fire_timer <= 0.0:
		fire_timer = fire_interval
		_fire_volley()

	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = maxf(spawn_interval_min, spawn_interval / difficulty)
		_spawn_enemy(difficulty)

	gate_timer -= delta
	if gate_timer <= 0.0:
		gate_timer = gate_interval
		_spawn_gate()

	_move_bullets(delta)
	_move_gates(delta, speed)
	_move_enemies(delta, speed)
	_update_score()


# ---------- отряд ----------

func _columns() -> int:
	return mini(count, COLUMNS)


func _formation_half_width() -> float:
	return (_columns() - 1) * SOLDIER_SPACING * 0.5


func _set_count(value: int) -> void:
	count = maxi(value, 0)
	var columns := maxi(_columns(), 1)
	var half_width := _formation_half_width()
	for i in soldiers.size():
		var soldier := soldiers[i]
		soldier.visible = i < count
		if soldier.visible:
			var column := i % columns
			var row := i / columns
			soldier.position = Vector3(column * SOLDIER_SPACING - half_width, 0.35, row * SOLDIER_SPACING)
	squad_label.text = str(count)
	_clamp_squad()
	if count <= 0:
		_end_run()


func _fire_volley() -> void:
	var columns := _columns()
	if columns <= 0:
		return
	# Стреляет первый ряд. Сила пули растёт вместе с отрядом.
	var damage := float(count) / columns
	var half_width := _formation_half_width()
	for column in columns:
		var bullet := MeshInstance3D.new()
		bullet.mesh = bullet_mesh
		bullet.position = Vector3(squad.position.x + column * SOLDIER_SPACING - half_width, 0.45, SQUAD_Z - 0.4)
		bullet.set_meta("damage", damage)
		add_child(bullet)
		bullets.append(bullet)


# ---------- пули ----------

func _move_bullets(delta: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var bullet := bullets[i]
		bullet.position.z -= bullet_speed * delta
		if _bullet_hits_something(bullet):
			bullet.queue_free()
			bullets.remove_at(i)


func _bullet_hits_something(bullet: MeshInstance3D) -> bool:
	var x := bullet.position.x
	var z := bullet.position.z
	if z < SPAWN_Z - 5.0:
		return true
	# Стенка: пуля, летящая прямо в неё, пропадает.
	if absf(x - WALL_X) < 0.14:
		return z <= WALL_END_Z
	if x < WALL_X:
		for gate in gates:
			if z <= gate.position.z and z > gate.position.z - 1.5:
				_hit_gate(gate)
				return true
	for enemy in enemies:
		if absf(enemy.position.x - x) < ENEMY_HIT_HALF_WIDTH \
				and z <= enemy.position.z + 0.3 and z > enemy.position.z - 1.2:
			_damage_enemy(enemy, bullet.get_meta("damage"))
			return true
	return false


# ---------- враги ----------

func _spawn_enemy(difficulty: float) -> void:
	var enemy := MeshInstance3D.new()
	enemy.mesh = enemy_mesh
	# Враги идут только по правой, широкой полосе.
	enemy.position = Vector3(randf_range(WALL_X + 0.5, ROAD_HALF_WIDTH - 0.4), 0.6, SPAWN_Z)
	enemy.set_meta("hp", enemy_hp * difficulty)
	add_child(enemy)
	enemies.append(enemy)


func _damage_enemy(enemy: MeshInstance3D, damage: float) -> void:
	var hp: float = enemy.get_meta("hp") - damage
	enemy.set_meta("hp", hp)
	if hp <= 0.0:
		enemies.erase(enemy)
		enemy.queue_free()
		kills += 1


func _move_enemies(delta: float, speed: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[i]
		enemy.position.z += speed * delta
		if enemy.position.z >= SQUAD_Z:
			# Чем живучее враг, тем больше бойцов он забирает.
			var hp: float = enemy.get_meta("hp")
			var loss := maxi(1, ceili(hp / enemy_hp))
			enemies.remove_at(i)
			enemy.queue_free()
			_set_count(count - loss)
			if game_over:
				return


# ---------- панели ----------

func _spawn_gate() -> void:
	var value := -randi_range(gate_start_min, gate_start_max) - int(elapsed * gate_ramp)
	var gate := Node3D.new()
	gate.position = Vector3((-ROAD_HALF_WIDTH + WALL_X) * 0.5, 0.75, SPAWN_Z)
	var mesh := MeshInstance3D.new()
	mesh.mesh = gate_mesh
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = material
	gate.add_child(mesh)
	var label := _make_label3d(160)
	label.position = Vector3(0.0, 0.0, 0.1)
	gate.add_child(label)
	gate.set_meta("material", material)
	gate.set_meta("label", label)
	add_child(gate)
	gates.append(gate)
	_set_gate_value(gate, value)


func _set_gate_value(gate: Node3D, value: int) -> void:
	gate.set_meta("value", value)
	var label: Label3D = gate.get_meta("label")
	label.text = ("+%d" % value) if value > 0 else str(value)
	var material: StandardMaterial3D = gate.get_meta("material")
	if value > 0:
		material.albedo_color = Color(0.2, 0.8, 0.3, 0.6)
	elif value < 0:
		material.albedo_color = Color(0.9, 0.2, 0.2, 0.6)
	else:
		material.albedo_color = Color(0.6, 0.6, 0.6, 0.6)


func _hit_gate(gate: Node3D) -> void:
	# Панель засчитывает одно попадание за залп, иначе большой отряд накачивает её мгновенно.
	var last_hit: float = gate.get_meta("last_hit", -1.0)
	if elapsed - last_hit < fire_interval * 0.9:
		return
	gate.set_meta("last_hit", elapsed)
	_set_gate_value(gate, int(gate.get_meta("value")) + gate_gain_per_hit)


func _move_gates(delta: float, speed: float) -> void:
	for i in range(gates.size() - 1, -1, -1):
		var gate := gates[i]
		gate.position.z += speed * delta
		if gate.position.z >= SQUAD_Z:
			var value: int = gate.get_meta("value")
			gates.remove_at(i)
			gate.queue_free()
			# Панель срабатывает, только если отряд стоит в левой полосе.
			if squad.position.x < WALL_X:
				_set_count(count + value)
				if game_over:
					return


# ---------- счёт и конец забега ----------

func _end_run() -> void:
	if game_over:
		return
	game_over = true
	game_over_time = 0.0
	var is_record := kills > record
	if is_record:
		record = kills
		_save_record()
	var title := "Новый рекорд!" if is_record else "Отряд уничтожен"
	game_over_label.text = "%s\nУбито: %d · Рекорд: %d\nВремя: %d с\n\nКоснись экрана" % [title, kills, record, int(elapsed)]
	game_over_label.show()


func _update_score() -> void:
	score_label.text = "Убито: %d   Рекорд: %d" % [kills, record]


func _load_record() -> void:
	var file := ConfigFile.new()
	if file.load(RECORD_PATH) == OK:
		record = int(file.get_value("record", "kills", 0))


func _save_record() -> void:
	var file := ConfigFile.new()
	file.set_value("record", "kills", record)
	file.save(RECORD_PATH)
