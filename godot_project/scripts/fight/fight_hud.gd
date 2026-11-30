class_name FightHud
extends CanvasLayer
## Arcade fighting HUD: health bars with a damage trail, names, round pips,
## timer, special meters, fighter select, and big punchy call-outs
## (ROUND 1 / FIGHT! / 3 HIT COMBO! / CRITICAL! / COUNTER! / K.O.! / PERFECT!).

signal play_again
signal to_menu

var game: FightGame
var _view: View
var _calls: Array = [] # [text, color, t, life, side]
var _combo := [[0, 0.0], [0, 0.0]] # side -> [count, t]
var _trail := [100.0, 100.0]
var _final: Control
var _again: PillButton
var _menu: PillButton
var results := -1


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
	_again = PillButton.new("Rematch", Vector2(240, 78))
	_again.pressed.connect(func(): play_again.emit())
	_final.add_child(_again)
	_menu = PillButton.new("Menu", Vector2(240, 78))
	_menu.pressed.connect(func(): to_menu.emit())
	_final.add_child(_menu)


func callout(text: String, col: Color, life: float, side := -1) -> void:
	_calls.append([text, col, 0.0, life, side])


func combo(side: int, n: int) -> void:
	_combo[side] = [n, 1.3]


func show_results(winner: int) -> void:
	results = winner
	_final.visible = true
	add_child(Confetti.new())


func _process(delta: float) -> void:
	for c in _calls.duplicate():
		c[2] += delta
		if c[2] > c[3]:
			_calls.erase(c)
	for i in 2:
		_combo[i][1] -= delta
		if game and game.fighters.size() == 2:
			_trail[i] = move_toward(_trail[i], game.fighters[i].hp, delta * (25.0 if _trail[i] - game.fighters[i].hp < 1.0 else 18.0))
			if _trail[i] < game.fighters[i].hp:
				_trail[i] = game.fighters[i].hp
	if _final.visible:
		var vs := _final.size
		_again.position = Vector2(vs.x * 0.5 - 260, vs.y - 150)
		_menu.position = Vector2(vs.x * 0.5 + 20, vs.y - 150)
	_view.queue_redraw()


class View:
	extends Control
	var hud: FightHud

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var g := hud.game
		if g == null or g.fighters.size() < 2:
			return
		if hud.results >= 0:
			_results(g)
			return
		if g.phase == FightGame.Phase.SELECT:
			_select(g)
			return
		_bars(g)
		_meters(g)
		for i in 2:
			if hud._combo[i][1] > 0.0 and hud._combo[i][0] >= 2:
				_combo_text(i, hud._combo[i][0], hud._combo[i][1])
		for c in hud._calls:
			_call(c)

	# ---- arcade text: thick outline, gradient-ish double draw, punch-in scale
	func _arcade(text: String, center: Vector2, fs: int, col: Color, a := 1.0, sc := 1.0) -> void:
		var f := UI.bold()
		var s := int(fs * sc)
		var w := f.get_string_size(text, 0, -1, s).x
		var p := center + Vector2(-w * 0.5, s * 0.35)
		draw_string_outline(f, p + Vector2(4, 6), text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, int(s * 0.2), Color(0, 0, 0, 0.55 * a))
		draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, int(s * 0.16), Color(0.08, 0.05, 0.12, a))
		draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, int(s * 0.07), Color(col.darkened(0.35), a))
		draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(col.lightened(0.25), a))

	func _call(c: Array) -> void:
		var t: float = c[2]
		var life: float = c[3]
		var pop := clampf(t / 0.12, 0.0, 1.0)
		var sc := lerpf(1.8, 1.0, ease(pop, 0.35))
		var a := clampf((life - t) / 0.25, 0.0, 1.0) * clampf(t / 0.06, 0.0, 1.0)
		var side: int = c[4]
		var center := Vector2(size.x * 0.5, size.y * 0.42)
		var fs := 150 if str(c[0]).length() <= 8 else 96
		if side >= 0:
			center = Vector2(size.x * (0.27 if side == 0 else 0.73), size.y * 0.3)
			fs = 70
		_arcade(str(c[0]), center, fs, c[1], a, sc)

	func _combo_text(side: int, n: int, t: float) -> void:
		var a := clampf(t / 0.3, 0.0, 1.0)
		var x := size.x * (0.14 if side == 0 else 0.86)
		_arcade("%d" % n, Vector2(x, size.y * 0.46), 110, Color("ffd23c"), a, 1.0 + clampf(t - 1.1, 0.0, 0.2))
		_arcade("HIT COMBO!", Vector2(x, size.y * 0.46 + 78), 40, Color("ff8a1a"), a)

	func _bars(g: FightGame) -> void:
		var f := UI.bold()
		var w := size.x * 0.38
		var h := 34.0
		for i in 2:
			var fi := g.fighters[i]
			var x := 40.0 if i == 0 else size.x - 40.0 - w
			var r := Rect2(Vector2(x, 46), Vector2(w, h))
			# frame
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.06, 0.06, 0.1, 0.85)
			sb.border_color = Color(1, 1, 1, 0.9)
			sb.set_border_width_all(3)
			sb.skew = Vector2(0.25 if i == 0 else -0.25, 0)
			draw_style_box(sb, r.grow(4))
			var frac := fi.hp / Fighter.MAX_HP
			var trail: float = hud._trail[i] / Fighter.MAX_HP
			var fill := Rect2(r.position, Vector2(w * trail, h)) if i == 0 else Rect2(Vector2(r.end.x - w * trail, r.position.y), Vector2(w * trail, h))
			draw_rect(fill, Color("ff3b30"))
			var col := Color("ffd23c") if frac > 0.5 else (Color("ff8a1a") if frac > 0.25 else Color("ff3b30"))
			var hpr := Rect2(r.position, Vector2(w * frac, h)) if i == 0 else Rect2(Vector2(r.end.x - w * frac, r.position.y), Vector2(w * frac, h))
			draw_rect(hpr, col)
			draw_rect(Rect2(hpr.position, Vector2(hpr.size.x, h * 0.35)), Color(1, 1, 1, 0.25))
			# name + fighter
			var nm: String = "%s · %s" % [g.names[i], Fighter.ROSTER[fi.id].name] if g.is_human(i) else Fighter.ROSTER[fi.id].name + "  (CPU)"
			var nw := f.get_string_size(nm, 0, -1, 28).x
			var np := Vector2(x + 4, 120) if i == 0 else Vector2(r.end.x - nw - 4, 120)
			draw_string_outline(f, np, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, 8, Color(0, 0, 0, 0.8))
			draw_string(f, np, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UI.WHITE)
			# round pips
			for k in FightGame.WIN_ROUNDS:
				var pc := Vector2(r.position.x + w - 18 - k * 30, 26) if i == 0 else Vector2(r.position.x + 18 + k * 30, 26)
				draw_circle(pc, 10, Color(0, 0, 0, 0.6))
				draw_circle(pc, 7, Color("ffd23c") if g.wins[i] > k else Color(1, 1, 1, 0.25))
		# timer
		var tt := str(int(ceil(g.clock)))
		_arcade(tt, Vector2(size.x * 0.5, 70), 64, Color.WHITE if g.clock > 10.0 else Color("ff3b30"))

	func _meters(g: FightGame) -> void:
		var f := UI.bold()
		var w := size.x * 0.22
		for i in 2:
			var fi := g.fighters[i]
			var x := 40.0 if i == 0 else size.x - 40.0 - w
			var r := Rect2(Vector2(x, size.y - 62), Vector2(w, 18))
			draw_rect(r.grow(3), Color(0.05, 0.05, 0.1, 0.75))
			var frac := fi.meter / 100.0
			var fr := Rect2(r.position, Vector2(w * frac, r.size.y)) if i == 0 else Rect2(Vector2(r.end.x - w * frac, r.position.y), Vector2(w * frac, r.size.y))
			var ready := fi.meter >= 50.0
			draw_rect(fr, Color("4f9dff") if not ready else Color(0.3, 0.75, 1.0).lerp(Color.WHITE, 0.3 + 0.3 * sin(Time.get_ticks_msec() * 0.01)))
			draw_line(Vector2(r.position.x + w * 0.5, r.position.y - 3), Vector2(r.position.x + w * 0.5, r.end.y + 3), Color(1, 1, 1, 0.7), 2)
			var lbl: String = ("SPECIAL READY · " + Fighter.ROSTER[fi.id].special) if ready else "SPECIAL"
			var lw := f.get_string_size(lbl, 0, -1, 20).x
			var lp := Vector2(x, size.y - 72) if i == 0 else Vector2(x + w - lw, size.y - 72)
			draw_string_outline(f, lp, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(0, 0, 0, 0.8))
			draw_string(f, lp, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("bfe9f8") if not ready else Color("ffd23c"))

	func _select(g: FightGame) -> void:
		var f := UI.bold()
		var reg := UI.regular()
		_arcade("CHOOSE YOUR FIGHTER", Vector2(size.x * 0.5, 80), 64, Color("ffd23c"))
		var cw := 270.0
		var gap := 22.0
		var x0 := size.x * 0.5 - (4 * cw + 3 * gap) * 0.5
		for k in 4:
			var id: String = Fighter.ORDER[k]
			var d: Dictionary = Fighter.ROSTER[id]
			var r := Rect2(Vector2(x0 + k * (cw + gap), size.y - 250), Vector2(cw, 190))
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.06, 0.06, 0.1, 0.82)
			sb.set_corner_radius_all(18)
			var sel := [g.picks[0] == id, g.picks[1] == id]
			sb.border_color = Color("ff4d3d") if sel[0] else (Color("31b8e8") if sel[1] else Color(1, 1, 1, 0.3))
			sb.set_border_width_all(6 if (sel[0] or sel[1]) else 2)
			draw_style_box(sb, r)
			draw_string(f, r.position + Vector2(20, 52), d.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UI.WHITE)
			draw_string(reg, r.position + Vector2(20, 88), d.style, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("bfe9f8"))
			draw_string(reg, r.position + Vector2(20, 124), "Special: " + d.special, HORIZONTAL_ALIGNMENT_LEFT, cw - 30, 20, Color("ffd23c"))
			var tags := []
			if sel[0]:
				tags.append(["P1" + (" ✓" if g.ready_pick[0] else ""), Color("ff4d3d")])
			if sel[1]:
				tags.append([("P2" if g.is_human(1) else "CPU") + (" ✓" if g.ready_pick[1] else ""), Color("31b8e8")])
			for ti in tags.size():
				var tr := Rect2(r.position + Vector2(20 + ti * 110, 145), Vector2(96, 32))
				var tb := StyleBoxFlat.new()
				tb.bg_color = tags[ti][1]
				tb.set_corner_radius_all(16)
				draw_style_box(tb, tr)
				draw_string(f, tr.position + Vector2(14, 24), tags[ti][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UI.WHITE)
		var hint := "◀ ▶ to choose · Punch to confirm"
		draw_string(reg, Vector2(size.x * 0.5 - reg.get_string_size(hint, 0, -1, 26).x * 0.5, size.y - 26), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UI.WHITE)

	func _results(g: FightGame) -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.05, 0.45))
		var w := hud.results
		var d: Dictionary = Fighter.ROSTER[g.fighters[w].id]
		_arcade("%s WINS!" % d.name.to_upper(), Vector2(size.x * 0.5, size.y * 0.25), 110, Color("ffd23c"))
		var who: String = g.names[w] if g.is_human(w) else "CPU"
		_arcade("%s  ·  %d - %d" % [who, g.wins[w], g.wins[1 - w]], Vector2(size.x * 0.5, size.y * 0.25 + 100), 48, Color.WHITE)
