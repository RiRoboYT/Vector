class_name BowlingGame
extends Node3D
## A 10-frame game for 1-8 players. Each player bowls a full frame, then
## the next player is up; input is locked to the current player's phone.
##
## Controls (phone):  Left/Right = move or turn, A = switch Move/Turn,
## hold B -> swing arm back -> swing forward -> let go of B to release.
## Ball speed comes from how fast the phone is rotating forward at release
## (gyro), spin from twisting the wrist around the phone's long axis.
## Keyboard fallback: arrows, Enter = A, hold Space = B (longer = faster),
## hold Q / E while releasing for left / right spin.

signal finished(action: String) # "again" or "menu"
## data["to"] = a phone id, or "*" for every phone
signal phone_message(data: Dictionary)

enum State { TURN_INTRO, AIM, SWING, ROLL, SETTLE, RESULT, OVER }
enum Mode { MOVE, TURN }

const MOVE_SPEED := 0.55 # m/s
const TURN_SPEED := deg_to_rad(5.0) # rad/s
const MAX_X := 0.42
const MAX_ANGLE := deg_to_rad(5.0)
const MIN_FORWARD_RATE := 50.0 # deg/s: slower than this is not a throw
const START_Z := 2.0 # where the bowler stands while aiming
const FOUL_Z := 0.45 # where the approach ends (just behind the foul line)
const APPROACH_TIME := 1.0 # seconds for the 3-step approach while swinging

var roster: Players
var lane: BowlingLane
var ball: BowlingBall
var pins: Array[BowlingPin] = []
var bowler: ToonRig
var camera: Camera3D
var replay: Replay
var hud: BowlingHud
var scores: Array[BowlingScore] = []
var cur := 0 # current player index
var score: BowlingScore:
	get:
		return scores[cur]
var _aims: Array[Vector2] = [] # per-player (ball_x, angle)
var _frame_before := 0

var state := State.AIM
var mode := Mode.MOVE
var ball_x := 0.0 # where the ball will be released across the lane
var angle := 0.0 # aim angle, + = right

var _guides: Node3D
var _move_arrows: Node3D
var _turn_arrows: Node3D
var _state_t := 0.0
var _standing_before := 10
var _gutter := false
var _swing_angle := 0.0 # deg, phone rotation since B was pressed
var _back_sign := 0.0
var _hist: Array = [] # [t_ms, rate_x, rate_y]
var _last_gyro_t := -1.0
var _keyboard_swing := false
var _spin_pending := false
var _spin_release_t := 0.0
var _spin_accum := 0.0
var _arm := 0.0 # displayed arm angle (rad)
var _follow_through := 0.0
var _approach := 0.0 # 0 = at the start spot, 1 = at the foul line
var _post_t := 0.0 # time since release
var _hand_off := 0.55 # sideways distance from the bowler's centre to the ball
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO


func _ready() -> void:
	lane = BowlingLane.new()
	add_child(lane)
	for i in 10:
		var p := BowlingPin.new(i + 1, BowlingLane.PIN_SPOTS[i])
		add_child(p)
		pins.append(p)
	ball = BowlingBall.new()
	add_child(ball)
	bowler = ToonRig.new()
	bowler.pants = Color("2b2f45")
	bowler.bowling = true
	bowler.outfit = "bowling"
	add_child(bowler)
	bowler.posed.connect(func():
		# keep the ball in the hand exactly as the arm is drawn this frame
		if state == State.AIM or state == State.SWING or state == State.TURN_INTRO:
			ball.hold(bowler.hand_world + Vector3(0, -0.05, 0)))
	camera = Camera3D.new()
	camera.fov = 56.0
	camera.near = 0.05
	add_child(camera)
	camera.current = true
	_build_guides()
	hud = BowlingHud.new()
	add_child(hud)
	hud.play_again.connect(func(): finished.emit("again"))
	hud.to_menu.connect(func(): finished.emit("menu"))
	roster.gyro_sample.connect(_on_gyro)
	_new_game()
	_start_replay_recording()
	if OS.get_cmdline_user_args().has("--test-results"): # test helper
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for sc in scores:
			while not sc.is_over():
				sc.add(rng.randi_range(maxi(0, sc.pins_standing() - 4), sc.pins_standing()))
		cur = 1
		_refresh_hud()
		if OS.get_cmdline_user_args().has("--show-final"):
			hud.show_results(scores, roster.players)
			Pad.pointer_visible = true
			state = State.OVER
		return
	if OS.get_cmdline_user_args().has("--autothrow"): # test helper
		await get_tree().create_timer(2.0).timeout
		Pad.phone_button(Pad.B, true)
		await get_tree().create_timer(0.5).timeout
		Pad.phone_button(Pad.B, false)


func _new_game() -> void:
	scores.clear()
	_aims.clear()
	for p in roster.players:
		scores.append(BowlingScore.new())
		_aims.append(Vector2.ZERO)
	cur = 0
	_cam_pos = _aim_cam_pos()
	_cam_look = _aim_cam_look()
	bowler.set_ghost.call_deferred(1.0)
	_start_turn.call_deferred()


func player() -> Players.Player:
	return roster.players[cur]


func _start_turn() -> void:
	state = State.TURN_INTRO
	_state_t = 0.0
	_full_rack()
	_approach = 0.0
	_post_t = 0.0
	bowler.set_look(Character.seed_for(player().name), player().color) # each player bowls as their own person
	ball.set_color(player().color)
	bowler.set_ghost(1.0)
	ball_x = _aims[cur].x
	angle = _aims[cur].y
	mode = Mode.MOVE
	ball.rolling = false
	ball.hold(bowler.hand_world)
	_guides.visible = false
	hud.show_hints(false)
	var p := player()
	print("[bowling] turn: %s (frame %d)" % [p.name, score.current_frame() + 1])
	bowler.set_ghost_tint(p.color)
	roster.lock_to(p.pid)
	var shared := roster.players_of(p.pid).size() > 1
	var solo := roster.players.size() == 1
	if not solo:
		hud.turn_banner(p.name, p.color, "Pass the phone to %s" % p.name if shared else "")
	_refresh_hud()
	for q in roster.players:
		if q.pid != p.pid:
			phone_message.emit({"to": q.pid, "type": "turn", "mine": false, "text": "%s is bowling…" % p.name})
	phone_message.emit({"to": p.pid, "type": "turn", "mine": true, "text": "Your turn, %s! Press A when ready" % p.name if not solo else ""})
	phone_message.emit({"to": p.pid, "type": "haptic", "p": "double"})


func _update_intro() -> void:
	var solo := roster.players.size() == 1
	if (solo and _state_t > 0.3) or (_state_t > 0.6 and Pad.just_pressed(Pad.A)):
		hud.hide_banner()
		_enter_aim()


func _refresh_hud() -> void:
	hud.set_scores(scores, roster.players, cur)
	if lane.monitor:
		lane.monitor_l.text = "%s\nFrame %d   %d" % [player().name.left(12).to_upper(), mini(scores[cur].current_frame() + 1, 10), scores[cur].total()]
		lane.monitor.text = "%s\nFrame %d   %d" % [player().name.left(12).to_upper(), mini(scores[cur].current_frame() + 1, 10), scores[cur].total()]


func _full_rack() -> void:
	for p in pins:
		p.reset_to_spot()


# ------------------------------------------------------------------ loop

func _process(delta: float) -> void:
	_state_t += delta
	match state:
		State.TURN_INTRO:
			_update_intro()
		State.AIM:
			_update_aim(delta)
		State.SWING:
			_update_swing(delta)
		State.ROLL:
			_update_roll()
		State.SETTLE:
			_update_settle()
		State.RESULT:
			if _state_t > 1.9:
				_next_roll()
	_update_spin()
	_update_bowler(delta)
	_update_camera(delta)
	Sfx.roll(ball.linear_velocity.length() if ball.rolling and ball.global_position.y > -0.15 and ball.global_position.z > -BowlingLane.DECK_END else 0.0)
	hud.set_pins(_standing_mask())
	hud.set_compact(state == State.AIM or state == State.SWING or state == State.ROLL)
	_refresh_hud()


func _update_aim(delta: float) -> void:
	if Pad.just_pressed(Pad.A):
		mode = Mode.TURN if mode == Mode.MOVE else Mode.MOVE
		Sfx.click(0.8, 1.1 if mode == Mode.TURN else 0.95)
		hud.set_mode(mode == Mode.TURN)
	var dir := (1.0 if Pad.is_down(Pad.RIGHT) else 0.0) - (1.0 if Pad.is_down(Pad.LEFT) else 0.0)
	if mode == Mode.MOVE:
		ball_x = clampf(ball_x + dir * MOVE_SPEED * delta, -MAX_X, MAX_X)
	else:
		angle = clampf(angle + dir * TURN_SPEED * delta, -MAX_ANGLE, MAX_ANGLE)
	_aims[cur] = Vector2(ball_x, angle)
	_place_guides()
	if Pad.just_pressed(Pad.B):
		_start_swing()


func _enter_aim() -> void:
	state = State.AIM
	_state_t = 0.0
	_approach = 0.0
	bowler.set_ghost(1.0)
	ball.hold(bowler.hand_world)
	_guides.visible = true
	_follow_through = 0.0
	hud.set_mode(mode == Mode.TURN)
	hud.show_hints(true)
	phone_message.emit({"to": player().pid, "type": "hint", "text": "◀ ▶ move/turn · A switch · hold B and swing"})


# ----------------------------------------------------------------- swing

func _start_swing() -> void:
	state = State.SWING
	_state_t = 0.0
	bowler.set_ghost(0.0) # solid while bowling, like stepping up for real
	_swing_angle = 0.0
	_back_sign = 0.0
	_keyboard_swing = Pad.instance_motion == null or not Pad.instance_motion.has_data
	_guides.visible = false
	hud.show_hints(false)


func _on_gyro(t: float, rx: float, ry: float, _rz := 0.0) -> void:
	var dt := 1.0 / 60.0 if _last_gyro_t < 0.0 else clampf((t - _last_gyro_t) / 1000.0, 0.0, 0.05)
	_last_gyro_t = t
	_hist.append([t, rx, ry])
	while _hist.size() > 0 and t - float(_hist[0][0]) > 700.0:
		_hist.pop_front()
	if state == State.SWING and not _keyboard_swing:
		_swing_angle += rx * dt
		if _back_sign == 0.0 and absf(_swing_angle) > 12.0:
			_back_sign = signf(_swing_angle) # first big rotation = back swing
	if _spin_pending:
		_spin_accum += ry * dt


func _update_swing(_delta: float) -> void:
	if _keyboard_swing:
		_swing_angle = -minf(_state_t * 190.0, 95.0)
		_back_sign = 1.0
	if Pad.just_released(Pad.B) or (not Pad.is_down(Pad.B) and _state_t > 0.05):
		_release()


func _release() -> void:
	var speed := 0.0
	var spin := 0.0
	if _keyboard_swing:
		speed = remap(clampf(_state_t, 0.15, 0.7), 0.15, 0.7, 4.0, 9.5)
		spin = (0.6 if Input.is_key_pressed(KEY_E) else 0.0) - (0.6 if Input.is_key_pressed(KEY_Q) else 0.0)
		if _state_t < 0.12:
			_cancel_swing()
			return
	else:
		var now_t := _last_gyro_t
		var fwd := 0.0
		for h in _hist:
			if now_t - float(h[0]) <= 130.0:
				var r: float = -_back_sign * float(h[1]) if _back_sign != 0.0 else absf(float(h[1]))
				fwd = maxf(fwd, r)
		if fwd < MIN_FORWARD_RATE:
			_cancel_swing()
			return
		speed = remap(clampf(fwd, 60.0, 650.0), 60.0, 650.0, 3.2, 10.0)
		# wrist twist just before release (continues to be measured a moment after)
		_spin_accum = 0.0
		for h in _hist:
			if now_t - float(h[0]) <= 250.0:
				_spin_accum += float(h[2]) / 60.0
		_spin_pending = true
		_spin_release_t = Time.get_ticks_msec()
	var dir := Basis(Vector3.UP, -angle) * Vector3.FORWARD
	var line_x := ball_x + dir.x / maxf(absf(dir.z), 0.001) * (START_Z - 0.45 - minf(bowler.hand_world.z - 0.05, 0.6))
	var from := Vector3(line_x, BowlingBall.RADIUS + 0.004, minf(bowler.hand_world.z - 0.05, 0.6))
	_post_t = 0.0
	ball.launch(from, dir * speed)
	ball.spin = spin
	_follow_through = 1.0
	_standing_before = _count_standing()
	_frame_before = score.current_frame()
	_gutter = false
	state = State.ROLL
	_state_t = 0.0
	hud.show_speed(speed)
	print("[bowling] release speed=%.1f m/s x=%.2f angle=%.1f deg" % [speed, from.x, rad_to_deg(angle)])
	phone_message.emit({"to": player().pid, "type": "hint", "text": "Nice throw!"})
	phone_message.emit({"to": player().pid, "type": "haptic", "p": "tap"})


func _cancel_swing() -> void:
	print("[bowling] swing cancelled (too slow)")
	hud.flash("Swing your arm to throw!")
	_enter_aim()


func _update_spin() -> void:
	if not _spin_pending:
		return
	if Time.get_ticks_msec() - _spin_release_t > 140:
		_spin_pending = false
		var twist := _spin_accum
		ball.spin = 0.0 if absf(twist) < 8.0 else clampf(signf(twist) * (absf(twist) - 8.0) / 50.0, -1.0, 1.0)
		print("[bowling] wrist twist=%.0f deg -> spin=%.2f" % [twist, ball.spin])


# -------------------------------------------------------- roll and settle

func _update_roll() -> void:
	var p := ball.global_position
	if absf(p.x) > BowlingLane.LANE_HALF + 0.02 and p.z > -BowlingLane.LANE_LEN + 0.4:
		_gutter = true
	var stalled := ball.linear_velocity.length() < 0.25 and _state_t > 1.0
	if p.z < -BowlingLane.LANE_LEN + 0.7 and not _gutter and _standing_before == 10 and absf(p.x) < BowlingLane.LANE_HALF:
		Fx.slowmo(get_tree(), 0.4, 0.9) # dramatic pin action
	if p.z < -BowlingLane.LANE_LEN + 0.7 or p.y < -0.2 or stalled or _state_t > 9.0:
		state = State.SETTLE
		_state_t = 0.0


func _update_settle() -> void:
	var calm := true
	for p in pins:
		if p.visible and (p.linear_velocity.length() > 0.06 or p.angular_velocity.length() > 0.4):
			calm = false
	if (_state_t > 1.6 and calm) or _state_t > 5.0:
		_count_result()


func _count_result() -> void:
	var standing := _count_standing()
	var knocked := maxi(0, _standing_before - standing)
	var text := ""
	if _standing_before == 10 and knocked == 10:
		text = "STRIKE!"
		SessionStats.add("Bowling", "strikes", player().name)
		phone_message.emit({"to": player().pid, "type": "haptic", "p": "strong"})
	elif _standing_before < 10 and standing == 0:
		text = "SPARE!"
		SessionStats.add("Bowling", "spares", player().name)
		phone_message.emit({"to": player().pid, "type": "haptic", "p": "double"})
	elif knocked == 0:
		text = "GUTTER" if _gutter else "MISS"
	else:
		text = "%d PIN%s" % [knocked, "" if knocked == 1 else "S"]
	score.add(knocked)
	print("[bowling] %s: %s  (knocked %d, total %d)" % [player().name, text, knocked, score.total()])
	hud.big_message(text, text.ends_with("!"))
	if text.ends_with("!"):
		var who := player()
		replay.mark(3.0 if text == "STRIKE!" else 2.0, "%s · %s" % [who.name, text.trim_suffix("!").capitalize()], func():
			bowler.set_look(Character.seed_for(who.name), who.color)
			ball.set_color(who.color)
			bowler.set_ghost(0.0))
		bowler.react("cheer", 2.0)
		if text == "STRIKE!":
			hud.add_child(Confetti.new(90))
	elif knocked == 0:
		bowler.react("sad", 2.0)
	state = State.RESULT
	_state_t = 0.0


func _next_roll() -> void:
	if score.is_over() or score.current_frame() != _frame_before:
		_next_player()
		return
	if score.pins_standing() == 10:
		_full_rack()
	else:
		for p in pins:
			if p.is_standing():
				p.reset_to_spot()
			else:
				p.remove()
	ball.rolling = false
	_enter_aim()


func _next_player() -> void:
	for k in range(1, roster.players.size() + 1):
		var i := (cur + k) % roster.players.size()
		if not scores[i].is_over():
			cur = i
			_start_turn()
			return
	# everyone has finished
	state = State.OVER
	var names: Array = []
	var top := -1
	for i in roster.players.size():
		names.append(roster.players[i].name)
		top = maxi(top, scores[i].total())
		SessionStats.best("Bowling", "best_score", roster.players[i].name, scores[i].total())
	var winners: Array = []
	if roster.players.size() > 1:
		for i in roster.players.size():
			if scores[i].total() == top:
				winners.append(roster.players[i].name)
	SessionStats.match_result("Bowling", names, winners)
	roster.lock_to("")
	Pad.pointer_visible = true
	replay.play_best(func(): hud.show_results(scores, roster.players))
	phone_message.emit({"to": "*", "type": "turn", "mine": true, "text": ""})
	phone_message.emit({"to": "*", "type": "hint", "text": "Point and press A"})


func _count_standing() -> int:
	var n := 0
	for p in pins:
		if p.is_standing():
			n += 1
	return n


func _standing_mask() -> Array[bool]:
	var out: Array[bool] = []
	for p in pins:
		out.append(p.is_standing())
	return out


# ---------------------------------------------------------------- visuals

func _update_bowler(delta: float) -> void:
	# --- approach: 3 steps while swinging, finish the slide after release
	var released := state == State.ROLL or state == State.SETTLE or state == State.RESULT or state == State.OVER
	if state == State.SWING:
		_approach = minf(1.0, _approach + delta / APPROACH_TIME)
	elif released:
		_approach = minf(1.0, _approach + delta * 4.0)
		_post_t += delta
	var p := ease(_approach, -1.6) # smooth start and stop
	var dir := Basis(Vector3.UP, -angle) * Vector3.FORWARD
	if state == State.AIM or state == State.TURN_INTRO:
		# keep the ball (not the body) exactly on the aim line
		var off := (bowler.hand_world - bowler.position).dot(Basis(Vector3.UP, -angle) * Vector3.RIGHT)
		_hand_off = lerpf(_hand_off, off, 0.3)
	var start := Vector3(ball_x, 0.0, START_Z) - (Basis(Vector3.UP, -angle) * Vector3.RIGHT) * _hand_off
	bowler.position = start + dir * (START_Z - FOUL_Z) * p
	bowler.rotation.y = -angle
	var walking := state == State.SWING or (released and _approach < 1.0)
	bowler.step_phase = _approach * 3.0 * PI # three steps
	bowler.walk_amount = lerpf(bowler.walk_amount, 1.0 if walking and _approach < 0.9 else 0.0, 1.0 - exp(-delta * 10.0))
	var lean_t := 0.0
	var crouch_t := 0.0
	var slide_t := 0.0
	var arm_out := 0.0
	if state == State.SWING:
		lean_t = 0.28 * _approach
		crouch_t = 0.07 * _approach
		slide_t = clampf((_approach - 0.7) / 0.3, 0.0, 1.0) * 0.6
		arm_out = _approach
	elif released:
		# hold the finish pose, then slowly stand up and watch the pins
		var hold := clampf(1.0 - (_post_t - 1.2) / 1.0, 0.25, 1.0)
		lean_t = 0.38 * hold
		crouch_t = 0.11 * hold
		slide_t = hold
		arm_out = hold
	var kk := 1.0 - exp(-delta * 9.0)
	bowler.lean = lerpf(bowler.lean, lean_t, kk)
	bowler.crouch = lerpf(bowler.crouch, crouch_t, kk)
	bowler.slide = lerpf(bowler.slide, slide_t, kk)
	bowler.balance_arm = lerpf(bowler.balance_arm, arm_out, kk)
	var target := 0.0
	if state == State.SWING:
		target = deg_to_rad(clampf(-_back_sign * _swing_angle if _back_sign != 0.0 else -absf(_swing_angle) * 0.5, -100.0, 110.0))
	elif _follow_through > 0.0:
		_follow_through = maxf(0.0, _follow_through - delta * 0.7)
		target = deg_to_rad(95.0) * minf(1.0, _follow_through * 2.0)
	_arm = lerpf(_arm, target, 1.0 - exp(-delta * 25.0))
	bowler.swing_angle = _arm
	if state == State.SWING and OS.has_environment("VS_DEBUG"):
		print("[arm] swing_angle=%.0f back_sign=%.0f arm=%.0f hand=%s" % [_swing_angle, _back_sign, rad_to_deg(_arm), bowler.hand_world])
	if state == State.AIM or state == State.SWING or state == State.TURN_INTRO:
		ball.hold(bowler.hand_world + Vector3(0, -0.05, 0))


func _aim_cam_pos() -> Vector3:
	# behind the bowler, lane straight up the middle of the screen,
	# bowler a little to the left so the pins stay visible
	return Vector3(ball_x * 0.7 + 0.1, 1.9, START_Z + 2.5)


func _aim_cam_look() -> Vector3:
	return Vector3(ball_x * 0.35 + sin(angle) * 6.0, 0.2, -17.0)


func _update_camera(delta: float) -> void:
	var tp: Vector3
	var tl: Vector3
	var k := 4.0
	match state:
		State.TURN_INTRO, State.AIM, State.SWING, State.OVER:
			tp = _aim_cam_pos()
			tl = _aim_cam_look()
			k = 6.0
		State.ROLL:
			var b := ball.global_position
			var z := maxf(b.z, -13.5)
			tp = Vector3(b.x * 0.5, 0.75, z + 2.3)
			tl = Vector3(b.x * 0.5, 0.15, z - 6.0)
			k = 8.0
			if b.z < -12.0:
				tp = Vector3(0, 1.0, -14.9)
				tl = Vector3(0, 0.15, -18.8)
				k = 3.0
		_:
			tp = Vector3(0, 1.0, -14.9)
			tl = Vector3(0, 0.15, -18.8)
			k = 3.0
	var f := 1.0 - exp(-delta * k)
	_cam_pos = _cam_pos.lerp(tp, f)
	_cam_look = _cam_look.lerp(tl, f)
	camera.look_at_from_position(_cam_pos, _cam_look)


func _build_guides() -> void:
	_guides = Node3D.new()
	add_child(_guides)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(1.0, 0.27, 0.2, 0.85)
	red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var line := Node3D.new()
	line.name = "Line"
	line.position.z = START_Z - 0.45 # starts at the bowler, pivots there
	_guides.add_child(line)
	for i in 24:
		var d := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.025, 0.002, 0.22)
		d.mesh = bm
		d.material_override = red
		d.position = Vector3(0, 0.004, -i * 0.42)
		line.add_child(d)
	# straight arrows (Move mode)
	_move_arrows = Node3D.new()
	_guides.add_child(_move_arrows)
	for side in [-1.0, 1.0]:
		var a := MeshInstance3D.new()
		a.mesh = _arrow_mesh(side)
		a.material_override = red
		a.position = Vector3(side * 0.42, 0.005, START_Z - 0.3)
		_move_arrows.add_child(a)
	# curved arrows (Turn mode)
	_turn_arrows = Node3D.new()
	_guides.add_child(_turn_arrows)
	for side in [-1.0, 1.0]:
		var a := MeshInstance3D.new()
		a.mesh = _arc_arrow_mesh(side)
		a.material_override = red
		a.position = Vector3(0, 0.005, -0.4)
		_turn_arrows.add_child(a)


func _place_guides() -> void:
	var hx := ball_x
	_guides.position = Vector3(hx, 0, 0)
	(_guides.get_node("Line") as Node3D).rotation.y = -angle
	_move_arrows.visible = mode == Mode.MOVE
	_turn_arrows.visible = mode == Mode.TURN


func _arrow_mesh(side: float) -> ArrayMesh:
	var poly := PackedVector2Array([
		Vector2(0.0, -0.035), Vector2(0.22, -0.035), Vector2(0.22, -0.08), Vector2(0.34, 0.0),
		Vector2(0.22, 0.08), Vector2(0.22, 0.035), Vector2(0.0, 0.035)])
	for i in poly.size():
		poly[i].x *= side
	return _flat(poly)


func _arc_arrow_mesh(side: float) -> ArrayMesh:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var r := 0.55
	for i in 13:
		var a := deg_to_rad(8.0 + i * 2.5) * side
		outer.append(Vector2(sin(a) * (r + 0.03), -cos(a) * (r + 0.03)))
		inner.append(Vector2(sin(a) * (r - 0.03), -cos(a) * (r - 0.03)))
	var ae := deg_to_rad(38.0) * side
	var tip := Vector2(sin(ae + 0.12 * side) * r, -cos(ae + 0.12 * side) * r)
	var poly := outer.duplicate()
	poly.append(Vector2(sin(ae) * (r + 0.08), -cos(ae) * (r + 0.08)))
	poly.append(tip)
	poly.append(Vector2(sin(ae) * (r - 0.08), -cos(ae) * (r - 0.08)))
	inner.reverse()
	poly.append_array(inner)
	if side < 0:
		poly.reverse()
	return _flat(poly)


func _flat(poly: PackedVector2Array) -> ArrayMesh:
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		poly.reverse()
		idx = Geometry2D.triangulate_polygon(poly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in idx:
		st.add_vertex(Vector3(poly[i].x, 0, poly[i].y))
	return st.commit()


## Main runs the "everyone tap A or B" skip vote while this is true.
func skippable() -> bool:
	return state == State.RESULT or (replay != null and replay.playing)


func skip() -> void:
	if replay and replay.playing:
		replay.skip()
	else:
		_state_t = 99.0


func _start_replay_recording() -> void:
	replay = Replay.new()
	replay.camera = camera
	add_child(replay)
	replay.track(ball)
	for p in pins:
		replay.track(p)
	replay.track_toon(bowler)
