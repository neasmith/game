class_name Enemies
extends Node3D
## Слизни: появление, движение, попадания, деление, отрисовка.
##
## Данные лежат в параллельных массивах, отрисовка — тремя MultiMesh
## (тела, белки глаз, зрачки). Так сотня слизней стоит почти как один.
## Для попаданий центральная полоса делится на узкие ячейки: пуля проверяет
## только слизней своей ячейки.

enum Kind { NORMAL, FAST, TANK, BOSS }

const CAPACITY := 260
const CELL := 0.45
const CELLS := 9
const BIN_CAPACITY := 128

## Свойства по видам: обычный, быстрый, толстый, босс.
const HP_MULT := [1.0, 0.5, 6.0, 1.0]
const SPEED_MULT := [1.0, 1.65, 0.6, 0.4]
const RADIUS := [0.5, 0.36, 0.9, 1.65]
const HOP_SPEED := [7.0, 11.0, 4.0, 2.4]
const COLORS := [
	Color(0.5, 0.16, 0.86),
	Color(0.96, 0.2, 0.58),
	Color(0.28, 0.1, 0.55),
	Color(0.86, 0.08, 0.3),
]

var game  # Game
var balance: Balance

var n := 0
var kind := PackedInt32Array()
var px := PackedFloat32Array()
var pz := PackedFloat32Array()
var base_x := PackedFloat32Array()
var hp := PackedFloat32Array()
var max_hp := PackedFloat32Array()
var speed := PackedFloat32Array()
var phase := PackedFloat32Array()
var flash := PackedFloat32Array()
var dead := PackedByteArray()
## Номер босса в массивах или -1.
var boss := -1
## Сколько жизни обычных слизней появилось с начала забега (для бота и статистики).
var spawned_hp := 0.0

var _bin_items := PackedInt32Array()
var _bin_count := PackedInt32Array()
var _time := 0.0

var _body: MultiMesh
var _eyes: MultiMesh
var _pupils: MultiMesh
var _body_buffer := PackedFloat32Array()
var _eye_buffer := PackedFloat32Array()
var _pupil_buffer := PackedFloat32Array()
var _crown: Node3D


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	kind.resize(CAPACITY)
	px.resize(CAPACITY)
	pz.resize(CAPACITY)
	base_x.resize(CAPACITY)
	hp.resize(CAPACITY)
	max_hp.resize(CAPACITY)
	speed.resize(CAPACITY)
	phase.resize(CAPACITY)
	flash.resize(CAPACITY)
	dead.resize(CAPACITY)
	_bin_items.resize(CELLS * BIN_CAPACITY)
	_bin_count.resize(CELLS)
	_body_buffer.resize(CAPACITY * 16)
	_eye_buffer.resize(CAPACITY * 2 * 12)
	_pupil_buffer.resize(CAPACITY * 2 * 12)

	var body_mesh := SphereMesh.new()
	body_mesh.radial_segments = 20
	body_mesh.rings = 10
	var body_material := Style.instance_color_material(0.32)
	body_material.metallic_specular = 0.7
	body_mesh.material = body_material
	_body = _make_multimesh(body_mesh, CAPACITY, true)

	var eye_mesh := SphereMesh.new()
	eye_mesh.radial_segments = 10
	eye_mesh.rings = 5
	eye_mesh.material = Style.material(Color(1, 1, 1), 0.3)
	_eyes = _make_multimesh(eye_mesh, CAPACITY * 2, false)

	var pupil_mesh := SphereMesh.new()
	pupil_mesh.radial_segments = 8
	pupil_mesh.rings = 4
	pupil_mesh.material = Style.material(Color(0.08, 0.05, 0.12), 0.2)
	_pupils = _make_multimesh(pupil_mesh, CAPACITY * 2, false)

	_crown = _make_crown()
	add_child(_crown)


func _make_multimesh(mesh: Mesh, capacity: int, colors: bool) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = colors
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	add_child(node)
	return multimesh


func _make_crown() -> Node3D:
	var crown := Node3D.new()
	var gold := Style.material(Style.GOLD, 0.25)
	gold.metallic = 0.6
	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 0.5
	ring_mesh.bottom_radius = 0.56
	ring_mesh.height = 0.3
	ring_mesh.material = gold
	ring.mesh = ring_mesh
	ring.position.y = 0.15
	crown.add_child(ring)
	for i in 5:
		var spike := MeshInstance3D.new()
		var spike_mesh := CylinderMesh.new()
		spike_mesh.top_radius = 0.0
		spike_mesh.bottom_radius = 0.13
		spike_mesh.height = 0.36
		spike_mesh.radial_segments = 6
		spike_mesh.material = gold
		spike.mesh = spike_mesh
		var angle := TAU * i / 5.0
		spike.position = Vector3(cos(angle) * 0.44, 0.45, sin(angle) * 0.44)
		crown.add_child(spike)
	crown.visible = false
	return crown


func reset() -> void:
	n = 0
	boss = -1
	spawned_hp = 0.0
	_crown.visible = false
	_body.visible_instance_count = 0
	_eyes.visible_instance_count = 0
	_pupils.visible_instance_count = 0


# ---------- появление ----------

## hp_scale — доля обычной жизни (осколки толстяков и боссов слабее).
func spawn(k: int, x: float, z: float, level: int, hp_scale := 1.0, min_hp := 0.0) -> int:
	if n >= CAPACITY:
		return -1
	var i := n
	n += 1
	var r: float = RADIUS[k]
	x = clampf(x, -Geo.WALL_X + r, Geo.WALL_X - r) if r < Geo.WALL_X else 0.0
	kind[i] = k
	px[i] = x
	base_x[i] = x
	pz[i] = z
	var life := balance.enemy_hp_at(level) * hp_scale
	life *= balance.boss_hp if k == Kind.BOSS else HP_MULT[k]
	life = maxf(life, min_hp)
	hp[i] = life
	max_hp[i] = life
	speed[i] = balance.enemy_speed_at(level) * SPEED_MULT[k]
	phase[i] = game.rng.randf() * TAU
	flash[i] = 0.0
	dead[i] = 0
	if k == Kind.BOSS:
		boss = i
	else:
		spawned_hp += life
	return i


func alive_count() -> int:
	var total := 0
	for j in n:
		if dead[j] == 0:
			total += 1
	return total


# ---------- попадания ----------

func build_bins() -> void:
	_bin_count.fill(0)
	for j in n:
		if dead[j]:
			continue
		var r: float = RADIUS[kind[j]] + 0.06
		var c0 := clampi(int((px[j] - r + Geo.WALL_X) / CELL), 0, CELLS - 1)
		var c1 := clampi(int((px[j] + r + Geo.WALL_X) / CELL), 0, CELLS - 1)
		for c in range(c0, c1 + 1):
			var filled := _bin_count[c]
			if filled < BIN_CAPACITY:
				_bin_items[c * BIN_CAPACITY + filled] = j
				_bin_count[c] = filled + 1


## Ищет ближайшего слизня, через которого пуля пролетела за кадр.
func hit_test(x: float, old_z: float, new_z: float, damage: float) -> bool:
	var c := clampi(int((x + Geo.WALL_X) / CELL), 0, CELLS - 1)
	var start := c * BIN_CAPACITY
	var best := -1
	var best_z := -INF
	for k in _bin_count[c]:
		var j := _bin_items[start + k]
		if dead[j]:
			continue
		var r: float = RADIUS[kind[j]]
		if absf(px[j] - x) > r + 0.06:
			continue
		var ez := pz[j]
		var depth := r * 0.8
		if ez - depth > old_z or ez + depth < new_z:
			continue
		if ez > best_z:
			best_z = ez
			best = j
	if best < 0:
		return false
	damage_enemy(best, damage)
	return true


func damage_enemy(j: int, amount: float) -> void:
	if dead[j]:
		return
	hp[j] -= amount
	flash[j] = 0.1
	if hp[j] <= 0.0:
		_kill(j, true)


func _kill(j: int, split: bool) -> void:
	dead[j] = 1
	var k := kind[j]
	var pos := Vector3(px[j], 0.0, pz[j])
	if j == boss:
		boss = -1
	game.on_enemy_killed(k, pos, RADIUS[k], COLORS[k])
	if not split:
		return
	# Толстяк и босс лопаются на мелких слизней.
	if k == Kind.TANK:
		for s in 3:
			spawn(Kind.NORMAL, pos.x + (s - 1) * 0.45, pos.z - game.rng.randf_range(0.2, 0.9), game.level, 0.6)
	elif k == Kind.BOSS:
		for s in 8:
			spawn(Kind.NORMAL, pos.x + game.rng.randf_range(-1.4, 1.4), pos.z - game.rng.randf_range(0.0, 2.5), game.level, 0.7)
		for s in 3:
			spawn(Kind.FAST, pos.x + game.rng.randf_range(-1.2, 1.2), pos.z - game.rng.randf_range(0.5, 2.5), game.level)


## Бомба: каждый слизень получает урон amount, лопнувшие не делятся.
## Босс теряет долю boss_share своей жизни.
func blast(amount: float, boss_share: float) -> void:
	for j in n:
		if dead[j]:
			continue
		flash[j] = 0.1
		if j == boss:
			damage_enemy(j, max_hp[j] * boss_share)
			continue
		hp[j] -= amount
		if hp[j] <= 0.0:
			_kill(j, false)


# ---------- движение ----------

func process(delta: float) -> void:
	_time += delta
	var fast_r: float = RADIUS[Kind.FAST]
	for j in n:
		if dead[j]:
			continue
		pz[j] += speed[j] * delta
		if kind[j] == Kind.FAST:
			px[j] = clampf(base_x[j] + 0.6 * sin(phase[j] + _time * 3.4), -Geo.WALL_X + fast_r, Geo.WALL_X - fast_r)
		if flash[j] > 0.0:
			flash[j] = maxf(0.0, flash[j] - delta)
		if pz[j] >= -0.25:
			# Слизень дошёл до отряда.
			dead[j] = 1
			if j == boss:
				boss = -1
			var k := kind[j]
			game.on_breach(k, hp[j], Vector3(px[j], 0.0, pz[j]), RADIUS[k], COLORS[k])


## Убирает лопнувших из массивов. Вызывается после пуль и движения.
func compact() -> void:
	var j := 0
	while j < n:
		if dead[j] == 0:
			j += 1
			continue
		n -= 1
		if j != n:
			_move(n, j)
			if boss == n:
				boss = j


func _move(from: int, to: int) -> void:
	kind[to] = kind[from]
	px[to] = px[from]
	pz[to] = pz[from]
	base_x[to] = base_x[from]
	hp[to] = hp[from]
	max_hp[to] = max_hp[from]
	speed[to] = speed[from]
	phase[to] = phase[from]
	flash[to] = flash[from]
	dead[to] = dead[from]


# ---------- отрисовка ----------

func render() -> void:
	var eye_count := 0
	_crown.visible = false
	for j in n:
		var k := kind[j]
		var r: float = RADIUS[k]
		# Прыжки: слизень приплющивается на земле и вытягивается в воздухе.
		var s := absf(sin(phase[j] + _time * HOP_SPEED[k]))
		var hop := r * 0.35 * s
		var sy := r * (0.78 + 0.22 * s)
		var sxz := r * (1.1 - 0.1 * s)
		var cy := sy + hop
		var x := px[j]
		var z := pz[j]
		var b := j * 16
		_body_buffer[b] = sxz
		_body_buffer[b + 1] = 0.0
		_body_buffer[b + 2] = 0.0
		_body_buffer[b + 3] = x
		_body_buffer[b + 4] = 0.0
		_body_buffer[b + 5] = sy
		_body_buffer[b + 6] = 0.0
		_body_buffer[b + 7] = cy
		_body_buffer[b + 8] = 0.0
		_body_buffer[b + 9] = 0.0
		_body_buffer[b + 10] = sxz
		_body_buffer[b + 11] = z
		var color: Color = COLORS[k]
		if flash[j] > 0.0:
			# Лёгкий подсвет при попадании: под непрерывным огнём слизень не должен белеть целиком.
			color = color.lerp(Color.WHITE, flash[j] * 3.5)
		_body_buffer[b + 12] = color.r
		_body_buffer[b + 13] = color.g
		_body_buffer[b + 14] = color.b
		_body_buffer[b + 15] = 1.0

		var eye_x := sxz * 0.36
		var eye_y := cy + sy * 0.28
		var eye_z := z + sxz * 0.78
		var eye_size := r * 0.22
		var pupil_size := r * 0.12
		_put(_eye_buffer, eye_count, x - eye_x, eye_y, eye_z, eye_size)
		_put(_pupil_buffer, eye_count, x - eye_x, eye_y - eye_size * 0.1, eye_z + eye_size * 0.75, pupil_size)
		eye_count += 1
		_put(_eye_buffer, eye_count, x + eye_x, eye_y, eye_z, eye_size)
		_put(_pupil_buffer, eye_count, x + eye_x, eye_y - eye_size * 0.1, eye_z + eye_size * 0.75, pupil_size)
		eye_count += 1

		if j == boss:
			_crown.visible = true
			_crown.position = Vector3(x, cy + sy * 0.86, z)
			_crown.scale = Vector3.ONE * r
	_body.buffer = _body_buffer
	_body.visible_instance_count = n
	_eyes.buffer = _eye_buffer
	_eyes.visible_instance_count = eye_count
	_pupils.buffer = _pupil_buffer
	_pupils.visible_instance_count = eye_count


func _put(buffer: PackedFloat32Array, index: int, x: float, y: float, z: float, s: float) -> void:
	var b := index * 12
	buffer[b] = s
	buffer[b + 1] = 0.0
	buffer[b + 2] = 0.0
	buffer[b + 3] = x
	buffer[b + 4] = 0.0
	buffer[b + 5] = s
	buffer[b + 6] = 0.0
	buffer[b + 7] = y
	buffer[b + 8] = 0.0
	buffer[b + 9] = 0.0
	buffer[b + 10] = s
	buffer[b + 11] = z
