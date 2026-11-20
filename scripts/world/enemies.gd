class_name Enemies
extends Node3D
## Крысы: стаи, движение, горение в луче, отрисовка.
##
## Крыс много — сотни сразу. Данные лежат в параллельных массивах, все крысы
## рисуются одним MultiMesh одной модели (виды отличаются размером и окраской),
## глаза — вторым MultiMesh: они светятся сквозь туман, и издалека в темноте
## видно только их.
##
## Луч фонаря жжёт всех крыс, на которых лежит: крыса тлеет (шейдер), от неё
## летят искры, в луче она замедляется (боится света). Сгоревшая вспыхивает
## и оставляет пепел и подпалину.
##
## Виды:
##   обычная; быстрая (мелкая, виляет); толстая (лопается на трёх обычных);
##   босс в конце каждой локации — четыре разных (boss_type):
##     король — огромный и живучий, пока его жгут, стаи обходят с боков;
##     матка — медленная, рожает быстрых, пока жива: её надо сжечь поскорее;
##     землекоп — уходит под мостовую и выныривает в другом месте, ближе;
##     культист — рядом с ним (AURA_R) луч жжёт слабее и крысы не боятся света;
##   прыгун — крадётся и вдруг прыгает вперёд;
##   таран — идёт медленно, а вблизи разгоняется и не боится света;
##   матка — большая, по дороге выпускает быстрых.

enum Kind { NORMAL, FAST, TANK, BOSS, JUMPER, CHARGER, SPAWNER }

## Крыс на экране до стольки (толпа облегчена ради них).
const CAPACITY := 1400
const STRIDE := 20

## Свойства по видам — в порядке Kind.
const HP_MULT := [1.0, 0.5, 6.0, 1.0, 1.6, 2.4, 5.0]
const SPEED_MULT := [1.0, 1.55, 0.6, 0.4, 0.8, 0.5, 0.42]
## Длина крысы, м (модель длиной 1).
const SCALE := [1.2, 0.9, 2.0, 4.4, 1.15, 1.45, 1.8]
## Окраска шерсти поверх текстуры.
const TINT := [
	Color(1.0, 1.0, 1.0), Color(1.15, 1.05, 0.92), Color(0.5, 0.48, 0.52), Color(0.62, 0.55, 0.58),
	Color(0.8, 1.0, 0.68), Color(1.3, 0.62, 0.5), Color(0.78, 0.62, 0.86),
]
const EYE_COLORS := [
	Color(1.0, 0.8, 0.25), Color(1.0, 0.85, 0.35), Color(1.0, 0.55, 0.15), Color(1.0, 0.2, 0.12),
	Color(0.7, 1.0, 0.35), Color(1.0, 0.3, 0.12), Color(0.85, 0.45, 1.0),
]
## Цвет пепла и шерсти (для частиц при гибели).
const ASH_COLORS := [
	Color(0.3, 0.27, 0.27), Color(0.42, 0.36, 0.3), Color(0.2, 0.19, 0.21), Color(0.3, 0.26, 0.28),
	Color(0.3, 0.34, 0.26), Color(0.45, 0.26, 0.2), Color(0.3, 0.24, 0.32),
]
## Во сколько раз крыса замедляется в луче.
const FEAR := [0.55, 0.65, 0.72, 0.85, 0.6, 1.0, 0.75]

## Таран разгоняется ближе этого расстояния.
const CHARGE_Z := -24.0
const CHARGE_BOOST := 4.0
## Прыгун: цикл, из которого JUMP_TIME секунд — прыжок.
const JUMP_CYCLE := 1.5
const JUMP_TIME := 0.5
## Матка выпускает быстрых раз в столько секунд, пока она дальше BROOD_STOP_Z.
const BROOD_INTERVAL := 2.4
const BROOD_STOP_Z := -12.0
## Боссы по локациям: размер, окраска, доля жизни.
const BOSS_SCALE := [4.4, 3.8, 3.6, 3.0]
const BOSS_TINT := [Color(1.0, 1.0, 1.0), Color(1.15, 1.05, 0.95), Color(0.95, 0.7, 0.48), Color(0.4, 0.3, 0.5)]
const BOSS_HP := [1.0, 0.7, 0.9, 1.0]
## Матка рожает быстрых раз в столько секунд.
const MOTHER_INTERVAL := 1.3
## Землекоп: столько идёт по земле, столько под землёй (и там бежит быстрее).
const DIG_WALK := 2.6
const DIG_UNDER := 1.5
const DIG_BOOST := 2.6
## Аура культиста: радиус, во сколько раз слабее луч внутри.
const AURA_R := 4.0
const AURA_HEAT := 0.4
## Сколько искр в кадр могут дать горящие крысы.
const EMBERS_PER_FRAME := 6
## Кучи: дорога делится на клетки; если в клетке больше одной крысы,
## следующие забираются наверх, слой за слоем (не выше PILE_LAYERS).
const PILE_CELL := 0.75
const PILE_COLS := 11
const PILE_ROWS := 96
const PILE_LAYERS := 4
## Какие виды тащат за собой крыс-массовку (мелкие, стайные).
const WITH_FILLERS := [true, true, false, false, true, false, false]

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
var burn := PackedFloat32Array()
var flash := PackedFloat32Array()
var timer := PackedFloat32Array()
var dead := PackedByteArray()
## Высота, на которую крыса забралась на других (плавно догоняет нужную).
var lift := PackedFloat32Array()
## Номер босса в массивах или -1, какой он (см. BOSS_SCALE) и под землёй ли.
var boss := -1
var boss_type := 0
var boss_under := false
## Сколько жизни крыс появилось с начала забега (для бота и статистики).
var spawned_hp := 0.0
## Сколько крыс сейчас горит в луче.
var burning := 0

var _time := 0.0
var _body: MultiMesh
var _eyes: MultiMesh
## Языки пламени на горящих крысах.
var _fire: MultiMesh
## Массовка, её глаза и тёмная подложка под стаей.
var _fill: MultiMesh
var _fill_eyes: MultiMesh
var _carpet: MultiMesh
var _fill_buf := PackedFloat32Array()
var _fill_eye_buf := PackedFloat32Array()
var _carpet_buf := PackedFloat32Array()
var _cells := PackedInt32Array()
var _body_buf := PackedFloat32Array()
var _eye_buf := PackedFloat32Array()
var _fire_buf := PackedFloat32Array()
## Король — своя модель (MultiMesh на одну крысу, тот же шейдер крыс).
var _king: MultiMesh
var _king_buf := PackedFloat32Array()
## Культист — модель со скелетом и ходьбой, под ним — круг ауры.
var _cultist: Node3D
var _cultist_burn: StandardMaterial3D
var _aura: MeshInstance3D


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
	burn.resize(CAPACITY)
	flash.resize(CAPACITY)
	timer.resize(CAPACITY)
	dead.resize(CAPACITY)
	lift.resize(CAPACITY)
	_cells.resize(PILE_COLS * PILE_ROWS)
	_fill_buf.resize(CAPACITY * STRIDE)
	_fill_eye_buf.resize(CAPACITY * STRIDE)
	_carpet_buf.resize(CAPACITY * 12)
	_body_buf.resize(CAPACITY * STRIDE)
	_eye_buf.resize(CAPACITY * STRIDE)
	_fire_buf.resize(CAPACITY * STRIDE)
	# Подложка рисуется первой, под крысами.
	var carpet_mesh := PlaneMesh.new()
	carpet_mesh.size = Vector2(1.0, 1.0)
	carpet_mesh.material = Models.shader_material(Models.CARPET_SHADER, null)
	_carpet = MultiMesh.new()
	_carpet.transform_format = MultiMesh.TRANSFORM_3D
	_carpet.mesh = carpet_mesh
	_carpet.instance_count = CAPACITY
	_carpet.visible_instance_count = 0
	var carpet_node := MultiMeshInstance3D.new()
	carpet_node.multimesh = _carpet
	carpet_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(carpet_node)
	_fill = _make_multimesh(Models.rat_fillers_mesh())
	_fill_eyes = _make_multimesh(Models.rat_eyes_mesh(true))
	_body = _make_multimesh(Models.mesh_with(Models.RAT, Models.RAT_SHADER))
	_eyes = _make_multimesh(Models.rat_eyes_mesh())
	var flame := QuadMesh.new()
	flame.size = Vector2(1.0, 1.0)
	flame.center_offset = Vector3(0.0, 0.5, 0.0)
	flame.material = Models.shader_material(Models.FLAME_SHADER, null)
	_fire = _make_multimesh(flame)
	_build_cultist()


## Король и культист.
func _build_cultist() -> void:
	_king = MultiMesh.new()
	_king.transform_format = MultiMesh.TRANSFORM_3D
	_king.use_colors = true
	_king.use_custom_data = true
	_king.mesh = Models.mesh_with(Models.BOSS_KING, Models.RAT_SHADER)
	_king.instance_count = 1
	_king.visible_instance_count = 0
	_king_buf.resize(STRIDE)
	var king_node := MultiMeshInstance3D.new()
	king_node.multimesh = _king
	king_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(king_node)

	_cultist = (load(Models.BOSS_CULTIST) as PackedScene).instantiate()
	_cultist.visible = false
	add_child(_cultist)
	Toon.scene(_cultist)
	# Горит — поверх модели оранжевое свечение.
	_cultist_burn = StandardMaterial3D.new()
	_cultist_burn.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cultist_burn.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cultist_burn.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_cultist_burn.albedo_color = Color(1.0, 0.4, 0.1, 0.0)
	for node in _cultist.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.material_overlay = _cultist_burn
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in _cultist.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		if player.has_animation("Walking"):
			player.get_animation("Walking").loop_mode = Animation.LOOP_LINEAR
			player.speed_scale = 0.7
			player.play("Walking")
	var ring := PlaneMesh.new()
	ring.size = Vector2(AURA_R * 2.0, AURA_R * 2.0)
	ring.material = Models.shader_material(Models.AURA_SHADER, null)
	_aura = MeshInstance3D.new()
	_aura.mesh = ring
	_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aura.visible = false
	add_child(_aura)


func _make_multimesh(mesh: Mesh) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return multimesh


func reset() -> void:
	n = 0
	boss = -1
	boss_under = false
	_cultist.visible = false
	_aura.visible = false
	_king.visible_instance_count = 0
	spawned_hp = 0.0
	burning = 0
	_body.visible_instance_count = 0
	_eyes.visible_instance_count = 0
	_fire.visible_instance_count = 0
	_fill.visible_instance_count = 0
	_fill_eyes.visible_instance_count = 0
	_carpet.visible_instance_count = 0


static func half_length(k: int) -> float:
	return 0.5 * SCALE[k]


# ---------- появление ----------

## hp_scale — доля обычной жизни (детёныши толстяков и короля слабее).
func spawn(k: int, x: float, z: float, level: int, hp_scale := 1.0, min_hp := 0.0) -> int:
	if n >= CAPACITY:
		return -1
	var i := n
	n += 1
	var half_w: float = SCALE[k] * 0.25
	var field := Geo.field_half
	x = clampf(x, -field + half_w, field - half_w) if half_w < field else 0.0
	kind[i] = k
	px[i] = x
	base_x[i] = x
	pz[i] = z
	var life := balance.enemy_hp_at(level) * hp_scale
	life *= balance.boss_hp * BOSS_HP[boss_type] if k == Kind.BOSS else HP_MULT[k]
	life = maxf(life, min_hp)
	hp[i] = life
	max_hp[i] = life
	speed[i] = balance.enemy_speed_at(level) * SPEED_MULT[k] * game.rng.randf_range(0.94, 1.06)
	phase[i] = game.rng.randf() * TAU
	burn[i] = 0.0
	flash[i] = 0.0
	timer[i] = 1.2
	dead[i] = 0
	lift[i] = 0.0
	if k == Kind.BOSS:
		boss = i
		boss_under = false
		timer[i] = MOTHER_INTERVAL if boss_type == 1 else DIG_WALK
	else:
		spawned_hp += life
	return i


func alive_count() -> int:
	var total := 0
	for j in n:
		if dead[j] == 0:
			total += 1
	return total


func _kill(j: int, split: bool) -> void:
	dead[j] = 1
	var k := kind[j]
	var pos := Vector3(px[j], 0.0, pz[j])
	if j == boss:
		boss = -1
	game.on_enemy_killed(k, pos, SCALE[k], ASH_COLORS[k])
	if not split:
		return
	match k:
		Kind.TANK:
			for s in 3:
				spawn(Kind.NORMAL, pos.x + (s - 1) * 0.5, pos.z - game.rng.randf_range(0.2, 0.9), game.level, 0.6)


# ---------- движение и горение ----------

## Шаг: луч жжёт, крысы бегут, дошедшие забирают людей.
func process(delta: float, beam: Beam, beam_on: bool) -> void:
	_time += delta
	var field := Geo.field_half
	var embers := EMBERS_PER_FRAME
	burning = 0
	var total := n
	# Аура культиста: где он сейчас.
	var aura := boss >= 0 and boss_type == 3
	var ax := px[boss] if aura else 0.0
	var az := pz[boss] if aura else 0.0
	for j in total:
		if dead[j]:
			continue
		var k := kind[j]
		var r: float = SCALE[k] * 0.5
		var lit := beam_on and beam.covers(px[j], pz[j], r) and not (j == boss and boss_under)
		var shielded := aura and j != boss and (px[j] - ax) * (px[j] - ax) + (pz[j] - az) * (pz[j] - az) < AURA_R * AURA_R
		if lit:
			burning += 1
			hp[j] -= beam.heat_at(pz[j]) * delta * (AURA_HEAT if shielded else 1.0) * game.flash_heat()
			burn[j] = minf(1.0, burn[j] + delta * 4.0)
			if hp[j] <= 0.0:
				_kill(j, true)
				continue
			if embers > 0 and game.rng.randf() < delta * 2.5:
				embers -= 1
				game.effects.ember(Vector3(px[j], r * 0.6, pz[j]), r)
		else:
			burn[j] = maxf(0.0, burn[j] - delta * 1.2)
		var step := speed[j]
		if lit and not shielded:
			step *= FEAR[k] * (game.fear_bonus if k != Kind.CHARGER else 1.0)
		var wiggle := 0.07
		match k:
			Kind.FAST:
				wiggle = 0.55
			Kind.JUMPER:
				step *= 3.4 if fmod(_time + phase[j], JUMP_CYCLE) > JUMP_CYCLE - JUMP_TIME else 0.3
			Kind.CHARGER:
				if pz[j] > CHARGE_Z:
					step = speed[j] * CHARGE_BOOST
			Kind.SPAWNER:
				timer[j] -= delta
				if timer[j] <= 0.0 and pz[j] < BROOD_STOP_Z:
					timer[j] = BROOD_INTERVAL
					for side: float in [-1.0, 1.0]:
						spawn(Kind.FAST, px[j] + side * 0.7, pz[j] - 0.4, game.level, 0.5)
			Kind.BOSS:
				wiggle = 0.0
				step *= _boss_step(j, delta, field)
		var half_w: float = SCALE[k] * 0.25
		px[j] = clampf(base_x[j] + wiggle * sin(phase[j] + _time * (3.4 if k == Kind.FAST else 5.0)), -field + half_w, field - half_w)
		pz[j] += step * delta
		if flash[j] > 0.0:
			flash[j] = maxf(0.0, flash[j] - delta)
		if pz[j] + r * 0.6 >= Squad.BREACH_Z:
			# Крыса дошла до толпы.
			dead[j] = 1
			if j == boss:
				boss = -1
			game.on_breach(k, hp[j], Vector3(px[j], 0.0, pz[j]), SCALE[k], ASH_COLORS[k])


## Поведение босса своего вида; возвращает множитель скорости.
func _boss_step(j: int, delta: float, field: float) -> float:
	match boss_type:
		1:
			timer[j] -= delta
			if timer[j] <= 0.0:
				timer[j] = MOTHER_INTERVAL
				for side: float in [-1.0, 0.0, 1.0]:
					spawn(Kind.FAST, px[j] + side * 1.1, pz[j] + 1.2, game.level, 0.5)
			return 0.75
		2:
			timer[j] -= delta
			if timer[j] <= 0.0:
				boss_under = not boss_under
				timer[j] = DIG_UNDER if boss_under else DIG_WALK
				if boss_under:
					# Выныривает сбоку дороги, ближе к толпе.
					var side := -1.0 if game.rng.randf() < 0.5 else 1.0
					base_x[j] = side * game.rng.randf_range(0.4, 1.0) * (field - 1.0)
				game.on_boss_dig(Vector3(px[j], 0.0, pz[j]), boss_under)
			return DIG_BOOST if boss_under else 1.0
	return 1.0


## Убирает погибших из массивов. Вызывается после движения.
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
	burn[to] = burn[from]
	flash[to] = flash[from]
	timer[to] = timer[from]
	dead[to] = dead[from]
	lift[to] = lift[from]


# ---------- отрисовка ----------

func render(delta := 1.0 / 60.0) -> void:
	var shown := 0
	var flames := 0
	var fills := 0
	var king_shown := false
	_cells.fill(0)
	for j in n:
		if dead[j]:
			continue
		var k := kind[j]
		var size: float = SCALE[k]
		if k == Kind.BOSS:
			if boss_type == 3 or boss_under:
				continue
			size = BOSS_SCALE[boss_type]
		# Куча: каждая следующая крыса в клетке лезет на предыдущих.
		var want := 0.0
		if k != Kind.BOSS:
			var cx := clampi(int((px[j] + Geo.ROAD_HALF) / PILE_CELL), 0, PILE_COLS - 1)
			var cz := clampi(int(-pz[j] / PILE_CELL), 0, PILE_ROWS - 1)
			var c := cz * PILE_COLS + cx
			var layer := mini(_cells[c], PILE_LAYERS)
			_cells[c] += 1
			want = layer * 0.3 * size
		lift[j] = move_toward(lift[j], want, delta * 2.5)
		var sx := size
		var sy := size
		var sz := size
		var hop := 0.0
		var run := 1.0
		var yaw := 0.0
		match k:
			Kind.FAST:
				yaw = clampf(0.55 * 3.4 * cos(phase[j] + _time * 3.4) / maxf(speed[j], 0.1), -0.6, 0.6)
			Kind.JUMPER:
				var cycle := fmod(_time + phase[j], JUMP_CYCLE)
				if cycle > JUMP_CYCLE - JUMP_TIME:
					var leap := sin((cycle - (JUMP_CYCLE - JUMP_TIME)) / JUMP_TIME * PI)
					hop = size * 0.8 * leap
					sz *= 1.0 + 0.25 * leap
					run = 0.2
				else:
					# Крадётся: прижимается к земле.
					sy *= 0.85
					run = 0.5
			Kind.CHARGER:
				if pz[j] > CHARGE_Z:
					sy *= 0.8
					sz *= 1.15
					run = 1.8
			Kind.SPAWNER:
				run = 0.5
			Kind.BOSS:
				run = 0.45
		var c := cos(yaw)
		var s := sin(yaw)
		var b := shown * STRIDE
		shown += 1
		var x := px[j]
		var z := pz[j]
		_body_buf[b] = c * sx
		_body_buf[b + 1] = 0.0
		_body_buf[b + 2] = s * sz
		_body_buf[b + 3] = x
		_body_buf[b + 4] = 0.0
		_body_buf[b + 5] = sy
		_body_buf[b + 6] = 0.0
		_body_buf[b + 7] = hop + lift[j]
		_body_buf[b + 8] = -s * sx
		_body_buf[b + 9] = 0.0
		_body_buf[b + 10] = c * sz
		_body_buf[b + 11] = z
		var tint: Color = BOSS_TINT[boss_type] if k == Kind.BOSS else TINT[k]
		_body_buf[b + 12] = tint.r
		_body_buf[b + 13] = tint.g
		_body_buf[b + 14] = tint.b
		_body_buf[b + 15] = 1.0
		_body_buf[b + 16] = phase[j]
		_body_buf[b + 17] = run
		_body_buf[b + 18] = burn[j]
		var glow := flash[j] * 3.0
		if k == Kind.CHARGER and z > CHARGE_Z:
			glow = maxf(glow, 0.25 + 0.2 * absf(sin(_time * 18.0)))
		_body_buf[b + 19] = glow
		for q in 12:
			_eye_buf[b + q] = _body_buf[b + q]
		if k == Kind.BOSS and boss_type == 0:
			# Король рисуется своей моделью: копируем его запись, а в общей
			# сетке крыс и глаз его прячем (нулевой размер).
			for q in STRIDE:
				_king_buf[q] = _body_buf[b + q]
			king_shown = true
			for q in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
				_body_buf[b + q] = 0.0
				_eye_buf[b + q] = 0.0
		var eye: Color = EYE_COLORS[k]
		_eye_buf[b + 12] = eye.r
		_eye_buf[b + 13] = eye.g
		_eye_buf[b + 14] = eye.b
		_eye_buf[b + 15] = 1.0
		_eye_buf[b + 16] = phase[j]
		_eye_buf[b + 17] = run
		# Подложка под каждой крысой; массовка — у мелких стайных.
		var cb := (shown - 1) * 12
		var cs := size * 1.7
		_carpet_buf[cb] = cs
		_carpet_buf[cb + 1] = 0.0
		_carpet_buf[cb + 2] = 0.0
		_carpet_buf[cb + 3] = x
		_carpet_buf[cb + 4] = 0.0
		_carpet_buf[cb + 5] = 1.0
		_carpet_buf[cb + 6] = 0.0
		_carpet_buf[cb + 7] = 0.02
		_carpet_buf[cb + 8] = 0.0
		_carpet_buf[cb + 9] = 0.0
		_carpet_buf[cb + 10] = cs * 1.3
		_carpet_buf[cb + 11] = z - size * 0.15
		if WITH_FILLERS[k]:
			var fb := fills * STRIDE
			fills += 1
			for q in 20:
				_fill_buf[fb + q] = _body_buf[b + q]
				_fill_eye_buf[fb + q] = _eye_buf[b + q]
			# Массовка стоит на земле, даже если сама крыса на куче.
			_fill_buf[fb + 7] = hop
			_fill_eye_buf[fb + 7] = hop
		var heat := burn[j]
		if heat > 0.05:
			# Пламя растёт, пока крыса горит; стоит на её спине.
			var f := flames * STRIDE
			flames += 1
			# У боссов пламя меньше их самих, чтобы модель было видно.
			var fs := minf(size, 1.4) * (0.7 + 0.6 * heat)
			_fire_buf[f] = fs
			_fire_buf[f + 1] = 0.0
			_fire_buf[f + 2] = 0.0
			_fire_buf[f + 3] = x
			_fire_buf[f + 4] = 0.0
			_fire_buf[f + 5] = fs
			_fire_buf[f + 6] = 0.0
			_fire_buf[f + 7] = hop + lift[j] + size * 0.12
			_fire_buf[f + 8] = 0.0
			_fire_buf[f + 9] = 0.0
			_fire_buf[f + 10] = fs
			_fire_buf[f + 11] = z + size * 0.1
			_fire_buf[f + 16] = phase[j] * 7.0
			_fire_buf[f + 17] = heat
	_body.buffer = _body_buf
	_body.visible_instance_count = shown
	_eyes.buffer = _eye_buf
	_eyes.visible_instance_count = shown
	_fire.buffer = _fire_buf
	_fire.visible_instance_count = flames
	_fill.buffer = _fill_buf
	_fill.visible_instance_count = fills
	_fill_eyes.buffer = _fill_eye_buf
	_fill_eyes.visible_instance_count = fills
	_carpet.buffer = _carpet_buf
	_carpet.visible_instance_count = shown
	_king.visible_instance_count = 1 if king_shown else 0
	if king_shown:
		_king.buffer = _king_buf
	_render_cultist()


func _render_cultist() -> void:
	var on := boss >= 0 and boss_type == 3 and dead[boss] == 0
	_cultist.visible = on
	_aura.visible = on
	if not on:
		return
	# Модель ростом 1,7 смотрит на +z — к толпе.
	var sc: float = BOSS_SCALE[3] / 1.7
	_cultist.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), Vector3(px[boss], 0.0, pz[boss]))
	_cultist_burn.albedo_color.a = 0.15 * burn[boss] + 0.5 * flash[boss]
	_aura.position = Vector3(px[boss], 0.03, pz[boss])
