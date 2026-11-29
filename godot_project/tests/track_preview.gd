extends SceneTree
# Neon City track views: start line (kart height), aerial, tunnel, highway.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var view: String = OS.get_cmdline_user_args()[1]
	var t0 := Time.get_ticks_msec()
	var tr := KartTrack.new()
	root.add_child(tr)
	await process_frame
	print("[track] built in %d ms, length %.0f m" % [Time.get_ticks_msec() - t0, tr.length])
	var cam := Camera3D.new(); cam.fov = 70; root.add_child(cam); cam.current = true
	var at := {"start": -12.0, "tunnel": 0.19, "highway": 0.4, "sbend": 0.78}
	if view == "aerial":
		cam.fov = 60
		cam.look_at_from_position(Vector3(40, 230, 160), Vector3(40, 0, -110))
	else:
		var s: float = at[view] if at[view] < 0.0 else at[view] * tr.length
		var f := tr.frame(s)
		cam.look_at_from_position(f.origin + f.basis.y * 2.2 + f.basis.z * 5.0, f.origin - f.basis.z * 12.0 + f.basis.y * 1.0)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
