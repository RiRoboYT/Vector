class_name FenceGame
extends Node3D
## Fencing duel. Your phone is the épée: the blade copies the phone.
##   Slash: swing the phone in any direction.
##   Guard: hold the blade still ACROSS the line of an incoming slash
##          (horizontal blade stops a vertical cut, upright stops a side cut).
##   Lunge: tap B for a fast straight thrust (beats guards, but can be parried
##          by any quick swing just before it lands - a "beat").
##   Footwork: hold ◀ to retreat, ▶ to advance.
## A parried attacker is left open for a moment: riposte! Clean hits score a
## touch; hits landing together are a double touch (both score, like épée);
## stepping off the end of the piste gives your opponent a touch.
## Fencer 0 = left end (faces +X), fencer 1 = right end.

signal finished(action: String)
signal phone_message(data: Dictionary)

enum Phase { INTRO, EN_GARDE, BOUT, TOUCH, OVER }

const COLORS := [Color("e8343a"), Color("2fd16b")] # red left, green right (like the lights)
const CPU_NAMES := ["Rafa", "Inés"]
const SWING_START := 300.0
const SLASH_REACH := 2.35
const LUNGE_REACH := 3.4
const MOVE_SPEED := 1.7
const DOUBLE_WINDOW := 0.08

var roster: Players
var touches_to := 5
var difficulty := 1

var hall: FenceHall
var fencers: Array[Fencer] = []
var hud: FenceHud
var camera: Camera3D
var replay: Replay
var names := ["Red", "Green"]
var touches := [0, 0]
var phase := Phase.INTRO
var _t := 0.0
var _clock := 0.0

# per-fencer combat state
var _attack: Array = [{}, {}] # {kind, dir (Vector2 in attacker frame), due (s), wind}
var _last_swing := [-9.0, -9.0] # clock time of the last swing (for beat parries)
var _swings := {}
var _cpu_next := [1.5, 1.5]
var _cpu_guard := [Vector2(1, 0), Vector2(1, 0)]
var _tele: Array = [null, null] # incoming attack telegraph per defender: {dir, k}
var _pending_points := []
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _split_on := false
var _split_cams: Array[Camera3D] = []


func _ready() -> void:
	hall = FenceHall.new()
	add_child(hall)
	var humans: Array = roster.players.duplicate() if roster else []
	if OS.get_cmdline_user_args().has("--cpu-vs-cpu"):
		humans.clear()
	for i in 2:
		var f := Fencer.new()
		var nm: String = humans[i].name if i < humans.size() else CPU_NAMES[i]
		f.setup(i, COLORS[i], nm, Character.seed_for(nm))
		f.pid = humans[i].pid if i < humans.size() else ""
		f.lefty = i < humans.size() and bool(humans[i].get_meta("left", false))
		add_child(f)
		fencers.append(f)
		names[i] = nm if f.pid != "" else "CPU " + nm
	camera = Camera3D.new()
	camera.fov = 55.0
	camera.near = 0.05
	add_child(camera)
	camera.current = true
	hud = FenceHud.new()
	hud.game = self
	add_child(hud)
	hud.play_again.connect(func(): finished.emit("again"))
	hud.to_menu.connect(func(): finished.emit("menu"))
	if roster:
		roster.phone_button.connect(_on_button)
		for ph: Players.Phone in roster.phones.values():
			var pid := ph.pid
			ph.motion.gyro_sample.connect(func(t, rx, ry, rz): _on_gyro(pid, t, rx, ry, rz))
			_msg(pid, {"type": "layout", "dpad": false})
	_reset_positions()
	_setup_split.call_deferred()
	hud.big_message("First to %d touches" % touches_to, false)
	_update_board()
	_start_replay_recording()


func is_human(f: Fencer) -> bool:
	return f.pid != ""


func _now() -> float:
	return _clock


func _reset_positions() -> void:
	for i in 2:
		var f := fencers[i]
		f.global_position = Vector3((-1.0 if i == 0 else 1.0) * FenceHall.EN_GARDE, 0.125, 0)
		f.lunge = 0.0
		f.stun = 0.0
		f.character.reaction = ""
		_attack[i] = {}
		_tele[i] = null


func _update_board() -> void:
	hall.set_scoreboard("%s  %d  –  %d  %s" % [str(names[0]).left(10).to_upper(), touches[0], touches[1], str(names[1]).left(10).to_upper()])


# ------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_clock += delta
	_t += delta
	match phase:
		Phase.INTRO:
			if _t > 2.0:
				_en_garde()
		Phase.EN_GARDE:
			if _t > 1.3:
				phase = Phase.BOUT
				_t = 0.0
				hud.big_message("Allez!", true)
				for f in fencers:
					_haptic(f, "tap")
		Phase.BOUT:
			_update_bout(delta)
		Phase.TOUCH:
			for i in 2:
				fencers[i].lunge = maxf(0.0, fencers[i].lunge - delta * 2.0)
			if _t > 2.0:
				if touches[0] >= touches_to or touches[1] >= touches_to:
					_finish()
				else:
					_en_garde()
	for i in 2:
		_update_blade(i, delta)
	_update_camera(delta)


func _en_garde() -> void:
	_reset_positions()
	phase = Phase.EN_GARDE
	_t = 0.0
	hud.big_message("En garde… Prêts?", false)
	for i in 2:
		_cpu_next[i] = randf_range(1.0, 2.0)


func _update_bout(delta: float) -> void:
	for i in 2:
		var f := fencers[i]
		var o := fencers[1 - i]
		var move := _human_move(f) if is_human(f) else _cpu_move(i, delta)
		if f.stun > 0.0 or not _attack[i].is_empty():
			move *= 0.3
		var nx := f.global_position.x + f.forward().x * move * MOVE_SPEED * delta
		# can't walk through the opponent
		var gap := (o.global_position.x - nx) * f.forward().x
		if gap < 0.9:
			nx = o.global_position.x - f.forward().x * 0.9
		f.global_position.x = nx
		f.character.step_phase += absf(move) * delta * 9.0
		f.character.walk_amount = lerpf(f.character.walk_amount, clampf(absf(move), 0.0, 1.0) * 0.6, 0.2)
		# off the back of the piste
		if absf(f.global_position.x) > FenceHall.HALF_LEN and signf(f.global_position.x) == -f.forward().x:
			_score([1 - i], "Off the end!")
			return
		f.lunge = maxf(0.0, f.lunge - delta * (1.6 if _attack[i].is_empty() else 0.0))
	# attacks in flight
	for i in 2:
		var a: Dictionary = _attack[i]
		if a.is_empty():
			continue
		a.due -= delta
		var f := fencers[i]
		if a.kind == "lunge":
			f.lunge = clampf(1.0 - a.due / 0.32, 0.0, 1.0)
		if a.due <= 0.0:
			_resolve(i)
			if phase != Phase.BOUT:
				return
	# CPU attacks
	for i in 2:
		if not is_human(fencers[i]):
			_cpu_think(i, delta)
	_keyboard()


func _keyboard_player() -> bool:
	return fencers[0].pid == "keyboard"


func _human_move(f: Fencer) -> float:
	if f.pid == "keyboard":
		return (1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0)
	return float(get_meta("move_" + f.pid, 0.0))


func _keyboard() -> void:
	if not _keyboard_player():
		return
	if Input.is_key_pressed(KEY_SPACE) and not get_meta("kb_sp", false):
		set_meta("kb_sp", true)
		_start_attack(0, "lunge", Vector2(0, -1))
	elif not Input.is_key_pressed(KEY_SPACE):
		set_meta("kb_sp", false)
	if Input.is_key_pressed(KEY_X) and not get_meta("kb_x", false):
		set_meta("kb_x", true)
		_last_swing[0] = _now()
		_start_attack(0, "slash", Vector2(randf_range(-1, 1), -1).normalized())
	elif not Input.is_key_pressed(KEY_X):
		set_meta("kb_x", false)


func _on_button(pid: String, id: String, down: bool) -> void:
	var i := _index_of(pid)
	if i < 0:
		return
	if id == Pad.LEFT or id == Pad.RIGHT:
		var dir := 1.0 if id == Pad.RIGHT else -1.0
		set_meta("move_" + pid, dir if down else 0.0)
	if down and id == Pad.B and phase == Phase.BOUT:
		_start_attack(i, "lunge", Vector2(0, -1))


func _index_of(pid: String) -> int:
	for i in 2:
		if fencers[i].pid == pid:
			return i
	return -1


# --------------------------------------------------------------- blades

## Blade direction in the fencer's frame (x right, y up, z forward).
func _update_blade(i: int, delta: float) -> void:
	var f := fencers[i]
	var want := f.blade_dir
	if is_human(f) and roster and roster.phones.has(f.pid):
		var m: MotionInput = (roster.phones[f.pid] as Players.Phone).motion
		if m.has_data:
			want = _phone_blade(m)
	elif not is_human(f):
		var a: Dictionary = _attack[i]
		if not a.is_empty() and a.kind == "slash":
			# wind-up: blade drawn back against the cut, then swept through it
			var d: Vector2 = a.dir
			var k: float = clampf(1.0 - a.due / maxf(a.wind, 0.01), 0.0, 1.0)
			var back := Vector3(-d.x, -d.y, 0.35).normalized()
			var through := Vector3(d.x * 0.8, d.y * 0.8, 0.8).normalized()
			want = back.slerp(through, ease(k, 3.0)) if k > 0.75 else back
		else:
			var g: Vector2 = _cpu_guard[i]
			want = Vector3(g.x * 0.75, g.y * 0.75 + 0.15, 0.55).normalized()
	f.blade_dir = f.blade_dir.slerp(want.normalized(), 1.0 - exp(-delta * 18.0))


func _phone_blade(m: MotionInput) -> Vector3:
	var tip := m.device_basis() * Vector3(0, 1, 0) # phone top, East-North-Up
	var y0 := m.facing_yaw()
	var fwd := Vector2(sin(y0), cos(y0))
	var rgt := Vector2(cos(y0), -sin(y0))
	var h := Vector2(tip.x, tip.y)
	return Vector3(h.dot(rgt), tip.z, h.dot(fwd)).normalized()


## Guard line of a fencer's blade in their own frame (x right, y up), or
## ZERO when the blade points at the opponent (no cover).
func _guard(i: int) -> Vector2:
	var d := fencers[i].blade_dir
	var g := Vector2(d.x, d.y)
	return g.normalized() if g.length() > 0.35 else Vector2.ZERO


# ---------------------------------------------------------------- swings

func _on_gyro(pid: String, _t2: float, rx: float, ry: float, rz: float) -> void:
	var i := _index_of(pid)
	if i < 0:
		return
	var mag := Vector3(rx, ry, rz).length()
	var sw: Dictionary = _swings.get(pid, {})
	var f := fencers[i]
	if sw.is_empty():
		if mag > SWING_START:
			_swings[pid] = {"peak": mag, "start": f.blade_dir, "t0": _now()}
		return
	sw.peak = maxf(sw.peak, mag)
	if mag < sw.peak * 0.35 or _now() - float(sw.t0) > 0.4:
		_swings.erase(pid)
		var s0: Vector3 = sw.start
		var d := Vector2(f.blade_dir.x - s0.x, f.blade_dir.y - s0.y)
		_last_swing[i] = _now()
		if phase == Phase.BOUT and _attack[i].is_empty():
			_start_attack(i, "slash", d.normalized() if d.length() > 0.15 else Vector2(0, -1))


func _start_attack(i: int, kind: String, dir: Vector2) -> void:
	if phase != Phase.BOUT or not _attack[i].is_empty() or fencers[i].stun > 0.0:
		return
	var human := is_human(fencers[i])
	var wind := 0.0
	if not human:
		wind = [0.6, 0.5, 0.4][difficulty] if kind == "slash" else [0.55, 0.45, 0.38][difficulty]
	var due := wind + (0.08 if kind == "slash" else 0.32)
	_attack[i] = {"kind": kind, "dir": dir, "due": due, "wind": wind}
	fencers[i].character.react("", 0.0)
	# show the defender what's coming (computer attacks only - a human's
	# swing is visible on screen)
	if not human:
		_tele[1 - i] = {"dir": Vector2(-dir.x, dir.y), "kind": kind, "t": due}
	if kind == "lunge":
		Sfx.click(0.6, 0.7)


func _resolve(i: int) -> void:
	var a: Dictionary = _attack[i]
	_attack[i] = {}
	_tele[1 - i] = null
	var f := fencers[i]
	var o := fencers[1 - i]
	var dist := absf(o.global_position.x - f.global_position.x)
	var reach := SLASH_REACH if a.kind == "slash" else LUNGE_REACH
	if a.kind == "lunge":
		f.global_position.x += f.forward().x * 0.25
	if dist > reach:
		hud.flash("Short!")
		f.lunge = 0.0
		return
	# double touch: the other attack lands at the same time
	var oa: Dictionary = _attack[1 - i]
	if not oa.is_empty() and oa.due <= DOUBLE_WINDOW and dist <= (SLASH_REACH if oa.kind == "slash" else LUNGE_REACH) and o.stun <= 0.0:
		_attack[1 - i] = {}
		_score([0, 1], "Double touch!")
		return
	if o.stun <= 0.0 and _parried(i, a):
		f.stun = 0.9
		f.lunge = 0.0
		f.global_position.x -= f.forward().x * 0.35
		var spark := (f.tip_world() + o.tip_world()) * 0.5
		Fx.sparks(self, spark, Color(1, 0.95, 0.75), 18)
		Sfx.pin_hit(0.7)
		hud.flash("Parried! Riposte!" if is_human(o) else "Parried!")
		_haptic(o, "double")
		_haptic(f, "tick")
		return
	_score([i], "Touch!")


## Was attack `a` by fencer i parried by the defender?
func _parried(i: int, a: Dictionary) -> bool:
	var d := 1 - i
	var human_def := is_human(fencers[d])
	if a.kind == "lunge":
		# a beat: any quick swing just before the thrust arrives
		if human_def:
			return _now() - float(_last_swing[d]) < 0.35
		return randf() < [0.25, 0.4, 0.55][difficulty]
	# slash: guard must cross the line of the cut (in the defender's frame
	# the attacker's right is our left)
	var cut: Vector2 = a.dir
	cut = Vector2(-cut.x, cut.y)
	if not human_def:
		if randf() < [0.45, 0.62, 0.8][difficulty]:
			_cpu_guard[d] = Vector2(-cut.y, cut.x) # snap to the right guard
			return true
		return false
	var g := _guard(d)
	if g == Vector2.ZERO or (_attack[d] as Dictionary).size() > 0:
		return false
	return absf(g.cross(cut.normalized())) > 0.7


func _score(who: Array, call: String) -> void:
	if phase != Phase.BOUT:
		return
	phase = Phase.TOUCH
	_t = 0.0
	for k in who:
		touches[k] += 1
		if fencers[k].pid != "":
			SessionStats.add("Fencing", "touches", fencers[k].name_)
		hall.flash_lamp(k)
	for k in 2:
		fencers[k].character.react("cheer" if k in who else "sad", 1.8)
		var won: bool = k in who
		_haptic(fencers[k], "strong" if won else "out")
	_update_board()
	var deciding := false
	for k in who:
		deciding = deciding or touches[k] >= touches_to
	replay.mark(2.0 + (2.0 if deciding else 0.0) + (0.5 if who.size() == 1 else 0.0),
		("%s · %s" % [call, names[who[0]]]) if who.size() == 1 else call)
	Crowd.cheer(0.8)
	Sfx.pin_hit(1.0)
	if who.size() == 1:
		var hit := fencers[1 - int(who[0])]
		Fx.sparks(self, hit.chest(), COLORS[who[0]], 20)
		if touches[who[0]] >= touches_to:
			Fx.slowmo(get_tree(), 0.35, 0.8)
	var msg := call
	if who.size() == 1:
		msg = "%s  ·  %s" % [call, names[who[0]]]
	hud.big_message(msg, who.size() == 1 and int(who[0]) == 0)
	print("[fencing] %s -> %s  (%d-%d)" % [call, str(who), touches[0], touches[1]])


func _finish() -> void:
	phase = Phase.OVER
	var names: Array = []
	for f in fencers:
		if f.pid != "":
			names.append(f.name_)
	SessionStats.match_result("Fencing", names, [fencers[winner()].name_] if fencers[winner()].pid != "" else [])
	Pad.pointer_visible = true
	var w := 0 if touches[0] > touches[1] else 1
	fencers[w].character.react("cheer", 99.0)
	fencers[1 - w].character.react("sad", 99.0)
	replay.play_best(func():
		fencers[w].character.react("cheer", 99.0)
		fencers[1 - w].character.react("sad", 99.0)
		hud.show_results())
	phone_message.emit({"to": "*", "type": "hint", "text": "Point and press A"})


func winner() -> int:
	return 0 if touches[0] > touches[1] else 1


# ------------------------------------------------------------------ CPU

func _cpu_move(i: int, _delta: float) -> float:
	var f := fencers[i]
	var o := fencers[1 - i]
	var dist := absf(o.global_position.x - f.global_position.x)
	var behind := FenceHall.HALF_LEN - f.global_position.x * -f.forward().x # room behind
	if f.stun > 0.0:
		return -0.6 if behind > 1.0 else 0.0
	var ideal := 2.6 if _attack[i].is_empty() else 1.8
	if dist > ideal + 0.3:
		return 0.8
	if dist < ideal - 0.4 and behind > 1.2:
		return -0.6
	return sin(_clock * 1.7 + i * 3.0) * 0.3


func _cpu_think(i: int, delta: float) -> void:
	var f := fencers[i]
	var o := fencers[1 - i]
	# punish an opponent left open by a parry
	if o.stun > 0.3 and _attack[i].is_empty() and f.stun <= 0.0:
		if randf() < delta * [1.5, 3.0, 6.0][difficulty]:
			_start_attack(i, "slash", _rand_dir())
			return
	_cpu_next[i] -= delta
	# wander the guard so it isn't always covering
	if randf() < delta * 0.8:
		_cpu_guard[i] = Vector2.RIGHT.rotated(randf() * TAU)
	if _cpu_next[i] > 0.0 or f.stun > 0.0 or not _attack[i].is_empty():
		return
	var dist := absf(o.global_position.x - f.global_position.x)
	if dist < LUNGE_REACH - 0.2:
		_start_attack(i, "lunge" if (dist > SLASH_REACH - 0.1 or randf() < 0.25) else "slash", _rand_dir())
	_cpu_next[i] = randf_range(0.8, 1.6) * [1.5, 1.15, 0.85][difficulty]


func _rand_dir() -> Vector2:
	var dirs := [Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0.7, -0.7), Vector2(-0.7, -0.7), Vector2(0.7, 0.7)]
	return (dirs[randi() % dirs.size()] as Vector2).normalized()


# ---------------------------------------------------------------- misc

func _msg(pid: String, data: Dictionary) -> void:
	if pid == "" or pid == "keyboard":
		return
	var d := data.duplicate()
	d["to"] = pid
	phone_message.emit(d)


func _haptic(f: Fencer, kind: String) -> void:
	if is_human(f):
		_msg(f.pid, {"type": "haptic", "p": kind})


func _cam_for(i: int) -> Array:
	var f := fencers[i]
	var o := fencers[1 - i]
	var mid := (f.global_position + o.global_position) * 0.5
	var pos := f.global_position - f.forward() * 2.2 + f.right() * 1.7 + Vector3(0, 2.0, 0)
	return [pos, Vector3(mid.x + f.forward().x * 0.4, 1.1, 0)]


func _update_camera(delta: float) -> void:
	var c := _cam_for(0)
	if phase == Phase.INTRO:
		var k := smoothstep(0.0, 2.0, _t)
		var start := Vector3(0, 4.5, 8.0)
		_cam_pos = start.lerp(c[0], k)
		_cam_look = Vector3(0, 1.0, 0).lerp(c[1], k)
	else:
		var k2 := 1.0 - exp(-delta * 5.0)
		_cam_pos = _cam_pos.lerp(c[0], k2)
		_cam_look = _cam_look.lerp(c[1], k2)
	camera.look_at_from_position(_cam_pos, _cam_look)
	if _split_on:
		for i in 2:
			var ci := _cam_for(i)
			_split_cams[i].look_at_from_position(ci[0], ci[1])


func _setup_split() -> void:
	if not (is_human(fencers[0]) and is_human(fencers[1])):
		return
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color.WHITE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 6)
	layer.add_child(box)
	var world := get_viewport().find_world_3d()
	for i in 2:
		var c := SubViewportContainer.new()
		c.stretch = true
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(c)
		var vp := SubViewport.new()
		vp.world_3d = world
		vp.msaa_3d = Viewport.MSAA_2X
		c.add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 62.0
		cam.near = 0.05
		vp.add_child(cam)
		cam.current = true
		_split_cams.append(cam)
	_split_on = true
	get_viewport().disable_3d = true


func _exit_tree() -> void:
	get_viewport().disable_3d = false


## Main runs the "everyone tap A or B" skip vote while this is true.
func skippable() -> bool:
	return phase == Phase.INTRO or phase == Phase.TOUCH or (replay != null and replay.playing)


func skip() -> void:
	if replay and replay.playing:
		replay.skip()
	else:
		_t = 99.0


func _start_replay_recording() -> void:
	replay = Replay.new()
	replay.camera = camera
	add_child(replay)
	for f in fencers:
		replay.track_toon(f.character)
		replay.track(f.sword)
