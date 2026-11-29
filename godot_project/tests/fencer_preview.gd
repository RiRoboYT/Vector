extends SceneTree
# Side view of two fencers en garde (pose check).
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 20.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("5a6070"), 0.9); w.add_child(g)
	for i in 2:
		var f := Fencer.new()
		f.setup(i, Color.RED if i == 0 else Color.GREEN, "F%d" % i, 5 + i * 9)
		w.add_child(f)
		f.position = Vector3(-1.2 + i * 2.4, 0, 0)
		if OS.get_cmdline_user_args().size() > 2:
			f.character.stance_anim = OS.get_cmdline_user_args()[2]
	var cam := Camera3D.new(); cam.fov = 30; w.add_child(cam); cam.current = true
	if OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "behind":
		cam.look_at_from_position(Vector3(-4.5, 2.2, 1.0), Vector3(1, 0.8, 0))
	else:
		cam.look_at_from_position(Vector3(0, 1.1, 7.0), Vector3(0, 0.85, 0))
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
