extends SceneTree
# Gameplay screenshots of the fight at its big moments (needs a display):
#   godot --script tests/fight_shots.gd -- <out_prefix>
var g: FightGame
var out := ""
var t := 0.0
var shots := {}
var _phase := -1
var _pt := 0.0
var _closeup := -1 # fighter index to frame tightly
var _wide := false
var _busy := false


func _init():
	out = OS.get_cmdline_user_args()[0]
	g = FightGame.new()
	g.difficulty = 2
	root.add_child(g)
	g.cam_override = _cam


func _cam() -> Array:
	if _closeup < 0 or g.fighters.size() < 2:
		return []
	var f := g.fighters[_closeup]
	var head := f.bone_world("Head") + Vector3(0, 0.07, 0)
	var side := -1.0 if f.facing > 0 else 1.0
	return [head + Vector3(0.55 * -side * 0.0 + f.facing * 0.55, 0.02, 0.5), head]


func _snap(name: String) -> void:
	if shots.has(name) or _busy:
		return
	_busy = true
	shots[name] = true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s.png" % [out, name])
	print("[shot] ", name, " t=", t)
	_closeup = -1
	_busy = false


func _process(delta: float) -> bool:
	t += delta
	if g.fighters.size() < 2:
		return false
	if g.phase != _phase:
		_phase = g.phase
		_pt = 0.0
		if g.phase == FightGame.Phase.CALL:
			for f in g.fighters:
				f.hp = 45.0 # quick rounds
	_pt += delta
	var a := g.fighters[0]
	var b := g.fighters[1]
	match g.phase:
		FightGame.Phase.FIGHT:
			if _pt > 1.0 and not shots.has("fight"):
				_snap("fight")
			for i in 2:
				var w = g.fighters[i].wounds
				if w and w.head_dmg > 30.0 and not shots.has("wounds%d" % g.round_no) and g.fighters[i].state in [Fighter.S.IDLE, Fighter.S.WALK, Fighter.S.BLOCK]:
					_closeup = i
					_snap.call_deferred("wounds%d" % g.round_no)
			if a.state == Fighter.S.HIT and b.state == Fighter.S.ATTACK or b.state == Fighter.S.HIT and a.state == Fighter.S.ATTACK:
				if a.t < 0.1 or b.t < 0.1:
					_snap("hit%d" % g.round_no)
		FightGame.Phase.KO:
			if _pt > 0.15:
				_snap("ko%d_a" % g.round_no)
			if _pt > 0.8:
				_snap("ko%d_b" % g.round_no)
			if _pt > 2.6:
				_snap("ko%d_c" % g.round_no)
		FightGame.Phase.ROUND_END:
			if _pt > 1.0:
				_closeup = g._ko_side
				_snap.call_deferred("win%d" % g.round_no)
	if g.phase == FightGame.Phase.OVER or t > 600.0 or g.round_no > 3:
		print("done ", shots.keys())
		return true
	return false
