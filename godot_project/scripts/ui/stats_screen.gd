class_name StatsScreen
extends Screen
## This session's stats and records, one card per sport played
## (wiped when the game closes).

var back_btn: PillButton


func _init() -> void:
	super()
	phone_hint = "Point at Back and press A"
	back_btn = PillButton.new("Back", Vector2(170, 66))
	back_btn.font_size = 26
	back_btn.pressed.connect(func(): done.emit("back"))
	add_child(back_btn)


func _process(delta: float) -> void:
	super(delta)
	back_btn.position = Vector2(50, size.y - 96)


func _draw() -> void:
	draw_stripes()
	var f := UI.bold()
	var reg := UI.regular()
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 100)), UI.WHITE)
	draw_rect(Rect2(Vector2(0, 100), Vector2(size.x, 5)), UI.BLUE)
	draw_string(f, Vector2(50, 66), "Session stats", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UI.INK)
	UI.draw_logo(self, Vector2(size.x - 200, 62), 0.4)
	var sports: Array = []
	for sp in SessionStats.SPORTS:
		if not SessionStats.rows(sp).is_empty():
			sports.append(sp)
	if sports.is_empty():
		var t := "Play a match and your records will show up here!"
		draw_string(f, Vector2(size.x * 0.5 - f.get_string_size(t, 0, -1, 32).x * 0.5, size.y * 0.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UI.INK)
		var t2 := "Stats are kept until the game is closed."
		draw_string(reg, Vector2(size.x * 0.5 - reg.get_string_size(t2, 0, -1, 24).x * 0.5, size.y * 0.5 + 44), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UI.INK_SOFT)
		return
	var cols := mini(3, sports.size())
	var gap := 24.0
	var cw := (size.x - 100.0 - gap * (cols - 1)) / cols
	var rows_n := int(ceil(float(sports.size()) / cols))
	var ch := (size.y - 260.0 - gap * (rows_n - 1)) / rows_n
	for i in sports.size():
		var r := Rect2(Vector2(50 + (i % cols) * (cw + gap), 130 + (i / cols) * (ch + gap)), Vector2(cw, ch))
		draw_style_box(UI.panel_style(UI.WHITE, UI.BLUE, 26, 4), r)
		draw_string(f, r.position + Vector2(24, 48), sports[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UI.BLUE_DARK)
		var y := r.position.y + 92
		for row in SessionStats.rows(sports[i]):
			if y > r.end.y - 20:
				break
			draw_string(f, Vector2(r.position.x + 24, y), str(row[0]), HORIZONTAL_ALIGNMENT_LEFT, cw - 48, 22, UI.INK)
			var pairs: Array = row[1]
			var parts: Array[String] = []
			for k in mini(3, pairs.size()):
				parts.append("%s  %d" % [pairs[k][0], roundi(float(pairs[k][1]))])
			draw_string(reg, Vector2(r.position.x + 24, y + 30), "   ·   ".join(parts), HORIZONTAL_ALIGNMENT_LEFT, cw - 48, 22, UI.INK_DARK)
			y += 72
