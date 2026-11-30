class_name FightPreview
extends SubViewport
## Menu attract loop: two fighters trading blows in warm dojo light.

var _cam: Camera3D
var _t := 0.0
var _f: Array[Fighter] = []
var _next := 0.0


func _init(px := Vector2i(960, 540)) -> void:
	size = px
	own_world_3d = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.1, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.85, 0.7)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.7, 0.45)
	sun.light_energy = 2.2
	sun.rotation = Vector3(deg_to_rad(-25), deg_to_rad(150), 0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor.mesh = pm
	floor.material_override = Dojo.tex_mat("hinoki_planks", 0.35)
	floor.position.y = Fighter.MAT_TOP
	add_child(floor)
	for i in 2:
		var f := Fighter.new()
		f.setup(["ryo", "nia"][i], 1.0 if i == 0 else -1.0)
		add_child(f)
		f.position = Vector3(-0.75 if i == 0 else 0.75, 0, 0)
		_f.append(f)
	_f[0].opponent = _f[1]
	_f[1].opponent = _f[0]
	_cam = Camera3D.new()
	_cam.fov = 40
	add_child(_cam)
	_cam.current = true


func _process(delta: float) -> void:
	_t += delta
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(0.5, 1.1)
		var who := _f[randi() % 2]
		who.press(["P", "K", "P"][randi() % 3])
	for f in _f:
		f.tick(delta)
	var a := sin(_t * 0.25) * 0.4
	_cam.look_at_from_position(Vector3(sin(a) * 4.2, 1.5, cos(a) * 4.2), Vector3(0, 1.05, 0))
