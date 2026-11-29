extends SceneTree
# Close-up of a Kart node (driver fit) in daylight.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var view: String = OS.get_cmdline_user_args()[1]
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 10.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("6b7078"), 0.8); w.add_child(g)
	var k := Kart.new()
	k.color = Color("e8343a"); k.accent = Color("ffd23c"); k.look_seed = 41
	w.add_child(k)
	var cam := Camera3D.new(); cam.fov = 30; w.add_child(cam); cam.current = true
	match view:
		"side": cam.look_at_from_position(Vector3(4.2, 0.9, 0.0), Vector3(0, 0.5, 0))
		"front": cam.look_at_from_position(Vector3(1.5, 1.2, -3.8), Vector3(0, 0.55, 0))
		_: cam.look_at_from_position(Vector3(-2.2, 1.6, 3.2), Vector3(0, 0.5, 0))
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
