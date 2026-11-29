extends SceneTree
# Karts with drivers on the start grid (seat fit, helmet, hands on wheel).
func _init():
	var out: String = OS.get_cmdline_user_args()[0]
	var view: String = OS.get_cmdline_user_args()[1]
	var tr := KartTrack.new()
	root.add_child(tr)
	await process_frame
	var cols := [Color("e8343a"), Color("31b8e8"), Color("4cc76a")]
	var karts: Array[Kart] = []
	for i in 3:
		var k := Kart.new()
		k.color = cols[i]
		k.accent = Color("ffd23c")
		k.look_seed = 30 + i * 11
		root.add_child(k)
		var f := tr.frame(-8.0 - i * 4.0)
		k.global_transform = Transform3D(Basis.looking_at(-f.basis.z, Vector3.UP), f.origin + f.basis.x * (i - 1) * 3.0 + Vector3(0, 0.2, 0))
		karts.append(k)
	var cam := Camera3D.new(); cam.fov = 45; root.add_child(cam); cam.current = true
	for i in 30:
		await process_frame
	var k0 := karts[0]
	var p := k0.global_position
	var b := k0.global_basis
	if view == "side":
		cam.look_at_from_position(p + b.x * 3.2 + Vector3(0, 1.0, 0) - b.z * 0.6, p + Vector3(0, 0.55, 0))
	elif view == "chase":
		cam.fov = 70
		cam.look_at_from_position(p + b.z * 5.0 + Vector3(0, 2.0, 0), p - b.z * 4.0 + Vector3(0, 0.6, 0))
	else:
		cam.look_at_from_position(p - b.z * 3.6 + b.x * 1.8 + Vector3(0, 1.3, 0), p + Vector3(0, 0.6, 0))
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
