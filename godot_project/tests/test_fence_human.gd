extends SceneTree
# A simulated phone fencer vs the CPU: advances, swings when in reach,
# sometimes lunges with B.
var game: FenceGame
func _init():
	root.add_child(Pad.new())
	root.add_child(Sfx.new())
	var roster := Players.new()
	var p := Players.Player.new(); p.pid = "sim"; p.name = "Tester"
	roster.players.append(p)
	var ph := Players.Phone.new(); ph.pid = "sim"; ph.cid = 1
	ph.motion = MotionInput.new(); root.add_child(ph.motion)
	roster.phones["sim"] = ph
	game = FenceGame.new()
	game.roster = roster
	game.touches_to = 5
	root.add_child(game)
	var elapsed := 0.0
	var next := 1.0
	while elapsed < 300.0 and game.phase != FenceGame.Phase.OVER:
		await process_frame
		var dt := root.get_process_delta_time()
		elapsed += dt
		if game.phase != FenceGame.Phase.BOUT:
			continue
		var dist: float = absf(game.fencers[1].global_position.x - game.fencers[0].global_position.x)
		roster.phone_button.emit("sim", Pad.RIGHT, dist > 2.0)
		next -= dt
		if next <= 0.0 and dist < 2.3:
			next = randf_range(0.6, 1.4)
			if randf() < 0.3:
				roster.phone_button.emit("sim", Pad.B, true)
			else:
				for k in 6:
					ph.motion.gyro_sample.emit(0.0, 700.0 * [0.4, 0.8, 1.0, 0.7, 0.3, 0.1][k], 0.0, 0.0)
					await process_frame
	print("[test] human bout done after %.0fs  touches %d-%d" % [elapsed, game.touches[0], game.touches[1]])
	quit()
