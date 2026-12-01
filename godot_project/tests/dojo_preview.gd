extends SceneTree
# Dojo stage with two fighters in stance (camera like the game).
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var view: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "game"
	var d := Dojo.new()
	root.add_child(d)
	var lib := AnimationLibrary.new()
	for path in ["res://assets/animations/UAL1_Standard.glb", "res://assets/animations/UAL2_Standard.glb"]:
		var src: Node = (load(path) as PackedScene).instantiate()
		var l: AnimationLibrary = (src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).get_animation_library(&"")
		for n in l.get_animation_list():
			if not lib.has_animation(n):
				lib.add_animation(n, l.get_animation(n))
	for i in 2:
		var f: Node3D = (load("res://assets/fighters/%s.glb" % ["ryo", "mei"][i]) as PackedScene).instantiate()
		d.add_child(f)
		f.position = Vector3(-1.3 + i * 2.6, 0, 0)
		f.rotation.y = PI * 0.5 if i == 0 else -PI * 0.5
		var ap := AnimationPlayer.new()
		f.add_child(ap)
		ap.add_animation_library(&"", lib)
		ap.play("Sword_Idle")
		ap.seek(0.3 + i * 0.4, true)
	var cam := Camera3D.new(); cam.fov = 40; root.add_child(cam); cam.current = true
	if view == "wide":
		cam.fov = 60
		cam.look_at_from_position(Vector3(0, 2.6, 8.5), Vector3(0, 1.4, -3))
	else:
		cam.look_at_from_position(Vector3(0, 1.55, 6.0), Vector3(0, 1.05, 0))
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
