class_name KartPreview
extends SubViewport
## Menu attract loop: two karts drifting circles on a glowing night-time
## showroom floor (light enough for the menu; the real track is much bigger).

var _cam: Camera3D
var _t := 0.0
var _k: Array[Kart] = []


func _init(px := Vector2i(960, 540)) -> void:
	size = px
	own_world_3d = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _ready() -> void:
	var w := Node3D.new()
	add_child(w)
	Look.setup(w, "night", 20.0)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	floor.mesh = pm
	floor.material_override = CricketField._shader_mat("""
shader_type spatial;
void fragment() {
	vec2 g = abs(fract(UV * 30.0) - 0.5);
	float line = 1.0 - smoothstep(0.0, 0.03, min(g.x, g.y));
	float r = length(UV - 0.5);
	ALBEDO = vec3(0.04, 0.045, 0.06);
	ROUGHNESS = 0.2;
	EMISSION = mix(vec3(0.1, 0.9, 1.0), vec3(1.0, 0.2, 0.8), UV.x) * line * 0.9 * (1.0 - smoothstep(0.2, 0.5, r));
}
""")
	add_child(floor)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	add_child(body)
	var cols := [Color("e8343a"), Color("31b8e8")]
	for i in 2:
		var k := Kart.new()
		k.color = cols[i]
		k.accent = Color("ffd23c")
		k.look_seed = 61 + i * 9
		k.top_speed = 9.0
		add_child(k)
		k.global_position = Vector3(-4.0 + i * 8.0, 0.3, 0)
		k.rotation.y = PI * i
		k.frozen = false
		k.steer_in = 0.75
		_k.append(k)
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_cam.current = true


func _process(delta: float) -> void:
	_t += delta
	for i in _k.size():
		_k[i].drift_in = fmod(_t + i * 1.5, 4.0) < 2.6
		if _k[i].global_position.length() > 14.0:
			_k[i].global_position = Vector3(0, 0.3, 0)
	var a := _t * 0.15
	_cam.look_at_from_position(Vector3(sin(a) * 13.0, 5.5, cos(a) * 13.0), Vector3(0, 0.4, 0))
