extends SceneTree
# CPU vs CPU fight: rounds resolve, hits land, someone wins the match.
var g: FightGame
var t := 0.0
var _log := 0.0
var hits := 0


func _init():
	g = FightGame.new()
	g.difficulty = 1
	root.add_child(g)


func _process(delta: float) -> bool:
	t += delta
	_log += delta
	if _log > 5.0 and g.fighters.size() == 2:
		_log = 0.0
		var a := g.fighters[0]
		var b := g.fighters[1]
		print("[t=%3.0f] phase=%d round=%d wins=%s clock=%.0f  %s hp=%.0f x=%.2f st=%d m=%.0f | %s hp=%.0f x=%.2f st=%d m=%.0f" % [t, g.phase, g.round_no, str(g.wins), g.clock, a.id, a.hp, a.position.x, a.state, a.meter, b.id, b.hp, b.position.x, b.state, b.meter])
	if g.phase == FightGame.Phase.OVER and g.hud.results >= 0 or t > 400.0:
		print("[result] wins=%s phase=%d" % [str(g.wins), g.phase])
		print("PASS" if (g.wins[0] >= 2 or g.wins[1] >= 2) else "FAIL")
		return true
	return false
