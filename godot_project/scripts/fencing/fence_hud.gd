class_name FenceHud
extends CanvasLayer
## Fencing scoreboard (touches), incoming-attack warning, calls and results.

signal play_again
signal to_menu

var game: FenceGame
var _view: HudView
var _msg: Label
var _msg_t := 0.0
var _flash: Label
var _flash_t := 0.0
var _info: Label
var _info_t := 0.0
var _call := ""
var _call_t := 0.0
var _final: Control
var _again: PillButton
var _menu: PillButton


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_view = HudView.new()
	_view.hud = self
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_view)

	_msg = UI.label("", 84, UI.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_msg.add_theme_color_override("font_outline_color", UI.BLUE_DARK)
	_msg.add_theme_constant_override("outline_size", 20)
	_msg.set_anchors_preset(Control.PRESET_CENTER)
	_msg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_msg.grow_vertical = Control.GROW_DIRECTION_BOTH
	_msg.modulate.a = 0.0
	root.add_child(_msg)
	_flash = UI.label("", 34, UI.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_flash.add_theme_color_override("font_outline_color", Color("e0533d"))
	_flash.add_theme_constant_override("outline_size", 12)
	_flash.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_flash.position.y = 150
	_flash.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(_flash)
	_info = UI.label("", 30, UI.WHITE, true, HORIZONTAL_ALIGNMENT_RIGHT)
	_info.add_theme_color_override("font_outline_color", UI.INK_DARK)
	_info.add_theme_constant_override("outline_size", 10)
	_info.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_info.position = Vector2(-420, 30)
	_info.custom_minimum_size = Vector2(390, 40)
	root.add_child(_info)

	_final = Control.new()
	_final.set_anchors_preset(Control.PRESET_FULL_RECT)
	_final.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_final.visible = false
	root.add_child(_final)
	_again = PillButton.new("Play Again", Vector2(240, 78))
	_again.pressed.connect(func(): play_again.emit())
	_final.add_child(_again)
	_menu = PillButton.new("Menu", Vector2(240, 78))
	_menu.pressed.connect(func(): to_menu.emit())
	_final.add_child(_menu)


func big_message(t: String, celebrate: bool) -> void:
	_msg.text = t
	_msg_t = 1.9
	_msg.add_theme_color_override("font_outline_color", UI.BLUE_DARK if celebrate else Color("7a8696"))


func flash(t: String) -> void:
	_flash.text = t
	_flash_t = 1.4


func speed_info(t: String) -> void:
	_info.text = t
	_info_t = 2.5


func set_call(t: String) -> void:
	_call = t
	_call_t = 2.6


func show_results() -> void:
	add_child(Confetti.new())
	_view.results = true
	_final.visible = true


func _process(delta: float) -> void:
	if _msg_t > 0.0:
		_msg_t -= delta
		_msg.modulate.a = clampf(_msg_t / 0.3, 0.0, 1.0)
		var pop := clampf((1.9 - _msg_t) / 0.18, 0.0, 1.0)
		_msg.pivot_offset = _msg.size * 0.5
		_msg.scale = Vector2.ONE * lerpf(1.4, 1.0, ease(pop, 0.4))
	else:
		_msg.modulate.a = 0.0
	_flash_t -= delta
	_flash.modulate.a = clampf(_flash_t / 0.3, 0.0, 1.0)
	_info_t -= delta
	_info.modulate.a = clampf(_info_t / 0.5, 0.0, 1.0)
	_call_t -= delta
	if _final.visible:
		var vs := _final.size
		_again.position = Vector2(vs.x * 0.5 - 260, vs.y * 0.5 + 130)
		_menu.position = Vector2(vs.x * 0.5 + 20, vs.y * 0.5 + 130)
	_view.queue_redraw()


class HudView:
	extends Control
	var hud: FenceHud
	var results := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var g := hud.game
		if g == null:
			return
		if results:
			_draw_results(g)
			return
		_draw_board(g)
		_draw_warning(g)
		_draw_prompt(g)

	func _draw_board(g: FenceGame) -> void:
		var f := UI.bold()
		var w := 300.0
		for i in 2:
			var col: Color = FenceGame.COLORS[i]
			var x := size.x * 0.5 - w - 70 if i == 0 else size.x * 0.5 + 70
			var r := Rect2(Vector2(x, 24), Vector2(w, 70))
			draw_style_box(UI.panel_style(Color(1, 1, 1, 0.93), col, 20, 4), r)
			var nm := str(g.names[i])
			var tx := r.position.x + 20 if i == 0 else r.end.x - 20 - f.get_string_size(nm, 0, -1, 26).x
			draw_string(f, Vector2(tx, r.position.y + 45), nm, HORIZONTAL_ALIGNMENT_LEFT, 200, 26, UI.INK_DARK)
		var mid := Rect2(Vector2(size.x * 0.5 - 62, 18), Vector2(124, 82))
		draw_style_box(UI.panel_style(Color("161a24"), UI.WHITE, 22, 3), mid)
		for i in 2:
			var t := str(g.touches[i])
			var cx := mid.position.x + 32 + i * 60
			draw_string(f, Vector2(cx - f.get_string_size(t, 0, -1, 44).x * 0.5, mid.position.y + 60), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, FenceGame.COLORS[i])
		var sub := "First to %d" % g.touches_to
		draw_string(UI.regular(), Vector2(size.x * 0.5 - UI.regular().get_string_size(sub, 0, -1, 18).x * 0.5, 124), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UI.WHITE)

	## Arrow showing an incoming computer attack against fencer 0, from their view.
	func _draw_warning(g: FenceGame) -> void:
		var tele = g._tele[0]
		if tele == null:
			return
		var c := Vector2(size.x * 0.5, size.y * 0.42)
		var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.02)
		var red := Color(1.0, 0.3, 0.25, pulse)
		if tele.kind == "lunge":
			draw_circle(c, 46, Color(1, 1, 1, 0.85))
			draw_arc(c, 46, 0, TAU, 40, red, 6.0, true)
			var f := UI.bold()
			draw_string(f, c + Vector2(-60, 90), "LUNGE! swing to beat it", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, pulse))
			draw_circle(c, 14, red)
			return
		# slash: arrow along the cut (screen: x right, y down)
		var d: Vector2 = tele.dir
		var sd := Vector2(d.x, -d.y).normalized()
		var a := c - sd * 110.0
		var b := c + sd * 110.0
		draw_line(a, b, red, 14.0, true)
		var n := Vector2(-sd.y, sd.x)
		draw_colored_polygon(PackedVector2Array([b + sd * 30.0, b + n * 26.0, b - n * 26.0]), red)
		# the guard that stops it: a blade across the cut
		draw_line(c - n * 90.0, c + n * 90.0, Color(1, 1, 1, 0.7), 5.0, true)
		var f2 := UI.bold()
		draw_string(f2, c + Vector2(-110, 160), "Guard across the cut!", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, pulse))

	func _draw_prompt(g: FenceGame) -> void:
		if g.phase != FenceGame.Phase.BOUT or not g.is_human(g.fencers[0]):
			return
		var t := "Swing to attack · Hold blade to guard · B lunge · ◀ ▶ move"
		var f := UI.bold()
		var w := f.get_string_size(t, 0, -1, 22).x + 50
		var r := Rect2(Vector2(size.x * 0.5 - w * 0.5, size.y - 84), Vector2(w, 46))
		draw_style_box(UI.panel_style(Color(1, 1, 1, 0.85), UI.BLUE, 23, 2), r)
		draw_string(f, Vector2(r.position.x + 25, r.position.y + 31), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UI.INK_DARK)

	func _draw_results(g: FenceGame) -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.55))
		var r := Rect2(Vector2(size.x * 0.5 - 360, size.y * 0.5 - 220), Vector2(720, 430))
		draw_style_box(UI.panel_style(UI.WHITE, UI.BLUE, 36, 5), r)
		var f := UI.bold()
		var w := g.winner()
		var t := "%s wins!" % g.names[w]
		draw_string(f, Vector2(r.get_center().x - f.get_string_size(t, 0, -1, 44).x * 0.5, r.position.y + 76), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, UI.INK_DARK)
		for i in 2:
			var col: Color = FenceGame.COLORS[i]
			var row := Rect2(Vector2(r.position.x + 40, r.position.y + 130 + i * 90), Vector2(r.size.x - 80, 70))
			draw_style_box(UI.panel_style(Color(col, 0.14), col, 24, 3), row)
			draw_string(f, row.position + Vector2(24, 45), str(g.names[i]), HORIZONTAL_ALIGNMENT_LEFT, 420, 30, UI.INK_DARK)
			var sc := "%d touch%s" % [g.touches[i], "" if g.touches[i] == 1 else "es"]
			draw_string(f, Vector2(row.end.x - 24 - f.get_string_size(sc, 0, -1, 30).x, row.position.y + 45), sc, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UI.BLUE_DARK)
