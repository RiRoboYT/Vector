class_name KartOptions
extends Screen
## Kart race options: number of laps and how fast the CPU drivers are.

var roster: Players
var laps := 3
var difficulty := 1

var _lap_btns: Array[PillButton] = []
var _diff_btns: Array[PillButton] = []
var _start: PillButton
var _back: PillButton
const LAPS := [2, 3, 5]
const LEVELS := ["Easy", "Normal", "Hard"]


func _init() -> void:
	super()
	phone_hint = "Point and press A"
	for i in LAPS.size():
		var b := PillButton.new("%d laps" % LAPS[i], Vector2(200, 74))
		b.font_size = 26
		b.pressed.connect(func(): laps = LAPS[i])
		add_child(b)
		_lap_btns.append(b)
	for i in LEVELS.size():
		var b := PillButton.new(LEVELS[i], Vector2(200, 70))
		b.font_size = 26
		b.pressed.connect(func(): difficulty = i)
		add_child(b)
		_diff_btns.append(b)
	_start = PillButton.new("Start", Vector2(260, 84))
	_start.font_size = 36
	_start.pressed.connect(func(): done.emit("start"))
	add_child(_start)
	_back = PillButton.new("Back", Vector2(170, 66))
	_back.font_size = 26
	_back.pressed.connect(func(): done.emit("back"))
	add_child(_back)


func _drivers() -> Array:
	var out: Array = []
	var seen := {}
	for p in roster.players:
		if not seen.has(p.pid):
			seen[p.pid] = true
			out.append(p)
	return out.slice(0, 4)


func _process(delta: float) -> void:
	super(delta)
	for i in _lap_btns.size():
		_lap_btns[i].position = Vector2(60 + i * 225, 200)
	for i in _diff_btns.size():
		_diff_btns[i].position = Vector2(60 + i * 225, 370)
	_start.position = Vector2(size.x - 310, size.y - 104)
	_back.position = Vector2(50, size.y - 96)


func _draw() -> void:
	draw_stripes()
	var f := UI.bold()
	var reg := UI.regular()
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 100)), UI.WHITE)
	draw_rect(Rect2(Vector2(0, 100), Vector2(size.x, 5)), UI.BLUE)
	draw_string(f, Vector2(50, 66), "Kart · Neon City Grand Prix", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UI.INK)
	UI.draw_logo(self, Vector2(size.x - 200, 62), 0.4)
	draw_string(f, Vector2(62, 180), "Race length", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UI.INK)
	_tick(_lap_btns[LAPS.find(laps)])
	draw_string(f, Vector2(62, 350), "Computer drivers", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UI.INK)
	_tick(_diff_btns[difficulty])
	draw_string(reg, Vector2(62, 480), "8 karts race: everyone with a phone plus computer drivers.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.INK)
	draw_string(reg, Vector2(62, 510), "2-4 players race on split screen.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.INK)
	var drivers := _drivers()
	var tr := Rect2(Vector2(size.x - 490, 150), Vector2(440, 110 + maxi(1, drivers.size()) * 70))
	draw_style_box(UI.panel_style(UI.WHITE, UI.BLUE, 26, 3), tr)
	draw_string(f, tr.position + Vector2(24, 44), "Drivers", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UI.INK_DARK)
	if drivers.is_empty():
		draw_string(f, tr.position + Vector2(64, 109), "Keyboard", HORIZONTAL_ALIGNMENT_LEFT, 340, 24, UI.INK_DARK)
	for k in drivers.size():
		var p: Players.Player = drivers[k]
		var y := tr.position.y + 100 + k * 70
		draw_circle(Vector2(tr.position.x + 40, y), 14, p.color)
		draw_string(f, Vector2(tr.position.x + 64, y + 9), p.name, HORIZONTAL_ALIGNMENT_LEFT, 340, 24, UI.INK_DARK)
	if roster.players.size() > drivers.size():
		draw_string(reg, Vector2(tr.position.x, tr.end.y + 34), "One kart per phone (up to 4).", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UI.INK_DARK)


func _tick(b: PillButton) -> void:
	var r := Rect2(b.position, b.size).grow(7)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color("ffb020")
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(int(r.size.y * 0.5))
	draw_style_box(sb, r)
