class_name Fighter
extends Node3D
## A realistic fighter (Quaternius Universal Base Characters + outfits, CC0)
## playing the Universal Animation Library moves, with IK-built kicks and
## guard. Fights on the x axis facing the opponent. The game feeds it inputs
## (`hold_*`, `press()`) and resolves hits through `strike_check()`.

signal attacked(f: Fighter, move: Dictionary) # active frames reached
signal projectile(f: Fighter)

enum S { IDLE, WALK, CROUCH, JUMP, ATTACK, BLOCK, HIT, DOWN, GETUP, KO, WIN, INTRO }

const ROSTER := {
	"ryo": {"name": "Ryo", "style": "Karate", "special": "Spirit Blast", "color": Color("e8343a"), "power": 1.0, "speed": 1.0},
	"darius": {"name": "Darius", "style": "Boxing", "special": "Haymaker", "color": Color("ffb020"), "power": 1.15, "speed": 0.92},
	"mei": {"name": "Mei", "style": "Kung Fu", "special": "Whirlwind Kick", "color": Color("4cc76a"), "power": 0.92, "speed": 1.12},
	"nia": {"name": "Nia", "style": "Capoeira", "special": "Sliding Sweep", "color": Color("31b8e8"), "power": 0.98, "speed": 1.06},
}
const ORDER := ["ryo", "darius", "mei", "nia"]

## Moves: anim (library animation or "" for IK-built), timing (s), damage,
## reach (m from the body), height ("high" / "mid" / "low" / "over"), kind.
const MOVES := {
	"jab": {"anim": "Punch_Jab", "speed": 1.5, "start": 0.09, "active": 0.09, "total": 0.34, "dmg": 5, "reach": 0.88, "height": "high", "stun": 0.3, "push": 0.25},
	"cross": {"anim": "Punch_Cross", "speed": 1.35, "start": 0.13, "active": 0.1, "total": 0.44, "dmg": 8, "reach": 0.95, "height": "high", "stun": 0.36, "push": 0.35},
	"hook": {"anim": "Melee_Hook", "speed": 1.6, "start": 0.2, "active": 0.12, "total": 0.62, "dmg": 12, "reach": 0.8, "height": "high", "stun": 0.5, "push": 0.9, "heavy": true},
	"kick": {"anim": "", "ik": "front", "start": 0.15, "active": 0.12, "total": 0.5, "dmg": 9, "reach": 1.02, "height": "mid", "stun": 0.38, "push": 0.5},
	"round": {"anim": "", "ik": "round", "start": 0.2, "active": 0.14, "total": 0.62, "dmg": 13, "reach": 1.0, "height": "high", "stun": 0.5, "push": 1.0, "heavy": true},
	"low_punch": {"anim": "Punch_Jab", "speed": 1.5, "start": 0.1, "active": 0.09, "total": 0.36, "dmg": 4, "reach": 0.85, "height": "low", "stun": 0.28, "push": 0.2, "crouch": true},
	"sweep": {"anim": "", "ik": "sweep", "start": 0.18, "active": 0.14, "total": 0.6, "dmg": 8, "reach": 1.05, "height": "low", "stun": 0.5, "push": 0.4, "crouch": true, "trip": true},
	"air_kick": {"anim": "", "ik": "air", "start": 0.08, "active": 0.3, "total": 0.45, "dmg": 10, "reach": 0.98, "height": "over", "stun": 0.42, "push": 0.6},
	"spirit_blast": {"anim": "Spell_Simple_Shoot", "speed": 1.3, "start": 0.3, "active": 0.05, "total": 0.8, "dmg": 14, "reach": 0.0, "height": "mid", "stun": 0.5, "push": 0.9, "projectile": true, "special": true},
	"haymaker": {"anim": "Melee_Hook", "speed": 1.15, "start": 0.3, "active": 0.14, "total": 0.85, "dmg": 18, "reach": 1.0, "height": "high", "stun": 0.7, "push": 1.6, "dash": 2.0, "special": true, "knock": true},
	"whirlwind": {"anim": "", "ik": "spin", "start": 0.18, "active": 0.42, "total": 0.85, "dmg": 8, "hits": 2, "reach": 0.98, "height": "high", "stun": 0.4, "push": 0.6, "dash": 1.4, "special": true},
	"slide": {"anim": "Slide_Start", "speed": 1.3, "start": 0.16, "active": 0.3, "total": 0.8, "dmg": 12, "reach": 1.05, "height": "low", "stun": 0.6, "push": 0.6, "dash": 2.6, "special": true, "knock": true},
}
const SPECIAL := {"ryo": "spirit_blast", "darius": "haymaker", "mei": "whirlwind", "nia": "slide"}
const MAX_HP := 100.0
## Top of the tatami (3 cm mats): the feet stand on it, not in it.
const MAT_TOP := 0.034
const WALK := 1.7
const GRAVITY := 16.0
const BOUND := 5.6

static var _lib: AnimationLibrary

var id := "ryo"
var data: Dictionary = ROSTER["ryo"]
var facing := 1.0 # +1 faces +x
var opponent: Fighter
var cpu := false

# input (set by the game every frame)
var hold_dir := 0.0 # -1 left .. +1 right (screen)
var hold_down := false
var hold_block := false

var state := S.IDLE
var hp := MAX_HP
var meter := 0.0 # 0..100 (special costs 50)
var move: Dictionary = {}
var move_id := ""
var t := 0.0 # time in the current state / move
var vel := Vector3.ZERO
var stun := 0.0
var combo_from := 0 # hits taken in the current combo
var chain := 0 # position in the punch / kick chain
var _hits_done := 0
var _buffer := "" # buffered button
var _buffer_t := 0.0
var _dash_left := 0.0

var wounds = null # FightGore.Wounds when blood is on
var model: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var _cur_anim := ""


func setup(p_id: String, p_facing: float) -> void:
	id = p_id
	data = ROSTER[p_id]
	facing = p_facing


static func _load_lib() -> void:
	if _lib != null:
		return
	_lib = AnimationLibrary.new()
	for path in ["res://assets/animations/UAL1_Standard.glb", "res://assets/animations/UAL2_Standard.glb"]:
		var src: Node = (load(path) as PackedScene).instantiate()
		var l: AnimationLibrary = (src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).get_animation_library(&"")
		for n in l.get_animation_list():
			if _lib.has_animation(n):
				continue
			var a: Animation = l.get_animation(n).duplicate(true)
			# stay in place: drop the root's motion (the game moves the fighter)
			for ti in range(a.get_track_count() - 1, -1, -1):
				var bone := str(a.track_get_path(ti)).get_slice(":", 1)
				if bone == "root" and a.track_get_type(ti) == Animation.TYPE_POSITION_3D:
					a.remove_track(ti)
			if n in ["Idle", "Sword_Idle", "Walk", "Crouch_Idle", "Jump", "Dance", "Idle_FoldArms", "Idle_Shield", "Slide_Loop"]:
				a.loop_mode = Animation.LOOP_LINEAR
			_lib.add_animation(n, a)
		src.free()


func _ready() -> void:
	_load_lib()
	model = (load("res://assets/fighters/%s.glb" % id) as PackedScene).instantiate()
	add_child(model)
	model.position.y = MAT_TOP
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	anim = AnimationPlayer.new()
	model.add_child(anim)
	anim.add_animation_library(&"", _lib)
	anim.add_animation_library(&"p", FightPoses.library(skel, id, str(model.get_path_to(skel))))
	anim.playback_default_blend_time = 0.12
	_find_face()
	# fighters live on render layer 2: floor blood never projects onto them
	for n in model.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).layers = 2
	_face()
	play("p/f_idle", 0.0)


func _face() -> void:
	rotation.y = PI * 0.5 if facing > 0.0 else -PI * 0.5


func play(n: String, blend := -1.0, speed := 1.0) -> void:
	if n == _cur_anim and anim.is_playing():
		anim.speed_scale = speed
		return
	_cur_anim = n
	anim.play(n, blend)
	anim.speed_scale = speed


## Local (fighter) frame -> world: +z forward towards the opponent, +x to the
## fighter's left, y up.
func local_to_world(p: Vector3) -> Vector3:
	return global_transform * p


# ------------------------------------------------------------------ input

## A button press: "P" punch, "K" kick, "SP" special, "U" jump.
func press(b: String) -> void:
	_buffer = b
	_buffer_t = 0.18


func can_act() -> bool:
	return state in [S.IDLE, S.WALK, S.CROUCH, S.BLOCK]


func _start_move(mid: String) -> void:
	var m: Dictionary = MOVES[mid]
	if m.get("special", false):
		if meter < 50.0:
			return
		meter -= 50.0
	move = m
	move_id = mid
	state = S.ATTACK
	t = 0.0
	_hits_done = 0
	_dash_left = float(m.get("dash", 0.0))
	_cur_anim = ""
	play("p/f_" + mid, 0.05)
	Sfx.play("whoosh", 0.4, randf_range(0.9, 1.15))


func _consume_buffer() -> void:
	if _buffer == "" or not (can_act() or _chain_window()):
		return
	var b := _buffer
	_buffer = ""
	if b == "U" and state != S.JUMP and can_act():
		state = S.JUMP
		t = 0.0
		vel = Vector3(hold_dir * WALK * 1.1 * data.speed, 5.6, 0)
		play("Jump_Start", 0.05)
		return
	var crouching := hold_down and state != S.JUMP
	match b:
		"P":
			if crouching:
				_start_move("low_punch")
			elif state == S.ATTACK and move_id == "jab":
				_start_move("cross")
			elif state == S.ATTACK and move_id == "cross":
				_start_move("hook")
			else:
				_start_move("jab")
		"K":
			if crouching:
				_start_move("sweep")
			elif state == S.ATTACK and move_id in ["kick", "jab", "cross"]:
				_start_move("round")
			else:
				_start_move("kick")
		"SP":
			_start_move(SPECIAL[id])


## Chains: a jab / cross / kick can be cancelled into the next hit once it
## has landed or whiffed its active frames.
func _chain_window() -> bool:
	if state != S.ATTACK:
		return false
	return move_id in ["jab", "cross", "kick"] and t > float(move.start) + float(move.active) * 0.6


# ---------------------------------------------------------------- physics

func tick(dt: float) -> void:
	t += dt
	_buffer_t -= dt
	if _buffer_t <= 0.0:
		_buffer = ""
	match state:
		S.INTRO, S.WIN, S.KO:
			pass
		S.HIT:
			stun -= dt
			position.x += vel.x * dt
			vel.x = move_toward(vel.x, 0.0, 10.0 * dt)
			if stun <= 0.0:
				state = S.IDLE
				combo_from = 0
		S.DOWN:
			position.x += vel.x * dt
			vel.x = move_toward(vel.x, 0.0, 6.0 * dt)
			if t > 1.05 and hp > 0.0:
				state = S.GETUP
				t = 0.0
				play("LayToIdle", 0.2, 1.4)
				_expr_hold = 0.0
		S.GETUP:
			if t > 0.9:
				state = S.IDLE
				combo_from = 0
		S.JUMP:
			vel.y -= GRAVITY * dt
			position += Vector3(vel.x, vel.y, 0) * dt
			if t > 0.15 and _cur_anim == "Jump_Start":
				play("Jump", 0.1)
			if _buffer == "K" or _buffer == "P":
				_buffer = ""
				var keep := vel
				_start_move("air_kick")
				state = S.ATTACK
				vel = keep
			if position.y <= 0.0 and vel.y < 0.0:
				_land()
		S.ATTACK:
			_tick_attack(dt)
		_:
			_tick_ground(dt)
	_consume_buffer()
	position.x = clampf(position.x, -BOUND, BOUND)
	_block_hit_t -= dt
	_update_face(dt)


func _land() -> void:
	position.y = 0.0
	vel = Vector3.ZERO
	state = S.IDLE
	t = 0.0
	play("Jump_Land", 0.05, 1.4)


func _tick_ground(dt: float) -> void:
	# block / crouch / walk / stand
	var fwd := hold_dir * facing # + = towards the opponent
	if hold_block:
		state = S.BLOCK
		if _block_hit_t <= 0.0:
			play("p/f_block_low" if hold_down else "p/f_block", 0.08)
		return
	if hold_down:
		state = S.CROUCH
		play("p/f_crouch", 0.1)
		return
	if absf(fwd) > 0.1:
		state = S.WALK
		var spd := (WALK if fwd > 0.0 else WALK * 0.78) * float(data.speed)
		position.x += signf(hold_dir) * spd * dt
		play("p/f_walk", 0.12, (1.0 if fwd > 0.0 else -0.85) * float(data.speed))
	else:
		state = S.IDLE
		if _cur_anim != "Jump_Land" or not anim.is_playing():
			play("p/f_idle", 0.15)


func _tick_attack(dt: float) -> void:
	var m := move
	var start := float(m.start)
	var active := float(m.active)
	# forward dashes (specials)
	if _dash_left > 0.0 and t > start * 0.5:
		var step := minf(_dash_left, 7.5 * dt)
		position.x += facing * step
		_dash_left -= step
	if m.get("ik", "") == "air" or (position.y > 0.0):
		vel.y -= GRAVITY * dt
		position += Vector3(vel.x, vel.y, 0) * dt
		if position.y <= 0.0 and vel.y < 0.0:
			_land()
			return
	if m.get("ik", "") == "spin":
		model.rotation.y = TAU * 2.0 * clampf((t - start * 0.5) / (start + active), 0.0, 1.0)
	var hits := int(m.get("hits", 1))
	var window := active / hits
	if t >= start and _hits_done < hits and t >= start + window * _hits_done:
		_hits_done += 1
		if m.get("projectile", false):
			projectile.emit(self)
		else:
			attacked.emit(self, m)
	if t >= float(m.total):
		model.rotation.y = 0.0
		state = S.IDLE
		t = 0.0
		move = {}
		move_id = ""
		play("p/f_idle", 0.12)


## Is this fighter in the startup of an attack (for counter hits)?
func in_startup() -> bool:
	return state == S.ATTACK and t < float(move.get("start", 0.0))


func airborne() -> bool:
	return position.y > 0.15


func crouching() -> bool:
	return state == S.CROUCH or (state == S.BLOCK and hold_down) or (state == S.ATTACK and move.get("crouch", false))


## Would this guard stop an attack of this height?
func blocks(height: String) -> bool:
	if state != S.BLOCK:
		return false
	match height:
		"low":
			return hold_down
		"over":
			return not hold_down
	return true


# ------------------------------------------------------------- reactions

func take_hit(m: Dictionary, dmg: float, from_x: float) -> void:
	hp = maxf(0.0, hp - dmg)
	meter = minf(100.0, meter + dmg * 0.6)
	var away := signf(position.x - from_x) if absf(position.x - from_x) > 0.01 else -facing
	model.rotation.y = 0.0
	move = {}
	move_id = ""
	_dash_left = 0.0
	if hp <= 0.0:
		hurt(1.0)
		state = S.KO
		t = 0.0
		vel = Vector3(away * 2.6, 0, 0)
		position.y = 0.0
		play("Death01", 0.05, 1.1)
		return
	if m.get("knock", false) or m.get("trip", false) or (m.get("heavy", false) and combo_from >= 2) or airborne():
		state = S.DOWN
		t = 0.0
		position.y = 0.0
		vel = Vector3(away * float(m.push) * 2.2, 0, 0)
		play("Hit_Knockback", 0.05, 1.25)
		hurt(1.0)
		return
	state = S.HIT
	t = 0.0
	stun = float(m.stun)
	vel = Vector3(away * float(m.push) * 2.4, 0, 0)
	_cur_anim = ""
	var ha := "p/f_hit_head" if m.height in ["high", "over"] else ("p/f_hit_low" if m.height == "low" else "p/f_hit_body")
	play(ha, 0.03, clampf(0.5 / maxf(float(m.stun), 0.2), 0.8, 1.6))
	hurt(0.75 + dmg / 25.0)


func block_hit(m: Dictionary, from_x: float) -> void:
	meter = minf(100.0, meter + 3.0)
	var away := signf(position.x - from_x)
	position.x += away * float(m.push) * 0.35
	_block_hit_t = 0.22
	_cur_anim = ""
	play("p/f_block_hit", 0.02)


func ko_slide(dt: float) -> void:
	position.x += vel.x * dt
	vel.x = move_toward(vel.x, 0.0, 5.0 * dt)
	position.x = clampf(position.x, -BOUND, BOUND)


func win_pose() -> void:
	state = S.WIN
	t = 0.0
	play("Dance" if id in ["mei", "nia"] else "Yes", 0.3)
	_expr_hold = 0.0


func intro_pose() -> void:
	state = S.INTRO
	play("Idle_FoldArms", 0.0)


func reset_round(x: float) -> void:
	hp = MAX_HP
	state = S.IDLE
	t = 0.0
	position = Vector3(x, 0, 0)
	vel = Vector3.ZERO
	move = {}
	move_id = ""
	combo_from = 0
	model.rotation.y = 0.0
	model.rotation.x = 0.0
	_pain = 0.0
	play("p/f_idle", 0.2)


## Keep facing the opponent (only when free to turn).
func face_opponent() -> void:
	if opponent == null or state in [S.ATTACK, S.HIT, S.DOWN, S.GETUP, S.KO, S.JUMP]:
		return
	var f := 1.0 if opponent.position.x > position.x else -1.0
	if f != facing:
		facing = f
		_face()


# ------------------------------------------------------------- faces

var _face_meshes: Array[MeshInstance3D] = []
var _pain := 0.0 # 0..1, fades after a hit
var _blink_t := 2.0
var _blink := 0.0
var _expr := {"Blink": 0.0, "JawOpen": 0.0, "Angry": 0.0, "Pain": 0.0, "Grin": 0.0}
var _expr_hold := 0.0
var _block_hit_t := 0.0


func _find_face() -> void:
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh and mi.mesh.get_blend_shape_count() > 0:
			_face_meshes.append(mi)


## Flinch: pain face for a moment (big hits hold it longer).
func hurt(amount: float) -> void:
	_pain = clampf(maxf(_pain, amount), 0.0, 1.4)


func _update_face(dt: float) -> void:
	if _face_meshes.is_empty():
		return
	_pain = maxf(0.0, _pain - dt * 1.1)
	_blink_t -= dt
	if _blink_t <= 0.0:
		_blink_t = randf_range(1.8, 4.5)
		_blink = 1.0
	_blink = maxf(0.0, _blink - dt * 9.0)
	var want := {"Blink": 0.0, "JawOpen": 0.0, "Angry": 0.0, "Pain": 0.0, "Grin": 0.0}
	match state:
		S.KO:
			want.Blink = 1.0
			want.JawOpen = 0.4
			want.Pain = 0.25
		S.WIN:
			want.Grin = 1.5
			want.JawOpen = 0.25 if fmod(t, 3.0) < 1.2 else 0.05
		S.INTRO:
			want.Angry = 0.6
		S.DOWN, S.GETUP:
			want.Pain = 0.9
			want.JawOpen = 0.3
		S.ATTACK:
			want.Angry = 1.0
			# a sharp exhale / kiai on the strike
			want.JawOpen = 0.35 if t > float(move.get("start", 0.0)) * 0.8 and t < float(move.get("start", 0.0)) + float(move.get("active", 0.0)) + 0.1 else 0.0
		_:
			want.Angry = 0.85 if hp > 30.0 else 0.5
			want.Pain = 0.0 if hp > 30.0 else 0.35 # hurting, late in the round
	var p := minf(_pain, 1.0)
	if p > 0.0:
		want.Pain = maxf(want.Pain, p)
		want.Angry *= 1.0 - p
		want.JawOpen = maxf(want.JawOpen, p * 0.45)
		want.Grin *= 1.0 - p
	want.Blink = maxf(want.Blink, _blink)
	var k := 1.0 - exp(-dt * 22.0)
	for key in _expr:
		_expr[key] = lerpf(_expr[key], want[key], 1.0 if key == "Blink" else k)
	for mi in _face_meshes:
		for key in _expr:
			var bi := mi.find_blend_shape_by_name(key)
			if bi >= 0:
				mi.set_blend_shape_value(bi, _expr[key])


# ------------------------------------------------------------- limbs

const _STRIKE_BONE := {"jab": "hand_l", "hook": "hand_l", "cross": "hand_r", "haymaker": "hand_r", "low_punch": "hand_r",
	"kick": "ball_r", "round": "calf_r", "sweep": "ball_r", "air_kick": "ball_r", "whirlwind": "calf_r", "slide": "ball_l"}


func bone_world(bone: String) -> Vector3:
	var i := skel.find_bone(bone)
	if i < 0:
		return global_position + Vector3(0, 1.2, 0)
	return skel.global_transform * skel.get_bone_global_pose(i).origin


## World position of the striking limb (for sparks and blood).
func strike_point() -> Vector3:
	return bone_world(_STRIKE_BONE.get(move_id, "hand_r"))


## Where a hit of this height lands on this fighter.
func hit_point(height: String) -> Vector3:
	match height:
		"high", "over":
			return bone_world("Head") + Vector3(0, 0.08, 0)
		"low":
			return bone_world("calf_l").lerp(bone_world("calf_r"), 0.5)
	return bone_world("spine_02")
