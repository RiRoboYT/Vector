class_name TTArena
extends Node3D
## Table tennis in a sunny park: a concrete outdoor table with a steel net on
## a paved pad, lawns, paths, trees, bushes, flowers, benches with a few toon
## locals watching, and a small chalkboard scoreboard. Table: regulation size
## (2.74 x 1.525 m, 76 cm high, 15.25 cm net) so the ball physics are real.

var scoreboard: Label3D


func _ready() -> void:
	var sun := Look.setup(self, "day", 30.0)
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-28), 0)
	_ground()
	_table()
	_park()
	_watchers()


func _mat(c: Color, rough := 0.7) -> StandardMaterial3D:
	return Character.material(c, rough)


func _box(size: Vector3, pos: Vector3, c: Color, rough := 0.7) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c, rough)
	mi.position = pos
	add_child(mi)
	return mi


const PAVING := """
shader_type spatial;
render_mode diffuse_lambert_wrap;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// warm stone slabs with darker joints and a little variation per slab
	vec2 q = wp.xz / 0.9;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float joint = smoothstep(0.0, 0.03, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	vec3 c = vec3(0.78, 0.74, 0.67) * (0.9 + hash(cell) * 0.14);
	c *= 0.95 + hash(floor(wp.xz * 40.0)) * 0.06;
	ALBEDO = mix(c * 0.7, c, joint);
	ROUGHNESS = 0.9;
}
"""


func _ground() -> void:
	# lawn everywhere, with real grass blades round the paved pad
	var lawn := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	lawn.mesh = pm
	lawn.material_override = CricketField._shader_mat(CricketField.GRASS_SHADER)
	lawn.position.y = -0.01
	add_child(lawn)
	# paved pad under the table
	var pad := MeshInstance3D.new()
	var pp := PlaneMesh.new()
	pp.size = Vector2(6.5, 10.0)
	pad.mesh = pp
	pad.material_override = CricketField._shader_mat(PAVING)
	pad.position.y = 0.004
	add_child(pad)
	# a curving gravel path past the pad
	for i in 18:
		var t := float(i) / 17.0
		var p := Vector3(-14.0 + t * 28.0, 0.006, -7.5 + sin(t * 3.0) * 2.5)
		var seg := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.2
		cm.bottom_radius = 1.2
		cm.height = 0.01
		seg.mesh = cm
		seg.material_override = _mat(Color(0.82, 0.76, 0.62), 0.95)
		seg.position = p
		add_child(seg)
	var keep := func(x: float, z: float) -> bool:
		return absf(x) > 3.4 or absf(z) > 5.2
	add_child(CricketField.blades_node(Rect2(-9, -9, 18, 18), keep))


func _table() -> void:
	var y := TTBall.TABLE_Y
	# thick concrete top in park green, white edge lines and centre line
	_box(Vector3(TTBall.HALF_W * 2.0, 0.06, TTBall.HALF_L * 2.0), Vector3(0, y - 0.03, 0), Color("2f6b4f"), 0.55)
	var white := Color(0.96, 0.96, 0.95)
	# painted lines: thin strips just above the top (no flicker)
	for xs: float in [-1.0, 1.0]:
		_box(Vector3(0.02, 0.003, TTBall.HALF_L * 2.0), Vector3(xs * (TTBall.HALF_W - 0.01), y + 0.0015, 0), white, 0.6)
	for zs: float in [-1.0, 1.0]:
		_box(Vector3(TTBall.HALF_W * 2.0, 0.003, 0.02), Vector3(0, y + 0.0015, zs * (TTBall.HALF_L - 0.01)), white, 0.6)
	_box(Vector3(0.004, 0.003, TTBall.HALF_L * 2.0), Vector3(0, y + 0.0015, 0), white, 0.6)
	# two concrete pedestals
	for zs: float in [-1.0, 1.0]:
		_box(Vector3(1.1, y - 0.06, 0.22), Vector3(0, (y - 0.06) * 0.5, zs * 0.75), Color("9a9a94"), 0.95)
		_box(Vector3(1.3, 0.06, 0.4), Vector3(0, 0.03, zs * 0.75), Color("8c8c86"), 0.95)
	# steel plate net with round holes, on posts
	var net := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(TTBall.NET_HALF_W * 2.0, TTBall.NET_H)
	net.mesh = q
	net.material_override = CricketField._shader_mat("""
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_always;
void fragment() {
	vec2 g = fract(UV * vec2(70.0, 6.0)) - 0.5;
	float hole = 1.0 - smoothstep(0.26, 0.32, length(g * vec2(1.0, 0.85)));
	float frame = step(0.9, 1.0 - UV.y) + step(0.95, UV.y);
	ALBEDO = vec3(0.55, 0.58, 0.6);
	METALLIC = 0.7;
	ROUGHNESS = 0.4;
	ALPHA = max(1.0 - hole * 0.85, frame);
}
""")
	net.position = Vector3(0, y + TTBall.NET_H * 0.5, 0)
	add_child(net)
	for xs: float in [-1.0, 1.0]:
		_box(Vector3(0.04, TTBall.NET_H + 0.04, 0.05), Vector3(xs * TTBall.NET_HALF_W, y + TTBall.NET_H * 0.5, 0), Color("4a4f56"), 0.4)


func _park() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	# a ring of trees, near ones big and leafy, pines further back
	for i in 34:
		var a := TAU * i / 34.0 + rng.randf_range(-0.08, 0.08)
		var r := rng.randf_range(10.0, 30.0)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if p.z > 3.0 and absf(p.x) < 5.0:
			continue # keep the near camera view clear
		if r > 20.0 and rng.randf() < 0.4:
			Nature.pine(self, p, rng.randf_range(1.2, 1.8), i, r < 18.0)
		else:
			Nature.tree(self, p, rng.randf_range(1.1, 1.7), i, r < 18.0)
	for i in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(5.5, 12.0)
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if p.z > 3.0 and absf(p.x) < 4.0:
			continue
		if i % 3 == 0:
			Nature.rock(self, p, rng.randf_range(0.25, 0.5), i)
		else:
			Nature.bush(self, p, rng.randf_range(0.6, 1.0), i)
	Nature.flowers(self, Vector3.ZERO, 14.0, 900, 9, func(x: float, z: float) -> bool: return (absf(x) > 3.6 or absf(z) > 5.4) and not (z > 3.0 and absf(x) < 4.5))
	# benches beside the pad
	for xs: float in [-1.0, 1.0]:
		_bench(Vector3(xs * 4.4, 0, -0.6), xs)
	# chalkboard scoreboard on an easel at the side
	var root := Node3D.new()
	root.position = Vector3(4.6, 0, -6.0)
	root.rotation.y = -0.45
	add_child(root)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 0.9, 0.05)
	board.mesh = bm
	board.material_override = _mat(Color("2a3a33"), 0.9)
	board.position = Vector3(0, 1.35, 0)
	root.add_child(board)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(1.5, 1.0, 0.03)
	frame.mesh = fm
	frame.material_override = _mat(Color("8a5a32"), 0.8)
	frame.position = Vector3(0, 1.35, -0.02)
	root.add_child(frame)
	for xs: float in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.06, 1.9, 0.06)
		leg.mesh = lm
		leg.material_override = frame.material_override
		leg.position = Vector3(xs * 0.6, 0.95, -0.05)
		leg.rotation.x = 0.12
		root.add_child(leg)
	scoreboard = Props.label("", 64, Color(0.97, 0.97, 0.92), Color(0, 0, 0, 0), false)
	scoreboard.pixel_size = 0.0045
	scoreboard.position = Vector3(0, 1.35, 0.03)
	root.add_child(scoreboard)


func _bench(pos: Vector3, side: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = side * PI * 0.5
	add_child(root)
	var wood := Color("a8713f")
	for k in 3:
		var slat := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(1.8, 0.04, 0.11)
		slat.mesh = sm
		slat.material_override = _mat(wood, 0.8)
		slat.position = Vector3(0, 0.45, -0.14 + k * 0.13)
		root.add_child(slat)
	for k in 2:
		var back := MeshInstance3D.new()
		var bk := BoxMesh.new()
		bk.size = Vector3(1.8, 0.11, 0.04)
		back.mesh = bk
		back.material_override = _mat(wood, 0.8)
		back.position = Vector3(0, 0.62 + k * 0.15, 0.2)
		back.rotation.x = -0.15
		root.add_child(back)
	for xs: float in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.06, 0.45, 0.42)
		leg.mesh = lm
		leg.material_override = _mat(Color("3c4148"), 0.5)
		leg.position = Vector3(xs * 0.75, 0.225, 0)
		root.add_child(leg)


## A few locals relaxing and watching.
func _watchers() -> void:
	var spots := [[Vector3(-4.4, 0.0, -1.1), PI * 0.5, "Sitting_Idle"], [Vector3(-4.4, 0.0, -0.1), PI * 0.5, "Sitting_Idle"],
		[Vector3(4.4, 0.0, -0.3), -PI * 0.5, "Sitting_Idle"], [Vector3(-3.0, 0, -5.8), 0.4, "Idle"], [Vector3(5.6, 0, 1.6), -1.2, "Idle_Talking"]]
	var shirts := [Color("e8574a"), Color("f5d33b"), Color("8d6fd6"), Color("3fae5d"), Color("e86fa3")]
	for i in spots.size():
		var t := Toon.new()
		t.shirt = shirts[i]
		t.shorts = Color(0.25, 0.3, 0.42)
		t.look_seed = 700 + i
		t.shadows = i >= 3
		add_child(t)
		t.position = spots[i][0] + (Vector3(0, 0.02, 0) if spots[i][2] == "Sitting_Idle" else Vector3.ZERO)
		t.rotation.y = spots[i][1]
		var a: String = spots[i][2]
		t.ready.connect(func(): t.play(a, 0.0), CONNECT_ONE_SHOT)


func set_scoreboard(text: String) -> void:
	if scoreboard:
		scoreboard.text = text
