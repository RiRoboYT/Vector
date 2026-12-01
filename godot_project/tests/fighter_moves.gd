extends SceneTree
# One fighter in several library poses (to pick the moves).
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var anims: Array = OS.get_cmdline_user_args()[1].split(",")
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 10.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("8a7560"), 0.8); w.add_child(g)
	var lib := AnimationLibrary.new()
	for path in ["res://assets/animations/UAL1_Standard.glb", "res://assets/animations/UAL2_Standard.glb"]:
		var src: Node = (load(path) as PackedScene).instantiate()
		var l: AnimationLibrary = (src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).get_animation_library(&"")
		for n in l.get_animation_list():
			if not lib.has_animation(n):
				lib.add_animation(n, l.get_animation(n))
	for i in anims.size():
		var f: Node3D = (load("res://assets/fighters/darius.glb") as PackedScene).instantiate()
		w.add_child(f)
		f.position = Vector3(-(anims.size() - 1) * 0.9 + i * 1.8, 0, 0)
		f.rotation.y = 0.6
		var ap := AnimationPlayer.new()
		f.add_child(ap)
		ap.add_animation_library(&"", lib)
		var parts: Array = str(anims[i]).split("@")
		ap.play(parts[0])
		ap.seek(float(parts[1]) if parts.size() > 1 else 0.3, true)
		ap.pause()
		var lab := Label3D.new(); lab.text = parts[0]; lab.font_size = 48; lab.position = Vector3(0, 2.15, 0); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; f.add_child(lab)
	var cam := Camera3D.new(); cam.fov = 40; w.add_child(cam); cam.current = true
	cam.look_at_from_position(Vector3(0, 1.4, 6.5 + anims.size() * 0.6), Vector3(0, 1.0, 0))
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
