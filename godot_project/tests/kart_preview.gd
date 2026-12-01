extends SceneTree
# Close look at the go-kart model.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 10.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("6b7078"), 0.8); w.add_child(g)
	var k: Node3D = (load("res://assets/kart/kart.glb") as PackedScene).instantiate()
	w.add_child(k)
	for mi: MeshInstance3D in k.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(s)
			if m and m.resource_name == "Paint":
				var mm: StandardMaterial3D = m.duplicate()
				mm.albedo_color = Color("e8343a")
				mi.set_surface_override_material(s, mm)
			elif m and m.resource_name == "Accent":
				var ma: StandardMaterial3D = m.duplicate()
				ma.albedo_color = Color("ffd23c")
				mi.set_surface_override_material(s, ma)
	var cam := Camera3D.new(); cam.fov = 30; w.add_child(cam); cam.current = true
	var view := OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "34"
	match view:
		"side": cam.look_at_from_position(Vector3(4.5, 0.8, 0.0), Vector3(0, 0.25, 0))
		"top": cam.look_at_from_position(Vector3(0.01, 5, 0), Vector3(0, 0, 0))
		"rear": cam.look_at_from_position(Vector3(-2.0, 1.4, 2.8), Vector3(0, 0.25, 0))
		_: cam.look_at_from_position(Vector3(2.4, 1.3, -2.8), Vector3(0, 0.22, 0))
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
