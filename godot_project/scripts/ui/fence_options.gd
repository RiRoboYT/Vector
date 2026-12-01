class_name FenceOptions
extends Screen
## Fencing options: bout length and computer difficulty.

var roster: Players
var touches_to := 5
var difficulty := 1

var _fmt_btns: Array[PillButton] = []
var _diff_btns: Array[PillButton] = []
var _start: PillButton
var _back: PillButton
const FORMATS := [["3 touches", 3], ["5 touches", 5], ["10 touches", 10]]
const LEVELS := ["Easy", "Medium", "Hard"]


func _init() -> void:
	super()
	phone_hint = "Point and press A"
	for i in FORMATS.size():
		var b := PillButton.new(FORMATS[i][0], Vector2(230, 74))
		b.font_size = 26
		b.pressed.connect(func(): touches_to = FORMATS[i][1])
		add_child(b)
		_fmt_btns.append(b)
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


func vs_cpu() -> bool:
	return roster.players.size() < 2


func _process(delta: float) -> void:
	super(delta)
	for i in _fmt_btns.size():
		_fmt_btns[i].position = Vector2(60 + i * 250, 200)
	for i in _diff_btns.size():
		_diff_btns[i].position = Vector2(60 + i * 230, 370)
		_diff_btns[i].visible = vs_cpu()
	_start.position = Vector2(size.x - 310, size.y - 104)
	_back.position = Vector2(50, size.y - 96)


func _draw() -> void:
	draw_stripes()
	var f := UI.bold()
	var reg := UI.regular()
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 100)), UI.WHITE)
	draw_rect(Rect2(Vector2(0, 100), Vector2(size.x, 5)), UI.BLUE)
	draw_string(f, Vector2(50, 66), "Fencing · Duel", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UI.INK)
	UI.draw_logo(self, Vector2(size.x - 200, 62), 0.4)
	draw_string(f, Vector2(62, 180), "Bout", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UI.INK)
	for i in _fmt_btns.size():
		if FORMATS[i][1] == touches_to:
			_tick(_fmt_btns[i])
	var note := "First to %d touches · double touches count for both" % touches_to
	draw_string(reg, Vector2(62, 312), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.INK)
	if vs_cpu():
		draw_string(f, Vector2(62, 350), "Computer", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UI.INK)
		_tick(_diff_btns[difficulty])
	var names: Array[String] = []
	for p in roster.players:
		names.append(p.name)
	if names.is_empty():
		names.append("Keyboard")
	var tr := Rect2(Vector2(size.x - 490, 150), Vector2(440, 260))
	draw_style_box(UI.panel_style(UI.WHITE, UI.BLUE, 26, 3), tr)
	draw_string(f, tr.position + Vector2(24, 44), "Players", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UI.INK_DARK)
	for k in 2:
		var y := tr.position.y + 100 + k * 80
		draw_circle(Vector2(tr.position.x + 40, y), 14, FenceGame.COLORS[k])
		var nm := names[k] if k < names.size() else "Computer"
		draw_string(f, Vector2(tr.position.x + 64, y + 9), nm, HORIZONTAL_ALIGNMENT_LEFT, 340, 24, UI.INK_DARK)
	if roster.players.size() > 2:
		draw_string(reg, Vector2(tr.position.x, tr.end.y + 34), "Fencing is 1 v 1: the first two players duel.", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UI.INK_DARK)


func _tick(b: PillButton) -> void:
	var r := Rect2(b.position, b.size).grow(7)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color("ffb020")
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(int(r.size.y * 0.5))
	draw_style_box(sb, r)
