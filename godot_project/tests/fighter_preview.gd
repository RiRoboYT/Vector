extends SceneTree
# The four fighters side by side, playing library animations.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var anim_name: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "Idle"
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 10.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("8a7560"), 0.8); w.add_child(g)
	var src: Node = (load("res://assets/animations/UAL1_Standard.glb") as PackedScene).instantiate()
	var lib: AnimationLibrary = (src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).get_animation_library(&"")
	print(lib.get_animation_list())
	var names := ["ryo", "darius", "mei", "nia"]
	for i in 4:
		var f: Node3D = (load("res://assets/fighters/%s.glb" % names[i]) as PackedScene).instantiate()
		w.add_child(f)
		f.position = Vector3(-2.4 + i * 1.6, 0, 0)
		var ap := AnimationPlayer.new()
		f.add_child(ap)
		ap.add_animation_library(&"", lib)
		ap.root_node = ap.get_path_to(f)
		if lib.has_animation(anim_name):
			ap.play(anim_name)
			ap.seek(0.4 + i * 0.1, true)
	var cam := Camera3D.new(); cam.fov = 30; w.add_child(cam); cam.current = true
	if OS.get_cmdline_user_args().size() > 2:
		cam.fov = 12
		cam.look_at_from_position(Vector3(-0.8, 1.65, 3.5), Vector3(-0.8, 1.55, 0))
	else:
		cam.look_at_from_position(Vector3(0, 1.3, 8.5), Vector3(0, 1.0, 0))
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
