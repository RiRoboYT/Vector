extends SceneTree
# Table tennis ball physics checks.
func _init():
	var from := Vector3(0.2, 1.0, 1.9) # behind the near end, hip height
	for c in [["drive, topspin", 14.0, 150.0], ["drive, flat", 14.0, 0.0], ["push, backspin", 7.0, -120.0], ["loop, heavy top", 12.0, 300.0], ["smash", 24.0, 60.0]]:
		var dir := Vector3(0, 0, -1)
		var w: Vector3 = TTBall.topspin_axis(dir) * float(c[2])
		var tgt := Vector3(-0.3, TTBall.TABLE_Y, -0.9)
		var r: Dictionary = TTBall.solve_shot(from, tgt, c[1], w)
		var l: Dictionary = TTBall.simulate_landing(from, r.v, w)
		print("%-18s %4.1f m/s spin %4.0f rad/s  lands (%.2f, %.2f) on table %s  net ok %s  flight %.2f s  elev %.1f" % [c[0], c[1], c[2], l.pos.x, l.pos.z, l.on_table, l.net_ok, l.t, rad_to_deg(asin(r.v.y / r.v.length()))])
	# bounce behaviour: same incoming ball, topspin vs backspin
	for s in [200.0, 0.0, -200.0]:
		var v := Vector3(0, -2.5, -6.0)
		var w: Vector3 = TTBall.topspin_axis(Vector3(0, 0, -1)) * s
		var r2: Array = TTBall._bounce(v, w, TTBall.E_TABLE, TTBall.MU_TABLE)
		print("bounce spin %+5.0f: out vz %.2f vy %.2f  (forward speed %s)" % [s, r2[0].z, r2[0].y, "kept/kicks" if r2[0].z < -6.0 else "checks"])
	# sidespin curve
	var ws := Vector3(0, 150, 0)
	var r3: Dictionary = TTBall.simulate_landing(from, Vector3(0, 2.0, -10.0), ws)
	var r4: Dictionary = TTBall.simulate_landing(from, Vector3(0, 2.0, -10.0), Vector3.ZERO)
	print("sidespin +150 rad/s curves x by %.2f m" % (r3.pos.x - r4.pos.x))
	quit()
