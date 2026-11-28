extends SceneTree
# CPU vs CPU fencing bout; prints every touch.
func _init():
	root.add_child(Pad.new())
	root.add_child(Sfx.new())
	var game := FenceGame.new()
	game.roster = Players.new()
	game.touches_to = 5
	root.add_child(game)
	var elapsed := 0.0
	var parries := 0
	while elapsed < 300.0 and game.phase != FenceGame.Phase.OVER:
		await process_frame
		elapsed += root.get_process_delta_time()
	print("[test] done after %.0fs  touches %d-%d  phase %d" % [elapsed, game.touches[0], game.touches[1], game.phase])
	quit()
