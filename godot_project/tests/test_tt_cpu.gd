extends SceneTree
# CPU vs CPU table tennis; prints every point.
func _init():
	root.add_child(Pad.new())
	root.add_child(Sfx.new())
	var game := TTGame.new()
	game.roster = Players.new()
	game.points_to = int(OS.get_environment("VS_POINTS")) if OS.get_environment("VS_POINTS") != "" else 11
	game.difficulty = 1
	root.add_child(game)
	var elapsed := 0.0
	while elapsed < 600.0 and game.phase != TTGame.Phase.OVER:
		await process_frame
		elapsed += root.get_process_delta_time()
	print("[test] done after %.0fs  games %d-%d  phase %d" % [elapsed, game.score.games[0], game.score.games[1], game.phase])
	quit()
