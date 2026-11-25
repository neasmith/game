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
##     таран (Gravebreaker) — надгробие на голове держит луч (жжёт слабее);
##       встав в паре десятков метров, он выбирает полосу, где сейчас повозка,
##       полоса загорается красным, и через мгновение он мчится по ней до самой
##       толпы. Кто остался в полосе — погиб; если толпа ушла в сторону, таран
##       оглушён и горит вдвое сильнее. Потом отходит и всё повторяется;
##     культист — рядом с ним (AURA_R) луч жжёт слабее и крысы не боятся света;
##   прыгун — крадётся и вдруг прыгает вперёд;
##   таран — идёт медленно, а вблизи разгоняется и не боится света;
##   матка — большая, по дороге выпускает быстрых.

enum Kind { NORMAL, FAST, TANK, BOSS, JUMPER, CHARGER, SPAWNER }

## Крыс на экране до стольки (толпа облегчена ради них).
const CAPACITY := 1600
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
const BOSS_TINT := [Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), Color(0.4, 0.3, 0.5)]
const BOSS_HP := [1.0, 0.7, 0.9, 1.0]
## Матка рожает быстрых раз в столько секунд.
const MOTHER_INTERVAL := 1.3
## Таран: где он встаёт и целится, сколько целится, скорость рывка, где
## останавливается (перед повозкой), сколько оглушён, во сколько раз жарче
## его жжёт оглушённого и во сколько слабее — пока надгробие поднято.
enum Ram { WALK, AIM, CHARGE, STUN, BACK }
const RAM_REST_Z := -19.0
const RAM_AIM := 1.15
const RAM_SPEED := 22.0
const RAM_STOP_Z := -2.0
const RAM_STUN := 2.6
const RAM_STUN_HEAT := 2.0
const RAM_ARMOR := 0.6
const RAM_BACK_SPEED := 7.0
## Половина ширины полосы рывка, м.
const RAM_HALF := 1.1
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
## Дары. Догорание: столько секунд крыса горит после луча, с такой долей жара.
const AFTERBURN_TIME := 2.0
const AFTERBURN_SHARE := 0.5
## Пожар: сгоревшая крыса поджигает соседей в таком радиусе на столько секунд.
const WILDFIRE_R := 1.0
const WILDFIRE_TIME := 1.2
## Стена факелов: ближе этого к толпе крысы горят с такой долей жара.
const TORCH_Z := -3.5
const TORCH_SHARE := 0.8
## Сетка для поиска соседей (пожар): клетка 1 м.
const GRID_COLS := 10
const GRID_ROWS := 110
## Кучи на тушах. Туша едет по дороге; мелкие крысы рядом (ближе HEAP_JOIN_R)
## сбегаются к ней и лезут горой: место в куче — по «спирали подсолнуха»,
## в середине выше (до HEAP_H). Гору можно сжечь целиком: стоит лучу задеть
## кого-то на ней, загорается вся (HEAP_FIRE жара даже вне луча). Не сожгли —
## дорожные события срывают её на толпу, и крысы бегут быстрее (HEAP_RUSH).
const MAX_BAITS := 4
const HEAP_SLOTS := 44
const HEAP_H := 1.1
const HEAP_R := 1.9
const HEAP_JOIN_R := 2.6
const HEAP_RUN := 4.0
const HEAP_FIRE := 0.6
const HEAP_RUSH := 1.35
const HEAP_KINDS := [true, true, false, false, true, false, false]

var game  # Game
var balance: Balance

var n := 0
var capacity := 0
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
## Длина каждой крысы, м.
var rat_size := PackedFloat32Array()
## На какой туше крыса сидит (-1 — ни на какой) и её место в куче.
var feed := PackedInt32Array()
var feed_slot := PackedInt32Array()
## Туши: есть ли, где, сколько мест в куче занято, горит ли, сколько на ней живых.
var bait_on := PackedByteArray()
var bait_x := PackedFloat32Array()
var bait_z := PackedFloat32Array()
var bait_used := PackedInt32Array()
var bait_fire := PackedByteArray()
var bait_live := PackedInt32Array()
var _baits := 0
var _slot_dx := PackedFloat32Array()
var _slot_dz := PackedFloat32Array()
var _slot_h := PackedFloat32Array()
## Запись крысы в сетках изменена кучей (поворот, бег) — вернуть, когда слезет.
var _dirty := PackedByteArray()
## Высота, на которую крыса забралась на других (плавно догоняет нужную).
var lift := PackedFloat32Array()
## Номер босса в массивах или -1 и какой он (см. BOSS_SCALE).
var boss := -1
var boss_type := 0
## Таран: что делает, по какой полосе бежит, сколько уже в этом состоянии.
var ram_state: int = Ram.WALK
var ram_lane := 0.0
var ram_time := 0.0
## Дары, которые меняют горение (включает игра).
var afterburn := false
var wildfire := false
var torches := false
## Дар «Steady light»: в луче прыгуны не прыгают, тараны не разгоняются.
var steady := false
## Сколько ещё секунд крыса догорает вне луча.
var fire_left := PackedFloat32Array()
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
## Король, матка и таран — свои модели без скелета: MultiMesh на одного
## (тот же шейдер крыс), сетка меняется на сетку нынешнего босса.
var _king: MultiMesh
var _king_buf := PackedFloat32Array()
var _boss_meshes: Array[Mesh] = []
## Культист — модель со скелетом и ходьбой, под ним — круг ауры.
var _cultist: Node3D
var _cultist_burn: StandardMaterial3D
var _aura: MeshInstance3D
## Красная полоса, по которой побежит таран.
var _ram_strip: MeshInstance3D
var _ram_mat: StandardMaterial3D
var _grid_head := PackedInt32Array()
var _grid_next := PackedInt32Array()


func setup(game_ref, balance_ref: Balance) -> void:
	game = game_ref
	balance = balance_ref
	_grid_head.resize(GRID_COLS * GRID_ROWS)
	# Подложка рисуется первой, под крысами.
	var carpet_mesh := PlaneMesh.new()
	carpet_mesh.size = Vector2(1.0, 1.0)
	carpet_mesh.material = Models.shader_material(Models.CARPET_SHADER, null)
	_carpet = MultiMesh.new()
	_carpet.transform_format = MultiMesh.TRANSFORM_3D
	_carpet.mesh = carpet_mesh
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
	_cells.resize(PILE_COLS * PILE_ROWS)
	_set_capacity(CAPACITY)
	bait_on.resize(MAX_BAITS)
	bait_x.resize(MAX_BAITS)
	bait_z.resize(MAX_BAITS)
	bait_used.resize(MAX_BAITS)
	bait_fire.resize(MAX_BAITS)
	bait_live.resize(MAX_BAITS)
	_slot_dx.resize(HEAP_SLOTS)
	_slot_dz.resize(HEAP_SLOTS)
	_slot_h.resize(HEAP_SLOTS)
	for i in HEAP_SLOTS:
		var r := 0.26 * sqrt(i + 0.5)
		var a := i * 2.39996323
		_slot_dx[i] = r * cos(a)
		_slot_dz[i] = r * sin(a) * 0.9
		_slot_h[i] = HEAP_H * pow(clampf(1.0 - r / HEAP_R, 0.0, 1.0), 0.8)


## Размер массивов и MultiMesh под столько крыс.
func _set_capacity(cap: int) -> void:
	if cap == capacity:
		return
	capacity = cap
	# Упакованные массивы — по одному (в цикле по списку менялись бы копии).
	kind.resize(cap)
	px.resize(cap)
	pz.resize(cap)
	base_x.resize(cap)
	hp.resize(cap)
	max_hp.resize(cap)
	speed.resize(cap)
	phase.resize(cap)
	burn.resize(cap)
	flash.resize(cap)
	timer.resize(cap)
	dead.resize(cap)
	lift.resize(cap)
	fire_left.resize(cap)
	rat_size.resize(cap)
	feed.resize(cap)
	feed_slot.resize(cap)
	_dirty.resize(cap)
	_grid_next.resize(cap)
	_fill_buf.resize(cap * STRIDE)
	_fill_eye_buf.resize(cap * STRIDE)
	_body_buf.resize(cap * STRIDE)
	_eye_buf.resize(cap * STRIDE)
	_fire_buf.resize(cap * STRIDE)
	_carpet_buf.resize(cap * 12)
	for multimesh in [_body, _eyes, _fire, _fill, _fill_eyes, _carpet]:
		multimesh.instance_count = cap
		multimesh.visible_instance_count = 0


## Король и культист.
func _build_cultist() -> void:
	_king = MultiMesh.new()
	_king.transform_format = MultiMesh.TRANSFORM_3D
	_king.use_colors = true
	_king.use_custom_data = true
	for path in [Models.BOSS_KING, Models.BOSS_MOTHER, Models.BOSS_RAM]:
		_boss_meshes.append(Models.mesh_with(path, Models.RAT_SHADER))
	_king.mesh = _boss_meshes[0]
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

	var strip := PlaneMesh.new()
	strip.size = Vector2(1.0, 1.0)
	_ram_mat = StandardMaterial3D.new()
	_ram_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ram_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ram_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ram_mat.no_depth_test = false
	_ram_mat.albedo_color = Color(1.0, 0.12, 0.06, 0.0)
	strip.material = _ram_mat
	_ram_strip = MeshInstance3D.new()
	_ram_strip.mesh = strip
	_ram_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ram_strip.visible = false
	add_child(_ram_strip)


func _make_multimesh(mesh: Mesh) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return multimesh


func reset() -> void:
	n = 0
	boss = -1
	ram_state = Ram.WALK
	afterburn = false
	wildfire = false
	torches = false
	steady = false
	_ram_strip.visible = false
	_cultist.visible = false
	_aura.visible = false
	_king.visible_instance_count = 0
	spawned_hp = 0.0
	burning = 0
	bait_on.fill(0)
	_baits = 0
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
	return _spawn_one(k, x, z, level, hp_scale, min_hp, SCALE[k])


func _spawn_one(k: int, x: float, z: float, level: int, hp_scale: float, min_hp: float, length: float) -> int:
	if n >= capacity:
		return -1
	var i := n
	n += 1
	var half_w: float = length * 0.25
	var field := Geo.field_half
	x = clampf(x, -field + half_w, field - half_w) if half_w < field else 0.0
	kind[i] = k
	rat_size[i] = length
	feed[i] = -1
	_dirty[i] = 0
	px[i] = x
	base_x[i] = x
	pz[i] = z
	var life := balance.enemy_hp_at(level) * hp_scale
	life *= balance.boss_hp * BOSS_HP[boss_type] if k == Kind.BOSS else HP_MULT[k]
	life = maxf(life, min_hp)
	hp[i] = life
	max_hp[i] = life
	speed[i] = balance.enemy_speed_at(level) * SPEED_MULT[k] * game.enemy_speed_mult * game.rng.randf_range(0.94, 1.06)
	phase[i] = game.rng.randf() * TAU
	burn[i] = 0.0
	flash[i] = 0.0
	timer[i] = 1.2
	dead[i] = 0
	lift[i] = 0.0
	fire_left[i] = 0.0
	if k == Kind.BOSS:
		boss = i
		timer[i] = MOTHER_INTERVAL
		if boss_type < _boss_meshes.size():
			_king.mesh = _boss_meshes[boss_type]
		ram_state = Ram.WALK
		ram_time = 0.0
	else:
		spawned_hp += life
	_write_static(i)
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
	if wildfire:
		_spread_fire(pos.x, pos.z, rat_size[j])
	if j == boss:
		boss = -1
		_ram_strip.visible = false
	game.on_enemy_killed(k, pos, rat_size[j], ASH_COLORS[k])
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
	if wildfire:
		_build_grid()
	# Догорание и факелы жгут от силы толпы, даже когда луч не на крысе.
	var flash_mult: float = game.flash_heat()
	var fear_bonus: float = game.fear_bonus
	var base_heat: float = beam.heat * flash_mult if beam_on else 0.0
	# Дальше этого луч не достаёт — таких крыс не проверяем.
	var beam_far: float = beam.start_z - beam.reach
	var breach_z: float = Squad.BREACH_Z
	var ram_j := boss if boss >= 0 and boss_type == 2 else -1
	var world: float = balance.world_speed_at(game.level)
	if _baits > 0:
		bait_live.fill(0)
	for j in total:
		if dead[j]:
			continue
		var k := kind[j]
		var r: float = rat_size[j] * 0.5
		var lit := beam_on and pz[j] + r >= beam_far and beam.covers(px[j], pz[j], r)
		var shielded := aura and j != boss and (px[j] - ax) * (px[j] - ax) + (pz[j] - az) * (pz[j] - az) < AURA_R * AURA_R
		var dps := 0.0
		if lit:
			burning += 1
			dps = beam.heat_at(pz[j]) * (AURA_HEAT if shielded else 1.0) * flash_mult
			if j == ram_j:
				dps *= _ram_heat()
			if afterburn:
				fire_left[j] = AFTERBURN_TIME
			burn[j] = minf(1.0, burn[j] + delta * 4.0)
			if embers > 0 and game.rng.randf() < delta * 2.5:
				embers -= 1
				game.effects.ember(Vector3(px[j], r * 0.6, pz[j]), r)
		elif burn[j] > 0.0:
			burn[j] = maxf(0.0, burn[j] - delta * 1.2)
		if not lit and fire_left[j] > 0.0:
			fire_left[j] -= delta
			dps += base_heat * AFTERBURN_SHARE
			burn[j] = maxf(burn[j], 0.6)
		if torches and pz[j] > TORCH_Z:
			dps += base_heat * TORCH_SHARE
			burn[j] = maxf(burn[j], 0.8)
		var fb := feed[j]
		if fb >= 0:
			# Гора горит целиком, стоит лучу задеть хоть кого-то на ней.
			if lit:
				bait_fire[fb] = 1
			if bait_fire[fb]:
				dps += base_heat * HEAP_FIRE
				burn[j] = maxf(burn[j], 0.85)
		if dps > 0.0:
			hp[j] -= dps * delta
			if hp[j] <= 0.0:
				_kill(j, true)
				continue
		if fb >= 0:
			# Едет вместе с тушей и пробирается на своё место в куче.
			bait_live[fb] += 1
			var tx := bait_x[fb] + _slot_dx[feed_slot[j]]
			var tz := bait_z[fb] + _slot_dz[feed_slot[j]]
			pz[j] += world * delta
			var dx := tx - px[j]
			var dz := tz - pz[j]
			var d := sqrt(dx * dx + dz * dz)
			var run := HEAP_RUN * delta
			if d > run:
				px[j] += dx / d * run
				pz[j] += dz / d * run
			else:
				px[j] = tx
				pz[j] = tz
			base_x[j] = px[j]
			if flash[j] > 0.0:
				flash[j] = maxf(0.0, flash[j] - delta)
			continue
		if _baits > 0 and HEAP_KINDS[k]:
			_try_join(j)
		var step := speed[j]
		if lit and not shielded:
			step *= FEAR[k] * (fear_bonus if k != Kind.CHARGER else 1.0)
		var wiggle := 0.07
		if k != Kind.NORMAL:
			match k:
				Kind.FAST:
					wiggle = 0.55
				Kind.JUMPER:
					var leap := fmod(_time + phase[j], JUMP_CYCLE) > JUMP_CYCLE - JUMP_TIME and not (steady and lit)
					step *= 3.4 if leap else 0.3
				Kind.CHARGER:
					if pz[j] > CHARGE_Z and not (steady and lit):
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
		var half_w: float = rat_size[j] * 0.25
		px[j] = clampf(base_x[j] + wiggle * sin(phase[j] + _time * (3.4 if k == Kind.FAST else 5.0)), -field + half_w, field - half_w)
		pz[j] += step * delta
		if j == ram_j:
			_ram_arrive(j)
		if flash[j] > 0.0:
			flash[j] = maxf(0.0, flash[j] - delta)
		if pz[j] + r * 0.6 >= breach_z:
			# Крыса дошла до толпы.
			dead[j] = 1
			if j == boss:
				boss = -1
			game.on_breach(k, hp[j], Vector3(px[j], 0.0, pz[j]), rat_size[j], ASH_COLORS[k])
	_render_ram()


## Мелкая крыса рядом с тушей, где есть место, бежит в кучу.
func _try_join(j: int) -> void:
	for b in MAX_BAITS:
		if bait_on[b] == 0 or bait_fire[b] or bait_used[b] >= HEAP_SLOTS:
			continue
		var dx := px[j] - bait_x[b]
		var dz := pz[j] - bait_z[b]
		if dx * dx + dz * dz < HEAP_JOIN_R * HEAP_JOIN_R:
			feed[j] = b
			feed_slot[j] = bait_used[b]
			bait_used[b] += 1
			return


# ---------- туши ----------

## Новая туша на дороге; возвращает её номер или -1, если все заняты.
func add_bait(x: float, z: float) -> int:
	for b in MAX_BAITS:
		if bait_on[b] == 0:
			bait_on[b] = 1
			bait_x[b] = x
			bait_z[b] = z
			bait_used[b] = 0
			bait_fire[b] = 0
			bait_live[b] = 0
			_baits += 1
			return b
	return -1


func move_bait(b: int, x: float, z: float) -> void:
	bait_x[b] = x
	bait_z[b] = z


## Сразу посадить на тушу count крыс (гора уже собрана, когда туша выходит из тумана).
func fill_bait(b: int, count: int, level: int, fast_share := 0.2) -> void:
	for s in mini(count, HEAP_SLOTS - bait_used[b]):
		var slot := bait_used[b]
		var k := Kind.FAST if game.rng.randf() < fast_share else Kind.NORMAL
		var i := spawn(k, bait_x[b] + _slot_dx[slot], bait_z[b] + _slot_dz[slot], level)
		if i < 0:
			return
		feed[i] = b
		feed_slot[i] = slot
		lift[i] = _slot_h[slot]
		bait_used[b] += 1


## Гора срывается: все слезают и бегут на толпу быстрее. Туша больше не манит.
func release_bait(b: int) -> void:
	if bait_on[b] == 0:
		return
	bait_on[b] = 0
	_baits -= 1
	for j in n:
		if feed[j] == b:
			feed[j] = -1
			base_x[j] = px[j]
			speed[j] *= HEAP_RUSH


## Тихо убрать всех (кроме босса) дальше z — перед поворотом на развилке.
func clear_ahead(z: float) -> void:
	for b in MAX_BAITS:
		if bait_on[b] and bait_z[b] < z:
			release_bait(b)
	for j in n:
		if dead[j] == 0 and j != boss and pz[j] < z:
			dead[j] = 1


## Взрыв: все в радиусе получают урон (босс — треть) и горят ещё burn_time секунд.
func blast(x: float, z: float, radius: float, damage: float, burn_time: float) -> void:
	for j in n:
		if dead[j]:
			continue
		var dx := px[j] - x
		var dz := pz[j] - z
		if dx * dx + dz * dz > radius * radius:
			continue
		fire_left[j] = maxf(fire_left[j], burn_time)
		burn[j] = 1.0
		hp[j] -= damage * (0.3 if kind[j] == Kind.BOSS else 1.0)
		if hp[j] <= 0.0:
			_kill(j, true)


## Поведение босса своего вида; возвращает множитель скорости.
func _boss_step(j: int, delta: float, _field: float) -> float:
	match boss_type:
		1:
			timer[j] -= delta
			if timer[j] <= 0.0:
				timer[j] = MOTHER_INTERVAL
				for side: float in [-1.0, 0.0, 1.0]:
					spawn(Kind.FAST, px[j] + side * 1.1, pz[j] + 1.2, game.level, 0.5)
			return 0.75
		2:
			return _ram_step(j, delta)
	return 1.0


## Таран: идёт, целится в полосу повозки, мчится по ней, оглушён или отходит.
func _ram_step(j: int, delta: float) -> float:
	ram_time += delta
	match ram_state:
		Ram.WALK:
			if pz[j] >= RAM_REST_Z:
				_ram_aim()
			return 2.0
		Ram.AIM:
			# Быстро встаёт на свою полосу и стоит, пока полоса горит.
			base_x[j] = move_toward(base_x[j], ram_lane, delta * 9.0)
			if ram_time >= RAM_AIM:
				ram_state = Ram.CHARGE
				ram_time = 0.0
				game.on_ram_charge(Vector3(px[j], 0.0, pz[j]))
			return 0.0
		Ram.CHARGE:
			return RAM_SPEED / maxf(speed[j], 0.1)
		Ram.STUN:
			if ram_time >= RAM_STUN:
				ram_state = Ram.BACK
				ram_time = 0.0
			return 0.0
		Ram.BACK:
			if pz[j] <= RAM_REST_Z:
				pz[j] = RAM_REST_Z
				_ram_aim()
				return 0.0
			return -RAM_BACK_SPEED / maxf(speed[j], 0.1)
	return 1.0


func _ram_aim() -> void:
	ram_state = Ram.AIM
	ram_time = 0.0
	var limit := Geo.field_half - RAM_HALF
	ram_lane = clampf(game.squad.cart_x, -limit, limit)
	game.on_ram_aim(ram_lane)


## Рывок кончается перед повозкой: кто остался в полосе — погиб; промах — оглушён.
func _ram_arrive(j: int) -> void:
	if ram_state != Ram.CHARGE or pz[j] < RAM_STOP_Z:
		return
	pz[j] = RAM_STOP_Z
	ram_time = 0.0
	var hit: bool = game.on_ram_hit(ram_lane, RAM_HALF, Vector3(px[j], 0.0, pz[j]))
	ram_state = Ram.BACK if hit else Ram.STUN
	if not hit:
		flash[j] = 0.4


## Во сколько раз луч жжёт тарана сейчас.
func _ram_heat() -> float:
	match ram_state:
		Ram.STUN:
			return RAM_STUN_HEAT
		Ram.CHARGE, Ram.BACK:
			return 1.0
	return RAM_ARMOR


## Красная полоса от тарана до повозки, пока он целится и мчится.
func _render_ram() -> void:
	var on := boss >= 0 and boss_type == 2 and (ram_state == Ram.AIM or ram_state == Ram.CHARGE)
	_ram_strip.visible = on
	if not on:
		return
	var from := pz[boss]
	var length := maxf(RAM_STOP_Z - from, 0.5)
	_ram_strip.transform = Transform3D(Basis.from_scale(Vector3(RAM_HALF * 2.0, 1.0, length)), Vector3(ram_lane, 0.04, from + length * 0.5))
	var pulse := 0.35 + 0.3 * absf(sin(_time * 14.0)) if ram_state == Ram.AIM else 0.75
	_ram_mat.albedo_color.a = pulse


## Сетка соседей для пожара: в каждой клетке 1 м — список крыс.
func _build_grid() -> void:
	_grid_head.fill(-1)
	for j in n:
		if dead[j]:
			continue
		var c := _grid_cell(px[j], pz[j])
		_grid_next[j] = _grid_head[c]
		_grid_head[c] = j


func _grid_cell(x: float, z: float) -> int:
	var cx := clampi(int(x + GRID_COLS * 0.5), 0, GRID_COLS - 1)
	var cz := clampi(int(-z), 0, GRID_ROWS - 1)
	return cz * GRID_COLS + cx


## Сгоревшая крыса поджигает соседей: огонь бежит по стае.
func _spread_fire(x: float, z: float, size: float) -> void:
	var radius := WILDFIRE_R + size * 0.25
	var cx := clampi(int(x + GRID_COLS * 0.5), 0, GRID_COLS - 1)
	var cz := clampi(int(-z), 0, GRID_ROWS - 1)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var gx := cx + dx
			var gz := cz + dz
			if gx < 0 or gx >= GRID_COLS or gz < 0 or gz >= GRID_ROWS:
				continue
			var q := _grid_head[gz * GRID_COLS + gx]
			while q >= 0:
				if dead[q] == 0:
					var ddx := px[q] - x
					var ddz := pz[q] - z
					if ddx * ddx + ddz * ddz < radius * radius:
						fire_left[q] = maxf(fire_left[q], WILDFIRE_TIME)
				q = _grid_next[q]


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
	fire_left[to] = fire_left[from]
	rat_size[to] = rat_size[from]
	feed[to] = feed[from]
	feed_slot[to] = feed_slot[from]
	_dirty[to] = _dirty[from]
	_move_slot(from, to)


# ---------- отрисовка ----------

func render(delta := 1.0 / 60.0) -> void:
	var flames := 0
	var king_shown := false
	_cells.fill(0)
	for j in n:
		if dead[j]:
			continue
		var k := kind[j]
		var size := rat_size[j]
		var x := px[j]
		var z := pz[j]
		var b := j * STRIDE
		var glow := flash[j] * 3.0
		if k == Kind.BOSS:
			if boss_type == 3:
				continue
			size = BOSS_SCALE[boss_type]
			_render_boss(j, size, glow)
			king_shown = true
		elif feed[j] >= 0:
			# На туше: своё место в горе, мордой к середине, лапы почти не бегут.
			var fb := feed[j]
			var to_x := bait_x[fb] - x
			var to_z := bait_z[fb] - z
			var yaw := atan2(to_x, to_z) if to_x * to_x + to_z * to_z > 0.01 else phase[j]
			lift[j] = move_toward(lift[j], _slot_h[feed_slot[j]], delta * 2.5)
			var fill: bool = WITH_FILLERS[k]
			_shape(b, size, size * 0.9, size, yaw, fill)
			_run(b, 0.3, fill)
			_dirty[j] = 1
			_place(j, b, x, lift[j], z, 0.0, glow, fill)
		else:
			if _dirty[j]:
				var fill: bool = WITH_FILLERS[k]
				_shape(b, size, size, size, 0.0, fill)
				_run(b, 0.5 if k == Kind.SPAWNER else (0.6 if k == Kind.NORMAL else 1.0), fill)
				_dirty[j] = 0
			# Куча: каждая следующая крыса в клетке лезет на предыдущих.
			var cx := clampi(int((x + Geo.ROAD_HALF) / PILE_CELL), 0, PILE_COLS - 1)
			var cz := clampi(int(-z / PILE_CELL), 0, PILE_ROWS - 1)
			var c := cz * PILE_COLS + cx
			var layer := mini(_cells[c], PILE_LAYERS)
			_cells[c] += 1
			lift[j] = move_toward(lift[j], layer * 0.3 * size, delta * 2.5)
			var hop := 0.0
			match k:
				Kind.FAST:
					var yaw := clampf(0.55 * 3.4 * cos(phase[j] + _time * 3.4) / maxf(speed[j], 0.1), -0.6, 0.6)
					_shape(b, size, size, size, yaw, true)
				Kind.JUMPER:
					var cycle := fmod(_time + phase[j], JUMP_CYCLE)
					if cycle > JUMP_CYCLE - JUMP_TIME:
						var leap := sin((cycle - (JUMP_CYCLE - JUMP_TIME)) / JUMP_TIME * PI)
						hop = size * 0.8 * leap
						_shape(b, size, size, size * (1.0 + 0.25 * leap), 0.0, true)
						_run(b, 0.2, true)
					else:
						# Крадётся: прижимается к земле.
						_shape(b, size, size * 0.85, size, 0.0, true)
						_run(b, 0.5, true)
				Kind.CHARGER:
					if z > CHARGE_Z:
						_shape(b, size, size * 0.8, size * 1.15, 0.0, false)
						_run(b, 1.8, false)
						glow = maxf(glow, 0.25 + 0.2 * absf(sin(_time * 18.0)))
					else:
						_shape(b, size, size, size, 0.0, false)
						_run(b, 1.0, false)
			_place(j, b, x, hop + lift[j], z, hop, glow, WITH_FILLERS[k])
		var cb := j * 12
		_carpet_buf[cb + 3] = x
		_carpet_buf[cb + 11] = z - size * 0.15
		var heat := burn[j]
		if heat > 0.05:
			# Пламя растёт, пока крыса горит; стоит на её спине.
			var f := flames * STRIDE
			flames += 1
			# У боссов пламя меньше их самих, чтобы модель было видно.
			var fs := minf(size, 1.4) * (0.7 + 0.6 * heat)
			_fire_buf[f] = fs
			_fire_buf[f + 3] = x
			_fire_buf[f + 5] = fs
			_fire_buf[f + 7] = (0.0 if k == Kind.BOSS else _body_buf[b + 7]) + size * 0.12
			_fire_buf[f + 10] = fs
			_fire_buf[f + 11] = z + size * 0.1
			_fire_buf[f + 16] = phase[j] * 7.0
			_fire_buf[f + 17] = heat
	_body.buffer = _body_buf
	_body.visible_instance_count = n
	_eyes.buffer = _eye_buf
	_eyes.visible_instance_count = n
	_fire.buffer = _fire_buf
	_fire.visible_instance_count = flames
	_fill.buffer = _fill_buf
	_fill.visible_instance_count = n
	_fill_eyes.buffer = _fill_eye_buf
	_fill_eyes.visible_instance_count = n
	_carpet.buffer = _carpet_buf
	_carpet.visible_instance_count = n
	_king.visible_instance_count = 1 if king_shown else 0
	if king_shown:
		_king.buffer = _king_buf
	_render_cultist()


## Положение, жар и свечение крысы в слоте b. Массовка стоит на высоте ground,
## даже если сама крыса на куче.
func _place(j: int, b: int, x: float, y: float, z: float, ground: float, glow: float, fill: bool) -> void:
	_body_buf[b + 3] = x
	_body_buf[b + 7] = y
	_body_buf[b + 11] = z
	_body_buf[b + 18] = burn[j]
	_body_buf[b + 19] = glow
	_eye_buf[b + 3] = x
	_eye_buf[b + 7] = y
	_eye_buf[b + 11] = z
	if fill:
		_fill_buf[b + 3] = x
		_fill_buf[b + 7] = ground
		_fill_buf[b + 11] = z
		_fill_buf[b + 18] = burn[j]
		_fill_buf[b + 19] = glow
		_fill_eye_buf[b + 3] = x
		_fill_eye_buf[b + 7] = ground
		_fill_eye_buf[b + 11] = z


## Король, матка или таран — своей моделью (MultiMesh на одного).
func _render_boss(j: int, size: float, glow: float) -> void:
	var run := 0.45
	var sy := size
	var yaw := 0.0
	if boss_type == 2:
		match ram_state:
			Ram.CHARGE:
				run = 2.2
				sy *= 0.85
			Ram.AIM:
				# Роет землю перед рывком.
				run = 1.4
			Ram.STUN:
				run = 0.0
				yaw = 0.25 * sin(_time * 9.0)
	var c := cos(yaw)
	var s := sin(yaw)
	_king_buf[0] = c * size
	_king_buf[1] = 0.0
	_king_buf[2] = s * size
	_king_buf[3] = px[j]
	_king_buf[4] = 0.0
	_king_buf[5] = sy
	_king_buf[6] = 0.0
	_king_buf[7] = 0.0
	_king_buf[8] = -s * size
	_king_buf[9] = 0.0
	_king_buf[10] = c * size
	_king_buf[11] = pz[j]
	var tint: Color = BOSS_TINT[boss_type]
	_king_buf[12] = tint.r
	_king_buf[13] = tint.g
	_king_buf[14] = tint.b
	_king_buf[15] = 1.0
	_king_buf[16] = phase[j]
	_king_buf[17] = run
	_king_buf[18] = burn[j]
	_king_buf[19] = glow


## Размер и поворот крысы в слоте b (тело и глаза; fill — и массовка).
## Нули матрицы (1, 4, 6, 9) никто не трогает — они так и остаются нулями.
func _shape(b: int, sx: float, sy: float, sz: float, yaw: float, fill: bool) -> void:
	var c := cos(yaw)
	var s := sin(yaw)
	var m0 := c * sx
	var m2 := s * sz
	var m8 := -s * sx
	var m10 := c * sz
	_body_buf[b] = m0
	_body_buf[b + 2] = m2
	_body_buf[b + 5] = sy
	_body_buf[b + 8] = m8
	_body_buf[b + 10] = m10
	_eye_buf[b] = m0
	_eye_buf[b + 2] = m2
	_eye_buf[b + 5] = sy
	_eye_buf[b + 8] = m8
	_eye_buf[b + 10] = m10
	if fill:
		_fill_buf[b] = m0
		_fill_buf[b + 2] = m2
		_fill_buf[b + 5] = sy
		_fill_buf[b + 8] = m8
		_fill_buf[b + 10] = m10
		_fill_eye_buf[b] = m0
		_fill_eye_buf[b + 2] = m2
		_fill_eye_buf[b + 5] = sy
		_fill_eye_buf[b + 8] = m8
		_fill_eye_buf[b + 10] = m10


## Темп бега лап в слоте b.
func _run(b: int, run: float, fill: bool) -> void:
	_body_buf[b + 17] = run
	_eye_buf[b + 17] = run
	if fill:
		_fill_buf[b + 17] = run
		_fill_eye_buf[b + 17] = run


## Постоянная часть записи крысы i в сетках (цвет, фаза, размер, подложка) —
## пишется один раз при появлении; каждый кадр render меняет только положение,
## жар и то, что у вида шевелится. Запись крысы i лежит в слоте i всех сеток,
## compact переносит её вместе с крысой.
func _write_static(i: int) -> void:
	var k := kind[i]
	var b := i * STRIDE
	var fill: bool = WITH_FILLERS[k]
	# Босса рисует своя модель: в общих сетках он нулевого размера.
	var size := 0.0 if k == Kind.BOSS else rat_size[i]
	_shape(b, size, size, size, 0.0, true)
	if not fill:
		for q in [0, 2, 5, 8, 10]:
			_fill_buf[b + q] = 0.0
			_fill_eye_buf[b + q] = 0.0
	# Обычные крысы крадутся (лапы медленнее): это мы едем на них, а не они бегут к нам.
	var run := 0.5 if k == Kind.SPAWNER else (0.6 if k == Kind.NORMAL else 1.0)
	var tint: Color = TINT[k]
	_body_buf[b + 12] = tint.r
	_body_buf[b + 13] = tint.g
	_body_buf[b + 14] = tint.b
	_body_buf[b + 15] = 1.0
	_body_buf[b + 16] = phase[i]
	_body_buf[b + 17] = run
	_body_buf[b + 18] = 0.0
	_body_buf[b + 19] = 0.0
	var eye: Color = EYE_COLORS[k]
	_eye_buf[b + 12] = eye.r
	_eye_buf[b + 13] = eye.g
	_eye_buf[b + 14] = eye.b
	_eye_buf[b + 15] = 1.0
	_eye_buf[b + 16] = phase[i]
	_eye_buf[b + 17] = run
	if fill:
		for q in range(12, 20):
			_fill_buf[b + q] = _body_buf[b + q]
		for q in range(12, 18):
			_fill_eye_buf[b + q] = _eye_buf[b + q]
	# Тёмная подложка под крысой (под культистом её нет).
	var carpet := rat_size[i]
	if k == Kind.BOSS:
		carpet = 0.0 if boss_type == 3 else BOSS_SCALE[boss_type]
	var cb := i * 12
	var cs := carpet * 1.7
	_carpet_buf[cb] = cs
	_carpet_buf[cb + 5] = 1.0
	_carpet_buf[cb + 7] = 0.02
	_carpet_buf[cb + 10] = cs * 1.3


## Переносит запись крысы в сетках из слота from в слот to.
func _move_slot(from: int, to: int) -> void:
	var fb := from * STRIDE
	var tb := to * STRIDE
	for q in STRIDE:
		_body_buf[tb + q] = _body_buf[fb + q]
		_eye_buf[tb + q] = _eye_buf[fb + q]
		_fill_buf[tb + q] = _fill_buf[fb + q]
		_fill_eye_buf[tb + q] = _fill_eye_buf[fb + q]
	fb = from * 12
	tb = to * 12
	for q in 12:
		_carpet_buf[tb + q] = _carpet_buf[fb + q]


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
