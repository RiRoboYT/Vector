extends SceneTree
# 8 CPU karts race N laps on Neon City. Checks they all get round, logs
# progress, respawns and items. Run: godot --headless --fixed-fps 60 --script tests/test_kart_cpu.gd
var g: KartGame
var t := 0.0
var _log_t := 0.0
var respawns := 0


func _init():
	var laps := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--laps="):
			laps = int(a.get_slice("=", 1))
	g = KartGame.new()
	g.laps = laps
	g.difficulty = 1
	root.add_child(g)


func _process(delta: float) -> bool:
	t += delta
	if g.items and not g.items.used.is_connected(_used):
		g.items.used.connect(_used)
	_log_t += delta
	if _log_t > 10.0 and not g.karts.is_empty():
		_log_t = 0.0
		var s := "[t=%3.0f] " % t
		for k in g.karts:
			s += "%s L%d %3.0f%% %2.0fm/s %s| " % [k.racer_name, k.lap, 100.0 * k.progress / g.track.length, k.speed, ("P%d " % k.place)]
		print(s)
	if g.phase == KartGame.Phase.OVER or t > 400.0:
		print("[result] phase=%d time=%.1f" % [g.phase, g.race_time])
		for i in g.finish_order.size():
			var k := g.finish_order[i]
			print("  %d. %s  %.2f" % [i + 1, k.racer_name, k.finish_time])
		print("PASS" if g.phase == KartGame.Phase.OVER and g.finish_order.size() == 8 and g.finish_order[0].finish_time > 0.0 else "FAIL")
		return true
	return false


func _used(k: Kart, item: String) -> void:
	print("  item: %s used %s" % [k.racer_name, item])
