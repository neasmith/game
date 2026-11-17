class_name Squad
extends Node3D
## Отряд: строй бойцов, стрельба, улучшения, анимация бега.
##
## Рисуется не больше MAX_VISIBLE бойцов. Если отряд больше, каждая пуля
## несёт урон за нескольких, поэтому огневая мощь растёт вместе с числом.

const MAX_VISIBLE := 40
const COLUMNS := 5
const SPACING := 0.36
const GUN_X := 0.13
const GUN_Y := 0.5

var game  # Game
var balance: Balance

var count := 0
var fire_rate_level := 0
var damage_level := 0
var spread_level := 0
var running := false

var _offsets: Array[Vector3] = []
var _phase := PackedFloat32Array()
var _recoil := PackedFloat32Array()
var _fire_accum := 0.0
var _next_shooter := 0
var _time := 0.0
var _visible := 0

var _body: MultiMesh
var _head: MultiMesh
var _helmet: MultiMesh
var _gun: MultiMesh
var _label: Label3D
var _label_pulse := 0.0
var _label_tint := Color.WHITE


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	_phase.resize(MAX_VISIBLE)
	_recoil.resize(MAX_VISIBLE)
	for i in MAX_VISIBLE:
		_phase[i] = randf() * TAU

	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.16
	body_mesh.height = 0.56
	body_mesh.radial_segments = 10
	body_mesh.rings = 3
	body_mesh.material = Style.material(Style.SQUAD, 0.55)
	_body = _make_part(body_mesh)

	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.135
	head_mesh.height = 0.27
	head_mesh.radial_segments = 10
	head_mesh.rings = 6
	head_mesh.material = Style.material(Style.SKIN, 0.7)
	_head = _make_part(head_mesh)

	var helmet_mesh := SphereMesh.new()
	helmet_mesh.radius = 0.155
	helmet_mesh.height = 0.31
	helmet_mesh.radial_segments = 10
	helmet_mesh.rings = 6
	helmet_mesh.material = Style.material(Style.SQUAD_DARK, 0.45)
	_helmet = _make_part(helmet_mesh)

	var gun_mesh := BoxMesh.new()
	gun_mesh.size = Vector3(0.065, 0.07, 0.4)
	gun_mesh.material = Style.material(Style.GUN, 0.4)
	_gun = _make_part(gun_mesh)

	_label = Style.label3d(150)
	_label.position = Vector3(0.0, 1.5, 0.0)
	add_child(_label)


func _make_part(mesh: Mesh) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = MAX_VISIBLE
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	add_child(node)
	return multimesh


func reset(start_count: int) -> void:
	fire_rate_level = 0
	damage_level = 0
	spread_level = 0
	_fire_accum = 0.0
	_next_shooter = 0
	position.x = 0.0
	set_count(start_count)


# ---------- численность ----------

func set_count(value: int) -> void:
	# Число над отрядом вспыхивает: зелёным при пополнении, красным при потерях.
	if value > count:
		_label_tint = Style.GOOD
	elif value < count:
		_label_tint = Style.BAD
	count = maxi(value, 0)
	_visible = mini(count, MAX_VISIBLE)
	_rebuild_formation()
	_label.text = str(count)
	_label_pulse = 1.0
	clamp_position()


func add(amount: int) -> void:
	set_count(count + amount)


func set_label_visible(on: bool) -> void:
	_label.visible = on


func columns() -> int:
	return clampi(count, 1, COLUMNS)


func half_width() -> float:
	return (columns() - 1) * SPACING * 0.5 + 0.15


func clamp_position() -> void:
	var limit := Geo.ROAD_HALF - half_width()
	position.x = clampf(position.x, -limit, limit)


func move_by(dx: float) -> void:
	position.x += dx
	clamp_position()


func _rebuild_formation() -> void:
	_offsets.resize(_visible)
	var cols := columns()
	for i in _visible:
		var row := i / cols
		var col := i % cols
		var in_row := mini(cols, _visible - row * cols)
		var x := (col - (in_row - 1) * 0.5) * SPACING
		_offsets[i] = Vector3(x, 0.0, row * SPACING)
	for part in [_body, _head, _helmet, _gun]:
		part.visible_instance_count = _visible


## Где в мире находятся бойцы (для эффектов).
func soldier_world_position(index: int) -> Vector3:
	if _visible == 0:
		return position
	return position + _offsets[index % _visible]


func visible_count() -> int:
	return _visible


# ---------- улучшения ----------

## Сколько уровней улучшений уже взято (скорострельность, урон, разброс).
func upgrade_levels() -> int:
	return fire_rate_level + damage_level + spread_level


func fire_rate_mult() -> float:
	return 1.0 + balance.fire_rate_step * fire_rate_level


func damage_mult() -> float:
	return pow(balance.damage_step, damage_level)


func bullet_damage() -> float:
	if _visible == 0:
		return 0.0
	return balance.base_damage * damage_mult() * float(count) / _visible


## Урон в секунду всего отряда, если все пули попадают.
func dps() -> float:
	return count * balance.base_damage * damage_mult() * fire_rate_mult() / balance.fire_interval


# ---------- стрельба и анимация ----------

func fire(delta: float, bullets: Bullets) -> void:
	if _visible == 0:
		return
	var interval := balance.fire_interval / fire_rate_mult()
	_fire_accum = minf(_fire_accum + delta * _visible / interval, float(_visible))
	if _fire_accum < 1.0:
		return
	var damage := bullet_damage()
	var spread := spread_level * balance.spread_per_level
	# Бойцы стреляют по очереди, поэтому пули идут ровным потоком.
	while _fire_accum >= 1.0:
		_fire_accum -= 1.0
		_next_shooter %= _visible
		var offset := _offsets[_next_shooter]
		_recoil[_next_shooter] = 1.0
		_next_shooter += 1
		var vx := 0.0
		if spread > 0.0:
			vx = game.rng.randf_range(-spread, spread)
		bullets.spawn(position.x + offset.x + GUN_X, offset.z - 0.36, vx, damage)


func animate(delta: float) -> void:
	_time += delta
	var bob_speed := 11.0 if running else 2.5
	var bob_height := 0.06 if running else 0.015
	for i in _visible:
		var o := _offsets[i]
		var bob := bob_height * absf(sin(_time * bob_speed + _phase[i]))
		_recoil[i] = maxf(0.0, _recoil[i] - delta * 9.0)
		var recoil := _recoil[i] * 0.06
		_body.set_instance_transform(i, Transform3D(Basis.IDENTITY, o + Vector3(0.0, 0.36 + bob, 0.0)))
		_head.set_instance_transform(i, Transform3D(Basis.IDENTITY, o + Vector3(0.0, 0.76 + bob, 0.0)))
		_helmet.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, 0.62, 1.0)), o + Vector3(0.0, 0.83 + bob, 0.01)))
		_gun.set_instance_transform(i, Transform3D(Basis.IDENTITY, o + Vector3(GUN_X, GUN_Y + bob, -0.18 + recoil)))
	_label_pulse = maxf(0.0, _label_pulse - delta * 4.0)
	_label.scale = Vector3.ONE * (1.0 + 0.25 * _label_pulse)
	_label.modulate = Color.WHITE.lerp(_label_tint, _label_pulse)
	_label.position.z = (ceili(float(_visible) / columns()) - 1) * SPACING * 0.5
