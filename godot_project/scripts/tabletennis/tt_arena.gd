class_name TTArena
extends Node3D
## Indoor table tennis arena: regulation table (2.74 x 1.525 m, 76 cm high,
## 15.25 cm net), red sports floor inside low barrier boards, spotlit court,
## stands with a crowd on both sides, an umpire's table and a scoreboard.

const FLOOR_HALF := Vector2(5.0, 7.0) # playing area inside the barriers (x, z)

var scoreboard: Label3D


func _ready() -> void:
	var key := Look.setup(self, "arena", 25.0)
	key.light_energy = 0.9
	_floor()
	_table()
	_barriers()
	_lights()
	_stands()
	_officials()


func _mat(c: Color, rough := 0.6) -> StandardMaterial3D:
	return Character.material(c, rough)


func _box(size: Vector3, pos: Vector3, c: Color, rough := 0.6) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c, rough)
	mi.position = pos
	add_child(mi)
	return mi


func _floor() -> void:
	# hall floor (dark) and the red sports floor inside the barriers
	var hall := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	hall.mesh = pm
	hall.material_override = _mat(Color("1f2430"), 0.9)
	add_child(hall)
	var court := MeshInstance3D.new()
	var cm := PlaneMesh.new()
	cm.size = FLOOR_HALF * 2.0
	court.mesh = cm
	court.material_override = CricketField._shader_mat("""
shader_type spatial;
render_mode specular_schlick_ggx;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// sports vinyl: deep red with a fine grain and soft polish
	float g = hash(floor(wp.xz * 140.0)) * 0.06;
	ALBEDO = vec3(0.42, 0.08, 0.08) * (0.96 + g);
	ROUGHNESS = 0.45;
	SPECULAR = 0.35;
}
""")
	court.position.y = 0.002
	add_child(court)


func _table() -> void:
	var y := TTBall.TABLE_Y
	# top: blue with white edges and centre line
	_box(Vector3(TTBall.HALF_W * 2.0, 0.025, TTBall.HALF_L * 2.0), Vector3(0, y - 0.0125, 0), Color("1d4f9c"), 0.35)
	var white := Color(0.97, 0.97, 0.97)
	for xs: float in [-1.0, 1.0]:
		_box(Vector3(0.02, 0.026, TTBall.HALF_L * 2.0), Vector3(xs * (TTBall.HALF_W - 0.01), y - 0.0125, 0), white, 0.4)
	for zs: float in [-1.0, 1.0]:
		_box(Vector3(TTBall.HALF_W * 2.0, 0.026, 0.02), Vector3(0, y - 0.0125, zs * (TTBall.HALF_L - 0.01)), white, 0.4)
	_box(Vector3(0.003, 0.026, TTBall.HALF_L * 2.0), Vector3(0, y - 0.0124, 0), white, 0.4)
	# apron, legs and undercarriage
	_box(Vector3(TTBall.HALF_W * 2.0 - 0.06, 0.06, TTBall.HALF_L * 2.0 - 0.06), Vector3(0, y - 0.055, 0), Color("163d78"), 0.5)
	for xs: float in [-1.0, 1.0]:
		for zs: float in [-1.0, 1.0]:
			_box(Vector3(0.05, y - 0.08, 0.05), Vector3(xs * (TTBall.HALF_W - 0.15), (y - 0.08) * 0.5, zs * (TTBall.HALF_L - 0.3)), Color("2b2f36"), 0.4)
	_box(Vector3(0.05, 0.05, TTBall.HALF_L * 2.0 - 0.6), Vector3(0, 0.3, 0), Color("2b2f36"), 0.4)
	# net with posts
	var net := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(TTBall.NET_HALF_W * 2.0, TTBall.NET_H)
	net.mesh = q
	net.material_override = CricketField._shader_mat("""
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_always;
void fragment() {
	vec2 g = abs(fract(UV * vec2(120.0, 10.0)) - 0.5);
	float line = 1.0 - smoothstep(0.3, 0.46, min(g.x, g.y));
	float top = step(0.9, 1.0 - UV.y);
	ALBEDO = mix(vec3(0.05, 0.06, 0.1), vec3(1.0), top);
	ALPHA = max(line * 0.85, top);
}
""")
	net.position = Vector3(0, y + TTBall.NET_H * 0.5, 0)
	add_child(net)
	for xs: float in [-1.0, 1.0]:
		_box(Vector3(0.025, TTBall.NET_H + 0.03, 0.04), Vector3(xs * TTBall.NET_HALF_W, y + TTBall.NET_H * 0.5, 0), Color("2b2f36"), 0.3)


func _barriers() -> void:
	# low dark-blue surround boards with sponsor names facing the court
	var hx := FLOOR_HALF.x
	var hz := FLOOR_HALF.y
	var k := 0
	for zs: float in [-1.0, 1.0]:
		for i in 4:
			var x := lerpf(-hx, hx, (i + 0.5) / 4.0)
			var xf := Transform3D(Basis(Vector3.UP, PI if zs < 0.0 else 0.0), Vector3(x, 0.38, zs * hz))
			Props.board(self, xf, Vector3(hx * 0.5 - 0.06, 0.72, 0.05), Color("13306b"), Props.BRANDS[k % Props.BRANDS.size()])
			k += 1
	for xs: float in [-1.0, 1.0]:
		for i in 5:
			var z := lerpf(-hz, hz, (i + 0.5) / 5.0)
			var xf2 := Transform3D(Basis(Vector3.UP, -xs * PI * 0.5), Vector3(xs * hx, 0.38, z))
			Props.board(self, xf2, Vector3(hz * 0.4 - 0.06, 0.72, 0.05), Color("13306b"), Props.BRANDS[k % Props.BRANDS.size()])
			k += 1


func _lights() -> void:
	# a bank of spotlights over the table, the rest of the hall dimmer
	for xs: float in [-1.0, 1.0]:
		for zs: float in [-1.0, 1.0]:
			var sp := SpotLight3D.new()
			sp.light_energy = 3.2
			sp.spot_range = 14.0
			sp.spot_angle = 34.0
			sp.light_color = Color(1.0, 0.97, 0.9)
			sp.shadow_enabled = Look.get_quality() >= Look.MEDIUM and xs < 0.0 and zs < 0.0
			sp.position = Vector3(xs * 2.5, 8.0, zs * 3.0)
			add_child(sp)
			sp.look_at(Vector3(xs * 0.3, 0, zs * 0.6), Vector3.UP)
	# ceiling rig: glowing light boxes
	for xs: float in [-1.0, 1.0]:
		var lb := _box(Vector3(0.6, 0.15, 7.0), Vector3(xs * 2.5, 8.2, 0), Color.WHITE, 0.5)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color.WHITE
		m.emission_enabled = true
		m.emission = Color(1.0, 0.97, 0.9)
		m.emission_energy_multiplier = 2.5
		lb.material_override = m


func _stands() -> void:
	# tiered seating along both long sides, dark so the court pops
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var seats: Array[Vector3] = []
	var yaws := PackedFloat32Array()
	for xs: float in [-1.0, 1.0]:
		for row in 8:
			var x := xs * (FLOOR_HALF.x + 1.6 + row * 0.95)
			var y := 0.45 + row * 0.55
			_box(Vector3(0.95, 0.12, FLOOR_HALF.y * 2.0 + 2.0), Vector3(x, y - 0.06, 0), Color("20263a") if row % 2 == 0 else Color("2c3450"), 0.8)
			_box(Vector3(0.05, 0.55, FLOOR_HALF.y * 2.0 + 2.0), Vector3(x - xs * 0.47, y - 0.33, 0), Color("161a28"), 0.9)
			var z := -FLOOR_HALF.y - 0.5
			while z < FLOOR_HALF.y + 0.5:
				if rng.randf() < 0.85:
					seats.append(Vector3(x, y, z + rng.randf_range(-0.05, 0.05)))
					yaws.append(xs * PI * 0.5)
				z += 0.6
	Crowd.build(self, seats, yaws, 77)
	# end walls with a big logo banner
	for zs: float in [-1.0, 1.0]:
		var wall := _box(Vector3(30, 9, 0.3), Vector3(0, 4.5, zs * (FLOOR_HALF.y + 4.0)), Color("141a2a"), 0.9)
		var banner := Props.label("VECTOR TABLE TENNIS OPEN", 128, Color("31b8e8"))
		banner.pixel_size = 0.009
		banner.position = Vector3(0, 4.6, zs * (FLOOR_HALF.y + 3.8))
		banner.rotation.y = PI if zs > 0.0 else 0.0
		add_child(banner)


func _officials() -> void:
	# umpire's table at the side of the net
	var x := FLOOR_HALF.x - 1.2
	_box(Vector3(0.6, 0.75, 0.9), Vector3(x, 0.375, 0), Color("e9edf1"), 0.5)
	var ump := Character.new()
	ump.outfit = "umpire"
	ump.shirt = Color("1f3a5f")
	ump.pants = Color("2b2f36")
	ump.look_seed = 555
	ump.hand_targets = true
	ump.shadows = false
	add_child(ump)
	ump.position = Vector3(x + 0.55, 0, 0)
	ump.rotation.y = PI * 0.5
	ump.crouch = 0.25
	ump.hand_r_world = Vector3(x + 0.15, 0.82, 0.15)
	ump.hand_l_world = Vector3(x + 0.15, 0.82, -0.15)
	# scoreboard standing beside the umpire, facing the near camera
	scoreboard = Props.scoreboard(self, Vector3(2.8, 2.0, -FLOOR_HALF.y - 0.8), 0.0, Vector2(2.6, 1.3), "VECTOR TT OPEN")


func set_scoreboard(text: String) -> void:
	if scoreboard:
		scoreboard.text = text
