extends Node3D
## Прототип: отряд, враги, панели с числами.
##
## Дорога разделена стенкой. Слева узкая полоса с панелями, справа широкая с врагами.
## Стреляет каждый боец. Видно до 40 бойцов; если отряд больше, пули становятся сильнее.
## Пули летят прямо, поэтому целиться надо движением.
## Каждое попадание в панель прибавляет к её числу, пока не упрётся в максимум панели.
## Большой отряд качает быстрее и раньше освобождается для боя. Максимум растёт со временем, но медленнее врагов.
## Панель срабатывает, только если отряд стоит в левой полосе, когда она доезжает.
## Враги идут группами. Дошедший до линии отряда враг забирает бойцов: чем больше у него осталось жизни, тем больше.
##
## Числа ниже можно менять в инспекторе: выдели узел Main и смотри справа.

@export_group("Отряд")
@export var start_count := 4
## Насколько сильно отряд сдвигается за движение пальца.
@export var move_sensitivity := 0.007
## Каждый боец стреляет раз в столько секунд.
@export var fire_interval := 0.4
@export var bullet_speed := 45.0
## Урон одного бойца за выстрел.
@export var soldier_damage := 1.0
## Сколько урона «стоит» один боец. Враг с 9 жизнями, дошедший до отряда, заберёт 3 бойцов.
@export var soldier_hp := 3.0

@export_group("Враги")
@export var enemy_hp := 3.0
## За сколько секунд жизни новых врагов удваиваются.
@export var enemy_hp_doubling := 20.0
@export var enemy_speed := 5.0
## Пауза между группами врагов в начале забега.
@export var group_interval := 1.4
## Меньше этой паузы интервал не станет.
@export var group_interval_min := 0.6
## Через сколько секунд в группе становится на одного врага больше.
@export var group_growth := 15.0
@export var group_size_max := 6

@export_group("Панели")
## Пауза между панелями, в секундах.
@export var gate_interval := 5.0
## Максимум панели в начале забега.
@export var gate_max := 8.0
## За сколько секунд максимум панелей удваивается. Должно быть больше, чем у врагов.
@export var gate_doubling := 30.0
## Какую долю максимума прибавляет одно попадание обычной пули.
@export var gate_step := 0.03

const ROAD_HALF_WIDTH := 3.0
const WALL_X := -1.0
const WALL_HALF := 0.12
const WALL_END_Z := -5.0
const SPAWN_Z := -55.0
const BULLET_MAX_Z := -60.0
const SQUAD_Z := 0.0
const COLUMNS := 5
const SPACING := 0.4
const MAX_VISIBLE := 40
const ENEMY_HALF_WIDTH := 0.35
const ENEMY_HALF_DEPTH := 0.3
const GATE_HALF_DEPTH := 0.15
const RESTART_DELAY := 0.6
const RECORD_PATH := "user://record.cfg"

@onready var squad: Node3D = $Squad
@onready var score_label: Label = $UI/Score
@onready var game_over_label: Label = $UI/GameOver

var soldiers: Array[MeshInstance3D] = []
var bullets: Array[MeshInstance3D] = []
var bullet_damage := PackedFloat32Array()
var enemies: Array[MeshInstance3D] = []
var enemy_hps := PackedFloat32Array()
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
var fire_accum := 0.0
var next_shooter := 0
var group_timer := 1.5
var gate_timer := 2.0
var game_over := false
var game_over_time := 0.0


func _ready() -> void:
	_make_meshes()
	_load_record()

	squad_label = _make_label3d(140)
	squad_label.position = Vector3(0.0, 1.6, 0.0)
	squad.add_child(squad_label)

	for i in MAX_VISIBLE:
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
	soldier_mesh.radius = 0.15
	soldier_mesh.height = 0.7
	soldier_mesh.material = _material(Color(0.2, 0.5, 0.95))

	bullet_mesh = SphereMesh.new()
	bullet_mesh.radius = 0.08
	bullet_mesh.height = 0.16
	var bullet_material := _material(Color(1.0, 0.85, 0.2))
	bullet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_mesh.material = bullet_material

	enemy_mesh = CapsuleMesh.new()
	enemy_mesh.radius = 0.28
	enemy_mesh.height = 1.2
	enemy_mesh.material = _material(Color(0.9, 0.25, 0.2))

	gate_mesh = BoxMesh.new()
	gate_mesh.size = Vector3(ROAD_HALF_WIDTH + WALL_X - 0.1, 1.5, 0.12)


func _material(color: Color) -> StandardMaterial3D:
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

	_fire(delta)

	group_timer -= delta
	if group_timer <= 0.0:
		group_timer = maxf(group_interval_min, group_interval - elapsed * 0.01)
		_spawn_group()

	gate_timer -= delta
	if gate_timer <= 0.0:
		gate_timer = gate_interval
		_spawn_gate()

	_move_bullets(delta)
	_move_gates(delta)
	if not game_over:
		_move_enemies(delta)
	_update_score()


# ---------- отряд ----------

func _columns() -> int:
	return clampi(count, 1, COLUMNS)


func _formation_half_width() -> float:
	return (_columns() - 1) * SPACING * 0.5


func _set_count(value: int) -> void:
	count = maxi(value, 0)
	var columns := _columns()
	var half_width := _formation_half_width()
	for i in soldiers.size():
		var soldier := soldiers[i]
		soldier.visible = i < count
		if soldier.visible:
			var column := i % columns
			var row := i / columns
			soldier.position = Vector3(column * SPACING - half_width, 0.35, row * SPACING)
	squad_label.text = str(count)
	_clamp_squad()
	if count <= 0:
		_end_run()


func _fire(delta: float) -> void:
	var shooters := mini(count, MAX_VISIBLE)
	if shooters <= 0:
		return
	# Бойцы стреляют по очереди, поэтому пули идут ровным потоком.
	fire_accum = minf(fire_accum + delta * shooters / fire_interval, shooters)
	# Если бойцов больше, чем видно, каждая пуля несёт урон за нескольких.
	var damage := soldier_damage * count / shooters
	var size := clampf(1.0 + 0.3 * log(damage) / log(2.0), 1.0, 2.5)
	while fire_accum >= 1.0:
		fire_accum -= 1.0
		next_shooter %= shooters
		var soldier := soldiers[next_shooter]
		next_shooter += 1
		var bullet := MeshInstance3D.new()
		bullet.mesh = bullet_mesh
		bullet.scale = Vector3.ONE * size
		bullet.position = squad.position + soldier.position + Vector3(0.0, 0.1, -0.2)
		add_child(bullet)
		bullets.append(bullet)
		bullet_damage.append(damage)


# ---------- пули ----------

func _move_bullets(delta: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var bullet := bullets[i]
		var old_z := bullet.position.z
		var new_z := old_z - bullet_speed * delta
		bullet.position.z = new_z
		if _resolve_bullet(bullet.position.x, old_z, new_z, bullet_damage[i]):
			bullet.queue_free()
			bullets.remove_at(i)
			bullet_damage.remove_at(i)


## Проверяет, во что пуля попала за этот кадр. Возвращает true, если пулю пора убрать.
func _resolve_bullet(x: float, old_z: float, new_z: float, damage: float) -> bool:
	if new_z < BULLET_MAX_Z:
		return true
	# Стенка: пуля, летящая прямо в неё, пропадает.
	if absf(x - WALL_X) < WALL_HALF and new_z <= WALL_END_Z:
		return true
	if x < WALL_X:
		for gate in gates:
			var gate_z := gate.position.z
			if new_z <= gate_z + GATE_HALF_DEPTH and old_z >= gate_z - GATE_HALF_DEPTH:
				_pump_gate(gate, damage)
				return true
		return false
	# Ищем ближайшего врага, через которого пуля пролетела за этот кадр.
	var best := -1
	var best_z := -INF
	for j in enemies.size():
		var enemy := enemies[j]
		var enemy_z := enemy.position.z
		if enemy_z - ENEMY_HALF_DEPTH > old_z or enemy_z + ENEMY_HALF_DEPTH < new_z:
			continue
		if absf(enemy.position.x - x) >= ENEMY_HALF_WIDTH:
			continue
		if enemy_z > best_z:
			best_z = enemy_z
			best = j
	if best >= 0:
		_damage_enemy(best, damage)
		return true
	return false


# ---------- враги ----------

func _spawn_group() -> void:
	var size := mini(group_size_max, 1 + int(elapsed / group_growth))
	var hp := enemy_hp * pow(2.0, elapsed / enemy_hp_doubling)
	# Чем живучее враг, тем он крупнее.
	var look := clampf(1.0 + 0.12 * log(hp / enemy_hp) / log(2.0), 1.0, 1.8)
	var center := randf_range(WALL_X + 0.6, ROAD_HALF_WIDTH - 0.5)
	for k in size:
		var enemy := MeshInstance3D.new()
		enemy.mesh = enemy_mesh
		enemy.scale = Vector3.ONE * look
		var x := clampf(center + randf_range(-0.45, 0.45), WALL_X + 0.4, ROAD_HALF_WIDTH - 0.35)
		enemy.position = Vector3(x, 0.6 * look, SPAWN_Z - randf_range(0.0, 1.5))
		add_child(enemy)
		enemies.append(enemy)
		enemy_hps.append(hp)


func _damage_enemy(index: int, damage: float) -> void:
	enemy_hps[index] -= damage
	if enemy_hps[index] <= 0.0:
		enemies[index].queue_free()
		enemies.remove_at(index)
		enemy_hps.remove_at(index)
		kills += 1


func _move_enemies(delta: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[i]
		enemy.position.z += enemy_speed * delta
		if enemy.position.z >= SQUAD_Z:
			var loss := maxi(1, ceili(enemy_hps[i] / soldier_hp))
			enemy.queue_free()
			enemies.remove_at(i)
			enemy_hps.remove_at(i)
			_set_count(count - loss)
			if game_over:
				return


# ---------- панели ----------

func _spawn_gate() -> void:
	var top := gate_max * pow(2.0, elapsed / gate_doubling)
	var value := -top * randf_range(0.3, 0.8)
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
	gate.set_meta("shown", 0)
	gate.set_meta("max", top)
	add_child(gate)
	gates.append(gate)
	_set_gate_value(gate, value, true)


## Число, которое видно на панели и которое она даст отряду.
func gate_shown(gate: Node3D) -> int:
	return floori(gate.get_meta("value"))


func _set_gate_value(gate: Node3D, value: float, force := false) -> void:
	gate.set_meta("value", value)
	var shown := floori(value)
	if shown == int(gate.get_meta("shown")) and not force:
		return
	gate.set_meta("shown", shown)
	var label: Label3D = gate.get_meta("label")
	var full := value >= float(gate.get_meta("max")) - 0.001
	label.text = ("+%d" % shown) if shown > 0 else str(shown)
	if full:
		label.text += "\nМАКС"
	var material: StandardMaterial3D = gate.get_meta("material")
	if full:
		material.albedo_color = Color(0.25, 0.95, 0.4, 0.85)
	elif shown > 0:
		material.albedo_color = Color(0.2, 0.8, 0.3, 0.6)
	elif shown < 0:
		material.albedo_color = Color(0.9, 0.2, 0.2, 0.6)
	else:
		material.albedo_color = Color(0.6, 0.6, 0.6, 0.6)


func _pump_gate(gate: Node3D, damage: float) -> void:
	# Усиленная пуля качает сильнее, но по корню. Выше максимума панель не поднимается.
	var top: float = gate.get_meta("max")
	var gain := top * gate_step * sqrt(damage / soldier_damage)
	_set_gate_value(gate, minf(float(gate.get_meta("value")) + gain, top))


func _move_gates(delta: float) -> void:
	for i in range(gates.size() - 1, -1, -1):
		var gate := gates[i]
		gate.position.z += enemy_speed * delta
		if gate.position.z >= SQUAD_Z:
			var shown := gate_shown(gate)
			gates.remove_at(i)
			gate.queue_free()
			# Панель срабатывает, только если отряд стоит в левой полосе.
			if squad.position.x < WALL_X:
				_set_count(count + shown)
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
