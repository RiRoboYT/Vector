class_name ToonRig
extends Toon
## A Toon driven like the old procedural Character (used by cricket): the
## game sets hand targets, walking amount, crouch, lean and head turn every
## frame, and this picks the matching animation and steers the arms by IK.
## Also adds sport gear: "bat" (helmet + pads + gloves) or "keep" (keeper
## gloves + pads).

const SIZE := 1.25 # matches the old character's height

var pants := Color(0.96, 0.96, 0.96):
	set(v):
		pants = v
		shorts = v
		trousers = v
var outfit := ""
## Base pose when standing (e.g. "Sword_Idle" for fencers).
var stance_anim := ""
var gear := ""
var hand_targets := false
var hand_r_world := Vector3.ZERO
var hand_l_world := Vector3.ZERO
var step_phase := 0.0
var walk_amount := 0.0
var crouch := 0.0
var lean := 0.0
var slide := 0.0
var balance_arm := 0.0
var head_turn := 0.0
var head_tilt := 0.0
## Bowling arm: swing_angle 0 = hanging, + forward, - back (radians).
var bowling := false
var swing_angle := 0.0
var hand_world: Vector3:
	get:
		return right_hand()


func _ready() -> void:
	super()
	scale = Vector3.ONE * SIZE
	if gear != "":
		_add_gear()


func _add_gear() -> void:
	var pad_col := shirt.lerp(Color.WHITE, 0.25) if gear == "bat" else Color(0.96, 0.96, 0.96)
	for s in ["l", "r"]:
		# leg pads on the shins
		var pa := BoneAttachment3D.new()
		pa.bone_name = "calf_" + s
		skeleton.add_child(pa)
		var pad := MeshInstance3D.new()
		var pm := CapsuleMesh.new()
		pm.radius = 0.085
		pm.height = 0.3
		pad.mesh = pm
		pad.material_override = Toon._mat(pad_col, 0.6)
		pad.position = Vector3(0, 0.12, 0.02)
		pa.add_child(pad)
		# gloves
		var ga := BoneAttachment3D.new()
		ga.bone_name = "hand_" + s
		skeleton.add_child(ga)
		var glove := MeshInstance3D.new()
		var gm := SphereMesh.new()
		gm.radius = 0.095 if gear == "bat" else 0.11
		gm.height = gm.radius * 2.0
		glove.mesh = gm
		glove.material_override = Toon._mat(Color(0.97, 0.97, 0.97) if gear == "bat" else Color("f2c14e"), 0.6)
		glove.position = Vector3(0, 0.05, 0)
		ga.add_child(glove)
	if gear == "bat":
		# helmet: team-coloured shell with a peak and a grille
		var ha := BoneAttachment3D.new()
		ha.bone_name = bone_name("Head")
		skeleton.add_child(ha)
		var shell := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.215
		sm.height = 0.3
		sm.is_hemisphere = true
		shell.mesh = sm
		shell.material_override = Toon._mat(shirt.darkened(0.25), 0.35)
		shell.scale = Vector3(0.92, 1.25, 0.98)
		shell.position = Vector3(0, 0.2, 0.0)
		ha.add_child(shell)
		var peak := MeshInstance3D.new()
		var pk := BoxMesh.new()
		pk.size = Vector3(0.3, 0.02, 0.12)
		peak.mesh = pk
		peak.material_override = shell.material_override
		peak.position = Vector3(0, 0.22, 0.21)
		ha.add_child(peak)
		var grille := MeshInstance3D.new()
		var gr := TorusMesh.new()
		gr.inner_radius = 0.17
		gr.outer_radius = 0.185
		grille.mesh = gr
		grille.material_override = Toon._mat(Color(0.75, 0.77, 0.8), 0.3)
		grille.rotation = Vector3(PI * 0.5, 0, 0)
		grille.scale = Vector3(1.0, 1.0, 0.6)
		grille.position = Vector3(0, 0.09, 0.08)
		ha.add_child(grille)


func react(kind: String, seconds := 2.5) -> void:
	if kind == "":
		reaction = ""
		return
	super(kind, seconds)


func _process(delta: float) -> void:
	super(delta)
	if anim == null:
		return
	if reaction == "":
		if crouch > 0.18 and walk_amount < 0.2 and stance_anim == "":
			play("Crouch_Idle")
		elif walk_amount > 0.75:
			play("Sprint")
		elif walk_amount > 0.12:
			play("Jog_Fwd")
		else:
			play(stance_anim if stance_anim != "" else "Idle")
		if anim.current_animation in ["Jog_Fwd", "Sprint"]:
			anim.speed_scale = clampf(walk_amount * 1.4, 0.6, 1.4)
		else:
			anim.speed_scale = 1.0
	# lean the whole body a little (bowling run-up, fielding crouch)
	model.rotation.x = -clampf(lean, -0.3, 0.5) * 0.5
	if bowling and reaction == "":
		var dir := Basis(Vector3.RIGHT, swing_angle - PI * 0.5) * Vector3.FORWARD
		var sh := Vector3(0.17, 0.9, 0.0)
		set_hands(global_transform * (sh + dir * 0.34), global_transform * Vector3(-0.3, 0.8, -0.15), 1.0)
	elif hand_targets and reaction == "":
		set_hands(hand_r_world, hand_l_world, 1.0)
	else:
		set_hands(right_hand(), left_hand(), 0.0)
