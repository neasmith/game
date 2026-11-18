class_name Bullets
extends Node3D
## Искры огня, которыми стреляет толпа: движение, попадания, отрисовка
## одним MultiMesh.
##
## Пуля проверяет весь путь, пройденный за кадр, поэтому не проскакивает
## сквозь цели даже при низкой частоте кадров.

const CAPACITY := 420
const Y := 0.5

var balance: Balance
var n := 0
## Статистика забега: сколько урона выпущено, сколько попало в слизней и в боковые полосы.
var fired_damage := 0.0
var enemy_damage := 0.0
var side_damage := 0.0
var _x := PackedFloat32Array()
var _z := PackedFloat32Array()
var _vx := PackedFloat32Array()
var _damage := PackedFloat32Array()
var _size := PackedFloat32Array()
var _multimesh: MultiMesh
var _buffer := PackedFloat32Array()


func setup(balance_ref: Balance) -> void:
	balance = balance_ref
	_x.resize(CAPACITY)
	_z.resize(CAPACITY)
	_vx.resize(CAPACITY)
	_damage.resize(CAPACITY)
	_size.resize(CAPACITY)
	_buffer.resize(CAPACITY * 12)
	var mesh := SphereMesh.new()
	mesh.radius = 0.05
	mesh.height = 0.1
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = Style.glow_material(Style.BULLET, 2.2)
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = mesh
	_multimesh.instance_count = CAPACITY
	_multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func reset() -> void:
	n = 0
	fired_damage = 0.0
	enemy_damage = 0.0
	side_damage = 0.0
	_multimesh.visible_instance_count = 0


func spawn(x: float, z: float, vx: float, damage: float) -> void:
	if n >= CAPACITY:
		return
	_x[n] = x
	_z[n] = z
	_vx[n] = vx
	_damage[n] = damage
	fired_damage += damage
	# Пуля сильнее обычной — крупнее.
	_size[n] = clampf(1.0 + 0.3 * log(maxf(damage / balance.base_damage, 1.0)) / log(2.0), 1.0, 2.6)
	n += 1


## В режиме «три полосы» пули в боковых полосах бьют панели и ящики (lanes),
## в режиме «одна полоса» — сначала врагов, а за ними двери (doors).
func process(delta: float, enemies: Enemies, lanes: Lanes, doors: Doors) -> void:
	var step := balance.bullet_speed * delta
	var i := 0
	while i < n:
		var old_z := _z[i]
		var new_z := old_z - step
		var old_x := _x[i]
		var new_x := old_x + _vx[i] * delta
		var lane := Geo.lane_of(new_x)
		var gone := new_z < Geo.BULLET_END_Z or absf(new_x) > Geo.ROAD_HALF
		if not gone and Geo.walls and new_z <= Geo.WALL_END_Z:
			# Стенка: пуля летит прямо в неё или перелетает через неё на другую полосу.
			if absf(absf(new_x) - Geo.WALL_X) < Geo.WALL_HALF or lane != Geo.lane_of(old_x):
				gone = true
		if not gone:
			if lane == Geo.LANE_CENTER:
				gone = enemies.hit_test(new_x, old_z, new_z, _damage[i])
				if gone:
					enemy_damage += _damage[i]
				elif not Geo.walls:
					gone = doors.hit_test(new_x, old_z, new_z, _damage[i])
					if gone:
						side_damage += _damage[i]
			else:
				gone = lanes.hit_test(lane, new_x, old_z, new_z, _damage[i])
				if gone:
					side_damage += _damage[i]
		if gone:
			n -= 1
			_x[i] = _x[n]
			_z[i] = _z[n]
			_vx[i] = _vx[n]
			_damage[i] = _damage[n]
			_size[i] = _size[n]
			continue
		_x[i] = new_x
		_z[i] = new_z
		i += 1
	_render()


func _render() -> void:
	for i in n:
		var k := i * 12
		var s := _size[i]
		_buffer[k] = s
		_buffer[k + 1] = 0.0
		_buffer[k + 2] = 0.0
		_buffer[k + 3] = _x[i]
		_buffer[k + 4] = 0.0
		_buffer[k + 5] = s
		_buffer[k + 6] = 0.0
		_buffer[k + 7] = Y
		_buffer[k + 8] = 0.0
		_buffer[k + 9] = 0.0
		_buffer[k + 10] = s * 4.5
		_buffer[k + 11] = _z[i]
	_multimesh.buffer = _buffer
	_multimesh.visible_instance_count = n
