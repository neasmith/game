extends Node3D
## Этап 1: прототип. Отряд (пока одна капсула) двигается пальцем и стреляет сам.
## Враги идут по правой полосе. Если враг дошёл до линии отряда, забег окончен.
## Числа ниже можно менять в инспекторе: выдели узел Main и смотри справа.

@export_group("Отряд")
## Насколько сильно отряд сдвигается за движение пальца.
@export var move_sensitivity := 0.007
## Пауза между выстрелами, в секундах.
@export var fire_interval := 0.18
@export var bullet_speed := 45.0
@export var bullet_damage := 1

@export_group("Враги")
@export var enemy_hp := 3
@export var enemy_speed := 5.0
## Пауза между появлениями врагов в начале забега.
@export var spawn_interval := 1.2
## Меньше этой паузы интервал не станет.
@export var spawn_interval_min := 0.25
## Как быстро растёт сложность. 0.03 значит: вдвое сложнее через 33 секунды.
@export var difficulty_ramp := 0.03

const ROAD_HALF_WIDTH := 2.1
const SPAWN_Z := -55.0
const SQUAD_Z := 0.0
const HIT_RADIUS := 0.7
const RESTART_DELAY := 0.6

@onready var squad: MeshInstance3D = $Squad
@onready var score_label: Label = $UI/Score
@onready var game_over_label: Label = $UI/GameOver

var bullets: Array[MeshInstance3D] = []
var enemies: Array[MeshInstance3D] = []
var bullet_mesh: SphereMesh
var enemy_mesh: CapsuleMesh

var elapsed := 0.0
var kills := 0
var fire_timer := 0.0
var spawn_timer := 1.0
var game_over := false
var game_over_time := 0.0


func _ready() -> void:
	var bullet_material := StandardMaterial3D.new()
	bullet_material.albedo_color = Color(1.0, 0.85, 0.2)
	bullet_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bullet_mesh = SphereMesh.new()
	bullet_mesh.radius = 0.14
	bullet_mesh.height = 0.28
	bullet_mesh.material = bullet_material

	var enemy_material := StandardMaterial3D.new()
	enemy_material.albedo_color = Color(0.9, 0.25, 0.2)
	enemy_mesh = CapsuleMesh.new()
	enemy_mesh.radius = 0.4
	enemy_mesh.height = 1.6
	enemy_mesh.material = enemy_material

	game_over_label.hide()
	_update_score()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and not game_over:
		var x: float = squad.position.x + event.relative.x * move_sensitivity
		squad.position.x = clampf(x, -ROAD_HALF_WIDTH, ROAD_HALF_WIDTH)
	elif event is InputEventScreenTouch and event.pressed and game_over:
		if game_over_time >= RESTART_DELAY:
			get_tree().reload_current_scene()


func _process(delta: float) -> void:
	if game_over:
		game_over_time += delta
		return

	elapsed += delta
	var difficulty := 1.0 + elapsed * difficulty_ramp

	fire_timer -= delta
	if fire_timer <= 0.0:
		fire_timer = fire_interval
		_spawn_bullet()

	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = maxf(spawn_interval_min, spawn_interval / difficulty)
		_spawn_enemy()

	_move_bullets(delta)
	_move_enemies(delta, sqrt(difficulty))
	_update_score()


func _spawn_bullet() -> void:
	var bullet := MeshInstance3D.new()
	bullet.mesh = bullet_mesh
	bullet.position = squad.position + Vector3(0.0, 0.2, -0.6)
	add_child(bullet)
	bullets.append(bullet)


func _spawn_enemy() -> void:
	var enemy := MeshInstance3D.new()
	enemy.mesh = enemy_mesh
	# Враги идут только по правой полосе.
	enemy.position = Vector3(randf_range(0.5, 2.0), 0.8, SPAWN_Z)
	enemy.set_meta("hp", enemy_hp)
	add_child(enemy)
	enemies.append(enemy)


func _move_bullets(delta: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var bullet := bullets[i]
		bullet.position.z -= bullet_speed * delta
		var hit := _find_enemy_hit(bullet.position)
		if hit != null:
			_damage_enemy(hit)
		if hit != null or bullet.position.z < SPAWN_Z - 5.0:
			bullet.queue_free()
			bullets.remove_at(i)


func _find_enemy_hit(point: Vector3) -> MeshInstance3D:
	for enemy in enemies:
		var dx := enemy.position.x - point.x
		var dz := enemy.position.z - point.z
		if dx * dx + dz * dz < HIT_RADIUS * HIT_RADIUS:
			return enemy
	return null


func _damage_enemy(enemy: MeshInstance3D) -> void:
	var hp: int = enemy.get_meta("hp") - bullet_damage
	enemy.set_meta("hp", hp)
	if hp <= 0:
		enemies.erase(enemy)
		enemy.queue_free()
		kills += 1


func _move_enemies(delta: float, speed_factor: float) -> void:
	for enemy in enemies:
		enemy.position.z += enemy_speed * speed_factor * delta
		if enemy.position.z >= SQUAD_Z:
			_end_run()
			return


func _end_run() -> void:
	game_over = true
	game_over_time = 0.0
	game_over_label.text = "Враг прорвался\nУбито: %d · Время: %d с\n\nКоснись экрана" % [kills, int(elapsed)]
	game_over_label.show()


func _update_score() -> void:
	score_label.text = "Убито: %d   Время: %d с" % [kills, int(elapsed)]
