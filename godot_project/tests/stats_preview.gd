extends SceneTree
# Session stats screen with sample data, and the sports menu buttons.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var which: String = OS.get_cmdline_user_args()[1]
	SessionStats.roster = null
	SessionStats.match_result("Bowling", ["Rafa", "Ines"], ["Ines"])
	SessionStats.best("Bowling", "best_score", "Ines", 187)
	SessionStats.best("Bowling", "best_score", "Rafa", 142)
	SessionStats.add("Bowling", "strikes", "Ines", 6)
	SessionStats.add("Bowling", "strikes", "Rafa", 3)
	SessionStats.match_result("Tennis", ["Rafa", "Ines"], ["Rafa"])
	SessionStats.best("Tennis", "fastest_serve", "Rafa", 163)
	SessionStats.best("Tennis", "fastest_serve", "Ines", 151)
	SessionStats.add("Tennis", "aces", "Rafa", 2)
	SessionStats.match_result("Table Tennis", ["Rafa", "Ines"], ["Ines"])
	SessionStats.best("Table Tennis", "longest_rally", "Ines", 14)
	SessionStats.best("Table Tennis", "longest_rally", "Rafa", 14)
	var ui := CanvasLayer.new(); root.add_child(ui)
	var s: Control = StatsScreen.new() if which == "stats" else SportsMenu.new()
	ui.add_child(s)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
