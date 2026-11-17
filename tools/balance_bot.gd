extends SceneTree
## Бот для проверки баланса. Играет быстрее реального времени и печатает,
## сколько живёт каждый стиль игры.
##
## Запуск из папки проекта:
##   godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- idle,fighter,smart,human 8
## Режим «одна полоса», уровень магазина и подмена чисел баланса:
##   ... -- smart 8 mode=road meta=5 enemy_hp_growth=1.4
## Забег по волнам (давление, потери, отряд):
##   ... -- trace human 1001 mode=road
## Снимки экрана (нужен экран, без --headless):
##   godot --fixed-fps 30 --path . --script tools/balance_bot.gd -- shots 30,90 smart mode=road
##
## Стили:
##   idle    — стоит в центре и ничего не делает
##   fighter — встаёт напротив ближайшего врага, остальное игнорирует
##   left    — всё время слева (в «трёх полосах» — у панелей)
##   right   — всё время справа (в «трёх полосах» — у ящиков)
##   smart   — воюет, а когда спокойно, качает панели, бьёт ящики или расширяет
##             лучшую дверь; проходит через лучшую дверь
##   human   — как smart, но как живой человек: решает раз в 0,3 с, палец медленнее,
##             целится с ошибкой до 0,25 м

const MAX_TIME := 900.0
const FINGER_SPEED := 10.0
const HUMAN_FINGER_SPEED := 7.0
const HUMAN_REACTION := 0.3
const HUMAN_AIM_ERROR := 0.25
const DT := 1.0 / 30.0

var _human_rng := RandomNumberGenerator.new()
var _human_target := 0.0
var _human_timer := 0.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "shots":
		await _shots(args[1] if args.size() > 1 else "20,60", args[2] if args.size() > 2 else "smart", args.slice(3))
		return
	if args.size() > 0 and args[0] == "trace":
		await _trace(args[1], int(args[2]), args.slice(3))
		return
	var strategies: PackedStringArray = args[0].split(",")
	var runs := int(args[1])
	var overrides := args.slice(2)
	var packed: PackedScene = load("res://scenes/main.tscn")
	for strategy in strategies:
		var times: Array[float] = []
		var waves: Array[int] = []
		var bosses: Array[int] = []
		var peaks: Array[int] = []
		var first_losses: Array[int] = []
		var coins: Array[int] = []
		var frame_ms := 0.0
		var frames := 0
		for r in runs:
			var game: Game = _make_game(packed, overrides)
			await process_frame
			_reset_human(1000 + r)
			game.start_run(1000 + r)
			var peak := 0
			var first_loss := -1.0
			while game.state == Game.State.PLAYING and game.elapsed < MAX_TIME:
				_steer(game, strategy)
				var t0 := Time.get_ticks_usec()
				await process_frame
				frame_ms += (Time.get_ticks_usec() - t0) / 1000.0
				frames += 1
				peak = maxi(peak, game.squad.count)
				if first_loss < 0.0 and game.lost > 0:
					first_loss = game.elapsed
			times.append(game.elapsed)
			waves.append(game.level + 1)
			bosses.append(game.bosses)
			peaks.append(peak)
			first_losses.append(roundi(first_loss))
			coins.append(game.coins_earned)
			game.queue_free()
			await process_frame
		var sorted_times := times.duplicate()
		sorted_times.sort()
		print("%-8s жизнь: медиана %5.0f с (мин %4.0f, макс %4.0f) | волна %s | боссов %s | пик отряда %s | первая потеря, с %s | монет %s | %.2f мс/кадр" % [
			strategy, sorted_times[sorted_times.size() / 2], sorted_times[0], sorted_times[-1],
			str(waves), str(bosses), str(peaks), str(first_losses), str(coins), frame_ms / maxi(frames, 1)])
	quit()


## Создаёт игру с копиями баланса. Особые параметры: mode=road, meta=N.
func _make_game(packed: PackedScene, overrides: Array) -> Game:
	var game: Game = packed.instantiate()
	game.bot_mode = true
	var lanes_balance: Balance = load("res://data/balance.tres").duplicate()
	var road_balance: Balance = load("res://data/balance_road.tres").duplicate()
	var road := false
	var pairs := []
	for item in overrides:
		var pair: PackedStringArray = item.split("=")
		if pair[0] == "mode":
			road = pair[1] == "road"
		elif pair[0] == "meta":
			game.bot_meta_level = int(pair[1])
		else:
			pairs.append(pair)
	var target := road_balance if road else lanes_balance
	for pair in pairs:
		if typeof(target.get(pair[0])) == TYPE_INT:
			target.set(pair[0], int(pair[1]))
		else:
			target.set(pair[0], float(pair[1]))
	game.balance_lanes = lanes_balance
	game.balance_road = road_balance
	game.start_mode = Game.Mode.ROAD if road else Game.Mode.LANES
	root.add_child(game)
	return game


func _reset_human(seed_value: int) -> void:
	_human_rng.seed = seed_value
	_human_target = 0.0
	_human_timer = 0.0


func _steer(g: Game, strategy: String) -> void:
	var target := 0.0
	if strategy == "human":
		_human_timer -= DT
		if _human_timer <= 0.0:
			_human_timer = HUMAN_REACTION
			# Человек видит панель или дверь издалека и идёт к ней заранее.
			_human_target = _plan(g, 1.4) + _human_rng.randf_range(-HUMAN_AIM_ERROR, HUMAN_AIM_ERROR)
		g.squad.position.x = move_toward(g.squad.position.x, _human_target, HUMAN_FINGER_SPEED * DT)
		g.squad.clamp_position()
		return
	match strategy:
		"fighter":
			target = _enemy_target(g)
		"left":
			target = Geo.lane_center(Geo.LANE_LEFT)
		"right":
			target = Geo.lane_center(Geo.LANE_RIGHT)
		"smart":
			target = _plan(g, 0.7)
	g.squad.position.x = move_toward(g.squad.position.x, target, FINGER_SPEED * DT)
	g.squad.clamp_position()


func _plan(g: Game, lookahead: float) -> float:
	if g.mode == Game.Mode.LANES:
		return _smart_target(g, lookahead)
	return _road_target(g, lookahead)


func _enemy_target(g: Game) -> float:
	var e := g.enemies
	var best_z := -INF
	var x := 0.0
	for j in e.n:
		if e.dead[j] == 0 and e.pz[j] > best_z:
			best_z = e.pz[j]
			x = e.px[j]
	var limit := Geo.field_half - 0.5
	return clampf(x, -limit, limit)


## Сколько секунд полного огня нужно на врагов ближе 26 м (босс не считается).
func _threat_time(g: Game) -> float:
	var e := g.enemies
	var threat := 0.0
	for j in e.n:
		if e.dead[j] == 0 and j != e.boss and e.pz[j] > -26.0:
			threat += e.hp[j]
	return threat / maxf(g.squad.dps(), 0.001)


## Босса видно издалека: если огня на него едва хватает до его прихода, бить его —
## но сначала добить тех, кто уже рядом. Возвращает NAN, если босс подождёт.
func _boss_target(g: Game, threat_time: float, _fight_x: float) -> float:
	var e := g.enemies
	if e.boss < 0 or threat_time > 0.8:
		return NAN
	var boss_time := e.hp[e.boss] / maxf(g.squad.dps(), 0.001)
	var arrival := -e.pz[e.boss] / maxf(e.speed[e.boss], 0.001)
	if boss_time > 0.35 * arrival:
		var limit := Geo.field_half - 0.5
		return clampf(e.px[e.boss], -limit, limit)
	return NAN


## «Три полосы». lookahead — за сколько секунд до подхода панели или жетона идти к ним.
func _smart_target(g: Game, lookahead := 0.7) -> float:
	var fight_x := _enemy_target(g)
	var threat_time := _threat_time(g)
	var speed := g.balance.world_speed_at(g.level)
	var crate := g.lanes.nearest_crate()
	var gate := g.lanes.nearest_gate()

	# Забрать то, что вот-вот приедет, если это не смертельно.
	if crate != null and crate.broken and -crate.node.position.z / speed < lookahead and threat_time < 2.5:
		return Geo.lane_center(Geo.LANE_RIGHT)
	if gate != null and -gate.node.position.z / speed < lookahead:
		if gate.shown > 0 and threat_time < 2.5:
			return Geo.lane_center(Geo.LANE_LEFT)
		if gate.shown <= 0:
			return maxf(fight_x, -1.3)
	var boss_x := _boss_target(g, threat_time, fight_x)
	if not is_nan(boss_x):
		return boss_x
	if threat_time > 1.5:
		return fight_x
	# Панель дешевле и даёт больше, поэтому сначала она. Ящик — если он не слишком дорогой
	# и есть время его разбить, пока он едет.
	if gate != null and not gate.full and gate.node.position.z > -45.0:
		return -Geo.WALL_X if threat_time > 0.6 else Geo.lane_center(Geo.LANE_LEFT)
	if crate != null and not crate.broken and crate.node.position.z > -45.0:
		var break_time := crate.hp / maxf(g.squad.dps(), 0.001)
		var arrive_time := -crate.node.position.z / speed
		if break_time < 0.6 * arrive_time:
			return Geo.WALL_X if threat_time > 0.6 else Geo.lane_center(Geo.LANE_RIGHT)
	return fight_x


## «Одна полоса»: дверь стоит за врагами, поэтому сначала воевать — промахи
## всё равно попадают в дверь за спинами врагов. Когда рядом никого — встать
## напротив лучшей двери и расширять её. Перед самым рядом — войти в лучшую дверь.
func _road_target(g: Game, lookahead := 0.7) -> float:
	var fight_x := _enemy_target(g)
	var threat_time := _threat_time(g)
	var speed := g.balance.world_speed_at(g.level)
	var row: Doors.Row = g.doors.next_row()
	if row != null:
		var arrive := -row.node.position.z / speed
		if arrive < lookahead + 0.3 and threat_time < 2.0:
			return _best_door_x(g, row)
	var boss_x := _boss_target(g, threat_time, fight_x)
	if not is_nan(boss_x):
		return boss_x
	if _nearest_enemy_z(g) > -40.0 or row == null:
		return fight_x
	return _best_door_x(g, row)


func _nearest_enemy_z(g: Game) -> float:
	var e := g.enemies
	var best := -INF
	for j in e.n:
		if e.dead[j] == 0:
			best = maxf(best, e.pz[j])
	return best


func _best_door_x(g: Game, row: Doors.Row) -> float:
	var edges: PackedFloat32Array = g.doors.row_edges(row)
	var count := g.squad.count
	var best := 0
	var best_score := -INF
	for i in row.doors.size():
		var d: Doors.Door = row.doors[i]
		var score := 0.0
		match d.kind:
			Doors.Kind.ADD:
				score = d.value
			Doors.Kind.MUL:
				score = count * (d.value - 1) * 0.9
			Doors.Kind.SUB:
				score = -d.value
			Doors.Kind.DIV:
				score = -count * 0.5
			_:
				score = 6.0 + count * 0.2
				if d.locked:
					# Запертую стоит брать, только если замок успеем прострелить.
					var arrive := -row.node.position.z / g.balance.world_speed_at(g.level)
					if d.lock_hp / maxf(g.squad.dps(), 0.001) > 0.5 * arrive:
						score = 0.0
		# Узкую дверь труднее попасть всей толпой.
		score *= 0.6 + d.share
		if score > best_score:
			best_score = score
			best = i
	var limit := Geo.ROAD_HALF - g.squad.half_width_now
	return clampf((edges[best * 2] + edges[best * 2 + 1]) * 0.5, -limit, limit)


# ---------- забег по волнам ----------

## Давление волны — сколько жизни врагов пришло за волну, делённое на то,
## сколько отряд мог выбить за это время. Больше 1 — огня не хватает даже без панелей.
func _trace(strategy: String, seed_value: int, overrides: Array) -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Game = _make_game(packed, overrides)
	await process_frame
	_reset_human(seed_value)
	game.start_run(seed_value)
	var wave := 0
	var t0 := 0.0
	var hp0 := 0.0
	var lost0 := 0
	var dps_sum := 0.0
	var frames := 0
	var fired0 := 0.0
	var enemy0 := 0.0
	var side0 := 0.0
	print("волна   время  отряд   урон/с  давление  потери  ур.(ск/ур/рз)  огонь: враги/бока/мимо")
	while game.state == Game.State.PLAYING and game.elapsed < MAX_TIME:
		_steer(game, strategy)
		await process_frame
		dps_sum += game.squad.dps()
		frames += 1
		if game.level != wave or game.state != Game.State.PLAYING:
			var dps := dps_sum / maxi(frames, 1)
			var span := game.elapsed - t0
			var pressure := (game.enemies.spawned_hp - hp0) / maxf(dps * span, 0.001)
			var b := game.bullets
			var fired := maxf(b.fired_damage - fired0, 0.001)
			var to_enemies := (b.enemy_damage - enemy0) / fired
			var to_sides := (b.side_damage - side0) / fired
			print("%4d %7.0f %6d %8.0f %8.2f %7d   %d/%d/%d          %3d%% / %3d%% / %3d%%" % [wave + 1, game.elapsed, game.squad.count, dps, pressure,
				game.lost - lost0, game.squad.fire_rate_level, game.squad.damage_level, game.squad.spread_level,
				roundi(to_enemies * 100), roundi(to_sides * 100), roundi((1.0 - to_enemies - to_sides) * 100)])
			fired0 = b.fired_damage
			enemy0 = b.enemy_damage
			side0 = b.side_damage
			wave = game.level
			t0 = game.elapsed
			hp0 = game.enemies.spawned_hp
			lost0 = game.lost
			dps_sum = 0.0
			frames = 0
	print("конец: %.0f с, волна %d, потеряно бойцов %d, монет %d" % [game.elapsed, game.level + 1, game.lost, game.coins_earned])
	quit()


# ---------- снимки ----------

func _shots(marks_text: String, strategy: String, overrides: Array) -> void:
	var marks: Array[float] = []
	for item in marks_text.split(","):
		marks.append(float(item))
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Game = _make_game(packed, overrides)
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png("user://shot_menu.png")
	_reset_human(1004)
	game.start_run(1004)
	while game.state == Game.State.PLAYING and marks.size() > 0:
		_steer(game, strategy)
		await process_frame
		if game.elapsed >= marks[0]:
			root.get_texture().get_image().save_png("user://shot_%d.png" % int(marks[0]))
			print("t=%d волна=%d отряд=%d пуль=%d врагов=%d" % [int(game.elapsed), game.level + 1, game.squad.count, game.bullets.n, game.enemies.n])
			marks.pop_front()
	print("снимки: ", ProjectSettings.globalize_path("user://"))
	quit()
