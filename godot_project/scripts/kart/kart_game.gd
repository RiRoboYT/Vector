class_name KartGame
extends Node3D
## Kart racing: up to 4 phones (split screen) + CPU karts to fill a grid of 8
## on the Neon City circuit. Phones are held flat and sideways, screen up:
## dip the right hand to turn right, the left to turn left. The kart drives
## itself; B = drift (let go for a mini-turbo), A = use the power-up.

signal finished(action: String)
signal phone_message(data: Dictionary)

enum Phase { INTRO, COUNTDOWN, RACE, FINISHED, OVER }

const CPU_NAMES := ["Zoe", "Max", "Aiko", "Leo", "Nia", "Omar", "Ivy", "Ravi"]
const CPU_COLORS := [Color("31b8e8"), Color("ff6b5a"), Color("4cc76a"), Color("ffb020"), Color("a77cf0"), Color("ff7fb5"), Color("2fc4b2"), Color("8a6a4f")]
const GRID := 8
const STEER_TILT := 28.0 # degrees of tilt for full lock

var roster: Players
var laps := 3
var difficulty := 1 # 0 easy, 1 normal, 2 hard

var track: KartTrack
var items: KartItems
var karts: Array[Kart] = []
var humans: Array[Kart] = []
var hud: KartHud
var camera: Camera3D
var replay: Replay
var phase := Phase.INTRO
var race_time := 0.0
var finish_order: Array[Kart] = []

var _t := 0.0
var _cams: Array[Camera3D] = []
var _cam_state: Array = [] # per human: [pos, look]
var _split_layer: CanvasLayer
var _vp_rects: Array[Rect2] = []
var _drift_held := {} # pid -> bool
var _steer_smooth := {} # pid -> float
var _ai := {} # kart -> {lane, lane_t, use_t, drift_t}
var _wrong_t := {}
var _stuck_t := {}
var _beep := -1
var _end_t := -1.0
var _last_leader: Kart


func _ready() -> void:
	track = KartTrack.new()
	add_child(track)
	await get_tree().process_frame
	_make_karts()
	items = KartItems.new()
	items.track = track
	items.karts = karts
	add_child(items)
	items.hit.connect(_on_item_hit)
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.far = 900.0
	add_child(camera)
	camera.current = true
	_setup_views()
	hud = KartHud.new()
	hud.game = self
	add_child(hud)
	hud.play_again.connect(func(): finished.emit("again"))
	hud.to_menu.connect(func(): finished.emit("menu"))
	if roster:
		roster.phone_button.connect(_on_button)
	for k in humans:
		_msg(k.pid, {"type": "layout", "mode": "kart"})
		_msg(k.pid, {"type": "hint", "text": "Hold the phone flat and sideways. Dip a hand to steer!"})
	replay = Replay.new()
	replay.camera = camera if humans.size() <= 1 else _cams[0]
	add_child(replay)
	for k in karts:
		replay.track(k)
		replay.track_toon(k.driver)
	phase = Phase.INTRO
	_t = 0.0


func _make_karts() -> void:
	var people: Array = []
	if roster and not OS.get_cmdline_user_args().has("--cpu-vs-cpu"):
		var seen := {}
		for p in roster.players:
			if seen.has(p.pid):
				continue # one kart per phone
			seen[p.pid] = true
			people.append(p)
			if people.size() == 4:
				break
	var used_colors: Array = []
	for p in people:
		used_colors.append(p.color)
	var cpu_i := 0
	for i in GRID:
		var k := Kart.new()
		if i < people.size():
			var p: Players.Player = people[i]
			k.racer_name = p.name
			k.pid = p.pid
			k.color = p.color
			k.look_seed = Character.seed_for(p.name)
		else:
			while CPU_COLORS[cpu_i % CPU_COLORS.size()] in used_colors and cpu_i < 16:
				cpu_i += 1
			k.racer_name = CPU_NAMES[cpu_i % CPU_NAMES.size()]
			k.color = CPU_COLORS[cpu_i % CPU_COLORS.size()]
			k.look_seed = 500 + cpu_i * 37
			k.top_speed = Kart.TOP_SPEED * [0.86, 0.93, 0.99][difficulty]
			cpu_i += 1
		k.accent = Color("ffd23c") if k.color.get_luminance() < 0.6 else Color("2b2f45")
		add_child(k)
		# 2-wide staggered grid behind the line; humans start at the back
		var row := i if people.is_empty() else (GRID - people.size() + i if i < people.size() else i - people.size())
		var s := track.length - 9.0 - row * 4.2
		var f := track.frame(s)
		var lat := (-2.6 if row % 2 == 0 else 2.6)
		k.global_transform = Transform3D(Basis(Vector3.UP, atan2(f.basis.z.x, f.basis.z.z)), f.origin + f.basis.x * lat + Vector3(0, 0.3, 0))
		k.progress = s
		k.lap = 0
		karts.append(k)
		if k.pid != "":
			humans.append(k)
		if k.pid == "" or OS.get_cmdline_user_args().has("--autodrive"):
			_ai[k] = {"lane": lat, "lane_t": randf_range(2, 5), "use_t": 0.0, "drift_t": 0.0}


func is_human(k: Kart) -> bool:
	return k.pid != ""


# ----------------------------------------------------------------- views

func _setup_views() -> void:
	var n := humans.size()
	_cams.clear()
	_cam_state.clear()
	if n <= 1:
		_vp_rects = [Rect2(Vector2.ZERO, Vector2(1, 1))]
		_cams.append(camera)
		_cam_state.append([Vector3.ZERO, Vector3.ZERO])
		return
	_split_layer = CanvasLayer.new()
	_split_layer.layer = -1
	add_child(_split_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_split_layer.add_child(bg)
	var world := get_viewport().find_world_3d()
	var rects: Array[Rect2] = []
	if n == 2:
		rects = [Rect2(0, 0, 1, 0.5), Rect2(0, 0.5, 1, 0.5)]
	else:
		rects = [Rect2(0, 0, 0.5, 0.5), Rect2(0.5, 0, 0.5, 0.5), Rect2(0, 0.5, 0.5, 0.5), Rect2(0.5, 0.5, 0.5, 0.5)]
	_vp_rects = rects
	for i in n:
		var c := SubViewportContainer.new()
		c.stretch = true
		c.anchor_left = rects[i].position.x
		c.anchor_top = rects[i].position.y
		c.anchor_right = rects[i].end.x
		c.anchor_bottom = rects[i].end.y
		c.offset_left = 3 if rects[i].position.x > 0.0 else 0
		c.offset_top = 3 if rects[i].position.y > 0.0 else 0
		_split_layer.add_child(c)
		var vp := SubViewport.new()
		vp.world_3d = world
		Look.apply_viewport(vp)
		vp.msaa_3d = Viewport.MSAA_DISABLED if n > 2 else Viewport.MSAA_2X
		c.add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 70.0
		cam.far = 700.0 if n > 2 else 900.0
		vp.add_child(cam)
		cam.current = true
		_cams.append(cam)
		_cam_state.append([Vector3.ZERO, Vector3.ZERO])
	get_viewport().disable_3d = true


## Screen rect (0..1) of human i's view (for the HUD).
func view_rect(i: int) -> Rect2:
	return _vp_rects[i] if i < _vp_rects.size() else Rect2(0, 0, 1, 1)


func _update_cameras(dt: float) -> void:
	var follow: Array[Kart] = humans.duplicate()
	if follow.is_empty():
		follow = [_leader()]
	for i in mini(follow.size(), _cams.size()):
		var k := follow[i]
		var back := k.global_basis.z
		back.y = 0
		back = back.normalized()
		var want := k.global_position + back * 5.3 + Vector3(0, 2.15, 0)
		var look := k.global_position - back * 4.0 + Vector3(0, 0.75, 0)
		if phase == Phase.INTRO:
			# swoop in from high above the grid
			var a := clampf(_t / 2.6, 0.0, 1.0)
			want = want.lerp(k.global_position + back * 22.0 + Vector3(0, 14.0, 0), 1.0 - ease(a, 0.5))
		# don't let walls or buildings come between the camera and the kart
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(k.global_position + Vector3(0, 1.0, 0), want, 2)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			want = (hit.position as Vector3) + (k.global_position + Vector3(0, 1.0, 0) - (hit.position as Vector3)).normalized() * 0.4 + Vector3(0, 0.6, 0)
		var st: Array = _cam_state[i]
		if st[0] == Vector3.ZERO:
			st[0] = want
			st[1] = look
		var kk := 1.0 - exp(-dt * 7.5)
		st[0] = (st[0] as Vector3).lerp(want, kk)
		st[1] = (st[1] as Vector3).lerp(look, 1.0 - exp(-dt * 10.0))
		var cam := _cams[i]
		cam.look_at_from_position(st[0], st[1])
		var fov_want := 72.0 + (9.0 if k.boost_t > 0.0 else 0.0) + clampf(k.speed / Kart.TOP_SPEED, 0, 1) * 4.0
		cam.fov = lerpf(cam.fov, fov_want, 1.0 - exp(-dt * 4.0))


func _leader() -> Kart:
	var best := karts[0]
	for k in karts:
		if k.place < best.place:
			best = k
	return best


# --------------------------------------------------------------- the race

func _process(dt: float) -> void:
	_t += dt
	match phase:
		Phase.INTRO:
			if _t > 2.6:
				phase = Phase.COUNTDOWN
				_t = 0.0
		Phase.COUNTDOWN:
			var n := 3 - int(floor(_t))
			if n != _beep and n >= 1:
				_beep = n
				Sfx.play("beep", 0.8, 1.0)
				hud.big(str(n))
				for k in humans:
					_msg(k.pid, {"type": "haptic", "p": "tick"})
			if _t >= 3.0:
				phase = Phase.RACE
				_t = 0.0
				Sfx.play("go", 0.9, 1.0)
				hud.big("GO!")
				for k in karts:
					k.frozen = false
				for k in humans:
					_msg(k.pid, {"type": "haptic", "p": "strong"})
		Phase.RACE, Phase.FINISHED:
			race_time += dt
			_drive_inputs(dt)
			_race_logic(dt)
			if phase == Phase.FINISHED and _end_t >= 0.0:
				_end_t += dt
				if _end_t > 4.0 and phase != Phase.OVER:
					_show_results()
	_update_cameras(dt)
	_update_engine_audio()


func _drive_inputs(dt: float) -> void:
	if roster:
		for k in humans:
			var ph: Players.Phone = roster.phones.get(k.pid)
			if ph and ph.get_meta("center_request", false):
				ph.set_meta("center_request", false)
				center_phone(k.pid)
	for k in karts:
		if k.finished and is_human(k):
			k.steer_in = _ai_steer(k)
			k.drift_in = false
			continue
		if is_human(k) and OS.get_cmdline_user_args().has("--autodrive"): # test helper
			_ai_drive(k, dt)
		elif is_human(k):
			k.steer_in = _phone_steer(k, dt)
			k.drift_in = bool(_drift_held.get(k.pid, false))
			if k.pid == "keyboard":
				k.steer_in = Input.get_axis("ui_left", "ui_right")
				k.drift_in = Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT)
		else:
			_ai_drive(k, dt)


## Phone held flat and sideways: dipping the right hand down steers right.
func _phone_steer(k: Kart, dt: float) -> float:
	if roster == null or not roster.phones.has(k.pid):
		return 0.0
	var ph: Players.Phone = roster.phones[k.pid]
	if not ph.motion.has_data:
		return 0.0
	var beta := deg_to_rad(ph.motion.raw_orientation.y)
	var axis := float(ph.get_meta("kart_axis", -1.0))
	var raw := -axis * sin(beta) / sin(deg_to_rad(STEER_TILT))
	raw -= float(ph.get_meta("kart_center", 0.0))
	var s := clampf(raw, -1.0, 1.0)
	s = 0.0 if absf(s) < 0.07 else signf(s) * (absf(s) - 0.07) / 0.93
	var prev := float(_steer_smooth.get(k.pid, 0.0))
	var out := lerpf(prev, s, 1.0 - exp(-dt * 16.0))
	_steer_smooth[k.pid] = out
	return out


## Phone "Center" button while racing: the current tilt becomes straight ahead.
func center_phone(pid: String) -> void:
	if roster == null or not roster.phones.has(pid):
		return
	var ph: Players.Phone = roster.phones[pid]
	var beta := deg_to_rad(ph.motion.raw_orientation.y)
	var axis := float(ph.get_meta("kart_axis", -1.0))
	ph.set_meta("kart_center", -axis * sin(beta) / sin(deg_to_rad(STEER_TILT)))


func _on_button(pid: String, id: String, down: bool) -> void:
	if id == Pad.B:
		_drift_held[pid] = down
	elif id == Pad.A and down and phase == Phase.RACE:
		for k in humans:
			if k.pid == pid and not k.finished:
				items.use(k)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and phase == Phase.RACE:
		if event.keycode == KEY_Z or event.keycode == KEY_ENTER:
			for k in humans:
				if k.pid == "keyboard":
					items.use(k)


# -------------------------------------------------------------------- CPU

func _ai_steer(k: Kart) -> float:
	var look := 7.0 + k.speed * 0.55
	var f := track.frame(k.progress + look)
	var st: Dictionary = _ai.get(k, {"lane": 0.0})
	var target := f.origin + f.basis.x * float(st.get("lane", 0.0))
	var local := k.global_transform.affine_inverse() * target
	return clampf(atan2(local.x, -local.z) * 2.6, -1.0, 1.0)


func _ai_drive(k: Kart, dt: float) -> void:
	var st: Dictionary = _ai[k]
	st.lane_t -= dt
	if st.lane_t <= 0.0:
		st.lane_t = randf_range(2.5, 6.0)
		st.lane = randf_range(-3.2, 3.2)
	# go round a kart right in front
	for o in karts:
		if o != k:
			var rel := k.global_transform.affine_inverse() * o.global_position
			if rel.z < -1.0 and rel.z > -7.0 and absf(rel.x) < 1.6:
				st.lane = clampf(float(st.lane) + (2.5 if rel.x < 0.0 else -2.5), -4.5, 4.5)
	k.steer_in = _ai_steer(k)
	# drift through the sharper corners
	var bend := absf(track.turn_at(k.progress + 6.0, 18.0))
	if not k.drifting and bend > 0.035 and k.speed > 15.0 and absf(k.steer_in) > 0.45:
		st.drift_t = randf_range(1.0, 2.0)
	st.drift_t -= dt
	k.drift_in = st.drift_t > 0.0
	# rubber band: keep the field together a little
	var lead_d := _distance(_leader())
	var mine := _distance(k)
	var base: float = Kart.TOP_SPEED * [0.86, 0.93, 0.99][difficulty]
	var band := 1.0
	if not humans.is_empty():
		var best_h := -INF
		for h in humans:
			best_h = maxf(best_h, _distance(h))
		if mine < best_h - 60.0:
			band = 1.07
		elif mine > best_h + 45.0:
			band = 0.92
	elif mine < lead_d - 80.0:
		band = 1.05
	k.top_speed = base * band
	# items
	if k.item != "":
		st.use_t += dt
		if st.use_t > 1.0 and _ai_wants(k):
			items.use(k)
			st.use_t = 0.0
	_ai[k] = st


func _ai_wants(k: Kart) -> bool:
	match k.item:
		"turbo":
			return absf(track.turn_at(k.progress, 30.0)) < 0.012
		"shield":
			return true
		"rocket":
			return k.place > 1
		"pie", "honk":
			for o in karts:
				if o != k:
					var rel := k.global_transform.affine_inverse() * o.global_position
					if k.item == "pie" and rel.z < -2.0 and rel.z > -28.0 and absf(rel.x) < 3.0:
						return true
					if k.item == "honk" and rel.length() < 8.5:
						return true
			return randf() < 0.002
		"soap":
			for o in karts:
				if o != k:
					var rel := k.global_transform.affine_inverse() * o.global_position
					if rel.z > 2.0 and rel.z < 22.0:
						return true
			return randf() < 0.003
	return false


# ------------------------------------------------------------- race logic

func _distance(k: Kart) -> float:
	return (k.lap - 1) * track.length + k.progress


func _race_logic(dt: float) -> void:
	var L := track.length
	for k in karts:
		var s := track.progress(k.global_position)
		if k.progress > L * 0.8 and s < L * 0.2:
			k.lap += 1
			if k.lap > laps and not k.finished:
				_finish(k)
			elif k.lap >= 2 and is_human(k):
				hud.lap_banner(k, "FINAL LAP!" if k.lap == laps else "LAP %d" % k.lap)
				if k.lap == laps:
					Sfx.play("go", 0.6, 1.3)
		elif k.progress < L * 0.2 and s > L * 0.8:
			k.lap -= 1
		k.progress = s
		var f := track.frame(s)
		k.lateral_offset = (k.global_position - f.origin).dot(f.basis.x)
		if track.on_boost(s, k.lateral_offset) and k.boost_t < 0.2 and k.spin_t <= 0.0:
			k.boost(1.2)
			Sfx.play("boost", 0.7 if is_human(k) else 0.25, 1.1)
		# fell off / stuck / driving the wrong way
		if k.global_position.y < f.origin.y - 4.0:
			k.respawn(f)
		var fwd := -k.global_basis.z
		var tan := -f.basis.z
		if not k.frozen and k.speed < 2.0 and k.spin_t <= 0.0:
			_stuck_t[k] = float(_stuck_t.get(k, 0.0)) + dt
			if float(_stuck_t[k]) > 2.5:
				_stuck_t[k] = 0.0
				k.respawn(f)
		else:
			_stuck_t[k] = 0.0
		if fwd.dot(tan) < -0.3 and k.speed > 3.0:
			_wrong_t[k] = float(_wrong_t.get(k, 0.0)) + dt
		else:
			_wrong_t[k] = 0.0
	# places: finishers in order, then by distance
	var order: Array[Kart] = karts.duplicate()
	order.sort_custom(func(a: Kart, b: Kart) -> bool:
		if a.finished != b.finished:
			return a.finished
		if a.finished:
			return finish_order.find(a) < finish_order.find(b)
		return _distance(a) > _distance(b))
	for i in order.size():
		order[i].place = i + 1
	# a highlight when the lead changes on the final lap
	var lead := order[0]
	if _last_leader and lead != _last_leader and lead.lap >= laps and not lead.finished:
		replay.mark(2.6, "%s takes the lead!" % lead.racer_name)
	_last_leader = lead


func wrong_way(k: Kart) -> bool:
	return float(_wrong_t.get(k, 0.0)) > 1.2


func _finish(k: Kart) -> void:
	k.finished = true
	k.finish_time = race_time
	finish_order.append(k)
	if finish_order.size() == 1:
		replay.mark(3.0, "%s wins!" % k.racer_name)
		Crowd.cheer(1.0)
	if is_human(k):
		hud.lap_banner(k, "FINISHED  %s" % KartHud.ordinal(finish_order.size()))
		Sfx.play("go", 0.8, 0.8)
		k.driver.react("cheer" if finish_order.size() <= 3 else "sad", 3.0)
		_msg(k.pid, {"type": "haptic", "p": "strong"})
	var all_humans := true
	for h in humans:
		all_humans = all_humans and h.finished
	if (all_humans and not humans.is_empty()) or (humans.is_empty() and finish_order.size() >= 3):
		if phase == Phase.RACE:
			phase = Phase.FINISHED
			_end_t = 0.0


func _show_results() -> void:
	phase = Phase.OVER
	# everyone still racing gets a place by distance
	var rest: Array[Kart] = []
	for k in karts:
		if not k.finished:
			rest.append(k)
	rest.sort_custom(func(a: Kart, b: Kart) -> bool: return _distance(a) > _distance(b))
	for k in rest:
		k.finished = true
		k.finish_time = -1.0
		finish_order.append(k)
	var names: Array = []
	for k in humans:
		names.append(k.racer_name)
	SessionStats.match_result("Kart", names, [finish_order[0].racer_name] if is_human(finish_order[0]) else [])
	for k in humans:
		if finish_order.find(k) < 3:
			SessionStats.add("Kart", "podiums", k.racer_name)
	for k in humans:
		_msg(k.pid, {"type": "layout", "mode": "pad"})
	_msg_all({"type": "hint", "text": "Point and press A"})
	replay.play_best(func():
		Pad.pointer_visible = true
		hud.show_results())


func _on_item_hit(attacker: Kart, victim: Kart, item: String) -> void:
	replay.mark(2.0 + (0.5 if item == "rocket" else 0.0), "%s %s %s!" % [attacker.racer_name, {"rocket": "rockets", "pie": "pies", "soap": "soaps", "honk": "honks at"}.get(item, "hits"), victim.racer_name])
	if is_human(victim):
		_msg(victim.pid, {"type": "haptic", "p": "out"})
	if is_human(attacker):
		_msg(attacker.pid, {"type": "haptic", "p": "hit"})


# ---------------------------------------------------------------- engines

var _engines := {}


func _update_engine_audio() -> void:
	for k in humans:
		if not _engines.has(k):
			_engines[k] = Sfx.loop_player("engine", 0.35)
		var p: AudioStreamPlayer = _engines[k]
		if p:
			p.pitch_scale = 0.7 + clampf(k.speed / Kart.TOP_SPEED, 0.0, 1.4) * 0.9
			p.volume_db = linear_to_db((0.18 if k.frozen else 0.3) / sqrt(float(humans.size())))


func _exit_tree() -> void:
	for p in _engines.values():
		if is_instance_valid(p):
			p.queue_free()


# ------------------------------------------------------------------ misc

func _msg(pid: String, data: Dictionary) -> void:
	if pid == "" or pid == "keyboard":
		return
	var d := data.duplicate()
	d["to"] = pid
	phone_message.emit(d)


func _msg_all(data: Dictionary) -> void:
	var d := data.duplicate()
	d["to"] = "*"
	phone_message.emit(d)


func skippable() -> bool:
	return phase == Phase.INTRO or (replay != null and replay.playing)


func skip() -> void:
	if replay and replay.playing:
		replay.skip()
	elif phase == Phase.INTRO:
		_t = 99.0
