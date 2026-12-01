class_name FenceHall
extends Node3D
## Fencing hall: a 14 m x 2 m metal piste on a low stage along X, with the
## centre line, en-garde lines (2 m either side), warning zones (last 2 m,
## darker) and end lines; the touch lights (left fencer red, right fencer
## green, white for off-target), spotlights, stands with a crowd and a
## scoreboard.

const HALF_LEN := 7.0
const HALF_W := 1.0
const EN_GARDE := 2.0

var scoreboard: Label3D
var _lamps: Array[StandardMaterial3D] = []
var _lamp_t := [0.0, 0.0]


func _ready() -> void:
	var key := Look.setup(self, "arena", 25.0)
	key.light_energy = 0.3 # dramatic: the hall is dark, the piste is spotlit
	for we in find_children("*", "WorldEnvironment", false, false):
		var env: Environment = we.environment
		env.ambient_light_energy = 0.22
		env.background_color = Color(0.02, 0.025, 0.05)
		env.glow_intensity = 0.55
	key.rotation = Vector3(deg_to_rad(-70), deg_to_rad(-30), 0)
	_floor()
	_piste()
	_lamps_box()
	_lights()
	_stands()


func _box(size: Vector3, pos: Vector3, c: Color, rough := 0.6, metal := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := Character.material(c, rough)
	if metal > 0.0:
		m = m.duplicate()
		m.metallic = metal
	mi.material_override = m
	mi.position = pos
	add_child(mi)
	return mi


func _floor() -> void:
	var hall := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(70, 50)
	hall.mesh = pm
	hall.material_override = Character.material(Color("1c2230"), 0.85)
	add_child(hall)
	# blue stage under the piste
	_box(Vector3(HALF_LEN * 2.0 + 4.0, 0.12, HALF_W * 2.0 + 2.2), Vector3(0, 0.06, 0), Color("1d4f9c"), 0.5)


func _piste() -> void:
	var y := 0.125
	# brushed metal strip
	var strip := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HALF_LEN * 2.0 + 3.0, HALF_W * 2.0)
	strip.mesh = pm
	strip.material_override = CricketField._shader_mat("""
shader_type spatial;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float brush = hash(vec2(floor(wp.z * 300.0), 1.0)) * 0.08;
	float warn = step(5.0, abs(wp.x)) * step(abs(wp.x), 7.0);
	float run = step(7.0, abs(wp.x));
	vec3 c = vec3(0.72, 0.74, 0.78) - brush;
	c = mix(c, vec3(0.45, 0.47, 0.52), warn * 0.8 + run * 0.4);
	ALBEDO = c;
	METALLIC = 0.75;
	ROUGHNESS = 0.38;
}
""")
	strip.position.y = y + 0.002
	add_child(strip)
	var white := Color(0.97, 0.97, 0.97)
	_box(Vector3(0.05, 0.004, HALF_W * 2.0), Vector3(0, y + 0.004, 0), white)
	for xs: float in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.004, HALF_W * 2.0), Vector3(xs * EN_GARDE, y + 0.004, 0), white)
		_box(Vector3(0.05, 0.004, HALF_W * 2.0), Vector3(xs * HALF_LEN, y + 0.004, 0), Color("e23d3d"))
		_box(Vector3(0.05, 0.004, HALF_W * 2.0), Vector3(xs * (HALF_LEN - 2.0), y + 0.004, 0), Color("ffb020"))
	# edges
	for zs: float in [-1.0, 1.0]:
		_box(Vector3(HALF_LEN * 2.0 + 3.0, 0.03, 0.04), Vector3(0, y + 0.01, zs * HALF_W), Color("2b2f36"), 0.4, 0.6)


func _lamps_box() -> void:
	# scoring apparatus on a stand behind the middle of the piste
	var stand := Node3D.new()
	stand.position = Vector3(0, 0, -HALF_W - 1.6)
	add_child(stand)
	var post := _box(Vector3(0.12, 1.6, 0.12), Vector3(0, 0.8, 0), Color("2b2f36"))
	remove_child(post)
	stand.add_child(post)
	var box := _box(Vector3(1.6, 0.5, 0.3), Vector3(0, 1.75, 0), Color("161a24"), 0.4)
	remove_child(box)
	stand.add_child(box)
	for i in 2:
		var lamp := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.55, 0.32, 0.05)
		lamp.mesh = lm
		var m := StandardMaterial3D.new()
		var col := Color("e8343a") if i == 0 else Color("2fd16b")
		m.albedo_color = col.darkened(0.6)
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 0.0
		lamp.material_override = m
		lamp.position = Vector3(-0.38 + i * 0.76, 1.75, 0.17)
		stand.add_child(lamp)
		_lamps.append(m)
	scoreboard = Props.label("", 64, Color(1, 0.95, 0.7))
	scoreboard.pixel_size = 0.005
	scoreboard.position = Vector3(0, 2.25, 0.17)
	stand.add_child(scoreboard)


## Light a lamp: 0 = left fencer's touch (red), 1 = right fencer's (green).
func flash_lamp(i: int) -> void:
	_lamp_t[i] = 2.0


func _process(delta: float) -> void:
	for i in 2:
		_lamp_t[i] = maxf(0.0, _lamp_t[i] - delta)
		var on: float = 1.0 if _lamp_t[i] > 0.0 and fmod(_lamp_t[i], 0.4) > 0.1 else 0.0
		_lamps[i].emission_energy_multiplier = on * 4.0
		_lamps[i].albedo_color = (Color("e8343a") if i == 0 else Color("2fd16b")).darkened(0.6 - on * 0.5)


func set_scoreboard(text: String) -> void:
	scoreboard.text = text


const BEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
void fragment() {
	// soft light shaft: brightest at the lamp, fading down and at the edges
	float edge = pow(max(dot(NORMAL, VIEW), 0.0), 1.6);
	float fade = smoothstep(0.0, 1.0, UV.y) * 0.75 + 0.25;
	ALBEDO = vec3(1.0, 0.95, 0.85) * edge * (1.0 - UV.y * 0.6) * 0.025;
}
"""


func _lights() -> void:
	for xs: float in [-1.0, 0.0, 1.0]:
		var sp := SpotLight3D.new()
		sp.light_energy = 9.0
		sp.spot_range = 16.0
		sp.spot_angle = 17.0
		sp.spot_angle_attenuation = 0.6
		sp.light_color = Color(1.0, 0.96, 0.88)
		sp.shadow_enabled = xs == 0.0 and Look.get_quality() >= Look.MEDIUM
		sp.position = Vector3(xs * 4.2, 9.5, 0.0)
		add_child(sp)
		sp.look_at(Vector3(xs * 4.2, 0, 0.01), Vector3.UP)
		# visible beam + lamp housing
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.25
		cm.bottom_radius = 1.9
		cm.height = 9.3
		cm.cap_top = false
		cm.cap_bottom = false
		beam.mesh = cm
		beam.material_override = CricketField._shader_mat(BEAM_SHADER)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position = Vector3(xs * 4.2, 9.5 - 4.65, 0)
		add_child(beam)
		var lamp := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.3
		lm.bottom_radius = 0.38
		lm.height = 0.35
		lamp.mesh = lm
		var lmat := Character.material(Color(1, 0.97, 0.9), 0.4).duplicate()
		lmat.emission_enabled = true
		lmat.emission = Color(1, 0.95, 0.85)
		lmat.emission_energy_multiplier = 3.0
		lamp.material_override = lmat
		lamp.position = Vector3(xs * 4.2, 9.6, 0)
		add_child(lamp)
	# glowing edge strips along the stage
	for zs: float in [-1.0, 1.0]:
		var strip := _box(Vector3(HALF_LEN * 2.0 + 4.0, 0.03, 0.05), Vector3(0, 0.125, zs * (HALF_W + 1.1)), Color("31b8e8"), 0.3)
		var sm: StandardMaterial3D = strip.material_override.duplicate()
		sm.emission_enabled = true
		sm.emission = Color("31b8e8")
		sm.emission_energy_multiplier = 2.5
		strip.material_override = sm


func _stands() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var seats: Array[Vector3] = []
	var yaws := PackedFloat32Array()
	for zs: float in [-1.0, 1.0]:
		for row in 7:
			var z := zs * (HALF_W + 3.4 + row * 0.95)
			var y := 0.45 + row * 0.55
			_box(Vector3(HALF_LEN * 2.0 + 8.0, 0.12, 0.95), Vector3(0, y - 0.06, z), Color("20263a") if row % 2 == 0 else Color("2c3450"), 0.8)
			var x := -HALF_LEN - 3.5
			while x < HALF_LEN + 3.5:
				if rng.randf() < 0.82:
					seats.append(Vector3(x + rng.randf_range(-0.05, 0.05), y, z))
					yaws.append(0.0 if zs > 0.0 else PI)
				x += 0.6
	Crowd.build(self, seats, yaws, 91)
	for xs: float in [-1.0, 1.0]:
		_box(Vector3(0.3, 9, 30), Vector3(xs * (HALF_LEN + 7.0), 4.5, 0), Color("141a2a"), 0.9)
		var banner := Props.label("VECTOR FENCING CUP", 128, Color("31b8e8"))
		banner.pixel_size = 0.008
		banner.position = Vector3(xs * (HALF_LEN + 6.8), 4.4, 0)
		banner.rotation.y = -xs * PI * 0.5
		add_child(banner)
	# sponsor boards along the front of the stage
	for zs: float in [-1.0, 1.0]:
		for i in 5:
			var x2 := lerpf(-HALF_LEN - 1.0, HALF_LEN + 1.0, (i + 0.5) / 5.0)
			var xf := Transform3D(Basis(Vector3.UP, 0.0 if zs > 0.0 else PI), Vector3(x2, 0.35, zs * (HALF_W + 1.6)))
			Props.board(self, xf, Vector3(3.4, 0.6, 0.05), Color("13306b"), Props.BRANDS[(i + (5 if zs > 0.0 else 0)) % Props.BRANDS.size()])
