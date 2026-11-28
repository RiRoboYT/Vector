class_name TTBall
extends Node3D
## Table tennis ball (40 mm, 2.7 g) with its own physics at 480 Hz:
##   strong air drag, Magnus force from a full 3D spin vector (topspin dips,
##   backspin floats, sidespin curves), a table bounce where the spin grips the
##   surface (topspin kicks forward, backspin checks), the net, and the floor.
## Table: centred at the origin, top surface at y = 0.76, length along z
## (ends at z = +-1.37), width along x (+-0.7625), net along z = 0.

signal bounced_table(pos: Vector3)
signal bounced_floor(pos: Vector3)
signal hit_net(pos: Vector3)

const RADIUS := 0.02
const G := Vector3(0, -9.81, 0)
const DRAG_K := 0.14 # 0.5*rho*Cd*A/m
const MAGNUS_K := 0.0028 # a = K * (w x v), w in rad/s
const SUBSTEPS := 4
const TABLE_Y := 0.76
const HALF_L := 1.37
const HALF_W := 0.7625
const NET_H := 0.1525
const NET_HALF_W := 0.915
const E_TABLE := 0.89
const MU_TABLE := 0.4

enum Mode { HELD, FLYING, DEAD }

var mode := Mode.HELD
var vel := Vector3.ZERO
var spin := Vector3.ZERO # angular velocity, rad/s
var table_bounces := 0 # since the last hit
var trail: CricketBall.Trail
var _mesh: MeshInstance3D
var _shadow: MeshInstance3D


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = RADIUS * 1.5 # drawn a little larger so it reads on a TV
	sm.height = RADIUS * 3.0
	_mesh.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.62, 0.18)
	m.roughness = 0.35
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.15)
	m.emission_energy_multiplier = 0.25
	_mesh.material_override = m
	add_child(_mesh)
	trail = CricketBall.Trail.new()
	add_child(trail)
	_shadow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	q.orientation = PlaneMesh.FACE_Y
	_shadow.mesh = q
	_shadow.material_override = CricketField._shader_mat("""
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.0, 0.03, 0.1);
	ALPHA = (1.0 - smoothstep(0.3, 1.0, d)) * 0.5;
}
""")
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	add_child(_shadow)


func hold(at: Vector3) -> void:
	mode = Mode.HELD
	global_position = at
	vel = Vector3.ZERO
	spin = Vector3.ZERO


func launch(from: Vector3, v: Vector3, w: Vector3) -> void:
	global_position = from
	vel = v
	spin = w
	table_bounces = 0
	mode = Mode.FLYING
	trail.clear()


func kill() -> void:
	mode = Mode.DEAD


func _process(_d: float) -> void:
	var p := global_position
	_shadow.visible = mode != Mode.DEAD
	var on_table := absf(p.x) < HALF_W and absf(p.z) < HALF_L
	var gy := TABLE_Y if on_table and p.y > TABLE_Y - 0.01 else 0.0
	_shadow.global_position = Vector3(p.x, gy + 0.003, p.z)
	var k := clampf(1.0 - (p.y - gy) / 1.5, 0.35, 1.0)
	_shadow.scale = Vector3(k, 1, k)


func _physics_process(delta: float) -> void:
	if mode != Mode.FLYING:
		return
	var h := delta / SUBSTEPS
	for i in SUBSTEPS:
		var st := step(global_position, vel, spin, h, true)
		global_position = st[0]
		vel = st[1]
		spin = st[2]
		if mode != Mode.FLYING:
			break
	if spin.length() > 1.0:
		_mesh.rotate(spin.normalized(), spin.length() * delta * 0.25)
	trail.add_point(global_position, vel.length() * 2.5)


## Top spin axis for a ball travelling along `dir` (horizontal): w = s * axis.
static func topspin_axis(dir: Vector3) -> Vector3:
	var d := Vector3(dir.x, 0, dir.z).normalized()
	return Vector3.UP.cross(d)


static func accel(v: Vector3, w: Vector3) -> Vector3:
	return G - v * v.length() * DRAG_K + w.cross(v) * MAGNUS_K


## One integration step; `live` = emit events and count bounces.
func step(p: Vector3, v: Vector3, w: Vector3, h: float, live: bool) -> Array:
	var p0 := p
	v += accel(v, w) * h
	p += v * h
	w *= 1.0 - 0.15 * h # spin decays slowly in the air
	# net
	if signf(p0.z) != signf(p.z) and absf(p.x) < NET_HALF_W and p.y < TABLE_Y + NET_H + RADIUS and p.y > TABLE_Y - 0.05:
		var top := TABLE_Y + NET_H
		var t := p0.z / (p0.z - p.z)
		var yc := lerpf(p0.y, p.y, t)
		if yc < top + RADIUS:
			if yc > top - RADIUS * 0.8 and v.y > -3.0:
				# clipped the tape: pops up, loses pace, may roll over
				v = Vector3(v.x * 0.4, absf(v.y) * 0.4 + 0.8, v.z * (0.3 if randf() < 0.55 else -0.2))
				p = Vector3(p.x, top + RADIUS + 0.005, signf(v.z) * 0.01)
			else:
				v = Vector3(v.x * 0.2, minf(v.y, 0.0), -v.z * 0.1)
				p = Vector3(p.x, yc, signf(p0.z) * 0.012)
				w *= 0.3
			if live:
				hit_net.emit(p)
	# table top
	var surf := TABLE_Y + RADIUS
	if v.y < 0.0 and p.y < surf and p0.y >= surf - 0.002 and absf(p.x) <= HALF_W and absf(p.z) <= HALF_L:
		p.y = surf
		var res := _bounce(v, w, E_TABLE, MU_TABLE)
		v = res[0]
		w = res[1]
		if live:
			table_bounces += 1
			bounced_table.emit(p)
	# floor
	if v.y < 0.0 and p.y < RADIUS:
		p.y = RADIUS
		var res2 := _bounce(v, w, 0.78, 0.35)
		v = res2[0]
		w = res2[1]
		if live:
			bounced_floor.emit(p)
		if absf(v.y) < 0.3:
			v.y = 0.0
	if p.y <= RADIUS + 0.0005 and absf(v.y) < 0.01:
		v *= maxf(0.0, 1.0 - 2.0 * h)
	return [p, v, w]


## Bounce off a horizontal surface with Coulomb friction (thin-shell sphere).
static func _bounce(v: Vector3, w: Vector3, e: float, mu: float) -> Array:
	var n := Vector3.UP
	var vn := v.dot(n)
	var vt := v - n * vn
	# velocity of the contact point
	var vc := vt + w.cross(-n * RADIUS)
	# rolling would need dv = -0.4 * vc (hollow sphere); friction limits it
	var dv := -vc * 0.4
	var max_dv := mu * (1.0 + e) * absf(vn)
	if dv.length() > max_dv:
		dv = dv.normalized() * max_dv
	var vt2 := vt + dv
	var dw := -(n.cross(dv)) * (1.5 / RADIUS)
	return [vt2 - n * vn * e, w + dw]


## Positions every dt for t_max seconds (no events).
func predict(t_max: float, dt := 0.01) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var p := global_position
	var v := vel
	var w := spin
	var t := 0.0
	while t < t_max:
		for i in 4:
			var st := step(p, v, w, dt / 4.0, false)
			p = st[0]
			v = st[1]
			w = st[2]
		t += dt
		out.append(p)
	return out


## Where a shot first touches the table top (or anything else).
## Returns {pos, on_table, net_ok, t}.
static func simulate_landing(from: Vector3, v: Vector3, w: Vector3) -> Dictionary:
	var p := from
	var h := 1.0 / 480.0
	var net_ok := true
	for i in 1500:
		var p0 := p
		v += accel(v, w) * h
		p += v * h
		if signf(p0.z) != signf(p.z) and absf(p.x) < NET_HALF_W:
			var t := p0.z / (p0.z - p.z)
			if lerpf(p0.y, p.y, t) < TABLE_Y + NET_H + RADIUS:
				net_ok = false
		var on := absf(p.x) <= HALF_W and absf(p.z) <= HALF_L
		if (on and p.y <= TABLE_Y + RADIUS and p0.y > TABLE_Y + RADIUS) or p.y <= RADIUS:
			return {"pos": p, "on_table": on and p.y > TABLE_Y, "net_ok": net_ok, "t": i * h}
	return {"pos": p, "on_table": false, "net_ok": net_ok, "t": 1500 * h}


## Launch velocity so a shot from `from` lands on `target` (table top) at
## `speed` with spin `w`. Bisection on the elevation. Returns {v, ok}.
static func solve_shot(from: Vector3, target: Vector3, speed: float, w: Vector3) -> Dictionary:
	var flat := Vector3(target.x - from.x, 0, target.z - from.z)
	var want := flat.length()
	var dir := flat / maxf(want, 0.001)
	var lo := deg_to_rad(-25.0)
	var hi := deg_to_rad(60.0)
	var v := dir * speed
	var res := {}
	for k in 26:
		var mid := (lo + hi) * 0.5
		v = (dir * cos(mid) + Vector3.UP * sin(mid)) * speed
		res = simulate_landing(from, v, w)
		var got: float = Vector3(res.pos.x - from.x, 0, res.pos.z - from.z).dot(dir)
		# landing below the table height (fell short / over the end) still
		# measures range along the shot direction
		if got < want:
			lo = mid
		else:
			hi = mid
	return {"v": v, "ok": res.get("net_ok", true) and res.get("on_table", false)}
