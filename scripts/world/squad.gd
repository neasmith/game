class_name Squad
extends Node3D
## Отряд — живая толпа.
##
## Бойцы стоят кучей по «спирали подсолнуха»: каждый следующий встаёт чуть дальше
## от центра, поэтому толпа растёт ровным кругом без строя и шеренг. Каждый боец
## догоняет своё место на пружине со своей жёсткостью и чуть покачивается, поэтому
## при движении толпа тянется и толкается, а не едет одним куском.
##
## Скорость: весь отряд — один MultiMesh из одной склеенной модели (тело, голова,
## каска, оружие). Бег и покачивание считает видеокарта в шейдере, процессор
## двигает только точки. Рисуется до max_visible бойцов; если отряд больше,
## каждый нарисованный стоит за нескольких.

const GOLDEN_ANGLE := 2.39996323
## Ёмкость буфера: больше этого не рисуется ни в одном режиме.
const CAPACITY := 400
## Поток пуль идёт как от стольких стрелков; урон остальных добавляется в их пули.
const SHOOTERS := 40
## Больше пуль в секунду не бывает: дальше растёт урон каждой.
const MAX_SHOTS := 240.0
const GUN_X := 0.13
## Передний край толпы. Враги «доходят» на z = -0.25.
const FRONT_Z := -0.45
## 12 чисел положения, 4 — цвет, 4 — свои данные (фаза бега).
const STRIDE := 20

const SHADER := """
shader_type spatial;
render_mode cull_back;

uniform float run_amount = 1.0;

void vertex() {
	float t = TIME * 11.0 + INSTANCE_CUSTOM.x;
	VERTEX.y += run_amount * 0.07 * abs(sin(t));
	VERTEX.x += run_amount * 0.03 * sin(t * 0.5) * VERTEX.y;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.6;
}
"""

var game  # Game
var balance: Balance

var count := 0
var fire_rate_level := 0
var damage_level := 0
var spread_level := 0
## Постоянные множители из магазина.
var perm_fire := 1.0
var perm_damage := 1.0
var running := false
## Пределы толпы для текущего режима.
var max_half_width := 1.45
var max_visible := 180

## Нынешние размеры толпы (по местам, а не по бегущим бойцам).
var half_width_now := 0.2
var depth_now := 0.4
## Где стояли бойцы, пропавшие при последнем уменьшении (для эффектов).
var removed_positions: Array[Vector3] = []

var _n := 0
var _tx := PackedFloat32Array()
var _tz := PackedFloat32Array()
var _px := PackedFloat32Array()
var _pz := PackedFloat32Array()
var _vx := PackedFloat32Array()
var _vz := PackedFloat32Array()
var _k := PackedFloat32Array()
var _ph := PackedFloat32Array()
var _scale := PackedFloat32Array()
var _buffer := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _multimesh: MultiMesh
var _material: ShaderMaterial
var _time := 0.0
var _fire_accum := 0.0
var _shot_index := 0
var _label: Label3D
var _label_pulse := 0.0
var _label_tint := Color.WHITE


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	# Свой генератор с постоянным зерном: положения бойцов влияют на пули,
	# и бот должен получать одинаковые забеги.
	_rng.seed = 2024
	_tx.resize(CAPACITY)
	_tz.resize(CAPACITY)
	_px.resize(CAPACITY)
	_pz.resize(CAPACITY)
	_vx.resize(CAPACITY)
	_vz.resize(CAPACITY)
	_k.resize(CAPACITY)
	_ph.resize(CAPACITY)
	_scale.resize(CAPACITY)
	_buffer.resize(CAPACITY * STRIDE)
	for i in CAPACITY:
		_k[i] = _rng.randf_range(26.0, 62.0)
		_ph[i] = _rng.randf() * TAU
		_scale[i] = 1.0
		var b := i * STRIDE
		var shade := _rng.randf_range(0.86, 1.04)
		_buffer[b + 12] = shade
		_buffer[b + 13] = shade
		_buffer[b + 14] = shade
		_buffer[b + 15] = 1.0
		_buffer[b + 16] = _ph[i]

	_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	var mesh := _build_soldier_mesh()
	mesh.surface_set_material(0, _material)

	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
	_multimesh.mesh = mesh
	_multimesh.instance_count = CAPACITY
	_multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multimesh
	# Бойцы считаются в мировых координатах, чтобы отставать от отряда при движении.
	node.top_level = true
	add_child(node)

	_label = Style.label3d(150)
	_label.position = Vector3(0.0, 1.5, 0.0)
	add_child(_label)


## Склеивает бойца из простых фигур в одну модель с цветами вершин:
## одна модель — один вызов отрисовки на весь отряд.
func _build_soldier_mesh() -> ArrayMesh:
	var body := CapsuleMesh.new()
	body.radius = 0.16
	body.height = 0.56
	body.radial_segments = 8
	body.rings = 2
	var head := SphereMesh.new()
	head.radius = 0.135
	head.height = 0.27
	head.radial_segments = 8
	head.rings = 4
	var helmet := SphereMesh.new()
	helmet.radius = 0.155
	helmet.height = 0.31
	helmet.radial_segments = 8
	helmet.rings = 4
	var gun := BoxMesh.new()
	gun.size = Vector3(0.065, 0.07, 0.4)
	var parts := [
		[body, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.36, 0.0)), Style.SQUAD],
		[head, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.76, 0.0)), Style.SKIN],
		[helmet, Transform3D(Basis.from_scale(Vector3(1.0, 0.62, 1.0)), Vector3(0.0, 0.83, 0.01)), Style.SQUAD_DARK],
		[gun, Transform3D(Basis.IDENTITY, Vector3(GUN_X, 0.5, -0.18)), Style.GUN],
	]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for part in parts:
		var arrays: Array = (part[0] as PrimitiveMesh).get_mesh_arrays()
		var xf: Transform3D = part[1]
		var color: Color = part[2]
		var normal_basis := xf.basis.inverse().transposed()
		var part_verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var part_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var part_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var base := verts.size()
		for k in part_verts.size():
			verts.append(xf * part_verts[k])
			normals.append((normal_basis * part_normals[k]).normalized())
			colors.append(color)
		for k in part_indices.size():
			indices.append(base + part_indices[k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Режим задаёт, насколько широкой может быть толпа и сколько бойцов рисуется.
func configure(half_width_limit: float, visible_limit: int) -> void:
	max_half_width = half_width_limit
	max_visible = mini(visible_limit, CAPACITY)


func reset(start_count: int) -> void:
	fire_rate_level = 0
	damage_level = 0
	spread_level = 0
	_fire_accum = 0.0
	_shot_index = 0
	position.x = 0.0
	count = 0
	_n = 0
	set_count(start_count, true)
	_label_pulse = 0.0


# ---------- численность ----------

## instant — поставить всех сразу на места, без выбегания.
func set_count(value: int, instant := false) -> void:
	# Число над отрядом вспыхивает: зелёным при пополнении, красным при потерях.
	if value > count:
		_label_tint = Style.GOOD
	elif value < count:
		_label_tint = Style.BAD
	count = maxi(value, 0)
	var n := mini(count, max_visible)
	removed_positions.clear()
	for i in range(n, _n):
		if removed_positions.size() >= 14:
			break
		removed_positions.append(Vector3(_px[i], 0.45, _pz[i]))
	var old_n := _n
	_n = n
	_layout()
	for i in range(old_n, _n):
		_vx[i] = 0.0
		_vz[i] = 0.0
		if instant:
			_px[i] = position.x + _tx[i]
			_pz[i] = _tz[i]
			_scale[i] = 1.0
		else:
			# Новенькие появляются у своего места и «вырастают».
			_px[i] = position.x + _tx[i] + _rng.randf_range(-0.25, 0.25)
			_pz[i] = _tz[i] + _rng.randf_range(0.2, 0.7)
			_scale[i] = 0.15
	_multimesh.visible_instance_count = _n
	_label.text = str(count)
	_label_pulse = 1.0
	clamp_position()
	if instant:
		_write_buffer()


func add(amount: int) -> void:
	set_count(count + amount)


func set_label_visible(on: bool) -> void:
	_label.visible = on


func visible_count() -> int:
	return _n


## Места бойцов: спираль подсолнуха. Если круг шире предела, толпа сжимается
## с боков и вытягивается назад, сохраняя плотность. Большая толпа стоит теснее.
func _layout() -> void:
	var n := maxi(_n, 1)
	var density := clampf(float(n) / maxf(max_visible, 1.0), 0.0, 1.0)
	var s := lerpf(balance.crowd_spacing, balance.crowd_spacing_dense, sqrt(density))
	var r_max := s * sqrt(n)
	var ax := 1.0
	if r_max > max_half_width:
		ax = max_half_width / r_max
	var az := 1.0 / ax
	half_width_now = r_max * ax + 0.17
	depth_now = 2.0 * r_max * az + 0.35
	var shift := FRONT_Z + r_max * az
	for i in _n:
		var r := s * sqrt(i + 0.5)
		var angle := i * GOLDEN_ANGLE
		_tx[i] = r * cos(angle) * ax
		_tz[i] = shift + r * sin(angle) * az
	_label.position = Vector3(0.0, 1.55, shift)


func clamp_position() -> void:
	var limit := Geo.ROAD_HALF - half_width_now
	position.x = clampf(position.x, -limit, limit)


func move_by(dx: float) -> void:
	position.x += dx
	clamp_position()


## Доли отряда, которые пройдут через каждый промежуток [left, right] по x.
## Считается по местам бойцов, а не по бегущим фигуркам, чтобы было честно.
func crowd_fractions(edges: PackedFloat32Array) -> PackedFloat32Array:
	var parts := edges.size() / 2
	var result := PackedFloat32Array()
	result.resize(parts)
	if _n == 0:
		return result
	for i in _n:
		var x := position.x + _tx[i]
		var best := 0
		for p in parts:
			if x >= edges[p * 2] and x < edges[p * 2 + 1]:
				best = p
				break
			if x >= edges[p * 2 + 1]:
				best = p
		result[best] += 1.0
	for p in parts:
		result[p] /= float(_n)
	return result


# ---------- улучшения ----------

## Сколько уровней улучшений уже взято (скорострельность, урон, разброс).
func upgrade_levels() -> int:
	return fire_rate_level + damage_level + spread_level


func fire_rate_mult() -> float:
	return (1.0 + balance.fire_rate_step * fire_rate_level) * perm_fire


func damage_mult() -> float:
	return pow(balance.damage_step, damage_level) * perm_damage


## Урон в секунду всего отряда, если все пули попадают.
func dps() -> float:
	return count * balance.base_damage * damage_mult() * fire_rate_mult() / balance.fire_interval


# ---------- стрельба и анимация ----------

## Пули вылетают из толпы: каждая — от случайного по порядку бойца, поэтому
## ширина потока совпадает с шириной толпы.
func fire(delta: float, bullets: Bullets) -> void:
	if _n == 0 or count == 0:
		return
	var shooters := mini(count, SHOOTERS)
	var rate := shooters * fire_rate_mult() / balance.fire_interval
	var damage := balance.base_damage * damage_mult() * float(count) / shooters
	if rate > MAX_SHOTS:
		damage *= rate / MAX_SHOTS
		rate = MAX_SHOTS
	_fire_accum = minf(_fire_accum + delta * rate, 32.0)
	var spread := balance.base_spread + spread_level * balance.spread_per_level
	while _fire_accum >= 1.0:
		_fire_accum -= 1.0
		_shot_index += 1
		# Золотое сечение равномерно перебирает бойцов без повторов подряд.
		var i := int(fposmod(_shot_index * 0.6180339887, 1.0) * _n)
		var vx := 0.0
		if spread > 0.0:
			vx = game.rng.randf_range(-spread, spread)
		bullets.spawn(_px[i] + GUN_X, _pz[i] - 0.4, vx, damage)


func animate(delta: float) -> void:
	_time += delta
	var dt := minf(delta, 0.05)
	var sx := position.x
	var wobble := 0.035 if running else 0.02
	for i in _n:
		var ph := _ph[i]
		var tx := sx + _tx[i] + wobble * sin(_time * 1.7 + ph)
		var tz := _tz[i] + wobble * cos(_time * 1.3 + ph * 1.7)
		var k := _k[i]
		var damping := 1.5 * sqrt(k)
		var vx := _vx[i] + ((tx - _px[i]) * k - _vx[i] * damping) * dt
		var vz := _vz[i] + ((tz - _pz[i]) * k - _vz[i] * damping) * dt
		_vx[i] = vx
		_vz[i] = vz
		_px[i] += vx * dt
		_pz[i] += vz * dt
		if _scale[i] < 1.0:
			_scale[i] = minf(1.0, _scale[i] + dt * 4.0)
	_write_buffer()
	_material.set_shader_parameter("run_amount", 1.0 if running else 0.12)
	_label_pulse = maxf(0.0, _label_pulse - delta * 4.0)
	_label.scale = Vector3.ONE * (1.0 + 0.25 * _label_pulse)
	_label.modulate = Color.WHITE.lerp(_label_tint, _label_pulse)


## Переносит положения в буфер MultiMesh. Боец слегка поворачивается
## в сторону, куда его тянет.
func _write_buffer() -> void:
	for i in _n:
		var sc := _scale[i]
		var yaw := clampf(-_vx[i] * 0.12, -0.45, 0.45)
		var c := cos(yaw) * sc
		var s := sin(yaw) * sc
		var b := i * STRIDE
		_buffer[b] = c
		_buffer[b + 1] = 0.0
		_buffer[b + 2] = s
		_buffer[b + 3] = _px[i]
		_buffer[b + 4] = 0.0
		_buffer[b + 5] = sc
		_buffer[b + 6] = 0.0
		_buffer[b + 7] = 0.0
		_buffer[b + 8] = -s
		_buffer[b + 9] = 0.0
		_buffer[b + 10] = c
		_buffer[b + 11] = _pz[i]
	_multimesh.buffer = _buffer
