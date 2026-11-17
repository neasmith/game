extends SceneTree
## Бот для проверки баланса. Играет быстрее реального времени и печатает,
## сколько живёт каждый стиль игры.
##
## Запуск из папки проекта:
##   godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- idle,fighter,left,right,smart 7
## Подмена чисел баланса:
##   ... -- smart 7 enemy_hp_growth=1.3 gate_max=12
## Снимки экрана (нужен экран, без --headless):
##   godot --fixed-fps 30 --path . --script tools/balance_bot.gd -- shots 30,90,150 smart
## Забег по волнам (давление, потери, отряд):
##   ... -- trace smart 1001 enemy_hp_growth=1.4
##
## Стили:
##   idle    — стоит в центре и ничего не делает
##   fighter — встаёт напротив ближайшего слизня, боковые полосы игнорирует
##   left    — всё время в левой полосе, качает панели
##   right   — всё время в правой полосе, бьёт ящики
##   smart   — воюет, а когда спокойно, качает панели и бьёт ящики, забирает награды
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
		await _shots(args[1] if args.size() > 1 else "20,60", args[2] if args.size() > 2 else "smart")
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
			first_losses.append(roundi(first_loss))
			waves.append(game.level + 1)
			bosses.append(game.bosses)
			peaks.append(peak)
			game.queue_free()
			await process_frame
		var sorted_times := times.duplicate()
		sorted_times.sort()
		print("%-8s жизнь: медиана %5.0f с (мин %4.0f, макс %4.0f) | волна %s | боссов %s | пик отряда %s | первая потеря, с %s | %.2f мс/кадр" % [
			strategy, sorted_times[sorted_times.size() / 2], sorted_times[0], sorted_times[-1],
			str(waves), str(bosses), str(peaks), str(first_losses), frame_ms / maxi(frames, 1)])
	quit()


func _make_game(packed: PackedScene, overrides: Array) -> Game:
	var game: Game = packed.instantiate()
	game.bot_mode = true
	var balance: Balance = load("res://data/balance.tres").duplicate()
	for item in overrides:
		var pair: PackedStringArray = item.split("=")
		if typeof(balance.get(pair[0])) == TYPE_INT:
			balance.set(pair[0], int(pair[1]))
		else:
			balance.set(pair[0], float(pair[1]))
	game.balance = balance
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
			# Человек видит панель издалека и идёт к ней заранее, с учётом реакции и пути пальца.
			_human_target = _smart_target(g, 1.4) + _human_rng.randf_range(-HUMAN_AIM_ERROR, HUMAN_AIM_ERROR)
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
			target = _smart_target(g)
	g.squad.position.x = move_toward(g.squad.position.x, target, FINGER_SPEED * DT)
	g.squad.clamp_position()


func _enemy_target(g: Game) -> float:
	var e := g.enemies
	var best_z := -INF
	var x := 0.0
	for j in e.n:
		if e.dead[j] == 0 and e.pz[j] > best_z:
			best_z = e.pz[j]
			x = e.px[j]
	return clampf(x, -1.3, 1.3)


## lookahead — за сколько секунд до подхода панели или жетона идти к ним.
func _smart_target(g: Game, lookahead := 0.7) -> float:
	var fight_x := _enemy_target(g)
	var e := g.enemies
	var threat := 0.0
	for j in e.n:
		if e.dead[j] == 0 and e.pz[j] > -26.0:
			threat += e.hp[j]
	var threat_time := threat / maxf(g.squad.dps(), 0.001)
	var speed := g.balance.world_speed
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
	# Босса видно издалека: если огня на него едва хватает до его прихода, бить его сразу.
	if e.boss >= 0:
		var boss_time := e.hp[e.boss] / maxf(g.squad.dps(), 0.001)
		var arrival := -e.pz[e.boss] / maxf(e.speed[e.boss], 0.001)
		if boss_time > 0.45 * arrival or threat_time > 1.0:
			return clampf(e.px[e.boss], -1.3, 1.3) if threat_time < 2.0 else fight_x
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


# ---------- забег по волнам ----------

## Давление волны — сколько жизни слизней пришло за волну, делённое на то,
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
	print("волна   время  отряд   урон/с  давление  потери  ур.(ск/ур/рз)  огонь: слизни/бока/мимо")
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
	print("конец: %.0f с, волна %d, потеряно бойцов %d" % [game.elapsed, game.level + 1, game.lost])
	quit()


# ---------- снимки ----------

func _shots(marks_text: String, strategy: String) -> void:
	var marks: Array[float] = []
	for item in marks_text.split(","):
		marks.append(float(item))
	var packed: PackedScene = load("res://scenes/main.tscn")
	var game: Game = packed.instantiate()
	game.bot_mode = true
	root.add_child(game)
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
			print("t=%d волна=%d отряд=%d пуль=%d слизней=%d" % [int(game.elapsed), game.level + 1, game.squad.count, game.bullets.n, game.enemies.n])
			marks.pop_front()
	print("снимки: ", ProjectSettings.globalize_path("user://"))
	quit()
