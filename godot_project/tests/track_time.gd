extends SceneTree
func _init():
	var t0 := Time.get_ticks_msec()
	var tr := KartTrack.new()
	root.add_child(tr)
	await process_frame
	print("[track] built in %d ms, length %.0f m, buildings %d, mm nodes %d" % [Time.get_ticks_msec() - t0, tr.length, tr._occupied.size(), tr.find_children("*", "MultiMeshInstance3D", false, false).size()])
	var n := 0
	for mmi: MultiMeshInstance3D in tr.find_children("*", "MultiMeshInstance3D", false, false):
		n += mmi.multimesh.instance_count
	print("instances ", n)
	quit()
