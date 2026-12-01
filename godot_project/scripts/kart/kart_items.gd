class_name KartItems
extends Node3D
## Power-ups for the kart race: item crates on the track, and the six items:
##   rocket  - follows the track and homes in on the kart ahead, spins it out
##   shield  - a bubble that blocks the next hit (12 s)
##   turbo   - a big speed boost
##   soap    - dropped behind you; whoever drives over it spins out
##   pie     - thrown forward; splats the screen of whoever it hits
##   honk    - a horn shockwave that wobbles every kart nearby

signal used(kart: Kart, item: String)
signal hit(attacker: Kart, victim: Kart, item: String)

const ITEMS := ["rocket", "shield", "turbo", "soap", "pie", "honk"]
const NAMES := {"rocket": "Rocket", "shield": "Shield", "turbo": "Turbo", "soap": "Slippery soap", "pie": "Giant pie", "honk": "Honk!"}
const COLORS := {"rocket": Color("ff4d3d"), "shield": Color("4fc8ff"), "turbo": Color("ffb020"), "soap": Color("8ee6ff"), "pie": Color("f2c48d"), "honk": Color("ffd23c")}

var track: KartTrack
var karts: Array[Kart] = []
var _crates: Array = [] # [node, respawn_t]
var _rockets: Array = [] # {node, owner, target, s, lat, t}
var _pies: Array = [] # {node, owner, s, lat, v, t}
var _soaps: Array = [] # {node, t}
var _rings: Array = [] # [node, t]
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for p in track.item_spots:
		var c := _make_crate()
		c.position = p
		add_child(c)
		_crates.append([c, 0.0])


# ---------------------------------------------------------------- crates

const CRATE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
void fragment() {
	// a glowing glass crate whose colours cycle like a rainbow
	float h = fract(TIME * 0.35 + UV.x * 0.5 + UV.y * 0.3);
	vec3 c = clamp(abs(fract(h + vec3(0.0, 0.333, 0.667)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	float edge = max(step(0.88, UV.x) + step(UV.x, 0.12), step(0.88, UV.y) + step(UV.y, 0.12));
	ALBEDO = mix(c * 0.35, vec3(1.0), edge * 0.6) * (0.6 + edge * 1.4);
}
"""
static var _crate_mat: ShaderMaterial


func _make_crate() -> Node3D:
	if _crate_mat == null:
		var sh := Shader.new()
		sh.code = CRATE_SHADER
		_crate_mat = ShaderMaterial.new()
		_crate_mat.shader = sh
	var root := Node3D.new()
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 1.0, 1.0)
	box.mesh = bm
	box.material_override = _crate_mat
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box.rotation = Vector3(0.6, 0.0, 0.6)
	root.add_child(box)
	var q := Props.label("?", 160, Color.WHITE, Color(0, 0, 0, 0))
	q.pixel_size = 0.006
	q.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	q.modulate = Color(2.0, 2.0, 2.0)
	q.shaded = false
	root.add_child(q)
	return root


## Roll an item for a kart in this place (1 = leader) out of n racers.
func roll(place: int, n: int) -> String:
	var t := clampf(float(place - 1) / maxf(1.0, n - 1.0), 0.0, 1.0) # 0 = first, 1 = last
	var w := {
		"rocket": lerpf(4, 30, t), "shield": lerpf(20, 8, t), "turbo": lerpf(8, 34, t),
		"soap": lerpf(30, 8, t), "pie": lerpf(24, 14, t), "honk": lerpf(14, 10, t),
	}
	var total := 0.0
	for k in w:
		total += w[k]
	var r := _rng.randf() * total
	for k in w:
		r -= w[k]
		if r <= 0.0:
			return k
	return "turbo"


func _process(dt: float) -> void:
	# crates spin, bob, get picked up and respawn
	for c in _crates:
		var n: Node3D = c[0]
		if c[1] > 0.0:
			c[1] -= dt
			n.visible = c[1] <= 0.0
			n.scale = Vector3.ONE * clampf(1.0 - c[1], 0.0, 1.0)
			continue
		n.rotation.y += dt * 1.6
		n.get_child(0).position.y = sin(Time.get_ticks_msec() * 0.003 + n.position.x) * 0.1
		for k in karts:
			if k.global_position.distance_to(n.global_position - Vector3(0, 0.6, 0)) < 1.7:
				c[1] = 2.5
				n.visible = false
				if k.item == "" and k.roulette_t <= 0.0:
					k.roulette_t = 1.1
					k.set_meta("pending_item", roll(k.place, karts.size()))
					Sfx.play("pickup", 0.7, 1.0)
				Fx.sparks(self, n.global_position, Color(1, 1, 1), 14)
				break
	# roulette finishes -> item in hand
	for k in karts:
		if k.roulette_t > 0.0:
			k.roulette_t -= dt
			if k.roulette_t <= 0.0:
				k.item = str(k.get_meta("pending_item", "turbo"))
	_update_rockets(dt)
	_update_pies(dt)
	_update_soaps(dt)
	for r in _rings.duplicate():
		r[1] += dt
		var node: Node3D = r[0]
		node.scale = Vector3.ONE * (1.0 + r[1] * 18.0)
		(node.material_override as StandardMaterial3D).albedo_color.a = clampf(1.0 - r[1] / 0.5, 0.0, 1.0)
		if r[1] > 0.5:
			node.queue_free()
			_rings.erase(r)


# ------------------------------------------------------------------- use

func use(k: Kart) -> void:
	var it := k.item
	if it == "" or k.roulette_t > 0.0 or k.spin_t > 0.0:
		return
	k.item = ""
	used.emit(k, it)
	match it:
		"turbo":
			k.boost(1.7)
			Sfx.play("boost", 0.8, 1.0)
		"shield":
			k.shield_t = 12.0
			Sfx.play("pickup", 0.8, 0.7)
		"rocket":
			_fire_rocket(k)
		"pie":
			_throw_pie(k)
		"soap":
			_drop_soap(k)
		"honk":
			_honk(k)


func _ahead_of(k: Kart) -> Kart:
	var best: Kart = null
	for o in karts:
		if o != k and not o.finished and o.place == k.place - 1:
			best = o
	return best


func _fire_rocket(k: Kart) -> void:
	var n := Node3D.new()
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.12
	cm.height = 0.7
	body.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("e8343a")
	m.metallic = 0.4
	m.roughness = 0.3
	body.material_override = m
	body.rotation.x = PI * 0.5
	n.add_child(body)
	var flame := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 0.1
	fc.bottom_radius = 0.0
	fc.height = 0.5
	flame.mesh = fc
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.6, 0.1)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.5, 0.1)
	fm.emission_energy_multiplier = 5.0
	flame.material_override = fm
	flame.rotation.x = -PI * 0.5
	flame.position.z = 0.55
	n.add_child(flame)
	add_child(n)
	var f := track.frame(k.progress)
	var lat := (k.global_position - f.origin).dot(f.basis.x)
	n.global_position = k.global_position + Vector3(0, 0.8, 0)
	_rockets.append({"node": n, "owner": k, "target": _ahead_of(k), "s": k.progress + 1.5, "lat": lat, "t": 0.0})
	Sfx.play("rocket", 0.8, 1.0)


func _update_rockets(dt: float) -> void:
	for r in _rockets.duplicate():
		r.t += dt
		r.s += 44.0 * dt
		var target: Kart = r.target
		var f := track.frame(r.s)
		if target and is_instance_valid(target):
			var tf := track.frame(target.progress)
			var tlat := (target.global_position - tf.origin).dot(tf.basis.x)
			r.lat = lerpf(r.lat, tlat, 1.0 - exp(-dt * 3.0))
		var p := f.origin + f.basis.x * float(r.lat) + f.basis.y * 0.7
		var node: Node3D = r.node
		var prev := node.global_position
		node.global_position = p
		if (p - prev).length() > 0.01:
			node.look_at(p + (p - prev), Vector3.UP)
		var hit_k: Kart = null
		for k in karts:
			if k != r.owner and k.global_position.distance_to(p - Vector3(0, 0.4, 0)) < 1.6:
				hit_k = k
		if hit_k or r.t > 7.0:
			if hit_k:
				_explode(p)
				if hit_k.spin_out():
					hit.emit(r.owner, hit_k, "rocket")
			node.queue_free()
			_rockets.erase(r)


func _explode(p: Vector3) -> void:
	Fx.sparks(self, p, Color(1.0, 0.55, 0.15), 30)
	Fx.puff(self, p, Color(0.35, 0.35, 0.38), 18, 0.4, 2.5)
	Sfx.play("boom", 0.9, 1.0)


func _throw_pie(k: Kart) -> void:
	var n := Node3D.new()
	var tin := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.32
	cm.bottom_radius = 0.26
	cm.height = 0.12
	tin.mesh = cm
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.8, 0.8, 0.82)
	tm.metallic = 0.8
	tin.material_override = tm
	n.add_child(tin)
	var cream := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.3
	sm.is_hemisphere = true
	cream.mesh = sm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(1.0, 0.97, 0.9)
	cmat.roughness = 0.5
	cream.material_override = cmat
	cream.position.y = 0.05
	n.add_child(cream)
	var cherry := MeshInstance3D.new()
	var ch := SphereMesh.new()
	ch.radius = 0.06
	ch.height = 0.12
	cherry.mesh = ch
	var chm := StandardMaterial3D.new()
	chm.albedo_color = Color(0.85, 0.05, 0.1)
	chm.roughness = 0.2
	cherry.material_override = chm
	cherry.position.y = 0.2
	n.add_child(cherry)
	add_child(n)
	var f := track.frame(k.progress)
	var lat := (k.global_position - f.origin).dot(f.basis.x)
	_pies.append({"node": n, "owner": k, "s": k.progress + 2.0, "lat": lat, "v": maxf(k.speed, 10.0) + 20.0, "t": 0.0})
	Sfx.play("rocket", 0.5, 1.5)


func _update_pies(dt: float) -> void:
	for pe in _pies.duplicate():
		pe.t += dt
		pe.s += float(pe.v) * dt
		var f := track.frame(pe.s)
		var arc := sin(clampf(pe.t / 0.5, 0.0, 1.0) * PI) * 0.8
		var p := f.origin + f.basis.x * float(pe.lat) + Vector3(0, 0.6 + arc, 0)
		var node: Node3D = pe.node
		node.global_position = p
		node.rotation.y += dt * 8.0
		var victim: Kart = null
		for k in karts:
			if k != pe.owner and k.global_position.distance_to(p - Vector3(0, 0.4, 0)) < 1.5:
				victim = k
		if victim or pe.t > 2.6:
			if victim:
				Sfx.play("splat", 0.9, 1.0)
				Fx.puff(self, p, Color(1.0, 0.96, 0.88), 20, 0.25, 2.0)
				if victim.shield_t > 0.0:
					victim.shield_t = 0.0
				else:
					victim.splat_t = 3.2
					victim.speed *= 0.8
					if victim.pid == "":
						victim.wobble(1.6) # CPU drivers can't see either
					hit.emit(pe.owner, victim, "pie")
			node.queue_free()
			_pies.erase(pe)


func _drop_soap(k: Kart) -> void:
	var n := Node3D.new()
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.22, 0.45)
	bar.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.95, 1.0)
	m.roughness = 0.15
	m.clearcoat_enabled = true
	bar.material_override = m
	bar.position.y = 0.12
	n.add_child(bar)
	# bubbles
	for i in 5:
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.08 + i * 0.015
		sm.height = sm.radius * 2.0
		b.mesh = sm
		var bmt := StandardMaterial3D.new()
		bmt.albedo_color = Color(0.85, 0.95, 1.0, 0.35)
		bmt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmt.roughness = 0.0
		bmt.metallic = 0.5
		b.material_override = bmt
		b.position = Vector3(randf_range(-0.4, 0.4), 0.3 + randf() * 0.2, randf_range(-0.3, 0.3))
		n.add_child(b)
	add_child(n)
	var back := k.global_basis.z
	n.global_position = k.global_position + back * 1.6
	n.rotation.y = k.rotation.y
	_soaps.append({"node": n, "t": 0.0, "owner": k})
	Sfx.play("soap", 0.7, 1.0)


func _update_soaps(dt: float) -> void:
	for so in _soaps.duplicate():
		so.t += dt
		var node: Node3D = so.node
		for i in range(1, node.get_child_count()):
			var b := node.get_child(i) as Node3D
			b.position.y = 0.3 + 0.12 * sin(Time.get_ticks_msec() * 0.004 + i)
		var gone: bool = so.t > 45.0
		for k in karts:
			if (so.t > 0.6 or k != so.owner) and k.global_position.distance_to(node.global_position) < 1.25:
				if k.spin_out():
					hit.emit(so.owner, k, "soap")
				Sfx.play("soap", 0.8, 0.8)
				Fx.puff(self, node.global_position + Vector3(0, 0.3, 0), Color(0.85, 0.97, 1.0), 16, 0.2, 1.5)
				gone = true
				break
		if gone:
			node.queue_free()
			_soaps.erase(so)


func _honk(k: Kart) -> void:
	Sfx.play("honk", 1.0, 1.0)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	ring.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.2, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = k.global_position + Vector3(0, 0.6, 0)
	_rings.append([ring, 0.0])
	for o in karts:
		if o != k and o.global_position.distance_to(k.global_position) < 9.5:
			if o.shield_t > 0.0:
				o.shield_t = 0.0
				continue
			o.wobble(1.3)
			o.speed *= 0.8
			hit.emit(k, o, "honk")
