extends SceneTree
# Boy / girl looks side by side (front), for the player setup feature.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 20.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("3f8f4f"), 0.9); w.add_child(g)
	var cols := [Players.COLORS[0], Players.COLORS[1], Players.COLORS[2], Players.COLORS[3], Players.COLORS[4], Players.COLORS[5]]
	for i in 6:
		var t := Toon.new()
		var rng := RandomNumberGenerator.new(); rng.seed = 40 + i
		t.avatar = Toon.random_avatar("girl" if i % 2 == 1 else "boy", rng)
		t.shirt = cols[i]
		w.add_child(t)
		t.position = Vector3(-2.5 + i * 1.0, 0, 0)
		t.rotation.y = PI
	var cam := Camera3D.new(); cam.fov = 30; w.add_child(cam); cam.current = true
	if OS.get_cmdline_user_args().size() > 1:
		cam.fov = 14
		cam.look_at_from_position(Vector3(-1.0, 1.0, 5.0), Vector3(-1.0, 0.85, 0))
	else:
		cam.look_at_from_position(Vector3(0, 1.0, 7.0), Vector3(0, 0.75, 0))
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
