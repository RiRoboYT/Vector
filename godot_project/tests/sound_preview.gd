extends SceneTree
# Sound settings screen.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var ui := CanvasLayer.new(); root.add_child(ui)
	var s := SoundScreen.new()
	ui.add_child(s)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
