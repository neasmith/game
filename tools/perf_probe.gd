extends SceneTree
## Замер: сколько мс в кадр уходит на крыс при N штук.
##   godot --headless --path . --script tools/perf_probe.gd -- 1400 0
##   (число крыс, рой 0/1)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0])
	var swarm := args.size() > 1 and args[1] == "1"
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	game.bot_mode = true
	game.bot_swarm = swarm
	game.start_mode = Game.Mode.ROAD
	root.add_child(game)
	await process_frame
	game.start_run(7)
	game.state = Game.State.PAUSED
	var e := game.enemies
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var made := 0
	while e.n < count and made < count * 2:
		e.spawn(Enemies.Kind.NORMAL if rng.randf() < 0.8 else Enemies.Kind.FAST, rng.randf_range(-3.5, 3.5), rng.randf_range(-60.0, -8.0), 3)
		made += 1
	for j in e.n:
		e.hp[j] = 1e9
		e.speed[j] = 0.0
	var t_proc := 0
	var t_render := 0
	var frames := 60
	for f in frames:
		game.beam.update_from(game.squad)
		var t0 := Time.get_ticks_usec()
		e.process(1.0 / 60.0, game.beam, true)
		e.compact()
		var t1 := Time.get_ticks_usec()
		e.render(1.0 / 60.0)
		var t2 := Time.get_ticks_usec()
		t_proc += t1 - t0
		t_render += t2 - t1
	print("rats %d (swarm %s): process %.2f ms, render %.2f ms" % [e.n, str(swarm), t_proc / 1000.0 / frames, t_render / 1000.0 / frames])
	quit()
