extends SceneTree
# Face close-ups: neutral, happy, sad.
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 20.0)
	var toons: Array[Toon] = []
	for i in 3:
		var t := Toon.new()
		t.look_seed = [3, 25, 47][i]
		t.shirt = [Color("2f8fe0"), Color("ff7a3d"), Color("3fae5d")][i]
		w.add_child(t)
		t.position = Vector3(-0.75 + i * 0.75, 0, 0)
		t.rotation.y = PI
		toons.append(t)
	await process_frame
	toons[1].mood = 1.0
	toons[2].mood = -1.0
	for t in toons:
		t.anim.play("A_TPose")
		t.anim.speed_scale = 0.0
	var cam := Camera3D.new(); cam.fov = 24; w.add_child(cam); cam.current = true
	cam.look_at_from_position(Vector3(0, 1.22, 2.6), Vector3(0, 1.05, 0))
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
