class_name SkipVote
extends Control
## "Tap A or B to skip": intros, the pause between points and highlight
## replays are skipped once EVERY phone that has players taps A or B (the
## keyboard player taps Enter or Space). Shown as a pill at the bottom with a
## dot per phone that fills in when it has voted.

signal skipped

var roster: Players
var active := false:
	set(v):
		if v != active:
			active = v
			_votes.clear()
			_kb_was = true # ignore a key already held when the vote opens
var _votes := {} # pid -> true
var _kb_was := false
var _a := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	roster.phone_button.connect(func(pid: String, id: String, down: bool):
		if active and down and (id == Pad.A or id == Pad.B) and _voters().has(pid) and not _votes.has(pid):
			_votes[pid] = true
			roster.send_to_phone(pid, {"type": "haptic", "p": "tick"})
			_check())


## Phones (and "keyboard") whose players must agree to skip.
func _voters() -> Array[String]:
	var out: Array[String] = []
	for p in roster.players:
		if out.has(p.pid):
			continue
		if p.pid == "keyboard" or roster.is_phone_connected(p.pid):
			out.append(p.pid)
	if out.is_empty():
		out.append("keyboard") # CPU vs CPU: the keyboard can skip
	return out


func _check() -> void:
	for v in _voters():
		if not _votes.has(v):
			return
	_votes.clear()
	skipped.emit()


func _process(delta: float) -> void:
	if active:
		var kb := Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_KP_ENTER)
		if kb and not _kb_was and _voters().has("keyboard") and not _votes.has("keyboard"):
			_votes["keyboard"] = true
			_check()
		_kb_was = kb
	_a = move_toward(_a, 1.0 if active else 0.0, delta * 5.0)
	visible = _a > 0.01
	queue_redraw()


func _draw() -> void:
	var voters := _voters()
	var f := UI.bold()
	var text := "Everyone tap A or B to skip"
	var tw := f.get_string_size(text, 0, -1, 22).x
	var w := tw + 60 + voters.size() * 30
	var r := Rect2(Vector2(size.x * 0.5 - w * 0.5, size.y - 74), Vector2(w, 48))
	draw_style_box(UI.panel_style(Color(1, 1, 1, 0.92 * _a), Color(UI.BLUE, _a), 24, 3), r)
	draw_string(f, r.position + Vector2(24, 32), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(UI.INK, _a))
	var x := r.position.x + 24 + tw + 22
	for v in voters:
		var col := UI.BLUE
		var ps := roster.players_of(v)
		if not ps.is_empty():
			col = ps[0].color
		var c := Vector2(x + 10, r.position.y + 24)
		if _votes.has(v):
			draw_circle(c, 11, Color(col, _a))
		else:
			draw_arc(c, 10, 0, TAU, 24, Color(col, _a), 3.0, true)
		x += 30
