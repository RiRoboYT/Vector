class_name TennisPlayer
extends Node3D
## One doubles player: a Toon (rigged, animated) with a racket. Moves on its own (Wii-style)
## and plays forehand / backhand / serve swing animations.
## team 0 = near side (z > 0, faces -Z), team 1 = far side (faces +Z).

const RUN_SPEED := 6.0
const ACCEL := 14.0
## Toon size (tennis 1.2; table tennis smaller).
var size := 1.2
var SHOULDER_H: float:
	get: return 0.9 * size
var REACH: float:
	get: return 0.34 * size

var team := 0
var slot := 0
var name_ := ""
var pid := "" # controlling phone ("" = computer)
var character: Toon
var racket: Node3D
## Left-handed: racket in the left hand, forehand on the left side.
var lefty := false
var target := Vector3.ZERO
var vel := Vector3.ZERO

# swing animation
var swing_kind := "" # "fh", "bh", "serve", ""
var swing_t := 0.0 # 0..1 progress
var swing_speed := 2.6 # 1/s
var serve_toss := 0.0 # 0..1 tossing arm pose

var _strings_mat: ShaderMaterial


func setup(p_team: int, p_slot: int, shirt: Color, p_name: String) -> void:
	team = p_team
	slot = p_slot
	name_ = p_name
	character = Toon.new()
	if p_name != "":
		shirt = Toon.shirt_for(Character.seed_for(p_name), shirt) # the colour the player chose
	character.shirt = shirt
	character.shorts = Color(0.97, 0.97, 0.98)
	character.socks = Color(0.98, 0.98, 0.99)
	character.shoes = shirt.darkened(0.35)
	character.look_seed = Character.seed_for(p_name) if p_name != "" else -1
	add_child(character)
	character.scale = Vector3.ONE * size
	racket = _make_racket()
	add_child(racket)
	racket.top_level = true


func facing() -> float:
	return -1.0 if team == 0 else 1.0 # direction of the net along z


## Point on the racket face (world) — where the ball is struck.
func contact_point() -> Vector3:
	return racket.global_transform * Vector3(0, 0, -0.55)


func _make_racket() -> Node3D:
	var r := Node3D.new()
	var grip := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.016
	gm.bottom_radius = 0.018
	gm.height = 0.3
	grip.mesh = gm
	grip.material_override = CricketField._mat(Color("2f3a46"))
	grip.rotation.x = PI * 0.5
	grip.position.z = -0.12
	r.add_child(grip)
	var frame := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.122
	tm.outer_radius = 0.146
	tm.rings = 32
	frame.mesh = tm
	var fm := CricketField._mat(Color("e23d3d") if team == 1 else Color("2a6fd6"), 0.3)
	fm.metallic = 0.3
	frame.material_override = fm
	frame.scale = Vector3(0.82, 1.0, 1.08)
	frame.rotation.z = PI * 0.5
	frame.position.z = -0.55
	r.add_child(frame)
	var strings := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.2, 0.26)
	strings.mesh = qm
	_strings_mat = CricketField._shader_mat("""
shader_type spatial;
render_mode cull_disabled, blend_mix;
void fragment() {
	vec2 g = abs(fract(UV * vec2(14.0, 18.0)) - 0.5);
	float line = 1.0 - smoothstep(0.3, 0.45, min(g.x, g.y));
	vec2 c = (UV - 0.5) * 2.0;
	float inside = 1.0 - smoothstep(0.92, 1.0, length(c));
	ALBEDO = vec3(0.95);
	ALPHA = max(line * 0.95, 0.18) * inside;
}
""")
	strings.material_override = _strings_mat
	strings.rotation = Vector3(0, PI * 0.5, 0)
	strings.position.z = -0.55
	r.add_child(strings)
	return r


func start_swing(kind: String, speed := 2.6) -> void:
	if lefty and (kind == "fh" or kind == "bh"):
		kind = "bh" if kind == "fh" else "fh" # the game picks the side for a right-hander
	swing_kind = kind
	swing_t = 0.0
	swing_speed = speed


func _process(delta: float) -> void:
	# --- movement (auto run to target)
	var to := target - global_position
	to.y = 0
	var d := to.length()
	var want := Vector3.ZERO
	if d > 0.04:
		want = to / d * minf(RUN_SPEED, sqrt(2.0 * ACCEL * d))
	var dv := want - vel
	if dv.length() > ACCEL * delta:
		dv = dv.normalized() * ACCEL * delta
	vel += dv
	global_position += vel * delta
	var sp := vel.length()
	var c := character
	if c.anim == null:
		return
	# face the net; turn a little into the run when moving fast
	var face := 0.0 if team == 0 else PI
	var yaw := face
	if sp > 1.2 and swing_kind == "":
		var run_yaw := atan2(-vel.x, -vel.z)
		yaw = lerp_angle(face, run_yaw, clampf((sp - 1.2) / 3.0, 0.0, 0.75))
	c.rotation.y = lerp_angle(c.rotation.y, yaw, 1.0 - exp(-delta * 10.0))
	c.play("Sprint" if sp > 4.0 else ("Jog_Fwd" if sp > 0.7 else "Idle"))
	if c.anim.current_animation in ["Jog_Fwd", "Sprint"]:
		c.anim.speed_scale = clampf(sp / (4.5 if sp > 4.0 else 2.6), 0.6, 1.5)
	else:
		c.anim.speed_scale = 1.0

	# --- swing animation (arms by IK, racket placed in the hand)
	if swing_kind != "":
		swing_t += delta * swing_speed
		if swing_t >= 1.0:
			swing_kind = ""
			swing_t = 0.0
	var basis := Basis(Vector3.UP, face)
	var hs := -1.0 if lefty else 1.0 # mirror everything for a left-hander
	var sh := global_position + basis * Vector3(0.16 * size * hs, SHOULDER_H, 0)
	var hand_r: Vector3
	var hand_l: Vector3
	var head_dir: Vector3 # direction the racket points from the hand
	match swing_kind:
		"fh", "bh":
			var side := (1.0 if swing_kind == "fh" else -1.0) * hs
			# around the body: back (behind the hitting side) -> across the front
			var e := ease(swing_t, -1.8)
			var ang := lerpf(deg_to_rad(-120.0), deg_to_rad(80.0), e)
			var h := lerpf(-0.12, 0.12, e) # low to high (topspin brush)
			var dir := basis * Vector3(sin(ang) * side, 0, -cos(ang)).normalized()
			var pivot := global_position + basis * Vector3(0.16 * size * side, SHOULDER_H, 0)
			hand_r = pivot + dir * REACH * 0.95 + Vector3(0, h * size, 0)
			head_dir = (dir + Vector3(0, 0.15, 0)).normalized()
			hand_l = hand_r + basis * Vector3(-0.08 * hs, -0.03, 0.05) * size if swing_kind == "bh" else global_position + basis * Vector3(-0.22 * hs, 0.8, -0.2) * size
		"serve":
			var e2 := ease(swing_t, -1.6)
			var a := lerpf(deg_to_rad(-200.0), deg_to_rad(40.0), e2)
			var up := Vector3(0, cos(a), 0) * -1.0
			var fwd := basis * Vector3(0, 0, -1) * sin(a) * -1.0
			hand_r = sh + (up + fwd).normalized() * REACH
			head_dir = (hand_r - sh).normalized()
			hand_l = global_position + basis * Vector3(-0.2 * hs, 0.85, -0.2) * size
		_:
			# ready position, or the toss before a serve
			hand_r = global_position + basis * Vector3(0.24 * hs, 0.66, -0.22) * size
			head_dir = (basis * Vector3(0.45 * hs, 0.8, -0.4)).normalized()
			hand_l = global_position + basis * Vector3(-0.1 * hs, 0.68 + serve_toss * 0.5, -0.24 - serve_toss * 0.05) * size
	# hand_r / hand_l here mean racket hand / free hand
	if c.reaction != "":
		_set_hands(hand_r, hand_l, 0.0)
		hand_r = racket_hand()
		head_dir = Vector3(0, 1, 0)
	else:
		_set_hands(hand_r, hand_l, 1.0)
		hand_r = racket_hand()
	# racket: grip in the hand, head pointing along head_dir (local -Z)
	var z := -head_dir.normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.01:
		x = basis * Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x)
	racket.global_transform = Transform3D(Basis(x, y, z), hand_r)
	if not c.posed.is_connected(_grip):
		c.posed.connect(_grip)



## Snap the racket into the hand once the IK has posed the arm this frame.
func _grip() -> void:
	racket.global_position = racket_hand()


func racket_hand() -> Vector3:
	return character.left_hand() if lefty else character.right_hand()


## The hand that tosses the ball to serve.
func toss_hand() -> Vector3:
	return character.right_hand() if lefty else character.left_hand()


func _set_hands(racket_h: Vector3, free_h: Vector3, w: float) -> void:
	if lefty:
		character.set_hands(free_h, racket_h, w)
	else:
		character.set_hands(racket_h, free_h, w)
