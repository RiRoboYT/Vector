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
const BOY_HAIR := ["short", "spiky", "curly"]
const GIRL_HAIR := ["ponytail", "bob", "buns", "curly"]
const GIRL_BUILD := 0.86 # chest / shoulders / arms (head kept the same size)
const PELVIS_SCALE := 0.5 # pelvis height vs the animation skeleton
const FACE_SHADER := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform vec3 skin : source_color = vec3(0.95, 0.75, 0.6);
uniform vec3 brow : source_color = vec3(0.2, 0.12, 0.08);
uniform float blink = 0.0;   // 0 open .. 1 closed
uniform float mood = 0.0;    // -1 sad .. 0 neutral .. 1 happy
uniform float look_x = 0.0;  // pupils left/right
uniform float lashes = 0.0;  // 1 = eyelashes
uniform vec3 lip : source_color = vec3(0.6, 0.25, 0.24);
float seg(vec2 p, vec2 a, vec2 b) { vec2 pa = p - a, ba = b - a; float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0); return length(pa - ba * h); }
// distance to a parabola-ish arc y = c.y + k*(x-c.x)^2 over |x-c.x| < w
float arc(vec2 p, vec2 c, float w, float k) {
	float x = clamp(p.x - c.x, -w, w);
	return length(vec2(p.x - c.x - x, p.y - (c.y + k * x * x)));
}
float fill(float d, float aa) { return 1.0 - smoothstep(-aa, aa, d); }
void fragment() {
	// face space (glTF flips V): x = around the head (0 = front), y = up, in head radii
	vec2 p = vec2((UV.x - 0.5) * 6.2832, (UV.y - 0.5) * 3.1416);
	float aa = min(max(fwidth(p.x), fwidth(p.y)) * 0.75, 0.05);
	vec3 c = skin;
	if (abs(p.x) > 1.4) { // back of the head: plain skin (no seam artefacts)
		ALBEDO = skin;
		ROUGHNESS = 0.6;
	} else {
	vec3 line = vec3(0.24, 0.15, 0.12);
	// soft rosy cheeks
	for (int s = -1; s <= 1; s += 2) {
		float ch = length((p - vec2(0.38 * float(s), -0.2)) / vec2(0.14, 0.085));
		c = mix(c, mix(skin, vec3(1.0, 0.5, 0.5), 0.3), (1.0 - smoothstep(0.3, 1.0, ch)) * 0.7);
	}
	float open = clamp(1.0 - blink, 0.06, 1.0);
	float squint = mood > 0.5 ? 0.7 : 1.0;
	for (int s = -1; s <= 1; s += 2) {
		float fs = float(s);
		vec2 ec = vec2(0.24 * fs, 0.02);
		// eye: a tall dark oval with a soft white rim and two highlights
		vec2 q = (p - ec) / vec2(0.085, 0.13 * open * squint);
		float e = length(q) - 1.0;
		float eye = fill(e * 0.085, aa);
		c = mix(c, vec3(0.97, 0.97, 0.98), eye);
		vec2 ic = ec + vec2(0.012 * look_x + 0.004 * fs, -0.01);
		float ir = length((p - ic) / vec2(0.064, 0.105 * open * squint)) - 1.0;
		c = mix(c, vec3(0.12, 0.09, 0.08), fill(ir * 0.064, aa) * eye);
		float h1 = length(p - (ic + vec2(0.022, 0.04 * open))) - 0.022 * open;
		float h2 = length(p - (ic + vec2(-0.018, -0.035 * open))) - 0.01 * open;
		c = mix(c, vec3(1.0), max(fill(h1, aa), fill(h2, aa)) * eye);
		// eyelashes: two little flicks at the outer top of the eye
		if (lashes > 0.5 && blink < 0.7) {
			for (int k = 0; k < 2; k++) {
				float fk = float(k);
				vec2 a0 = ec + vec2((0.05 + fk * 0.03) * fs, (0.105 - fk * 0.04) * open * squint);
				vec2 a1 = a0 + vec2((0.055 + fk * 0.01) * fs, 0.05 - fk * 0.01);
				c = mix(c, vec3(0.1, 0.07, 0.06), fill(seg(p, a0, a1) - 0.017, aa));
			}
			// darker upper lid
			vec2 lq = (p - ec) / vec2(0.1, 0.145 * open * squint);
			float lid = abs(length(lq) - 1.0) * 0.1;
			if (lq.y > 0.15) {
				c = mix(c, vec3(0.1, 0.07, 0.06), fill(lid - 0.012, aa));
			}
		}
		// closed eye: a gentle curved line
		if (blink > 0.7) {
			c = mix(c, line, fill(arc(p, ec + vec2(0.0, -0.01), 0.08, -2.5) - 0.012, aa));
		}
		// eyebrow: a soft curved stroke; up when happy, slanted when sad
		float lift = mood > 0.5 ? 0.03 : 0.0;
		float slant = mood < -0.5 ? -0.6 : 0.0; // sad: inner ends raised
		vec2 bc = ec + vec2(0.0, 0.21 + lift);
		float bx = clamp((p.x - bc.x) * fs, -0.09, 0.09);
		float by = bc.y - 2.2 * bx * bx + slant * bx;
		float bd = length(vec2((p.x - bc.x) * fs - bx, p.y - by));
		c = mix(c, brow, fill(bd - 0.024, aa));
	}
	// nose: a small soft curve
	c = mix(c, mix(skin, line, 0.55), fill(arc(p, vec2(0.0, -0.17), 0.045, 9.0) - 0.011, aa));
	// mouth
	vec2 mc = vec2(0.0, -0.33);
	if (mood > 0.5) {
		vec2 q = (p - mc) / vec2(0.16, 0.12);
		float d = (length(q) - 1.0) * 0.12;
		float inside = fill(d, aa) * step(q.y, 0.1);
		c = mix(c, vec3(0.55, 0.15, 0.17), inside);
		float tongue = fill(length((p - mc - vec2(0.0, -0.07)) / vec2(0.09, 0.04)) - 1.0, 0.05) * inside;
		c = mix(c, vec3(0.92, 0.45, 0.48), tongue);
	} else {
		float k = mood < -0.5 ? -4.0 : 4.5;
		c = mix(c, lip, fill(arc(p, mc, 0.1, k) - 0.014, aa));
	}
	ALBEDO = c;
	ROUGHNESS = 0.6;
	}
	RIM = 0.2;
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
var shoes := Color(0.2, 0.24, 0.33)
## Long sleeves / trousers: alpha 0 = bare skin.
var sleeves := Color(0, 0, 0, 0)
var trousers := Color(0, 0, 0, 0)
var shadows := true

## Players' chosen looks this session, keyed by look seed
## (Character.seed_for(name)): {gender, skin, hair, hair_color, color}.
static var registered := {}

## Fixed look: {gender: "boy"/"girl", skin: int, hair: String, hair_color: int}.
## Empty = from look_seed (a registered player, or random).
var avatar := {}
var gender := "boy"
var skin := SKINS[0]
var hair_color := HAIRS[1]
var hair_style := "short"
var mood := 0.0
var reaction := "" # "", "cheer", "sad"

var model: Node3D
var skeleton: Skeleton3D
var anim: AnimationPlayer
## Emitted every frame once the arm IK has posed the skeleton: the moment to
## place anything held in the hands (rackets, swords, balls).
signal posed

var hand_r_target: Node3D
var hand_l_target: Node3D
var _ik: TwoBoneIK3D
var _face: ShaderMaterial
var _blink_t := 0.0
var _next_blink := 2.0
var _react_left := -1.0
var _base := "Idle"


func _pick_look() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if look_seed >= 0:
		rng.seed = look_seed * 7919 + 17
	else:
		rng.randomize()
	var av: Dictionary = avatar
	if av.is_empty() and look_seed >= 0:
		av = registered.get(look_seed, {})
	if av.is_empty():
		av = random_avatar("girl" if rng.randf() < 0.5 else "boy", rng)
	gender = str(av.get("gender", "boy"))
	skin = SKINS[clampi(int(av.get("skin", 0)), 0, SKINS.size() - 1)]
	hair_color = HAIRS[clampi(int(av.get("hair_color", 0)), 0, HAIRS.size() - 1)]
	hair_style = str(av.get("hair", "short"))
	_next_blink = rng.randf_range(1.0, 3.5)
	return rng


## A random look of the given gender ("boy" / "girl").
static func random_avatar(g: String, rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var styles: Array = GIRL_HAIR if g == "girl" else BOY_HAIR
	return {"gender": g, "skin": rng.randi() % SKINS.size(), "hair": styles[rng.randi() % styles.size()],
		"hair_color": rng.randi() % HAIRS.size()}


## The shirt colour a registered player chose (fallback otherwise).
static func shirt_for(seed: int, fallback: Color) -> Color:
	var av: Dictionary = registered.get(seed, {})
	return av.get("color", fallback) if av.has("color") else fallback


## Switch to another person / shirt colour (e.g. the next bowler).
func set_look(seed: int, p_shirt: Color) -> void:
	if seed == look_seed and p_shirt == shirt and model != null:
		return
	look_seed = seed
	shirt = p_shirt
	relook()


## Re-dress after changing avatar / look_seed / shirt.
func relook() -> void:
	if model == null:
		return
	# undo the glass look first so the new clothes become the solid look
	var was_ghost := _ghost_on
	for mi in _ghost_cache:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).material_override = _ghost_cache[mi]
	_ghost_cache.clear()
	_ghost_on = false
	_pick_look()
	_dress()
	if was_ghost:
		set_ghost(1.0)


func _ready() -> void:
	_load_shared()
	var rng := _pick_look()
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
		# elbow hint: out to the side, low and behind (the solver needs a pole)
		var pole := Node3D.new()
		add_child(pole)
		pole.position = Vector3(0.55 if i == 0 else -0.55, 0.35, 0.45)
		_ik.set_pole_node(i, _ik.get_path_to(pole))
	_ik.influence = 0.0
	_ik.modification_processed.connect(_on_posed)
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
	var girl := gender == "girl"
	_face.set_shader_parameter("lashes", 1.0 if girl else 0.0)
	_face.set_shader_parameter("lip", Color(0.8, 0.32, 0.38) if girl else Color(0.6, 0.25, 0.24))
	# build: a slimmer chest, shoulders and arms for girls (head stays the same)
	if skeleton:
		var sp := skeleton.find_bone("spine_03")
		var nk := skeleton.find_bone("neck_01")
		if sp >= 0 and nk >= 0:
			skeleton.set_bone_pose_scale(sp, Vector3.ONE * (GIRL_BUILD if girl else 1.0))
			skeleton.set_bone_pose_scale(nk, Vector3.ONE / (GIRL_BUILD if girl else 1.0))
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


# --------------------------------------------------------------- ghost
static var _ghost_mat: ShaderMaterial
var _ghost_cache := {}
var _ghost_on := false


## Glassy see-through look (aiming in bowling). strength 0 = solid.
func set_ghost(strength: float) -> void:
	if _ghost_mat == null:
		var sh := Shader.new()
		sh.code = Character.GHOST_SHADER
		_ghost_mat = ShaderMaterial.new()
		_ghost_mat.shader = sh
	_ghost_on = strength > 0.0
	if model == null:
		return
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not _ghost_cache.has(mi):
			_ghost_cache[mi] = mi.material_override
		mi.material_override = _ghost_mat if _ghost_on else _ghost_cache[mi]


func set_ghost_tint(c: Color) -> void:
	if _ghost_mat:
		_ghost_mat.set_shader_parameter("tint", c.lerp(Color.WHITE, 0.45))


## Attach a prop to a bone (helmets, masks, gloves...).
func attach(bone: String, node: Node3D) -> void:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone_name(bone)
	skeleton.add_child(ba)
	ba.add_child(node)


## Real skeleton bone name (the importer renames "Head" to "Head_2").
func bone_name(bone: String) -> String:
	if skeleton.find_bone(bone) >= 0:
		return bone
	for i in skeleton.get_bone_count():
		if skeleton.get_bone_name(i).begins_with(bone + "_"):
			return skeleton.get_bone_name(i)
	return bone


## World positions of the hands (after IK).
## Hand positions as last drawn (after IK). Inside a `posed` handler they are
## exact for this frame; elsewhere they are at most one frame old.
func right_hand() -> Vector3:
	return _rh if _posed_once else _bone_pos("hand_r")


func left_hand() -> Vector3:
	return _lh if _posed_once else _bone_pos("hand_l")


var _rh := Vector3.ZERO
var _lh := Vector3.ZERO
var _posed_once := false


func _on_posed() -> void:
	_rh = _bone_pos("hand_r")
	_lh = _bone_pos("hand_l")
	_posed_once = true
	posed.emit()


func _bone_pos(bone: String) -> Vector3:
	if skeleton == null:
		return global_position
	var i := skeleton.find_bone(bone_name(bone))
	return skeleton.global_transform * skeleton.get_bone_global_pose(i).origin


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
