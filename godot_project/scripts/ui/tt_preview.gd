class_name TTPreview
extends SubViewport
## Menu attract loop: the table tennis arena with two players trading shots.

var _cam: Camera3D
var _t := 0.0
var _players: Array[TTPlayer] = []


func _init(px := Vector2i(960, 540)) -> void:
	size = px
	own_world_3d = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _ready() -> void:
	add_child(TTArena.new())
	for i in 2:
		var p := TTPlayer.new()
		p.setup(i, 0, TTGame.TEAM_COLORS[i], "")
		add_child(p)
		var f := 1.0 if i == 0 else -1.0
		p.global_position = Vector3(0.2 * f, 0, f * 1.9)
		p.target = p.global_position
		_players.append(p)
	_cam = Camera3D.new()
	_cam.fov = 50
	add_child(_cam)
	_cam.current = true


func _process(delta: float) -> void:
	_t += delta
	if fmod(_t, 0.9) < delta:
		var p := _players[int(_t / 0.9) % 2]
		p.start_swing("fh" if randf() < 0.6 else "bh", 4.0)
		p.target = Vector3(randf_range(-0.5, 0.5), 0, p.global_position.z)
	var a := sin(_t * 0.2) * 0.7 + 1.0
	_cam.look_at_from_position(Vector3(sin(a) * 5.0, 2.6, cos(a) * 5.0), Vector3(0, 0.8, 0))
