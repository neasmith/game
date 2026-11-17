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
##
## Стили:
##   idle    — стоит в центре и ничего не делает
##   fighter — встаёт напротив ближайшего слизня, боковые полосы игнорирует
##   left    — всё время в левой полосе, качает панели
##   right   — всё время в правой полосе, бьёт ящики
##   smart   — воюет, а когда спокойно, качает панели и бьёт ящики, забирает награды

const MAX_TIME := 900.0
const FINGER_SPEED := 10.0
const DT := 1.0 / 30.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "shots":
		await _shots(args[1] if args.size() > 1 else "20,60", args[2] if args.size() > 2 else "smart")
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
		var frame_ms := 0.0
		var frames := 0
		for r in runs:
			var game: Game = _make_game(packed, overrides)
			await process_frame
			game.start_run(1000 + r)
			var peak := 0
			while game.state == Game.State.PLAYING and game.elapsed < MAX_TIME:
				_steer(game, strategy)
				var t0 := Time.get_ticks_usec()
				await process_frame
				frame_ms += (Time.get_ticks_usec() - t0) / 1000.0
				frames += 1
				peak = maxi(peak, game.squad.count)
			times.append(game.elapsed)
			waves.append(game.level + 1)
			bosses.append(game.bosses)
			peaks.append(peak)
			game.queue_free()
			await process_frame
		var sorted_times := times.duplicate()
		sorted_times.sort()
		print("%-8s жизнь: медиана %5.0f с (мин %4.0f, макс %4.0f) | волна %s | боссов %s | пик отряда %s | %.2f мс/кадр" % [
			strategy, sorted_times[sorted_times.size() / 2], sorted_times[0], sorted_times[-1],
			str(waves), str(bosses), str(peaks), frame_ms / maxi(frames, 1)])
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


func _steer(g: Game, strategy: String) -> void:
	var target := 0.0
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


func _smart_target(g: Game) -> float:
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
	if crate != null and crate.broken and -crate.node.position.z / speed < 0.7 and threat_time < 2.5:
		return Geo.lane_center(Geo.LANE_RIGHT)
	if gate != null and -gate.node.position.z / speed < 0.7:
		if gate.shown > 0 and threat_time < 2.5:
			return Geo.lane_center(Geo.LANE_LEFT)
		if gate.shown <= 0:
			return maxf(fight_x, -1.3)
	if e.boss >= 0 and threat_time > 1.0:
		return fight_x
	if threat_time > 1.5:
		return fight_x
	if crate != null and not crate.broken and crate.node.position.z > -45.0:
		return Geo.WALL_X if threat_time > 0.6 else Geo.lane_center(Geo.LANE_RIGHT)
	if gate != null and not gate.full and gate.node.position.z > -45.0:
		return -Geo.WALL_X if threat_time > 0.6 else Geo.lane_center(Geo.LANE_LEFT)
	return fight_x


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
