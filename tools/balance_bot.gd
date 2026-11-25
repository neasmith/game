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
##   fighter — ведёт луч на ближайшую стаю, остальное игнорирует
##   left    — всё время слева (в «трёх полосах» — у панелей)
##   right   — всё время справа (в «трёх полосах» — у ящиков)
##   smart   — жжёт крыс, а когда спокойно, качает панели, жжёт ящики или
##             освещает лучшую дверь; проходит через лучшую дверь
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
			var rats_peak := 0
			var first_loss := -1.0
			while game.state == Game.State.PLAYING and game.elapsed < MAX_TIME:
				_steer(game, strategy)
				var t0 := Time.get_ticks_usec()
				await process_frame
				frame_ms += (Time.get_ticks_usec() - t0) / 1000.0
				frames += 1
				peak = maxi(peak, game.squad.count)
				rats_peak = maxi(rats_peak, game.enemies.n)
				if first_loss < 0.0 and game.lost > 0:
					first_loss = game.elapsed
			if OS.get_environment("BOT_CAUSES") != "":
				print("  run %d: wave %d, phase %d, boss type %d, peak rats %d, losses %s" % [r, game.level + 1, game.phase, game.enemies.boss_type, rats_peak, str(game.lost_by_kind)])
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
		elif pair[0] == "swarm":
			game.bot_swarm = pair[1] == "1"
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
	# Таран целится: уводим толпу из красной полосы (человек — с запозданием).
	var dodge := _ram_dodge(g, HUMAN_REACTION if strategy == "human" else 0.15)
	if dodge != INF:
		var speed := HUMAN_FINGER_SPEED if strategy == "human" else FINGER_SPEED
		g.squad.position.x = move_toward(g.squad.position.x, dodge, speed * DT)
		g.squad.clamp_position()
		return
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


## Куда уйти от рывка тарана, или INF, если он сейчас не грозит.
func _ram_dodge(g: Game, reaction: float) -> float:
	var e := g.enemies
	if e.boss < 0 or e.boss_type != 2:
		return INF
	if e.ram_state == Enemies.Ram.AIM and e.ram_time < reaction:
		return INF
	if e.ram_state != Enemies.Ram.AIM and e.ram_state != Enemies.Ram.CHARGE:
		return INF
	var limit := Geo.ROAD_HALF
	return -limit if e.ram_lane > 0.0 else limit


func _plan(g: Game, lookahead: float) -> float:
	if g.mode == Game.Mode.LANES:
		return _smart_target(g, lookahead)
	return _road_target(g, lookahead)


## Куда вести луч: на ближайшую стаю (среднее по крысам в 8 м за ближайшей).
func _enemy_target(g: Game) -> float:
	var e := g.enemies
	var best_z := -INF
	for j in e.n:
		if e.dead[j] == 0 and e.pz[j] > best_z:
			best_z = e.pz[j]
	var limit := Geo.ROAD_HALF - g.squad.half_width_now
	if best_z == -INF:
		return clampf(g.squad.position.x, -limit, limit)
	var sum := 0.0
	var weight := 0.0
	for j in e.n:
		if e.dead[j] == 0 and e.pz[j] > best_z - 8.0:
			var w := 1.0 + (e.pz[j] - best_z + 8.0) * 0.25
			sum += e.px[j] * w
			weight += w
	return clampf(sum / weight, -limit, limit)


## Сколько секунд луча нужно на крыс ближе 26 м (король не считается).
## Луч жжёт многих сразу, поэтому сумма жизней делится на «сколько горит вместе».
func _threat_time(g: Game) -> float:
	var e := g.enemies
	var total := 0.0
	var strongest := 0.0
	var near := 0
	for j in e.n:
		if e.dead[j] == 0 and j != e.boss and e.pz[j] > -26.0:
			total += e.hp[j]
			strongest = maxf(strongest, e.hp[j])
			near += 1
	return maxf(strongest, total / maxf(1.0, near * 0.35)) / maxf(g.squad.heat(), 0.001)


## Босса видно издалека: если огня на него едва хватает до его прихода, бить его —
## но сначала добить тех, кто уже рядом. Возвращает NAN, если босс подождёт.
func _boss_target(g: Game, threat_time: float, _fight_x: float) -> float:
	var e := g.enemies
	if e.boss < 0 or threat_time > 0.8:
		return NAN
	var boss_time := e.hp[e.boss] / maxf(g.squad.heat(), 0.001)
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
			return maxf(fight_x, -0.6)
	var boss_x := _boss_target(g, threat_time, fight_x)
	if not is_nan(boss_x):
		return boss_x
	if threat_time > 1.5:
		return fight_x
	# Панель дешевле и даёт больше, поэтому сначала она. Ящик — если он не слишком дорогой
	# и есть время его разбить, пока он едет.
	# Луч широкий: у стенки он светит и на панель, и на часть середины.
	if gate != null and not gate.full and gate.node.position.z > -g.squad.reach() - 4.0:
		return -1.2 if threat_time > 0.6 else -Geo.WALL_X - 0.4
	if crate != null and not crate.broken and crate.node.position.z > -45.0:
		var break_time := crate.hp / maxf(g.squad.heat() * 0.85, 0.001)
		var arrive_time := -crate.node.position.z / speed
		if break_time < 0.6 * arrive_time and crate.node.position.z > -g.squad.reach() - 4.0:
			return 1.2 if threat_time > 0.6 else Geo.WALL_X + 0.4
	return fight_x


## «Одна полоса»: луч проходит двери насквозь, поэтому сначала жечь крыс —
## дверь за ними светлеет заодно. Когда рядом никого — встать напротив лучшей
## двери и светить на неё. Перед самым рядом — войти в лучшую дверь.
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
				score = mini(count, d.cap) * 0.9
			Doors.Kind.SUB:
				score = -d.value
			Doors.Kind.DIV:
				score = -mini(count / 2, d.cap)
			_:
				score = 6.0 + count * 0.2
				if d.locked:
					# Запертую стоит брать, только если замок успеем прострелить.
					var arrive := -row.node.position.z / g.balance.world_speed_at(g.level)
					if d.lock_hp / maxf(g.squad.heat(), 0.001) > 0.5 * arrive:
						score = 0.0
		# Узкую дверь труднее попасть всей толпой.
		score *= 0.6 + d.share
		if score > best_score:
			best_score = score
			best = i
	var limit := Geo.ROAD_HALF - g.squad.half_width_now
	return clampf((edges[best * 2] + edges[best * 2 + 1]) * 0.5, -limit, limit)


# ---------- забег по волнам ----------

## Давление волны — сколько жизни крыс пришло за волну, делённое на то,
## сколько луч выжег бы за это время по одной крысе. Луч жжёт многих сразу,
## поэтому давление выше 1 ещё не значит поражение.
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
	var kills0 := 0
	var heat_sum := 0.0
	var frames := 0
	print("волна   время  толпа    жар  длина ширина  давление  убито потери  ур.(дл/жар/шир)")
	while game.state == Game.State.PLAYING and game.elapsed < MAX_TIME:
		_steer(game, strategy)
		await process_frame
		heat_sum += game.squad.heat()
		frames += 1
		if game.level != wave or game.state != Game.State.PLAYING:
			var heat := heat_sum / maxi(frames, 1)
			var span := game.elapsed - t0
			var pressure := (game.enemies.spawned_hp - hp0) / maxf(heat * span, 0.001)
			print("%4d %7.0f %6d %6.1f %6.1f %6.2f %8.2f %6d %6d   %d/%d/%d" % [wave + 1, game.elapsed, game.squad.count, heat,
				game.squad.reach(), game.squad.beam_half_width(), pressure, game.kills - kills0, game.lost - lost0,
				game.squad.reach_level, game.squad.heat_level, game.squad.width_level])
			if game.lost - lost0 > 15:
				var names := ["обычные", "быстрые", "толстые", "король", "прыгуны", "тараны", "матки"]
				var parts := []
				for k in game.lost_by_kind:
					parts.append("%s %d" % [names[k], game.lost_by_kind[k]])
				print("        потери с начала по видам: ", ", ".join(parts), " | волна: ", Game.FLAVOR_NAMES[game.flavor])
			wave = game.level
			t0 = game.elapsed
			hp0 = game.enemies.spawned_hp
			lost0 = game.lost
			kills0 = game.kills
			heat_sum = 0.0
			frames = 0
	print("конец: %.0f с, волна %d, потеряно людей %d, сожжено крыс %d, монет %d" % [game.elapsed, game.level + 1, game.lost, game.kills, game.coins_earned])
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
			print("t=%d волна=%d толпа=%d крыс=%d" % [int(game.elapsed), game.level + 1, game.squad.count, game.enemies.n])
			marks.pop_front()
	print("снимки: ", ProjectSettings.globalize_path("user://"))
	quit()
