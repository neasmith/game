class_name Squad
extends Node3D
## Толпа горожан с повозкой-фонарём.
##
## Повозку толкают сзади: первый ряд (PUSHERS) налегает на её заднюю часть,
## остальные идут следом и по бокам — фонарь светит вперёд, и стоять перед ним
## незачем. Места — половина
## «спирали подсолнуха» (задняя), растянутая вширь почти на всю дорогу и
## раздвинутая так, чтобы осталось место под повозку.
## Когда повозка сдвигается, толпа перетекает за ней с запаздыванием, а у
## стенки люди прижимаются к краю дороги.
##
## Каждый человек догоняет своё место на пружине со своей жёсткостью, поэтому
## при движении толпа тянется и толкается, а не едет одним куском.
##
## Фонарь на повозке — оружие. Чем больше людей, тем жарче, длиннее и шире луч
## (растёт медленнее числа людей). Улучшения прибавляют жар, длину и ширину.
##
## Люди — три MultiMesh лёгких моделей (~400 треугольников), без скелета:
## покачивание считает видеокарта, процессор двигает только точки.

const GOLDEN_ANGLE := 2.39996323
## Ёмкость буфера каждой модели.
const CAPACITY := 400
## Передний край толпы. Крысы «доходят» на z = BREACH_Z.
const FRONT_Z := -0.45
const BREACH_Z := -0.25
## 12 чисел положения, 4 — цвет, 4 — свои данные (фаза, наклон).
const STRIDE := 20
## Четыре горожанина (Models.CROWD) в толпе поровну.
const MODELS := 4
## Насколько толпа шире, чем глубже (не больше), и отступ людей от края дороги.
const CROWD_SPREAD := 2.2
const EDGE_MARGIN := 0.18
const PERSON_SCALE := 1.0

## Повозка: модель длиной 1 растягивается в CART_SCALE раз и разворачивается
## оглоблями вперёд (к крысам). Место под повозку — эллипс: полуоси по x,
## вперёд (с теми, кто тянет) и назад.
const CART_SCALE := 2.35
const CART_A := 0.66
const CART_FRONT := 1.25
const CART_BACK := 1.2
## Линза фонаря и концы оглобель относительно середины повозки.
const LENS := Vector3(0.0, 0.374 * CART_SCALE, -0.47 * CART_SCALE)
## Толкающие: места вдоль задней части повозки (от её середины).
const PUSHERS := [
	Vector3(-0.42, 0.0, 1.36), Vector3(-0.14, 0.0, 1.4),
	Vector3(0.14, 0.0, 1.4), Vector3(0.42, 0.0, 1.36),
]
## Сколько места оставить за повозкой под толкающих.
const PUSH_ROOM := 0.55
## Походка: шагов в секунду (у каждого чуть своя) и размахи.
const GAIT_RATE := 5.2
const GAIT_BOB := 0.025
const GAIT_SWAY := 0.03
const GAIT_TWIST := 0.12
## Место героя на повозке (в координатах модели повозки, до разворота).
const HERO_SEAT := Vector3(0.0, 0.3, 0.0)
## Герой ростом 1,8 в модели; на повозке — чуть крупнее горожан.
const HERO_SCALE := 0.68

var game  # Game
var balance: Balance

var count := 0
var heat_level := 0
var width_level := 0
var reach_level := 0
## Постоянные множители из лавки.
var perm_heat := 1.0
var perm_reach := 1.0
## Дары короля в этом забеге: множитель жара, прибавка к длине и ширине луча.
var bonus_heat := 1.0
var bonus_reach := 0.0
var bonus_width := 0.0
## Прибавка к степени, с которой жар растёт от толпы (дар «Crowd of fire»).
var bonus_exponent := 0.0
## Луч не длиннее REACH_CAP: крысы всегда подходят на виду. Не шире WIDTH_CAP
## (половина ширины в дальнем конце): ни одна линза не закрывает всю дорогу,
## уворачивать луч нужно всегда. Каждая ночь чуть сужает луч (narrow).
const REACH_CAP := 18.0
const WIDTH_CAP := 2.4
var narrow := 1.0
## Линза и герой: множители жара, длины и ширины луча.
var lens_heat := 1.0
var lens_reach := 1.0
var lens_width := 1.0
var running := false
## Пределы толпы для текущего режима.
var max_half_width := 1.6
var max_visible := 180

## Нынешние размеры толпы (по местам, а не по бегущим людям).
var half_width_now := 1.0
var depth_now := 3.0
## Где стояли люди, пропавшие при последнем уменьшении (для эффектов).
var removed_positions: Array[Vector3] = []
## Где сейчас повозка (x отстаёт от толпы на пружине).
var cart_x := 0.0
var cart_z := 1.2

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
var _yaw := PackedFloat32Array()
var _model := PackedByteArray()
var _tint := PackedColorArray()
## Буферы обеих моделей подряд в одном массиве (так их можно менять на месте).
var _buffer := PackedFloat32Array()
var _multimeshes: Array[MultiMesh] = []
var _materials: Array[ShaderMaterial] = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _label: Label3D
var _cart: MeshInstance3D
var _cart_vx := 0.0
var _cart_target_z := 1.2
var _light: OmniLight3D
## Огоньки факелов над людьми, герой на повозке, искры к фонарю.
var _torches: MultiMesh
var _torch_buf := PackedFloat32Array()
var _hero: Node3D
var _spark_timer := 0.0
var _roll := 0.0
var _label_pulse := 0.0
var _label_tint := Color.WHITE


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	# Свой генератор с постоянным зерном: бот должен получать одинаковые забеги.
	_rng.seed = 2024
	# Упакованные массивы копируются при записи, поэтому каждый — отдельно.
	_tx.resize(CAPACITY)
	_tz.resize(CAPACITY)
	_px.resize(CAPACITY)
	_pz.resize(CAPACITY)
	_vx.resize(CAPACITY)
	_vz.resize(CAPACITY)
	_k.resize(CAPACITY)
	_ph.resize(CAPACITY)
	_scale.resize(CAPACITY)
	_yaw.resize(CAPACITY)
	_model.resize(CAPACITY)
	_tint.resize(CAPACITY)
	for i in CAPACITY:
		# Мягкие пружины: толпа заметно отстаёт от повозки и перетекает за ней.
		_k[i] = _rng.randf_range(9.0, 22.0)
		_ph[i] = _rng.randf() * TAU
		_scale[i] = 1.0
		_yaw[i] = _rng.randf_range(-0.28, 0.28)
		_model[i] = _rng.randi_range(0, MODELS - 1)
		# Одежда чуть разная: светлее, темнее, теплее, холоднее, серее.
		# Толпа — спокойный фон: чуть темнее, чтобы повозка и герой выделялись.
		var v := _rng.randf_range(0.62, 0.86)
		var warm := _rng.randf_range(-0.12, 0.08)
		var grey := _rng.randf_range(0.0, 0.35)
		var c := Color(v * (1.0 + warm), v, v * (1.0 - warm))
		_tint[i] = c.lerp(Color(v, v, v), grey).lerp(Color(v * 0.9, v * 0.95, v * 1.05), _rng.randf_range(0.0, 0.3))
	# Толкающие смотрят прямо на повозку.
	for i in PUSHERS.size():
		_yaw[i] = 0.0

	for m in MODELS:
		var mesh := Models.mesh_with(Models.CROWD[m], Models.PEOPLE_SHADER)
		_materials.append(mesh.surface_get_material(0) as ShaderMaterial)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = CAPACITY
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Люди считаются в мировых координатах, чтобы отставать от толпы при движении.
		node.top_level = true
		add_child(node)
		_multimeshes.append(mm)
	_buffer.resize(MODELS * CAPACITY * STRIDE)

	_cart = MeshInstance3D.new()
	_cart.mesh = Models.mesh_with(Models.CART, Models.CART_SHADER)
	_cart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cart.top_level = true
	add_child(_cart)

	# Герой-фонарщик на повозке (пока модель горожанина; своя — потом).
	_hero = (load(Models.HERO) as PackedScene).instantiate()
	_hero.top_level = true
	add_child(_hero)
	Toon.scene(_hero)
	for node in _hero.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in _hero.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		for anim_name in player.get_animation_list():
			player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
			player.play(anim_name)
			break

	# Факелы: у каждого огонёк над рукой.
	var flame := QuadMesh.new()
	flame.size = Vector2(1.0, 1.0)
	flame.center_offset = Vector3(0.0, 0.5, 0.0)
	flame.material = Models.shader_material(Models.FLAME_SHADER, null)
	_torches = MultiMesh.new()
	_torches.transform_format = MultiMesh.TRANSFORM_3D
	_torches.use_custom_data = true
	_torches.mesh = flame
	_torches.instance_count = CAPACITY
	_torches.visible_instance_count = 0
	var torch_node := MultiMeshInstance3D.new()
	torch_node.multimesh = _torches
	torch_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torch_node.top_level = true
	add_child(torch_node)
	_torch_buf.resize(CAPACITY * 16)

	# Тёплый свет фонаря на толпу вокруг.
	_light = OmniLight3D.new()
	_light.light_color = Style.LIGHT_WARM
	_light.omni_attenuation = 1.2
	_light.shadow_enabled = false
	_light.top_level = true
	add_child(_light)

	_label = Style.label3d(150)
	_label.top_level = true
	add_child(_label)


## Режим задаёт, насколько широкой может быть толпа и сколько людей рисуется.
func configure(half_width_limit: float, visible_limit: int) -> void:
	max_half_width = half_width_limit
	max_visible = mini(visible_limit, CAPACITY)


func reset(start_count: int) -> void:
	heat_level = 0
	width_level = 0
	reach_level = 0
	bonus_heat = 1.0
	bonus_reach = 0.0
	bonus_width = 0.0
	bonus_exponent = 0.0
	position.x = 0.0
	cart_x = 0.0
	_cart_vx = 0.0
	count = 0
	_n = 0
	set_count(start_count, true)
	cart_z = _cart_target_z
	_label_pulse = 0.0


# ---------- численность ----------

## instant — поставить всех сразу на места, без выбегания.
func set_count(value: int, instant := false) -> void:
	# Число над толпой вспыхивает: золотым при пополнении, красным при потерях.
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
			_px[i] = _target_x(i, position.x)
			_pz[i] = _tz[i]
			_scale[i] = 1.0
		else:
			# Новенькие подбегают сзади и «вырастают».
			_px[i] = _target_x(i, position.x) + _rng.randf_range(-0.3, 0.3)
			_pz[i] = _tz[i] + _rng.randf_range(0.3, 0.9)
			_scale[i] = 0.15
	_label.text = str(count)
	_label_pulse = 1.0
	clamp_position()
	if instant:
		_write_buffers()


func add(amount: int) -> void:
	set_count(count + amount)


## Сколько людей стоит в полосе |x - lane| < half в передней части толпы
## (каждый нарисованный человек считается за count / нарисованных).
func count_in_lane(lane: float, half: float, depth := 2.6) -> int:
	if _n <= 0:
		return 0
	var inside := 0
	for i in _n:
		if absf(_px[i] - lane) < half and _pz[i] < FRONT_Z + depth:
			inside += 1
	return roundi(float(inside) * count / _n)


func set_label_visible(on: bool) -> void:
	_label.visible = on


func visible_count() -> int:
	return _n


## Места людей (см. описание вверху). Считаются от середины повозки, потом
## всё сдвигается так, чтобы передний край повозки был на FRONT_Z.
func _layout() -> void:
	var haulers := mini(_n, PUSHERS.size())
	var m := _n - haulers
	var density := clampf(float(_n) / maxf(max_visible, 1.0), 0.0, 1.0)
	var s := lerpf(balance.crowd_spacing, balance.crowd_spacing_dense, sqrt(density))
	# Половина диска: на ту же площадь радиус в √2 больше.
	var r_max := s * sqrt(2.0 * float(m))
	var room := maxf(max_half_width - 0.2, CART_A + 0.2)
	var ax := clampf(room / maxf(r_max, 0.01), 1.0, CROWD_SPREAD)
	var az := 1.0 / ax
	var min_z := -CART_FRONT
	var max_z := CART_BACK
	var max_x := CART_A
	for i in haulers:
		var h: Vector3 = PUSHERS[i]
		_tx[i] = h.x
		_tz[i] = h.z
	for j in m:
		var i := j + haulers
		var r := s * sqrt(2.0 * (j + 0.5))
		var angle := j * GOLDEN_ANGLE
		var x := r * cos(angle) * ax
		var z := absf(r * sin(angle)) * az
		var d := sqrt(x * x + z * z)
		var dx := 1.0
		var dz := 0.0
		if d > 0.0001:
			dx = x / d
			dz = z / d
		var back := CART_BACK + PUSH_ROOM
		var edge := 1.0 / sqrt(dx * dx / (CART_A * CART_A) + dz * dz / (back * back))
		var d2 := sqrt(d * d + edge * edge)
		_tx[i] = dx * d2
		_tz[i] = dz * d2
		max_z = maxf(max_z, _tz[i])
		max_x = maxf(max_x, absf(_tx[i]))
	_cart_target_z = FRONT_Z - min_z
	for i in _n:
		_tz[i] += _cart_target_z
	half_width_now = max_x + 0.2
	depth_now = max_z - min_z + 0.4


## Где человек должен стоять по x: за повозкой, но не дальше края дороги.
func _target_x(i: int, cart: float) -> float:
	var edge := Geo.ROAD_HALF - EDGE_MARGIN
	return clampf(cart + _tx[i], -edge, edge)


## Двигается повозка; толпа шире неё и у стенки прижимается к краю дороги.
func clamp_position() -> void:
	var limit := Geo.ROAD_HALF - CART_A - 0.15
	position.x = clampf(position.x, -limit, limit)


func move_by(dx: float) -> void:
	position.x += dx
	clamp_position()


## Доли толпы, которые пройдут через каждый промежуток [left, right] по x.
## Считается по местам людей, а не по бегущим фигуркам, чтобы было честно.
func crowd_fractions(edges: PackedFloat32Array) -> PackedFloat32Array:
	var parts := edges.size() / 2
	var result := PackedFloat32Array()
	result.resize(parts)
	if _n == 0:
		return result
	for i in _n:
		var x := _target_x(i, position.x)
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


# ---------- луч ----------

## Сколько уровней улучшений уже взято.
func upgrade_levels() -> int:
	return heat_level + width_level + reach_level


func _crowd_root() -> float:
	return maxf(0.0, sqrt(float(maxi(count, 1))) - sqrt(float(balance.start_count)))


## Жар: урон в секунду каждой крысе в луче.
func heat() -> float:
	if count <= 0:
		return 0.0
	var crowd := pow(float(count) / float(balance.start_count), balance.beam_heat_exponent + bonus_exponent)
	return balance.beam_heat * crowd * pow(balance.heat_step, heat_level) * perm_heat * bonus_heat * lens_heat


## Длина луча от переднего края толпы, м.
func reach() -> float:
	var r := balance.beam_reach + balance.beam_reach_crowd * _crowd_root() + balance.reach_step * reach_level
	return minf((minf(r * perm_reach, balance.beam_reach_max) + bonus_reach) * lens_reach, REACH_CAP)


## Половина ширины луча в дальнем конце, м.
func beam_half_width() -> float:
	var w := balance.beam_width + balance.beam_width_crowd * _crowd_root() + balance.width_step * width_level
	return minf((minf(w, balance.beam_width_max) + bonus_width) * lens_width, WIDTH_CAP) * narrow


## Где линза фонаря в мире.
func lens_position() -> Vector3:
	return Vector3(cart_x, 0.0, cart_z) + LENS


# ---------- анимация ----------

func animate(delta: float) -> void:
	_time += delta
	var dt := minf(delta, 0.05)
	# Повозка догоняет толпу на пружине и чуть отстаёт по z, когда толпа растёт.
	_cart_vx += ((position.x - cart_x) * 34.0 - _cart_vx * 10.0) * dt
	cart_x += _cart_vx * dt
	cart_z = move_toward(cart_z, _cart_target_z, dt * 1.5)
	var shift := cart_z - _cart_target_z
	var sx := cart_x
	var wobble := 0.035 if running else 0.02
	for i in _n:
		var ph := _ph[i]
		var tx := _target_x(i, sx) if i >= PUSHERS.size() else sx + _tx[i]
		var tz := _tz[i] + shift
		if i >= PUSHERS.size():
			tx += wobble * sin(_time * 1.7 + ph)
			tz += wobble * cos(_time * 1.3 + ph * 1.7)
		var k := _k[i] if i >= PUSHERS.size() else 80.0
		var damping := 1.5 * sqrt(k)
		var vx := _vx[i] + ((tx - _px[i]) * k - _vx[i] * damping) * dt
		var vz := _vz[i] + ((tz - _pz[i]) * k - _vz[i] * damping) * dt
		_vx[i] = vx
		_vz[i] = vz
		_px[i] += vx * dt
		_pz[i] += vz * dt
		if _scale[i] < 1.0:
			_scale[i] = minf(1.0, _scale[i] + dt * 4.0)
	_write_buffers()
	var run := 1.0 if running else 0.12
	for mat in _materials:
		mat.set_shader_parameter("run_amount", run)
		mat.set_shader_parameter("gait_time", _time)
	_animate_cart()
	_sparks(dt)
	var flicker := 1.0 + 0.05 * sin(_time * 13.0) + 0.035 * sin(_time * 29.0 + 1.3)
	_light.position = lens_position() + Vector3(0.0, 1.3, -0.6)
	_light.omni_range = half_width_now + depth_now * 0.5 + 2.5
	_light.light_energy = 1.0 * flicker if count > 0 else 0.0
	_label.position = Vector3(cart_x, 2.55, cart_z + 0.3)
	_label_pulse = maxf(0.0, _label_pulse - delta * 4.0)
	_label.scale = Vector3.ONE * (1.0 + 0.25 * _label_pulse)
	_label.modulate = Color.WHITE.lerp(_label_tint, _label_pulse)


## Искры летят от факелов к фонарю: толпа питает свет. Чем больше людей,
## тем гуще поток.
func _sparks(dt: float) -> void:
	if not running or _n <= PUSHERS.size() or game == null:
		return
	_spark_timer -= dt
	var lens := lens_position()
	while _spark_timer <= 0.0:
		_spark_timer += 0.6 / sqrt(float(_n))
		var i := _rng.randi_range(PUSHERS.size(), _n - 1)
		var t := i * 16
		var from := Vector3(_torch_buf[t + 3], _torch_buf[t + 7], _torch_buf[t + 11])
		game.effects.spark(from, lens)


## Повозка покачивается на ходу и чуть поворачивает туда, куда её тянут.
func _animate_cart() -> void:
	_cart.visible = count > 0
	var yaw := clampf(-_cart_vx * 0.05, -0.25, 0.25)
	# Чем больше толкающих, тем бодрее катится повозка (только на вид).
	var pace := 1.0 + 0.35 * clampf(log(maxf(count, 1) / 10.0) / log(10.0), 0.0, 1.5)
	_roll += get_process_delta_time() * pace
	var bump := 0.012 * sin(_roll * 9.0) if running else 0.0
	var roll := 0.02 * sin(_roll * 4.5) if running else 0.0
	var basis := Basis.from_euler(Vector3(bump, PI + yaw, roll)).scaled(Vector3.ONE * CART_SCALE)
	_cart.global_transform = Transform3D(basis, Vector3(cart_x, 0.0, cart_z))
	_hero.visible = _cart.visible
	var hero_basis := Basis.from_euler(Vector3(bump, PI + yaw, roll)).scaled(Vector3.ONE * HERO_SCALE)
	_hero.global_transform = Transform3D(hero_basis, Vector3(cart_x, 0.0, cart_z) + basis * HERO_SEAT)


## Где факел человека i в координатах модели сейчас, с учётом походки
## (те же формулы, что в шейдере людей).
func _torch_local(i: int) -> Vector3:
	var run := 1.0 if running else 0.12
	var lean := 1.0 if (i < PUSHERS.size() and running) else 0.0
	var speed := 1.0 + 0.15 * fposmod(_ph[i] * 0.37, 1.0)
	var t := _time * GAIT_RATE * speed + _ph[i]
	var step := sin(t)
	var p: Vector3 = Models.CROWD_TORCH[_model[i]]
	var tw := run * GAIT_TWIST * step * p.y
	p = Vector3(p.x * cos(tw) - p.z * sin(tw), p.y, p.x * sin(tw) + p.z * cos(tw))
	p.x += run * GAIT_SWAY * step * p.y
	p.y += run * GAIT_BOB * absf(cos(t))
	p.z += lean * 0.3 * p.y
	return p


## Переносит положения в буферы двух MultiMesh. Человек смотрит вперёд
## (модель повёрнута на 180°) и слегка поворачивается туда, куда его тянет.
func _write_buffers() -> void:
	var counts := [0, 0, 0, 0]
	for i in _n:
		var m := _model[i]
		var slot: int = counts[m]
		counts[m] = slot + 1
		var sc := _scale[i] * PERSON_SCALE * (0.93 + 0.12 * fposmod(_ph[i] * 0.37, 1.0))
		var yaw := PI + _yaw[i] + clampf(-_vx[i] * 0.1, -0.45, 0.45)
		var c := cos(yaw) * sc
		var s := sin(yaw) * sc
		var b := (m * CAPACITY + slot) * STRIDE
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
		# Огонёк на конце факела; качается вместе с походкой (как в шейдере людей).
		var hand := _torch_local(i)
		var t := i * 16
		var fs := 0.17 * _scale[i]
		_torch_buf[t] = fs
		_torch_buf[t + 1] = 0.0
		_torch_buf[t + 2] = 0.0
		_torch_buf[t + 3] = _px[i] + c * hand.x + s * hand.z
		_torch_buf[t + 4] = 0.0
		_torch_buf[t + 5] = fs
		_torch_buf[t + 6] = 0.0
		_torch_buf[t + 7] = sc * hand.y
		_torch_buf[t + 8] = 0.0
		_torch_buf[t + 9] = 0.0
		_torch_buf[t + 10] = fs
		_torch_buf[t + 11] = _pz[i] - s * hand.x + c * hand.z
		_torch_buf[t + 12] = _ph[i] * 5.0
		_torch_buf[t + 13] = 0.55
		_torch_buf[t + 14] = 0.0
		_torch_buf[t + 15] = 0.0
		var tint := _tint[i]
		_buffer[b + 12] = tint.r
		_buffer[b + 13] = tint.g
		_buffer[b + 14] = tint.b
		_buffer[b + 15] = 1.0
		_buffer[b + 16] = _ph[i]
		_buffer[b + 17] = 1.0 if (i < PUSHERS.size() and running) else 0.0
		_buffer[b + 18] = 0.0
		_buffer[b + 19] = 0.0
	_torches.buffer = _torch_buf
	_torches.visible_instance_count = _n
	for m in MODELS:
		_multimeshes[m].buffer = _buffer.slice(m * CAPACITY * STRIDE, (m + 1) * CAPACITY * STRIDE)
		_multimeshes[m].visible_instance_count = counts[m]
