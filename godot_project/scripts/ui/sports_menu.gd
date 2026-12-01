class_name SportsMenu
extends Screen
## Sport list on the left, preview on the right.

var buttons: Array[PillButton] = []
var back_btn: PillButton
var gfx_btn: PillButton
var snd_btn: PillButton
var stats_btn: PillButton
var _preview := "Bowling"
var card: PreviewCard
var cricket_card: PreviewCard
var tennis_card: PreviewCard
var tt_card: PreviewCard
var fence_card: PreviewCard
var kart_card: PreviewCard
var fight_card: PreviewCard


func _init() -> void:
	super()
	var names := [["Bowling", true], ["Cricket", true], ["Tennis", true], ["Table Tennis", true], ["Fencing", true], ["Kart", true], ["Fight", true], ["Golf", false]]
	for n in names:
		var b := PillButton.new(n[0], Vector2(330, 66))
		b.enabled = n[1]
		b.badge = "" if n[1] else "Soon"
		b.font_size = 30
		if n[1]:
			var sport := str(n[0]).to_lower()
			b.pressed.connect(func(): done.emit(sport))
		add_child(b)
		buttons.append(b)
	card = PreviewCard.new(false, "Bowling  ·  1–8 players  ·  10 frames")
	add_child(card)
	cricket_card = PreviewCard.new(false, "Cricket  ·  1–8 players  ·  Super Over / 2 / 5 overs", "cricket")
	add_child(cricket_card)
	tennis_card = PreviewCard.new(false, "Tennis  ·  1–4 players  ·  Doubles  ·  1 / 3 / 5 games", "tennis")
	add_child(tennis_card)
	tt_card = PreviewCard.new(false, "Table Tennis  ·  1–2 players  ·  Singles  ·  to 6 / 11 / best of 3", "tabletennis")
	add_child(tt_card)
	fence_card = PreviewCard.new(false, "Fencing  ·  1–2 players  ·  Duel  ·  3 / 5 / 10 touches", "fencing")
	add_child(fence_card)
	kart_card = PreviewCard.new(false, "Kart  ·  1–4 players  ·  8 karts  ·  Neon City", "kart")
	add_child(kart_card)
	fight_card = PreviewCard.new(false, "Fight  ·  1–2 players  ·  1v1  ·  Dojo", "fight")
	add_child(fight_card)
	back_btn = PillButton.new("Back", Vector2(170, 66))
	back_btn.font_size = 26
	back_btn.pressed.connect(func(): done.emit("back"))
	add_child(back_btn)
	gfx_btn = PillButton.new("Graphics: " + Look.NAMES[Look.get_quality()], Vector2(280, 66))
	gfx_btn.font_size = 24
	gfx_btn.pressed.connect(func():
		Look.set_quality((Look.get_quality() + 1) % 3)
		gfx_btn.text = "Graphics: " + Look.NAMES[Look.get_quality()])
	add_child(gfx_btn)
	snd_btn = PillButton.new("Sound", Vector2(230, 66))
	snd_btn.font_size = 24
	snd_btn.pressed.connect(func(): done.emit("sound"))
	add_child(snd_btn)
	stats_btn = PillButton.new("Session stats", Vector2(250, 66))
	stats_btn.font_size = 24
	stats_btn.pressed.connect(func(): done.emit("stats"))
	add_child(stats_btn)




func _process(delta: float) -> void:
	super(delta)
	for i in buttons.size():
		buttons[i].position = Vector2(70, 140 + i * 76)
		if buttons[i].hovered:
			_preview = buttons[i].text
	back_btn.position = Vector2(70, size.y - 100)
	gfx_btn.position = Vector2(270, size.y - 100)
	snd_btn.position = Vector2(570, size.y - 100)
	stats_btn.position = Vector2(820, size.y - 100)
	for c in [card, cricket_card, tennis_card, tt_card, fence_card, kart_card, fight_card]:
		c.position = Vector2(470, 160)
		c.size = Vector2(size.x - 540, size.y - 300)
	var is_cricket := _preview == "Cricket"
	var is_tennis := _preview == "Tennis"
	var is_tt := _preview == "Table Tennis"
	var is_fence := _preview == "Fencing"
	var is_kart := _preview == "Kart"
	kart_card.visible = is_kart
	var is_fight := _preview == "Fight"
	fight_card.visible = is_fight
	fight_card.hovered = buttons[6].hovered
	kart_card.hovered = buttons[5].hovered
	cricket_card.visible = is_cricket
	tennis_card.visible = is_tennis
	tt_card.visible = is_tt
	fence_card.visible = is_fence
	card.visible = not is_cricket and not is_tennis and not is_tt and not is_fence and not is_kart and not is_fight
	var soon := not (_preview in ["Bowling", "Cricket", "Tennis", "Table Tennis", "Fencing", "Kart", "Fight"])
	card.caption = (_preview + "  ·  coming soon") if soon else "Bowling  ·  1–8 players  ·  10 frames"
	card.modulate = Color(0.78, 0.78, 0.8) if soon else Color.WHITE
	card.hovered = buttons[0].hovered
	cricket_card.hovered = buttons[1].hovered
	tennis_card.hovered = buttons[2].hovered
	tt_card.hovered = buttons[3].hovered
	fence_card.hovered = buttons[4].hovered


func _draw() -> void:
	draw_stripes()
	# header strip
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 110)), UI.WHITE)
	draw_rect(Rect2(Vector2(0, 110), Vector2(size.x, 5)), UI.BLUE)
	var f := UI.bold()
	draw_string(f, Vector2(70, 74), "Choose a sport", HORIZONTAL_ALIGNMENT_LEFT, -1, 42, UI.INK)
	UI.draw_logo(self, Vector2(size.x - 210, 70), 0.42)
	# shadow under the preview card
	var pr := Rect2(Vector2(470, 160), Vector2(size.x - 540, size.y - 300))
	draw_style_box(UI.panel_style(Color(0, 0, 0, 0.10), Color(0, 0, 0, 0), 34, 0), pr.grow(4).grow_side(SIDE_BOTTOM, 10))
