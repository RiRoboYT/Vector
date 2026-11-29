class_name AvatarPortrait
extends SubViewport
## A small live 3D portrait of a player's character (head and shoulders,
## idling and blinking) for the lobby. Use `texture()` in a draw call and
## `show_player()` whenever the player's look may have changed.

var toon: Toon
var _key := ""


func _init() -> void:
	size = Vector2i(220, 220)
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.9, 1.0)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-30), deg_to_rad(-35), 0)
	key.light_energy = 1.1
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-10), deg_to_rad(150), 0)
	fill.light_energy = 0.35
	add_child(fill)
	var cam := Camera3D.new()
	cam.fov = 26
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.0, 2.6), Vector3(0, 0.78, 0))
	toon = Toon.new()
	toon.shadows = false
	toon.rotation.y = PI # face the camera
	add_child(toon)


func show_player(p: Players.Player) -> void:
	var key := "%s|%s|%s" % [str(p.avatar), p.color.to_html(), p.set_up]
	if key == _key:
		return
	_key = key
	toon.avatar = p.avatar
	toon.shirt = p.color
	toon.relook()
	toon.mood = 1.0 if p.set_up else 0.0


func texture() -> Texture2D:
	return get_texture()
