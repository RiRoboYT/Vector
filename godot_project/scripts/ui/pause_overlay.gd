class_name PauseOverlay
extends Control
## Dims the paused game: "Paused" (the host picks Resume / Restart / Change
## sport / Quit on their phone; Esc / R / M / T on the keyboard) or
## "Waiting for Rafa's phone…" while a player's phone reconnects.

var title := "Paused"
var text := ""
var keys := "Esc  Resume    R  Restart    M  Change sport    T  Title"
var _a := 0.0
var showing := false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(delta: float) -> void:
	_a = move_toward(_a, 1.0 if showing else 0.0, delta * 6.0)
	visible = _a > 0.01
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.14, 0.55 * _a))
	var f := UI.bold()
	var reg := UI.regular()
	var card := Rect2(Vector2(size.x * 0.5 - 380, size.y * 0.5 - 150), Vector2(760, 300))
	draw_style_box(UI.panel_style(Color(1, 1, 1, _a), Color(UI.BLUE, _a), 34, 5), card)
	var tw := f.get_string_size(title, 0, -1, 54).x
	draw_string(f, Vector2(size.x * 0.5 - tw * 0.5, card.position.y + 92), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Color(UI.INK_DARK, _a))
	var lines := text.split("\n")
	for i in lines.size():
		var l := lines[i]
		var lw := reg.get_string_size(l, 0, -1, 26).x
		draw_string(reg, Vector2(size.x * 0.5 - lw * 0.5, card.position.y + 150 + i * 36), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(UI.INK, _a))
	if keys != "":
		var kw := reg.get_string_size(keys, 0, -1, 19).x
		draw_string(reg, Vector2(size.x * 0.5 - kw * 0.5, card.end.y - 28), keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(UI.INK_SOFT, _a))
