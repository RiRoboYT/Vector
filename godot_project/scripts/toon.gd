class_name Toon
extends Node3D
## VectorSports player (v2): an original big-head stylised character
## (assets/toon/toon.glb, built by tools/blender/build_toon.py) on the
## Universal Animation Library skeleton (CC0, Quaternius), so it plays real
## animations (idle, jog, sprint, jump, dance...). Arms can be steered by IK
## to hold rackets / bats, the face is painted by a shader (blinks, moods),
## and the kit, skin and hair are recoloured per player.

const SKINS := [Color(1.0, 0.85, 0.72), Color(0.97, 0.78, 0.62), Color(0.86, 0.64, 0.47), Color(0.7, 0.5, 0.35), Color(0.52, 0.36, 0.25), Color(0.4, 0.27, 0.19)]
const HAIRS := [Color(0.12, 0.09, 0.08), Color(0.25, 0.15, 0.09), Color(0.42, 0.25, 0.13), Color(0.66, 0.36, 0.17), Color(0.88, 0.7, 0.4), Color(0.6, 0.58, 0.56)]
const STYLES := ["short", "spiky", "ponytail", "bob", "buns", "curly"]
const PELVIS_SCALE := 0.5 # pelvis height vs the animation skeleton
const FACE_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform vec3 skin : source_color = vec3(0.95, 0.75, 0.6);
uniform vec3 brow : source_color = vec3(0.2, 0.12, 0.08);
uniform float blink = 0.0;   // 0 open .. 1 closed
uniform float mood = 0.0;    // -1 sad .. 0 neutral .. 1 happy
uniform float look_x = 0.0;  // pupils left/right
float ellipse(vec2 p, vec2 c, vec2 r) { vec2 d = (p - c) / r; return length(d); }
float seg(vec2 p, vec2 a, vec2 b) { vec2 pa = p - a, ba = b - a; float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0); return length(pa - ba * h); }
void fragment() {
	// face space: x = around the head (0 = front), y = up; ~1 unit = head radius
	vec2 p = vec2((UV.x - 0.5) * 6.2832, (0.5 - UV.y) * 3.1416) / 1.45;
	float aa = fwidth(p.y) * 1.5;
	vec3 c = skin;
	// cheeks
	for (int s = -1; s <= 1; s += 2) {
		float ch = ellipse(p, vec2(0.36 * float(s), -0.2), vec2(0.13, 0.08));
		c = mix(c, mix(skin, vec3(1.0, 0.45, 0.45), 0.35), (1.0 - smoothstep(0.4, 1.0, ch)) * 0.8);
	}
	// eyes: white, iris, pupil, highlight; blink squashes them
	float open = 1.0 - blink * 0.92;
	float happy_squint = mood > 0.5 ? 0.75 : 1.0;
	for (int s = -1; s <= 1; s += 2) {
		vec2 ec = vec2(0.22 * float(s), 0.06);
		vec2 er = vec2(0.085, 0.12 * open * happy_squint);
		float e = ellipse(p, ec, er);
		float white = 1.0 - smoothstep(1.0 - aa * 8.0, 1.0, e);
		c = mix(c, vec3(0.98), white);
		vec2 ic = ec + vec2(0.025 * look_x, -0.012);
		float iris = ellipse(p, ic, vec2(0.058, 0.078 * open * happy_squint));
		c = mix(c, vec3(0.16, 0.11, 0.09), (1.0 - smoothstep(1.0 - aa * 10.0, 1.0, iris)) * white);
		float hl = ellipse(p, ic + vec2(0.02, 0.03), vec2(0.018, 0.022 * open));
		c = mix(c, vec3(1.0), (1.0 - smoothstep(0.7, 1.0, hl)) * white);
		// eyelid line when closed
		if (blink > 0.6) {
			float lid = seg(p, ec - vec2(0.08, 0.0), ec + vec2(0.08, 0.0));
			c = mix(c, vec3(0.15, 0.1, 0.08), 1.0 - smoothstep(0.012, 0.012 + aa, lid));
		}
		// eyebrow: raised when happy, tilted when sad
		float tilt = mood < -0.5 ? 0.06 * float(s) : 0.0;
		float lift = mood > 0.5 ? 0.04 : 0.0;
		vec2 ba = ec + vec2(-0.08, 0.17 + lift - tilt);
		vec2 bb = ec + vec2(0.08, 0.17 + lift + tilt);
		if (s < 0) { vec2 t = ba; ba = vec2(-bb.x + 2.0 * ec.x, bb.y); bb = vec2(-t.x + 2.0 * ec.x, t.y); }
		float bd = seg(p, ba, bb);
		c = mix(c, brow, 1.0 - smoothstep(0.022, 0.022 + aa, bd));
	}
	// mouth
	vec2 mc = vec2(0.0, -0.33);
	if (mood > 0.5) {
		// open happy smile (D shape)
		vec2 q = (p - mc) / vec2(0.15, 0.1);
		float inside = step(length(q), 1.0) * step(q.y, 0.15);
		c = mix(c, vec3(0.5, 0.12, 0.14), inside);
		float tongue = step(length((p - mc - vec2(0.0, -0.06)) / vec2(0.08, 0.04)), 1.0) * inside;
		c = mix(c, vec3(0.9, 0.42, 0.45), tongue);
	} else {
		float curve = mood < -0.5 ? -1.0 : 1.0;
		float x = clamp(p.x - mc.x, -0.11, 0.11);
		float y = mc.y + curve * (x * x * 4.0 - 0.03);
		float d = length(vec2(p.x - mc.x - x, p.y - y));
		c = mix(c, vec3(0.45, 0.16, 0.15), 1.0 - smoothstep(0.016, 0.016 + aa, d));
	}
	ALBEDO = c;
	ROUGHNESS = 0.6;
	RIM = 0.25;
	RIM_TINT = 0.5;
}
"""

static var _lib: AnimationLibrary
static var _scene: PackedScene
static var _face_shader: Shader

var look_seed := -1
var shirt := Color("2f8fe0")
var shorts := Color(0.96, 0.96, 0.97)
var socks := Color(0.98, 0.98, 0.99)
var shoes := Color(0.96, 0.96, 0.98)
## Long sleeves / trousers: alpha 0 = bare skin.
var sleeves := Color(0, 0, 0, 0)
var trousers := Color(0, 0, 0, 0)
var shadows := true

var skin := SKINS[0]
var hair_color := HAIRS[1]
var hair_style := "short"
var mood := 0.0
var reaction := "" # "", "cheer", "sad"

var model: Node3D
var skeleton: Skeleton3D
var anim: AnimationPlayer
var hand_r_target: Node3D
var hand_l_target: Node3D
var _ik: TwoBoneIK3D
var _face: ShaderMaterial
var _blink_t := 0.0
var _next_blink := 2.0
var _react_left := -1.0
var _base := "Idle"


func _ready() -> void:
	_load_shared()
	var rng := RandomNumberGenerator.new()
	if look_seed >= 0:
		rng.seed = look_seed * 7919 + 17
	else:
		rng.randomize()
	skin = SKINS[rng.randi() % SKINS.size()]
	hair_color = HAIRS[rng.randi() % HAIRS.size()]
	hair_style = STYLES[rng.randi() % STYLES.size()]
	_next_blink = rng.randf_range(1.0, 3.5)
	model = _scene.instantiate()
	add_child(model)
	model.rotation.y = PI # the model faces +Z; our characters face -Z
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_dress()
	anim = AnimationPlayer.new()
	model.add_child(anim)
	anim.add_animation_library(&"", _lib)
	anim.play("Idle")
	anim.seek(rng.randf() * 2.0, true)
	# arm IK (off until a game asks for hand targets)
	hand_r_target = Node3D.new()
	hand_l_target = Node3D.new()
	add_child(hand_r_target)
	add_child(hand_l_target)
	hand_r_target.top_level = true
	hand_l_target.top_level = true
	_ik = TwoBoneIK3D.new()
	skeleton.add_child(_ik)
	_ik.setting_count = 2
	for i in 2:
		var s := "r" if i == 0 else "l"
		_ik.set_root_bone_name(i, "upperarm_" + s)
		_ik.set_middle_bone_name(i, "lowerarm_" + s)
		_ik.set_end_bone_name(i, "hand_" + s)
		_ik.set_target_node(i, _ik.get_path_to(hand_r_target if i == 0 else hand_l_target))
	_ik.influence = 0.0
	if not shadows:
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _load_shared() -> void:
	if _scene != null:
		return
	_scene = load("res://assets/toon/toon.glb")
	_face_shader = Shader.new()
	_face_shader.code = FACE_SHADER
	# animations from the CC0 library, adapted to the shorter skeleton: keep
	# rotations, drop per-bone positions except the pelvis (scaled down)
	var src: Node = (load("res://assets/animations/UAL1_Standard.glb") as PackedScene).instantiate()
	var ap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
	var orig := ap.get_animation_library(&"")
	_lib = AnimationLibrary.new()
	for n in orig.get_animation_list():
		var a: Animation = orig.get_animation(n).duplicate(true)
		for t in range(a.get_track_count() - 1, -1, -1):
			var path := str(a.track_get_path(t))
			var bone := path.get_slice(":", 1)
			var ty := a.track_get_type(t)
			if ty == Animation.TYPE_SCALE_3D:
				a.remove_track(t)
			elif ty == Animation.TYPE_POSITION_3D:
				if bone == "pelvis":
					for k in a.track_get_key_count(t):
						a.track_set_key_value(t, k, (a.track_get_key_value(t, k) as Vector3) * PELVIS_SCALE)
				else:
					a.remove_track(t)
		if n in ["Idle", "Jog_Fwd", "Sprint", "Walk", "Dance", "Sword_Idle", "Idle_Talking", "Crouch_Idle", "Sitting_Idle"]:
			a.loop_mode = Animation.LOOP_LINEAR
		_lib.add_animation(n, a)
	src.free()


func _dress() -> void:
	_face = ShaderMaterial.new()
	_face.shader = _face_shader
	_face.set_shader_parameter("skin", skin)
	_face.set_shader_parameter("brow", hair_color.darkened(0.25))
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var nm := str(mi.name)
		if nm.begins_with("Hair_"):
			mi.visible = nm == "Hair_" + hair_style
			mi.material_override = _mat(hair_color, 0.55)
			continue
		if nm.begins_with("Head"):
			mi.material_override = _face
			continue
		for s in mi.mesh.get_surface_count():
			var mn := mi.mesh.surface_get_material(s).resource_name if mi.mesh.surface_get_material(s) else ""
			var col := skin
			match mn:
				"Shirt": col = shirt
				"Shorts": col = shorts
				"Socks": col = socks
				"Shoes": col = shoes
				"Arms": col = sleeves if sleeves.a > 0.0 else skin
				"Legs": col = trousers if trousers.a > 0.0 else skin
			mi.set_surface_override_material(s, _mat(col, 0.5 if mn == "Shoes" else 0.65))


static var _mats := {}


static func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var key := "%s/%.2f" % [c.to_html(), rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		m.rim_enabled = true
		m.rim = 0.25
		m.rim_tint = 0.5
		_mats[key] = m
	return _mats[key]


## Play a looping base animation (Idle, Jog_Fwd, Sprint, Walk, Sword_Idle...).
func play(name: String, blend := 0.2) -> void:
	if _base == name or not anim:
		return
	_base = name
	if reaction == "":
		anim.play(name, blend)


## Arms reach for world points (rackets, bats); weight 0 = animation only.
func set_hands(right: Vector3, left: Vector3, weight := 1.0) -> void:
	hand_r_target.global_position = right
	hand_l_target.global_position = left
	_ik.influence = weight


func react(kind: String, seconds := 2.5) -> void:
	reaction = kind
	_react_left = seconds
	if kind == "cheer":
		anim.play("Jump" if randf() < 0.5 else "Dance", 0.15)
	elif kind == "sad":
		anim.play("Crouch_Idle", 0.25)


func _process(delta: float) -> void:
	if _react_left > 0.0:
		_react_left -= delta
		if _react_left <= 0.0:
			reaction = ""
			anim.play(_base, 0.25)
	# blinking and mood on the painted face
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink_t = 0.15
		_next_blink = randf_range(1.8, 4.5)
	var b := 0.0
	if _blink_t > 0.0:
		_blink_t -= delta
		b = 1.0 - absf(_blink_t - 0.075) / 0.075
	var m := mood
	if reaction == "cheer":
		m = 1.0
	elif reaction == "sad":
		m = -1.0
	_face.set_shader_parameter("blink", b)
	_face.set_shader_parameter("mood", m)
