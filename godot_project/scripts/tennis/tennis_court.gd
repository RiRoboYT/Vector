class_name TennisCourt
extends Node3D
## Grass court in a green, roofed stadium (sunny). Real dimensions (metres):
## 23.77 x 10.97 doubles court, net along z = 0, near baseline at z = +11.885.

const HALF_L := 11.885
const HALF_W_DOUBLES := 5.485
const HALF_W_SINGLES := 4.115
const SERVICE_Z := 6.40
const NET_CENTER := 0.914
const NET_POST := 1.07


static func net_height(x: float) -> float:
	return lerpf(NET_CENTER, NET_POST, clampf(absf(x) / (HALF_W_DOUBLES + 0.9), 0.0, 1.0))


static func in_doubles(p: Vector3) -> bool:
	return absf(p.x) <= HALF_W_DOUBLES + 0.03 and absf(p.z) <= HALF_L + 0.03


## Service box the serve must land in. server_side: +1 near (z > 0) serving to
## the far court; deuce = right-hand court from the server's view.
static func in_service_box(p: Vector3, server_side: int, deuce: bool) -> bool:
	var to_z := -server_side # landing half
	if signf(p.z) != to_z or absf(p.z) > SERVICE_Z + 0.03:
		return false
	# server at +z facing -z: their right is +x; the target box is diagonal
	var box_x := -1.0 if deuce else 1.0
	box_x *= float(server_side)
	return signf(p.x) == box_x and absf(p.x) <= HALF_W_SINGLES + 0.03



const NET_SHADER := """
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_always;
void fragment() {
	vec2 g = abs(fract(UV * vec2(260.0, 26.0)) - 0.5);
	float line = 1.0 - smoothstep(0.32, 0.46, min(g.x, g.y));
	ALBEDO = vec3(0.08, 0.09, 0.1);
	ALPHA = line * 0.85;
	ROUGHNESS = 0.9;
}
"""



## Grass court: mowed stripes across the court, lighter inside the lines,
## worn patches behind the baselines and at the T, fine grain.
const GRASS_COURT := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	// mowing stripes ~1.5 m wide across the court; the far side of each band
	// looks lighter, like real cut grass
	float band = mod(floor((p.y + 120.0) / 1.49), 2.0);
	vec3 dark = vec3(0.17, 0.44, 0.11);
	vec3 light = vec3(0.33, 0.66, 0.19);
	vec3 c = mix(dark, light, band);
	bool inside = abs(p.x) < 5.5 && abs(p.y) < 11.9;
	if (!inside) c *= 0.92;
	// grain and soft clumps
	c *= 0.93 + noise(p * 6.0) * 0.1 + noise(p * 60.0) * 0.05;
	// worn, sandy patches where players stand
	float wear = (1.0 - smoothstep(0.0, 1.9, abs(abs(p.y) - 12.3))) * (1.0 - smoothstep(0.8, 3.6, abs(p.x)));
	wear += (1.0 - smoothstep(0.0, 1.0, length(vec2(p.x, abs(p.y) - 6.4)))) * 0.35;
	wear *= 0.55 + noise(p * 2.5) * 0.9;
	c = mix(c, vec3(0.58, 0.55, 0.36), clamp(wear, 0.0, 1.0) * 0.55);
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
"""

const GREEN := Color("1f7a3a")
const GREEN_DARK := Color("145a2a")
const GREEN_LIGHT := Color("3aa45a")


func _ready() -> void:
	_environment()
	_ground()
	_lines()
	_net()
	_stadium()
	_officials()
	_scenery()


func _environment() -> void:
	var sun := Look.setup(self, "day", 70.0)
	sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(-35), 0)


func _ground() -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240, 240)
	pm.subdivide_width = 4
	pm.subdivide_depth = 4
	g.mesh = pm
	g.material_override = CricketField._shader_mat(GRASS_COURT)
	add_child(g)
	# real grass blades on the lawns outside the stadium ends
	var rx := HALF_W_DOUBLES + 4.6
	var rz := HALF_L + 7.4
	var outside := func(x: float, z: float) -> bool:
		return absf(x) > rx or absf(z) > rz
	for end: float in [-1.0, 1.0]:
		add_child(CricketField.blades_node(Rect2(-rx - 4.0, (rz if end > 0 else -rz - 10.0), rx * 2.0 + 8.0, 10.0), outside))


func _mat(c: Color, rough := 0.7) -> StandardMaterial3D:
	return Character.material(c, rough)


func _block(size: Vector3, pos: Vector3, c: Color, rough := 0.7) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c, rough)
	mi.position = pos
	add_child(mi)
	return mi


## Green walls round the run-off, roofed stands on both long sides with the
## crowd, a smaller stand behind the far baseline, open near end.
func _stadium() -> void:
	var rx := HALF_W_DOUBLES + 4.6
	var rz := HALF_L + 7.4
	# surround wall with white sponsor names
	var k := 0
	for zs: float in [-1.0, 1.0]:
		for i in 4:
			var x := lerpf(-rx, rx, (i + 0.5) / 4.0)
			var xf := Transform3D(Basis(Vector3.UP, PI if zs < 0.0 else 0.0), Vector3(x, 0.55, zs * rz))
			Props.board(self, xf, Vector3(rx * 0.5 - 0.04, 1.1, 0.18), GREEN, "VECTOR SPORTS" if i % 2 == 0 else Props.BRANDS[(k + 1) % Props.BRANDS.size()])
			k += 1
	for xs: float in [-1.0, 1.0]:
		for i in 6:
			var z := lerpf(-rz, rz, (i + 0.5) / 6.0)
			var xf2 := Transform3D(Basis(Vector3.UP, -xs * PI * 0.5), Vector3(xs * rx, 0.55, z))
			Props.board(self, xf2, Vector3(rz / 3.0 - 0.04, 1.1, 0.18), GREEN, "VECTOR SPORTS" if (i + int(xs > 0.0)) % 2 == 0 else Props.BRANDS[(k + 2) % Props.BRANDS.size()])
			k += 1
	# wall caps
	for zs: float in [-1.0, 1.0]:
		_block(Vector3(rx * 2.0 + 0.4, 0.08, 0.3), Vector3(0, 1.14, zs * rz), GREEN_LIGHT, 0.5)
	for xs: float in [-1.0, 1.0]:
		_block(Vector3(0.3, 0.08, rz * 2.0 + 0.4), Vector3(xs * rx, 1.14, 0), GREEN_LIGHT, 0.5)
	# long-side stands with roofs
	for xs: float in [-1.0, 1.0]:
		_stand(xs, rx, rz)
	# small stand behind the far baseline
	_end_stand(rx, rz)


func _stand(xs: float, rx: float, rz: float) -> void:
	var rows := 9
	var depth := 0.9
	var rise := 0.6
	var len := rz * 2.0 + 2.0
	var x0 := xs * (rx + 0.9)
	for row in rows:
		var x := x0 + xs * row * depth
		var y := 1.2 + row * rise
		# step (seat row) and riser
		_block(Vector3(depth, 0.14, len), Vector3(x + xs * depth * 0.5, y, 0), Color("e7ece4") if row % 2 == 0 else Color("d9e0d6"), 0.8)
		_block(Vector3(0.06, rise, len), Vector3(x, y - rise * 0.5, 0), GREEN, 0.7)
	var top_x := x0 + xs * rows * depth
	var top_y := 1.2 + rows * rise
	# back wall and side walls
	_block(Vector3(0.3, top_y + 3.2, len + 0.6), Vector3(top_x + xs * 0.15, (top_y + 3.2) * 0.5, 0), GREEN_DARK, 0.8)
	for zs: float in [-1.0, 1.0]:
		var sw := MeshInstance3D.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var z := zs * (len * 0.5 + 0.15)
		var a := Vector3(x0, 0, z)
		var b := Vector3(top_x, 0, z)
		var c := Vector3(top_x, top_y + 3.2, z)
		var d := Vector3(x0, 1.4, z)
		for v: Vector3 in [a, b, c, a, c, d]:
			st.add_vertex(v)
		st.generate_normals()
		sw.mesh = st.commit()
		var m := _mat(GREEN_DARK, 0.8).duplicate()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		sw.material_override = m
		add_child(sw)
	# roof on slim pillars, sloping towards the court
	var roof := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(rows * depth + 1.6, 0.15, len + 1.0)
	roof.mesh = rm
	roof.material_override = _mat(GREEN_LIGHT, 0.5)
	roof.position = Vector3((x0 + top_x) * 0.5 - xs * 0.4, top_y + 3.0, 0)
	roof.rotation.z = xs * 0.12
	add_child(roof)
	var trim := _block(Vector3(0.12, 0.35, len + 1.0), Vector3(x0 - xs * 1.15, top_y + 2.55, 0), Color("f2f5ef"), 0.5)
	trim.rotation.z = xs * 0.12
	for i in 7:
		var z2 := lerpf(-len * 0.5, len * 0.5, i / 6.0)
		_block(Vector3(0.14, 3.2, 0.14), Vector3(top_x - xs * 0.25, top_y + 1.6, z2), Color("f2f5ef"), 0.5) # pillars at the back
	# crowd: mini toon fans on every row
	var rng := RandomNumberGenerator.new()
	rng.seed = 41 + int(xs)
	var seats: Array[Vector3] = []
	var yaws := PackedFloat32Array()
	for row in rows:
		var x := x0 + xs * (row * depth + depth * 0.55)
		var y := 1.27 + row * rise
		var z := -len * 0.5 + 0.4
		while z < len * 0.5 - 0.4:
			if rng.randf() < 0.86:
				seats.append(Vector3(x, y, z + rng.randf_range(-0.05, 0.05)))
				yaws.append(xs * PI * 0.5)
			z += 0.62
	Crowd.build(self, seats, yaws, 41 + int(xs))


func _end_stand(rx: float, rz: float) -> void:
	var rows := 4
	var z0 := -(rz + 0.9)
	for row in rows:
		var z := z0 - row * 0.9
		var y := 1.2 + row * 0.6
		_block(Vector3(rx * 1.4, 0.14, 0.9), Vector3(0, y, z - 0.45), Color("e7ece4") if row % 2 == 0 else Color("d9e0d6"), 0.8)
		_block(Vector3(rx * 1.4, 0.6, 0.06), Vector3(0, y - 0.3, z), GREEN, 0.7)
	_block(Vector3(rx * 1.4 + 0.4, 4.5, 0.3), Vector3(0, 2.25, z0 - rows * 0.9 - 0.15), GREEN_DARK, 0.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var seats: Array[Vector3] = []
	var yaws := PackedFloat32Array()
	for row in rows:
		var z := z0 - row * 0.9 - 0.5
		var x := -rx * 0.7 + 0.3
		while x < rx * 0.7 - 0.3:
			if rng.randf() < 0.85:
				seats.append(Vector3(x, 1.27 + row * 0.6, z))
				yaws.append(PI)
			x += 0.62
	Crowd.build(self, seats, yaws, 77)
	# scoreboard on the back wall of the end stand
	scoreboard = Props.scoreboard(self, Vector3(rx * 0.95, 4.2, z0 - 1.0), 0.0, Vector2(5.0, 2.2), "VECTOR OPEN", true)


var scoreboard: Label3D


func set_scoreboard(text: String) -> void:
	if scoreboard:
		scoreboard.text = text


## Toon officials: umpire seated high at the net, line judges, ball kids.
func _officials() -> void:
	# umpire's chair
	var cx := -(HALF_W_DOUBLES + 1.9)
	for lx: float in [-0.3, 0.3]:
		for lz: float in [-0.3, 0.3]:
			_block(Vector3(0.07, 1.6, 0.07), Vector3(cx + lx, 0.8, lz), Color("f2f5ef"), 0.5)
	_block(Vector3(0.8, 0.1, 0.8), Vector3(cx, 1.62, 0), GREEN, 0.5)
	_block(Vector3(0.1, 0.7, 0.8), Vector3(cx - 0.38, 1.98, 0), GREEN, 0.5)
	_block(Vector3(0.05, 0.05, 0.9), Vector3(cx + 0.15, 1.3, 0), Color("f2f5ef"), 0.5)
	var ump := _toon(Vector3(cx - 0.05, 1.12, 0), PI * 0.5, Color("f2f2f0"), Color("2b3140"), "Sitting_Idle", 501)
	ump.shadows = true
	# line judges by each sideline near the baselines, and behind the baselines
	var seed := 600
	for zs: float in [-1.0, 1.0]:
		for xs: float in [-1.0, 1.0]:
			_toon(Vector3(xs * (HALF_W_DOUBLES + 3.4), 0, zs * (HALF_L - 1.5)), -xs * PI * 0.5, Color("1f3a5f"), Color("e9e4d6"), "Idle", seed)
			seed += 1
		_toon(Vector3(3.4, 0, zs * (HALF_L + 6.2)), 0.0 if zs > 0.0 else PI, Color("1f3a5f"), Color("e9e4d6"), "Idle", seed)
		seed += 1
	# ball kids crouched at the net posts
	for xs: float in [-1.0, 1.0]:
		var kid := _toon(Vector3(xs * (HALF_W_DOUBLES + 1.4), 0, 0.9 * xs), -xs * PI * 0.5, Color("8d6fd6"), Color(0.2, 0.2, 0.26), "Crouch_Idle", seed, 0.85)
		seed += 1


func _toon(pos: Vector3, yaw: float, shirt: Color, trousers: Color, anim: String, seed: int, sc := 1.0) -> Toon:
	var t := Toon.new()
	t.shirt = shirt
	t.shorts = trousers
	t.trousers = trousers
	t.sleeves = Color(0, 0, 0, 0)
	t.shoes = Color(0.15, 0.15, 0.18)
	t.look_seed = seed
	t.shadows = false
	add_child(t)
	t.position = pos
	t.rotation.y = yaw
	t.scale = Vector3.ONE * sc
	t.ready.connect(func(): t.play(anim, 0.0), CONNECT_ONE_SHOT)
	return t


## Trees, bushes and rolling hills beyond the open ends.
func _scenery() -> void:
	var rz := HALF_L + 7.4
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 40:
		var end := 1.0 if i % 3 != 0 else -1.0
		var x := rng.randf_range(-45, 45)
		var z := end * rng.randf_range(rz + 6.0, rz + 45.0)
		var s := rng.randf_range(1.3, 2.4)
		if rng.randf() < 0.3:
			Nature.pine(self, Vector3(x, 0, z), s * 1.1, i, absf(z) < rz + 22.0)
		else:
			Nature.tree(self, Vector3(x, 0, z), s * 1.25, i, absf(z) < rz + 22.0)
		if i % 3 == 0:
			Nature.bush(self, Vector3(x + 2.5, 0, z - 1.5), s * 0.8, i)
	# trees peeking over the long stands too
	for i in 24:
		var xs := -1.0 if i % 2 == 0 else 1.0
		Nature.tree(self, Vector3(xs * rng.randf_range(24.0, 40.0), 0, rng.randf_range(-30.0, 30.0)), rng.randf_range(1.8, 2.8), i)
	for i in 8:
		var hill := MeshInstance3D.new()
		var hm := SphereMesh.new()
		var r := rng.randf_range(20.0, 34.0)
		hm.radius = r
		hm.height = r * 2.0
		hill.mesh = hm
		hill.material_override = _mat(Color(0.34, 0.58, 0.3).lightened(rng.randf_range(0.0, 0.12)), 1.0)
		hill.position = Vector3(rng.randf_range(-100, 100), -r * 0.68, (-1.0 if i % 2 == 0 else 1.0) * rng.randf_range(75, 110))
		add_child(hill)

func _lines() -> void:
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.97, 0.97, 0.97)
	white.roughness = 0.6
	var w := 0.05
	var y := 0.004
	for side: float in [-1.0, 1.0]:
		_box(Vector3(HALF_W_DOUBLES * 2 + w, 0.002, w * 2), Vector3(0, y, side * HALF_L), white) # baselines
		_box(Vector3(w, 0.002, HALF_L * 2), Vector3(side * HALF_W_DOUBLES, y, 0), white) # doubles sidelines
		_box(Vector3(w, 0.002, HALF_L * 2), Vector3(side * HALF_W_SINGLES, y, 0), white) # singles sidelines
		_box(Vector3(HALF_W_SINGLES * 2, 0.002, w), Vector3(0, y, side * SERVICE_Z), white) # service lines
		_box(Vector3(w, 0.002, 0.2), Vector3(0, y, side * (HALF_L - 0.1)), white) # centre marks
	_box(Vector3(w, 0.002, SERVICE_Z * 2), Vector3(0, y, 0), white) # centre service line


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _net() -> void:
	var span := HALF_W_DOUBLES + 0.914
	# mesh: a strip sagging from post height to the centre
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 40
	for i in seg:
		var x0 := lerpf(-span, span, float(i) / seg)
		var x1 := lerpf(-span, span, float(i + 1) / seg)
		var h0 := net_height(x0)
		var h1 := net_height(x1)
		var u0 := float(i) / seg
		var u1 := float(i + 1) / seg
		var quad := [[Vector3(x0, 0, 0), Vector2(u0, 1)], [Vector3(x1, 0, 0), Vector2(u1, 1)], [Vector3(x1, h1, 0), Vector2(u1, 1.0 - h1)], [Vector3(x0, h0, 0), Vector2(u0, 1.0 - h0)]]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_uv(quad[idx][1])
			st.add_vertex(quad[idx][0])
	st.generate_normals()
	var net := MeshInstance3D.new()
	net.mesh = st.commit()
	net.material_override = CricketField._shader_mat(NET_SHADER)
	add_child(net)
	# white tape along the top
	var tape_mat := StandardMaterial3D.new()
	tape_mat.albedo_color = Color(0.98, 0.98, 0.98)
	for i in seg:
		var x0 := lerpf(-span, span, float(i) / seg)
		var x1 := lerpf(-span, span, float(i + 1) / seg)
		var a := Vector3(x0, net_height(x0), 0)
		var b := Vector3(x1, net_height(x1), 0)
		var t := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(a.distance_to(b) + 0.01, 0.06, 0.02)
		t.mesh = bm
		t.material_override = tape_mat
		t.position = (a + b) * 0.5 - Vector3(0, 0.03, 0)
		t.rotation.z = atan2(b.y - a.y, b.x - a.x)
		add_child(t)
	for side: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.04
		pc.bottom_radius = 0.04
		pc.height = NET_POST
		post.mesh = pc
		post.material_override = CricketField._mat(Color("2f3a46"))
		post.position = Vector3(side * span, NET_POST * 0.5, 0)
		add_child(post)


