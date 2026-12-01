class_name FightGore
extends Node3D
## Blood for the fighting game: sprays of droplets that fly, fall and splat on
## the tatami (the stains stay for the match), spit and the odd tooth on big
## hits, and wounds that build up on each fighter's face and body - a bloody
## nose, a cut brow, a swollen eye, blood running down the chest.
## Switched off with Settings -> "Blood & gore" (then nothing here runs).

const MAX_DROPS := 700
const MAX_SPLATS := 110

static var _tex := {}

var enabled := true
var _mm: MultiMeshInstance3D
var _drops: Array = [] # {p, v, s, life, spit}
var _splats: Array[Decal] = []
var _splat_i := 0
var _teeth: Array = [] # {node, v, rest}
var _pools: Array = [] # {decal, grow, max}


static func blood_on() -> bool:
	return bool(Prefs.get_value("fight", "blood", true))


func _ready() -> void:
	enabled = blood_on()
	_mm = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 5
	mm.mesh = sm
	mm.instance_count = MAX_DROPS
	mm.visible_instance_count = 0
	_mm.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.25
	m.metallic_specular = 0.45
	_mm.material_override = m
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm)


# ------------------------------------------------------------ textures

## Splat / wound textures, drawn once with noise.
static func tex(kind: String) -> ImageTexture:
	if _tex.has(kind):
		return _tex[kind]
	var n := 128 if kind.begins_with("splat") else 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = hash(kind)
	noise.frequency = 0.06 if kind.begins_with("splat") else 0.035
	noise.fractal_octaves = 4
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) + 7
	var blobs: Array = [] # [centre, radius, strength]
	var streaks: Array = [] # [from, to, width]
	var col := Color(0.42, 0.0, 0.01)
	match kind:
		"splat_a", "splat_b", "splat_c":
			blobs.append([Vector2(0.5, 0.5), rng.randf_range(0.2, 0.28), 1.0])
			for i in 14:
				var a := rng.randf() * TAU
				var r := rng.randf_range(0.22, 0.46)
				blobs.append([Vector2(0.5, 0.5) + Vector2(cos(a), sin(a)) * r, rng.randf_range(0.015, 0.05), 1.0])
			for i in 5:
				var a := rng.randf() * TAU
				streaks.append([Vector2(0.5, 0.5), Vector2(0.5, 0.5) + Vector2(cos(a), sin(a)) * rng.randf_range(0.3, 0.48), rng.randf_range(0.01, 0.025)])
		"pool":
			blobs.append([Vector2(0.5, 0.5), 0.36, 1.0])
			for i in 8:
				var a := rng.randf() * TAU
				blobs.append([Vector2(0.5, 0.5) + Vector2(cos(a), sin(a)) * 0.3, rng.randf_range(0.08, 0.14), 1.0])
		"nose": # from both nostrils, over the lip, down the chin
			col = Color(0.5, 0.01, 0.02)
			for sd in [-1.0, 1.0]:
				blobs.append([Vector2(0.5 + sd * 0.035, 0.6), 0.028, 1.0])
				streaks.append([Vector2(0.5 + sd * 0.035, 0.6), Vector2(0.5 + sd * 0.05, 0.72), 0.02])
				streaks.append([Vector2(0.5 + sd * 0.05, 0.74), Vector2(0.5 + sd * 0.035, 0.9), 0.015])
			streaks.append([Vector2(0.5, 0.88), Vector2(0.52, 1.0), 0.013])
		"brow": # a split eyebrow, blood running past the eye and down the cheek
			col = Color(0.48, 0.0, 0.02)
			streaks.append([Vector2(0.34, 0.27), Vector2(0.44, 0.25), 0.014])
			streaks.append([Vector2(0.4, 0.27), Vector2(0.37, 0.45), 0.012])
			streaks.append([Vector2(0.37, 0.45), Vector2(0.35, 0.72), 0.009])
			streaks.append([Vector2(0.42, 0.27), Vector2(0.43, 0.38), 0.007])
			blobs.append([Vector2(0.39, 0.265), 0.03, 1.0])
		"mouth": # split lip, trickle from the corner
			col = Color(0.5, 0.01, 0.02)
			blobs.append([Vector2(0.57, 0.735), 0.028, 1.0])
			streaks.append([Vector2(0.62, 0.74), Vector2(0.63, 0.98), 0.012])
			streaks.append([Vector2(0.41, 0.745), Vector2(0.42, 0.86), 0.009])
		"bruise": # swollen, darkening eye
			col = Color(0.22, 0.05, 0.12)
			blobs.append([Vector2(0.67, 0.37), 0.11, 0.8])
			blobs.append([Vector2(0.69, 0.43), 0.07, 0.6])
		"chest": # drips running down from the chin over the chest
			col = Color(0.45, 0.0, 0.015)
			for i in 9:
				var x := 0.5 + rng.randf_range(-0.12, 0.12)
				streaks.append([Vector2(x, 0.0), Vector2(x + rng.randf_range(-0.04, 0.04), rng.randf_range(0.35, 0.95)), rng.randf_range(0.008, 0.018)])
			blobs.append([Vector2(0.5, 0.04), 0.1, 0.9])
	for y in n:
		for x in n:
			var uv := Vector2(x, y) / float(n)
			var a := 0.0
			for b in blobs:
				var d: float = uv.distance_to(b[0]) / float(b[1])
				d += noise.get_noise_2d(x, y) * 0.55
				a = maxf(a, clampf((1.0 - d) * 4.0, 0.0, 1.0) * float(b[2]))
			for st in streaks:
				var p0: Vector2 = st[0]
				var p1: Vector2 = st[1]
				var seg := p1 - p0
				var k := clampf((uv - p0).dot(seg) / seg.length_squared(), 0.0, 1.0)
				var d := uv.distance_to(p0 + seg * k)
				var w: float = float(st[2]) * (1.0 - k * 0.35) * (1.0 + noise.get_noise_2d(x * 2.0, y * 2.0) * 0.6)
				a = maxf(a, clampf((w - d) / maxf(w * 0.35, 0.002), 0.0, 1.0))
			if a > 0.0:
				var dark := 0.75 + 0.25 * noise.get_noise_2d(x * 3.0 + 50.0, y * 3.0)
				img.set_pixel(x, y, Color(col.r * dark, col.g * dark, col.b * dark, a))
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t


# -------------------------------------------------------------- sprays

func _add_drop(p: Vector3, v: Vector3, size: float, spit := false) -> void:
	if _drops.size() >= MAX_DROPS:
		_drops.pop_front()
	_drops.append({"p": p, "v": v, "s": size, "life": 2.5, "spit": spit})


## A burst of blood from `at`, thrown along `dir` (power ~0.5 jab .. 2 K.O.).
func spray(at: Vector3, dir: Vector3, power: float) -> void:
	if not enabled:
		return
	var n := int(14 + power * 34)
	for i in n:
		var spread := Vector3(randf_range(-1, 1), randf_range(-0.4, 1.2), randf_range(-1, 1)) * 1.4
		var v := (dir.normalized() * randf_range(1.2, 3.6) * (0.6 + power * 0.5) + spread * (0.4 + power * 0.25))
		var size := randf_range(0.003, 0.009) * (1.0 + minf(power, 2.0) * 0.15)
		if randf() < 0.1:
			size *= 1.7 # heavier gouts
		_add_drop(at + Vector3(randf_range(-0.03, 0.03), randf_range(-0.03, 0.03), randf_range(-0.03, 0.03)), v, size)


## Spit and blood from the mouth on a big head shot; sometimes a tooth.
func spit(at: Vector3, dir: Vector3, tooth_chance: float) -> void:
	if not enabled:
		return
	for i in 14:
		var v := dir.normalized() * randf_range(1.5, 3.2) + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 1.2), randf_range(-0.6, 0.6))
		_add_drop(at, v, randf_range(0.004, 0.009), true)
	if randf() < tooth_chance:
		_tooth(at, dir)


func _tooth(at: Vector3, dir: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.0045
	cm.height = 0.016
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.86, 0.76)
	m.roughness = 0.3
	mi.material_override = m
	add_child(mi)
	mi.global_position = at
	_teeth.append({"node": mi, "v": dir.normalized() * randf_range(2.0, 3.0) + Vector3(0, 2.2, randf_range(-0.5, 0.5)), "spin": Vector3(randf(), randf(), randf()) * 30.0, "rest": false})


## Blood pooling under a K.O.'d fighter's head.
func pool(at: Vector3) -> void:
	if not enabled:
		return
	var d := _make_decal("pool", 0.1)
	d.global_position = Vector3(at.x, Fighter.MAT_TOP, at.z)
	_pools.append({"decal": d, "max": randf_range(0.5, 0.75)})


func _make_decal(kind: String, size: float) -> Decal:
	var d := Decal.new()
	d.texture_albedo = tex(kind)
	d.size = Vector3(size, 0.3, size)
	d.cull_mask = 1 # the floor, never the fighters
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	d.albedo_mix = 1.0
	d.rotation.y = randf() * TAU
	add_child(d)
	return d


func _splat(p: Vector3, size: float) -> void:
	var d: Decal
	if _splats.size() < MAX_SPLATS:
		d = _make_decal(["splat_a", "splat_b", "splat_c"][randi() % 3], size)
		_splats.append(d)
	else:
		d = _splats[_splat_i % MAX_SPLATS]
		_splat_i += 1
		d.size = Vector3(size, 0.3, size)
		d.rotation.y = randf() * TAU
	d.global_position = Vector3(p.x, Fighter.MAT_TOP, p.z)


func _process(dt: float) -> void:
	var mm := _mm.multimesh
	var floor_y := Fighter.MAT_TOP + 0.004
	var i := 0
	var keep: Array = []
	for d in _drops:
		var v: Vector3 = d.v
		v.y -= 9.8 * dt
		v *= 1.0 - dt * 0.6 # air drag
		var p: Vector3 = d.p + v * dt
		d.life -= dt
		if p.y <= floor_y:
			if not d.spit and randf() < 0.55:
				_splat(p, clampf(float(d.s) * randf_range(9.0, 16.0) * (0.6 + v.length() * 0.15), 0.03, 0.26))
			continue
		if d.life <= 0.0:
			continue
		d.p = p
		d.v = v
		keep.append(d)
		if i < MAX_DROPS:
			var s: float = d.s
			# stretched along the direction of flight
			var dirv := v.normalized() if v.length() > 0.1 else Vector3.UP
			var b := Basis()
			var side := dirv.cross(Vector3.UP if absf(dirv.y) < 0.95 else Vector3.RIGHT).normalized()
			b = Basis(side * s, dirv * s * clampf(1.0 + v.length() * 0.9, 1.0, 4.5), side.cross(dirv) * s)
			mm.set_instance_transform(i, Transform3D(b, p))
			mm.set_instance_color(i, Color(0.8, 0.7, 0.68) if d.spit else Color(0.24, 0.0, 0.01))
			i += 1
	_drops = keep
	mm.visible_instance_count = i
	for t in _teeth:
		if t.rest:
			continue
		var n: Node3D = t.node
		t.v.y -= 9.8 * dt
		n.global_position += t.v * dt
		n.rotation += t.spin * dt
		if n.global_position.y <= Fighter.MAT_TOP + 0.005:
			n.global_position.y = Fighter.MAT_TOP + 0.005
			if absf(t.v.y) < 0.8:
				t.rest = true
				n.rotation = Vector3(PI * 0.5, randf() * TAU, 0)
			else:
				t.v = Vector3(t.v.x * 0.4, -t.v.y * 0.3, t.v.z * 0.4)
				t.spin *= 0.5
	for pl in _pools:
		var d: Decal = pl.decal
		var s := minf(d.size.x + dt * 0.12, float(pl.max))
		d.size = Vector3(s, 0.3, s)


## Clear the floor (new match).
func clear() -> void:
	for d in _splats:
		d.queue_free()
	_splats.clear()
	for t in _teeth:
		(t.node as Node).queue_free()
	_teeth.clear()
	for pl in _pools:
		(pl.decal as Node).queue_free()
	_pools.clear()
	_drops.clear()


# -------------------------------------------------------------- wounds

## Per-fighter wounds: decals riding on the head and chest bones.
class Wounds:
	var nose: Decal
	var brow: Decal
	var mouth: Decal
	var bruise: Decal
	var chest: Decal
	var head_dmg := 0.0
	var body_dmg := 0.0

	func _init(f: Fighter) -> void:
		var head := BoneAttachment3D.new()
		head.bone_name = "Head"
		f.skel.add_child(head)
		var spine := BoneAttachment3D.new()
		spine.bone_name = "spine_03"
		f.skel.add_child(spine)
		nose = _face_decal(head, "nose", 0.2)
		brow = _face_decal(head, "brow", 0.2)
		mouth = _face_decal(head, "mouth", 0.2)
		bruise = _face_decal(head, "bruise", 0.2)
		bruise.albedo_mix = 0.75
		chest = Decal.new()
		chest.texture_albedo = FightGore.tex("chest")
		chest.size = Vector3(0.42, 0.4, 0.5)
		chest.cull_mask = 2
		spine.add_child(chest)
		# project backwards onto the chest, from in front of it
		chest.position = Vector3(0, 0.02, 0.2)
		chest.rotation = Vector3(PI * 0.5, 0, 0)
		for d in [nose, brow, mouth, bruise, chest]:
			d.modulate = Color(1, 1, 1, 0)
			d.visible = false

	func _face_decal(parent: Node3D, kind: String, s: float) -> Decal:
		var d := Decal.new()
		d.texture_albedo = FightGore.tex(kind)
		d.size = Vector3(s, 0.16, s)
		d.cull_mask = 2 # fighters only
		d.upper_fade = 0.2
		d.lower_fade = 0.6
		parent.add_child(d)
		# the head bone points up; the face looks along +Z (model space)
		d.position = Vector3(0, 0.07, 0.12)
		d.rotation = Vector3(PI * 0.5, 0, 0)
		return d

	func _show(d: Decal, a: float) -> void:
		a = clampf(a, 0.0, 1.0)
		d.visible = a > 0.01
		d.modulate = Color(1, 1, 1, a)

	func add(height: String, dmg: float, heavy: bool) -> void:
		if height in ["high", "over"]:
			head_dmg += dmg * (1.5 if heavy else 1.0)
		else:
			body_dmg += dmg
		_show(nose, (head_dmg - 6.0) / 18.0)
		_show(bruise, (head_dmg - 12.0) / 40.0)
		_show(mouth, (head_dmg - 22.0) / 20.0)
		_show(brow, (head_dmg - 34.0) / 18.0)
		_show(chest, (head_dmg + body_dmg * 0.4 - 30.0) / 40.0)
