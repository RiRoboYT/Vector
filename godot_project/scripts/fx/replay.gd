class_name Replay
extends Node
## Match highlight: records the last few seconds of the match (camera, ball,
## props, physics bodies and every toon's posed skeleton) at 30 Hz. Games
## `mark()` big moments (strike, ace, long rally, touch, six); the best one is
## kept and `play_best()` shows it in slow motion at the end of the match,
## with a REPLAY banner. Skippable through the game's skip vote.

signal finished

const HZ := 30.0
const KEEP := 6.0 # seconds in the ring buffer
const BEFORE := 3.6 # seconds of a marked moment before the mark
const AFTER := 1.2 # ... and after it
const SLOW := 0.5

var camera: Camera3D
var playing := false
var best_label := ""

var _nodes: Array[Node3D] = []
var _toons: Array[Toon] = []
var _frames: Array = [] # ring of {t, n: [Transform3D], c: Transform3D, fov, s: [[root, PackedArray of Transform3D]]}
var _t := 0.0
var _acc := 0.0
var _pending := [] # [due_t, score, label]
var _best: Array = []
var _best_score := -1.0
var _best_setup := Callable()
var _play_t := 0.0
var _banner: Label
var _done_cb := Callable()


func track(n: Node3D) -> void:
	if n and not _nodes.has(n):
		_nodes.append(n)


func track_toon(t: Toon) -> void:
	if t and not _toons.has(t):
		_toons.append(t)


## A highlight candidate happened just now (score: bigger = better).
## `setup` runs before the replay plays (e.g. dress the shared bowler as the
## player who made the shot).
func mark(score: float, label: String, setup := Callable()) -> void:
	if playing:
		return
	_pending.append([_t + AFTER, score, label, setup])


func has_highlight() -> bool:
	return not _best.is_empty() or not _pending.is_empty()


func _process(delta: float) -> void:
	if playing:
		_play(delta)
		return
	_t += delta
	_acc += delta
	if _acc >= 1.0 / HZ:
		_acc = fmod(_acc, 1.0 / HZ)
		_record()
	for p in _pending.duplicate():
		if _t >= float(p[0]):
			_pending.erase(p)
			if float(p[1]) > _best_score:
				_best_score = float(p[1])
				best_label = str(p[2])
				_best_setup = p[3]
				_best = _frames.filter(func(f): return float(f.t) >= _t - BEFORE - AFTER)


func _record() -> void:
	var f := {"t": _t, "n": [], "s": []}
	for n in _nodes:
		f.n.append(n.global_transform if is_instance_valid(n) and n.is_inside_tree() else Transform3D())
	if camera and is_instance_valid(camera):
		f["c"] = camera.global_transform
		f["fov"] = camera.fov
	for t in _toons:
		var poses: Array[Transform3D] = []
		if is_instance_valid(t) and t.skeleton:
			var sk := t.skeleton
			for i in sk.get_bone_count():
				poses.append(sk.get_bone_global_pose(i)) # final (posed by IK) pose
			f.s.append([t.global_transform, poses])
		else:
			f.s.append([])
	_frames.append(f)
	while not _frames.is_empty() and float(_frames[0].t) < _t - KEEP:
		_frames.pop_front()


## Play the best marked moment, then call `then` (immediately if none).
func play_best(then: Callable) -> void:
	# a moment marked a split second before the end still counts
	for p in _pending:
		if float(p[1]) > _best_score:
			_best_score = float(p[1])
			best_label = str(p[2])
			_best_setup = p[3]
			_best = _frames.filter(func(f): return float(f.t) >= _t - BEFORE - AFTER)
	_pending.clear()
	if _best.size() < 10 or OS.get_cmdline_user_args().has("--no-replay"):
		then.call()
		return
	_done_cb = then
	print("[replay] %s  (%d frames, %.1f s)" % [best_label, _best.size(), float(_best[-1].t) - float(_best[0].t)])
	if _best_setup.is_valid():
		_best_setup.call()
	playing = true
	_play_t = 0.0
	# freeze the live scene: animation, IK and physics stop driving it
	for t in _toons:
		if is_instance_valid(t):
			t.anim.active = false
			t._ik.active = false
	for n in _nodes:
		if is_instance_valid(n) and n is RigidBody3D:
			(n as RigidBody3D).freeze = true
	_show_banner()


func skip() -> void:
	if playing:
		_end()


func _play(delta: float) -> void:
	_play_t += delta * SLOW
	var t0 := float(_best[0].t)
	var t := t0 + _play_t
	if t >= float(_best[-1].t):
		_end()
		return
	# frames around t
	var k := 0
	while k < _best.size() - 2 and float(_best[k + 1].t) <= t:
		k += 1
	var a: Dictionary = _best[k]
	var b: Dictionary = _best[k + 1]
	var w := clampf((t - float(a.t)) / maxf(float(b.t) - float(a.t), 0.001), 0.0, 1.0)
	for i in _nodes.size():
		var n := _nodes[i]
		if is_instance_valid(n) and i < a.n.size():
			n.global_transform = (a.n[i] as Transform3D).interpolate_with(b.n[i], w)
	if camera and a.has("c"):
		camera.global_transform = (a.c as Transform3D).interpolate_with(b.c, w)
		camera.fov = lerpf(a.fov, b.fov, w)
	for i in _toons.size():
		var tn := _toons[i]
		if not is_instance_valid(tn) or i >= a.s.size() or (a.s[i] as Array).is_empty() or (b.s[i] as Array).is_empty():
			continue
		tn.global_transform = (a.s[i][0] as Transform3D).interpolate_with(b.s[i][0], w)
		var sk := tn.skeleton
		var pa: Array = a.s[i][1]
		var pb: Array = b.s[i][1]
		for bi in mini(sk.get_bone_count(), pa.size()):
			var g: Transform3D = (pa[bi] as Transform3D).interpolate_with(pb[bi], w)
			var parent := sk.get_bone_parent(bi)
			var local := g if parent < 0 else (pa[parent] as Transform3D).interpolate_with(pb[parent], w).affine_inverse() * g
			sk.set_bone_pose(bi, local)
	if _banner:
		_banner.modulate.a = 0.75 + 0.25 * sin(_play_t * 6.0)
	var shot := OS.get_environment("VS_REPLAY_SHOT") # test helper
	if shot != "" and _play_t > 1.6 and not has_meta("shot"):
		set_meta("shot", true)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		print("[replay] screenshot ", shot)


func _show_banner() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_banner = UI.label("REPLAY  ·  " + best_label, 44, UI.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.add_theme_color_override("font_outline_color", Color("e8343a"))
	_banner.add_theme_constant_override("outline_size", 12)
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.position.y = 120
	layer.add_child(_banner)


func _end() -> void:
	playing = false
	if _banner:
		_banner.get_parent().queue_free()
		_banner = null
	var cb := _done_cb
	_done_cb = Callable()
	finished.emit()
	if cb.is_valid():
		cb.call()
