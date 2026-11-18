class_name Squad
extends Node3D
## Отряд — живая толпа.
##
## Бойцы стоят кучей по «спирали подсолнуха»: каждый следующий встаёт чуть дальше
## от центра, поэтому толпа растёт ровным кругом без строя и шеренг. Каждый боец
## догоняет своё место на пружине со своей жёсткостью и чуть покачивается, поэтому
## при движении толпа тянется и толкается, а не едет одним куском.
##
## Это горожане с факелами, фонарями, арбалетами, мушкетами и вилами. Впереди
## идёт фонарщик — лидер. Над толпой висит тёплый свет: чем больше людей, тем
## шире круг, а крысы в свете замедляются (боятся огня).
##
## Скорость: вся толпа — один MultiMesh из одной склеенной модели, в которой есть
## все пять видов горожан; шейдер прячет чужие части и красит одежду из палитры.
## Бег, покачивание и дрожь огня считает видеокарта, процессор двигает только
## точки. Рисуется до max_visible людей; если толпа больше, каждый нарисованный
## стоит за нескольких.

const GOLDEN_ANGLE := 2.39996323
## Ёмкость буфера: больше этого не рисуется ни в одном режиме.
const CAPACITY := 400
## Поток выстрелов идёт как от стольких стрелков; урон остальных добавляется в их искры.
const SHOOTERS := 40
## Больше выстрелов в секунду не бывает: дальше растёт урон каждого.
const MAX_SHOTS := 240.0
const GUN_X := 0.1
## Передний край толпы. Враги «доходят» на z = -0.25.
const FRONT_Z := -0.45
## 12 чисел положения, 4 — цвет, 4 — свои данные (фаза бега, вид, одежда, шапка).
const STRIDE := 20
## Виды горожан (номер варианта в модели) и как часто они встречаются.
const KINDS := [1, 1, 1, 2, 2, 2, 3, 3, 4, 4, 5, 5]
const COATS := 7
const HATS := 5
## Свет: радиус круга от числа людей.
const LIGHT_MIN := 4.6
const LIGHT_MAX := 13.0

const SHADER := """
shader_type spatial;
render_mode cull_back;

uniform float run_amount = 1.0;
uniform float flame_energy = 1.9;
uniform float glow_energy = 2.0;

const vec3 COATS[7] = vec3[7](
	vec3(0.45, 0.29, 0.18), vec3(0.58, 0.26, 0.16), vec3(0.62, 0.47, 0.26),
	vec3(0.4, 0.38, 0.29), vec3(0.27, 0.32, 0.35), vec3(0.46, 0.18, 0.18), vec3(0.64, 0.56, 0.43));
const vec3 HATS[5] = vec3[5](
	vec3(0.27, 0.18, 0.12), vec3(0.15, 0.13, 0.14), vec3(0.88, 0.82, 0.7), vec3(0.55, 0.25, 0.15), vec3(0.42, 0.42, 0.45));

varying vec3 v_color;
varying float v_light;

void vertex() {
	if (UV.x > 0.5 && abs(UV.x - INSTANCE_CUSTOM.y) > 0.25) {
		VERTEX = vec3(0.0);
	}
	float t = TIME * 11.0 + INSTANCE_CUSTOM.x;
	float h = VERTEX.y;
	VERTEX.y += run_amount * 0.06 * abs(sin(t));
	VERTEX.x += run_amount * 0.03 * sin(t * 0.5) * h;
	vec3 c = COLOR.rgb;
	if (COLOR.a > 0.7 && COLOR.a < 0.9) {
		c *= COATS[int(INSTANCE_CUSTOM.z + 0.5)];
	} else if (COLOR.a > 0.5 && COLOR.a < 0.7) {
		c *= HATS[int(INSTANCE_CUSTOM.w + 0.5)];
	}
	v_color = c;
	v_light = UV.y;
	if (UV.y >= 1.0) {
		float fh = UV.y - 1.0;
		VERTEX.x += sin(TIME * 19.0 + INSTANCE_CUSTOM.x * 3.0 + h * 9.0) * 0.06 * fh;
		VERTEX.z += cos(TIME * 16.0 + INSTANCE_CUSTOM.x * 2.0) * 0.04 * fh;
	}
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, NORMAL) < 0.0) { n = -n; }
	NORMAL = n;
	ALBEDO = v_color;
	ROUGHNESS = 0.85;
	if (v_light > 0.4) {
		EMISSION = v_color * (v_light >= 1.0 ? flame_energy : glow_energy);
	}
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
var _leader: MeshInstance3D
var _leader_x := 0.0
var _leader_vx := 0.0
var _light: OmniLight3D
var _light_radius := LIGHT_MIN
var _center_z := 0.0
var _light_shown := LIGHT_MIN
var _label_pulse := 0.0
var _label_tint := Color.WHITE


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	# Свой генератор с постоянным зерном: положения людей влияют на выстрелы,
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
		var shade := _rng.randf_range(0.88, 1.05)
		_buffer[b + 12] = shade
		_buffer[b + 13] = shade
		_buffer[b + 14] = shade
		_buffer[b + 15] = 1.0
		_buffer[b + 16] = _ph[i]
		_buffer[b + 17] = KINDS[_rng.randi_range(0, KINDS.size() - 1)]
		_buffer[b + 18] = _rng.randi_range(0, COATS - 1)
		_buffer[b + 19] = _rng.randi_range(0, HATS - 1)

	_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SHADER
	_material.shader = shader
	var mesh := _build_townsfolk_mesh().build(_material)

	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
	_multimesh.mesh = mesh
	_multimesh.instance_count = CAPACITY
	_multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Люди считаются в мировых координатах, чтобы отставать от толпы при движении.
	node.top_level = true
	add_child(node)

	_leader = MeshInstance3D.new()
	_leader.mesh = _build_leader_mesh()
	_leader.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_leader.top_level = true
	add_child(_leader)

	_light = OmniLight3D.new()
	_light.light_color = Style.LIGHT_WARM
	_light.omni_attenuation = 0.7
	_light.shadow_enabled = false
	add_child(_light)

	_label = Style.label3d(150)
	_label.position = Vector3(0.0, 1.5, 0.0)
	add_child(_label)


## Все пять видов горожан в одной модели (номер варианта в UV.x):
## 1 — факел и капюшон, 2 — фонарь и широкополая шляпа, 3 — арбалет и кепка,
## 4 — мушкет и треуголка, 5 — вилы и непокрытая голова.
func _build_townsfolk_mesh() -> MeshKit:
	var k := MeshKit.new()
	var coat := Color(1, 1, 1, MeshKit.COAT)
	var coat_dark := Color(0.82, 0.82, 0.82, MeshKit.COAT)
	var hat := Color(1, 1, 1, MeshKit.HAT)
	var hat_dark := Color(0.8, 0.8, 0.8, MeshKit.HAT)
	var leather := Color(0.2, 0.14, 0.1)
	var boots := Color(0.15, 0.11, 0.09)
	# Общее: тень, сапоги, кафтан, пояс, рукава, голова.
	k.add(MeshKit.cyl(0.21, 0.21, 0.01, 8), MeshKit.at(Vector3(0, 0.006, 0.02)), Color(0.02, 0.02, 0.03))
	for x: float in [-0.075, 0.075]:
		k.add(MeshKit.box(Vector3(0.09, 0.12, 0.13)), MeshKit.at(Vector3(x, 0.06, -0.02)), boots)
	k.add(MeshKit.cyl(0.12, 0.2, 0.52, 7), MeshKit.at(Vector3(0, 0.38, 0)), coat)
	k.add(MeshKit.cyl(0.158, 0.162, 0.05, 7), MeshKit.at(Vector3(0, 0.4, 0)), leather)
	for side: float in [-1.0, 1.0]:
		k.add(MeshKit.cyl(0.045, 0.058, 0.32, 5), MeshKit.at(Vector3(side * 0.165, 0.47, 0), Vector3(0, 0, side * 0.18)), coat_dark)
		k.add(MeshKit.ball(0.04, 5, 3), MeshKit.at(Vector3(side * 0.195, 0.3, -0.01)), Style.SKIN)
	k.add(MeshKit.ball(0.135, 8, 5), MeshKit.at(Vector3(0, 0.76, 0)), Style.SKIN)

	# 1: капюшон и факел.
	k.add(MeshKit.ball(0.16, 8, 4), MeshKit.at(Vector3(0, 0.79, 0.035), Vector3.ZERO, Vector3(1.0, 1.05, 1.0)), coat_dark, 1)
	k.add(MeshKit.cyl(0.0, 0.08, 0.16, 6), MeshKit.at(Vector3(0, 0.93, 0.09), Vector3(0.6, 0, 0)), coat_dark, 1)
	k.add(MeshKit.cyl(0.022, 0.028, 0.5, 5), MeshKit.at(Vector3(0.2, 0.6, -0.05), Vector3(0, 0, -0.08)), Style.WOOD, 1)
	k.add(MeshKit.cyl(0.045, 0.038, 0.08, 6), MeshKit.at(Vector3(0.22, 0.86, -0.05)), Color(0.14, 0.1, 0.08), 1)
	k.add(MeshKit.ball(0.065, 6, 3), MeshKit.at(Vector3(0.222, 0.93, -0.05)), Style.FLAME, 1, MeshKit.FLAME)
	k.add(MeshKit.cyl(0.0, 0.07, 0.22, 6), MeshKit.at(Vector3(0.222, 1.03, -0.05)), Style.FLAME, 1, MeshKit.FLAME)
	k.add(MeshKit.cyl(0.0, 0.04, 0.13, 5), MeshKit.at(Vector3(0.222, 0.99, -0.07)), Style.FLAME_CORE, 1, MeshKit.FLAME)

	# 2: широкополая шляпа и фонарь в руке.
	k.add(MeshKit.cyl(0.22, 0.22, 0.025, 10), MeshKit.at(Vector3(0, 0.86, 0)), hat, 2)
	k.add(MeshKit.cyl(0.1, 0.12, 0.14, 8), MeshKit.at(Vector3(0, 0.94, 0)), hat_dark, 2)
	k.add(MeshKit.cyl(0.123, 0.123, 0.03, 8), MeshKit.at(Vector3(0, 0.89, 0)), Color(0.12, 0.1, 0.1), 2)
	var lamp := Vector3(-0.22, 0.27, -0.06)
	k.add(MeshKit.box(Vector3(0.02, 0.1, 0.02)), MeshKit.at(lamp + Vector3(0, 0.14, 0)), Style.IRON, 2)
	k.add(MeshKit.cyl(0.0, 0.075, 0.06, 4), MeshKit.at(lamp + Vector3(0, 0.09, 0), Vector3(0, PI / 4.0, 0)), Style.IRON, 2)
	k.add(MeshKit.box(Vector3(0.1, 0.12, 0.1)), MeshKit.at(lamp), Style.WINDOW, 2, MeshKit.GLOW)
	k.add(MeshKit.box(Vector3(0.11, 0.02, 0.11)), MeshKit.at(lamp - Vector3(0, 0.07, 0)), Style.IRON, 2)

	# 3: кепка, арбалет и колчан за спиной.
	k.add(MeshKit.cyl(0.14, 0.15, 0.07, 8), MeshKit.at(Vector3(0, 0.865, 0.01)), hat, 3)
	k.add(MeshKit.box(Vector3(0.17, 0.015, 0.1)), MeshKit.at(Vector3(0, 0.84, -0.13)), hat_dark, 3)
	k.add(MeshKit.box(Vector3(0.04, 0.045, 0.38)), MeshKit.at(Vector3(0.12, 0.55, -0.2)), Style.WOOD, 3)
	k.add(MeshKit.box(Vector3(0.36, 0.03, 0.035)), MeshKit.at(Vector3(0.12, 0.56, -0.37)), Style.WOOD_DARK, 3)
	k.add(MeshKit.box(Vector3(0.08, 0.26, 0.06)), MeshKit.at(Vector3(-0.07, 0.56, 0.17), Vector3(0, 0, 0.3)), leather, 3)
	for i in 3:
		k.add(MeshKit.box(Vector3(0.012, 0.08, 0.012)), MeshKit.at(Vector3(-0.12 + i * 0.022, 0.72 + i * 0.008, 0.17), Vector3(0, 0, 0.3)), Color(0.85, 0.82, 0.75), 3)

	# 4: треуголка и мушкет на плече.
	k.add(MeshKit.cyl(0.0, 0.21, 0.12, 3), MeshKit.at(Vector3(0, 0.9, 0.0), Vector3(0, PI / 6.0, 0)), hat, 4)
	k.add(MeshKit.cyl(0.016, 0.016, 0.72, 5), MeshKit.at(Vector3(0.15, 0.72, 0.05), Vector3(0.5, 0, 0)), Style.IRON, 4)
	k.add(MeshKit.box(Vector3(0.05, 0.08, 0.22)), MeshKit.at(Vector3(0.15, 0.4, -0.08), Vector3(0.5, 0, 0)), Style.WOOD, 4)

	# 5: волосы и вилы.
	k.add(MeshKit.ball(0.142, 8, 4), MeshKit.at(Vector3(0, 0.8, 0.025), Vector3.ZERO, Vector3(1.0, 0.82, 1.0)), hat, 5)
	k.add(MeshKit.cyl(0.018, 0.018, 1.1, 5), MeshKit.at(Vector3(-0.2, 0.62, -0.05)), Style.WOOD, 5)
	k.add(MeshKit.box(Vector3(0.17, 0.02, 0.02)), MeshKit.at(Vector3(-0.2, 1.17, -0.05)), Style.IRON, 5)
	for x: float in [-0.27, -0.2, -0.13]:
		k.add(MeshKit.box(Vector3(0.016, 0.17, 0.016)), MeshKit.at(Vector3(x, 1.26, -0.05)), Style.IRON, 5)
	return k


## Фонарщик: выше остальных, в ржавом плаще, высоко поднимает фонарь.
func _build_leader_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	var cloak := Color(0.6, 0.21, 0.13)
	var coat := Color(0.66, 0.4, 0.18)
	var hat := Color(0.52, 0.28, 0.13)
	k.add(MeshKit.cyl(0.26, 0.26, 0.01, 10), MeshKit.at(Vector3(0, 0.006, 0.02)), Color(0.02, 0.02, 0.03))
	for x: float in [-0.08, 0.08]:
		k.add(MeshKit.box(Vector3(0.1, 0.16, 0.15)), MeshKit.at(Vector3(x, 0.08, -0.02)), Color(0.22, 0.13, 0.08))
	k.add(MeshKit.cyl(0.13, 0.19, 0.56, 8), MeshKit.at(Vector3(0, 0.42, 0)), coat)
	k.add(MeshKit.cyl(0.15, 0.29, 0.66, 8), MeshKit.at(Vector3(0, 0.4, 0.05)), cloak)
	k.add(MeshKit.cyl(0.167, 0.172, 0.06, 8), MeshKit.at(Vector3(0, 0.44, 0)), Color(0.2, 0.12, 0.08))
	k.add(MeshKit.box(Vector3(0.07, 0.06, 0.03)), MeshKit.at(Vector3(0, 0.44, -0.17)), Style.GOLD)
	k.add(MeshKit.ball(0.14, 8, 5), MeshKit.at(Vector3(0, 0.82, 0)), Style.SKIN)
	k.add(MeshKit.cyl(0.27, 0.27, 0.03, 12), MeshKit.at(Vector3(0, 0.92, 0)), hat)
	k.add(MeshKit.cyl(0.11, 0.13, 0.18, 8), MeshKit.at(Vector3(0, 1.02, 0)), hat.darkened(0.15))
	k.add(MeshKit.cyl(0.133, 0.133, 0.035, 8), MeshKit.at(Vector3(0, 0.955, 0)), Color(0.15, 0.08, 0.05))
	k.add(MeshKit.cyl(0.05, 0.06, 0.32, 5), MeshKit.at(Vector3(-0.17, 0.52, 0), Vector3(0, 0, 0.15)), cloak.darkened(0.1))
	# Рука вверх и фонарь над головой.
	k.add(MeshKit.cyl(0.045, 0.06, 0.42, 5), MeshKit.at(Vector3(0.21, 0.86, -0.02), Vector3(0, 0, -0.32)), coat.darkened(0.1))
	var lamp := Vector3(0.3, 1.2, -0.04)
	k.add(MeshKit.box(Vector3(0.02, 0.12, 0.02)), MeshKit.at(lamp + Vector3(0, 0.17, 0)), Style.IRON)
	k.add(MeshKit.cyl(0.0, 0.1, 0.08, 4), MeshKit.at(lamp + Vector3(0, 0.12, 0), Vector3(0, PI / 4.0, 0)), Style.IRON)
	k.add(MeshKit.box(Vector3(0.14, 0.17, 0.14)), MeshKit.at(lamp), Style.CANDLE, 0, MeshKit.GLOW)
	k.add(MeshKit.box(Vector3(0.16, 0.025, 0.16)), MeshKit.at(lamp - Vector3(0, 0.095, 0)), Style.IRON)
	for x: float in [-0.07, 0.07]:
		for z: float in [-0.07, 0.07]:
			k.add(MeshKit.box(Vector3(0.02, 0.18, 0.02)), MeshKit.at(lamp + Vector3(x, 0, z)), Style.IRON)
	return k.build()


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
	_leader_x = 0.0
	_leader_vx = 0.0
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
	_center_z = shift
	_light_radius = clampf(LIGHT_MIN + 0.5 * sqrt(float(count)), LIGHT_MIN, LIGHT_MAX)
	for i in _n:
		var r := s * sqrt(i + 0.5)
		var angle := i * GOLDEN_ANGLE
		_tx[i] = r * cos(angle) * ax
		_tz[i] = shift + r * sin(angle) * az
	_label.position = Vector3(0.0, 2.05, shift + 0.2)


## Радиус тёплого круга: чем больше людей, тем дальше от толпы крысы начинают бояться.
func light_radius() -> float:
	return _light_radius


## До этой отметки по z (отрицательной, впереди толпы) доходит свет.
func light_edge_z() -> float:
	return FRONT_Z - _light_radius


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
	_animate_leader(dt)
	_animate_light(dt)
	_label_pulse = maxf(0.0, _label_pulse - delta * 4.0)
	_label.scale = Vector3.ONE * (1.0 + 0.25 * _label_pulse)
	_label.modulate = Color.WHITE.lerp(_label_tint, _label_pulse)


## Фонарщик идёт впереди толпы и догоняет её на пружине.
func _animate_leader(dt: float) -> void:
	_leader.visible = count > 0
	var target := position.x
	_leader_vx += ((target - _leader_x) * 30.0 - _leader_vx * 9.0) * dt
	_leader_x += _leader_vx * dt
	var bob := (0.06 * absf(sin(_time * 10.0))) if running else 0.01 * sin(_time * 2.0)
	var yaw := clampf(-_leader_vx * 0.1, -0.4, 0.4)
	_leader.global_transform = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)).scaled(Vector3.ONE * 1.22), Vector3(_leader_x, bob, FRONT_Z - 0.38))


## Тёплый свет над толпой: растёт вместе с ней и чуть дрожит, как живой огонь.
func _animate_light(dt: float) -> void:
	_light_shown = move_toward(_light_shown, _light_radius, dt * 4.0)
	_light.position = Vector3(0.0, 2.6, _center_z - 0.6)
	_light.omni_range = _light_shown * 1.25 + 1.5
	var flicker := 1.0 + 0.05 * sin(_time * 13.0) + 0.035 * sin(_time * 29.0 + 1.3)
	_light.light_energy = (1.15 + 0.005 * minf(count, 200.0)) * flicker if count > 0 else 0.0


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
