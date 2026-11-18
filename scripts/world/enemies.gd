class_name Enemies
extends Node3D
## Крысы: появление, движение, попадания, деление, отрисовка.
##
## Данные лежат в параллельных массивах. Рисуются три модели (крыса, крыса-
## культист, Крысиный король), у каждой — MultiMesh тел и MultiMesh глаз.
## Глаза светятся сквозь туман: издалека в темноте видно только их.
## Для попаданий дорога делится на узкие продольные ячейки: искра проверяет
## только крыс своей ячейки.
##
## Свет: в тёплом круге вокруг толпы крысы замедляются (боятся огня).
## Тараны огня не боятся, король — почти не боится.
##
## Виды:
##   обычная; быстрая (виляет); толстая (лопается на трёх обычных);
##   король (в конце каждой третьей волны);
##   прыгун — крадётся и вдруг прыгает вперёд;
##   таран — идёт медленно, а вблизи разгоняется;
##   культист — медленный, по дороге выпускает быстрых.

enum Kind { NORMAL, FAST, TANK, BOSS, JUMPER, CHARGER, SPAWNER }

const CAPACITY := 300
const CELL := 0.45
const CELLS := 16
const BIN_CAPACITY := 128

## Свойства по видам — в порядке Kind.
const HP_MULT := [1.0, 0.5, 6.0, 1.0, 1.6, 2.4, 5.0]
const SPEED_MULT := [1.0, 1.65, 0.6, 0.4, 0.8, 0.5, 0.42]
const RADIUS := [0.5, 0.36, 0.9, 1.65, 0.46, 0.56, 0.82]
const HOP_SPEED := [7.0, 11.0, 4.0, 2.4, 3.0, 8.0, 3.0]
## Цвет шерсти (для пыли при гибели); в шейдере — такой же список.
const COLORS := [
	Color(0.24, 0.22, 0.26),
	Color(0.4, 0.33, 0.29),
	Color(0.19, 0.18, 0.22),
	Color(0.3, 0.27, 0.31),
	Color(0.31, 0.34, 0.29),
	Color(0.44, 0.24, 0.17),
	Color(0.22, 0.15, 0.23),
]
## Во сколько раз крыса замедляется в свете толпы.
const FEAR := [0.6, 0.72, 0.72, 0.85, 0.62, 1.0, 0.75]
## Форма: растяжение модели по ширине, высоте и длине.
const SHAPE := [
	Vector3(1.0, 1.0, 1.0), Vector3(0.78, 0.86, 1.18), Vector3(1.32, 1.12, 1.04),
	Vector3(1.0, 1.0, 1.0), Vector3(0.95, 1.05, 0.98), Vector3(1.12, 0.96, 1.14), Vector3(1.0, 1.0, 1.0),
]
const EYE_COLORS := [
	Color(1.0, 0.85, 0.28), Color(1.0, 0.9, 0.4), Color(1.0, 0.7, 0.2),
	Color(1.0, 0.82, 0.25), Color(0.75, 1.0, 0.45), Color(1.0, 0.3, 0.15), Color(0.5, 1.0, 0.95),
]
## Модели: крыса, культист, король.
enum Model { RAT, CULTIST, KING }
const MODEL_SLOTS := [300, 24, 2]
const MODEL_OFFSET := [0, 300, 324]
const TOTAL_SLOTS := 326
const STRIDE := 20

## Тело: шерсть красится по виду крысы (INSTANCE_CUSTOM.z), остальное — своим
## цветом. Бег (подпрыгивание, лапы, хвост) считает видеокарта.
const BODY_SHADER := """
shader_type spatial;
render_mode cull_back;

const vec3 FUR[7] = vec3[7](
	vec3(0.24, 0.22, 0.26), vec3(0.4, 0.33, 0.29), vec3(0.19, 0.18, 0.22), vec3(0.3, 0.27, 0.31),
	vec3(0.31, 0.34, 0.29), vec3(0.44, 0.24, 0.17), vec3(0.22, 0.15, 0.23));

varying vec3 v_color;
varying float v_light;

void vertex() {
	float t = TIME * 14.0 + INSTANCE_CUSTOM.x;
	float run = INSTANCE_CUSTOM.y;
	VERTEX.y += run * 0.045 * abs(sin(t));
	float tail = clamp((-VERTEX.z - 0.42) * 2.0, 0.0, 1.0);
	VERTEX.x += tail * sin(TIME * 9.0 + INSTANCE_CUSTOM.x + VERTEX.z * 5.0) * 0.12;
	if (UV.x > 0.5) {
		float side = UV.x < 1.5 ? 1.0 : -1.0;
		VERTEX.z += run * side * 0.07 * sin(t);
	}
	vec3 c = COLOR.rgb;
	if (COLOR.a > 0.7 && COLOR.a < 0.9) {
		c *= FUR[int(INSTANCE_CUSTOM.z + 0.5)];
	}
	v_color = mix(c, vec3(1.0, 0.78, 0.5), clamp(INSTANCE_CUSTOM.w, 0.0, 1.0));
	v_light = UV.y;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, NORMAL) < 0.0) { n = -n; }
	NORMAL = n;
	ALBEDO = v_color;
	ROUGHNESS = 0.75;
	RIM = 0.5;
	RIM_TINT = 0.4;
	if (v_light > 0.4) {
		EMISSION = v_color * 2.6;
	}
}
"""

## Глаза: светятся и не тонут в тумане; подпрыгивают так же, как тело.
const EYE_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_back;

void vertex() {
	float t = TIME * 14.0 + INSTANCE_CUSTOM.x;
	VERTEX.y += INSTANCE_CUSTOM.y * 0.045 * abs(sin(t));
}

void fragment() {
	ALBEDO = COLOR.rgb * 2.4;
}
"""

## Таран разгоняется ближе этого расстояния.
const CHARGE_Z := -26.0
const CHARGE_BOOST := 4.4
## Прыгун: цикл, из которого JUMP_TIME секунд — прыжок.
const JUMP_CYCLE := 1.5
const JUMP_TIME := 0.5
## Матка выпускает быстрых раз в столько секунд, пока она дальше SPAWN_STOP_Z.
const BROOD_INTERVAL := 2.6
const BROOD_STOP_Z := -12.0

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
var timer := PackedFloat32Array()
var dead := PackedByteArray()
## Номер босса в массивах или -1.
var boss := -1
## Сколько жизни обычных врагов появилось с начала забега (для бота и статистики).
var spawned_hp := 0.0

var _bin_items := PackedInt32Array()
var _bin_count := PackedInt32Array()
var _time := 0.0

## По модели: MultiMesh тел и глаз и сколько записано в кадре. Буферы всех
## моделей лежат подряд в двух общих массивах (так их можно менять на месте).
var _bodies: Array[MultiMesh] = []
var _eyes: Array[MultiMesh] = []
var _body_all := PackedFloat32Array()
var _eye_all := PackedFloat32Array()
var _counts := PackedInt32Array([0, 0, 0])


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
	timer.resize(CAPACITY)
	dead.resize(CAPACITY)
	_bin_items.resize(CELLS * BIN_CAPACITY)
	_bin_count.resize(CELLS)
	_body_all.resize(TOTAL_SLOTS * STRIDE)
	_eye_all.resize(TOTAL_SLOTS * STRIDE)

	var body_material := ShaderMaterial.new()
	body_material.shader = Shader.new()
	body_material.shader.code = BODY_SHADER
	var eye_material := ShaderMaterial.new()
	eye_material.shader = Shader.new()
	eye_material.shader.code = EYE_SHADER
	var models := [_rat_parts(), _cultist_parts(), _king_parts()]
	for m in models.size():
		var parts: Array = models[m]
		_bodies.append(_make_multimesh((parts[0] as MeshKit).build(body_material), MODEL_SLOTS[m]))
		_eyes.append(_make_multimesh((parts[1] as MeshKit).build(eye_material), MODEL_SLOTS[m]))


func _make_multimesh(mesh: Mesh, capacity: int) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return multimesh


# ---------- модели ----------
# Все модели смотрят носом на +z (к толпе) и построены для радиуса 0.5:
# в игре растягиваются на RADIUS / 0.5.

const FUR_SLOT := Color(1, 1, 1, 0.8)
const FUR_DARK := Color(0.8, 0.8, 0.8, 0.8)


## Обычная крыса: тело, морда, уши, лапы, хвост; глаза — отдельно.
func _rat_parts() -> Array:
	var k := MeshKit.new()
	var pink := Style.RAT_PINK
	k.add(MeshKit.cyl(0.36, 0.36, 0.01, 8), MeshKit.at(Vector3(0, 0.006, 0.02), Vector3.ZERO, Vector3(1.0, 1.0, 1.45)), Color(0.02, 0.02, 0.03))
	k.add(MeshKit.ball(1.0, 8, 5), MeshKit.at(Vector3(0, 0.27, -0.06), Vector3.ZERO, Vector3(0.27, 0.23, 0.4)), FUR_SLOT)
	k.add(MeshKit.ball(1.0, 7, 4), MeshKit.at(Vector3(0, 0.32, -0.12), Vector3.ZERO, Vector3(0.2, 0.17, 0.26)), FUR_DARK)
	k.add(MeshKit.cyl(0.03, 0.19, 0.42, 7), MeshKit.at(Vector3(0, 0.26, 0.43), Vector3(PI / 2.0, 0, 0)), FUR_SLOT)
	k.add(MeshKit.ball(0.04, 6, 3), MeshKit.at(Vector3(0, 0.26, 0.65)), pink)
	k.add(MeshKit.box(Vector3(0.06, 0.05, 0.02)), MeshKit.at(Vector3(0, 0.205, 0.6)), Color(0.95, 0.9, 0.75))
	for side: float in [-1.0, 1.0]:
		k.add(MeshKit.cyl(0.095, 0.095, 0.02, 8), MeshKit.at(Vector3(side * 0.12, 0.43, 0.29), Vector3(PI / 2.0, 0, side * 0.3)), pink.darkened(0.15))
		k.add(MeshKit.cyl(0.06, 0.06, 0.022, 8), MeshKit.at(Vector3(side * 0.12, 0.43, 0.3), Vector3(PI / 2.0, 0, side * 0.3)), pink.lightened(0.1))
	# Лапы: передняя левая и задняя правая шагают вместе (метка 1), две другие — метка 2.
	k.add(MeshKit.box(Vector3(0.07, 0.08, 0.12)), MeshKit.at(Vector3(-0.15, 0.04, 0.2)), pink.darkened(0.25), 1)
	k.add(MeshKit.box(Vector3(0.07, 0.08, 0.12)), MeshKit.at(Vector3(0.15, 0.04, -0.28)), pink.darkened(0.25), 1)
	k.add(MeshKit.box(Vector3(0.07, 0.08, 0.12)), MeshKit.at(Vector3(0.15, 0.04, 0.2)), pink.darkened(0.25), 2)
	k.add(MeshKit.box(Vector3(0.07, 0.08, 0.12)), MeshKit.at(Vector3(-0.15, 0.04, -0.28)), pink.darkened(0.25), 2)
	# Хвост: два звена назад и чуть вверх, потом вниз.
	var a := -(PI / 2.0 - 0.3)
	var dir1 := Basis.from_euler(Vector3(a, 0, 0)) * Vector3.UP
	var base := Vector3(0, 0.22, -0.42)
	k.add(MeshKit.cyl(0.014, 0.034, 0.45, 5), MeshKit.at(base + dir1 * 0.225, Vector3(a, 0, 0)), pink)
	var tip := base + dir1 * 0.45
	var b := -(PI / 2.0 + 0.2)
	var dir2 := Basis.from_euler(Vector3(b, 0, 0)) * Vector3.UP
	k.add(MeshKit.cyl(0.005, 0.014, 0.38, 5), MeshKit.at(tip + dir2 * 0.19, Vector3(b, 0, 0)), pink)
	var eyes := MeshKit.new()
	for side: float in [-1.0, 1.0]:
		eyes.add(MeshKit.ball(0.05, 6, 3), MeshKit.at(Vector3(side * 0.085, 0.355, 0.47)), Color.WHITE)
	return [k, eyes]


## Культист: крыса в балахоне с капюшоном и посохом с холодным огнём.
func _cultist_parts() -> Array:
	var k := MeshKit.new()
	var robe := Color(0.21, 0.14, 0.22)
	k.add(MeshKit.cyl(0.34, 0.34, 0.01, 8), MeshKit.at(Vector3(0, 0.006, 0)), Color(0.02, 0.02, 0.03))
	k.add(MeshKit.cyl(0.11, 0.3, 0.78, 8), MeshKit.at(Vector3(0, 0.39, 0)), robe)
	k.add(MeshKit.cyl(0.13, 0.135, 0.05, 8), MeshKit.at(Vector3(0, 0.62, 0)), Color(0.4, 0.3, 0.16))
	k.add(MeshKit.ball(0.18, 8, 4), MeshKit.at(Vector3(0, 0.86, -0.02)), robe.darkened(0.2))
	k.add(MeshKit.cyl(0.0, 0.12, 0.22, 6), MeshKit.at(Vector3(0, 1.0, -0.1), Vector3(-0.7, 0, 0)), robe.darkened(0.2))
	k.add(MeshKit.cyl(0.025, 0.1, 0.24, 7), MeshKit.at(Vector3(0, 0.8, 0.2), Vector3(PI / 2.0, 0, 0)), FUR_SLOT)
	k.add(MeshKit.ball(0.03, 6, 3), MeshKit.at(Vector3(0, 0.8, 0.33)), Style.RAT_PINK)
	k.add(MeshKit.cyl(0.02, 0.025, 1.3, 5), MeshKit.at(Vector3(0.27, 0.65, 0.08)), Style.WOOD_DARK)
	k.add(MeshKit.cyl(0.05, 0.01, 0.12, 5), MeshKit.at(Vector3(0.27, 1.26, 0.08)), Style.IRON)
	k.add(MeshKit.ball(0.08, 6, 4), MeshKit.at(Vector3(0.27, 1.36, 0.08)), Style.COLD, 0, MeshKit.GLOW)
	k.add(MeshKit.cyl(0.006, 0.03, 0.5, 5), MeshKit.at(Vector3(0, 0.1, -0.45), Vector3(-(PI / 2.0 - 0.2), 0, 0)), Style.RAT_PINK)
	var eyes := MeshKit.new()
	for side: float in [-1.0, 1.0]:
		eyes.add(MeshKit.ball(0.04, 6, 3), MeshKit.at(Vector3(side * 0.06, 0.88, 0.16)), Color.WHITE)
	return [k, eyes]


## Крысиный король: куча крыс со спутанными хвостами и короной наверху.
func _king_parts() -> Array:
	var k := MeshKit.new()
	var eyes := MeshKit.new()
	var pink := Style.RAT_PINK
	k.add(MeshKit.cyl(0.46, 0.46, 0.01, 10), MeshKit.at(Vector3(0, 0.006, 0)), Color(0.02, 0.02, 0.03))
	k.add(MeshKit.ball(1.0, 9, 5), MeshKit.at(Vector3(0, 0.22, 0), Vector3.ZERO, Vector3(0.42, 0.28, 0.42)), FUR_DARK)
	# Узел из хвостов в середине.
	for i in 5:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.07
		torus.outer_radius = 0.1
		torus.rings = 8
		torus.ring_segments = 5
		k.add(torus, MeshKit.at(Vector3(0.06 * cos(i * 2.4), 0.12 + 0.05 * i, 0.06 * sin(i * 2.4) + 0.2), Vector3(i * 1.1, i * 0.7, i * 0.5)), pink)
	# Крысы кольцом, мордами наружу; передние смотрят к толпе.
	var angles := [0.0, 0.9, -0.9, 1.9, -1.9, PI, 0.45, -0.45]
	var heights := [0.25, 0.28, 0.28, 0.3, 0.3, 0.3, 0.52, 0.52]
	for i in angles.size():
		var ang: float = angles[i]
		var dir := Vector3(sin(ang), 0, cos(ang))
		var radius := 0.26 if i < 6 else 0.12
		var center := dir * radius + Vector3(0, heights[i], 0)
		var rot := Vector3(0, ang, 0)
		k.add(MeshKit.ball(1.0, 7, 4), MeshKit.at(center, rot, Vector3(0.15, 0.13, 0.22)), FUR_SLOT)
		var head := center + dir * 0.22 + Vector3(0, 0.0, 0)
		k.add(MeshKit.cyl(0.02, 0.11, 0.24, 6), MeshKit.at(head, Vector3(PI / 2.0, ang, 0)), FUR_SLOT)
		var side := Vector3(dir.z, 0, -dir.x)
		for s: float in [-1.0, 1.0]:
			k.add(MeshKit.cyl(0.055, 0.055, 0.015, 7), MeshKit.at(head + side * s * 0.07 + Vector3(0, 0.08, -0.04) - dir * 0.05, Vector3(PI / 2.0, ang, 0)), pink.darkened(0.15))
			if cos(ang) > 0.2:
				eyes.add(MeshKit.ball(0.03, 6, 3), MeshKit.at(head + side * s * 0.045 + Vector3(0, 0.055, 0) + dir * 0.02), Color.WHITE)
	# Корона.
	var gold := Color(1.0, 0.72, 0.2)
	k.add(MeshKit.cyl(0.13, 0.15, 0.1, 10), MeshKit.at(Vector3(0, 0.74, 0)), gold)
	for i in 6:
		var ang := TAU * i / 6.0
		k.add(MeshKit.cyl(0.0, 0.04, 0.13, 5), MeshKit.at(Vector3(cos(ang) * 0.12, 0.85, sin(ang) * 0.12)), gold)
	k.add(MeshKit.ball(0.035, 6, 3), MeshKit.at(Vector3(0, 0.75, 0.145)), Color(1.0, 0.2, 0.15), 0, MeshKit.GLOW)
	return [k, eyes]


func reset() -> void:
	n = 0
	boss = -1
	spawned_hp = 0.0
	for m in _bodies.size():
		_bodies[m].visible_instance_count = 0
		_eyes[m].visible_instance_count = 0


# ---------- появление ----------

## hp_scale — доля обычной жизни (осколки толстяков и боссов слабее).
func spawn(k: int, x: float, z: float, level: int, hp_scale := 1.0, min_hp := 0.0) -> int:
	if n >= CAPACITY:
		return -1
	var i := n
	n += 1
	var r: float = RADIUS[k]
	var field := Geo.field_half
	x = clampf(x, -field + r, field - r) if r < field else 0.0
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
	timer[i] = 1.2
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
		var c0 := clampi(int((px[j] - r + Geo.ROAD_HALF) / CELL), 0, CELLS - 1)
		var c1 := clampi(int((px[j] + r + Geo.ROAD_HALF) / CELL), 0, CELLS - 1)
		for c in range(c0, c1 + 1):
			var filled := _bin_count[c]
			if filled < BIN_CAPACITY:
				_bin_items[c * BIN_CAPACITY + filled] = j
				_bin_count[c] = filled + 1


## Ищет ближайшего врага, через которого пуля пролетела за кадр.
func hit_test(x: float, old_z: float, new_z: float, damage: float) -> bool:
	var c := clampi(int((x + Geo.ROAD_HALF) / CELL), 0, CELLS - 1)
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
	match k:
		Kind.TANK:
			for s in 3:
				spawn(Kind.NORMAL, pos.x + (s - 1) * 0.45, pos.z - game.rng.randf_range(0.2, 0.9), game.level, 0.6)
		Kind.SPAWNER:
			for s in 3:
				spawn(Kind.FAST, pos.x + (s - 1) * 0.5, pos.z - game.rng.randf_range(0.1, 0.8), game.level, 0.6)
		Kind.BOSS:
			for s in 8:
				spawn(Kind.NORMAL, pos.x + game.rng.randf_range(-1.4, 1.4), pos.z - game.rng.randf_range(0.0, 2.5), game.level, 0.7)
			for s in 3:
				spawn(Kind.FAST, pos.x + game.rng.randf_range(-1.2, 1.2), pos.z - game.rng.randf_range(0.5, 2.5), game.level)


# ---------- движение ----------

func process(delta: float) -> void:
	_time += delta
	var fast_r: float = RADIUS[Kind.FAST]
	var field := Geo.field_half
	var light_edge: float = game.squad.light_edge_z()
	var total := n
	for j in total:
		if dead[j]:
			continue
		var k := kind[j]
		var step := speed[j]
		match k:
			Kind.FAST:
				px[j] = clampf(base_x[j] + 0.6 * sin(phase[j] + _time * 3.4), -field + fast_r, field - fast_r)
			Kind.JUMPER:
				step *= 3.4 if fmod(_time + phase[j], JUMP_CYCLE) > JUMP_CYCLE - JUMP_TIME else 0.3
			Kind.CHARGER:
				if pz[j] > CHARGE_Z:
					step *= CHARGE_BOOST
			Kind.SPAWNER:
				timer[j] -= delta
				if timer[j] <= 0.0 and pz[j] < BROOD_STOP_Z:
					timer[j] = BROOD_INTERVAL
					for side: float in [-1.0, 1.0]:
						spawn(Kind.FAST, px[j] + side * 0.7, pz[j] - 0.3, game.level, 0.5)
		pz[j] += step * delta
		if flash[j] > 0.0:
			flash[j] = maxf(0.0, flash[j] - delta)
		if pz[j] >= -0.25:
			# Враг дошёл до отряда.
			dead[j] = 1
			if j == boss:
				boss = -1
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
	timer[to] = timer[from]
	dead[to] = dead[from]


# ---------- отрисовка ----------

func render() -> void:
	_counts.fill(0)
	var light_edge: float = game.squad.light_edge_z()
	for j in n:
		var k := kind[j]
		var r: float = RADIUS[k]
		var model := Model.RAT
		if k == Kind.SPAWNER:
			model = Model.CULTIST
		elif k == Kind.BOSS:
			model = Model.KING
		var slot := _counts[model]
		if slot >= _bodies[model].instance_count:
			continue
		_counts[model] = slot + 1
		var shape: Vector3 = SHAPE[k] * (r / 0.5)
		var hop := 0.0
		var run := 1.0
		var glow := minf(1.0, flash[j] * 3.5)
		var yaw := 0.0
		match k:
			Kind.FAST:
				yaw = clampf(0.6 * 3.4 * cos(phase[j] + _time * 3.4) / maxf(speed[j], 0.1), -0.6, 0.6)
			Kind.JUMPER:
				var cycle := fmod(_time + phase[j], JUMP_CYCLE)
				if cycle > JUMP_CYCLE - JUMP_TIME:
					var leap := sin((cycle - (JUMP_CYCLE - JUMP_TIME)) / JUMP_TIME * PI)
					hop = r * 1.5 * leap
					shape *= Vector3(0.92, 1.0, 1.0 + 0.25 * leap)
					run = 0.2
				else:
					# Крадётся: прижимается к земле.
					shape *= Vector3(1.05, 0.85, 1.0)
					run = 0.5
			Kind.CHARGER:
				if pz[j] > CHARGE_Z:
					# Разгон: прижимается к земле и раскаляется от злости.
					shape *= Vector3(1.05, 0.78, 1.2)
					glow = maxf(glow, 0.25 + 0.2 * absf(sin(_time * 18.0)))
					run = 1.6
			Kind.SPAWNER:
				run = 0.5
			Kind.BOSS:
				run = 0.6
		if pz[j] > light_edge and k != Kind.CHARGER:
			run *= 0.75
		var c := cos(yaw)
		var s := sin(yaw)
		var b: int = (MODEL_OFFSET[model] + slot) * STRIDE
		var x := px[j]
		var z := pz[j]
		_body_all[b] = c * shape.x
		_body_all[b + 1] = 0.0
		_body_all[b + 2] = s * shape.z
		_body_all[b + 3] = x
		_body_all[b + 4] = 0.0
		_body_all[b + 5] = shape.y
		_body_all[b + 6] = 0.0
		_body_all[b + 7] = hop
		_body_all[b + 8] = -s * shape.x
		_body_all[b + 9] = 0.0
		_body_all[b + 10] = c * shape.z
		_body_all[b + 11] = z
		_body_all[b + 12] = 1.0
		_body_all[b + 13] = 1.0
		_body_all[b + 14] = 1.0
		_body_all[b + 15] = 1.0
		_body_all[b + 16] = phase[j]
		_body_all[b + 17] = run
		_body_all[b + 18] = float(k)
		_body_all[b + 19] = glow
		for q in 12:
			_eye_all[b + q] = _body_all[b + q]
		var eye_color: Color = EYE_COLORS[k]
		_eye_all[b + 12] = eye_color.r
		_eye_all[b + 13] = eye_color.g
		_eye_all[b + 14] = eye_color.b
		_eye_all[b + 15] = 1.0
		_eye_all[b + 16] = phase[j]
		_eye_all[b + 17] = run
	for m in _bodies.size():
		var from: int = MODEL_OFFSET[m] * STRIDE
		var to: int = from + MODEL_SLOTS[m] * STRIDE
		_bodies[m].buffer = _body_all.slice(from, to)
		_bodies[m].visible_instance_count = _counts[m]
		_eyes[m].buffer = _eye_all.slice(from, to)
		_eyes[m].visible_instance_count = _counts[m]
