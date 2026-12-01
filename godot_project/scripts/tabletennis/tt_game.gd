class_name TTGame
extends Node3D
## Singles table tennis, Wii-style: your player moves to the ball on their own;
## you swing the phone like a paddle.
##   Serve: tap B to toss, swing as the ball drops. It must bounce on your
##   half, then theirs.
##   Rally: swing as the ball reaches you. Early = cross-court, late = down the
##   line, faster swing = faster ball, finishing high = topspin, finishing
##   low = backspin (a slower chop / push). High balls + a hard swing = smash.
## Player 0 = near end (z > 0), player 1 = far end.

signal finished(action: String)
signal phone_message(data: Dictionary)

enum Phase { INTRO, SERVE, TOSS, RALLY, POINT_OVER, OVER }

const TEAM_COLORS := [Color("2f8fe0"), Color("ff7a3d")]
const HIT_WINDOW := 0.2
const SWING_START := 260.0
const CPU_NAMES := ["Mei", "Kofi"]
const END_Z := 1.95 # where the players stand behind each end

var roster: Players
var points_to := 11
var best_of := 1
var difficulty := 1

var arena: TTArena
var ball: TTBall
var players: Array[TTPlayer] = []
var hud: TTHud
var score := TTScore.new()
var camera: Camera3D
var replay: Replay
var team_names := ["Blue", "Orange"]

var phase := Phase.INTRO
var _t := 0.0
var _clock := 0.0
var server: TTPlayer
var hitter_team := 0
var _is_serve := false
var _serve_own_bounce := false
var _let := false
var _first_bounce_ok := false
var receiver_player: TTPlayer
var hit_point := Vector3.ZERO
var _hit_due_ms := 0
var _toss_t := 0.0
var _swings := {}
var _sweet_spot := false
var _rally := 0
var _cam_pos := Vector3(0, 3, 5)
var _cam_look := Vector3(0, 0.8, 0)
var _split_layer: CanvasLayer
var _split_cams: Array[Camera3D] = []
var _split_state: Array = [[Vector3(0, 2.4, 4.4), Vector3(0, 0.8, 0)], [Vector3(0, 2.4, -4.4), Vector3(0, 0.8, 0)]]
var _split_on := false


func _ready() -> void:
	arena = TTArena.new()
	add_child(arena)
	ball = TTBall.new()
	add_child(ball)
	ball.bounced_table.connect(_on_table_bounce)
	ball.bounced_floor.connect(_on_floor_bounce)
	ball.hit_net.connect(func(_p): if _is_serve: _let = true)
	camera = Camera3D.new()
	camera.fov = 46.0
	camera.near = 0.05
	add_child(camera)
	camera.current = true
	hud = TTHud.new()
	hud.game = self
	add_child(hud)
	hud.play_again.connect(func(): finished.emit("again"))
	hud.to_menu.connect(func(): finished.emit("menu"))
	_make_players()
	if roster:
		roster.phone_button.connect(_on_button)
		for ph: Players.Phone in roster.phones.values():
			var pid := ph.pid
			ph.motion.gyro_sample.connect(func(t, rx, ry, rz): _on_gyro(pid, t, rx, ry, rz))
	score.setup(points_to, best_of, randi() % 2)
	_setup_split.call_deferred()
	hud.big_message("First to %d point%s" % [points_to, "s"] if best_of == 1 else "Best of %d games" % best_of, false)
	_start_replay_recording()


func _make_players() -> void:
	var humans: Array = roster.players.duplicate() if roster else []
	if OS.get_cmdline_user_args().has("--cpu-vs-cpu"):
		humans.clear()
	for i in 2:
		var p := TTPlayer.new()
		var nm: String = humans[i].name if i < humans.size() else CPU_NAMES[i]
		p.setup(i, 0, TEAM_COLORS[i], nm)
		p.pid = humans[i].pid if i < humans.size() else ""
		p.lefty = i < humans.size() and bool(humans[i].get_meta("left", false))
		add_child(p)
		players.append(p)
		team_names[i] = nm if p.pid != "" else "CPU " + nm
		var f := 1.0 if i == 0 else -1.0
		p.global_position = Vector3(0, 0, f * END_Z)
		p.target = p.global_position


func is_human(p: TTPlayer) -> bool:
	return p.pid != ""


func _now_ms() -> int:
	return int(_clock * 1000.0)


# ------------------------------------------------------------------ points

func _update_scoreboard() -> void:
	var rows := []
	for t in 2:
		rows.append("%s  %d  %d" % [str(team_names[t]).left(12).to_upper(), score.games[t], score.points[t]])
	arena.set_scoreboard("\n".join(rows))


func _setup_point() -> void:
	_update_scoreboard()
	ball.kill()
	for p in players:
		p.character.reaction = ""
	server = players[score.server_team]
	_rally = 0
	# server stands behind their end, slightly to their backhand side
	for p in players:
		var f := 1.0 if p.team == 0 else -1.0
		var pos := Vector3(-0.25 * f if p == server else 0.1 * f, 0, f * (END_Z + (0.1 if p == server else 0.25)))
		p.target = pos
		p.global_position = pos
		p.vel = Vector3.ZERO
	phase = Phase.SERVE
	_t = 0.0
	hud.set_call(score.call_text(team_names))
	if is_human(server):
		_msg(server.pid, {"type": "hint", "text": "Tap B to toss, then swing!"})
		_haptic(server, "tick")
	for p in players:
		if is_human(p) and p != server:
			_msg(p.pid, {"type": "hint", "text": "Get ready to return!"})


func _process(delta: float) -> void:
	_clock += delta
	_t += delta
	match phase:
		Phase.INTRO:
			if _t > 2.2:
				_setup_point()
		Phase.SERVE:
			ball.hold(server.toss_hand() + Vector3(0, 0.04, 0))
			if not is_human(server) and _t > 1.0:
				_toss()
		Phase.TOSS:
			_update_toss(delta)
		Phase.RALLY:
			_update_rally()
		Phase.POINT_OVER:
			if _t > 1.8:
				_after_point()
	_update_camera(delta)
	_update_split(delta)
	if not roster or roster.players.is_empty() or roster.players[0].pid == "keyboard":
		_keyboard()


func _keyboard() -> void:
	if Input.is_key_pressed(KEY_SPACE) and not get_meta("kb_down", false):
		set_meta("kb_down", true)
		if phase == Phase.SERVE and server.team == 0:
			_toss()
		else:
			_human_swing(players[0].pid, 650.0, 0.0)
	elif not Input.is_key_pressed(KEY_SPACE):
		set_meta("kb_down", false)


func _on_button(pid: String, id: String, down: bool) -> void:
	if down and id == Pad.B and phase == Phase.SERVE and server.pid == pid and _t > 0.3:
		_toss()


# ------------------------------------------------------------------- serve

func _toss() -> void:
	phase = Phase.TOSS
	_t = 0.0
	_toss_t = 0.0
	server.serve_toss = 1.0
	var f := 1.0 if server.team == 0 else -1.0
	ball.launch(server.global_position + Vector3(-0.15 * f, 1.0, -0.35 * f), Vector3(0, 3.0, 0), Vector3.ZERO)
	if is_human(server):
		_msg(server.pid, {"type": "hint", "text": "Swing as it drops!"})
		_haptic(server, "tap")


func _update_toss(delta: float) -> void:
	_toss_t += delta
	server.serve_toss = maxf(0.0, server.serve_toss - delta * 2.0)
	# apex after ~0.3 s; the ideal contact is just after, as it drops (~0.45 s)
	if not is_human(server) and _toss_t >= 0.45 and not has_meta("cpu_served"):
		set_meta("cpu_served", true)
		var err: float = randf_range(-0.1, 0.1) * [1.5, 1.0, 0.6][difficulty]
		_serve(randf_range(0.3, 0.8), err, randf_range(-1.0, 1.0))
	if ball.global_position.y < 0.85 and _toss_t > 0.5 and phase == Phase.TOSS:
		hud.flash("Toss again")
		_haptic(server, "tick")
		remove_meta("cpu_served")
		_setup_point()


## power 0..1, timing error (s, 0 = ideal), spin_dir +1 topspin / -1 backspin.
func _serve(power: float, timing: float, spin_dir: float) -> void:
	remove_meta("cpu_served")
	_is_serve = true
	_serve_own_bounce = false
	_let = false
	server.start_swing("fh", 3.8)
	var f := 1.0 if server.team == 0 else -1.0
	var from := ball.global_position
	var w := TTBall.topspin_axis(Vector3(0, 0, -f)) * (90.0 * spin_dir)
	# aim: early = cross to the far corner, late = straight
	var aim_x := clampf(-from.x * 0.5 + timing * 3.0 * f, -0.55, 0.55)
	var depth := lerpf(0.55, 1.15, power) # where it lands on the far half
	var miss := absf(timing) / 0.2
	var fault := randf() < clampf((miss - 0.5) * 0.9, 0.0, 0.85)
	var best := {}
	var best_err := 1e9
	# search: first bounce on our half, second on theirs
	for own_z: float in [0.35, 0.55, 0.75, 0.95]:
		for spd: float in [3.5, 4.2, 5.0, 5.8, 6.6, 7.4]:
			var r := TTBall.solve_shot(from, Vector3(from.x * 0.6, TTBall.TABLE_Y, f * own_z), spd, w)
			var land := _second_bounce(from, r.v, w)
			if land.is_empty():
				continue
			var lp: Vector3 = land.pos
			var err := Vector2(lp.x - aim_x, absf(lp.z) - depth).length()
			if signf(lp.z) != -f or not land.ok:
				err += 10.0
			if err < best_err:
				best_err = err
				best = {"v": r.v}
	var v: Vector3 = best.get("v", Vector3(0, 1.5, -f * 4.5))
	if fault:
		v *= randf_range(1.3, 1.6) if randf() < 0.5 else randf_range(0.55, 0.7) # long or into the net
	ball.launch(from, v, w)
	hitter_team = server.team
	_first_bounce_ok = false
	phase = Phase.RALLY
	_t = 0.0
	Sfx.pin_hit(0.6)
	_haptic(server, "hit")
	_assign_receiver()


## Simulates a serve: returns {pos, ok} of the second table bounce (ok = the
## first was on the server's half and the ball cleared the net).
func _second_bounce(from: Vector3, v: Vector3, w: Vector3) -> Dictionary:
	var p := from
	var vel := v
	var spin := w
	var bounces: Array[Vector3] = []
	var h := 1.0 / 240.0
	var crossed_ok := true
	for i in 480:
		var p0 := p
		var st := ball.step(p, vel, spin, h, false)
		p = st[0]
		var v_new: Vector3 = st[1]
		if signf(p0.z) != signf(p.z) and absf(p.x) < TTBall.NET_HALF_W and lerpf(p0.y, p.y, 0.5) < TTBall.TABLE_Y + TTBall.NET_H + TTBall.RADIUS:
			crossed_ok = false
		if vel.y < 0.0 and v_new.y > 0.0 and p.y < TTBall.TABLE_Y + 0.05 and p.y > TTBall.TABLE_Y:
			bounces.append(p)
			if bounces.size() == 2:
				return {"pos": p, "ok": crossed_ok and signf(bounces[0].z) == signf(from.z)}
		vel = v_new
		spin = st[2]
		if p.y < 0.3:
			break
	return {}


# ------------------------------------------------------------------- rally

func _assign_receiver() -> void:
	receiver_player = null
	var team := 1 - hitter_team
	var pl := players[team]
	var f := 1.0 if team == 0 else -1.0
	var pts := ball.predict(2.5, 0.01)
	var best_t := -1.0
	var best_p := Vector3.ZERO
	var best_sc := 1e9
	var table_bounces := 0
	var need_bounces := 2 if _is_serve else 1
	for i in pts.size():
		var p := pts[i]
		if i >= 2 and pts[i - 1].y <= pts[i - 2].y and p.y > pts[i - 1].y and pts[i - 1].y < TTBall.TABLE_Y + 0.05 and pts[i - 1].y > TTBall.TABLE_Y - 0.01:
			table_bounces += 1
		if p.y < 0.4:
			break
		if table_bounces < need_bounces or signf(p.z) != f:
			continue
		if table_bounces > need_bounces:
			break
		if p.y < 0.85 or p.y > 1.7 or absf(p.z) < 1.0 or absf(p.z) > 4.0:
			continue
		var t := (i + 1) * 0.01
		var stand := _stand_point(pl, p)
		var need := Vector2(stand.x - pl.global_position.x, stand.z - pl.global_position.z).length() / TennisPlayer.RUN_SPEED + 0.1
		if need > t:
			continue
		# prefer just past the top of the bounce, about chest-high
		var sc := absf(p.y - 1.08) * 2.0 + absf(absf(p.z) - 1.8) * 0.3
		if sc < best_sc:
			best_sc = sc
			best_t = t
			best_p = p
	if best_t < 0.0:
		# unreachable or not going to bounce legally: just shadow the ball
		pl.target = Vector3(clampf(ball.global_position.x, -1.2, 1.2), 0, f * END_Z)
		return
	receiver_player = pl
	hit_point = best_p
	_hit_due_ms = _now_ms() + int(best_t * 1000.0)
	pl.target = _stand_point(pl, best_p)
	if is_human(pl):
		_msg(pl.pid, {"type": "hint", "text": "Swing!"})


func _stand_point(pl: TTPlayer, bp: Vector3) -> Vector3:
	var right := 1.0 if pl.team == 0 else -1.0
	var rel := (bp.x - pl.global_position.x) * right
	var side := 1.0 if rel > -0.25 else -1.0
	pl.set_meta("side", side)
	var f := 1.0 if pl.team == 0 else -1.0
	var z := f * maxf(absf(bp.z) + 0.38, 1.62)
	return Vector3(clampf(bp.x - right * side * 0.55, -2.5, 2.5), 0, z)


func _update_rally() -> void:
	var now := _now_ms()
	if receiver_player != null:
		if not is_human(receiver_player):
			if now >= _hit_due_ms and not has_meta("cpu_hit"):
				set_meta("cpu_hit", true)
				_cpu_hit(receiver_player)
		elif now > _hit_due_ms + int(HIT_WINDOW * 1000.0) + 60:
			receiver_player = null
	if phase != Phase.RALLY:
		return
	var bp := ball.global_position
	if ball.mode == TTBall.Mode.FLYING and (absf(bp.z) > 9.0 or absf(bp.x) > 7.0 or (ball.vel.length() < 0.15 and _t > 0.5)):
		_point_to(hitter_team if _first_bounce_ok else 1 - hitter_team, "Winner!" if _first_bounce_ok else "Out!")


func _cpu_hit(p: TTPlayer) -> void:
	remove_meta("cpu_hit")
	if ball.global_position.distance_to(hit_point) > 0.8:
		p.start_swing("fh", 4.0)
		receiver_player = null
		return
	var skill: float = [0.72, 0.84, 0.93][difficulty]
	var wild := randf() > skill
	var top := 1.0 if randf() < 0.65 else -1.0
	_strike(p, randf_range(0.3, 0.8), randf_range(-0.9, 0.9), top, wild)


## A hit: power 0..1, aim -1 cross .. 1 line, spin_dir +1 topspin / -1 backspin.
func _strike(p: TTPlayer, power: float, aim: float, spin_dir: float, wild: bool) -> void:
	var side: float = p.get_meta("side", 1.0)
	p.start_swing("fh" if side > 0.0 else "bh", 4.2)
	var f := -1.0 if p.team == 0 else 1.0 # towards the opponent's end
	var from := ball.global_position if ball.global_position.distance_to(hit_point) < 0.5 else hit_point
	var line_x := clampf(from.x, -0.6, 0.6)
	var cross_x := -signf(from.x if absf(from.x) > 0.1 else side * (1.0 if p.team == 0 else -1.0)) * 0.6
	var tx := lerpf(cross_x, line_x, (aim + 1.0) * 0.5)
	var smash := from.y > 1.3 and power > 0.7 and spin_dir > 0.0
	var speed: float
	var spin_amt: float
	var depth: float
	if smash:
		speed = 17.0
		spin_amt = 40.0
		depth = 0.9
	elif spin_dir > 0.0:
		speed = lerpf(6.5, 13.0, power)
		spin_amt = lerpf(80.0, 260.0, power)
		depth = lerpf(0.75, 1.15, power)
	else:
		speed = lerpf(4.5, 7.0, power) # push / chop
		spin_amt = -lerpf(70.0, 150.0, power)
		depth = lerpf(0.5, 0.95, power)
	var dir := Vector3(tx - from.x, 0, f * depth - from.z).normalized()
	var w := TTBall.topspin_axis(dir) * spin_amt
	var tz := f * depth
	if wild:
		tx += randf_range(-0.7, 0.7)
		tz += f * randf_range(-0.5, 0.9)
		w += Vector3(0, randf_range(-60.0, 60.0), 0)
	var res := TTBall.solve_shot(from, Vector3(tx, TTBall.TABLE_Y, tz), speed, w)
	var tries := 0
	while not res.ok and not wild and tries < 8:
		tries += 1
		speed *= 0.9
		tz = f * minf(absf(tz) + 0.08, 1.25)
		res = TTBall.solve_shot(from, Vector3(tx, TTBall.TABLE_Y, tz), speed, w)
	ball.launch(from, res.v, w)
	hitter_team = p.team
	_is_serve = false
	_first_bounce_ok = false
	_rally += 1
	Sfx.pin_hit(clampf(0.35 + power * 0.5, 0.3, 0.9))
	if smash:
		hud.flash("Smash!")
		Fx.sparks(self, from, Color(1, 0.9, 0.6), 12)
		Fx.slowmo(get_tree(), 0.45, 0.3)
	var feel := "strong" if power > 0.75 or smash else "hit"
	if wild:
		feel = "tap"
	elif _sweet_spot:
		feel = "double"
	_sweet_spot = false
	_haptic(p, feel)
	if OS.get_environment("VS_DEBUG") != "":
		print("  hit p%d from (%.2f,%.2f,%.2f) -> (%.2f,%.2f) %.1fm/s spin %.0f%s%s" % [p.team, from.x, from.y, from.z, tx, tz, speed, spin_amt, " SMASH" if smash else "", " WILD" if wild else ""])
	receiver_player = null
	_assign_receiver()


# --------------------------------------------------------------- swings

func _on_gyro(pid: String, _t2: float, rx: float, ry: float, rz: float) -> void:
	var mag := Vector3(rx, ry, rz).length()
	var ph: Players.Phone = roster.phones.get(pid)
	if ph == null:
		return
	var sw: Dictionary = _swings.get(pid, {})
	if sw.is_empty():
		if mag > SWING_START:
			_swings[pid] = {"peak": mag, "peak_ms": _now_ms(), "pitch0": ph.motion.raw_pitch}
		return
	if mag > sw.peak:
		sw.peak = mag
		sw.peak_ms = _now_ms()
	if mag < sw.peak * 0.35 or _now_ms() - int(sw.peak_ms) > 350:
		var dpitch := rad_to_deg(ph.motion.raw_pitch - float(sw.pitch0))
		_swings.erase(pid)
		_human_swing(pid, sw.peak, dpitch, int(sw.peak_ms))


func _human_swing(pid: String, peak: float, dpitch: float, peak_ms := -1) -> void:
	if peak_ms < 0:
		peak_ms = _now_ms()
	if phase == Phase.TOSS and server.pid == pid:
		var timing := (_toss_t - 0.45)
		_serve(clampf((peak - 250.0) / 650.0, 0.15, 1.0), timing, 1.0 if dpitch > -10.0 else -1.0)
		return
	if phase != Phase.RALLY:
		return
	var p := receiver_player
	if p == null or p.pid != pid:
		for q in players:
			if q.pid == pid:
				q.start_swing("fh", 4.0)
				break
		return
	var dt := float(peak_ms - _hit_due_ms) / 1000.0
	if absf(dt) > HIT_WINDOW:
		p.start_swing("fh" if p.get_meta("side", 1.0) > 0.0 else "bh", 4.0)
		hud.flash("Too early!" if dt < 0.0 else "Too late!")
		_haptic(p, "tick")
		return
	if ball.mode != TTBall.Mode.FLYING or ball.global_position.distance_to(hit_point) > 2.5:
		p.start_swing("fh", 4.0)
		hud.flash("Missed!")
		_haptic(p, "tick")
		receiver_player = null
		return
	var power := clampf((peak - 250.0) / 700.0, 0.1, 1.0)
	var aim := clampf(dt / HIT_WINDOW, -1.0, 1.0)
	var spin_dir := 1.0 if dpitch > -12.0 else -1.0
	var risk := clampf((absf(dt) / HIT_WINDOW - 0.5) * 1.1 + maxf(power - 0.9, 0.0) * 1.5, 0.0, 0.75)
	_sweet_spot = absf(dt) < 0.05
	_strike(p, power, aim, spin_dir, randf() < risk)


# ---------------------------------------------------------------- rules

func _on_table_bounce(pos: Vector3) -> void:
	if phase != Phase.RALLY:
		return
	Fx.puff(self, pos, Color(1, 1, 1, 0.35), 4, 0.05, 0.4)
	var side := 0 if pos.z > 0.0 else 1
	if OS.get_environment("VS_DEBUG") != "":
		print("    table bounce %d at (%.2f, %.2f) hitter p%d serve=%s" % [ball.table_bounces, pos.x, pos.z, hitter_team, _is_serve])
	if _is_serve:
		if ball.table_bounces == 1:
			if side != hitter_team:
				_point_to(1 - hitter_team, "Fault")
		elif ball.table_bounces == 2:
			if side == hitter_team:
				_point_to(1 - hitter_team, "Net!")
			elif _let:
				_replay_let()
			else:
				_first_bounce_ok = true
		elif ball.table_bounces >= 3 and _first_bounce_ok:
			_point_to(hitter_team, "Ace!")
		return
	if ball.table_bounces == 1:
		if side == hitter_team:
			_point_to(1 - hitter_team, "Net!")
		else:
			_first_bounce_ok = true
	elif ball.table_bounces >= 2 and _first_bounce_ok:
		_point_to(hitter_team, "Winner!")


func _on_floor_bounce(_pos: Vector3) -> void:
	if phase != Phase.RALLY:
		return
	if _first_bounce_ok:
		_point_to(hitter_team, "Ace!" if _is_serve else "Winner!")
	else:
		_point_to(1 - hitter_team, "Out!" if not _is_serve else "Fault")


func _replay_let() -> void:
	hud.big_message("Let", false)
	ball.kill()
	phase = Phase.POINT_OVER
	_t = 0.8
	set_meta("let", true)


func _point_to(team: int, call: String) -> void:
	if phase != Phase.RALLY:
		return
	phase = Phase.POINT_OVER
	_t = 0.0
	ball.kill()
	var res := score.point_to(team)
	if call in ["Out!", "Net!", "Double fault"]:
		Sfx.crowd("groan", 0.75) # "ohh..."
	for p in players:
		if p.pid != "":
			SessionStats.best("Table Tennis", "longest_rally", p.name_, _rally)
	if call == "Ace!" and server and server.pid != "":
		SessionStats.add("Table Tennis", "aces", server.name_)
	replay.mark((2.0 if call in ["Ace!", "Winner!"] else 1.0) + _rally * 0.25 + (1.0 if res != "point" else 0.0),
		"%s · %s" % [team_names[team], ("%d-shot rally" % _rally) if _rally >= 6 else call])
	for p in players:
		p.character.reaction = "cheer" if p.team == team else "sad"
	_update_scoreboard()
	Crowd.cheer(1.0 if res != "point" else (0.7 if _rally >= 6 or call == "Ace!" else 0.3))
	print("[tt] %s -> point %s (%s)  %d-%d  games %d-%d  rally %d" % [call, team_names[team], res, score.points[0], score.points[1], score.games[0], score.games[1], _rally])
	var msg := call
	if _rally >= 8:
		msg = "%d-shot rally!" % _rally
	if res == "game":
		msg = "Game " + str(team_names[team])
	elif res == "match":
		msg = "Match won!"
	hud.big_message(msg, team == 0 or res == "match")
	for p in players:
		if is_human(p):
			var won := p.team == team
			var feel := "double" if won else "tick"
			if res == "game":
				feel = "strong" if won else "tick"
			elif res == "match":
				feel = "long" if won else "out"
			_msg(p.pid, {"type": "haptic", "p": feel})
	set_meta("result", res)


func _after_point() -> void:
	if has_meta("let"):
		remove_meta("let")
		_setup_point()
		return
	var res: String = get_meta("result", "point")
	remove_meta("result")
	if res == "match":
		phase = Phase.OVER
		var names: Array = []
		var winners: Array = []
		for p in players:
			if p.pid != "" and not names.has(p.name_):
				names.append(p.name_)
				if p.team == score.winner():
					winners.append(p.name_)
		SessionStats.match_result("Table Tennis", names, winners)
		Pad.pointer_visible = true
		replay.play_best(func(): hud.show_results())
		phone_message.emit({"to": "*", "type": "hint", "text": "Point and press A"})
		return
	_setup_point()


func _msg(pid: String, data: Dictionary) -> void:
	if pid == "" or pid == "keyboard":
		return
	var d := data.duplicate()
	d["to"] = pid
	phone_message.emit(d)


func _haptic(p: TTPlayer, kind: String) -> void:
	if is_human(p):
		_msg(p.pid, {"type": "haptic", "p": kind})


# --------------------------------------------------------------- camera

func _cam_for(team: int) -> Array:
	var f := 1.0 if team == 0 else -1.0
	var bx := ball.global_position.x if ball.mode == TTBall.Mode.FLYING else 0.0
	return [Vector3(bx * 0.25 + 0.75 * f, 3.15, f * 3.45), Vector3(bx * 0.15 + 0.1 * f, 0.5, -f * 0.5)]


func _update_camera(delta: float) -> void:
	var c := _cam_for(0)
	if phase == Phase.INTRO:
		var k := smoothstep(0.0, 2.2, _t)
		var a := lerpf(-1.6, 0.0, k)
		var r := lerpf(9.0, 3.35, k)
		_cam_pos = Vector3(sin(a) * r + 0.7 * k, lerpf(5.0, 3.05, k), cos(a) * r)
		_cam_look = Vector3(0.1 * k, 0.55, lerpf(0.0, -0.45, k))
		camera.look_at_from_position(_cam_pos, _cam_look)
		return
	var k2 := 1.0 - exp(-delta * 4.0)
	_cam_pos = _cam_pos.lerp(c[0], k2)
	_cam_look = _cam_look.lerp(c[1], k2)
	camera.look_at_from_position(_cam_pos, _cam_look)


func _setup_split() -> void:
	if not (is_human(players[0]) and is_human(players[1])):
		return
	_split_layer = CanvasLayer.new()
	_split_layer.layer = 0
	add_child(_split_layer)
	var bg := ColorRect.new()
	bg.color = Color.WHITE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_split_layer.add_child(bg)
	var box := HBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 6)
	_split_layer.add_child(box)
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
		cam.fov = 58.0
		cam.near = 0.05
		vp.add_child(cam)
		cam.current = true
		_split_cams.append(cam)
	_split_on = true
	get_viewport().disable_3d = true


func _update_split(delta: float) -> void:
	if not _split_on:
		return
	var k := 1.0 - exp(-delta * 4.0)
	for i in 2:
		var c := _cam_for(i)
		_split_state[i][0] = (_split_state[i][0] as Vector3).lerp(c[0], k)
		_split_state[i][1] = (_split_state[i][1] as Vector3).lerp(c[1], k)
		_split_cams[i].look_at_from_position(_split_state[i][0], _split_state[i][1])


func _exit_tree() -> void:
	get_viewport().disable_3d = false


## Main runs the "everyone tap A or B" skip vote while this is true.
func skippable() -> bool:
	return phase == Phase.INTRO or phase == Phase.POINT_OVER or (replay != null and replay.playing)


func skip() -> void:
	if replay and replay.playing:
		replay.skip()
	else:
		_t = 99.0


func _start_replay_recording() -> void:
	replay = Replay.new()
	replay.camera = camera
	add_child(replay)
	replay.track(ball)
	for p in players:
		replay.track_toon(p.character)
		replay.track(p.racket)
