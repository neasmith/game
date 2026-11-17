class_name Game
extends Node3D
## Главный узел: состояния игры, волны, события на полосах и связь всех систем.
##
## Состояния: меню → забег → (пауза) → итоги → забег или меню.
## Сложность растёт волнами: волна длится balance.wave_length секунд, в конце
## каждой — передышка, каждая balance.boss_every-я кончается боссом.
## У каждой волны свой «характер»: смешанная, рой, тяжёлая, шеренги.

enum State { MENU, PLAYING, PAUSED, OVER }
enum Phase { ACTIVE, CALM, BOSS }
enum Flavor { MIXED, SWARM, HEAVY, LINES }

const FLAVOR_NAMES := ["", "Рой", "Тяжёлая", "Шеренги"]
## Полный свайп по экрану сдвигает отряд примерно на ширину дороги.
const DRAG_SENSITIVITY := 0.0075
const KEY_SPEED := 9.0

@export var balance: Balance

## Бот ставит true: без сохранений, звука, вибрации и замедления.
var bot_mode := false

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
## Сколько бойцов забрали дошедшие слизни.
var lost := 0

var _group_timer := 0.0
var _side_timer := 0.0
var _side_turn := 0
var _crates_spawned := 0
var _bomb_wave := -1
var _over_time := 0.0
var _slowmo_until := 0
var _record_before := 0
var _tutorial := false
var _tutorial_stage := 0
var _tutorial_hint_time := 0.0
var _moved := 0.0

@onready var camera: Camera3D = $Camera
var squad: Squad
var bullets: Bullets
var enemies: Enemies
var lanes: Lanes
var scenery: Scenery
var effects: Effects
var sound: Sound
var ui: GameUI


func _ready() -> void:
	if balance == null:
		balance = Balance.new()
	save = SaveData.new() if bot_mode else SaveData.load_or_new()

	scenery = Scenery.new()
	add_child(scenery)
	scenery.setup()
	lanes = Lanes.new()
	add_child(lanes)
	lanes.setup(self, balance)
	enemies = Enemies.new()
	add_child(enemies)
	enemies.setup(self, balance)
	squad = Squad.new()
	add_child(squad)
	squad.setup(self, balance)
	bullets = Bullets.new()
	add_child(bullets)
	bullets.setup(balance)
	effects = Effects.new()
	add_child(effects)
	effects.setup(camera)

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

	sound.start_music()
	_fit_camera()
	get_viewport().size_changed.connect(_fit_camera)
	enter_menu()


## Наклон камеры подбирается под пропорции экрана: на любом телефоне отряд
## стоит примерно на 74% высоты, а над ним видно дорогу и небо под HUD.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x <= 0.0:
		return
	var aspect := size.y / size.x
	var half_v := atan(tan(deg_to_rad(camera.fov * 0.5)) * aspect)
	var target := Vector3(0.0, 0.6, 0.5)
	var to_target := target - camera.position
	var below := atan2(-to_target.y, -to_target.z)
	var offset := atan(0.48 * tan(half_v))
	camera.rotation = Vector3(-(below - offset), 0.0, 0.0)


# ---------- состояния ----------

func enter_menu() -> void:
	state = State.MENU
	Engine.time_scale = 1.0
	_clear_world()
	squad.reset(balance.start_count)
	squad.running = false
	squad.set_label_visible(false)
	ui.show_menu(save.best_distance)
	sound.set_muffled(true)


func start_run(seed_value := -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	Engine.time_scale = 1.0
	_clear_world()
	squad.reset(balance.start_count)
	squad.running = true
	squad.set_label_visible(true)
	level = 0
	phase = Phase.ACTIVE
	phase_time = 0.0
	flavor = Flavor.MIXED
	elapsed = 0.0
	distance = 0.0
	kills = 0
	bosses = 0
	max_squad = squad.count
	upgrades_taken = 0
	lost = 0
	_group_timer = 1.6
	_side_timer = 2.2
	_side_turn = 0
	_crates_spawned = 0
	_moved = 0.0
	_record_before = save.best_distance
	state = State.PLAYING
	ui.show_hud(save.best_distance)
	ui.banner("Волна 1", "", Color.WHITE, 1.0)
	sound.set_muffled(false)
	_tutorial = not save.tutorial_done and not bot_mode
	_tutorial_stage = 0
	if _tutorial:
		_show_hint("Веди пальцем влево и вправо — отряд пойдёт следом")


func pause() -> void:
	if state != State.PLAYING:
		return
	_click()
	state = State.PAUSED
	Engine.time_scale = 1.0
	squad.set_label_visible(false)
	ui.show_pause()
	sound.set_muffled(true)


func resume() -> void:
	if state != State.PAUSED:
		return
	_click()
	state = State.PLAYING
	squad.set_label_visible(true)
	ui.hide_pause()
	sound.set_muffled(false)


func _game_over() -> void:
	state = State.OVER
	_over_time = 0.0
	Engine.time_scale = 1.0
	var meters := int(distance)
	var record := meters > _record_before
	if not bot_mode:
		save.runs += 1
		save.total_kills += kills
		if record:
			save.best_distance = meters
		save.best_kills = maxi(save.best_kills, kills)
		if _tutorial and elapsed > 30.0:
			save.tutorial_done = true
		save.save()
	sound.play("record" if record else "game_over")
	sound.set_muffled(true)
	_vibrate(120)
	effects.shake(0.5)
	var data := {
		"distance": meters, "best": maxi(save.best_distance, meters), "record": record and _record_before > 0,
		"kills": kills, "bosses": bosses, "max_squad": max_squad, "upgrades": upgrades_taken,
	}
	# Первый забег всегда «рекорд», но праздновать его рано.
	if record and _record_before == 0:
		data.record = false
	get_tree().create_timer(0.9, true, false, true).timeout.connect(_show_results.bind(data))


func _show_results(data: Dictionary) -> void:
	if state == State.OVER:
		squad.set_label_visible(false)
		ui.show_game_over(data)


func _clear_world() -> void:
	enemies.reset()
	lanes.reset()
	bullets.reset()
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
			effects.process(dt, 2.0)
		State.PLAYING:
			_keyboard(dt)
			_step(dt)
		State.OVER:
			_over_time += dt
			var slow := balance.world_speed * maxf(0.0, 1.0 - _over_time)
			scenery.process(dt, slow)
			enemies.render()
			squad.animate(dt)
			effects.process(dt, slow)


func _step(dt: float) -> void:
	elapsed += dt
	distance += balance.world_speed * dt
	_director(dt)

	var shots_before := bullets.n
	squad.fire(dt, bullets)
	if bullets.n > shots_before:
		sound.play("shot", rng.randf_range(0.92, 1.08))

	enemies.build_bins()
	bullets.process(dt, enemies, lanes)
	enemies.process(dt)
	enemies.compact()
	enemies.render()
	lanes.process(dt, balance.world_speed, squad.position.x)
	squad.animate(dt)
	scenery.process(dt, balance.world_speed)
	effects.process(dt, balance.world_speed)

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
	match phase:
		Phase.ACTIVE:
			var active := balance.wave_length - balance.calm_length
			_group_timer -= dt
			if _group_timer <= 0.0:
				# К концу волны слизни идут чаще.
				var intensity := 1.0 + 0.5 * phase_time / active
				_group_timer = balance.group_interval_at(level) / intensity
				_spawn_group()
			if phase_time >= active:
				if (level + 1) % balance.boss_every == 0:
					_start_boss()
				else:
					_set_phase(Phase.CALM)
		Phase.CALM:
			if phase_time >= balance.calm_length:
				_next_wave()
		Phase.BOSS:
			_group_timer -= dt
			if _group_timer <= 0.0:
				_group_timer = 2.4
				enemies.spawn(Enemies.Kind.FAST, rng.randf_range(-1.4, 1.4), Geo.SPAWN_Z, level)
			if enemies.boss < 0 and phase_time > 1.0:
				ui.set_boss(false)
				_set_phase(Phase.CALM)
	_side_events(dt)


func _set_phase(value: Phase) -> void:
	phase = value
	phase_time = 0.0


func _next_wave() -> void:
	level += 1
	_set_phase(Phase.ACTIVE)
	_group_timer = 0.8
	flavor = _pick_flavor()
	ui.banner("Волна %d" % (level + 1), FLAVOR_NAMES[flavor])
	sound.play("wave")


func _pick_flavor() -> int:
	var options: Array[int] = [Flavor.MIXED, Flavor.MIXED, Flavor.SWARM, Flavor.LINES]
	if level >= 2:
		options.append(Flavor.HEAVY)
		options.append(Flavor.HEAVY)
	return options[rng.randi_range(0, options.size() - 1)]


func _start_boss() -> void:
	_set_phase(Phase.BOSS)
	_group_timer = 3.0
	enemies.spawn(Enemies.Kind.BOSS, 0.0, Geo.SPAWN_Z - 4.0, level, 1.0, squad.dps() * balance.boss_dps_seconds)
	ui.banner("БОСС!", "Не дай ему дойти", Color(1.0, 0.4, 0.5), 1.6)
	ui.set_boss(true, 1.0)
	sound.play("boss_warn")
	effects.shake(0.25)
	_vibrate(60)


func _spawn_group() -> void:
	var size := mini(balance.group_size + int(level * balance.group_size_growth), balance.group_size_max)
	var lane_half := Geo.WALL_X - 0.4
	match flavor:
		Flavor.SWARM:
			_cluster(rng.randf_range(-lane_half, lane_half), size + 2, Enemies.Kind.FAST, 0.0)
		Flavor.HEAVY:
			enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-1.0, 1.0), Geo.SPAWN_Z, level)
			if level >= 5 and rng.randf() < 0.4:
				enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-1.0, 1.0), Geo.SPAWN_Z - 2.5, level)
			_cluster(rng.randf_range(-lane_half, lane_half), size / 2, Enemies.Kind.NORMAL, 0.0)
		Flavor.LINES:
			_row(mini(size + 2, 6))
		_:
			var roll := rng.randf()
			var fast_share := minf(0.3, 0.08 * level)
			if roll < 0.6 or level == 0:
				_cluster(rng.randf_range(-lane_half, lane_half), size, Enemies.Kind.NORMAL, fast_share)
			elif roll < 0.8:
				_row(mini(size + 1, 6))
			else:
				_column(rng.randf_range(-lane_half, lane_half), size + 1)
			if level >= 2 and rng.randf() < minf(0.35, 0.1 * (level - 1)):
				enemies.spawn(Enemies.Kind.TANK, rng.randf_range(-1.0, 1.0), Geo.SPAWN_Z - 2.0, level)


func _cluster(center: float, count: int, kind: int, fast_share: float) -> void:
	for i in count:
		var k := kind
		if kind == Enemies.Kind.NORMAL and rng.randf() < fast_share:
			k = Enemies.Kind.FAST
		enemies.spawn(k, center + rng.randf_range(-0.55, 0.55), Geo.SPAWN_Z - rng.randf_range(0.0, 1.8), level)


func _row(count: int) -> void:
	var half := Geo.WALL_X - 0.4
	for i in count:
		var t := 0.5 if count == 1 else float(i) / (count - 1)
		enemies.spawn(Enemies.Kind.NORMAL, lerpf(-half, half, t), Geo.SPAWN_Z - rng.randf_range(0.0, 0.3), level)


func _column(x: float, count: int) -> void:
	for i in count:
		enemies.spawn(Enemies.Kind.NORMAL, x + rng.randf_range(-0.1, 0.1), Geo.SPAWN_Z - i * 0.9, level)


# ---------- боковые полосы ----------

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
		var reward := Lanes.Reward.FIRE_RATE if _crates_spawned == 0 else _pick_reward()
		if reward == Lanes.Reward.BOMB:
			_bomb_wave = level
		lanes.spawn_crate(level, reward)
		_crates_spawned += 1


func _pick_reward() -> int:
	var options: Array[int] = []
	var weights: Array[float] = []
	if squad.fire_rate_level < balance.fire_rate_max_level:
		options.append(Lanes.Reward.FIRE_RATE)
		weights.append(3.0)
	if squad.damage_level < balance.damage_max_level:
		options.append(Lanes.Reward.DAMAGE)
		weights.append(3.0)
	if squad.spread_level < balance.spread_max_level:
		options.append(Lanes.Reward.SPREAD)
		weights.append(2.0)
	if level >= 1 and _bomb_wave != level:
		options.append(Lanes.Reward.BOMB)
		weights.append(balance.bomb_weight)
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


func _apply_upgrade(reward: int) -> void:
	match reward:
		Lanes.Reward.FIRE_RATE:
			squad.fire_rate_level = mini(squad.fire_rate_level + 1, balance.fire_rate_max_level)
		Lanes.Reward.DAMAGE:
			squad.damage_level = mini(squad.damage_level + 1, balance.damage_max_level)
		Lanes.Reward.SPREAD:
			squad.spread_level = mini(squad.spread_level + 1, balance.spread_max_level)
		Lanes.Reward.BOMB:
			enemies.blast(balance.bomb_damage * balance.enemy_hp_at(level), 0.15)
			effects.shake(0.55)
			ui.flash(Color(1.0, 0.95, 0.85), 0.7)
			sound.play("bomb")
			_vibrate(70)
		Lanes.Reward.REINFORCE:
			var amount := maxi(1, roundi(balance.reinforce_share * balance.gate_max_at(level)))
			squad.add(amount)
			max_squad = maxi(max_squad, squad.count)
	ui.set_upgrades([squad.fire_rate_level, squad.damage_level, squad.spread_level])


# ---------- события от систем ----------

func on_enemy_killed(kind: int, pos: Vector3, radius: float, color: Color) -> void:
	kills += 1
	effects.splat(pos, color, radius)
	sound.play("squish", rng.randf_range(0.9, 1.2) / (1.0 + radius * 0.4))
	if kind == Enemies.Kind.BOSS:
		_boss_defeated(pos)
	elif kind == Enemies.Kind.TANK:
		effects.shake(0.12)


func on_breach(_kind: int, hp_left: float, pos: Vector3, radius: float, color: Color) -> void:
	# Босс считается так же, как все: почти добитый босс оставляет шанс выжить.
	var loss := maxi(1, ceili(hp_left / balance.soldier_value_at(level)))
	loss = mini(loss, squad.count)
	lost += loss
	squad.add(-loss)
	effects.splat(Vector3(pos.x, 0.0, 0.3), color, radius)
	effects.burst(squad.position + Vector3(0.0, 0.3, 0.3), Style.SQUAD, mini(4 + loss * 2, 30), 3.0, 0.09, 4.0, 0.6)
	effects.text("-%d" % loss, squad.position + Vector3(0.0, 1.9, 0.0), Style.BAD, 130)
	effects.shake(0.12 + minf(loss, 20.0) * 0.02)
	sound.play("loss", rng.randf_range(0.9, 1.1))
	_vibrate(25)
	if _tutorial and _tutorial_stage < 9:
		_tutorial_once("breach", "Не пропускай слизней: каждый, кто дошёл, забирает бойцов")


func on_gate_pumped(fraction: float) -> void:
	sound.play("pump", 0.75 + fraction * 0.9)


func on_gate_taken(value: int, pos: Vector3) -> void:
	if value == 0:
		return
	squad.add(value)
	var top := squad.position + Vector3(0.0, 1.9, 0.0)
	if value > 0:
		effects.burst(squad.position + Vector3(0.0, 0.2, 0.0), Style.GOOD, 26, 3.0, 0.11, 6.0, 0.8)
		effects.text("+%d" % value, top, Style.GOOD, 140)
		sound.play("gate_good")
	else:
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
		title = "+%d" % maxi(1, roundi(balance.reinforce_share * balance.gate_max_at(level)))
		sound.play("gate_good")
	elif reward != Lanes.Reward.BOMB:
		title += " +1"
		sound.play("token")
	effects.burst(Vector3(pos.x, 0.4, 0.0), color, 30, 3.5, 0.11, 6.0, 0.8)
	effects.text(title, squad.position + Vector3(0.0, 2.2, 0.0), color, 110, 1.2)
	_apply_upgrade(reward)


func _boss_defeated(pos: Vector3) -> void:
	bosses += 1
	var reinforcements := roundi(balance.gate_max_at(level))
	squad.add(reinforcements)
	var options: Array[int] = []
	if squad.damage_level < balance.damage_max_level:
		options.append(Lanes.Reward.DAMAGE)
	if squad.fire_rate_level < balance.fire_rate_max_level:
		options.append(Lanes.Reward.FIRE_RATE)
	var subtitle := "+%d бойцов" % reinforcements
	if not options.is_empty():
		var reward: int = options[rng.randi_range(0, options.size() - 1)]
		_apply_upgrade(reward)
		upgrades_taken += 1
		subtitle += " · %s +1" % Lanes.REWARD_NAMES[reward]
	ui.banner("БОСС ПОВЕРЖЕН!", subtitle, Style.GOLD, 1.8)
	ui.flash(Style.GOLD, 0.45)
	effects.burst(pos + Vector3(0.0, 1.0, 0.0), Style.GOLD, 60, 7.0, 0.16, 8.0, 1.1)
	effects.shake(0.7)
	sound.play("boss_die")
	_vibrate(90)
	ui.set_boss(false)
	if not bot_mode:
		Engine.time_scale = 0.35
		_slowmo_until = Time.get_ticks_msec() + 650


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
			var gate := lanes.nearest_gate()
			if gate != null and gate.node.position.z > -38.0:
				_show_hint("Слева — панели роста. Стреляй в панель, чтобы число выросло, и зайди в неё")
				_tutorial_stage = 2
		2:
			var crate := lanes.nearest_crate()
			if crate != null and crate.node.position.z > -38.0 and _tutorial_hint_time > 3.5:
				_show_hint("Справа — ящики с улучшениями. Разбей ящик и забери то, что выпало")
				_tutorial_stage = 3
		3:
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
	if state != State.MENU:
		return
	_click()
	start_run()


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
