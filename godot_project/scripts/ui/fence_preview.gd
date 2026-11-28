class_name FencePreview
extends SubViewport
## Menu attract loop: two fencers exchanging attacks on the piste.

var _cam: Camera3D
var _t := 0.0
var _f: Array[Fencer] = []


func _init(px := Vector2i(960, 540)) -> void:
	size = px
	own_world_3d = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _ready() -> void:
	add_child(FenceHall.new())
	for i in 2:
		var f := Fencer.new()
		f.setup(i, FenceGame.COLORS[i], "", 40 + i)
		add_child(f)
		f.global_position = Vector3((-1.0 if i == 0 else 1.0) * 1.1, 0.125, 0)
		_f.append(f)
	_cam = Camera3D.new()
	_cam.fov = 45
	add_child(_cam)
	_cam.current = true


func _process(delta: float) -> void:
	_t += delta
	for i in 2:
		var ph := _t * 2.2 + i * 1.7
		_f[i].blade_dir = Vector3(sin(ph) * 0.7, cos(ph * 0.8) * 0.5 + 0.2, 0.7).normalized()
		_f[i].lunge = maxf(0.0, sin(_t * 1.3 + i * PI)) ** 4
	var a := sin(_t * 0.2) * 0.5
	_cam.look_at_from_position(Vector3(sin(a) * 5.5, 2.0, cos(a) * 5.5), Vector3(0, 1.1, 0))
