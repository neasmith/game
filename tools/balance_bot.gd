extends SceneTree
## Запуск из папки проекта (игра идёт быстрее реального времени):
##   godot --headless --fixed-fps 30 --path . --script tools/balance_bot.gd -- idle,fighter,split,left,smart 7
## Можно подменить числа:  ... -- smart 7 gate_max=12 enemy_hp_doubling=25
## Режим снимков (нужен экран, не --headless):  ... --script tools/balance_bot.gd -- shots
## Бот для проверки баланса. Пять стилей игры, по несколько забегов каждый.
## idle    — стоит в центре правой полосы и ничего не делает
## fighter — всегда встаёт напротив ближайшего врага, панели игнорирует
## smart   — воюет, а когда спокойно, качает панели и забирает только плюсовые
## split   — всё время стоит на стыке полос
## left    — всё время стоит слева и качает панели

const MAX_TIME := 240.0
const FINGER_SPEED := 10.0

func _init() -> void:
	if OS.get_cmdline_user_args()[0] == "shots":
		await _shots()
		return
	var strategies: Array = OS.get_cmdline_user_args()[0].split(",")
	var runs := int(OS.get_cmdline_user_args()[1])
	var overrides: Array = OS.get_cmdline_user_args().slice(2)
	for strat in strategies:
		var times: Array[float] = []
		var peaks: Array[int] = []
		var at60: Array[int] = []
		for r in runs:
			seed(1000 + r)
			var scene: Node3D = load("res://scenes/main.tscn").instantiate()
			for o in overrides:
				var kv: PackedStringArray = o.split("=")
				scene.set(kv[0], float(kv[1]))
			root.add_child(scene)
			await process_frame
			var peak := 0
			var c60 := -1
			while not scene.game_over and scene.elapsed < MAX_TIME:
				_steer(scene, strat, 1.0 / 30.0)
				await process_frame
				peak = maxi(peak, scene.count)
				if c60 < 0 and scene.elapsed >= 60.0:
					c60 = scene.count
			times.append(scene.elapsed)
			peaks.append(peak)
			at60.append(c60)
			scene.queue_free()
			await process_frame
		times.sort()
		print("%-8s время: медиана %5.1f  мин %5.1f  макс %5.1f | пик отряда: %s | отряд на 60 с: %s" % [
			strat, times[times.size() / 2], times[0], times[-1], str(peaks), str(at60)])
	quit()


func _steer(s: Node3D, strat: String, dt: float) -> void:
	var target := 1.0
	match strat:
		"fighter":
			target = _enemy_target(s)
		"smart":
			target = _smart_target(s)
		"split":
			target = -1.0
		"left":
			target = -2.2
	s.squad.position.x = move_toward(s.squad.position.x, target, FINGER_SPEED * dt)
	s._clamp_squad()


func _enemy_target(s: Node3D) -> float:
	var best_z := -INF
	var x := 1.0
	for e in s.enemies:
		if e.position.z > best_z:
			best_z = e.position.z
			x = e.position.x
	return x


func _smart_target(s: Node3D) -> float:
	var fight_x := _enemy_target(s)
	var gate: Node3D = null
	for g in s.gates:
		if gate == null or g.position.z > gate.position.z:
			gate = g
	if gate == null:
		return fight_x
	var value: int = s.gate_shown(gate)
	var t_arrive: float = -gate.position.z / s.enemy_speed
	if t_arrive < 0.6:
		return -2.2 if value > 0 else maxf(fight_x, -0.4)
	var threat := 0.0
	for j in s.enemies.size():
		if s.enemies[j].position.z > -25.0:
			threat += s.enemy_hps[j]
	var dps: float = s.count * s.soldier_damage / s.fire_interval
	if threat > dps * 1.5:
		return fight_x
	if threat > dps * 0.5:
		return -1.0
	return -2.2


func _shots() -> void:
	seed(1004)
	var scene: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var marks := [12.0, 35.0, 60.0]
	while not scene.game_over and marks.size() > 0:
		_steer(scene, "smart", 1.0 / 30.0)
		await process_frame
		if scene.elapsed >= marks[0]:
			root.get_texture().get_image().save_png("user://shot_%d.png" % int(marks[0]))
			print("t=%d count=%d bullets=%d enemies=%d x=%.2f" % [int(scene.elapsed), scene.count, scene.bullets.size(), scene.enemies.size(), scene.squad.position.x])
			marks.pop_front()
	quit()
