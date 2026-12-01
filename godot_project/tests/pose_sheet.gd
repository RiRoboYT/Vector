extends SceneTree
# Fighters frozen in hand-keyed fight poses: -- out.png fighter anim@t,anim@t,... [yaw]
func _init():
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var who: String = args[1]
	var anims: Array = args[2].split(",")
	var yaw := float(args[3]) if args.size() > 3 else 1.2
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 10.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("8a7560"), 0.8); w.add_child(g)
	var cols := anims.size()
	for i in anims.size():
		var f: Node3D = (load("res://assets/fighters/%s.glb" % who) as PackedScene).instantiate()
		w.add_child(f)
		var r := i / cols
		var c := i % cols
		f.position = Vector3(-(cols - 1) * 0.8 + c * 1.6, 0, 0)
		f.rotation.y = yaw
		var sk: Skeleton3D = f.find_children("*", "Skeleton3D", true, false)[0]
		var ap := AnimationPlayer.new()
		f.add_child(ap)
		ap.add_animation_library(&"", FightPoses.library(sk, who, str(f.get_path_to(sk))))
		var parts: Array = str(anims[i]).split("@")
		ap.play(parts[0])
		ap.seek((float(parts[1]) if parts.size() > 1 else 0.0) + 0.001, true)
		ap.pause()
		var lab := Label3D.new(); lab.text = str(anims[i]); lab.font_size = 40; lab.position = Vector3(0, 2.1, 0); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; f.add_child(lab)
	var rows := (anims.size() + cols - 1) / cols
	var cam := Camera3D.new(); cam.fov = 38; w.add_child(cam); cam.current = true
	cam.look_at_from_position(Vector3(0, 1.3, 1.6 + cols * 0.95), Vector3(0, 0.95, 0))
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
