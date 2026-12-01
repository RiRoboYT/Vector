class_name KartHud
extends CanvasLayer
## Kart race HUD: per player (one panel per split-screen view) place, lap,
## time, power-up slot (with roulette), pie splats, "wrong way", lap
## banners; shared countdown, mini-map and the results board.

signal play_again
signal to_menu

var game: KartGame
var _view: View
var _big := ""
var _big_t := 0.0
var _banners := {} # kart -> [text, t]
var _final: Control
var _again: PillButton
var _menu: PillButton
var results := false


static func ordinal(n: int) -> String:
	var suf := "th"
	if n % 100 < 11 or n % 100 > 13:
		suf = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return "%d%s" % [n, suf]


func _ready() -> void:
	layer = 5
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_view = View.new()
	_view.hud = self
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_view)
	_final = Control.new()
	_final.set_anchors_preset(Control.PRESET_FULL_RECT)
	_final.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_final.visible = false
	root.add_child(_final)
	_again = PillButton.new("Race Again", Vector2(260, 78))
	_again.pressed.connect(func(): play_again.emit())
	_final.add_child(_again)
	_menu = PillButton.new("Menu", Vector2(240, 78))
	_menu.pressed.connect(func(): to_menu.emit())
	_final.add_child(_menu)


func big(t: String) -> void:
	_big = t
	_big_t = 0.9


func lap_banner(k: Kart, t: String) -> void:
	_banners[k] = [t, 2.2]


func show_results() -> void:
	results = true
	add_child(Confetti.new())
	_final.visible = true


func _process(delta: float) -> void:
	_big_t -= delta
	for k in _banners.keys():
		_banners[k][1] -= delta
		if _banners[k][1] <= 0.0:
			_banners.erase(k)
	if _final.visible:
		var vs := _final.size
		_again.position = Vector2(vs.x * 0.5 - 280, vs.y - 140)
		_menu.position = Vector2(vs.x * 0.5 + 20, vs.y - 140)
	_view.queue_redraw()


class View:
	extends Control
	var hud: KartHud
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(d: float) -> void:
		_t += d

	func _draw() -> void:
		var g := hud.game
		if g == null:
			return
		if hud.results:
			_draw_results(g)
			return
		if g.humans.is_empty():
			_panel(g, g._leader(), Rect2(Vector2.ZERO, size), true)
		for i in g.humans.size():
			var r := g.view_rect(i)
			_panel(g, g.humans[i], Rect2(r.position * size, r.size * size), g.humans.size() <= 1)
		if g.humans.size() == 3:
			var r4 := g.view_rect(3)
			_minimap(g, Rect2(r4.position * size, r4.size * size).grow(-30), true)
		elif g.humans.size() <= 1:
			_minimap(g, Rect2(Vector2(size.x - 300, 110), Vector2(270, 270)), false)
		if hud._big_t > 0.0:
			var f := UI.bold()
			var a := clampf(hud._big_t / 0.25, 0.0, 1.0)
			var sc := 1.0 + (0.9 - hud._big_t) * 0.6
			var fs := int(170 * sc)
			var w := f.get_string_size(hud._big, 0, -1, fs).x
			var col := Color("ffd23c") if hud._big == "GO!" else UI.WHITE
			draw_string_outline(f, Vector2(size.x * 0.5 - w * 0.5, size.y * 0.5 + fs * 0.35), hud._big, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 22, Color(0.1, 0.12, 0.25, a))
			draw_string(f, Vector2(size.x * 0.5 - w * 0.5, size.y * 0.5 + fs * 0.35), hud._big, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, a))

	func _panel(g: KartGame, k: Kart, r: Rect2, big_screen: bool) -> void:
		var f := UI.bold()
		var s := 1.0 if big_screen else 0.72
		# pie splat over this player's view
		if k.splat_t > 0.0:
			var a := clampf(k.splat_t / 0.8, 0.0, 1.0)
			var rng := RandomNumberGenerator.new()
			rng.seed = k.get_instance_id()
			for i in 9:
				var c := r.position + Vector2(rng.randf_range(0.15, 0.85) * r.size.x, rng.randf_range(0.2, 0.8) * r.size.y)
				var rad := rng.randf_range(0.12, 0.24) * r.size.y
				draw_circle(c, rad, Color(1.0, 0.97, 0.88, 0.92 * a))
				for j in 6:
					var ang := rng.randf() * TAU
					draw_circle(c + Vector2(cos(ang), sin(ang)) * rad * 0.95, rad * rng.randf_range(0.2, 0.35), Color(1.0, 0.95, 0.85, 0.9 * a))
			draw_circle(r.get_center() + Vector2(-r.size.x * 0.12, -r.size.y * 0.1), 12 * s, Color(0.85, 0.05, 0.1, a))
		# place (bottom right)
		var place := KartHud.ordinal(k.place)
		var pf := int(120 * s)
		var pw := f.get_string_size(place, 0, -1, pf).x
		var ppos := Vector2(r.end.x - pw - 34 * s, r.end.y - 34 * s)
		var pcol: Color = [Color("ffd23c"), Color("dfe6ee"), Color("e8a15a")][k.place - 1] if k.place <= 3 else UI.WHITE
		draw_string_outline(f, ppos, place, HORIZONTAL_ALIGNMENT_LEFT, -1, pf, int(18 * s), Color(0.08, 0.1, 0.2))
		draw_string(f, ppos, place, HORIZONTAL_ALIGNMENT_LEFT, -1, pf, pcol)
		# lap + time (top left)
		var lap := "LAP %d/%d" % [clampi(k.lap, 1, g.laps), g.laps]
		var lp := r.position + Vector2(28 * s, 64 * s)
		draw_string_outline(f, lp, lap, HORIZONTAL_ALIGNMENT_LEFT, -1, int(44 * s), int(12 * s), Color(0.08, 0.1, 0.2))
		draw_string(f, lp, lap, HORIZONTAL_ALIGNMENT_LEFT, -1, int(44 * s), UI.WHITE)
		var tt := _time(k.finish_time if k.finished else g.race_time)
		draw_string_outline(f, lp + Vector2(0, 44 * s), tt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(30 * s), int(10 * s), Color(0.08, 0.1, 0.2))
		draw_string(f, lp + Vector2(0, 44 * s), tt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(30 * s), Color("bfe9f8"))
		# name tag (split screen)
		if not big_screen:
			draw_string_outline(f, Vector2(r.position.x + 28 * s, r.end.y - 30 * s), k.racer_name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(34 * s), int(10 * s), Color(0.08, 0.1, 0.2))
			draw_string(f, Vector2(r.position.x + 28 * s, r.end.y - 30 * s), k.racer_name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(34 * s), k.color.lightened(0.3))
		# item slot (top centre)
		var ic := Vector2(r.get_center().x, r.position.y + 70 * s)
		var rad2 := 50.0 * s
		var item := k.item
		if k.roulette_t > 0.0:
			item = KartItems.ITEMS[int(_t * 14.0) % KartItems.ITEMS.size()]
		if item != "":
			# power-up in hand: bright slot + "A" hint
			draw_circle(ic, rad2 + 6 * s, Color(0.05, 0.06, 0.12, 0.8))
			draw_arc(ic, rad2 + 6 * s, 0, TAU, 48, Color(1, 1, 1, 0.95), 4.0 * s, true)
			_icon(item, ic, rad2 * 0.8)
			if k.roulette_t <= 0.0:
				var bc := ic + Vector2(rad2 * 0.85, rad2 * 0.85)
				draw_circle(bc, 17 * s, UI.WHITE)
				draw_arc(bc, 17 * s, 0, TAU, 24, UI.BLUE, 3.0 * s, true)
				draw_string(f, bc + Vector2(-7 * s, 8 * s), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * s), UI.BLUE_DARK)
		else:
			# empty: small faded slot with a crate hint
			var er := rad2 * 0.62
			draw_circle(ic, er, Color(0.05, 0.06, 0.12, 0.35))
			for k2 in 12:
				var a0 := TAU * k2 / 12.0
				draw_arc(ic, er, a0, a0 + TAU / 24.0, 4, Color(1, 1, 1, 0.5), 2.5 * s, true)
			draw_string(f, ic + Vector2(-8 * s, 11 * s), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(30 * s), Color(1, 1, 1, 0.55))
		# drift charge
		if k.drifting:
			var lvl := 0 if k.drift_t < Kart.DRIFT_BLUE else (1 if k.drift_t < Kart.DRIFT_ORANGE else 2)
			var dc: Color = [Color(1, 1, 1, 0.7), Color("4f9dff"), Color("ff8a1a")][lvl]
			var fill := clampf(k.drift_t / Kart.DRIFT_ORANGE, 0.0, 1.0)
			draw_arc(ic, rad2 + 14 * s, PI * 0.5, PI * 0.5 + TAU * fill, 48, dc, 6.0 * s, true)
		# banners / wrong way
		var msg := ""
		if hud._banners.has(k):
			msg = hud._banners[k][0]
		elif g.wrong_way(k):
			msg = "WRONG WAY!" if int(_t * 3.0) % 2 == 0 else ""
		if msg != "":
			var mf := int(64 * s)
			var mw := f.get_string_size(msg, 0, -1, mf).x
			var mp := Vector2(r.get_center().x - mw * 0.5, r.position.y + r.size.y * 0.36)
			draw_string_outline(f, mp, msg, HORIZONTAL_ALIGNMENT_LEFT, -1, mf, int(16 * s), Color(0.6, 0.05, 0.3))
			draw_string(f, mp, msg, HORIZONTAL_ALIGNMENT_LEFT, -1, mf, UI.WHITE)

	func _time(t: float) -> String:
		if t < 0.0:
			return "--:--.--"
		return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]

	func _icon(item: String, c: Vector2, r: float) -> void:
		var col: Color = KartItems.COLORS.get(item, UI.WHITE)
		match item:
			"rocket":
				var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.32, -r * 0.35), c + Vector2(r * 0.32, r * 0.5), c + Vector2(-r * 0.32, r * 0.5), c + Vector2(-r * 0.32, -r * 0.35)])
				draw_colored_polygon(pts, col)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.32, r * 0.1), c + Vector2(-r * 0.65, r * 0.6), c + Vector2(-r * 0.32, r * 0.5)]), col.darkened(0.3))
				draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.32, r * 0.1), c + Vector2(r * 0.65, r * 0.6), c + Vector2(r * 0.32, r * 0.5)]), col.darkened(0.3))
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.2, r * 0.5), c + Vector2(0, r * 1.0), c + Vector2(r * 0.2, r * 0.5)]), Color("ffb020"))
				draw_circle(c + Vector2(0, -r * 0.2), r * 0.14, Color("bfe9f8"))
			"shield":
				draw_circle(c, r * 0.9, Color(col, 0.35))
				draw_arc(c, r * 0.9, 0, TAU, 40, col, r * 0.12, true)
				draw_arc(c, r * 0.6, -2.4, -1.2, 16, Color(1, 1, 1, 0.8), r * 0.08, true)
			"turbo":
				draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.15, -r), c + Vector2(-r * 0.55, r * 0.1), c + Vector2(-r * 0.05, r * 0.1), c + Vector2(-r * 0.2, r), c + Vector2(r * 0.6, -r * 0.15), c + Vector2(r * 0.08, -r * 0.15)]), col)
			"soap":
				var sb := StyleBoxFlat.new()
				sb.bg_color = col
				sb.set_corner_radius_all(int(r * 0.3))
				draw_style_box(sb, Rect2(c - Vector2(r * 0.75, r * 0.4), Vector2(r * 1.5, r * 0.8)))
				for b in [Vector2(-0.5, -0.75), Vector2(0.1, -0.9), Vector2(0.55, -0.6)]:
					draw_arc(c + b * r, r * 0.18, 0, TAU, 20, UI.WHITE, 2.5, true)
			"pie":
				draw_circle(c + Vector2(0, r * 0.15), r * 0.85, Color("c8c8cc"))
				draw_circle(c + Vector2(0, r * 0.05), r * 0.7, Color(1.0, 0.97, 0.9))
				draw_circle(c + Vector2(0, -r * 0.35), r * 0.18, Color("d41b2b"))
			"honk":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.25), c + Vector2(-r * 0.2, -r * 0.25), c + Vector2(r * 0.6, -r * 0.8), c + Vector2(r * 0.6, r * 0.8), c + Vector2(-r * 0.2, r * 0.25), c + Vector2(-r * 0.8, r * 0.25)]), col)
				for k2 in 3:
					draw_arc(c + Vector2(r * 0.6, 0), r * (0.3 + k2 * 0.22), -0.7, 0.7, 12, UI.WHITE, 2.5, true)

	func _minimap(g: KartGame, r: Rect2, framed: bool) -> void:
		var pts := g.track._road_pts
		if pts.is_empty():
			return
		var mn := pts[0]
		var mx := pts[0]
		for p in pts:
			mn = Vector2(minf(mn.x, p.x), minf(mn.y, p.y))
			mx = Vector2(maxf(mx.x, p.x), maxf(mx.y, p.y))
		var sc := minf(r.size.x / (mx.x - mn.x), r.size.y / (mx.y - mn.y)) * 0.9
		var off := r.get_center() - (mn + mx) * 0.5 * sc
		if framed:
			draw_style_box(UI.panel_style(Color(0.05, 0.06, 0.12, 0.7), Color(1, 1, 1, 0.5), 20, 2), r.grow(16))
		var line := PackedVector2Array()
		for p in pts:
			line.append(p * sc + off)
		line.append(pts[0] * sc + off)
		draw_polyline(line, Color(0.05, 0.06, 0.12, 0.7), 9.0, true)
		draw_polyline(line, Color(0.55, 0.9, 1.0, 0.9), 4.0, true)
		for k in g.karts:
			var p2 := Vector2(k.global_position.x, k.global_position.z) * sc + off
			var big := g.is_human(k)
			draw_circle(p2, 9.0 if big else 6.0, Color(0.05, 0.06, 0.12))
			draw_circle(p2, 7.0 if big else 4.5, k.color)

	func _draw_results(g: KartGame) -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.1, 0.55))
		var f := UI.bold()
		var reg := UI.regular()
		var r := Rect2(Vector2(size.x * 0.5 - 430, 60), Vector2(860, size.y - 240))
		draw_style_box(UI.panel_style(Color(1, 1, 1, 0.96), UI.BLUE, 36, 5), r)
		var title := "Neon City Grand Prix"
		draw_string(f, Vector2(r.get_center().x - f.get_string_size(title, 0, -1, 40).x * 0.5, r.position.y + 62), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UI.INK_DARK)
		var rows := g.finish_order
		var rh := minf(70.0, (r.size.y - 110.0) / maxf(1.0, rows.size()))
		for i in rows.size():
			var k := rows[i]
			var y := r.position.y + 92 + i * rh
			var row := Rect2(Vector2(r.position.x + 30, y), Vector2(r.size.x - 60, rh - 8))
			var human := g.is_human(k)
			draw_style_box(UI.panel_style(Color(k.color, 0.18 if human else 0.07), k.color if human else Color(0, 0, 0, 0.08), 18, 3 if human else 1), row)
			var pl := KartHud.ordinal(i + 1)
			draw_string(f, row.position + Vector2(18, rh * 0.62), pl, HORIZONTAL_ALIGNMENT_LEFT, -1, int(rh * 0.5), [Color("d4a017"), Color("8a96a3"), Color("b8763a")][i] if i < 3 else UI.INK)
			draw_circle(row.position + Vector2(120, (rh - 8) * 0.5), rh * 0.22, k.color)
			draw_string(f, row.position + Vector2(150, rh * 0.62), k.racer_name + ("" if human else "  (CPU)"), HORIZONTAL_ALIGNMENT_LEFT, 420, int(rh * 0.42), UI.INK_DARK)
			var tt := _time(k.finish_time)
			draw_string(reg, Vector2(row.end.x - 24 - reg.get_string_size(tt, 0, -1, int(rh * 0.4)).x, row.position.y + rh * 0.62), tt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(rh * 0.4), UI.INK)
