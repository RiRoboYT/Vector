class_name Fencer
extends Node3D
## A fencer: a Character in fencing whites with a see-through mesh mask and an
## épée. The blade follows `blade_dir` (in the fencer's frame: x = right,
## y = up, z = forward towards the opponent), so the sword copies the phone.

var side := 0 # 0 = left end (faces +X), 1 = right end (faces -X)
var stripe := Color.WHITE
var name_ := ""
var pid := ""
var character: ToonRig
var sword: Node3D
var blade_dir := Vector3(0.25, 0.25, 1.0).normalized() # local frame
var lunge := 0.0 # 0..1 extension of the lunge
var stun := 0.0
var lefty := false # épée in the left hand
var _tip: MeshInstance3D


func setup(p_side: int, p_stripe: Color, p_name: String, seed := -1) -> void:
	side = p_side
	stripe = Toon.shirt_for(seed, p_stripe) if seed >= 0 else p_stripe # the colour the player chose
	name_ = p_name
	character = ToonRig.new()
	character.shirt = Color(0.97, 0.97, 0.98) # fencing whites
	character.pants = Color(0.97, 0.97, 0.98)
	character.sleeves = Color(0.97, 0.97, 0.98)
	character.socks = Color(0.98, 0.98, 0.99)
	character.shoes = Color(0.9, 0.9, 0.92)
	character.stance_anim = "Sword_Idle"
	character.look_seed = seed
	character.hand_targets = true
	add_child(character)
	sword = _make_sword()
	add_child(sword)
	sword.top_level = true


func _ready() -> void:
	# see-through wire mask with a white bib, team stripe and glove
	var mask := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.21
	sm.height = 0.42
	mask.mesh = sm
	mask.scale = Vector3(0.95, 1.12, 1.02)
	mask.material_override = CricketField._shader_mat("""
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_always;
void fragment() {
	vec2 g = abs(fract(UV * vec2(110.0, 55.0)) - 0.5);
	float wire = 1.0 - smoothstep(0.24, 0.42, min(g.x, g.y));
	ALBEDO = vec3(0.1, 0.11, 0.14);
	METALLIC = 0.6;
	ROUGHNESS = 0.4;
	ALPHA = 0.12 + wire * 0.55;
}
""")
	mask.position = Vector3(0, 0.17, 0.0)
	character.attach("Head", mask)
	var bib := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.16
	bm.bottom_radius = 0.19
	bm.height = 0.1
	bib.mesh = bm
	bib.material_override = Toon._mat(Color(0.98, 0.98, 1.0), 0.7)
	bib.position = Vector3(0, -0.02, 0.0)
	character.attach("Head", bib)
	var band := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.125
	tm.outer_radius = 0.142
	band.mesh = tm
	band.material_override = Toon._mat(stripe, 0.5)
	band.scale = Vector3(1.0, 1.6, 0.85)
	character.attach("spine_02", band)
	var glove := MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.068
	gm.height = 0.136
	glove.mesh = gm
	glove.material_override = Toon._mat(stripe, 0.6)
	glove.position = Vector3(0, 0.03, 0)
	character.attach("hand_l" if lefty else "hand_r", glove)
	rotation.y = -PI * 0.5 if side == 0 else PI * 0.5


func _make_sword() -> Node3D:
	var r := Node3D.new()
	var grip := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.016
	gm.bottom_radius = 0.018
	gm.height = 0.16
	grip.mesh = gm
	grip.material_override = Character.material(Color("2b2f36"))
	grip.rotation.x = PI * 0.5
	grip.position.z = 0.04
	r.add_child(grip)
	var bell := MeshInstance3D.new()
	var bs := SphereMesh.new()
	bs.radius = 0.065
	bs.height = 0.065
	bs.is_hemisphere = true
	bell.mesh = bs
	var bmat := Character.material(Color(0.82, 0.84, 0.88), 0.25)
	bmat.metallic = 0.85
	bell.material_override = bmat
	bell.rotation.x = -PI * 0.5
	bell.position.z = -0.05
	r.add_child(bell)
	var blade := MeshInstance3D.new()
	var bl := CylinderMesh.new()
	bl.top_radius = 0.003
	bl.bottom_radius = 0.008
	bl.height = 0.9
	bl.radial_segments = 6
	blade.mesh = bl
	var steel := Character.material(Color(0.86, 0.88, 0.92), 0.2)
	steel.metallic = 0.9
	blade.material_override = steel
	blade.rotation.x = -PI * 0.5
	blade.position.z = -0.5
	r.add_child(blade)
	_tip = MeshInstance3D.new()
	var tsm := SphereMesh.new()
	tsm.radius = 0.012
	tsm.height = 0.024
	_tip.mesh = tsm
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = stripe
	tmat.emission_enabled = true
	tmat.emission = stripe
	tmat.emission_energy_multiplier = 1.5
	_tip.material_override = tmat
	_tip.position.z = -0.95
	r.add_child(_tip)
	return r


func forward() -> Vector3:
	return Vector3(1, 0, 0) if side == 0 else Vector3(-1, 0, 0)


## The fencer's right-hand side in the world.
func right() -> Vector3:
	return Vector3(0, 0, 1) if side == 0 else Vector3(0, 0, -1)


func to_world(local: Vector3) -> Vector3:
	return right() * local.x + Vector3.UP * local.y + forward() * local.z


func tip_world() -> Vector3:
	return sword.global_transform * Vector3(0, 0, -0.95)


func chest() -> Vector3:
	return global_position + Vector3(0, 1.25, 0)


func _process(delta: float) -> void:
	stun = maxf(0.0, stun - delta)
	var c := character
	c.crouch = lerpf(c.crouch, 0.16 + lunge * 0.12, 1.0 - exp(-delta * 10.0))
	c.lean = lerpf(c.lean, 0.08 + lunge * 0.35, 1.0 - exp(-delta * 10.0))
	c.slide = lunge * 0.7
	# sword hand in front of the chest, pushed out along the blade on a lunge
	var d := blade_dir.normalized()
	var hs := -1.0 if lefty else 1.0
	var hand_local := Vector3(0.2 * hs, 0.9 - c.crouch, 0.3) + Vector3(d.x * 0.12, d.y * 0.18, 0.0) + Vector3(0, 0, 0.32) * lunge
	var hand := global_position + to_world(hand_local)
	# back arm raised behind in the classic guard
	var back := global_position + to_world(Vector3(-0.32 * hs, 1.4 - c.crouch - lunge * 0.3, -0.25 - lunge * 0.25))
	c.hand_r_world = back if lefty else hand
	c.hand_l_world = hand if lefty else back
	var z := -to_world(d)
	var x := Vector3.UP.cross(z)
	if x.length() < 0.01:
		x = right()
	x = x.normalized()
	sword.global_transform = Transform3D(Basis(x, z.cross(x), z), sword_hand() if c.is_inside_tree() else hand)
	if not c.posed.is_connected(_grip):
		c.posed.connect(_grip)
	if stun > 0.0:
		c.head_turn = sin(stun * 20.0) * 0.1


## Snap the épée into the hand once the IK has posed the arm this frame.
func _grip() -> void:
	sword.global_position = sword_hand()


func sword_hand() -> Vector3:
	return character.left_hand() if lefty else character.right_hand()
