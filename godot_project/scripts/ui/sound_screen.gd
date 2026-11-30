class_name SoundScreen
extends Screen
## Volume sliders: Music, Effects, Crowd. Point at a bar and press A to set
## it, or use − / +. Saved for next time.

const ROWS := [["music", "Music", "Menus & bowling alley"],
	["effects", "Effects", "Balls, pins, rackets"],
	["crowd", "Crowd", "Cheers, crowds, park"]]

var back_btn: PillButton
var blood_btn: PillButton
var _minus: Array[PillButton] = []
var _plus: Array[PillButton] = []
var _bars: Array[Rect2] = []


func _init() -> void:
	super()
	phone_hint = "Point at a slider and press A"
	for i in ROWS.size():
		var ch: String = ROWS[i][0]
		var m := PillButton.new("−", Vector2(76, 76))
		m.round = true
		m.font_size = 40
		m.pressed.connect(func(): _set_vol(ch, Sfx.get_volume(ch) - 0.1))
		add_child(m)
		_minus.append(m)
		var p := PillButton.new("+", Vector2(76, 76))
		p.round = true
		p.font_size = 40
		p.pressed.connect(func(): _set_vol(ch, Sfx.get_volume(ch) + 0.1))
		add_child(p)
		_plus.append(p)
	blood_btn = PillButton.new("", Vector2(200, 70))
	blood_btn.font_size = 28
	blood_btn.pressed.connect(func():
		Prefs.set_value("fight", "blood", not FightGore.blood_on())
		Sfx.click(1.0, 1.0)
		_blood_label())
	add_child(blood_btn)
	_blood_label()
	back_btn = PillButton.new("Back", Vector2(170, 66))
	back_btn.font_size = 26
	back_btn.pressed.connect(func(): done.emit("back"))
	add_child(back_btn)


func _blood_label() -> void:
	blood_btn.text = "On" if FightGore.blood_on() else "Off"


func _set_vol(ch: String, v: float) -> void:
	Sfx.set_volume(snappedf(clampf(v, 0.0, 1.0), 0.05), ch)
	match ch:
		"effects":
			Sfx.click(1.0, 1.2)
		"crowd":
			Sfx.crowd("applause", 0.8, true)


func _process(delta: float) -> void:
	super(delta)
	_bars.clear()
	var x0 := size.x * 0.5 - 590.0
	for i in ROWS.size():
		var y := 140.0 + i * 170.0
		var bar := Rect2(Vector2(x0 + 360, y + 40), Vector2(560, 34))
		_bars.append(bar)
		_minus[i].position = Vector2(bar.position.x - 100, bar.get_center().y - 38)
		_plus[i].position = Vector2(bar.end.x + 24, bar.get_center().y - 38)
		# point at the bar and press A to set it directly
		if Pad.pointer_visible and Pad.just_pressed(Pad.A) and bar.grow(14).has_point(Pad.pointer):
			_set_vol(ROWS[i][0], (Pad.pointer.x - bar.position.x) / bar.size.x)
	blood_btn.position = Vector2(x0 + 360, 140.0 + 3 * 170.0 + 12)
	back_btn.position = Vector2(50, size.y - 96)


func _draw() -> void:
	draw_stripes()
	var f := UI.bold()
	var reg := UI.regular()
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 100)), UI.WHITE)
	draw_rect(Rect2(Vector2(0, 100), Vector2(size.x, 5)), UI.BLUE)
	draw_string(f, Vector2(50, 66), "Sound & settings", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UI.INK)
	UI.draw_logo(self, Vector2(size.x - 200, 62), 0.4)
	for i in mini(ROWS.size(), _bars.size()):
		var ch: String = ROWS[i][0]
		var bar := _bars[i]
		var card := Rect2(Vector2(bar.position.x - 380, bar.position.y - 48), Vector2(bar.size.x + 660, 130))
		draw_style_box(UI.panel_style(UI.WHITE, UI.BLUE_SOFT, 28, 3), card)
		draw_string(f, Vector2(card.position.x + 30, bar.position.y + 10), ROWS[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 36, UI.INK_DARK)
		draw_string(reg, Vector2(card.position.x + 30, bar.position.y + 50), ROWS[i][2], HORIZONTAL_ALIGNMENT_LEFT, 240, 18, UI.INK_SOFT)
		var v := Sfx.get_volume(ch)
		var track := StyleBoxFlat.new()
		track.bg_color = Color("e4e9ef")
		track.set_corner_radius_all(17)
		draw_style_box(track, bar)
		if v > 0.01:
			var fill := StyleBoxFlat.new()
			fill.bg_color = UI.BLUE
			fill.set_corner_radius_all(17)
			draw_style_box(fill, Rect2(bar.position, Vector2(maxf(34.0, bar.size.x * v), bar.size.y)))
		draw_circle(Vector2(bar.position.x + bar.size.x * v, bar.get_center().y), 24, UI.WHITE)
		draw_arc(Vector2(bar.position.x + bar.size.x * v, bar.get_center().y), 24, 0, TAU, 32, UI.BLUE_DARK, 4.0, true)
		var pct := "Off" if v <= 0.01 else "%d%%" % roundi(v * 100.0)
		draw_string(f, Vector2(bar.end.x + 120, bar.get_center().y + 13), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UI.INK)
	# fight: blood & gore switch
	var y := 140.0 + 3 * 170.0
	var gx := size.x * 0.5 - 590.0
	var gcard := Rect2(Vector2(gx - 20, y - 8), Vector2(1220, 110))
	draw_style_box(UI.panel_style(UI.WHITE, UI.BLUE_SOFT, 28, 3), gcard)
	draw_string(f, Vector2(gcard.position.x + 30, y + 46), "Blood & gore", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, UI.INK_DARK)
	draw_string(reg, Vector2(gcard.position.x + 30, y + 84), "Fight: blood, wounds and K.O. finishers", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UI.INK_SOFT)
	draw_string(reg, Vector2(gx + 600, y + 56), "Turn Off when playing with kids or guests.", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UI.INK_SOFT)
