extends SceneTree
# Close-ups of the new toon character: lineup (idle, jog, celebrate, sad,
# swing pose with IK), front and side views.
func _init():
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var view: String = args[1] if args.size() > 1 else "front"
	var w := Node3D.new(); root.add_child(w)
	Look.setup(w, "day", 20.0)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); g.mesh = pm
	g.material_override = Character.material(Color("3f8f4f"), 0.9); w.add_child(g)
	var shirts := [Color("2f8fe0"), Color("ff7a3d"), Color("3fae5d"), Color("e86fa3"), Color("8d6fd6")]
	var toons: Array[Toon] = []
	for i in 5:
		var t := Toon.new()
		t.look_seed = 11 + i * 7
		t.shirt = shirts[i]
		if i == 1:
			t.trousers = Color("2b2f3a")
			t.shorts = Color("2b2f3a")
		w.add_child(t)
		t.position = Vector3(-2.4 + i * 1.2, 0, 0)
		t.rotation.y = PI # face the camera
		toons.append(t)
	await process_frame
	toons[2].react("cheer", 99)
	toons[3].react("sad", 99)
	toons[4].play("Jog_Fwd")
	var cam := Camera3D.new(); cam.fov = 30; w.add_child(cam); cam.current = true
	if view == "side":
		for t in toons: t.rotation.y = PI * 0.5
	if view == "close":
		cam.fov = 22
		cam.fov = 26
		cam.look_at_from_position(Vector3(-1.8, 1.0, 3.2), Vector3(-1.8, 0.75, 0))
	else:
		cam.look_at_from_position(Vector3(0, 1.0, 8.0), Vector3(0, 0.7, 0))
	for i in 40:
		await process_frame
		# racket-style swing pose on the last one via IK
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
