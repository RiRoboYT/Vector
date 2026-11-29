extends SceneTree
func _init():
	var tr := KartTrack.new()
	root.add_child(tr)
	await process_frame
	for f in [0.30, 0.33, 0.36, 0.38, 0.39, 0.40, 0.42, 0.45, 0.5]:
		var fr := tr.frame(f * tr.length)
		print("%.2f  pos %s  fwd %s  tunnel=%s" % [f, fr.origin, -fr.basis.z, tr._in_tunnel(f * tr.length)])
	var k := Kart.new()
	root.add_child(k)
	var s := 0.36 * tr.length
	var fr2 := tr.frame(s)
	k.global_transform = Transform3D(Basis(Vector3.UP, atan2(fr2.basis.z.x, fr2.basis.z.z)), fr2.origin + Vector3(0, 0.3, 0))
	k.frozen = false
	for i in 360:
		k.steer_in = 0.0
		var f3 := tr.frame(tr.progress(k.global_position) + 10.0)
		var local := k.global_transform.affine_inverse() * f3.origin
		k.steer_in = clampf(atan2(local.x, -local.z) * 2.6, -1, 1)
		await physics_frame
		if i % 20 == 0:
			var hits := []
			for c in k.get_slide_collision_count():
				var col := k.get_slide_collision(c)
				hits.append("%s n=%s" % [col.get_collider().get_class() + ":" + str(col.get_collider().collision_layer), col.get_normal().snapped(Vector3.ONE * 0.01)])
			print("%3d  s=%.0f (%.3f) pos %s speed %.1f floor=%s  %s" % [i, tr.progress(k.global_position), tr.progress(k.global_position) / tr.length, k.global_position.snapped(Vector3.ONE * 0.1), k.speed, k.is_on_floor(), hits])
	quit()
