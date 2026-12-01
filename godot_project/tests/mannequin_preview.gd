extends SceneTree
# The stylised mannequin from the animation library, posed with a few animations.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 20.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("2f6fc4"), 0.8); w.add_child(g)
	var anims := ["Idle", "Sword_Idle", "Jog_Fwd", "Dance", "Punch_Cross"]
	var cols := [Color("2f8fe0"), Color("ff7a3d"), Color("3fae5d"), Color("e86fa3"), Color("f5d33b")]
	for i in anims.size():
		var c: Node3D = (load("res://assets/animations/UAL1_Standard.glb") as PackedScene).instantiate()
		w.add_child(c)
		c.position = Vector3(-3.2 + i * 1.6, 0, 0)
		for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var m := Character.material(cols[i] if s == 0 else Color(0.95, 0.95, 0.97), 0.5)
				mi.set_surface_override_material(s, m)
		var ap: AnimationPlayer = c.find_children("*", "AnimationPlayer", true, false)[0]
		ap.play(anims[i])
		ap.seek(0.5 + i * 0.3, true)
	var cam := Camera3D.new(); cam.fov = 36; w.add_child(cam); cam.current = true
	cam.look_at_from_position(Vector3(0, 1.4, 7.5), Vector3(0, 0.95, 0))
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
