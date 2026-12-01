class_name Kart
extends CharacterBody3D
## One racing kart: the go-kart model (assets/kart/kart.glb), a toon driver in
## a helmet, and arcade driving: auto-throttle, steering, drifting that charges
## a mini-turbo (blue, then orange), boosts, bumps, spin-outs and power-up
## effects. Input comes from `steer_in` (-1 left .. 1 right) and `drift_in`,
## set by the game (phone tilt, keyboard or the CPU driver).

const TOP_SPEED := 23.0 # m/s (~83 km/h; feels quick at kart height)
const ACCEL := 13.0
const TURN := 1.9 # rad/s at full lock
const GRAVITY := 30.0
const DRIFT_BLUE := 0.85 # seconds of drifting for a blue mini-turbo
const DRIFT_ORANGE := 1.7

static var _scene: PackedScene

var racer_name := ""
var pid := "" # controlling phone; "" = CPU
var color := Color("e8343a")
var accent := Color.WHITE
var look_seed := -1
var top_speed := TOP_SPEED

# input
var steer_in := 0.0
var drift_in := false
var frozen := true

# state
var speed := 0.0
var lateral := 0.0
var drifting := false
var drift_dir := 0.0
var drift_t := 0.0
var boost_t := 0.0
var boost_power := 1.0
var spin_t := 0.0
var wobble_t := 0.0
var shield_t := 0.0
var splat_t := 0.0
var item := ""
var roulette_t := 0.0
var progress := 0.0 # distance along the lap
var lap := 0
var max_lap_progress := 0.0
var finished := false
var finish_time := 0.0
var place := 1
var lateral_offset := 0.0 # from the centre line (for boost pads / AI)
var bump_t := 0.0

var model: Node3D
var driver: Toon
var _wheels := {} # name -> [node, rest Transform3D, radius]
var _wheel_spin := 0.0
var _steer_vis := 0.0
var _sw: Node3D
var _sw_rest := Transform3D()
var _flame: MeshInstance3D
var _sparks: Array[CPUParticles3D] = []
var _shield: MeshInstance3D
var _t := 0.0
var _hop := 0.0


func _init() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.6
	safe_margin = 0.02
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.5
	cap.height = 1.9
	cs.shape = cap
	cs.rotation.x = PI * 0.5
	cs.position.y = 0.5
	add_child(cs)


func _ready() -> void:
	if _scene == null:
		_scene = load("res://assets/kart/kart.glb")
	model = Node3D.new()
	add_child(model)
	var k: Node3D = _scene.instantiate()
	model.add_child(k)
	for mi: MeshInstance3D in k.find_children("*", "MeshInstance3D", true, false):
		var nm := str(mi.name)
		if nm.begins_with("Wheel_"):
			var r := 0.135 if nm.contains("F") else 0.145
			_wheels[nm.left(8)] = [mi, mi.transform, r]
		elif nm.begins_with("SteeringWheel"):
			_sw = mi
			_sw_rest = mi.transform
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(s)
			if m and m.resource_name == "Paint":
				var mm: StandardMaterial3D = m.duplicate()
				mm.albedo_color = color
				mm.metallic = 0.45
				mm.roughness = 0.18
				mm.clearcoat_enabled = true
				mm.clearcoat = 1.0
				mm.clearcoat_roughness = 0.08
				mi.set_surface_override_material(s, mm)
			elif m and m.resource_name == "Accent":
				var ma: StandardMaterial3D = m.duplicate()
				ma.albedo_color = accent
				mi.set_surface_override_material(s, ma)
	_add_driver()
	_add_fx()
	# a soft fill light so karts read at night
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.85, 0.9, 1.0)
	fill.light_energy = 2.2
	fill.omni_range = 4.0
	fill.position = Vector3(0, 1.6, -0.6)
	add_child(fill)


func _add_driver() -> void:
	driver = Toon.new()
	driver.look_seed = look_seed
	driver.shirt = color
	driver.shorts = color.darkened(0.5)
	driver.trousers = color.darkened(0.5)
	driver.sleeves = color
	driver.shadows = true
	driver.scale = Vector3.ONE * 0.9
	driver.position = Vector3(0, -0.2, 0.02)
	driver.ready.connect(func():
		driver.play("Sitting_Idle", 0.0)
		for mi: MeshInstance3D in driver.model.find_children("Hair_*", "MeshInstance3D", true, false):
			mi.visible = false # under the helmet
		# open-face helmet in the kart colour (face stays visible) + accent stripe
		var helmet := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.25
		sm.height = 0.25
		sm.is_hemisphere = true
		helmet.mesh = sm
		var hm := StandardMaterial3D.new()
		hm.albedo_color = color.lightened(0.1)
		hm.metallic = 0.3
		hm.roughness = 0.18
		hm.clearcoat_enabled = true
		hm.cull_mode = BaseMaterial3D.CULL_DISABLED
		helmet.material_override = hm
		helmet.scale = Vector3(0.98, 1.25, 1.06)
		helmet.position = Vector3(0, 0.15, -0.02)
		helmet.rotation.x = -0.62 # tipped back: open at the face
		driver.attach("Head", helmet)
		var visor := MeshInstance3D.new()
		var vm := BoxMesh.new()
		vm.size = Vector3(0.32, 0.02, 0.1)
		visor.mesh = vm
		var vmat := StandardMaterial3D.new()
		vmat.albedo_color = Color(0.05, 0.06, 0.08)
		vmat.metallic = 0.6
		vmat.roughness = 0.2
		visor.material_override = vmat
		visor.position = Vector3(0, 0.33, 0.2)
		visor.rotation.x = 0.25
		driver.attach("Head", visor), CONNECT_ONE_SHOT)
	model.add_child(driver)


func _add_fx() -> void:
	# exhaust flame for boosts
	_flame = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.07
	cm.height = 0.5
	_flame.mesh = cm
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.6, 0.15)
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.5, 0.1)
	fm.emission_energy_multiplier = 5.0
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flame.material_override = fm
	_flame.rotation.x = -PI * 0.5
	_flame.position = Vector3(0.46, 0.36, 1.12)
	_flame.visible = false
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(_flame)
	# drift sparks at the rear wheels
	for sx: float in [-0.62, 0.62]:
		var p := CPUParticles3D.new()
		p.amount = 24
		p.lifetime = 0.25
		p.emitting = false
		p.local_coords = false
		p.direction = Vector3(0, 0.6, 1)
		p.spread = 35
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 4.0
		p.gravity = Vector3(0, -6, 0)
		p.scale_amount_min = 0.03
		p.scale_amount_max = 0.06
		var sq := SphereMesh.new()
		sq.radius = 0.5
		sq.height = 1.0
		sq.radial_segments = 6
		sq.rings = 3
		p.mesh = sq
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.vertex_color_use_as_albedo = true
		pm.emission_enabled = true
		pm.emission = Color(1, 1, 1)
		pm.emission_energy_multiplier = 3.0
		p.material_override = pm
		p.position = Vector3(sx, 0.05, 0.62)
		model.add_child(p)
		_sparks.append(p)
	# shield bubble
	_shield = MeshInstance3D.new()
	var sb := SphereMesh.new()
	sb.radius = 1.25
	sb.height = 2.1
	_shield.mesh = sb
	_shield.material_override = CricketField._shader_mat("""
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
void fragment() {
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	float hex = 0.5 + 0.5 * sin(UV.x * 90.0 + TIME * 2.0) * sin(UV.y * 60.0 - TIME * 1.5);
	ALBEDO = vec3(0.3, 0.8, 1.0) * (f * 1.6 + hex * 0.05);
}
""")
	_shield.position.y = 0.6
	_shield.visible = false
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shield)


# ----------------------------------------------------------------- driving

func _physics_process(dt: float) -> void:
	_t += dt
	if frozen:
		velocity = Vector3.ZERO
		speed = 0.0
		return
	var on := is_on_floor()
	var s_in := clampf(steer_in, -1.0, 1.0)
	var target := top_speed
	if boost_t > 0.0:
		boost_t -= dt
		target *= 1.0 + 0.42 * boost_power
	if wobble_t > 0.0:
		wobble_t -= dt
		s_in = clampf(s_in + sin(_t * 17.0) * 0.6, -1, 1)
		target *= 0.72
	if splat_t > 0.0:
		splat_t -= dt
	if spin_t > 0.0:
		spin_t -= dt
		s_in = 0.0
		target = 3.0
		drifting = false
	if shield_t > 0.0:
		shield_t -= dt
	bump_t = maxf(0.0, bump_t - dt)
	if finished:
		target *= 0.55
	var acc := ACCEL * (2.2 if boost_t > 0.0 else 1.0)
	speed = move_toward(speed, target, (acc if speed < target else 16.0) * dt)

	# drifting: hold B while turning at speed; let go for a mini-turbo
	if drift_in and not drifting and on and absf(s_in) > 0.3 and speed > 11.0 and spin_t <= 0.0:
		drifting = true
		drift_dir = signf(s_in)
		drift_t = 0.0
		_hop = 0.12
	if drifting and (not drift_in or speed < 7.0 or not on and drift_t > 0.4):
		drifting = false
		if drift_t > DRIFT_ORANGE:
			_boost(1.1, 1.0)
		elif drift_t > DRIFT_BLUE:
			_boost(0.6, 0.8)
	var turn := 0.0
	if drifting:
		drift_t += dt
		# steer tightens / widens the drift but it always turns into the corner
		var k := (s_in * drift_dir + 1.0) * 0.5 # 0 wide .. 1 tight
		turn = drift_dir * TURN * lerpf(0.55, 1.35, k)
	else:
		turn = s_in * TURN * clampf(speed / 9.0, 0.2, 1.0) * (1.0 - 0.3 * clampf(speed / top_speed, 0.0, 1.0))
	if not on:
		turn *= 0.35
	rotate_y(-turn * dt)

	var fwd := -global_basis.z
	var right := global_basis.x
	# drifting slides outwards a little; otherwise tyres grip
	var want_lat := -drift_dir * speed * 0.16 if drifting else 0.0
	lateral = lerpf(lateral, want_lat, 1.0 - exp(-dt * (3.0 if drifting else 9.0)))
	var v := fwd * speed + right * lateral
	if on:
		var n := get_floor_normal()
		v = (v - n * v.dot(n))
		velocity = v - n * 1.5
	else:
		velocity.x = v.x
		velocity.z = v.z
		velocity.y -= GRAVITY * dt
	move_and_slide()
	# bumps: walls slow you; karts push each other apart
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var other := c.get_collider()
		var nrm := c.get_normal()
		if other is Kart:
			var ok := other as Kart
			var push := (global_position - ok.global_position)
			push.y = 0
			if push.length() > 0.01:
				lateral += right.dot(push.normalized()) * 3.0
				ok.lateral -= ok.global_basis.x.dot(push.normalized()) * 3.0
			if bump_t <= 0.0:
				bump_t = 0.3
				Sfx.pin_hit(0.5)
		elif absf(nrm.y) < 0.5:
			var into := -fwd.dot(nrm)
			if into > 0.25:
				speed *= lerpf(0.92, 0.55, clampf(into, 0.0, 1.0))
				drifting = false
				if bump_t <= 0.0:
					bump_t = 0.35
					Sfx.pin_hit(clampf(into, 0.3, 1.0))
			lateral += right.dot(nrm) * 2.0


func _boost(secs: float, power: float) -> void:
	boost_t = maxf(boost_t, secs)
	boost_power = power
	speed = maxf(speed, top_speed * 0.95)


## Boost pad / turbo item.
func boost(secs := 1.4) -> void:
	_boost(secs, 1.0)


## Hit by a rocket, soap or a crash: spin out (unless shielded).
func spin_out() -> bool:
	if shield_t > 0.0:
		shield_t = 0.0
		Fx.sparks(get_parent(), global_position + Vector3(0, 0.8, 0), Color(0.4, 0.85, 1.0), 20)
		return false
	spin_t = 1.1
	drifting = false
	boost_t = 0.0
	return true


func wobble(secs := 1.0) -> void:
	if shield_t > 0.0:
		return
	wobble_t = maxf(wobble_t, secs)


func respawn(xf: Transform3D) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, atan2(-(-xf.basis.z).x, -(-xf.basis.z).z) + PI), xf.origin + Vector3(0, 0.6, 0))
	velocity = Vector3.ZERO
	speed = 0.0
	lateral = 0.0
	drifting = false


# ------------------------------------------------------------------ visuals

func _process(dt: float) -> void:
	if model == null:
		return
	# wheel spin + front wheel steering
	_wheel_spin += speed * dt / 0.14
	_steer_vis = lerpf(_steer_vis, clampf(steer_in, -1, 1) if spin_t <= 0.0 else 0.0, 1.0 - exp(-dt * 10.0))
	for key in _wheels:
		var w: Array = _wheels[key]
		var rest: Transform3D = w[1]
		var spin := Basis(Vector3.RIGHT, -_wheel_spin * 0.14 / float(w[2]))
		var yaw := Basis(Vector3.UP, -_steer_vis * 0.42) if (key as String).ends_with("FL") or (key as String).ends_with("FR") else Basis()
		(w[0] as Node3D).transform = Transform3D(yaw * rest.basis * spin, rest.origin)
	if _sw:
		_sw.transform = Transform3D(_sw_rest.basis * Basis(Vector3.UP, -_steer_vis * 1.6), _sw_rest.origin)
	# body: lean into turns, slide angle while drifting, hop on drift start, spin-out
	_hop = maxf(0.0, _hop - dt * 0.6)
	var hop_y := sin(clampf(_hop / 0.12, 0, 1) * PI) * 0.12 if _hop > 0.0 else 0.0
	var slide := drift_dir * 0.32 if drifting else 0.0
	var yaw_vis := model.rotation.y
	if spin_t > 0.0:
		yaw_vis += dt * 14.0
	else:
		yaw_vis = lerp_angle(yaw_vis, -slide, 1.0 - exp(-dt * 8.0))
	model.rotation = Vector3(0, yaw_vis, lerpf(model.rotation.z, -_steer_vis * 0.05 * clampf(speed / 10.0, 0, 1), 1.0 - exp(-dt * 6.0)))
	model.position.y = hop_y
	# driver hands on the wheel, head into the corner
	if driver and driver.skeleton and _sw:
		var hub := model.global_transform * _sw.transform
		var a := -_steer_vis * 1.6
		var r := 0.12
		var lh := hub * (Basis(Vector3.UP, a) * Vector3(-r, 0, 0))
		var rh := hub * (Basis(Vector3.UP, a) * Vector3(r, 0, 0))
		driver.set_hands(rh, lh, 1.0)
		driver.mood = 1.0 if boost_t > 0.0 else (-1.0 if spin_t > 0.0 else 0.0)
	# effects
	_flame.visible = boost_t > 0.0
	if _flame.visible:
		_flame.scale = Vector3.ONE * (0.8 + 0.4 * sin(_t * 50.0))
	var spark_col := Color(0.3, 0.6, 1.0) if drift_t > DRIFT_BLUE else Color(1.0, 0.95, 0.7)
	if drift_t > DRIFT_ORANGE:
		spark_col = Color(1.0, 0.5, 0.1)
	for p in _sparks:
		p.emitting = drifting and drift_t > 0.15
		p.color = spark_col
	_shield.visible = shield_t > 0.0
