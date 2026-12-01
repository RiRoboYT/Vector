class_name FightPoses
## Hand-keyed fight animations, authored as poses and compiled to bone tracks.
##
## A pose is written in the fighter's own space (+Z towards the opponent,
## +X to the fighter's left, Y up, metres / degrees):
##   hip       pelvis offset from its rest position
##   hip_rot   pelvis euler (pitch, yaw, roll)
##   chest     euler spread over the three spine bones
##   head      euler shared by neck and head
##   hand_l/r  wrist target (two-bone IK), elbow_l/r: which way the elbow points
##   fist_l/r  knuckle direction, palm_l/r: which way the palm faces
##   foot_l/r  ankle target, knee_l/r: which way the knee points,
##             toe_l/r: toe direction, sole_l/r: foot-top normal
##   curl      finger curl (1 = tight fist, 0 = open hand)
## The left foot leads (orthodox stance). A fighter on the right of the screen
## is the same fighter turned around, so the lead side always faces the foe.

## The fighting stance every pose starts from.
const STANCE := {
	"hip": Vector3(0.0, -0.085, 0.0), "hip_rot": Vector3(4, -28, 0),
	"chest": Vector3(9, -8, 0), "head": Vector3(4, 34, 0),
	"hand_l": Vector3(0.07, 1.36, 0.27), "elbow_l": Vector3(0.5, -1, -0.2), "fist_l": Vector3(0.1, 0.75, 0.6), "palm_l": Vector3(-1, 0, 0.1),
	"hand_r": Vector3(-0.12, 1.31, 0.13), "elbow_r": Vector3(-0.4, -1, -0.2), "fist_r": Vector3(0.15, 0.8, 0.55), "palm_r": Vector3(1, 0, 0.3),
	"foot_l": Vector3(0.13, 0.086, 0.21), "knee_l": Vector3(0.3, 0, 1), "toe_l": Vector3(0.35, 0, 1), "sole_l": Vector3(0, 1, 0),
	"foot_r": Vector3(-0.15, 0.086, -0.25), "knee_r": Vector3(-0.2, 0, 1), "toe_r": Vector3(-0.75, 0, 0.66), "sole_r": Vector3(0, 1, 0),
	"curl": 1.0,
}

static var _cache := {}


static func P(over := {}) -> Dictionary:
	var d := STANCE.duplicate()
	d.merge(over, true)
	return d


## [time, pose] keys for every animation. Strike timings match Fighter.MOVES.
static func anims() -> Dictionary:
	var A := {}
	# ---------------------------------------------------------- stance loops
	A["f_idle"] = {"loop": true, "keys": [
		[0.0, P()],
		[0.42, P({"hip": Vector3(0.01, -0.105, 0.01), "chest": Vector3(11, -6, 0), "hand_l": Vector3(0.07, 1.34, 0.28), "hand_r": Vector3(-0.12, 1.29, 0.14)})],
		[0.85, P()]]}
	var stride := 0.17
	A["f_walk"] = {"loop": true, "keys": [
		[0.0, P()],
		[0.14, P({"foot_l": Vector3(0.13, 0.15, 0.21 + stride * 0.6), "hip": Vector3(0, -0.075, 0.03)})],
		[0.26, P({"foot_l": Vector3(0.13, 0.086, 0.21 + stride), "foot_r": Vector3(-0.15, 0.086, -0.25 - stride * 0.3), "hip": Vector3(0, -0.095, 0.05)})],
		[0.4, P({"foot_l": Vector3(0.13, 0.086, 0.21 + stride * 0.3), "foot_r": Vector3(-0.15, 0.14, -0.25 + stride * 0.2), "hip": Vector3(0, -0.08, 0.02)})],
		[0.52, P()]]}
	var crouch := {"hip": Vector3(0.0, -0.36, -0.05), "hip_rot": Vector3(14, -28, 0), "chest": Vector3(16, -6, 0), "head": Vector3(-14, 34, 0),
		"foot_l": Vector3(0.2, 0.086, 0.24), "foot_r": Vector3(-0.2, 0.086, -0.27), "knee_l": Vector3(0.6, 0, 1), "knee_r": Vector3(-0.6, 0, 1),
		"hand_l": Vector3(0.08, 1.05, 0.32), "hand_r": Vector3(-0.1, 1.0, 0.2)}
	A["f_crouch"] = {"loop": true, "keys": [[0.0, P(crouch)], [0.5, P(crouch.merged({"hip": Vector3(0, -0.375, -0.05)}, true))], [1.0, P(crouch)]]}
	var block := {"hip": Vector3(0, -0.11, -0.04), "chest": Vector3(14, -2, 0), "head": Vector3(14, 26, 0),
		"hand_l": Vector3(0.06, 1.47, 0.24), "elbow_l": Vector3(0.3, -1, 0.2), "fist_l": Vector3(0, 1, 0.15), "palm_l": Vector3(-1, 0, 0),
		"hand_r": Vector3(-0.07, 1.45, 0.2), "elbow_r": Vector3(-0.3, -1, 0.2), "fist_r": Vector3(0, 1, 0.15), "palm_r": Vector3(1, 0, 0)}
	A["f_block"] = {"loop": true, "keys": [[0.0, P(block)], [0.6, P(block.merged({"hip": Vector3(0, -0.12, -0.05)}, true))], [1.2, P(block)]]}
	var block_low := crouch.merged({"hand_l": Vector3(0.05, 1.12, 0.27), "hand_r": Vector3(-0.06, 1.1, 0.23), "fist_l": Vector3(0, 1, 0.2), "fist_r": Vector3(0, 1, 0.2),
		"elbow_l": Vector3(0.3, -1, 0.3), "elbow_r": Vector3(-0.3, -1, 0.3), "palm_l": Vector3(-1, 0, 0), "palm_r": Vector3(1, 0, 0), "head": Vector3(10, 30, 0)}, true)
	A["f_block_low"] = {"loop": true, "keys": [[0.0, P(block_low)], [1.0, P(block_low)]]}

	# ------------------------------------------------------------- punches
	var M: Dictionary = Fighter.MOVES
	# jab: lead hand snaps straight out, shoulder rolls up to cover the chin
	var jab_out := {"hip": Vector3(0, -0.1, 0.06), "hip_rot": Vector3(6, -36, 0), "chest": Vector3(12, -22, 0), "head": Vector3(8, 50, 0),
		"hand_l": Vector3(0.02, 1.4, 0.72), "elbow_l": Vector3(1, -0.4, 0), "fist_l": Vector3(0, 0, 1), "palm_l": Vector3(0, -1, 0),
		"foot_l": Vector3(0.13, 0.086, 0.27)}
	A["f_jab"] = _strike(M.jab, P(), P(jab_out.merged({"hand_l": Vector3(0.05, 1.38, 0.5)}, true)), P(jab_out))
	A["f_low_punch"] = _strike(M.low_punch, P(crouch), P(crouch.merged({"hand_r": Vector3(-0.18, 0.95, 0.05)}, true)),
		P(crouch.merged({"hip": Vector3(0, -0.38, 0.06), "hip_rot": Vector3(18, 10, 0), "chest": Vector3(20, 22, 0), "head": Vector3(-10, 0, 0),
			"hand_r": Vector3(-0.03, 0.82, 0.68), "elbow_r": Vector3(-1, -0.3, 0), "fist_r": Vector3(0, -0.1, 1), "palm_r": Vector3(0, -1, 0)}, true)))
	# cross: rear hand drives through, hips and rear heel turn over
	var cross_out := {"hip": Vector3(0.02, -0.11, 0.1), "hip_rot": Vector3(8, 18, 0), "chest": Vector3(12, 26, 0), "head": Vector3(6, -14, 0),
		"hand_r": Vector3(-0.02, 1.39, 0.8), "elbow_r": Vector3(-1, -0.3, 0), "fist_r": Vector3(0, 0, 1), "palm_r": Vector3(0, -1, 0),
		"hand_l": Vector3(0.1, 1.42, 0.2), "fist_l": Vector3(0, 1, 0.2),
		"toe_r": Vector3(0.2, 0, 1), "sole_r": Vector3(0, 0.8, 0.6), "foot_r": Vector3(-0.13, 0.11, -0.23), "foot_l": Vector3(0.13, 0.086, 0.26)}
	A["f_cross"] = _strike(M.cross, P(), P({"hip_rot": Vector3(4, -34, 0), "chest": Vector3(8, -16, 0), "hand_r": Vector3(-0.15, 1.32, 0.08)}), P(cross_out))
	# hook: lead elbow comes up level, body whips across
	var hook_out := {"hip": Vector3(0.0, -0.13, 0.05), "hip_rot": Vector3(6, 22, 0), "chest": Vector3(10, 34, 0), "head": Vector3(6, -6, 0),
		"hand_l": Vector3(-0.12, 1.42, 0.5), "elbow_l": Vector3(0.4, 0.15, 1), "fist_l": Vector3(-1, 0, 0.25), "palm_l": Vector3(0, -1, 0),
		"hand_r": Vector3(-0.12, 1.43, 0.18), "fist_r": Vector3(0, 1, 0.2)}
	A["f_hook"] = _strike(M.hook, P(),
		P({"hip_rot": Vector3(6, -50, 0), "chest": Vector3(10, -26, 0), "hand_l": Vector3(0.32, 1.38, 0.28), "elbow_l": Vector3(1, 0.1, 0), "fist_l": Vector3(0, 0.4, 1), "palm_l": Vector3(-0.3, -1, 0)}),
		P(hook_out))
	# haymaker: huge wind-up then an overhand that drags the body through
	A["f_haymaker"] = _strike(M.haymaker, P(),
		P({"hip": Vector3(0, -0.14, -0.08), "hip_rot": Vector3(-4, -55, 0), "chest": Vector3(-6, -38, 0), "head": Vector3(0, 60, 0),
			"hand_r": Vector3(-0.38, 1.5, -0.28), "elbow_r": Vector3(-1, 0.4, -0.3), "fist_r": Vector3(-0.3, 1, -0.3), "palm_r": Vector3(0.6, 0, -0.6)}),
		P({"hip": Vector3(0.02, -0.17, 0.16), "hip_rot": Vector3(14, 26, 0), "chest": Vector3(24, 34, 0), "head": Vector3(-6, -16, 0),
			"hand_r": Vector3(0.0, 1.33, 0.86), "elbow_r": Vector3(-1, 0.6, 0), "fist_r": Vector3(0, -0.3, 1), "palm_r": Vector3(0.3, -1, 0),
			"hand_l": Vector3(0.2, 1.25, 0.05), "toe_r": Vector3(0.3, 0, 1), "sole_r": Vector3(0, 0.75, 0.66), "foot_r": Vector3(-0.12, 0.12, -0.2),
			"foot_l": Vector3(0.13, 0.086, 0.32)}))
	# spirit blast: both palms chamber at the hip and thrust out
	var open := {"curl": 0.15}
	A["f_spirit_blast"] = _strike(M.spirit_blast, P(),
		P(open.merged({"hip": Vector3(0, -0.15, -0.06), "hip_rot": Vector3(4, -48, 0), "chest": Vector3(6, -30, 0), "head": Vector3(0, 64, 0),
			"hand_r": Vector3(-0.24, 1.08, -0.02), "hand_l": Vector3(-0.18, 1.2, 0.02), "fist_l": Vector3(0, 1, 0), "fist_r": Vector3(0, 1, 0),
			"palm_l": Vector3(-1, 0, 0), "palm_r": Vector3(1, 0, 0), "elbow_l": Vector3(0.3, -1, 0), "elbow_r": Vector3(-0.5, -1, -0.3)}, true)),
		P(open.merged({"hip": Vector3(0, -0.15, 0.08), "hip_rot": Vector3(8, 6, 0), "chest": Vector3(14, 8, 0), "head": Vector3(4, 20, 0),
			"hand_r": Vector3(-0.07, 1.25, 0.74), "hand_l": Vector3(0.07, 1.36, 0.74), "fist_l": Vector3(0, 1, 0.2), "fist_r": Vector3(0, -1, 0.2),
			"palm_l": Vector3(0, 0, 1), "palm_r": Vector3(0, 0, 1), "elbow_l": Vector3(1, -1, 0), "elbow_r": Vector3(-1, -1, 0)}, true)))

	# ---------------------------------------------------------------- kicks
	# front kick (teep): rear knee chambers high, hips push through
	var kick_out := {"hip": Vector3(0, -0.06, 0.08), "hip_rot": Vector3(-14, -6, 0), "chest": Vector3(-6, -4, 0), "head": Vector3(14, 10, 0),
		"foot_r": Vector3(-0.08, 0.98, 0.86), "knee_r": Vector3(0, 1, 0.3), "toe_r": Vector3(0, 0.6, 1), "sole_r": Vector3(0, 0.3, -1),
		"foot_l": Vector3(0.12, 0.086, 0.18), "toe_l": Vector3(0.6, 0, 0.8), "hand_l": Vector3(0.12, 1.32, 0.25), "hand_r": Vector3(-0.22, 1.15, 0.0)}
	A["f_kick"] = _strike(M.kick, P(),
		P(kick_out.merged({"foot_r": Vector3(-0.1, 0.75, 0.32), "knee_r": Vector3(0, 0.5, 1), "toe_r": Vector3(0, -0.4, 1), "sole_r": Vector3(0, 1, 0.3),
			"hip": Vector3(0, -0.07, 0.0), "hip_rot": Vector3(-4, -12, 0)}, true)),
		P(kick_out))
	# roundhouse: pivot on the lead foot, hip turns over, shin whips at head height
	var round_out := {"hip": Vector3(0.02, -0.03, 0.05), "hip_rot": Vector3(-6, 78, -28), "chest": Vector3(-10, -40, 22), "head": Vector3(4, -36, -20),
		"foot_r": Vector3(0.08, 1.38, 0.82), "knee_r": Vector3(-0.2, 0.3, 1), "toe_r": Vector3(1, 0.2, 0.2), "sole_r": Vector3(0, 0.2, -1),
		"foot_l": Vector3(0.12, 0.086, 0.16), "toe_l": Vector3(1, 0, -0.2), "knee_l": Vector3(1, 0, 0.3),
		"hand_l": Vector3(0.18, 1.32, 0.18), "hand_r": Vector3(-0.3, 1.05, -0.2), "elbow_r": Vector3(-1, -0.3, 0)}
	A["f_round"] = _strike(M.round, P(),
		P(round_out.merged({"foot_r": Vector3(-0.24, 0.85, 0.2), "knee_r": Vector3(-0.5, 0.4, 1), "toe_r": Vector3(0.2, -0.6, 0.5), "sole_r": Vector3(0, 0.4, -1),
			"hip_rot": Vector3(-4, 40, -12), "chest": Vector3(-4, -20, 10), "head": Vector3(4, 0, -8)}, true)),
		P(round_out))
	# sweep: drop low, rear leg scythes around along the mat
	var sweep_low := {"hip": Vector3(0.0, -0.5, 0.0), "hip_rot": Vector3(30, 30, 0), "chest": Vector3(22, 20, 0), "head": Vector3(-24, -10, 0),
		"foot_l": Vector3(0.22, 0.086, 0.12), "knee_l": Vector3(0.8, 0.2, 1), "toe_l": Vector3(0.8, 0, 0.6),
		"hand_l": Vector3(0.32, 0.18, 0.28), "elbow_l": Vector3(1, 0, 0), "fist_l": Vector3(0, -1, 0.3), "palm_l": Vector3(0, -1, 0),
		"hand_r": Vector3(-0.1, 0.95, 0.3)}
	A["f_sweep"] = _strike(M.sweep, P(),
		P(sweep_low.merged({"foot_r": Vector3(-0.75, 0.12, -0.3), "knee_r": Vector3(-0.5, 0.5, 0.2), "toe_r": Vector3(0, 0, 1), "sole_r": Vector3(-0.3, 1, 0)}, true)),
		P(sweep_low.merged({"foot_r": Vector3(-0.05, 0.11, 0.98), "knee_r": Vector3(-1, 0.6, 0), "toe_r": Vector3(1, 0.3, 0), "sole_r": Vector3(0, 0.4, -1), "hip_rot": Vector3(30, 65, 0)}, true)))
	# flying kick: lead knee tucked, rear leg spears out
	var air := {"hip": Vector3(0, 0.0, 0.0), "hip_rot": Vector3(-12, -20, 0), "chest": Vector3(-4, -12, 0), "head": Vector3(14, 24, 0),
		"foot_l": Vector3(0.12, 0.52, 0.14), "knee_l": Vector3(0, 0.4, 1), "toe_l": Vector3(0, -0.8, 0.6), "sole_l": Vector3(0, 0.6, 0.8),
		"foot_r": Vector3(-0.05, 0.72, 0.9), "knee_r": Vector3(0, 1, 0.2), "toe_r": Vector3(0, 0.5, 1), "sole_r": Vector3(0, 0.2, -1),
		"hand_l": Vector3(0.2, 1.4, 0.2), "hand_r": Vector3(-0.3, 1.25, -0.15)}
	A["f_air_kick"] = _strike(M.air_kick, P(air.merged({"foot_r": Vector3(-0.12, 0.5, 0.1), "toe_r": Vector3(0, -0.8, 0.6), "sole_r": Vector3(0, 0.6, 0.8)}, true)),
		P(air.merged({"foot_r": Vector3(-0.12, 0.62, 0.35), "knee_r": Vector3(0, 1, 1)}, true)), P(air))
	# whirlwind: the game spins the body; the kick is held out like a blade
	A["f_whirlwind"] = _strike(M.whirlwind, P(), P(round_out.merged({"foot_r": Vector3(-0.2, 0.9, 0.3)}, true)), P(round_out))
	# sliding sweep: drop to the hip, lead leg out along the floor
	var slide := {"hip": Vector3(0, -0.72, -0.1), "hip_rot": Vector3(-34, -10, 0), "chest": Vector3(10, -10, 0), "head": Vector3(30, 20, 0),
		"foot_l": Vector3(0.12, 0.12, 0.85), "knee_l": Vector3(0, 1, 0.2), "toe_l": Vector3(0, 0.8, 0.5), "sole_l": Vector3(0, 0.4, -1),
		"foot_r": Vector3(-0.18, 0.09, 0.1), "knee_r": Vector3(-0.3, 1, 0.6), "toe_r": Vector3(-0.3, 0, 1),
		"hand_r": Vector3(-0.3, 0.2, -0.4), "elbow_r": Vector3(-1, 0.2, 0), "fist_r": Vector3(0, -1, 0), "palm_r": Vector3(0, -1, 0), "curl": 0.3,
		"hand_l": Vector3(0.2, 0.75, 0.2)}
	A["f_slide"] = _strike(M.slide, P(), P(slide.merged({"hip": Vector3(0, -0.5, -0.05), "foot_l": Vector3(0.12, 0.25, 0.55)}, true)), P(slide))

	# ------------------------------------------------------------ reactions
	var hurt := {"curl": 0.55}
	var head_hit := hurt.merged({"hip": Vector3(0, -0.09, -0.08), "hip_rot": Vector3(-8, -34, 0), "chest": Vector3(-16, -14, 6), "head": Vector3(-34, 48, 12),
		"hand_l": Vector3(0.24, 1.2, 0.22), "hand_r": Vector3(-0.26, 1.15, 0.05), "fist_l": Vector3(0, 0.4, 1), "fist_r": Vector3(0, 0.4, 1),
		"elbow_l": Vector3(1, -1, 0), "elbow_r": Vector3(-1, -1, 0), "foot_l": Vector3(0.13, 0.086, 0.18)}, true)
	A["f_hit_head"] = {"keys": [[0.0, P()], [0.07, P(head_hit)], [0.2, P(head_hit.merged({"head": Vector3(-22, 44, 8)}, true))], [0.45, P()]]}
	var body_hit := hurt.merged({"hip": Vector3(0, -0.17, -0.1), "hip_rot": Vector3(16, -30, 0), "chest": Vector3(34, -8, 0), "head": Vector3(18, 34, 0),
		"hand_l": Vector3(0.08, 1.05, 0.24), "hand_r": Vector3(-0.08, 1.0, 0.2), "fist_l": Vector3(-0.4, -0.3, 1), "fist_r": Vector3(0.4, -0.3, 1),
		"elbow_l": Vector3(1, -1, 0), "elbow_r": Vector3(-1, -1, 0), "foot_l": Vector3(0.14, 0.086, 0.17)}, true)
	A["f_hit_body"] = {"keys": [[0.0, P()], [0.08, P(body_hit)], [0.24, P(body_hit.merged({"chest": Vector3(26, -8, 0)}, true))], [0.5, P()]]}
	var low_hit := hurt.merged({"hip": Vector3(0.02, -0.12, -0.05), "hip_rot": Vector3(4, -40, 10), "chest": Vector3(6, -2, -10), "head": Vector3(10, 40, -8),
		"foot_l": Vector3(0.16, 0.2, 0.12), "knee_l": Vector3(0.6, 0.2, 1), "hand_l": Vector3(0.28, 1.2, 0.2), "hand_r": Vector3(-0.3, 1.2, 0.0)}, true)
	A["f_hit_low"] = {"keys": [[0.0, P()], [0.08, P(low_hit)], [0.3, P(low_hit)], [0.5, P()]]}
	# taking a hit in the guard: forearms shudder, slide back a touch
	A["f_block_hit"] = {"keys": [[0.0, P(block)], [0.05, P(block.merged({"hip": Vector3(0, -0.13, -0.09), "chest": Vector3(8, -2, 0), "head": Vector3(6, 26, 0),
		"hand_l": Vector3(0.06, 1.48, 0.17), "hand_r": Vector3(-0.07, 1.46, 0.13)}, true))], [0.25, P(block)]]}
	# fight-ready bounce for the intro
	A["f_taunt"] = {"keys": [[0.0, P()], [0.3, P({"hand_l": Vector3(0.1, 1.45, 0.32), "hand_r": Vector3(-0.08, 1.42, 0.2), "chest": Vector3(4, -12, 0), "head": Vector3(-4, 34, 0)})],
		[0.6, P({"curl": 0.2, "hand_l": Vector3(0.14, 1.4, 0.36), "fist_l": Vector3(0, 1, 0.3), "palm_l": Vector3(0, 0, -1)})], [1.0, P()]]}
	return A


## Wind-up -> impact -> recovery, keyed to a move's startup / active / total.
static func _strike(m: Dictionary, from: Dictionary, wind: Dictionary, hit: Dictionary) -> Dictionary:
	var s := float(m.start)
	var a := float(m.active)
	var tot := float(m.total)
	return {"keys": [
		[0.0, from],
		[s * 0.55, wind],
		[s, hit],
		[s + a, hit],
		[s + a + (tot - s - a) * 0.45, _mix(hit, from, 0.6)],
		[tot, from]]}


static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var d := {}
	for key in a:
		var va = a[key]
		var vb = b.get(key, va)
		if va is Vector3:
			d[key] = (va as Vector3).lerp(vb, k)
		elif va is float:
			d[key] = lerpf(va, vb, k)
		else:
			d[key] = va
	return d


# ================================================================ solver

class Rig:
	var sk: Skeleton3D
	var n := 0
	var parent: PackedInt32Array
	var names: PackedStringArray
	var rest_local: Array[Transform3D] = []
	var rest_global: Array[Transform3D] = []
	var idx := {}

	func _init(s: Skeleton3D) -> void:
		sk = s
		n = s.get_bone_count()
		for i in n:
			parent.append(s.get_bone_parent(i))
			names.append(s.get_bone_name(i))
			rest_local.append(s.get_bone_rest(i))
			rest_global.append(s.get_bone_global_rest(i))
			idx[s.get_bone_name(i)] = i

	func len_to(child: String) -> float:
		return rest_local[idx[child]].origin.length()


## Basis that maps the local vectors (la, lb) onto the target directions (ta, tb).
static func _look(la: Vector3, lb: Vector3, ta: Vector3, tb: Vector3) -> Basis:
	var l1 := la.normalized()
	var l2 := (lb - l1 * lb.dot(l1)).normalized()
	var t1 := ta.normalized()
	var t2 := (tb - t1 * tb.dot(t1))
	if t2.length() < 1e-4:
		t2 = t1.cross(Vector3.RIGHT if absf(t1.x) < 0.9 else Vector3.UP)
	t2 = t2.normalized()
	var L := Basis(l1, l2, l1.cross(l2))
	var T := Basis(t1, t2, t1.cross(t2))
	return T * L.inverse()


static func _eul(v: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z)))


## Pose -> {bone index: local rotation} plus the pelvis position.
static func solve(rig: Rig, pose: Dictionary) -> Dictionary:
	var T: Array[Transform3D] = []
	T.resize(rig.n)
	var rot := {}
	var limb := {} # bone name -> target direction / hinge
	var pelvis_pos := Vector3.ZERO
	for i in rig.n:
		var p := rig.parent[i]
		var pt := T[p] if p >= 0 else Transform3D()
		var t0 := pt * rig.rest_local[i]
		var g := t0.basis.orthonormalized()
		var o := t0.origin
		var nm := rig.names[i]
		match nm:
			"pelvis":
				o = rig.rest_global[i].origin + (pose.hip as Vector3)
				g = _eul(pose.hip_rot) * rig.rest_global[i].basis.orthonormalized()
				pelvis_pos = o
			"spine_01", "spine_02", "spine_03":
				g = _eul((pose.chest as Vector3) / 3.0) * g
			"neck_01":
				g = _eul((pose.head as Vector3) * 0.4) * g
			"Head":
				g = _eul((pose.head as Vector3) * 0.6) * g
			"upperarm_l", "upperarm_r", "thigh_l", "thigh_r":
				var arm := nm.begins_with("upper")
				var s := nm.right(1)
				var mid := ("lowerarm_" if arm else "calf_") + s
				var end := ("hand_" if arm else "foot_") + s
				var l1 := rig.len_to(mid)
				var l2 := rig.len_to(end)
				var target: Vector3 = pose[("hand_" if arm else "foot_") + s]
				var pole: Vector3 = (pose[("elbow_" if arm else "knee_") + s] as Vector3).normalized()
				var to := target - o
				var d := clampf(to.length(), 0.05, (l1 + l2) * 0.999)
				var nd := to.normalized()
				var b := (pole - nd * pole.dot(nd))
				if b.length() < 1e-3:
					b = Vector3.FORWARD
				b = b.normalized()
				var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
				var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
				var e := o + nd * a + b * h
				var w := o + nd * d
				var hinge := b.cross(nd).normalized()
				# rest: bone Y along the bone, X is the hinge axis
				g = _look(Vector3.UP, Vector3.RIGHT, e - o, hinge)
				limb[mid] = [w - e, hinge]
			"lowerarm_l", "lowerarm_r", "calf_l", "calf_r":
				if limb.has(nm):
					g = _look(Vector3.UP, Vector3.RIGHT, limb[nm][0], limb[nm][1])
			"hand_l", "hand_r":
				var s := nm.right(1)
				var rg := rig.rest_global[i].basis.orthonormalized()
				var fin := rg.inverse() * (Vector3.LEFT if s == "l" else Vector3.RIGHT) # fingers point outwards in the T-pose
				fin = rg.inverse() * Vector3(1 if s == "l" else -1, 0, 0)
				var palm := rg.inverse() * Vector3.DOWN
				g = _look(fin, palm, pose["fist_" + s], pose["palm_" + s])
			"foot_l", "foot_r":
				var s := nm.right(1)
				var rg := rig.rest_global[i].basis.orthonormalized()
				g = _look(rg.inverse() * Vector3.BACK, rg.inverse() * Vector3.UP, pose["toe_" + s], pose["sole_" + s])
			_:
				var c := float(pose.get("curl", 0.0))
				if c > 0.0 and _is_finger(nm):
					var ang := deg_to_rad(80.0) * c
					if nm.begins_with("thumb"):
						ang = deg_to_rad(35.0 if nm.begins_with("thumb_01") else 30.0) * c
					elif nm.contains("_01_"):
						ang = deg_to_rad(75.0) * c
					g = g * Basis(Vector3.RIGHT, ang)
		T[i] = Transform3D(g, o)
		var pb := pt.basis.orthonormalized() if p >= 0 else Basis()
		rot[i] = (pb.inverse() * g).get_rotation_quaternion()
	var root_t := T[rig.parent[rig.idx["pelvis"]]] if rig.parent[rig.idx["pelvis"]] >= 0 else Transform3D()
	return {"rot": rot, "pelvis": root_t.affine_inverse() * pelvis_pos}


static func _is_finger(nm: String) -> bool:
	for f in ["thumb_", "index_", "middle_", "ring_", "pinky_"]:
		if nm.begins_with(f) and not nm.contains("leaf"):
			return true
	return false


## Compile every pose animation for this skeleton (cached per body shape).
static func library(sk: Skeleton3D, key: String, skel_path: String) -> AnimationLibrary:
	if _cache.has(key):
		return _cache[key]
	var rig := Rig.new(sk)
	var lib := AnimationLibrary.new()
	var A := anims()
	for an in A:
		var spec: Dictionary = A[an]
		var keys: Array = spec.keys
		var anim := Animation.new()
		anim.length = float(keys[-1][0])
		anim.loop_mode = Animation.LOOP_LINEAR if spec.get("loop", false) else Animation.LOOP_NONE
		var solved: Array = []
		for k in keys:
			solved.append([float(k[0]), solve(rig, k[1])])
		var pt := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(pt, NodePath("%s:pelvis" % skel_path))
		anim.track_set_interpolation_type(pt, Animation.INTERPOLATION_CUBIC)
		for s in solved:
			anim.position_track_insert_key(pt, s[0], s[1].pelvis)
		for i in rig.n:
			if rig.names[i] == "root" or rig.names[i].contains("leaf"):
				continue
			var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(tr, NodePath("%s:%s" % [skel_path, rig.names[i]]))
			anim.track_set_interpolation_type(tr, Animation.INTERPOLATION_CUBIC)
			for s in solved:
				anim.rotation_track_insert_key(tr, s[0], s[1].rot[i])
		lib.add_animation(an, anim)
	_cache[key] = lib
	return lib
