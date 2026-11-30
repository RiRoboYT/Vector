class_name Dojo
extends Node3D
## Fighting stage: a martial arts dojo at sunset. Realistic materials (scanned
## Poly Haven textures, CC0), lit by a real photographed sunset sky (HDRI)
## with low warm sunlight streaming through the open back wall across a
## polished hinoki floor. Fighters stand on the x axis (z = 0), the camera
## looks in from +z.

const HALF_X := 9.0 # walls left / right
const BACK_Z := -6.5
const FRONT_Z := 9.0
const H := 4.6 # ceiling

var sun: DirectionalLight3D
var _lantern_lights: Array[OmniLight3D] = []


func _ready() -> void:
	_environment()
	_floor()
	_walls()
	_back_wall_and_garden()
	_ceiling()
	_props()


static func tex_mat(name: String, uv_scale: float, triplanar := true, tint := Color.WHITE, rough_mul := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var base := "res://assets/dojo/" + name
	m.albedo_texture = load(base + "_diff.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(base + "_nor.jpg")
	m.roughness_texture = load(base + "_rough.jpg")
	m.roughness = rough_mul
	m.uv1_triplanar = triplanar
	m.uv1_world_triplanar = triplanar
	m.uv1_scale = Vector3.ONE * uv_scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _box(size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# ------------------------------------------------------------ environment

func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/dojo/sky_sunset_2k.hdr")
	pano.energy_multiplier = 0.9
	sky.sky_material = pano
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.sky_rotation = Vector3(0, deg_to_rad(200), 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.06
	var q := Look.get_quality()
	var compat := RenderingServer.get_current_rendering_method() != "forward_plus"
	env.glow_enabled = q >= Look.MEDIUM
	env.glow_intensity = 0.45
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.ssao_enabled = q >= Look.MEDIUM and not compat
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.6
	env.ssil_enabled = q == Look.HIGH and not compat
	env.ssr_enabled = q == Look.HIGH and not compat # polished floor reflections
	env.ssr_max_steps = 48
	env.fog_enabled = true
	env.fog_light_color = Color(1.0, 0.72, 0.5)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.25
	env.volumetric_fog_enabled = q == Look.HIGH and not compat
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(1.0, 0.85, 0.7)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# low sunset sun streaming in through the open back wall
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.68, 0.42)
	sun.light_energy = 2.4
	sun.rotation = Vector3(deg_to_rad(-16), deg_to_rad(155), 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.shadow_normal_bias = 1.6
	sun.light_angular_distance = 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if q == Look.LOW else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 30.0
	sun.light_volumetric_fog_energy = 2.0
	add_child(sun)
	# soft cool fill from the room side so faces aren't black on the shadow side
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.7, 0.78, 1.0)
	fill.light_energy = 0.35
	fill.rotation = Vector3(deg_to_rad(-30), deg_to_rad(-20), 0)
	add_child(fill)


# ----------------------------------------------------------------- floor

func _floor() -> void:
	var fm := tex_mat("hinoki_planks", 0.35, true, Color(1.0, 0.95, 0.9), 0.75)
	fm.clearcoat_enabled = true # polished wood
	fm.clearcoat = 0.6
	fm.clearcoat_roughness = 0.25
	_box(Vector3(HALF_X * 2.0 + 2.0, 0.2, FRONT_Z - BACK_Z + 2.0), Vector3(0, -0.1, (FRONT_Z + BACK_Z) * 0.5), fm)
	# fighting area: a slightly different (darker, mat-like) square with a border
	var mat := CricketField._shader_mat("""
shader_type spatial;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// tatami: 0.9 x 1.8 m mats of woven rush straw with dark cloth borders
	vec2 m = wp.xz / vec2(1.8, 0.9);
	vec2 cell = floor(m);
	vec2 f = fract(m);
	if (mod(cell.y, 2.0) > 0.5) { m.x += 0.5; cell = floor(m); f = fract(m); }
	float weave = 0.5 + 0.5 * sin(wp.x * 220.0) * 0.6 + 0.4 * sin(wp.z * 15.0 + hash(cell) * 6.0);
	vec3 straw = mix(vec3(0.3, 0.29, 0.17), vec3(0.37, 0.35, 0.22), weave * 0.5 + hash(cell) * 0.25);
	float border = step(f.y, 0.035) + step(0.965, f.y);
	vec3 c = mix(straw, vec3(0.08, 0.1, 0.08), clamp(border, 0.0, 1.0));
	float seam = 1.0 - smoothstep(0.0, 0.006, min(f.x, 1.0 - f.x)) * 0.0 - step(min(f.x, 1.0 - f.x), 0.004) * 0.35;
	ALBEDO = c * seam;
	ROUGHNESS = 0.8;
}
""")
	var mat_red := StandardMaterial3D.new()
	mat_red.albedo_color = Color(0.45, 0.06, 0.05)
	mat_red.roughness = 0.7
	_box(Vector3(13.0, 0.025, 6.0), Vector3(0, 0.0125, 0), mat_red, Vector3.ZERO, false)
	_box(Vector3(12.4, 0.03, 5.4), Vector3(0, 0.015, 0), mat, Vector3.ZERO, false)
	# collision: the floor
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	add_child(body)


# ------------------------------------------------------------------ walls

func _walls() -> void:
	var cedar := tex_mat("japanese_cedar_planks", 0.6, true, Color(0.75, 0.6, 0.45))
	var post := tex_mat("japanese_cedar_planks", 0.8, true, Color(0.42, 0.3, 0.2))
	var plaster := tex_mat("clay_plaster", 0.5, true, Color(0.95, 0.9, 0.8))
	for sx: float in [-1.0, 1.0]:
		# side walls: wooden wainscot, plaster above, shoji windows
		_box(Vector3(0.2, 1.1, FRONT_Z - BACK_Z), Vector3(sx * HALF_X, 0.55, (FRONT_Z + BACK_Z) * 0.5), cedar)
		_box(Vector3(0.2, H - 1.1, FRONT_Z - BACK_Z), Vector3(sx * HALF_X, 1.1 + (H - 1.1) * 0.5, (FRONT_Z + BACK_Z) * 0.5), plaster)
		var z := BACK_Z + 0.2
		while z < FRONT_Z:
			_box(Vector3(0.32, H, 0.32), Vector3(sx * (HALF_X - 0.12), H * 0.5, z), post)
			z += 3.2
		# shoji windows on the side walls
		for wz: float in [-3.0, 0.2, 3.4]:
			_shoji(Transform3D(Basis(Vector3.UP, -sx * PI * 0.5), Vector3(sx * (HALF_X - 0.13), 1.25, wz)), Vector2(2.2, 2.2), 0.6)
	# beams along the top of the walls
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.35, 0.35, FRONT_Z - BACK_Z), Vector3(sx * (HALF_X - 0.2), H - 0.2, (FRONT_Z + BACK_Z) * 0.5), post)


const SHOJI_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float glow = 1.0;
void fragment() {
	// paper in a wooden lattice; the low sun shines through it
	vec2 g = fract(UV * vec2(4.0, 6.0));
	float bar = step(g.x, 0.05) + step(0.95, g.x) + step(g.y, 0.04) + step(0.96, g.y);
	float frame = step(UV.x, 0.035) + step(0.965, UV.x) + step(UV.y, 0.025) + step(0.975, UV.y);
	float wood = clamp(bar + frame, 0.0, 1.0);
	vec3 paper = vec3(0.95, 0.9, 0.8);
	ALBEDO = mix(paper, vec3(0.28, 0.18, 0.11), wood);
	ROUGHNESS = mix(0.9, 0.5, wood);
	EMISSION = (1.0 - wood) * vec3(1.0, 0.7, 0.42) * 0.22 * glow;
}
"""
static var _shoji_shader: Shader


func _shoji(xf: Transform3D, size: Vector2, glow: float) -> void:
	if _shoji_shader == null:
		_shoji_shader = Shader.new()
		_shoji_shader.code = SHOJI_SHADER
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = _shoji_shader
	m.set_shader_parameter("glow", glow)
	mi.material_override = m
	mi.transform = xf * Transform3D(Basis(), Vector3(0, size.y * 0.5, 0))
	add_child(mi)


func _back_wall_and_garden() -> void:
	var post := tex_mat("japanese_cedar_planks", 0.8, true, Color(0.42, 0.3, 0.2))
	var cedar := tex_mat("japanese_cedar_planks", 0.6, true, Color(0.75, 0.6, 0.45))
	# frame of the open back wall: posts, a top beam, low rail, half-open shoji doors
	for x: float in [-HALF_X + 0.2, -3.0, 3.0, HALF_X - 0.2]:
		_box(Vector3(0.36, H, 0.36), Vector3(x, H * 0.5, BACK_Z), post)
	_box(Vector3(HALF_X * 2.0, 0.4, 0.4), Vector3(0, H - 0.2, BACK_Z), post)
	_box(Vector3(HALF_X * 2.0, 1.2, 0.2), Vector3(0, H - 1.0, BACK_Z - 0.05), cedar) # transom panel
	_box(Vector3(HALF_X * 2.0, 0.18, 0.5), Vector3(0, 0.09, BACK_Z), post) # sill
	# shoji doors slid open to the sides (the centre is open to the garden)
	for x: float in [-6.0, -4.6, 4.6, 6.0]:
		_shoji(Transform3D(Basis(), Vector3(x, 0.18, BACK_Z + 0.25 + (0.08 if absf(x) < 5.0 else 0.0))), Vector2(1.45, H - 1.6 - 0.18), 1.0)
	# veranda and garden outside
	var deck := tex_mat("hinoki_planks", 0.35, true, Color(0.75, 0.62, 0.5), 0.9)
	_box(Vector3(HALF_X * 2.0 + 2.0, 0.2, 2.4), Vector3(0, -0.12, BACK_Z - 1.4), deck)
	var gravel := StandardMaterial3D.new()
	gravel.albedo_color = Color(0.62, 0.58, 0.52)
	gravel.roughness = 1.0
	gravel.albedo_texture = load("res://assets/dojo/clay_plaster_diff.jpg")
	gravel.uv1_triplanar = true
	gravel.uv1_scale = Vector3.ONE * 2.0
	_box(Vector3(80, 0.1, 40), Vector3(0, -0.3, BACK_Z - 22.0), gravel)
	var stone := tex_mat("japanese_stone_wall", 0.35, true, Color(0.85, 0.82, 0.78))
	_box(Vector3(60, 2.2, 0.8), Vector3(0, 0.8, BACK_Z - 14.0), stone)
	# a few stepping stones and stone lanterns, a maple / pine silhouette
	var rock := tex_mat("japanese_stone_wall", 1.2, true, Color(0.7, 0.7, 0.68))
	for i in 6:
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 0.35
		s.mesh = sm
		s.material_override = rock
		s.position = Vector3(-1.5 + i * 0.7 + sin(i) * 0.6, -0.22, BACK_Z - 3.0 - i * 1.3)
		s.scale = Vector3(1.0 + (i % 2) * 0.3, 1, 0.8)
		add_child(s)
	for x: float in [-5.5, 6.5]:
		_stone_lantern(Vector3(x, -0.25, BACK_Z - 5.0 - absf(x) * 0.2), rock)
	var t1 := _tree(Vector3(-8.0, -0.25, BACK_Z - 9.0), 1.3)
	var t2 := _tree(Vector3(9.5, -0.25, BACK_Z - 11.0), 1.1)


func _stone_lantern(p: Vector3, m: Material) -> void:
	var parts := [[Vector3(0.5, 0.2, 0.5), 0.1], [Vector3(0.22, 0.6, 0.22), 0.5], [Vector3(0.6, 0.12, 0.6), 0.86], [Vector3(0.42, 0.36, 0.42), 1.1], [Vector3(0.8, 0.14, 0.8), 1.35]]
	for pt in parts:
		_box(pt[0], p + Vector3(0, pt[1], 0), m)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.7, 0.4)
	glow.light_energy = 0.8
	glow.omni_range = 3.0
	glow.position = p + Vector3(0, 1.1, 0)
	add_child(glow)


func _tree(p: Vector3, s: float) -> Node3D:
	# a dark pine silhouette against the sunset (layered flattened canopy)
	var root := Node3D.new()
	root.position = p
	add_child(root)
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.2, 0.14, 0.1)
	bark.roughness = 1.0
	var trunk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.16 * s
	cm.bottom_radius = 0.28 * s
	cm.height = 5.0 * s
	trunk.mesh = cm
	trunk.material_override = bark
	trunk.position.y = 2.5 * s
	trunk.rotation.z = 0.12
	root.add_child(trunk)
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.12, 0.2, 0.1)
	leaf.roughness = 0.9
	for i in 5:
		var c := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = (1.6 - i * 0.15) * s
		sm.height = 0.7 * s
		c.mesh = sm
		c.material_override = leaf
		c.position = Vector3(sin(i * 2.1) * 0.9 * s, (2.6 + i * 0.75) * s, cos(i * 1.7) * 0.5 * s)
		root.add_child(c)
	return root


# ---------------------------------------------------------------- ceiling

func _ceiling() -> void:
	var cedar := tex_mat("japanese_cedar_planks", 0.5, true, Color(0.62, 0.48, 0.34))
	var post := tex_mat("japanese_cedar_planks", 0.8, true, Color(0.38, 0.27, 0.18))
	_box(Vector3(HALF_X * 2.0, 0.15, FRONT_Z - BACK_Z), Vector3(0, H + 0.075, (FRONT_Z + BACK_Z) * 0.5), cedar)
	var z := BACK_Z + 1.5
	while z < FRONT_Z:
		_box(Vector3(HALF_X * 2.0, 0.3, 0.26), Vector3(0, H - 0.15, z), post)
		z += 2.4


# ------------------------------------------------------------------ props

func _props() -> void:
	# paper lanterns hanging from the beams
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(1.0, 0.92, 0.78)
	paper.emission_enabled = true
	paper.emission = Color(1.0, 0.66, 0.35)
	paper.emission_energy_multiplier = 2.2
	paper.roughness = 0.9
	var cord := StandardMaterial3D.new()
	cord.albedo_color = Color(0.1, 0.08, 0.06)
	for p: Vector3 in [Vector3(-6.5, 3.4, -3.8), Vector3(6.5, 3.4, -3.8), Vector3(-6.5, 3.4, 3.0), Vector3(6.5, 3.4, 3.0)]:
		var l := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.28
		sm.height = 0.75
		l.mesh = sm
		l.material_override = paper
		l.position = p
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(l)
		_box(Vector3(0.02, H - p.y - 0.37, 0.02), Vector3(p.x, (H + p.y + 0.37) * 0.5, p.z), cord, Vector3.ZERO, false)
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.68, 0.4)
		ol.light_energy = 1.4
		ol.omni_range = 6.0
		ol.position = p
		add_child(ol)
		_lantern_lights.append(ol)
	# hanging ink scrolls between the side shoji windows
	var scroll := CricketField._shader_mat("""
shader_type spatial;
void fragment() {
	// rice paper with a few bold abstract ink brush strokes
	vec2 u = UV;
	float edge = step(u.y, 0.06) + step(0.94, u.y);
	vec3 paper = vec3(0.93, 0.9, 0.82);
	float ink = 0.0;
	ink += smoothstep(0.06, 0.0, abs(u.x - 0.5 - 0.08 * sin(u.y * 9.0))) * step(0.15, u.y) * step(u.y, 0.55);
	ink += smoothstep(0.05, 0.0, abs(u.y - 0.32 - 0.1 * (u.x - 0.5))) * step(0.25, u.x) * step(u.x, 0.75);
	ink += smoothstep(0.07, 0.0, length(u - vec2(0.5, 0.72)) - 0.09) ;
	vec3 c = mix(paper, vec3(0.05), clamp(ink, 0.0, 1.0));
	ALBEDO = mix(c, vec3(0.35, 0.12, 0.08), clamp(edge, 0.0, 1.0));
	ROUGHNESS = 0.85;
}
""")
	for sx: float in [-1.0, 1.0]:
		for z: float in [-1.4, 1.8]:
			var mi := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.6, 1.6)
			mi.mesh = q
			mi.material_override = scroll
			mi.position = Vector3(sx * (HALF_X - 0.12), 2.4, z)
			mi.rotation.y = -sx * PI * 0.5
			add_child(mi)
	# a weapon rack with wooden practice swords on the left wall
	var dark := tex_mat("japanese_cedar_planks", 1.0, true, Color(0.3, 0.2, 0.12))
	var rack := Vector3(-HALF_X + 0.45, 0, 5.6)
	_box(Vector3(0.12, 1.5, 1.8), rack + Vector3(0, 0.75, 0), dark)
	var bokken := StandardMaterial3D.new()
	bokken.albedo_color = Color(0.72, 0.55, 0.36)
	bokken.roughness = 0.45
	for i in 4:
		_box(Vector3(0.035, 1.0, 0.05), rack + Vector3(0.15, 0.95, -0.6 + i * 0.4), bokken, Vector3(0, 0, 0.12))
