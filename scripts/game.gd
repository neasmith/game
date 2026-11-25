class_name Game
extends Node3D
## Главный узел: режимы, состояния игры, волны, события на дороге, монеты
## и связь всех систем.
##
## Толпа горожан тянет повозку с фонарём; луч фонаря — единственное оружие.
## Режимы:
##   «Три полосы» — слева панели роста, в центре крысы, справа ящики улучшений;
##   «Одна полоса» — крысы и ряды дверей идут по всей ширине дороги.
## Состояния: меню → забег → (пауза) → итоги → забег или меню.
## Сложность растёт волнами: волна длится balance.wave_length секунд, в конце
## каждой — передышка, каждая balance.boss_every-я кончается боссом.
## Путь: ночь — это сектор из четырёх этапов-районов, каждый кончается боссом
## своего района. После босса — развилка: двое ворот на дороге, на каждых
## район и его особенность (безопасная или рискованная с наградой); район в
## секторе не повторяется. Сожжён четвёртый босс — маяк зажжён, игрок выбирает
## проклятие следующей ночи (с наградой), и всё повторяется без конца.
## У районов свои узоры стай, предметы у дороги и палитра (небо, туман, свет).
## На дороге бывают события: туши с горами крыс, бочки с порохом, люки.
## Герой-фонарщик на повозке: +15% жара и «Вспышка» по кнопке.
## Перед забегом игрок выбирает линзу: она меняет форму луча.
## У волн есть характер: первые идут по плану, дальше — вперемешку.

enum State { MENU, PLAYING, PAUSED, OVER, PICK }
enum Phase { ACTIVE, CALM, BOSS }
enum Mode { LANES, ROAD }
## Узоры стай: волна приносит стаи одного рисунка.
enum Flavor { MIXED, SWARM, HEAVY, LINES, CHARGE, JUMP, BROOD, PINCER, WALL, ZIGZAG, SWEEP, AMBUSH, STAMPEDE }

const MODE_IDS := ["lanes", "road"]
const FLAVOR_NAMES := [
	"", "Swarm", "Fat ones", "Lines", "Rams", "Jumpers", "Brood", "Pincers", "The wall",
	"Zigzag", "Sweep", "Ambush", "Stampede",
]
## Узоры стай районов (по волне на узор). В первую ночь район приносит ровно
## свои три, чтобы игрок знакомился с ними по одному; дальше — наполовину свои,
## наполовину любые.
const DISTRICT_PATTERNS := [
	[Flavor.MIXED, Flavor.SWARM, Flavor.LINES],
	[Flavor.CHARGE, Flavor.BROOD, Flavor.ZIGZAG],
	[Flavor.JUMP, Flavor.AMBUSH, Flavor.PINCER],
	[Flavor.SWEEP, Flavor.HEAVY, Flavor.STAMPEDE],
]
## Цвет надписи района на воротах развилки.
const DISTRICT_COLORS := [Color(1.0, 0.8, 0.45), Color(1.0, 0.6, 0.3), Color(0.5, 0.9, 0.78), Color(1.0, 0.45, 0.5)]
## Особенности этапа (выбираются на развилке): id, название, правило, награда,
## рискованная ли. На каждой развилке одна безопасная и одна рискованная.
const TRAITS := [
	["quiet", "Quiet streets", "Packs are 20% smaller", "", false],
	["powder", "Powder stores", "Kegs on the road: light one to blow up the rats around it", "", false],
	["rich", "Rich quarter", "Doors come more often, packs are a bit bigger", "", false],
	["carrion", "Carrion", "Rats pile up on carcasses. Burn a heap before it reaches you", "gift", true],
	["sewers", "Sewers", "Rats burst out of manholes. Light a lid to seal it", "gift", true],
	["hungry", "Hungry rats", "Rats run 12% faster", "people", true],
]
const REWARD_SHORT := {"gift": "+gift", "people": "+people"}
const REWARD_TEXT := {"gift": "Reward: a second gift after the boss", "people": "Reward: reinforcements now"}
## Награды за выбор ночи: id, текст (%d — свечи).
## Люди в наградах — по числу с дверей, а не доля толпы: доля толпы растит
## толпу как снежный ком.
const NIGHT_REWARDS := [["people", "Reinforcements now"], ["candles", "+%d candles"], ["heat", "Beam heat ×1.12"]]
## Палитры районов: множитель неба (картинки, тумана и дымки вдали), оттенок
## окружения, рассеянный свет и луна. Проклятия кладут поверх свой цвет.
const PALETTES := [
	{"sky": Color(1.0, 1.0, 1.0), "world": Color(1.0, 1.0, 1.0), "ambient": Color(0.68, 0.71, 0.86), "moon": Color(0.6, 0.74, 1.0)},
	{"sky": Color(1.9, 0.85, 0.7), "world": Color(1.08, 0.97, 0.88), "ambient": Color(0.82, 0.7, 0.7), "moon": Color(1.0, 0.75, 0.55)},
	{"sky": Color(0.8, 1.15, 0.85), "world": Color(0.88, 1.0, 0.95), "ambient": Color(0.6, 0.78, 0.76), "moon": Color(0.6, 0.95, 0.85)},
	{"sky": Color(2.1, 0.62, 0.9), "world": Color(1.0, 0.9, 1.02), "ambient": Color(0.76, 0.62, 0.84), "moon": Color(0.9, 0.55, 0.85)},
]
const PALETTE_TIME := 2.5
## Развилка встаёт на дороге здесь, перед ней — ряд наград за босса.
const FORK_Z := -40.0
const FORK_REWARD_Z := -24.0
## События на дороге приходят примерно раз в столько секунд.
const EVENT_INTERVAL := 9.0
## Ритм района: первая волна реже и мельче, третья (перед боссом) — гуще.
const DISTRICT_PACE := [1.15, 1.0, 0.94]
const DISTRICT_SIZE := [0.85, 1.0, 1.1]
## После босса крысы дают передохнуть столько секунд.
const BREATHER := 3.5
## Дары после босса: игрок выбирает один из трёх. id, название, описание,
## особый ли. Обычные усиливают, их можно брать снова. Особые меняют сам способ
## игры и берутся один раз; два-три особых складываются в «сборку», и забеги
## перестают быть одинаковыми. В каждом выборе есть хотя бы один особый.
const BOONS := [
	["heat", "Blazing lens", "Beam heat ×1.35", false],
	["reach", "Long lens", "Beam reach +4 m", false],
	["width", "Wide lens", "Beam width +0.6 m", false],
	["people", "Reinforcements", "+35% people (at least 12)", false],
	["dread", "Dread light", "Rats in the beam move 30% slower", false],
	["kindling", "Kindling", "Doors light twice as fast", false],
	["wildfire", "Wildfire", "A rat that burns to death sets its neighbours on fire", true],
	["afterburn", "Slow burn", "Rats keep burning for 2 s after they leave the beam", true],
	["torches", "Torch wall", "Your torches burn every rat that comes close", true],
	["searing", "Searing reach", "The far end of the beam burns as hot as the near end", true],
	["blaze", "Crowd of fire", "Heat grows much faster with the size of the crowd", true],
	["bold", "Bold doors", "Good doors give ×1.6, but beam heat ×0.85", true],
	["kegs", "Powder monkey", "Powder kegs come far more often and blow up 40% wider", true],
	["iron", "Iron cart", "A boss that reaches you takes a quarter, not half. Rams take half as many", true],
	["steady", "Steady light", "In the beam, jumpers can't leap and chargers can't rush", true],
	["oil", "Lamp oil", "Flash lasts 3 s and recharges twice as fast", true],
	["bounty", "Bounty", "+50% candles from this run", true],
]
## Обычный дар нельзя взять снова раньше, чем через столько боссов.
const GIFT_COOLDOWN := 2
## Каждая ночь: дорога и крысы быстрее на столько, луч уже на столько (не уже NARROW_MIN).
const NIGHT_PACE := 0.06
const NIGHT_NARROW := 0.07
const NARROW_MIN := 0.7
## Проклятия ночей: после каждого маяка начинается новая ночь и добавляется
## одно проклятие (id, название, описание). Они копятся.
## Проклятие игрок выбирает сам (из трёх, у каждого своя награда).
const CURSES := [
	["swift", "Blood moon", "Rats run 15% faster"],
	["swarm", "Swarming", "Packs are 25% bigger"],
	["fog", "Thick fog", "You see less of the road"],
	["sparse", "Dark streets", "Doors come less often"],
	["armoured", "Iron rats", "Fat rats join the packs"],
	["restless", "Restless dead", "Rams and jumpers join the packs"],
	["carrion", "Carrion night", "Carcasses everywhere: rats pile up on them"],
	["sewers", "Overflowing sewers", "Manholes open in every district"],
]

## Локации пути и их боссы: название, подзаголовок при появлении.
const LOCATIONS := ["The Outskirts", "The Market", "The Graveyard", "The Cathedral"]
const BOSS_INFO := [
	["THE RAT KING", "Don't let him reach you"],
	["THE BROOD MOTHER", "Burn her before the brood swarms you"],
	["THE GRAVEBREAKER", "When the road glows red, step aside"],
	["THE PLAGUE CULTIST", "Near him the light fails"],
]
## Линзы: id, название, описание, множители жара, длины, ширины луча.
## У каждой своя роль: фокус достаёт далеко, но узкий и холоднее; широкая
## держит всю дорогу и жжёт сильнее, но коротко; обычная — середина.
const LENSES := [
	["clear", "Clear lens", "Balanced beam", 1.0, 1.0, 1.0],
	["wide", "Wide lens", "Short and wide, burns hotter up close", 1.25, 0.65, 1.6],
	["focus", "Focus lens", "Long and narrow, a little cooler", 0.85, 1.45, 0.55],
]
## Герой: прибавка к жару; «Вспышка» — столько секунд луч на всю дорогу, жарче
## в FLASH_HEAT раз; перезарядка.
const HERO_HEAT := 1.15
const FLASH_TIME := 2.0
const FLASH_HEAT := 1.5
const FLASH_COOLDOWN := 20.0

## Полный свайп по экрану сдвигает толпу примерно на ширину дороги.
const DRAG_SENSITIVITY := 0.0075
const KEY_SPEED := 9.0
## Камера ниже и ближе к горизонту: верхняя треть экрана — небо.
const CAMERA_BASE := Vector3(0.0, 5.4, 6.2)
const CAMERA_TARGET := Vector3(0.0, 0.6, 0.5)
## Черта рекорда появляется на дороге за столько метров до него.
const RECORD_AHEAD := 70.0

@export var balance_lanes: Balance
@export var balance_road: Balance

## Баланс текущего режима.
var balance: Balance
var mode: int = Mode.LANES

## Бот ставит true: без сохранений, звука, вибрации и замедления.
var bot_mode := false
## Бот задаёт уровень всех улучшений магазина; -1 — брать из сохранения.
var bot_meta_level := -1
## Режим при запуске; -1 — последний выбранный игроком.
var start_mode := -1

var rng := RandomNumberGenerator.new()
var state := State.MENU
var save: SaveData

var level := 0
var phase := Phase.ACTIVE
var phase_time := 0.0
var flavor: int = Flavor.MIXED
var elapsed := 0.0
var distance := 0.0
var kills := 0
var bosses := 0
var max_squad := 0
var upgrades_taken := 0
## Сколько людей забрали дошедшие крысы (и по видам крыс — для бота).
var lost := 0
var lost_by_kind := {}
var coins_earned := 0
## Дары этого забега.
var fear_bonus := 1.0
var light_bonus := 1.0
var _boons: Array = []
## Маяк зажжён в этом забеге (все четыре босса сожжены).
var beacon_lit := false
## Ночь пути: после каждого маяка — новая, с новым проклятием.
var night := 1
var beacons := 0
var curses: Array[String] = []
## Взятые дары (особые второй раз не предлагаются).
var boons_taken: Array[String] = []
## Множители от даров, проклятий ночи и особенности этапа.
var door_bonus := 1.0
var enemy_speed_mult := 1.0
var pack_mult := 1.0
var door_interval_mult := 1.0
var _night_speed := 1.0
var _night_pack := 1.0
var _night_doors := 1.0
var _stage_speed := 1.0
var _stage_pack := 1.0
var _stage_doors := 1.0
## Район этапа, пройденные районы сектора и особенность этапа.
var district := 0
var route: Array[int] = []
var stage_trait := ""
## Развилка впереди: варианты [район, особенность]; пока её не проехали,
## следующая волна не начинается.
var _fork: Array = []
var _fork_pending := false
## Сколько ещё даров дать после босса (награда рискованного этапа).
var _extra_gift := 0
## Свечи сверх обычных (награды за выбор ночи).
var bonus_coins := 0
## Что сейчас выбирают на экране даров: "gift" или "night".
var _pick := "gift"
var _beacon_now := false
## Следующая развилка — перекрёсток ночи (три ветки: проклятие и награда).
var _night_fork := false
var _event_timer := 0.0
## Дары: когда какой обычный дар брали (номер босса), что дают особые.
var _gift_taken_at := {}
var keg_bonus := false
var boss_share := 0.5
var ram_share := 0.45
var ram_mult := 1.0
var flash_time := FLASH_TIME
var flash_cd := FLASH_COOLDOWN
var coin_mult := 1.0
## Скорость дороги растёт с ночами.
var world_pace := 1.0
## Палитра: откуда и куда переходим, сколько прошло (0–1).
var _palette_from := {}
var _palette_to := {}
var _palette_t := 1.0
var _palette_now := {}
## Отложенные появления стай: [секунд осталось, Callable].
var _later: Array = []
var _after_boss := false
var _fog_begin := 12.0
var _fog_end := 64.0
## «Вспышка»: сколько ещё длится и сколько до готовности.
var flash_left := 0.0
var flash_cooldown := 0.0
## Выбранная линза (номер в LENSES).
var lens := 0

var _group_timer := 0.0
var _group_count := 0
var _side_timer := 0.0
var _side_turn := 0
var _crates_spawned := 0
var _door_timer := 0.0
var _over_time := 0.0
var _slowmo_until := 0
var _record_before := 0
var _record_passed := false
var _record_marker: Node3D
var _tutorial := false
var _tutorial_stage := 0
var _tutorial_hint_time := 0.0
var _moved := 0.0
var _zoom := 1.0
var _half_v := 0.7

@onready var camera: Camera3D = $Camera
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var moon: DirectionalLight3D = $Moon
var squad: Squad
var beam: Beam
var enemies: Enemies
var lanes: Lanes
var doors: Doors
var events: RoadEvents
var fork: ForkRoad
var scenery: Scenery
var effects: Effects
var sound: Sound
var ui: GameUI


func _ready() -> void:
	if balance_lanes == null:
		balance_lanes = Balance.new()
	if balance_road == null:
		balance_road = Balance.new()
	balance = balance_lanes
	save = SaveData.new() if bot_mode else SaveData.load_or_new()

	scenery = Scenery.new()
	add_child(scenery)
	scenery.setup()
	scenery.on_lamp_lit = _on_lamp_lit
	lanes = Lanes.new()
	add_child(lanes)
	lanes.setup(self, balance)
	doors = Doors.new()
	add_child(doors)
	doors.setup(self, balance)
	enemies = Enemies.new()
	add_child(enemies)
	enemies.setup(self, balance)
	squad = Squad.new()
	add_child(squad)
	squad.setup(self, balance)
	beam = Beam.new()
	add_child(beam)
	beam.setup()
	events = RoadEvents.new()
	add_child(events)
	events.setup(self)
	fork = ForkRoad.new()
	add_child(fork)
	fork.setup(self)
	effects = Effects.new()
	add_child(effects)
	effects.setup(camera)
	Toon.add_outline(camera)
	if world_env and world_env.environment:
		_fog_begin = world_env.environment.fog_depth_begin
		_fog_end = world_env.environment.fog_depth_end
	_build_record_marker()

	sound = Sound.new()
	add_child(sound)
	sound.setup()
	sound.set_enabled(save.sound and not bot_mode)

	ui = GameUI.new()
	add_child(ui)
	ui.setup()
	ui.set_toggles(save.sound, save.vibration)
	ui.start_requested.connect(_on_start)
	ui.pause_requested.connect(pause)
	ui.resume_requested.connect(resume)
	ui.restart_requested.connect(_on_restart)
	ui.menu_requested.connect(_on_menu)
	ui.sound_toggled.connect(_on_sound_toggled)
	ui.vibration_toggled.connect(_on_vibration_toggled)
	ui.mode_selected.connect(_on_mode_selected)
	ui.purchase_requested.connect(_on_purchase)
	ui.boon_chosen.connect(_on_boon_chosen)
	ui.lens_chosen.connect(_on_lens_chosen)
	ui.flash_requested.connect(use_flash)
	ui.shop_opened.connect(_click)
	for i in LENSES.size():
		if LENSES[i][0] == save.lens:
			lens = i

	sound.start_music()
	get_viewport().size_changed.connect(_on_resize)
	if start_mode < 0:
		start_mode = Mode.ROAD if save.mode == "road" else Mode.LANES
	set_mode(start_mode)
	_on_resize()
	enter_menu()


# ---------- режимы ----------

func set_mode(value: int) -> void:
	mode = value
	balance = balance_lanes if mode == Mode.LANES else balance_road
	var with_lanes := mode == Mode.LANES
	Geo.set_lanes(with_lanes)
	scenery.set_lanes(with_lanes)
	lanes.visible = with_lanes
	doors.visible = not with_lanes
	lanes.balance = balance
	doors.balance = balance
	enemies.balance = balance
	squad.balance = balance
	squad.configure(balance.crowd_half_width, balance.crowd_visible)
	squad.reset(_start_count())


func mode_id() -> String:
	return MODE_IDS[mode]


func _meta_level(item_id: String) -> int:
	if bot_mode:
		return maxi(bot_meta_level, 0)
	return save.level(item_id)


func _start_count() -> int:
	return balance.start_count + Meta.squad_bonus(_meta_level("squad"))


func _apply_meta() -> void:
	squad.perm_reach = Meta.reach_mult(_meta_level("fire"))
	squad.perm_heat = Meta.heat_mult(_meta_level("damage"))


# ---------- камера ----------

func _on_resize() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x <= 0.0:
		return
	_half_v = atan(tan(deg_to_rad(camera.fov * 0.5)) * size.y / size.x)
	_update_camera(0.0, true)


## Наклон камеры подбирается под пропорции экрана: на любом телефоне передний
## край толпы стоит примерно на 74% высоты. Когда толпа растёт, камера отъезжает
## назад и вверх по той же линии, чтобы толпа помещалась целиком.
func _update_camera(dt: float, instant := false) -> void:
	var want := 1.0 + 0.16 * maxf(0.0, squad.depth_now - 3.6) + 0.12 * maxf(0.0, squad.half_width_now - 1.9)
	want = clampf(want, 1.0, 1.55)
	_zoom = want if instant else move_toward(_zoom, want, dt * 0.35)
	camera.position = CAMERA_TARGET + (CAMERA_BASE - CAMERA_TARGET) * _zoom
	var to_target := CAMERA_TARGET - camera.position
	var below := atan2(-to_target.y, -to_target.z)
	var offset := atan(0.48 * tan(_half_v))
	camera.rotation = Vector3(-(below - offset), 0.0, 0.0)


# ---------- состояния ----------

func enter_menu() -> void:
	state = State.MENU
	Engine.time_scale = 1.0
	_clear_world()
	_apply_meta()
	squad.reset(_start_count())
	squad.running = false
	squad.set_label_visible(false)
	scenery.show_menu()
	_set_palette(_palette_for(0, false), true)
	ui.show_menu(_menu_info())
	sound.set_muffled(true)


func _menu_info() -> Dictionary:
	return {"mode": mode, "best": save.best[mode_id()], "coins": save.coins, "save": save, "lenses": LENSES, "lens": lens}


func start_run(seed_value := -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	Engine.time_scale = 1.0
	_clear_world()
	_apply_meta()
	squad.reset(_start_count())
	squad.running = true
	squad.set_label_visible(true)
	level = 0
	phase = Phase.ACTIVE
	phase_time = 0.0
	district = 0
	route = [0]
	stage_trait = ""
	_fork_pending = false
	_extra_gift = 0
	bonus_coins = 0
	_pick = "gift"
	_beacon_now = false
	_night_fork = false
	_event_timer = 14.0
	_gift_taken_at.clear()
	keg_bonus = false
	boss_share = 0.5
	ram_share = 0.45
	ram_mult = 1.0
	flash_time = FLASH_TIME
	flash_cd = FLASH_COOLDOWN
	coin_mult = 1.0
	world_pace = 1.0
	squad.narrow = 1.0
	night = 1
	flavor = _wave_flavor(0)
	elapsed = 0.0
	distance = 0.0
	kills = 0
	bosses = 0
	max_squad = squad.count
	upgrades_taken = 0
	lost = 0
	lost_by_kind.clear()
	fear_bonus = 1.0
	light_bonus = 1.0
	beacon_lit = false
	night = 1
	beacons = 0
	curses.clear()
	boons_taken.clear()
	door_bonus = 1.0
	_night_speed = 1.0
	_night_pack = 1.0
	_night_doors = 1.0
	_stage_speed = 1.0
	_stage_pack = 1.0
	_stage_doors = 1.0
	_apply_mods()
	_later.clear()
	_after_boss = false
	beam.far_heat = Beam.FAR_HEAT
	_set_fog(false)
	flash_left = 0.0
	flash_cooldown = 0.0
	enemies.boss_type = 0
	_apply_lens()
	coins_earned = 0
	_group_timer = 1.6
	_group_count = 0
	_side_timer = 2.2
	_side_turn = 0
	_crates_spawned = 0
	_door_timer = 1.5
	_moved = 0.0
	_record_before = save.best[mode_id()]
	_record_passed = false
	_record_marker.visible = false
	scenery.district = 0
	scenery.start_run(_record_before)
	_set_palette(_palette_for(0, false), true)
	state = State.PLAYING
	ui.show_hud(_record_before)
	ui.set_width_available(balance.width_max_level > 0)
	ui.banner(LOCATIONS[0], "Wave 1 · " + FLAVOR_NAMES[flavor] if FLAVOR_NAMES[flavor] != "" else "Wave 1", Color.WHITE, 1.4)
	ui.set_location(_location_text())
	sound.set_muffled(false)
	_tutorial = not save.tutorial[mode_id()] and not bot_mode
	_tutorial_stage = 0
	if _tutorial:
		_show_hint("Drag left and right: the crowd follows, the lantern burns what it lights")


func pause() -> void:
	if state != State.PLAYING:
		return
	_click()
	state = State.PAUSED
	Engine.time_scale = 1.0
	squad.running = false
	squad.set_label_visible(false)
	ui.show_pause()
	sound.set_muffled(true)


func resume() -> void:
	if state != State.PAUSED:
		return
	_click()
	state = State.PLAYING
	squad.running = true
	squad.set_label_visible(true)
	ui.hide_pause()
	sound.set_muffled(false)


func _game_over() -> void:
	state = State.OVER
	_over_time = 0.0
	Engine.time_scale = 1.0
	squad.running = false
	var meters := int(distance)
	var record := meters > _record_before
	coins_earned = roundi(Meta.coins_for(balance, distance, bosses, _meta_level("income")) * coin_mult) + bonus_coins
	if not bot_mode:
		save.runs += 1
		save.total_kills += kills
		if record:
			save.best[mode_id()] = meters
		save.best_kills = maxi(save.best_kills, kills)
		save.coins += coins_earned
		if _tutorial and elapsed > 30.0:
			save.tutorial[mode_id()] = true
		save.save()
	sound.play("record" if record else "game_over")
	sound.set_muffled(true)
	_vibrate(120)
	effects.shake(0.5)
	var data := {
		"distance": meters, "best": maxi(save.best[mode_id()], meters), "record": record and _record_before > 0,
		"kills": kills, "bosses": bosses, "max_squad": max_squad, "upgrades": upgrades_taken, "beacon": beacon_lit,
		"beacons": beacons,
		"coins": coins_earned, "total_coins": save.coins,
	}
	get_tree().create_timer(0.9, true, false, true).timeout.connect(_show_results.bind(data))


func _show_results(data: Dictionary) -> void:
	if state == State.OVER:
		squad.set_label_visible(false)
		ui.show_game_over(data)


func _clear_world() -> void:
	enemies.reset()
	events.reset()
	if fork:
		fork.reset()
	if ui:
		ui.hide_fork()
	lanes.reset()
	doors.reset()
	effects.reset()


# ---------- главный цикл ----------

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if Engine.time_scale < 1.0 and Time.get_ticks_msec() > _slowmo_until:
		Engine.time_scale = 1.0
	match state:
		State.MENU:
			scenery.process(dt, 2.0)
			squad.animate(dt)
			beam.update_from(squad)
			beam.render(dt, true)
			effects.process(dt, 2.0)
		State.PLAYING:
			_keyboard(dt)
			_step(dt)
		State.PAUSED, State.PICK:
			squad.animate(0.0)
		State.OVER:
			_over_time += dt
			var slow := balance.world_speed * maxf(0.0, 1.0 - _over_time)
			scenery.process(dt, slow)
			enemies.render(dt)
			squad.animate(dt)
			beam.render(dt, false)
			effects.process(dt, slow)
	_update_palette(dt)
	_update_camera(dt)


func _step(dt: float) -> void:
	elapsed += dt
	var speed := balance.world_speed_at(level) * world_pace
	distance += speed * dt
	_director(dt)

	squad.animate(dt)
	_hero_step(dt)
	beam.update_from(squad)
	beam.set_flash(flash_left / FLASH_TIME if flash_left > 0.0 else 0.0)
	var beam_on := squad.count > 0
	if mode == Mode.ROAD:
		fork.process(dt, speed)
		events.process(dt, speed, beam, beam_on)
	enemies.process(dt, beam, beam_on)
	if mode == Mode.LANES:
		if beam_on:
			lanes.apply_beam(beam, dt)
		lanes.process(dt, speed, squad.position.x)
	else:
		if beam_on:
			doors.apply_beam(beam, dt)
		doors.process(dt, speed)
	enemies.compact()
	enemies.render(dt)
	beam.render(dt, beam_on)
	if enemies.burning > 0:
		sound.play("sizzle", rng.randf_range(0.9, 1.1), minf(0.0, -9.0 + 3.0 * log(float(enemies.burning)) / log(2.0)))
	scenery.process(dt, speed)
	effects.process(dt, speed)
	_update_record_marker()

	max_squad = maxi(max_squad, squad.count)
	ui.set_distance(int(distance))
	if enemies.boss >= 0:
		ui.set_boss(true, enemies.hp[enemies.boss] / enemies.max_hp[enemies.boss])
	if _tutorial:
		_tutorial_step(dt)
	if squad.count <= 0 and state == State.PLAYING:
		_game_over()


# ---------- волны ----------

func _director(dt: float) -> void:
	phase_time += dt
	_run_later(dt)
	match phase:
		Phase.ACTIVE:
			var active := balance.wave_length - balance.calm_length
			_group_timer -= dt
			if _group_timer <= 0.0:
				if _door_gap_blocked():
					# Группа пришла бы сразу за дверями — чуть подождём.
					_group_timer = 0.25
				else:
					# К концу волны враги идут чаще; первая волна района реже, третья гуще.
					var intensity := 1.0 + 0.5 * phase_time / active
					_group_timer = balance.group_interval_at(level) * DISTRICT_PACE[_district_wave()] / intensity
					_spawn_group()
			if phase_time >= active:
				if (level + 1) % balance.boss_every == 0:
					_start_boss()
				else:
					_set_phase(Phase.CALM)
		Phase.CALM:
			# Пока развилку не проехали, следующая волна ждёт.
			if phase_time >= balance.calm_length and not _fork_pending:
				_next_wave()
		Phase.BOSS:
			_group_timer -= dt
			if _group_timer <= 0.0:
				_boss_escort()
			if enemies.boss < 0 and phase_time > 1.0:
				ui.set_boss(false)
				_set_phase(Phase.CALM)
	if mode == Mode.LANES:
		_side_events(dt)
	elif not _fork_pending:
		_door_events(dt)
		_road_events(dt)


## Отложенные стаи (зигзаг, засада): выпускаются, когда подходит их время.
func _run_later(dt: float) -> void:
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= dt
		if _later[i][0] <= 0.0:
			var call: Callable = _later[i][1]
			_later.remove_at(i)
			call.call()


## Какая по счёту волна в районе: 0, 1 или 2 (третья кончается боссом).
func _district_wave() -> int:
	return clampi(level % balance.boss_every, 0, DISTRICT_PACE.size() - 1)


## В «одной полосе» крысы не идут сразу за рядом дверей: после дверей толпе
## нужно мгновение, чтобы собраться. Считаем, когда дошла бы стая, выпущенная
## сейчас (в луче она медленнее), и сравниваем с ближайшими рядами.
func _door_gap_blocked() -> bool:
	if mode != Mode.ROAD:
		return false
	var world := balance.world_speed_at(level)
	var v := balance.enemy_speed_at(level) * enemy_speed_mult
	var lit := squad.reach()
	var arrive := (-Geo.SPAWN_Z - lit) / v + lit / (v * Enemies.FEAR[Enemies.Kind.NORMAL])
	for row in doors.rows:
		if row.crossed:
			continue
		var door_arrive: float = -row.node.position.z / world
		if arrive > door_arrive - 0.6 and arrive < door_arrive + 1.8:
			return true
	return false


func _set_phase(value: Phase) -> void:
	phase = value
	phase_time = 0.0


func _next_wave() -> void:
	level += 1
	_set_phase(Phase.ACTIVE)
	# После босса — передышка: крысы приходят не сразу.
	_group_timer = BREATHER if _after_boss else 0.8
	_after_boss = false
	_group_count = 0
	flavor = _wave_flavor(level)
	ui.banner("Wave %d" % (level + 1), FLAVOR_NAMES[flavor])
	sound.play("wave")


func _wave_flavor(wave: int) -> int:
	var plan: Array = DISTRICT_PATTERNS[district]
	if night == 1:
		return plan[clampi(wave % balance.boss_every, 0, plan.size() - 1)]
	var options: Array[int] = []
	if rng.randf() < 0.5:
		for f in plan:
			if f != flavor:
				options.append(f)
	else:
		for f in Flavor.values():
			if f != flavor:
				options.append(f)
	return options[rng.randi_range(0, options.size() - 1)]


## Босс в конце этапа — босс его района.
func _boss_type() -> int:
	return district


func _location_text() -> String:
	var stage := route.size() if mode == Mode.ROAD else bosses % LOCATIONS.size() + 1
	var text := "%s · %d/%d" % [LOCATIONS[district], stage, LOCATIONS.size()]
	if night > 1:
		text = "Night %d · %s" % [night, text]
	return text


func _start_boss() -> void:
	_set_phase(Phase.BOSS)
	_group_timer = 3.0
	var t := _boss_type()
	enemies.boss_type = t
	enemies.spawn(Enemies.Kind.BOSS, 0.0, Geo.SPAWN_Z - 4.0, level, 1.0, squad.heat() * balance.boss_heat_seconds * Enemies.BOSS_HP[t])
	ui.banner(BOSS_INFO[t][0] + "!", BOSS_INFO[t][1], Style.BAD, 1.8)
	ui.set_boss(true, 1.0, BOSS_INFO[t][0])
	sound.play("boss_warn")
	effects.shake(0.25)
	_vibrate(60)


## Свита босса — у каждого своя.
func _boss_escort() -> void:
	var half := Geo.field_half - 0.4
	match enemies.boss_type:
		0:
			# Пока жгут короля, стаи обходят с боков.
			_group_timer = 3.0
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			_blob(side * (half - 0.3), 3 + level / 2, Enemies.Kind.NORMAL, 0.2)
		1:
			# Матка рожает сама.
			_group_timer = 99.0
		2:
			# Пока таран бегает туда-сюда, по краям подтягиваются мелкие стайки.
			_group_timer = 4.2
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			_blob(side * rng.randf_range(0.5, 1.0) * half, 2 + level / 3, Enemies.Kind.FAST, 0.0)
		3:
			# Культист ведёт стаю под своей защитой.
			_group_timer = 3.2
			if enemies.boss >= 0:
				_blob(enemies.px[enemies.boss], 3 + level / 2, Enemies.Kind.NORMAL, 0.0)


func _spawn_group() -> void:
	_group_count += 1
	var size := maxi(2, roundi(balance.group_size_at(level) * DISTRICT_SIZE[_district_wave()] * pack_mult))
	var half := Geo.field_half - 0.4
	# В первой волне стаи идут ближе к середине, пока игрок учится вести луч.
	if level == 0:
		half *= 0.7
	# На широкой дороге шеренги длиннее.
	var wide := Geo.field_half / Geo.WALL_X
	var center := 0.0
	match flavor:
		Flavor.SWARM:
			center = rng.randf_range(-half, half)
			_blob(center, size + 3, Enemies.Kind.FAST, 0.0)
		Flavor.HEAVY:
			enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-half + 0.6, half - 0.6), Geo.SPAWN_Z, level)
			if level >= 5 and rng.randf() < 0.4:
				enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-half + 0.6, half - 0.6), Geo.SPAWN_Z - 2.5, level)
			center = rng.randf_range(-half, half)
			_blob(center, size / 2, Enemies.Kind.NORMAL, 0.0)
		Flavor.LINES:
			_rows(1 + size / 8, roundi(8 * wide), Enemies.Kind.NORMAL)
		Flavor.CHARGE:
			# Особых крыс немного: каждая опасна сама по себе, их число не растёт со стаей.
			var chargers := 1 + mini(size / 12, 3)
			for i in chargers:
				enemies.spawn(Enemies.Kind.CHARGER, rng.randf_range(-half, half), Geo.SPAWN_Z - i * 1.5, level)
			center = rng.randf_range(-half, half)
			_blob(center, size / 2, Enemies.Kind.NORMAL, 0.1)
		Flavor.JUMP:
			for i in 2 + mini(size / 6, 6):
				enemies.spawn(Enemies.Kind.JUMPER, rng.randf_range(-half, half), Geo.SPAWN_Z - rng.randf_range(0.0, 3.0), level)
			center = rng.randf_range(-half, half)
			_blob(center, size / 2, Enemies.Kind.NORMAL, 0.0)
		Flavor.BROOD:
			if _group_count % 3 == 1:
				enemies.spawn(Enemies.Kind.SPAWNER, rng.randf_range(-half + 0.7, half - 0.7), Geo.SPAWN_Z, level)
			else:
				center = rng.randf_range(-half, half)
				_blob(center, roundi(size * 0.8), Enemies.Kind.NORMAL, 0.2)
		Flavor.PINCER:
			var side := maxi(2, size / 2 + 1)
			_blob(-half + 0.6, side, Enemies.Kind.NORMAL, 0.2)
			_blob(half - 0.6, side, Enemies.Kind.NORMAL, 0.2)
		Flavor.WALL:
			if _group_count % 2 == 1:
				_rows(2 + size / 6, roundi(9 * wide), Enemies.Kind.NORMAL)
				if level >= 4 and rng.randf() < 0.5:
					enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-1.0, 1.0), Geo.SPAWN_Z - 3.0, level)
		Flavor.ZIGZAG:
			# Три стайки по очереди то слева, то справа: луч приходится водить.
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var part := maxi(3, size / 4)
			for i in 3:
				var x := side * (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(0.45, 0.9) * half
				_later.append([i * 0.7, _blob.bind(x, part, Enemies.Kind.NORMAL, 0.15)])
		Flavor.SWEEP:
			# Косая шеренга через всю дорогу: ближний край приходит первым.
			_sweep(half, maxi(8, mini(size, 42)))
		Flavor.AMBUSH:
			# Каждая третья стайка выскакивает из-за стенки ближе обычного; за
			# мгновение до этого над стенкой взлетает пыль.
			if _group_count % 3 == 1:
				_ambush(-1.0 if rng.randf() < 0.5 else 1.0, maxi(4, size / 3))
			else:
				center = rng.randf_range(-half, half)
				_blob(center, size, Enemies.Kind.NORMAL, 0.15)
		Flavor.STAMPEDE:
			# Широкая лавина быстрых: каждая слабая, но их много и они быстрые.
			_rows(2 + size / 14, roundi(9 * wide), Enemies.Kind.FAST)
		_:
			var roll := rng.randf()
			var fast_share := minf(0.3, 0.06 * level)
			if roll < 0.6 or level == 0:
				# Часть стай идёт вдоль края дороги: узкий луч приходится водить.
				center = rng.randf_range(-half, half)
				if level >= 1 and rng.randf() < 0.35:
					center = (half - 0.4) * (-1.0 if rng.randf() < 0.5 else 1.0)
				_blob(center, size, Enemies.Kind.NORMAL, fast_share)
			elif roll < 0.8:
				_rows(1 + size / 10, mini(size + 2, roundi(8 * wide)), Enemies.Kind.NORMAL)
			else:
				center = rng.randf_range(-half, half)
				_column(center, size)
			if level >= 2 and rng.randf() < minf(0.6, 0.1 * (level - 1)):
				enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-half + 0.6, half - 0.6), Geo.SPAWN_Z - 2.0, level)
			if level >= 3 and rng.randf() < 0.25:
				var extra := Enemies.Kind.CHARGER if rng.randf() < 0.5 else Enemies.Kind.JUMPER
				enemies.spawn(extra, rng.randf_range(-half, half), Geo.SPAWN_Z - 1.0, level)
	# Больших крыс со временем всё больше: каждую надо держать в луче.
	if flavor != Flavor.MIXED and level >= 4 and rng.randf() < minf(0.4, 0.05 * (level - 3)):
		enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-half + 0.6, half - 0.6), Geo.SPAWN_Z - 3.0, level)
	# Чем дальше, тем чаще сразу за стаей идёт вторая — с другой стороны дороги.
	if mode == Mode.ROAD and rng.randf() < _second_pack_chance():
		var other := -signf(center if absf(center) > 0.3 else squad.cart_x + rng.randf_range(-0.5, 0.5))
		if other == 0.0:
			other = 1.0
		_later.append([0.7, _blob.bind(other * rng.randf_range(0.45, 1.0) * half, maxi(3, size / 2), Enemies.Kind.NORMAL, 0.15)])
	# Проклятия ночей.
	if curses.has("armoured") and rng.randf() < 0.5:
		enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-half + 0.6, half - 0.6), Geo.SPAWN_Z - 2.5, level)
	if curses.has("restless") and rng.randf() < 0.6:
		var extra := Enemies.Kind.CHARGER if rng.randf() < 0.5 else Enemies.Kind.JUMPER
		enemies.spawn(extra, rng.randf_range(-half, half), Geo.SPAWN_Z - 1.5, level)


## Как часто к стае добавляется вторая: с середины первой ночи понемногу,
## после неё — всё чаще. Сложность растёт тем, сколько угроз сразу, а не жизнью крыс.
func _second_pack_chance() -> float:
	if level < 6:
		return 0.0
	if level <= balance.hp_knee:
		return 0.06 * (level - 5)
	return minf(0.85, 0.4 + 0.04 * (level - balance.hp_knee))


## Стая: крысы плотной кучей по «спирали подсолнуха» (так они не налезают
## друг на друга), часть — быстрые.
func _blob(center: float, count: int, kind: int, fast_share: float, z0 := Geo.SPAWN_Z) -> void:
	# Плотно, с нахлёстом: крысы лезут друг на друга и стая выглядит кучей.
	var s: float = 0.2 * Enemies.SCALE[kind]
	var radius := s * sqrt(float(count))
	for i in count:
		var k := kind
		if kind == Enemies.Kind.NORMAL and rng.randf() < fast_share:
			k = Enemies.Kind.FAST
		var r := s * sqrt(i + 0.5)
		var a := i * 2.39996323
		var x := center + r * cos(a) + rng.randf_range(-0.05, 0.05)
		var z := z0 - radius + r * sin(a) * 1.2
		enemies.spawn(k, x, z, level)


## Шеренги поперёк дороги, одна за другой. Сначала они уже луча, с волнами
## расходятся на всю ширину — тогда нужен широкий луч или быстрые руки.
func _rows(lines: int, per_line: int, kind: int) -> void:
	var half := minf(Geo.field_half - 0.35, 1.1 + 0.3 * level)
	per_line = maxi(3, mini(per_line, roundi(half * 2.0 / 0.5)))
	for line in lines:
		var shift := 0.5 * (line % 2) / maxf(per_line - 1, 1)
		for i in per_line:
			var t := 0.5 if per_line == 1 else clampf(float(i) / (per_line - 1) + shift * 0.5, 0.0, 1.0)
			enemies.spawn(kind, lerpf(-half, half, t), Geo.SPAWN_Z - line * 1.3 - rng.randf_range(0.0, 0.25), level)


## Колонна гуськом.
func _column(x: float, count: int) -> void:
	for i in count:
		enemies.spawn(Enemies.Kind.NORMAL, x + rng.randf_range(-0.12, 0.12), Geo.SPAWN_Z - i * 1.15, level)


## Косая шеренга: от одного края дороги (ближе) к другому (дальше).
func _sweep(half: float, count: int) -> void:
	var dir := -1.0 if rng.randf() < 0.5 else 1.0
	for i in count:
		var t := float(i) / maxf(count - 1, 1)
		var x := dir * lerpf(-half, half, t) + rng.randf_range(-0.1, 0.1)
		enemies.spawn(Enemies.Kind.NORMAL, x, Geo.SPAWN_Z - t * 10.0 - rng.randf_range(0.0, 0.4), level)


## Засада: пыль над стенкой, а через мгновение оттуда выскакивает стайка.
const AMBUSH_Z := -28.0
const AMBUSH_WARN := 1.1

func _ambush(side: float, count: int) -> void:
	var x := side * (Geo.field_half - 0.5)
	var warn := Vector3(side * (Geo.ROAD_HALF + 0.2), 0.7, AMBUSH_Z)
	effects.burst(warn, Color(0.42, 0.38, 0.36), 26, 3.2, 0.14, 4.0, AMBUSH_WARN)
	sound.play("squeak", 0.7)
	_later.append([AMBUSH_WARN, _blob.bind(x, count, Enemies.Kind.NORMAL, 0.25, AMBUSH_Z)])


# ---------- три полосы: панели и ящики ----------

func _side_events(dt: float) -> void:
	_side_timer -= dt
	if _side_timer > 0.0:
		return
	_side_timer = balance.side_event_interval * rng.randf_range(0.85, 1.2)
	# Иногда панель и ящик приходят одновременно — придётся выбирать.
	var both := level >= 1 and rng.randf() < 0.22
	var gate_turn := _side_turn % 2 == 0
	_side_turn += 1
	if both or gate_turn:
		lanes.spawn_gate(level)
	if both or not gate_turn:
		var reward := Lanes.Reward.HEAT if _crates_spawned == 0 else _pick_reward()
		lanes.spawn_crate(level, reward)
		_crates_spawned += 1


func _pick_reward() -> int:
	var options: Array[int] = []
	var weights: Array[float] = []
	if squad.reach_level < balance.reach_max_level:
		options.append(Lanes.Reward.REACH)
		weights.append(2.5)
	if squad.heat_level < balance.heat_max_level:
		options.append(Lanes.Reward.HEAT)
		weights.append(3.0)
	if squad.width_level < balance.width_max_level:
		options.append(Lanes.Reward.WIDTH)
		weights.append(2.0)
	options.append(Lanes.Reward.REINFORCE)
	weights.append(balance.reinforce_weight)
	var total := 0.0
	for w in weights:
		total += w
	var roll := rng.randf() * total
	for i in options.size():
		roll -= weights[i]
		if roll <= 0.0:
			return options[i]
	return options[-1]


## Сколько людей приходит подмогой и после победы над королём.
func _reinforcement_size() -> int:
	if mode == Mode.LANES:
		return maxi(1, roundi(balance.gate_max_at(level)))
	return maxi(1, roundi(balance.door_add_at(level)))


func _apply_upgrade(reward: int) -> void:
	match reward:
		Lanes.Reward.REACH:
			squad.reach_level = mini(squad.reach_level + 1, balance.reach_max_level)
		Lanes.Reward.HEAT:
			squad.heat_level = mini(squad.heat_level + 1, balance.heat_max_level)
		Lanes.Reward.WIDTH:
			squad.width_level = mini(squad.width_level + 1, balance.width_max_level)
		Lanes.Reward.REINFORCE:
			squad.add(maxi(1, roundi(balance.reinforce_share * _reinforcement_size())))
			max_squad = maxi(max_squad, squad.count)
	ui.set_upgrades([squad.reach_level, squad.heat_level, squad.width_level])


# ---------- одна полоса: двери ----------

func _door_events(dt: float) -> void:
	_door_timer -= dt
	if _door_timer > 0.0:
		return
	_door_timer = balance.door_interval * door_interval_mult * rng.randf_range(0.9, 1.15)
	doors.spawn_row(level)


# ---------- одна полоса: события на дороге ----------

## Туши, бочки с порохом и люки. Особенность этапа и проклятия ночи делают
## своё событие частым; во время босса приходят только бочки.
func _road_events(dt: float) -> void:
	_event_timer -= dt
	if _event_timer > 0.0:
		return
	# Не ставить событие вплотную к ряду дверей или к другому событию.
	for row in doors.rows:
		if not row.crossed and row.node.position.z < Geo.SPAWN_Z + 9.0:
			_event_timer = 0.5
			return
	if events.near(Geo.SPAWN_Z, 9.0):
		_event_timer = 0.5
		return
	var boss_fight := phase == Phase.BOSS
	var weights := [
		0.0 if boss_fight or level < 1 else 1.0,
		0.7,
		0.0,
	]
	if keg_bonus:
		weights[1] *= 3.0
	match stage_trait:
		"carrion":
			weights[0] = 0.0 if boss_fight else 4.0
		"powder":
			weights[1] = 4.0
		"sewers":
			weights[2] = 0.0 if boss_fight else 4.0
	if curses.has("carrion") and not boss_fight:
		weights[0] += 1.5
	if curses.has("sewers") and not boss_fight:
		weights[2] += 1.5
	var themed := stage_trait in ["carrion", "powder", "sewers"]
	_event_timer = EVENT_INTERVAL * (0.6 if themed else 1.0) * rng.randf_range(0.8, 1.25)
	var total: float = weights[0] + weights[1] + weights[2]
	var roll := rng.randf() * total
	var x := rng.randf_range(-(Geo.ROAD_HALF - 1.3), Geo.ROAD_HALF - 1.3)
	if roll < weights[0]:
		var count := clampi(roundi(balance.group_size_at(level) * 0.55 * pack_mult), 12, Enemies.HEAP_SLOTS - 10)
		events.spawn_carcass(x, count)
	elif roll < weights[0] + weights[1]:
		events.spawn_keg(x)
	else:
		events.spawn_manhole(x)


## Лучу удалось задеть гору на туше — вспыхивает вся.
func on_heap_lit(pos: Vector3) -> void:
	effects.burst(pos, Style.FLAME, 30, 3.5, 0.15, 5.0, 0.8)
	sound.play("ignite", 0.7)


## Гору не сожгли — крысы срываются на толпу.
func on_heap_rush(pos: Vector3) -> void:
	effects.burst(pos, Style.ASH, 14, 3.0, 0.14, 2.0, 0.6)
	sound.play("squeak", 0.6)
	_vibrate(20)


func on_keg_blast(pos: Vector3, radius: float, damage: float, burn_time: float) -> void:
	enemies.blast(pos.x, pos.z, radius, damage, burn_time)
	effects.burst(pos + Vector3(0.0, 0.6, 0.0), Style.FLAME, 56, 7.0, 0.2, 6.0, 0.9)
	effects.burst(pos + Vector3(0.0, 0.4, 0.0), Color(0.3, 0.27, 0.26), 24, 3.0, 0.3, 3.0, 1.2)
	effects.scorch(pos, radius * 0.6)
	effects.shake(0.35)
	sound.play("bomb", 1.1)
	_vibrate(40)


func on_manhole_sealed(pos: Vector3) -> void:
	effects.burst(pos, Style.GOLD, 18, 2.5, 0.1, 3.0, 0.6)
	effects.text("SEALED", pos + Vector3(0.0, 1.4, 0.0), Style.GOLD, 90, 1.0)
	sound.play("crate_break", 1.3)


## Крышка слетела: из люка лезет стая (пачками, пока люк едет к толпе).
func on_manhole_open(x: float, z: float) -> void:
	effects.burst(Vector3(x, 0.1, z), Color(0.4, 0.46, 0.42), 26, 3.0, 0.18, 4.0, 0.9)
	sound.play("squeak", 0.7)
	var count := clampi(roundi(balance.group_size_at(level) * 0.6 * pack_mult), 6, 34)
	var batches := 5
	var world := balance.world_speed_at(level)
	for i in batches:
		var delay := i * 0.22
		_later.append([delay, _hatch_batch.bind(x, z + world * delay, ceili(float(count) / batches))])


func _hatch_batch(x: float, z: float, count: int) -> void:
	for i in count:
		var k := Enemies.Kind.FAST if rng.randf() < 0.3 else Enemies.Kind.NORMAL
		enemies.spawn(k, x + rng.randf_range(-0.45, 0.45), z + rng.randf_range(-0.3, 0.3), level)


func on_door_unlocked(pos: Vector3) -> void:
	effects.burst(pos + Vector3(0.0, 0.4, 0.0), Style.GOLD, 22, 4.0, 0.12, 5.0, 0.7)
	sound.play("crate_break")


func on_door_hit(good: bool, share: float) -> void:
	sound.play("pump", (0.75 + share * 0.9) if good else (1.4 - share * 0.9))


## Ряд дверей дошёл до толпы: каждая часть толпы получает то, через что прошла.
## Ряд дверей пройден: срабатывает та дверь, через которую проехала повозка,
## для всей толпы.
func on_doors_crossed(row: Doors.Row) -> void:
	var edges := doors.row_edges(row)
	var fractions := PackedFloat32Array()
	fractions.resize(row.doors.size())
	var chosen := row.doors.size() - 1
	for i in row.doors.size():
		if squad.cart_x < edges[i * 2 + 1]:
			chosen = i
			break
	if row.fork:
		_choose_road(chosen)
		return
	fractions[chosen] = 1.0
	var total := squad.count
	var change := 0
	var parts_used := 0
	var upgraded := false
	for i in row.doors.size():
		var d: Doors.Door = row.doors[i]
		var f := fractions[i]
		if f <= 0.0:
			continue
		parts_used += 1
		var part := roundi(total * f)
		var pos := Vector3((edges[i * 2] + edges[i * 2 + 1]) * 0.5, 2.6, 0.0)
		match d.kind:
			Doors.Kind.ADD:
				var gain := maxi(1, roundi(d.value * f))
				change += gain
				effects.text("+%d" % gain, pos, Style.GOOD, 130)
			Doors.Kind.MUL:
				var gain := part
				change += gain
				if gain > 0:
					effects.text("+%d" % gain, pos, Style.GOOD, 150)
			Doors.Kind.SUB:
				var loss := mini(part, maxi(1, roundi(d.value * f)))
				change -= loss
				if loss > 0:
					effects.text("-%d" % loss, pos, Style.BAD, 130)
			Doors.Kind.DIV:
				var loss := mini(part - ceili(float(part) / 2.0), d.cap)
				change -= loss
				if loss > 0:
					effects.text("-%d" % loss, pos, Style.BAD, 130)
			_:
				var reward := Doors.reward_of(d.kind)
				var color: Color = Lanes.REWARD_COLORS[reward]
				if d.locked:
					effects.text("locked", pos, Color(1, 1, 1, 0.8), 70, 1.0)
				elif f >= 0.5:
					_apply_upgrade(reward)
					upgrades_taken += 1
					upgraded = true
					effects.text("%s +1" % Lanes.REWARD_NAMES[reward], pos + Vector3(0.0, 0.4, 0.0), color, 100, 1.2)
				else:
					effects.text("too few", pos, Color(color, 0.8), 70, 1.0)
	squad.set_count(total + change)
	max_squad = maxi(max_squad, squad.count)
	if change > 0:
		effects.burst(Vector3(squad.cart_x, 0.3, squad.cart_z - 1.0), Style.GOOD, mini(14 + change, 40), 3.0, 0.11, 6.0, 0.8)
		sound.play("gate_good")
	elif change < 0:
		_loss_effects()
		effects.shake(0.3)
		sound.play("gate_bad")
		_vibrate(40)
	if upgraded:
		sound.play("token")


# ---------- события от систем ----------

func on_enemy_killed(kind: int, pos: Vector3, size: float, ash: Color) -> void:
	kills += 1
	effects.burn_death(pos, ash, size)
	sound.play("squeak", rng.randf_range(0.9, 1.25) / (1.0 + size * 0.3))
	if kind == Enemies.Kind.BOSS:
		_boss_defeated(pos)
	elif kind == Enemies.Kind.TANK or kind == Enemies.Kind.SPAWNER:
		effects.shake(0.1)


func on_breach(kind: int, hp_left: float, pos: Vector3, size: float, ash: Color) -> void:
	# Король считается так же, как все: почти сожжённый король оставляет шанс выжить.
	var loss := maxi(1, ceili(hp_left / balance.soldier_value_at(level)))
	if kind == Enemies.Kind.BOSS:
		# Дошедший король — беда: забирает не меньше половины толпы.
		loss = maxi(loss, ceili(squad.count * boss_share))
	loss = mini(loss, squad.count)
	lost += loss
	lost_by_kind[kind] = lost_by_kind.get(kind, 0) + loss
	squad.add(-loss)
	effects.burst(Vector3(pos.x, 0.0, Squad.FRONT_Z), ash, 6, 2.5, 0.1 * size, 3.0, 0.5)
	_loss_effects()
	effects.text("-%d" % loss, Vector3(squad.cart_x, 2.6, squad.cart_z - 1.0), Style.BAD, 130)
	effects.shake(0.1 + minf(loss, 20.0) * 0.02)
	if kind == Enemies.Kind.BOSS:
		sound.play("bomb")
		ui.flash(Style.BAD, 0.35)
	else:
		sound.play("loss", rng.randf_range(0.9, 1.1))
	_vibrate(25)
	if _tutorial and _tutorial_stage < 9:
		_tutorial_once("breach", "Don't let rats through: each one that reaches you takes people")


## Пепел там, где пропали люди.
func _loss_effects() -> void:
	for p in squad.removed_positions:
		effects.burst(p, Style.ASH, 4, 2.0, 0.08, 3.0, 0.5)


func on_gate_pumped(fraction: float) -> void:
	sound.play("pump", 0.75 + fraction * 0.9)


func on_gate_taken(value: int, _pos: Vector3) -> void:
	if value == 0:
		return
	squad.add(value)
	var top := Vector3(squad.cart_x, 2.6, squad.cart_z - 1.0)
	if value > 0:
		effects.burst(Vector3(squad.cart_x, 0.2, squad.cart_z - 1.0), Style.GOOD, 26, 3.0, 0.11, 6.0, 0.8)
		effects.text("+%d" % value, top, Style.GOOD, 140)
		sound.play("gate_good")
	else:
		_loss_effects()
		effects.text("%d" % value, top, Style.BAD, 140)
		effects.shake(0.3)
		sound.play("gate_bad")
		_vibrate(40)
	max_squad = maxi(max_squad, squad.count)


func on_crate_hit() -> void:
	sound.play("crate_hit", rng.randf_range(0.9, 1.15))


func on_crate_broken(_reward: int, pos: Vector3) -> void:
	effects.burst(pos + Vector3(0.0, 0.5, 0.0), Color(0.78, 0.55, 0.3), 22, 4.0, 0.13, 5.0, 0.8)
	sound.play("crate_break")


func on_token_taken(reward: int, pos: Vector3) -> void:
	upgrades_taken += 1
	var color: Color = Lanes.REWARD_COLORS[reward]
	var title: String = Lanes.REWARD_NAMES[reward]
	if reward == Lanes.Reward.REINFORCE:
		title = "+%d" % maxi(1, roundi(balance.reinforce_share * _reinforcement_size()))
		sound.play("gate_good")
	else:
		title += " +1"
		sound.play("token")
	effects.burst(Vector3(pos.x, 0.4, 0.0), color, 30, 3.5, 0.11, 6.0, 0.8)
	effects.text(title, Vector3(squad.cart_x, 2.9, squad.cart_z - 1.0), color, 110, 1.2)
	_apply_upgrade(reward)


func _boss_defeated(pos: Vector3) -> void:
	var name: String = BOSS_INFO[enemies.boss_type][0]
	bosses += 1
	_after_boss = true
	if mode == Mode.ROAD:
		doors.reward_next = true
	var sector_done := route.size() >= LOCATIONS.size() if mode == Mode.ROAD else false
	if sector_done:
		_light_beacon(pos)
	else:
		var subtitle := "Choose a gift"
		if mode == Mode.ROAD:
			subtitle += " · reinforcements ahead"
		ui.banner(name.replace("THE ", "") + " BURNS!", subtitle, Style.GOLD, 1.2)
		ui.flash(Style.GOLD, 0.45)
		effects.burst(pos + Vector3(0.0, 1.0, 0.0), Style.GOLD, 60, 7.0, 0.16, 8.0, 1.1)
		effects.shake(0.7)
		sound.play("boss_die")
		_vibrate(90)
	ui.set_boss(false)
	_offer_boons()


## Три дара на выбор. Особые (меняют игру) берутся один раз, и хотя бы один
## особый в выборе есть, пока они не кончились. Бот выбирает сразу, игрок — на экране.
func _offer_boons(second := false) -> void:
	var special := []
	var plain := []
	for b in BOONS:
		if b[0] == "width" and balance.width_max_level <= 0:
			continue
		if b[3] and boons_taken.has(b[0]):
			continue
		# Обычный дар — не два босса подряд: иначе одно и то же лучшее кликается всегда.
		if not b[3] and bosses - int(_gift_taken_at.get(b[0], -100)) < GIFT_COOLDOWN:
			continue
		# Второй дар (награда этапа) — без людей: доля толпы растит её как снежный ком.
		if second and b[0] == "people":
			continue
		if b[3]:
			special.append(b)
		else:
			plain.append(b)
	_shuffle(special)
	_boons = []
	if not special.is_empty():
		_boons.append(special.pop_back())
	var rest: Array = special + plain
	_shuffle(rest)
	while _boons.size() < 3 and not rest.is_empty():
		_boons.append(rest.pop_back())
	_shuffle(_boons)
	_pick = "gift"
	if bot_mode:
		# Бот берёт первое по своему списку из того, что выпало.
		for want in ["blaze", "wildfire", "heat", "people", "afterburn", "searing", "reach", "torches", "width", "dread", "steady", "iron", "kegs", "bold", "kindling", "oil", "bounty"]:
			for b in _boons:
				if b[0] == want:
					_take_boon(b[0])
					_after_gift()
					return
		return
	state = State.PICK
	squad.running = false
	var done := route.size() if mode == Mode.ROAD else bosses % LOCATIONS.size()
	var title := "%s IS CLEAR" % str(LOCATIONS[district]).to_upper()
	if _beacon_now:
		title = "THE BEACON IS LIT" if beacons <= 1 else "BEACON %d IS LIT" % beacons
	elif second:
		title = "A SECOND GIFT"
	var stops := _route_stops()
	get_tree().create_timer(0.8, true, false, true).timeout.connect(func(): ui.show_boons(_boons, stops, done, mode == Mode.ROAD, title))


## Путь сектора для экрана даров: пройденные районы, дальше — «?».
func _route_stops() -> Array:
	var stops := []
	for i in LOCATIONS.size():
		stops.append(LOCATIONS[route[i]] if i < route.size() else "?")
	return stops


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = list[i]
		list[i] = list[j]
		list[j] = tmp


func _on_boon_chosen(index: int) -> void:
	if state != State.PICK:
		return
	if index >= _boons.size():
		return
	_click()
	ui.hide_boons()
	_take_boon(_boons[index][0])
	_after_gift()


## Дар взят: может быть, ещё один (награда этапа), потом дорога дальше —
## к развилке (после маяка — к перекрёстку ночи).
func _after_gift() -> void:
	if _extra_gift > 0:
		_extra_gift -= 1
		_offer_boons(true)
		return
	if _beacon_now:
		_beacon_now = false
		_night_fork = true
	_resume_after_pick()


func _resume_after_pick() -> void:
	state = State.PLAYING
	squad.running = true
	if mode == Mode.ROAD:
		_begin_fork()
	else:
		_enter_location()


func _night_candles() -> int:
	return 40 * night


## Ветка перекрёстка ночи: её проклятие и награда.
func _take_night(curse: String, reward: String) -> void:
	if bot_mode and OS.get_environment("BOT_CAUSES") != "":
		print("    night: %s, %s" % [curse, reward])
	_add_curse(curse)
	match reward:
		"people":
			_reinforce(3.0)
		"candles":
			bonus_coins += _night_candles()
		"heat":
			squad.bonus_heat *= 1.12
	sound.play("token")


# ---------- развилки ----------

## После босса на дорогу выходят ряд наград и настоящая развилка: дорога
## расходится на две ветки, на каждой — район и особенность этапа (одна
## безопасная, одна рискованная с наградой). Район в ночи не повторяется;
## последний этап ночи — один район, но две особенности. После маяка —
## перекрёсток ночи: три ветки, на каждой проклятие следующей ночи, его
## награда и первый район. Выбор — та ветка, в которую въедет повозка.
func _begin_fork() -> void:
	var new_sector := route.size() >= LOCATIONS.size()
	var choices: Array[int] = []
	for d in LOCATIONS.size():
		if d != district and (new_sector or not route.has(d)):
			choices.append(d)
	_shuffle(choices)
	_fork_pending = true
	_after_boss = false
	doors.spawn_row(level, FORK_REWARD_Z)
	var night_fork := _night_fork
	_night_fork = false
	var left := []
	for c in CURSES:
		if not curses.has(c[0]):
			left.append(c)
	_shuffle(left)
	_fork = []
	var cards := []
	var visual := []
	if night_fork and left.size() >= 2:
		var rewards := NIGHT_REWARDS.duplicate()
		_shuffle(rewards)
		for i in mini(3, mini(left.size(), choices.size())):
			var d: int = choices[i]
			var reward: Array = rewards[i % rewards.size()]
			_fork.append([d, "", left[i][0], reward[0]])
			var reward_text: String = reward[1] % _night_candles() if reward[0] == "candles" else reward[1]
			cards.append({"title": left[i][1], "color": Style.BAD.lerp(Color.WHITE, 0.25), "text": "%s\nThen: %s" % [left[i][2], LOCATIONS[d]], "reward": reward_text})
			visual.append({"district": d, "title": str(left[i][1]).to_upper(), "color": DISTRICT_COLORS[d]})
	else:
		night_fork = false
		var safe := []
		var risky := []
		for t in TRAITS:
			(risky if t[4] else safe).append(t[0])
		_shuffle(safe)
		_shuffle(risky)
		_fork = [[choices[0], safe[0], "", ""], [choices[1] if choices.size() > 1 else choices[0], risky[0], "", ""]]
		_shuffle(_fork)
		for f in _fork:
			var t := _trait_info(f[1])
			cards.append({"title": str(LOCATIONS[f[0]]).replace("The ", ""), "color": DISTRICT_COLORS[f[0]], "text": "%s: %s" % [t[1], t[2]], "reward": REWARD_TEXT[t[3]] if t[3] != "" else ""})
			visual.append({"district": f[0], "title": str(LOCATIONS[f[0]]).replace("The ", "").to_upper(), "color": DISTRICT_COLORS[f[0]]})
	fork.start(visual, night_fork)
	ui.show_fork(cards)
	ui.banner("CHOOSE THE NIGHT" if night_fork else "CHOOSE YOUR ROAD", "Steer into the road you want", Style.CANDLE, 1.6)


## Повозка въехала в ветку: дальше — её район (и проклятие ночи, если это перекрёсток).
## Крысы, что остались впереди, разбегаются — новая дорога начинается чистой.
func on_fork_decided(index: int) -> void:
	ui.hide_fork()
	enemies.clear_ahead(-10.0)
	events.clear_ahead(-10.0)
	var c: Array = _fork[clampi(index, 0, _fork.size() - 1)]
	if c[2] != "":
		_take_night(c[2], c[3])
	_choose_road(index)


func _trait_info(id: String) -> Array:
	for t in TRAITS:
		if t[0] == id:
			return t
	return ["", "", "", "", false]


## Развилку проехали: новый этап в выбранном районе.
func _choose_road(index: int) -> void:
	var choice: Array = _fork[clampi(index, 0, _fork.size() - 1)]
	_fork_pending = false
	var new_sector := route.size() >= LOCATIONS.size()
	if new_sector:
		route = []
	district = choice[0]
	route.append(district)
	stage_trait = choice[1]
	if bot_mode and OS.get_environment("BOT_CAUSES") != "":
		print("    stage: night %d, %s, %s, wave %d, crowd %d" % [night, LOCATIONS[district], stage_trait, level + 1, squad.count])
	_enter_stage(new_sector)


func _enter_stage(new_sector: bool) -> void:
	scenery.district = district
	_set_palette(_palette_for(district, true))
	_stage_speed = 1.0
	_stage_pack = 1.0
	_stage_doors = 1.0
	var t := _trait_info(stage_trait)
	match stage_trait:
		"quiet":
			_stage_pack = 0.8
		"rich":
			_stage_doors = 0.7
			_stage_pack = 1.15
		"hungry":
			_stage_speed = 1.12
	match t[3]:
		"gift":
			_extra_gift = 1
		"people":
			_reinforce(2.5)
	_apply_mods()
	_door_timer = balance.door_interval * door_interval_mult * 0.5
	_event_timer = minf(_event_timer, 3.0)
	ui.set_location(_location_text())
	var subtitle: String = "%s: %s" % [t[1], t[2]]
	if t[3] != "":
		subtitle += ". " + REWARD_TEXT[t[3]]
	if new_sector and night > 1:
		var curse := _curse_info(curses[-1]) if not curses.is_empty() else []
		ui.banner("NIGHT %d" % night, ("%s: %s" % [curse[1], curse[2]]) if not curse.is_empty() else "", Style.BAD, 2.0)
		_later.append([2.1, ui.banner.bind(LOCATIONS[district], subtitle, DISTRICT_COLORS[district], 2.2)])
	else:
		ui.banner(LOCATIONS[district], subtitle, DISTRICT_COLORS[district], 2.2)
	sound.play("wave")


## Подмога: столько людей, сколько дают doors хороших дверей сейчас.
func _reinforce(doors_worth: float) -> void:
	var gain := maxi(12, roundi(balance.door_add_at(level) * doors_worth))
	squad.add(gain)
	max_squad = maxi(max_squad, squad.count)
	effects.text("+%d" % gain, Vector3(squad.cart_x, 2.9, squad.cart_z - 1.0), Style.GOOD, 140)


## Множители: проклятия ночи × особенность этапа.
func _apply_mods() -> void:
	enemy_speed_mult = _night_speed * _stage_speed
	pack_mult = _night_pack * _stage_pack
	door_interval_mult = _night_doors * _stage_doors


# ---------- палитра ----------

func _palette_for(d: int, with_curses: bool) -> Dictionary:
	var p: Dictionary = PALETTES[d].duplicate()
	p["energy"] = 1.4
	if with_curses:
		if curses.has("swift"):
			p["sky"] = (p["sky"] as Color) * Color(1.5, 0.65, 0.6)
			p["moon"] = (p["moon"] as Color) * Color(1.0, 0.45, 0.4)
		if curses.has("restless"):
			p["sky"] = (p["sky"] as Color) * Color(0.75, 1.25, 0.85)
		if curses.has("sparse"):
			p["energy"] = float(p["energy"]) * 0.8
	return p


func _set_palette(p: Dictionary, instant := false) -> void:
	_palette_from = _palette_now.duplicate() if not _palette_now.is_empty() and not instant else p
	_palette_to = p
	_palette_t = 1.0 if instant else 0.0
	_apply_palette(p if instant else _palette_from)


func _update_palette(dt: float) -> void:
	if _palette_t >= 1.0:
		return
	_palette_t = minf(1.0, _palette_t + dt / PALETTE_TIME)
	var k := smoothstep(0.0, 1.0, _palette_t)
	var p := {}
	for key in _palette_to:
		p[key] = lerp(_palette_from[key], _palette_to[key], k)
	_apply_palette(p)


func _apply_palette(p: Dictionary) -> void:
	_palette_now = p
	var sky: Color = p.sky
	var world: Color = p.world
	RenderingServer.global_shader_parameter_set("sky_tint", Vector4(sky.r, sky.g, sky.b, 1.0))
	RenderingServer.global_shader_parameter_set("world_tint", Vector4(world.r, world.g, world.b, 1.0))
	if world_env and world_env.environment:
		var env := world_env.environment
		env.background_color = Scenery.SKY_TOP * sky
		env.fog_light_color = Scenery.HAZE * sky
		env.ambient_light_color = p.ambient
		env.ambient_light_energy = p.energy
	if moon:
		moon.light_color = p.moon


func _take_boon(id: String) -> void:
	upgrades_taken += 1
	boons_taken.append(id)
	_gift_taken_at[id] = bosses
	var top := Vector3(squad.cart_x, 2.9, squad.cart_z - 1.0)
	match id:
		"heat":
			squad.bonus_heat *= 1.35
		"reach":
			squad.bonus_reach += 4.0
		"width":
			squad.bonus_width += 0.6
		"people":
			var gain := maxi(12, roundi(squad.count * 0.35))
			squad.add(gain)
			max_squad = maxi(max_squad, squad.count)
			effects.text("+%d" % gain, top, Style.GOOD, 140)
		"dread":
			fear_bonus *= 0.7
		"kindling":
			light_bonus *= 2.0
		"wildfire":
			enemies.wildfire = true
		"afterburn":
			enemies.afterburn = true
		"torches":
			enemies.torches = true
		"searing":
			beam.far_heat = 1.0
		"blaze":
			squad.bonus_exponent += 0.14
		"bold":
			door_bonus *= 1.6
			squad.bonus_heat *= 0.85
		"kegs":
			keg_bonus = true
		"iron":
			boss_share = 0.25
			ram_mult = 0.5
			ram_share = 0.25
		"steady":
			enemies.steady = true
		"oil":
			flash_time = 3.0
			flash_cd = FLASH_COOLDOWN * 0.5
		"bounty":
			coin_mult = 1.5
	sound.play("token")


## «Три полосы»: районы идут по порядку, без развилок.
func _enter_location() -> void:
	district = bosses % LOCATIONS.size()
	ui.set_location(_location_text())
	if mode != Mode.ROAD:
		return
	var i := district
	scenery.district = i
	if i == 0 and night > 1:
		var curse: Array = _curse_info(curses[-1]) if not curses.is_empty() and curses.size() == night - 1 else []
		var subtitle: String = ("Curse: %s. %s" % [curse[1], curse[2]]) if not curse.is_empty() else "The rats grow bolder"
		ui.banner("NIGHT %d" % night, subtitle, Style.BAD, 2.4)
	else:
		ui.banner(LOCATIONS[i], "Next: " + BOSS_INFO[_boss_type()][0].capitalize(), Style.CANDLE, 1.6)


func _curse_info(id: String) -> Array:
	for c in CURSES:
		if c[0] == id:
			return c
	return []


## Четвёртый босс ночи сожжён: маяк зажжён, начинается следующая ночь с новым
## проклятием. Забег идёт дальше — на рекорд и на новые маяки.
func _light_beacon(pos: Vector3) -> void:
	beacon_lit = true
	beacons += 1
	night += 1
	_beacon_now = true
	# Каждая ночь быстрее и темнее: дорога и крысы быстрее, луч уже.
	world_pace = 1.0 + NIGHT_PACE * (night - 1)
	_night_speed *= 1.0 + NIGHT_PACE
	_apply_mods()
	squad.narrow = maxf(NARROW_MIN, 1.0 - NIGHT_NARROW * (night - 1))
	ui.banner("THE BEACON IS LIT!" if beacons == 1 else "BEACON %d IS LIT!" % beacons, "Night %d begins" % night, Style.GOLD, 2.2)
	ui.flash(Style.GOLD, 0.7)
	effects.burst(pos + Vector3(0.0, 1.0, 0.0), Style.GOLD, 90, 9.0, 0.18, 10.0, 1.4)
	effects.shake(0.9)
	sound.play("record")
	_vibrate(150)
	if not bot_mode:
		save.beacons += 1
		save.save()


## Проклятие ночи (его выбрал игрок). Остаётся до конца забега.
func _add_curse(id: String) -> void:
	if curses.has(id):
		return
	curses.append(id)
	match id:
		"swift":
			_night_speed *= 1.15
		"swarm":
			_night_pack *= 1.25
		"fog":
			_set_fog(true)
		"sparse":
			_night_doors *= 1.35
	_apply_mods()


## Проклятие «Thick fog»: туман подходит ближе.
func _set_fog(thick: bool) -> void:
	if world_env == null or world_env.environment == null:
		return
	world_env.environment.fog_depth_begin = _fog_begin * (0.6 if thick else 1.0)
	world_env.environment.fog_depth_end = _fog_end * (0.66 if thick else 1.0)


## Повозка с героем: lens — номер линзы.
func _apply_lens() -> void:
	var l: Array = LENSES[lens]
	squad.lens_heat = l[3] * HERO_HEAT
	squad.lens_reach = l[4]
	squad.lens_width = l[5]


## «Вспышка» героя: идёт и перезаряжается. Бот жмёт её, когда крыс много.
func _hero_step(dt: float) -> void:
	flash_left = maxf(0.0, flash_left - dt)
	flash_cooldown = maxf(0.0, flash_cooldown - dt)
	if bot_mode and flash_cooldown <= 0.0 and enemies.n > 40:
		use_flash()
	ui.set_flash(flash_cooldown, flash_left > 0.0)


func use_flash() -> void:
	if state != State.PLAYING or flash_cooldown > 0.0 or squad.count <= 0:
		return
	flash_left = flash_time
	flash_cooldown = flash_cd
	ui.flash(Style.CANDLE, 0.3)
	effects.shake(0.2)
	sound.play("token", 0.7)
	_vibrate(40)


## Жар луча во время «Вспышки» выше.
func flash_heat() -> float:
	return FLASH_HEAT if flash_left > 0.0 else 1.0


## Таран выбрал полосу — она загорается красным.
func on_ram_aim(_lane: float) -> void:
	sound.play("boss_warn", 1.3)
	_vibrate(30)


func on_ram_charge(_pos: Vector3) -> void:
	effects.shake(0.2)
	sound.play("bomb", 1.6)


## Таран добежал до толпы: люди в его полосе гибнут. Если толпа успела уйти
## (в полосе почти никого), он врезается в мостовую и оглушён — тогда
## возвращает false; иначе true — и он отходит для нового рывка.
func on_ram_hit(lane: float, half: float, pos: Vector3) -> bool:
	effects.burst(pos + Vector3(0.0, 0.3, 0.0), Color(0.4, 0.37, 0.36), 34, 5.0, 0.18, 5.5, 0.9)
	effects.scorch(pos, 1.6)
	effects.shake(0.45)
	var hit := mini(ceili(squad.count_in_lane(lane, half + 0.25) * ram_mult), ceili(squad.count * ram_share))
	if hit > 0:
		lost += hit
		lost_by_kind[Enemies.Kind.BOSS] = lost_by_kind.get(Enemies.Kind.BOSS, 0) + hit
		squad.add(-hit)
		_loss_effects()
		effects.text("-%d" % hit, Vector3(squad.cart_x, 2.6, squad.cart_z - 1.0), Style.BAD, 130)
		_vibrate(50)
	var dodged := hit <= maxi(2, roundi(squad.count * 0.12))
	if dodged:
		effects.text("STUNNED!", pos + Vector3(0.0, 3.0, 0.0), Style.GOLD, 120, 1.2)
		sound.play("crate_break", 0.7)
	else:
		ui.flash(Style.BAD, 0.3)
		sound.play("bomb")
	return not dodged


## Толпа прошла мимо тёмного фонаря за рекордом — фонарь загорается.
func _on_lamp_lit(pos: Vector3) -> void:
	if state != State.PLAYING:
		return
	effects.burst(pos, Style.FLAME, 16, 2.5, 0.07, 3.0, 0.7)
	sound.play("ignite", rng.randf_range(0.9, 1.1))


# ---------- черта рекорда ----------

## Место прошлого лучшего забега: жаровни по краям дороги, полоса тлеющих углей
## поперёк и упавший фонарь — здесь толпа погасла в прошлый раз.
func _build_record_marker() -> void:
	_record_marker = Node3D.new()
	var k := MeshKit.new()
	for side: float in [-1.0, 1.0]:
		var x := side * (Geo.ROAD_HALF + 0.3)
		k.add(MeshKit.box(Vector3(0.36, 1.3, 0.36)), MeshKit.at(Vector3(x, 0.65, 0)), Style.STONE)
		k.add(MeshKit.box(Vector3(0.46, 0.1, 0.46)), MeshKit.at(Vector3(x, 1.33, 0)), Style.STONE_DARK)
		k.add(MeshKit.cyl(0.3, 0.16, 0.22, 8), MeshKit.at(Vector3(x, 1.48, 0)), Style.IRON)
		k.add(MeshKit.cyl(0.0, 0.24, 0.6, 7), MeshKit.at(Vector3(x, 1.86, 0)), Style.FLAME, 0, MeshKit.FLAME)
		k.add(MeshKit.cyl(0.0, 0.13, 0.4, 6), MeshKit.at(Vector3(x, 1.8, 0.06)), Style.FLAME_CORE, 0, MeshKit.FLAME)
	k.add(MeshKit.box(Vector3(Geo.ROAD_HALF * 2.0, 0.025, 0.16)), MeshKit.at(Vector3(0, 0.012, 0)), Style.FLAME, 0, MeshKit.GLOW)
	# Упавший фонарь.
	var lamp := Vector3(0.6, 0.12, 0.5)
	var tilt := Vector3(0, 0.5, PI / 2.0)
	k.add(MeshKit.box(Vector3(0.14, 0.17, 0.14)), MeshKit.at(lamp, tilt), Style.CANDLE, 0, MeshKit.GLOW)
	k.add(MeshKit.cyl(0.0, 0.1, 0.08, 4), MeshKit.at(lamp + Vector3(0.13, 0, -0.07), tilt), Style.IRON)
	k.add(MeshKit.box(Vector3(0.16, 0.025, 0.16)), MeshKit.at(lamp - Vector3(0.1, 0, -0.05), tilt), Style.IRON)
	var marker := MeshInstance3D.new()
	marker.mesh = k.build()
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_record_marker.add_child(marker)
	var pool := MeshInstance3D.new()
	var pool_mesh := PlaneMesh.new()
	pool_mesh.size = Vector2(Geo.ROAD_HALF * 2.0 + 3.0, 4.0)
	pool_mesh.material = Style.light_pool_material(Style.LIGHT_WARM, 0.45)
	pool.mesh = pool_mesh
	pool.position.y = 0.03
	_record_marker.add_child(pool)
	var label := Style.label3d(120, Style.CANDLE)
	label.text = "RECORD"
	label.position = Vector3(0.0, 2.3, 0.0)
	_record_marker.add_child(label)
	_record_marker.visible = false
	add_child(_record_marker)


## Рекорд виден на дороге: золотая черта подъезжает к отряду, и её можно пересечь.
func _update_record_marker() -> void:
	if _record_before <= 0:
		return
	var ahead := _record_before - distance
	if ahead > RECORD_AHEAD:
		return
	_record_marker.position.z = -ahead
	_record_marker.visible = _record_marker.position.z < 10.0
	if ahead <= 0.0 and not _record_passed:
		_record_passed = true
		ui.banner("NEW RECORD!", "", Style.GOLD, 1.2)
		effects.burst(Vector3(squad.cart_x, 1.0, -0.5), Style.GOLD, 40, 5.0, 0.13, 7.0, 0.9)
		sound.play("record")
		_vibrate(50)


# ---------- обучение ----------

func _show_hint(text: String) -> void:
	ui.show_hint(text)
	_tutorial_hint_time = 0.0


func _tutorial_once(key: String, text: String) -> void:
	if has_meta("hint_" + key):
		return
	set_meta("hint_" + key, true)
	_show_hint(text)


func _tutorial_step(dt: float) -> void:
	_tutorial_hint_time += dt
	if ui.hint_visible() and _tutorial_hint_time > 4.5:
		ui.hide_hint()
	match _tutorial_stage:
		0:
			if _moved > 1.5 or _tutorial_hint_time > 6.0:
				ui.hide_hint()
				_tutorial_stage = 1
		1:
			if mode == Mode.LANES:
				var gate := lanes.nearest_gate()
				if gate != null and gate.node.position.z > -38.0:
					_show_hint("Left lane: chapels. Shine the lantern on the glass to raise the number, then walk through")
					_tutorial_stage = 2
			else:
				var row := doors.next_row()
				if row != null and row.node.position.z > -38.0:
					_show_hint("Shine on the doors: good ones grow, bad ones shrink. Walk through the one you want")
					_tutorial_stage = 3
		2:
			var crate := lanes.nearest_crate()
			if crate != null and crate.node.position.z > -38.0 and _tutorial_hint_time > 3.5:
				_show_hint("Right lane: chests with lantern upgrades. Burn one open, then pick up what falls out")
				_tutorial_stage = 3
		3:
			if elapsed > 14.0 and not ui.hint_visible():
				_show_hint("Rats fear the light and slow down in the beam. More people: a hotter, longer beam")
				_tutorial_stage = 4
		4:
			if elapsed > 30.0:
				_tutorial_stage = 9


# ---------- ввод ----------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and state == State.PLAYING:
		var dx: float = event.relative.x * DRAG_SENSITIVITY
		squad.move_by(dx)
		_moved += absf(dx)
	elif event.is_action_pressed("ui_cancel"):
		if state == State.PLAYING:
			pause()
		elif state == State.PAUSED:
			resume()
	elif event.is_action_pressed("ui_accept"):
		match state:
			State.PLAYING:
				use_flash()
			State.MENU:
				_on_start()
			State.PAUSED:
				resume()
			State.OVER:
				if _over_time > 0.9:
					start_run()


func _keyboard(dt: float) -> void:
	var direction := Input.get_axis("ui_left", "ui_right")
	if direction != 0.0:
		squad.move_by(direction * KEY_SPEED * dt)
		_moved += absf(direction * KEY_SPEED * dt)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		pause()


func _on_restart() -> void:
	_click()
	start_run()


func _on_menu() -> void:
	_click()
	enter_menu()


func _on_start() -> void:
	if state != State.MENU or ui.overlay_open():
		return
	_click()
	start_run()


## Линза выбирается на экране повозки и запоминается.
func _on_lens_chosen(index: int) -> void:
	_click()
	lens = index
	save.lens = LENSES[index][0]
	if not bot_mode:
		save.save()
	ui.refresh_cart(LENSES, lens)


func _on_mode_selected(value: int) -> void:
	if state != State.MENU or value == mode:
		return
	_click()
	set_mode(value)
	if not bot_mode:
		save.mode = mode_id()
		save.save()
	enter_menu()


func _on_purchase(item_id: String) -> void:
	var it := Meta.item(item_id)
	var current := save.level(item_id)
	if it.is_empty() or current >= int(it.max):
		return
	var cost := Meta.price(item_id, current)
	if save.coins < cost:
		sound.play("gate_bad", 1.3)
		return
	save.coins -= cost
	save.shop[item_id] = current + 1
	if not bot_mode:
		save.save()
	sound.play("token")
	_apply_meta()
	if item_id == "squad" and state == State.MENU:
		squad.set_count(_start_count())
	ui.refresh_shop(_menu_info())


# ---------- настройки и мелочи ----------

func _on_sound_toggled(on: bool) -> void:
	save.sound = on
	sound.set_enabled(on)
	save.save()
	_click()


func _on_vibration_toggled(on: bool) -> void:
	save.vibration = on
	save.save()
	_click()
	_vibrate(30)


func _click() -> void:
	sound.play("tap")


func _vibrate(ms: int) -> void:
	if bot_mode or not save.vibration:
		return
	Input.vibrate_handheld(ms, 0.6)
