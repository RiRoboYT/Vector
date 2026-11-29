extends SceneTree
# Music / ambience / crowd players load, loop and route to their buses.
func _init():
	var s := Sfx.new()
	root.add_child(s)
	await process_frame
	Sfx.music("menu")
	Sfx.ambience("stadium", 0.8)
	for i in 30: await process_frame
	Sfx.crowd("cheer", 1.0)
	await process_frame
	var ok := true
	var mp: AudioStreamPlayer = s._music[s._music_cur]
	print("buses: ", Sfx.BUS.values().map(func(b): return AudioServer.get_bus_index(b)))
	print("music playing=%s bus=%s loop=%s len=%.1f" % [mp.playing, mp.bus, (mp.stream as AudioStreamOggVorbis).loop, mp.stream.get_length()])
	print("ambience playing=%s bus=%s" % [s._amb.playing, s._amb.bus])
	print("cheer playing=%s" % s._react.any(func(p): return p.playing))
	ok = mp.playing and s._amb.playing and s._react.any(func(p): return p.playing) and (mp.stream as AudioStreamOggVorbis).loop
	Sfx.music("alley")
	for i in 120: await process_frame
	print("after switch: cur=%s playing=%s other_vol=%.1f" % [s._music[s._music_cur].stream.resource_path, s._music[s._music_cur].playing, s._music[1 - s._music_cur].volume_db])
	Sfx.set_volume(0.3, "music")
	print("music bus db=%.1f" % AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")))
	Sfx.set_volume(0.7, "music")
	print("PASS" if ok else "FAIL")
	quit()
