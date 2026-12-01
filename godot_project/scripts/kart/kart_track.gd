class_name KartTrack
extends Node3D
## "Neon City" circuit: a night-time street circuit through a realistic city
## (buildings from Quaternius' Downtown City MegaKit, CC0), wet asphalt, neon
## barrier strips, a neon tunnel, an elevated highway with a crest to catch
## air on, S-bends, boost pads and item crates.
##
## The racing line is a closed Curve3D; everything is generated along it.
## Karts drive on the collision surface; `progress()` / `frame()` give
## distance along the lap and the road frame there.

const WIDTH := 13.0 # road
const CURB := 0.9
const WALL_H := 0.9
const LAPS_DEFAULT := 3
const SCALE := 1.35
## Control points (x, y, z) before SCALE; driven in this order.
const POINTS := [
	Vector3(0, 0, 0), Vector3(60, 0, 0), Vector3(120, 0, 2), Vector3(158, 0, -14), Vector3(168, 0, -48),
	Vector3(166, 0.6, -90), Vector3(158, 3.2, -122), Vector3(134, 6.4, -148), Vector3(96, 7.8, -160),
	Vector3(60, 9.4, -164), Vector3(28, 8.0, -162), Vector3(-6, 7.6, -152), Vector3(-34, 5.0, -132),
	Vector3(-52, 2.0, -108), Vector3(-64, 0, -84), Vector3(-48, 0, -64), Vector3(-66, 0, -42),
	Vector3(-74, 0, -14), Vector3(-58, 0, 6), Vector3(-32, 0, 10),
]
const TUNNEL := [0.15, 0.23] # fraction of the lap
const BOOSTS := [[0.105, 0.0], [0.5, -2.8], [0.5, 2.8], [0.86, 0.0]] # [fraction, lateral]
const ITEM_ROWS := [0.075, 0.42, 0.74]

var curve := Curve3D.new()
var length := 1.0
var boost_pads: Array = [] # [offset, lateral, len, width]
var item_spots: Array[Vector3] = []
var start_xf := Transform3D()
var spectators := false

var _rng := RandomNumberGenerator.new()
var _occupied: Array[Rect2] = [] # building footprints (x, z)
var _road_pts := PackedVector2Array() # sampled centreline (x, z) for clearance tests
var _mm := {} # mesh -> Array[Transform3D] for multimesh batching
var _mesh_lib := {} # piece name -> Array[[Mesh, Transform3D]]
var _lamp_lights := 0


func _ready() -> void:
	_rng.seed = 2024
	var t := Time.get_ticks_msec()
	var steps := [_build_curve, func():
		var sun := Look.setup(self, "night", 45.0)
		sun.light_energy = 0.95, _road, _tunnel, _start_gantry, _boost_pads, _ground, _load_city, _buildings, _lamps_and_signs, _flush_multimeshes]
	for i in steps.size():
		(steps[i] as Callable).call()
		if OS.has_environment("VS_DEBUG"):
			print("[track] step %d: %d ms" % [i, Time.get_ticks_msec() - t])
		t = Time.get_ticks_msec()


# ------------------------------------------------------------------ curve

func _build_curve() -> void:
	var pts: Array[Vector3] = []
	for p: Vector3 in POINTS:
		pts.append(Vector3(p.x * SCALE, p.y, p.z * SCALE))
	var n := pts.size()
	for i in n:
		var p0 := pts[(i - 1 + n) % n]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var tan := (p2 - p0) / 6.0 # Catmull-Rom -> Bezier handles
		curve.add_point(p1, -tan, tan)
	curve.add_point(pts[0], -(pts[1] - pts[n - 1]) / 6.0, (pts[1] - pts[n - 1]) / 6.0)
	curve.bake_interval = 0.5
	length = curve.get_baked_length()
	for k in int(length / 4.0):
		var p := curve.sample_baked(k * 4.0)
		_road_pts.append(Vector2(p.x, p.z))
	start_xf = frame(0.0)


## Distance along the lap of the point on the racing line nearest to pos.
func progress(pos: Vector3) -> float:
	return curve.get_closest_offset(pos)


## Road frame at distance s: origin on the centre line, -Z forward, +X right.
func frame(s: float) -> Transform3D:
	s = fposmod(s, length)
	var p := curve.sample_baked(s)
	var a := curve.sample_baked(fposmod(s - 1.5, length))
	var b := curve.sample_baked(fposmod(s + 1.5, length))
	var fwd := (b - a).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd).normalized()
	return Transform3D(Basis(right, up, -fwd), p)


## Signed curvature-ish turn amount ahead (rad per metre, + = left).
func turn_at(s: float, span := 12.0) -> float:
	var f0 := -frame(s).basis.z
	var f1 := -frame(s + span).basis.z
	return f0.signed_angle_to(f1, Vector3.UP) / span


func _in_tunnel(s: float) -> bool:
	var f := s / length
	return f > TUNNEL[0] and f < TUNNEL[1]


# ------------------------------------------------------------------- road

const ROAD_SHADER := """
shader_type spatial;
render_mode diffuse_burley;
uniform float length_m = 1000.0;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// UV.x: 0..1 across the road, UV.y: metres along it
	float n = noise(wp.xz * 0.35) * 0.6 + noise(wp.xz * 2.1) * 0.3 + noise(wp.xz * 9.0) * 0.1;
	vec3 asphalt = vec3(0.16, 0.165, 0.185) * (0.75 + n * 0.5);
	// wet patches: darker and glossier
	float wet = smoothstep(0.45, 0.62, noise(wp.xz * 0.12 + 3.0));
	float rough = mix(0.55, 0.12, wet);
	// lane markings: dashed centre lines, solid edge lines
	float x = UV.x;
	float edge = step(abs(x - 0.06), 0.008) + step(abs(x - 0.94), 0.008);
	float dash = step(fract(UV.y / 9.0), 0.5);
	float lanes = (step(abs(x - 0.36), 0.005) + step(abs(x - 0.64), 0.005)) * dash;
	float paint = clamp(edge + lanes, 0.0, 1.0) * (0.7 + 0.3 * noise(wp.xz * 6.0));
	vec3 col = mix(asphalt, vec3(0.75, 0.75, 0.72), paint * 0.85);
	// start / finish chequers
	float sm = mod(UV.y + 1.5, length_m);
	if (sm < 3.0) {
		vec2 c = floor(vec2(x * 13.0, sm * 1.0) );
		float chk = mod(c.x + c.y, 2.0);
		col = mix(vec3(0.04), vec3(0.85), chk);
		rough = 0.4;
	}
	ALBEDO = col * mix(1.0, 0.7, wet);
	// fake wet reflections of the neon barrier strips near the edges
	float band = step(0.5, fract(UV.y / 60.0));
	vec3 nc = mix(vec3(0.1, 0.9, 1.0), vec3(1.0, 0.15, 0.75), band);
	float near_edge = exp(-x * 30.0) + exp(-(1.0 - x) * 30.0);
	float ripple = 0.5 + 0.5 * noise(vec2(x * 60.0, UV.y * 1.5));
	EMISSION = nc * near_edge * (0.015 + wet * 0.06) * ripple;
	ROUGHNESS = rough;
	SPECULAR = mix(0.45, 0.8, wet);
}
"""

const CURB_SHADER := """
shader_type spatial;
void fragment() {
	float s = step(0.5, fract(UV.y / 2.0));
	ALBEDO = mix(vec3(0.75, 0.06, 0.08), vec3(0.85, 0.85, 0.85), s);
	ROUGHNESS = 0.45;
}
"""

const WALL_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 neon : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 neon2 : source_color = vec3(1.0, 0.15, 0.75);
void fragment() {
	// UV.x 0 = bottom .. 1 = top; UV.y metres along
	float strip = smoothstep(0.80, 0.84, UV.x) * (1.0 - smoothstep(0.93, 0.97, UV.x));
	float band = step(0.5, fract(UV.y / 60.0));
	vec3 nc = mix(neon, neon2, band);
	float panel = step(0.04, fract(UV.y / 4.0)); // panel joints
	vec3 base = mix(vec3(0.05, 0.055, 0.07), vec3(0.11, 0.115, 0.13), panel);
	ALBEDO = mix(base, nc * 0.2, strip);
	EMISSION = nc * strip * 4.5;
	ROUGHNESS = 0.35;
	METALLIC = 0.3;
}
"""


func _road() -> void:
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curb := SurfaceTool.new()
	curb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := SurfaceTool.new() # sidewalks + elevated deck sides
	side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 2.0
	var n := int(ceil(length / step))
	var prev := {}
	for i in n + 1:
		var s := minf(i * step, length) if i < n else length
		var f := frame(s if i < n else 0.0)
		var o := f.origin
		var r := f.basis.x
		var u := f.basis.y
		var hw := WIDTH * 0.5
		var cur := {
			"s": s,
			"rl": o - r * hw, "rr": o + r * hw,
			"cl": o - r * (hw + CURB) + u * 0.06, "cr": o + r * (hw + CURB) + u * 0.06,
			"wl0": o - r * (hw + CURB + 0.05), "wr0": o + r * (hw + CURB + 0.05),
			"wl1": o - r * (hw + CURB + 0.05) + u * WALL_H, "wr1": o + r * (hw + CURB + 0.05) + u * WALL_H,
			"ol0": o - r * (hw + CURB + 0.35) + u * WALL_H, "or0": o + r * (hw + CURB + 0.35) + u * WALL_H,
			"ol1": o - r * (hw + CURB + 0.35), "or1": o + r * (hw + CURB + 0.35),
			"elev": o.y > 0.4,
		}
		if not prev.is_empty():
			var s0: float = prev.s
			# road
			_quad(road, prev.rl, prev.rr, cur.rr, cur.rl, Vector2(0, s0), Vector2(1, s0), Vector2(1, s), Vector2(0, s), 1)
			# curbs
			_quad(curb, prev.cl, prev.rl, cur.rl, cur.cl, Vector2(0, s0), Vector2(1, s0), Vector2(1, s), Vector2(0, s), 1)
			_quad(curb, prev.rr, prev.cr, cur.cr, cur.rr, Vector2(0, s0), Vector2(1, s0), Vector2(1, s), Vector2(0, s), 1)
			# walls (inner face, top, outer face)
			_quad(wall, prev.wl0, prev.wl1, cur.wl1, cur.wl0, Vector2(0, s0), Vector2(1, s0), Vector2(1, s), Vector2(0, s), 2)
			_quad(wall, prev.wr1, prev.wr0, cur.wr0, cur.wr1, Vector2(1, s0), Vector2(0, s0), Vector2(0, s), Vector2(1, s), 2)
			_quad(wall, prev.wl1, prev.ol0, cur.ol0, cur.wl1, Vector2(0.9, s0), Vector2(0.9, s0), Vector2(0.9, s), Vector2(0.9, s))
			_quad(wall, prev.or0, prev.wr1, cur.wr1, cur.or0, Vector2(0.9, s0), Vector2(0.9, s0), Vector2(0.9, s), Vector2(0.9, s))
			_quad(wall, prev.ol0, prev.ol1, cur.ol1, cur.ol0, Vector2(0.5, s0), Vector2(0.0, s0), Vector2(0.0, s), Vector2(0.5, s))
			_quad(wall, prev.or1, prev.or0, cur.or0, cur.or1, Vector2(0.0, s0), Vector2(0.5, s0), Vector2(0.5, s), Vector2(0.0, s))
			# under an elevated section: deck sides and underside down to a beam
			if prev.elev or cur.elev:
				var d := Vector3(0, -0.9, 0)
				_quad(side, prev.ol1, prev.ol1 + d, cur.ol1 + d, cur.ol1, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				_quad(side, prev.or1 + d, prev.or1, cur.or1, cur.or1 + d, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
				_quad(side, prev.or1 + d, cur.or1 + d, cur.ol1 + d, prev.ol1 + d, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		prev = cur
	var road_mat := CricketField._shader_mat(ROAD_SHADER)
	road_mat.set_shader_parameter("length_m", length)
	_add_mesh(road, road_mat, false)
	_add_mesh(curb, CricketField._shader_mat(CURB_SHADER), false)
	_add_mesh(wall, CricketField._shader_mat(WALL_SHADER), true)
	var deck := StandardMaterial3D.new()
	deck.albedo_color = Color(0.32, 0.33, 0.36)
	deck.roughness = 0.85
	_add_mesh(side, deck, true)
	# pillars under the elevated highway
	var pillar := CylinderMesh.new()
	pillar.top_radius = 0.9
	pillar.bottom_radius = 1.0
	pillar.height = 1.0
	var s2 := 0.0
	while s2 < length:
		var f := frame(s2)
		if f.origin.y > 2.0:
			for sd: float in [-1.0, 1.0]:
				var p := f.origin + f.basis.x * sd * (WIDTH * 0.5 - 1.0)
				var xf := Transform3D(Basis().scaled(Vector3(1, p.y - 0.9, 1)), Vector3(p.x, (p.y - 0.9) * 0.5, p.z))
				_batch(pillar, deck, xf)
		s2 += 22.0
	# collision
	var body := StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	var fs := ConcavePolygonShape3D.new()
	fs.backface_collision = true
	fs.set_faces(_floor_faces)
	var cs := CollisionShape3D.new()
	cs.shape = fs
	body.add_child(cs)
	var wbody := StaticBody3D.new()
	wbody.collision_layer = 2 # walls
	add_child(wbody)
	var ws := ConcavePolygonShape3D.new()
	ws.backface_collision = true
	ws.set_faces(_wall_faces)
	var wcs := CollisionShape3D.new()
	wcs.shape = ws
	wbody.add_child(wcs)


var _floor_faces := PackedVector3Array()
var _wall_faces := PackedVector3Array()


## coll: 0 = visual only, 1 = drivable floor, 2 = wall
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, coll := 0) -> void:
	# a-b is the "previous" edge, c-d the next
	for v in [[a, ua], [d, ud], [c, uc], [a, ua], [c, uc], [b, ub]]:
		st.set_uv(v[1])
		st.add_vertex(v[0])
	if coll == 1:
		_floor_faces.append_array(PackedVector3Array([a, d, c, a, c, b]))
	elif coll == 2:
		_wall_faces.append_array(PackedVector3Array([a, d, c, a, c, b]))


func _add_mesh(st: SurfaceTool, m: Material, shadows: bool) -> MeshInstance3D:
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _ground() -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	g.mesh = pm
	var m := CricketField._shader_mat("""
shader_type spatial;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// city blocks: pavement slabs, darker streets every 40 m
	vec2 q = wp.xz / 1.5;
	vec2 f = fract(q);
	float joint = smoothstep(0.0, 0.04, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	vec3 slab = vec3(0.24, 0.24, 0.26) * (0.85 + hash(floor(q)) * 0.25);
	ALBEDO = mix(slab * 0.6, slab, joint);
	ROUGHNESS = 0.7;
}
""")
	g.material_override = m
	g.position.y = -0.03
	add_child(g)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var ws := WorldBoundaryShape3D.new()
	cs.shape = ws
	body.position.y = -0.03
	body.add_child(cs)
	add_child(body)


# ----------------------------------------------------------------- tunnel

func _tunnel() -> void:
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a0: float = TUNNEL[0] * length
	var a1: float = TUNNEL[1] * length
	var segs := 14
	var r := WIDTH * 0.5 + CURB + 0.6
	var prev: Array = []
	var s := a0
	while s <= a1:
		var f := frame(s)
		var ring: Array = []
		for k in segs + 1:
			var ang := PI * float(k) / segs
			ring.append(f.origin + f.basis.x * cos(ang) * r + f.basis.y * (WALL_H + sin(ang) * 5.2))
		if not prev.is_empty():
			for k in segs:
				_quad(shell, ring[k], prev[k], prev[k + 1], ring[k + 1], Vector2(0, 0), Vector2(0, 0), Vector2(1, 1), Vector2(1, 1))
		prev = ring
		s += 2.0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.08, 0.085, 0.1)
	m.roughness = 0.4
	m.metallic = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh(shell, m, true)
	# glowing rings, alternating colours
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = r - 0.12
	ring_mesh.outer_radius = r
	ring_mesh.rings = 48
	var cols := [Color(0.1, 0.9, 1.0), Color(1.0, 0.2, 0.8), Color(0.6, 0.3, 1.0)]
	var k2 := 0
	s = a0 + 4.0
	while s < a1 - 2.0:
		var f := frame(s)
		var mi := MeshInstance3D.new()
		mi.mesh = ring_mesh
		var em := StandardMaterial3D.new()
		em.albedo_color = Color.BLACK
		em.emission_enabled = true
		em.emission = cols[k2 % 3]
		em.emission_energy_multiplier = 4.0
		mi.material_override = em
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(f.basis * Basis(Vector3.RIGHT, PI * 0.5), f.origin + f.basis.y * WALL_H)
		mi.scale = Vector3(1, 1, 5.2 / r)
		add_child(mi)
		if k2 % 3 == 0 and _lamp_lights < 40:
			var l := OmniLight3D.new()
			l.light_color = cols[k2 % 3]
			l.light_energy = 2.5
			l.omni_range = 12.0
			l.position = f.origin + f.basis.y * 4.5
			add_child(l)
			_lamp_lights += 1
		k2 += 1
		s += 7.0


# ------------------------------------------------------------- start line

func _start_gantry() -> void:
	var f := frame(1.5)
	var root := Node3D.new()
	root.transform = f
	add_child(root)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.15, 0.16, 0.18)
	steel.metallic = 0.8
	steel.roughness = 0.35
	for sd: float in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 7.0, 0.6)
		leg.mesh = bm
		leg.material_override = steel
		leg.position = Vector3(sd * (WIDTH * 0.5 + CURB + 0.8), 3.5, 0)
		root.add_child(leg)
	var beam := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(WIDTH + 2 * CURB + 2.2, 1.6, 0.6)
	beam.mesh = bb
	beam.material_override = steel
	beam.position = Vector3(0, 7.4, 0)
	root.add_child(beam)
	var sign := Props.neon(root, "NEON CITY GRAND PRIX", Vector3(0, 7.45, 0.32), 0.0, Color(0.2, 0.95, 1.0), 0.016)
	sign.modulate = Color(0.4, 1.6, 2.2)
	var back := Props.neon(root, "NEON CITY GRAND PRIX", Vector3(0, 7.45, -0.32), PI, Color(1.0, 0.3, 0.85), 0.016)
	back.modulate = Color(2.2, 0.6, 1.8)


# ------------------------------------------------------------------ boosts

const BOOST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add;
void fragment() {
	// animated chevrons pointing forward (UV.y = 0 front .. 1 back)
	float v = fract(UV.y * 3.0 + TIME * 2.4);
	float chev = step(abs(UV.x - 0.5) * 0.9 + 0.2, v) * (1.0 - step(abs(UV.x - 0.5) * 0.9 + 0.48, v));
	float frame_ = step(UV.x, 0.05) + step(0.95, UV.x) + step(UV.y, 0.03) + step(0.97, UV.y);
	ALBEDO = vec3(1.0, 0.55, 0.1) * (chev * 1.6 + frame_ * 0.8 + 0.08);
}
"""


func _boost_pads() -> void:
	var mat := CricketField._shader_mat(BOOST_SHADER)
	for b: Array in BOOSTS:
		var s: float = b[0] * length
		var lat: float = b[1]
		var f := frame(s)
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(3.2, 5.0)
		mi.mesh = q
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(f.basis * Basis(Vector3.RIGHT, -PI * 0.5), f.origin + f.basis.x * lat + f.basis.y * 0.03)
		add_child(mi)
		boost_pads.append([s, lat, 5.0, 3.2])
	for fr: float in ITEM_ROWS:
		var s2: float = fr * length
		var f2 := frame(s2)
		for k in 5:
			item_spots.append(f2.origin + f2.basis.x * (k - 2) * 2.6 + f2.basis.y * 0.9)


## Is a kart at distance s and lateral offset lat on a boost pad?
func on_boost(s: float, lat: float) -> bool:
	for b in boost_pads:
		var ds := fposmod(s - float(b[0]) + length * 0.5, length) - length * 0.5
		if absf(ds) < float(b[2]) * 0.5 and absf(lat - float(b[1])) < float(b[3]) * 0.5:
			return true
	return false


# --------------------------------------------------------------- the city

func _load_city() -> void:
	var scene: PackedScene = load("res://assets/city/city_kit.glb")
	var kit := scene.instantiate()
	for piece in kit.get_children():
		var list: Array = []
		for mi: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
			var xf := Transform3D()
			var n: Node = mi
			while n != piece and n != null:
				if n is Node3D:
					xf = (n as Node3D).transform * xf
				n = n.get_parent()
			list.append([mi.mesh, xf])
		_mesh_lib[str(piece.name)] = list
	kit.free()
	_night_windows()


const WINDOW_SHADER := """
shader_type spatial;
uniform sampler2D interior : source_color, filter_linear_mipmap;
varying vec3 wp;
float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// every 2 m x 3 m window is its own office: lit warm, lit cool or dark
	vec3 cell = floor(vec3(wp.x / 2.0, wp.y / 3.0, wp.z / 2.0) + 0.001);
	float h = hash(cell);
	float lit = step(0.45, h);
	vec3 tint = mix(vec3(1.0, 0.78, 0.52), vec3(0.72, 0.86, 1.0), step(0.72, hash(cell + 3.1)));
	vec3 tex = texture(interior, UV).rgb;
	ALBEDO = tex * 0.12;
	EMISSION = tex * tint * lit * (0.35 + h * 0.55);
	ROUGHNESS = 0.6;
}
"""


## Lit windows at night: each window lit or dark at random.
func _night_windows() -> void:
	var seen := {}
	var sh := Shader.new()
	sh.code = WINDOW_SHADER
	var win_mats := {}
	for key in _mesh_lib:
		for e in _mesh_lib[key]:
			var mesh: Mesh = e[0]
			for si in mesh.get_surface_count():
				var m := mesh.surface_get_material(si)
				if m is StandardMaterial3D and (m as StandardMaterial3D).resource_name.begins_with("MI_FakeInterior"):
					if not win_mats.has(m):
						var wm := ShaderMaterial.new()
						wm.shader = sh
						wm.set_shader_parameter("interior", (m as StandardMaterial3D).albedo_texture)
						win_mats[m] = wm
					(mesh as ArrayMesh).surface_set_material(si, win_mats[m])
					continue
				if m is StandardMaterial3D and not seen.has(m):
					seen[m] = true
					var sm := m as StandardMaterial3D
					var nm := sm.resource_name
					if nm.begins_with("MI_FakeInterior"):
						sm.emission_enabled = true
						sm.emission_texture = sm.albedo_texture
						# warm, cool and dark offices so facades are not uniformly lit
						var tints := {"1": Color(1.0, 0.82, 0.58), "2": Color(0.7, 0.85, 1.0), "3": Color(0.05, 0.05, 0.07), "4": Color(1.0, 0.7, 0.45)}
						sm.emission = tints.get(nm.right(1), Color(1.0, 0.85, 0.62))
						sm.emission_energy_multiplier = 0.55
					elif nm == "MI_Glass":
						sm.albedo_color = Color(0.03, 0.035, 0.05, 0.45)
						sm.roughness = 0.05
						sm.metallic = 0.6


var _piece_keys := {}


## Kit pieces come out of Blender with "_001"-style suffixes: match by prefix.
func _piece(piece: String) -> Array:
	if not _piece_keys.has(piece):
		var best := ""
		for k: String in _mesh_lib:
			if (k == piece or k.begins_with(piece + "_")) and (best == "" or k.length() < best.length()):
				best = k
		_piece_keys[piece] = best
	return _mesh_lib.get(_piece_keys[piece], [])


func _place_piece(piece: String, xf: Transform3D) -> void:
	for e in _piece(piece):
		_batch(e[0], null, xf * (e[1] as Transform3D))


func _batch(mesh: Mesh, mat: Material, xf: Transform3D) -> void:
	var key := [mesh, mat]
	var k2 := str(mesh.get_instance_id()) + "_" + (str(mat.get_instance_id()) if mat else "")
	if not _mm.has(k2):
		_mm[k2] = [mesh, mat, []]
	(_mm[k2][2] as Array).append(xf)


func _flush_multimeshes() -> void:
	for k in _mm:
		var e: Array = _mm[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = e[0]
		var xfs: Array = e[2]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if e[1]:
			mmi.material_override = e[1]
		add_child(mmi)
	_mm.clear()


## Clear of the road? (2D distance from a point to the sampled centre line)
func _road_clearance(p: Vector2) -> float:
	var best := INF
	for q in _road_pts:
		best = minf(best, p.distance_squared_to(q))
	return sqrt(best)


func _rect_clear(r: Rect2, margin: float) -> bool:
	for o in _occupied:
		if o.grow(margin).intersects(r):
			return false
	# all corners and the centre must be clear of the road
	var need := WIDTH * 0.5 + CURB + 3.5
	for p: Vector2 in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), r.get_center()]:
		if _road_clearance(p) < need:
			return false
	return true


func _buildings() -> void:
	# walk along both sides of the road, then fill the blocks further out
	var s := 0.0
	while s < length:
		var f := frame(s)
		if f.origin.y < 1.0 or true:
			for sd: float in [-1.0, 1.0]:
				_try_building(f, sd, WIDTH * 0.5 + CURB + 5.0)
		s += 9.0
	for i in 260:
		var p := Vector2(_rng.randf_range(-170, 300), _rng.randf_range(-300, 90))
		var yaw := snappedf(_rng.randf_range(-PI, PI), PI * 0.5)
		_try_at(p, yaw)


func _try_building(f: Transform3D, sd: float, dist: float) -> void:
	var w := _rng.randi_range(4, 7) * 2.0 # facade width (2 m modules)
	var d := _rng.randi_range(3, 6) * 2.0
	var c := f.origin + f.basis.x * sd * (dist + d * 0.5)
	# face the road: building's front (+Z) points back at the road
	var yaw := atan2(-f.basis.x.x * sd, -f.basis.x.z * sd)
	yaw = snappedf(yaw, PI * 0.5) if _rng.randf() < 0.3 else yaw
	_try_at(Vector2(c.x, c.z), yaw, w, d)


func _try_at(p: Vector2, yaw: float, w := -1.0, d := -1.0) -> void:
	var kind := _rng.randi() % 5
	if kind < 3 and w < 0.0 or (kind < 2):
		# ready-made buildings
		var names := ["Building_Large_2", "Building_Medium_2_001", "Building_Small_1"]
		var sizes := [Vector2(21, 17), Vector2(15, 13), Vector2(13, 15)]
		var k := _rng.randi() % 3
		var sz: Vector2 = sizes[k]
		var ext := Vector2(absf(cos(yaw)) * sz.x + absf(sin(yaw)) * sz.y, absf(sin(yaw)) * sz.x + absf(cos(yaw)) * sz.y)
		var r := Rect2(p - ext * 0.5, ext)
		if not _rect_clear(r, 1.0):
			return
		_occupied.append(r)
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, -0.02, p.y))
		# kit buildings are modelled facing -Z with their origin at the front
		xf = xf * Transform3D(Basis(), Vector3(0, 0, sz.y * 0.5 - 1.0))
		_place_piece(names[k], xf)
		return
	if w < 0.0:
		w = _rng.randi_range(4, 7) * 2.0
		d = _rng.randi_range(3, 6) * 2.0
	var ext2 := Vector2(absf(cos(yaw)) * w + absf(sin(yaw)) * d, absf(sin(yaw)) * w + absf(cos(yaw)) * d)
	var r2 := Rect2(p - ext2 * 0.5, ext2)
	if not _rect_clear(r2, 1.0):
		return
	_occupied.append(r2)
	_tower(Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, -0.02, p.y)), w, d, _rng.randi_range(4, 12), _rng.randf() < 0.55)


## A procedural block from 2 m x 3 m facade modules: shop floor, window
## floors, cornice, flat roof with AC units.
func _tower(xf: Transform3D, w: float, d: float, floors: int, glass: bool) -> void:
	var ground := "Metal_FirstFloor_Window" if glass else "Trim_FirstFloor_Window_001"
	var ground_wall := "Metal_FirstFloor_Wall" if glass else "Trim_FirstFloor_Wall"
	var win := "Metal_FullWindow" if glass else "Brick_Window_Square_Single"
	var plain := "Metal_Plain_3" if glass else "Brick_Plain_3"
	var top := "Cornice_Metal_Center" if glass else "Cornice_Brick_Center"
	var corner := "Metal_Column_Center" if glass else "Brick_CornerColumn_Center"
	var sides := [[Vector3(0, 0, d * 0.5), 0.0, w], [Vector3(w * 0.5, 0, 0), PI * 0.5, d], [Vector3(0, 0, -d * 0.5), PI, w], [Vector3(-w * 0.5, 0, 0), -PI * 0.5, d]]
	for sd: Array in sides:
		var n := int(round(float(sd[2]) / 2.0))
		var face := Transform3D(Basis(Vector3.UP, sd[1]), sd[0])
		for i in n:
			var x := -float(sd[2]) * 0.5 + 1.0 + i * 2.0
			for fl in floors:
				var piece := win
				if fl == 0:
					piece = ground if (i % 3 != 2) else ground_wall
				elif _rng.randf() < 0.18:
					piece = plain
				_place_piece(piece, xf * face * Transform3D(Basis(), Vector3(x, fl * 3.0, 0)))
			_place_piece(top, xf * face * Transform3D(Basis(), Vector3(x, floors * 3.0, 0)))
	if not glass:
		for c: Vector3 in [Vector3(w, 0, d), Vector3(-w, 0, d), Vector3(w, 0, -d), Vector3(-w, 0, -d)]:
			for fl in floors:
				_place_piece(corner, xf * Transform3D(Basis(Vector3.UP, atan2(c.x, c.z) + PI * 0.75), c * 0.5 + Vector3(0, fl * 3.0, 0)))
	# roof: dark slab + AC units
	var roof := BoxMesh.new()
	roof.size = Vector3(w, 0.3, d)
	_batch(roof, _roof_mat(), xf * Transform3D(Basis(), Vector3(0, floors * 3.0 + 0.1, 0)))
	for k in _rng.randi_range(1, 3):
		_place_piece("Prop_ACUnit", xf * Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(_rng.randf_range(-w, w) * 0.3, floors * 3.0 + 0.25, _rng.randf_range(-d, d) * 0.3)))
	# rooftop billboard / neon on some
	if _rng.randf() < 0.35:
		_billboard(xf * Transform3D(Basis(), Vector3(0, floors * 3.0 + 0.25, 0)), w)


static var _roof_m: StandardMaterial3D


static func _roof_mat() -> StandardMaterial3D:
	if _roof_m == null:
		_roof_m = StandardMaterial3D.new()
		_roof_m.albedo_color = Color(0.12, 0.12, 0.13)
		_roof_m.roughness = 0.9
	return _roof_m


const WORDS := ["NOODLES", "ARCADE", "HOTEL", "24H", "KARAOKE", "RAMEN", "DINER", "CINEMA", "PIZZA", "VECTOR", "BOWL", "SUSHI", "TURBO", "NEON", "CAFE", "GARAGE"]
const NEONS := [Color(0.1, 0.95, 1.0), Color(1.0, 0.25, 0.8), Color(1.0, 0.8, 0.15), Color(0.55, 0.35, 1.0), Color(0.3, 1.0, 0.45), Color(1.0, 0.35, 0.2)]


func _billboard(xf: Transform3D, w: float) -> void:
	var col: Color = NEONS[_rng.randi() % NEONS.size()]
	var word: String = WORDS[_rng.randi() % WORDS.size()]
	var root := Node3D.new()
	root.transform = xf * Transform3D(Basis(), Vector3(0, 2.2, 0))
	add_child(root)
	var l := Props.label(word, 220, col, Color(0, 0, 0, 0))
	l.pixel_size = 0.012 * clampf(w / 10.0, 0.7, 1.4)
	l.modulate = Color(col.r * 2.2, col.g * 2.2, col.b * 2.2)
	l.double_sided = true
	l.shaded = false
	root.add_child(l)


# ------------------------------------------------------------ lamps & signs

func _lamps_and_signs() -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.07
	pole.bottom_radius = 0.1
	pole.height = 6.5
	var pole_m := StandardMaterial3D.new()
	pole_m.albedo_color = Color(0.12, 0.13, 0.15)
	pole_m.metallic = 0.7
	pole_m.roughness = 0.4
	var head := BoxMesh.new()
	head.size = Vector3(0.35, 0.12, 1.4)
	var head_m := StandardMaterial3D.new()
	head_m.albedo_color = Color(0.1, 0.1, 0.1)
	head_m.emission_enabled = true
	head_m.emission = Color(1.0, 0.86, 0.62)
	head_m.emission_energy_multiplier = 6.0
	var s := 10.0
	var k := 0
	while s < length:
		var f := frame(s)
		if not _in_tunnel(s):
			var sd := 1.0 if k % 2 == 0 else -1.0
			var base := f.origin + f.basis.x * sd * (WIDTH * 0.5 + CURB + 0.7)
			_batch(pole, pole_m, Transform3D(Basis(), base + Vector3(0, 3.25, 0)))
			var arm := base + Vector3(0, 6.4, 0) - f.basis.x * sd * 0.7
			_batch(head, head_m, Transform3D(Basis.looking_at(f.basis.x * sd, Vector3.UP), arm))
			if _lamp_lights < 80 and (Look.get_quality() >= Look.MEDIUM or k % 2 == 0):
				var l := SpotLight3D.new() # a pool of warm light on the road
				l.light_color = Color(1.0, 0.82, 0.6)
				l.light_energy = 8.0
				l.spot_range = 14.0
				l.spot_angle = 55.0
				l.spot_attenuation = 0.8
				l.position = arm + Vector3(0, -0.3, 0)
				l.rotation = Vector3(-PI * 0.5, 0, 0)
				add_child(l)
				_lamp_lights += 1
			# a neon sign on a building facade every few lamps
			if k % 3 == 1:
				var col: Color = NEONS[_rng.randi() % NEONS.size()]
				var word: String = WORDS[_rng.randi() % WORDS.size()]
				var sp := f.origin + f.basis.x * -sd * (WIDTH * 0.5 + CURB + 5.3) + Vector3(0, _rng.randf_range(4.0, 7.5), 0)
				var lab := Props.label(word, 160, col, Color(0, 0, 0, 0))
				lab.pixel_size = 0.009
				lab.modulate = Color(col.r * 2.4, col.g * 2.4, col.b * 2.4)
				lab.shaded = false
				lab.double_sided = true
				lab.position = sp
				lab.rotation.y = atan2(f.basis.x.x * sd, f.basis.x.z * sd)
				add_child(lab)
		s += 20.0
		k += 1
