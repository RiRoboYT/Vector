class_name FightGame
extends Node3D
## 1v1 arena fighter in the dojo. Two phones (or one phone vs the CPU).
## Phone game pad: D-pad (move, jump, crouch) + Punch, Kick, Special, Block.
## Best of 3 rounds, 60 s each; arcade call-outs: COMBO! CRITICAL! COUNTER!
## K.O.! PERFECT!

signal finished(action: String)
signal phone_message(data: Dictionary)

enum Phase { SELECT, INTRO, CALL, FIGHT, KO, ROUND_END, OVER }

const ROUND_TIME := 60.0
const WIN_ROUNDS := 2

var roster: Players
var difficulty := 1

var dojo: Dojo
var fighters: Array[Fighter] = []
var pids := ["", ""] # controlling phone per side ("" = CPU)
var names := ["", ""]
var picks := ["ryo", "darius"]
var ready_pick := [false, false]
var hud: FightHud
var camera: Camera3D
var replay: Replay
var gore: FightGore
## Test hook: returns [camera position, look target] to override the camera.
var cam_override := Callable()
var phase := Phase.SELECT
var round_no := 1
var wins := [0, 0]
var clock := ROUND_TIME
var _t := 0.0
var _held := [{}, {}] # side -> {id: bool}
var _ai := [{}, {}]
var _hitstop := 0.0
var _shake := 0.0
var _projectiles: Array = []
var _cam_pos := Vector3(0, 1.6, 6.0)
var _cam_look := Vector3(0, 1.1, 0)
var _ko_side := -1
var perfect := false


func _ready() -> void:
	gore = FightGore.new()
	add_child(gore)
	dojo = Dojo.new()
	add_child(dojo)
	camera = Camera3D.new()
	camera.fov = 42.0
	add_child(camera)
	camera.current = true
	hud = FightHud.new()
	hud.game = self
	add_child(hud)
	hud.play_again.connect(func(): finished.emit("again"))
	hud.to_menu.connect(func(): finished.emit("menu"))
	var humans: Array = []
	if roster and not OS.get_cmdline_user_args().has("--cpu-vs-cpu"):
		var seen := {}
		for p in roster.players:
			if not seen.has(p.pid):
				seen[p.pid] = true
				humans.append(p)
	for i in 2:
		if i < humans.size():
			pids[i] = humans[i].pid
			names[i] = humans[i].name
		else:
			pids[i] = ""
			names[i] = "CPU"
	if roster:
		roster.phone_button.connect(_on_button)
	for i in 2:
		if pids[i] != "" and pids[i] != "keyboard":
			_msg(pids[i], {"type": "layout", "mode": "fight"})
	picks = ["ryo", "darius"] if pids[1] != "" else ["ryo", Fighter.ORDER[randi() % 4]]
	if pids[1] == "":
		ready_pick[1] = true
	if pids[0] == "" or OS.get_cmdline_user_args().has("--quick-fight"):
		ready_pick = [true, true]
	_spawn_fighters()
	phase = Phase.SELECT
	_t = 0.0
	replay = Replay.new()
	replay.camera = camera
	add_child(replay)


func _spawn_fighters() -> void:
	for f in fighters:
		f.queue_free()
	fighters.clear()
	for i in 2:
		var f := Fighter.new()
		f.setup(picks[i], 1.0 if i == 0 else -1.0)
		f.cpu = pids[i] == ""
		add_child(f)
		f.position = Vector3(-1.6 if i == 0 else 1.6, 0, 0)
		f.attacked.connect(_on_attack)
		f.projectile.connect(_on_projectile)
		fighters.append(f)
		if gore.enabled:
			f.wounds = FightGore.Wounds.new(f)
	gore.clear()
	fighters[0].opponent = fighters[1]
	fighters[1].opponent = fighters[0]
	if replay:
		for f in fighters:
			replay.track(f)


func is_human(i: int) -> bool:
	return pids[i] != ""


# ------------------------------------------------------------------ input

func _side_of(pid: String) -> int:
	for i in 2:
		if pids[i] == pid:
			return i
	return -1


func _on_button(pid: String, id: String, down: bool) -> void:
	var i := _side_of(pid)
	if i < 0:
		return
	_held[i][id] = down
	if not down:
		return
	if phase == Phase.SELECT:
		if ready_pick[i]:
			return
		var k := Fighter.ORDER.find(picks[i])
		if id == "L" or id == "U":
			picks[i] = Fighter.ORDER[(k + 3) % 4]
			Sfx.click(0.6, 1.2)
			_spawn_fighters()
		elif id == "R" or id == "D":
			picks[i] = Fighter.ORDER[(k + 1) % 4]
			Sfx.click(0.6, 1.2)
			_spawn_fighters()
		elif id in ["P", "K", "SP", "A"]:
			ready_pick[i] = true
			Sfx.play("pickup", 0.6, 1.0)
			_msg(pid, {"type": "haptic", "p": "double"})
		return
	if phase != Phase.FIGHT:
		return
	var f := fighters[i]
	match id:
		"P", "K", "SP", "U":
			f.press(id)


func _keyboard() -> void:
	# keyboard player: arrows / WASD to move, J punch, K kick, L special, Space / Shift block
	var i := _side_of("keyboard")
	if i < 0:
		return
	var h: Dictionary = _held[i]
	h["L"] = Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	h["R"] = Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	h["D"] = Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)
	h["BL"] = Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var i := _side_of("keyboard")
	if i < 0:
		return
	var map := {KEY_J: "P", KEY_K: "K", KEY_L: "SP", KEY_UP: "U", KEY_W: "U", KEY_ENTER: "P"}
	if map.has(event.keycode):
		if phase == Phase.SELECT:
			_on_button("keyboard", map[event.keycode], true)
			_held[i][map[event.keycode]] = false
		elif phase == Phase.FIGHT:
			fighters[i].press(map[event.keycode])
	elif phase == Phase.SELECT and event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D]:
		_on_button("keyboard", "L" if event.keycode in [KEY_LEFT, KEY_A] else "R", true)
		_held[i]["L"] = false
		_held[i]["R"] = false


# ------------------------------------------------------------- game loop

func _process(dt: float) -> void:
	_t += dt
	_keyboard()
	if _hitstop > 0.0:
		_hitstop -= dt
		_update_camera(dt)
		return
	match phase:
		Phase.SELECT:
			if ready_pick[0] and ready_pick[1] and _t > 0.3:
				_start_match()
		Phase.INTRO:
			if _t > 2.6:
				_call_round()
		Phase.CALL:
			if _t > 1.7:
				phase = Phase.FIGHT
				_t = 0.0
				hud.callout("FIGHT!", Color("ff4d3d"), 1.0)
				Sfx.play("go", 0.8, 0.8)
		Phase.FIGHT:
			clock -= dt
			_fight(dt)
			if clock <= 0.0:
				clock = 0.0
				_time_up()
		Phase.KO:
			for f in fighters:
				if f.state == Fighter.S.KO:
					f.ko_slide(dt)
				else:
					f.tick(dt)
			if _t > 3.2:
				_round_end()
		Phase.ROUND_END:
			if _t > 2.6:
				if wins[0] >= WIN_ROUNDS or wins[1] >= WIN_ROUNDS:
					_match_over()
				else:
					round_no += 1
					_call_round()
	_update_projectiles(dt)
	_update_camera(dt)


func _start_match() -> void:
	phase = Phase.INTRO
	_t = 0.0
	for f in fighters:
		f.intro_pose()
	hud.callout("%s  VS  %s" % [Fighter.ROSTER[picks[0]].name, Fighter.ROSTER[picks[1]].name], Color("ffd23c"), 2.2)


func _call_round() -> void:
	phase = Phase.CALL
	_t = 0.0
	clock = ROUND_TIME
	fighters[0].reset_round(-1.6)
	fighters[1].reset_round(1.6)
	for f in fighters:
		f.face_opponent()
	hud.callout("FINAL ROUND" if wins[0] == 1 and wins[1] == 1 else "ROUND %d" % round_no, Color("ffffff"), 1.5)
	Sfx.play("beep", 0.6, 0.8)


func _fight(dt: float) -> void:
	for i in 2:
		var f := fighters[i]
		if is_human(i):
			var h: Dictionary = _held[i]
			f.hold_dir = (1.0 if h.get("R", false) else 0.0) - (1.0 if h.get("L", false) else 0.0)
			f.hold_down = bool(h.get("D", false))
			f.hold_block = bool(h.get("BL", false))
		else:
			_ai_think(i, dt)
		f.face_opponent()
		f.tick(dt)
	# push boxes: fighters can't walk through each other
	var a := fighters[0]
	var b := fighters[1]
	var gap := b.position.x - a.position.x
	if absf(gap) < 0.7 and not (a.airborne() or b.airborne()):
		var push := (0.7 - absf(gap)) * 0.5 * (signf(gap) if gap != 0.0 else 1.0)
		a.position.x -= push
		b.position.x += push


# ------------------------------------------------------------------- hits

func _on_attack(f: Fighter, m: Dictionary) -> void:
	var o := f.opponent
	if o.state in [Fighter.S.KO, Fighter.S.DOWN, Fighter.S.GETUP]:
		return
	var dist := absf(o.position.x - f.position.x)
	var reach := float(m.reach)
	var h := str(m.height)
	# height rules: high attacks whiff over crouchers, lows miss jumpers
	if dist > reach + 0.25:
		return
	if h == "high" and o.crouching():
		return
	if h == "low" and o.airborne():
		return
	_resolve(f, o, m, f.strike_point())


func _resolve(f: Fighter, o: Fighter, m: Dictionary, at: Vector3) -> void:
	var side := fighters.find(f)
	if o.blocks(str(m.height)):
		o.block_hit(m, f.position.x)
		Fx.sparks(self, at, Color(0.5, 0.85, 1.0), 12)
		Sfx.play("block", 0.8, randf_range(0.9, 1.1))
		_hitstop = 0.05
		_haptic(1 - side, "tick")
		return
	var dmg := float(m.dmg) * float(f.data.power) * 1.35
	var counter := o.in_startup()
	var crit := not counter and randf() < 0.08
	if o.combo_from > 0:
		dmg *= pow(0.88, o.combo_from) # combo damage scaling
	if counter:
		dmg *= 1.3
	if crit:
		dmg *= 1.5
	o.combo_from += 1
	var combo := o.combo_from
	o.take_hit(m, dmg, f.position.x)
	f.meter = minf(100.0, f.meter + dmg * 0.9)
	var heavy: bool = m.get("heavy", false) or m.get("special", false) or crit
	_bleed(f, o, m, dmg, heavy, crit)
	if not gore.enabled:
		Fx.sparks(self, at, Color(1.0, 0.85, 0.4) if not crit else Color(1.0, 0.3, 0.2), 26 if heavy else 14)
	Sfx.play("punch" if m.get("ik", "") == "" else "kick", 0.95, randf_range(0.9, 1.1) * (0.85 if heavy else 1.0))
	_hitstop = 0.11 if heavy else 0.06
	_shake = 0.25 if heavy else 0.1
	_haptic(side, "hit")
	_haptic(1 - side, "strong" if heavy else "hit")
	if crit:
		hud.callout("CRITICAL!", Color("ff3b30"), 0.9, side)
		replay.mark(2.2, "%s · Critical!" % Fighter.ROSTER[f.id].name)
	elif counter:
		hud.callout("COUNTER!", Color("ffb020"), 0.8, side)
	if combo >= 2:
		hud.combo(side, combo)
		if combo >= 3:
			replay.mark(1.5 + combo * 0.3, "%d hit combo!" % combo)
	if o.hp <= 0.0:
		_ko(side)


## Blood and wounds for a landed hit.
func _bleed(f: Fighter, o: Fighter, m: Dictionary, dmg: float, heavy: bool, crit: bool) -> void:
	if not gore.enabled:
		return
	var h := str(m.height)
	var away := signf(o.position.x - f.position.x)
	var dir := Vector3(away, 0.35, randf_range(-0.35, 0.35))
	var power := dmg / 11.0 * (1.5 if heavy else 1.0) * (1.4 if crit else 1.0)
	var at := o.hit_point(h)
	if h in ["high", "over"]:
		var face := o.bone_world("Head") + Vector3(away * -0.08, 0.06, 0)
		gore.spray(face, dir, power)
		if heavy or crit or dmg > 14.0:
			gore.spit(face + Vector3(0, -0.04, 0), dir + Vector3(0, 0.2, 0), 0.45 if crit or m.get("special", false) else 0.15)
	elif h == "low":
		gore.spray(at, dir + Vector3(0, 0.3, 0), power * 0.35)
	else:
		# body shots: the blood comes out of the mouth
		gore.spray(o.bone_world("Head") + Vector3(away * -0.06, 0.02, 0), dir, power * 0.55)
	if o.wounds:
		o.wounds.add(h, dmg, heavy)


func _on_projectile(f: Fighter) -> void:
	var n := Node3D.new()
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	orb.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.5, 0.85, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.3, 0.7, 1.0)
	m.emission_energy_multiplier = 6.0
	orb.material_override = m
	n.add_child(orb)
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 0.75, 1.0)
	l.light_energy = 3.0
	l.omni_range = 3.0
	n.add_child(l)
	add_child(n)
	n.position = Vector3(f.position.x + f.facing * 0.7, 1.3, 0)
	_projectiles.append({"node": n, "owner": f, "dir": f.facing, "t": 0.0})
	Sfx.play("rocket", 0.7, 1.4)


func _update_projectiles(dt: float) -> void:
	for p in _projectiles.duplicate():
		p.t += dt
		var n: Node3D = p.node
		n.position.x += float(p.dir) * 9.0 * dt
		n.scale = Vector3.ONE * (1.0 + 0.15 * sin(p.t * 30.0))
		var f: Fighter = p.owner
		var o := f.opponent
		var hit := absf(o.position.x - n.position.x) < 0.45 and not o.crouching() and not o.airborne() and o.state not in [Fighter.S.KO, Fighter.S.DOWN]
		if hit:
			_resolve(f, o, Fighter.MOVES["spirit_blast"], n.global_position)
		if hit or absf(n.position.x) > 9.0:
			Fx.sparks(self, n.global_position, Color(0.5, 0.85, 1.0), 24)
			n.queue_free()
			_projectiles.erase(p)


func _ko(side: int) -> void:
	phase = Phase.KO
	_t = 0.0
	_ko_side = side
	wins[side] += 1
	perfect = fighters[side].hp >= Fighter.MAX_HP
	Fx.slowmo(get_tree(), 0.3, 1.1)
	var loser := fighters[1 - side]
	if gore.enabled:
		var away := signf(loser.position.x - fighters[side].position.x)
		var head := loser.bone_world("Head")
		gore.spray(head, Vector3(away, 0.5, 0), 2.4)
		gore.spit(head, Vector3(away, 0.4, 0), 0.7)
		get_tree().create_timer(1.6, true, false, true).timeout.connect(func():
			if is_instance_valid(loser):
				gore.pool(loser.bone_world("Head")))
	hud.callout("K.O.!", Color("ff3b30"), 2.2)
	Sfx.play("gong", 0.9, 1.0)
	replay.mark(4.0, "K.O.!  %s" % Fighter.ROSTER[fighters[side].id].name)
	_shake = 0.5
	for i in 2:
		_haptic(i, "strong" if i == side else "out")


func _time_up() -> void:
	var side := 0 if fighters[0].hp >= fighters[1].hp else 1
	phase = Phase.KO
	_t = 1.2
	_ko_side = side
	wins[side] += 1
	perfect = false
	hud.callout("TIME!", Color("ffd23c"), 1.6)
	Sfx.play("go", 0.7, 0.6)


func _round_end() -> void:
	phase = Phase.ROUND_END
	_t = 0.0
	var w := fighters[_ko_side]
	w.win_pose()
	hud.callout("PERFECT!" if perfect else "%s WINS" % Fighter.ROSTER[w.id].name.to_upper(), Color("ffd23c"), 2.2)
	if perfect:
		replay.mark(3.5, "Perfect!")


func _match_over() -> void:
	phase = Phase.OVER
	_t = 0.0
	var w := 0 if wins[0] > wins[1] else 1
	var played: Array = []
	for i in 2:
		if is_human(i):
			played.append(names[i])
	SessionStats.match_result("Fight", played, [names[w]] if is_human(w) else [])
	for i in 2:
		if is_human(i):
			SessionStats.add("Fight", "rounds", names[i], wins[i])
			_msg(pids[i], {"type": "layout", "mode": "pad"})
	_msg_all({"type": "hint", "text": "Point and press A"})
	replay.play_best(func():
		fighters[w].win_pose()
		Pad.pointer_visible = true
		hud.show_results(w))


# --------------------------------------------------------------------- CPU

func _ai_think(i: int, dt: float) -> void:
	var f := fighters[i]
	var o := f.opponent
	var st: Dictionary = _ai[i]
	st.t = float(st.get("t", 0.0)) - dt
	var dist := absf(o.position.x - f.position.x)
	var toward := signf(o.position.x - f.position.x)
	var react: float = [0.35, 0.6, 0.82][difficulty]
	# block incoming attacks
	if o.state == Fighter.S.ATTACK and dist < 1.8 and not st.get("committed", false):
		if randf() < react * dt * 7.0:
			f.hold_block = true
			f.hold_down = str(o.move.get("height", "")) == "low"
			st.t = 0.25
	elif float(st.t) <= 0.0:
		f.hold_block = false
		f.hold_down = false
		st.t = randf_range(0.18, 0.45) / (0.7 + difficulty * 0.3)
		if dist > 1.35:
			f.hold_dir = toward
			if randf() < 0.05:
				f.press("U")
			if f.meter >= 50.0 and f.id == "ryo" and randf() < 0.3:
				f.press("SP")
		else:
			f.hold_dir = -toward * (1.0 if randf() < 0.12 else 0.0)
			var r := randf()
			if f.meter >= 50.0 and r < 0.15:
				f.press("SP")
			elif r < 0.5:
				f.press("P")
				st.combo = randi_range(0, 2)
			elif r < 0.75:
				f.press("K")
			elif r < 0.88:
				f.hold_down = true
				f.press("K" if randf() < 0.5 else "P")
	# continue a combo
	if f.state == Fighter.S.ATTACK and int(st.get("combo", 0)) > 0 and f._chain_window():
		st.combo = int(st.combo) - 1
		f.press("P" if randf() < 0.6 else "K")
	_ai[i] = st


# ------------------------------------------------------------------ camera

func _update_camera(dt: float) -> void:
	if fighters.size() < 2:
		return
	var a := fighters[0].position
	var b := fighters[1].position
	var mid := (a + b) * 0.5
	var sep := absf(a.x - b.x)
	var want_pos := Vector3(mid.x * 0.85, 1.55, clampf(sep * 0.95 + 3.4, 4.3, 8.0))
	var want_look := Vector3(mid.x, 1.05, 0)
	if phase == Phase.SELECT:
		want_pos = Vector3(0, 1.5, 4.6)
		want_look = Vector3(0, 1.15, 0)
	elif phase == Phase.INTRO:
		var k := clampf(_t / 2.6, 0.0, 1.0)
		want_pos = Vector3(lerpf(-3.5, mid.x, k), lerpf(1.2, 1.55, k), lerpf(3.0, 5.2, k))
	elif phase == Phase.KO and _ko_side >= 0 and _t < 1.3 and fighters[1 - _ko_side].state == Fighter.S.KO:
		# finisher: low, close, in slow motion on the falling fighter
		var lf := fighters[1 - _ko_side]
		var hd := lf.bone_world("Head")
		var away := signf(lf.position.x - fighters[_ko_side].position.x)
		want_pos = Vector3(hd.x + away * 0.7, maxf(hd.y - 0.15, 0.45), 2.0)
		want_look = hd + Vector3(-away * 0.25, -0.1, 0)
	elif phase in [Phase.KO, Phase.ROUND_END] and _ko_side >= 0:
		var loser := fighters[1 - _ko_side].position
		want_pos = Vector3(loser.x + 1.2, 1.1, 3.4)
		want_look = Vector3(loser.x, 0.6, 0)
	var k2 := 1.0 - exp(-dt * (9.0 if phase == Phase.KO else 5.0))
	if cam_override.is_valid():
		var o: Array = cam_override.call()
		if not o.is_empty():
			want_pos = o[0]
			want_look = o[1]
			k2 = 1.0
	_cam_pos = _cam_pos.lerp(want_pos, k2)
	_cam_look = _cam_look.lerp(want_look, k2)
	var shake := Vector3.ZERO
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt)
		shake = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.12
	camera.look_at_from_position(_cam_pos + shake, _cam_look + shake * 0.5)


# ------------------------------------------------------------------- misc

func _haptic(side: int, p: String) -> void:
	if is_human(side):
		_msg(pids[side], {"type": "haptic", "p": p})


func _msg(pid: String, data: Dictionary) -> void:
	if pid == "" or pid == "keyboard":
		return
	var d := data.duplicate()
	d["to"] = pid
	phone_message.emit(d)


func _msg_all(data: Dictionary) -> void:
	var d := data.duplicate()
	d["to"] = "*"
	phone_message.emit(d)


func skippable() -> bool:
	return phase == Phase.INTRO or phase == Phase.ROUND_END or (replay != null and replay.playing)


func skip() -> void:
	if replay and replay.playing:
		replay.skip()
	else:
		_t = 99.0
