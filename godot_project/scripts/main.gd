extends Node
## VectorSports app: owns the phone connections and moves between screens.
## Flow: Safety -> Home -> Title -> Sports menu -> Lobby (players join) ->
## Tutorial (first time) -> Calibration of every phone (compulsory) -> Bowling.
## A phone that connects at any time is asked to calibrate too.

var server: ControllerServer
var roster: Players
var pad: Pad
var sfx: Sfx

var _ui: CanvasLayer
var _overlay: CanvasLayer
var _top: CanvasLayer
var _screen: Node
var _calib: CalibrationScreen
var _calib_then: Callable
var _keyboard_ok := false
var _fade: ColorRect
var _wipe: Wipe
var _backdrop: MenuBackdrop
var _cursor: CursorView
var _connect: ConnectCard
var _toast: Label
var _toast_t := 0.0

var _ips: PackedStringArray = []
var _ip_index := 0
var _qr_tex: Texture2D
var _url := ""
var _tutorial_seen := false
var _cricket_tutorial_seen := false
var _tennis_tutorial_seen := false
var _tt_tutorial_seen := false
var _fence_tutorial_seen := false
var _screen_hint := ""
var _pause_ov: PauseOverlay
var _skip: SkipVote
var _again: Callable # restarts the current match (pause menu "Restart")
var _sport := ""
var _paused_for := "" # "", "host", "phones"
var _waiting: Array[String] = [] # phones the paused game waits for


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # menus, phones and the pause menu run while a game is paused
	_setup_display_scaling()
	sfx = Sfx.new()
	add_child(sfx)
	pad = Pad.new()
	add_child(pad)
	server = ControllerServer.new()
	server.process_priority = -200
	add_child(server)
	roster = Players.new()
	roster.server = server
	add_child(roster)
	server.message_received.connect(_on_message)
	roster.phone_joined.connect(_on_phone_joined)
	roster.phone_left.connect(_on_phone_left)
	roster.phone_away.connect(_on_phone_away)
	SessionStats.roster = roster
	SessionStats.on_record = func(t: String): toast(t, 3.5)

	_ui = CanvasLayer.new()
	_ui.layer = 10
	add_child(_ui)
	_overlay = CanvasLayer.new()
	_overlay.layer = 60
	add_child(_overlay)
	_top = CanvasLayer.new()
	_top.layer = 100
	add_child(_top)
	var pause_layer := CanvasLayer.new()
	pause_layer.layer = 55
	add_child(pause_layer)
	_skip = SkipVote.new()
	_skip.roster = roster
	_skip.skipped.connect(func():
		if _screen and _screen.has_method("skip"):
			_screen.skip())
	pause_layer.add_child(_skip)
	_pause_ov = PauseOverlay.new()
	pause_layer.add_child(_pause_ov)
	_connect = ConnectCard.new()
	_top.add_child(_connect)
	_toast = UI.label("", 30, UI.WHITE, true, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.add_theme_color_override("font_outline_color", UI.BLUE_DARK)
	_toast.add_theme_constant_override("outline_size", 10)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.position.y = 24
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_top.add_child(_toast)
	_fade = ColorRect.new()
	_fade.color = Color(1, 1, 1, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(_fade)
	_wipe = Wipe.new()
	_top.add_child(_wipe)
	_cursor = CursorView.new()
	_top.add_child(_cursor)

	_ips = NetUtil.lan_addresses()
	var cert_ips := _ips.duplicate()
	cert_ips.append("127.0.0.1")
	var made := CertUtil.load_or_create(cert_ips)
	server.start(made[0], made[1])
	if server.error_text != "":
		toast(server.error_text, 8.0)
	elif _ips.is_empty():
		toast("No Wi-Fi connection found. Connect to Wi-Fi and restart.", 8.0)
	_update_qr()

	var start := "safety"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--start="):
			start = arg.get_slice("=", 1)
	match start:
		"home": go_home()
		"title": go_title()
		"sports": go_sports()
		"loading": _loading("Tennis", func(): pass)
		"lobby": go_lobby()
		"tutorial": go_tutorial()
		"cricket":
			roster.lobby_open = false
			go_cricket()
		"fight":
			roster.lobby_open = false
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--test-players="):
					for n in arg.get_slice("=", 1).split(","):
						var tp := Players.Player.new()
						tp.pid = "keyboard" if roster.players.is_empty() else "test_" + n
						tp.name = n
						roster.players.append(tp)
			go_fight()
		"kart":
			roster.lobby_open = false
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--test-players="):
					for n in arg.get_slice("=", 1).split(","):
						var tp := Players.Player.new()
						tp.pid = "keyboard" if roster.players.is_empty() else "test_" + n
						tp.name = n
						tp.color = Players.COLORS[roster.players.size() % Players.COLORS.size()]
						roster.players.append(tp)
			go_kart()
		"fencing":
			roster.lobby_open = false
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--test-players="):
					for n in arg.get_slice("=", 1).split(","):
						var tp := Players.Player.new()
						tp.pid = "test_" + n
						tp.name = n
						roster.players.append(tp)
			go_fence()
		"tabletennis":
			roster.lobby_open = false
			for arg in OS.get_cmdline_user_args(): # test helper: --test-players=A,B
				if arg.begins_with("--test-players="):
					for n in arg.get_slice("=", 1).split(","):
						var tp := Players.Player.new()
						tp.pid = "test_" + n
						tp.name = n
						roster.players.append(tp)
			go_tt()
		"tennis":
			roster.lobby_open = false
			for arg in OS.get_cmdline_user_args(): # test helper: --test-players=A,B
				if arg.begins_with("--test-players="):
					for n in arg.get_slice("=", 1).split(","):
						var tp := Players.Player.new()
						tp.pid = "test_" + n
						tp.name = n
						roster.players.append(tp)
			go_tennis()
		"bowling":
			roster.lobby_open = false
			for arg in OS.get_cmdline_user_args(): # test helper: --test-players=A,B,C
				if arg.begins_with("--test-players="):
					for n in arg.get_slice("=", 1).split(","):
						var tp := Players.Player.new()
						tp.pid = "keyboard"
						tp.name = n
						tp.color = Players.COLORS[roster.players.size() % Players.COLORS.size()]
						roster.players.append(tp)
			roster.ensure_keyboard_player()
			go_bowling()
		_: go_safety()
	if OS.get_cmdline_user_args().has("--test-pause"): # test helper
		get_tree().create_timer(4.0).timeout.connect(func(): pause_game("host", "Paused", "The host can resume on their phone"))
	_maybe_screenshot()


func _setup_display_scaling() -> void:
	# UI scales cleanly (canvas_items). 3D render scale, anti-aliasing and
	# shadows follow the graphics quality (Look), upscaled with FSR on big TVs.
	Look.apply_viewport(get_viewport())
	print("[graphics] %s on %s -> quality %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(), Look.NAMES[Look.get_quality()]])


# ------------------------------------------------------------------ flow

func go_safety() -> void:
	var s := SafetyScreen.new()
	s.done.connect(func(_a): go_home())
	_switch(s)


func go_home() -> void:
	_open_lobby_state()
	var s := HomeScreen.new()
	s.done.connect(func(a):
		if a == "exit":
			get_tree().quit()
		else:
			go_title())
	_switch(s)


func go_title() -> void:
	var s := TitleScreen.new()
	s.done.connect(func(_a): go_sports())
	_switch(s)


func go_sports() -> void:
	_open_lobby_state()
	var s := SportsMenu.new()
	s.done.connect(func(a):
		if a == "back":
			go_home()
		elif a == "sound":
			var so := SoundScreen.new()
			so.done.connect(func(_x): go_sports())
			_switch(so)
		elif a == "stats":
			var st := StatsScreen.new()
			st.done.connect(func(_x): go_sports())
			_switch(st)
		else:
			go_lobby(a))
	_switch(s)


func go_lobby(sport := "bowling") -> void:
	_open_lobby_state()
	roster.prune_disconnected()
	var s := LobbyScreen.new()
	s.roster = roster
	s.qr = _qr_tex
	s.url = _url
	s.sport = sport.capitalize()
	s.done.connect(func(a):
		if a == "back":
			go_sports()
		elif sport == "cricket":
			roster.lobby_open = false
			roster.ensure_keyboard_player()
			roster.refresh()
			go_cricket_options()
		elif sport == "tennis":
			roster.lobby_open = false
			roster.ensure_keyboard_player()
			roster.refresh()
			go_tennis_options()
		elif sport == "fencing":
			roster.lobby_open = false
			roster.ensure_keyboard_player()
			roster.refresh()
			go_fence_options()
		elif sport == "table tennis":
			roster.lobby_open = false
			roster.ensure_keyboard_player()
			roster.refresh()
			go_tt_options()
		elif sport == "fight":
			roster.lobby_open = false
			roster.ensure_keyboard_player()
			roster.refresh()
			var start := func(): ready_then("Fight", func(): go_fight())
			if _fight_tutorial_seen or Prefs.get_value("tutorial_hidden", "fight", false):
				start.call()
			else:
				var t := TutorialScreen.new()
				t.pages = TutorialScreen.FIGHT
				t.title = "How to fight"
				t.finish_text = "Fight!"
				t.done.connect(func(x):
					_fight_tutorial_seen = true
					if x == "never":
						Prefs.set_value("tutorial_hidden", "fight", true)
					start.call())
				_switch(t)
		elif sport == "kart":
			roster.lobby_open = false
			roster.ensure_keyboard_player()
			roster.refresh()
			go_kart_options()
		else:
			_start_from_lobby())
	_switch(s)


func go_cricket_options() -> void:
	var s := CricketOptions.new()
	s.roster = roster
	s.done.connect(func(a):
		if a == "back":
			go_lobby("cricket")
			return
		var o: int = s.overs
		var so: bool = s.super_over
		var d: int = s.difficulty
		var start := func(): ready_then("Cricket", func(): go_cricket(o, so, d))
		if _cricket_tutorial_seen or Prefs.get_value("tutorial_hidden", "cricket", false):
			start.call()
		else:
			var t := TutorialScreen.new()
			t.pages = TutorialScreen.CRICKET
			t.title = "How to play cricket"
			t.finish_text = "Let's play!"
			t.done.connect(func(x):
				_cricket_tutorial_seen = true
				if x == "never":
					Prefs.set_value("tutorial_hidden", "cricket", true)
				start.call())
			_switch(t))
	_switch(s)


func go_tennis_options() -> void:
	var s := TennisOptions.new()
	s.roster = roster
	s.done.connect(func(a):
		if a == "back":
			go_lobby("tennis")
			return
		var gm: int = s.games
		var d: int = s.difficulty
		var start := func(): ready_then("Tennis", func(): go_tennis(gm, d))
		if _tennis_tutorial_seen or Prefs.get_value("tutorial_hidden", "tennis", false):
			start.call()
		else:
			var t := TutorialScreen.new()
			t.pages = TutorialScreen.TENNIS
			t.title = "How to play tennis"
			t.finish_text = "Let's play!"
			t.done.connect(func(x):
				_tennis_tutorial_seen = true
				if x == "never":
					Prefs.set_value("tutorial_hidden", "tennis", true)
				start.call())
			_switch(t))
	_switch(s)


func go_tennis(games := 1, difficulty := 1) -> void:
	_again = func(): ready_then("Tennis", func(): go_tennis(games, difficulty))
	var g := TennisGame.new()
	g.roster = roster
	g.total_games = games
	g.difficulty = difficulty
	g.finished.connect(func(a):
		if a == "again":
			ready_then("Tennis", func(): go_tennis(games, difficulty))
		else:
			go_sports())
	g.phone_message.connect(_route_game_message)
	_switch(g)


func go_fence_options() -> void:
	var s := FenceOptions.new()
	s.roster = roster
	s.done.connect(func(a):
		if a == "back":
			go_lobby("fencing")
			return
		var n: int = s.touches_to
		var d: int = s.difficulty
		var start := func(): ready_then("Fencing", func(): go_fence(n, d))
		if _fence_tutorial_seen or Prefs.get_value("tutorial_hidden", "fence", false):
			start.call()
		else:
			var t := TutorialScreen.new()
			t.pages = TutorialScreen.FENCING
			t.title = "How to fence"
			t.finish_text = "En garde!"
			t.done.connect(func(x):
				_fence_tutorial_seen = true
				if x == "never":
					Prefs.set_value("tutorial_hidden", "fence", true)
				start.call())
			_switch(t))
	_switch(s)


func go_fence(n := 5, difficulty := 1) -> void:
	_again = func(): ready_then("Fencing", func(): go_fence(n, difficulty))
	var g := FenceGame.new()
	g.roster = roster
	g.touches_to = n
	for arg in OS.get_cmdline_user_args(): # test helper
		if arg.begins_with("--touches="):
			g.touches_to = int(arg.get_slice("=", 1))
	g.difficulty = difficulty
	g.finished.connect(func(a):
		if a == "again":
			ready_then("Fencing", func(): go_fence(n, difficulty))
		else:
			go_sports())
	g.phone_message.connect(_route_game_message)
	_switch(g)


func go_tt_options() -> void:
	var s := TTOptions.new()
	s.roster = roster
	s.done.connect(func(a):
		if a == "back":
			go_lobby("table tennis")
			return
		var pts: int = s.points_to
		var bo: int = s.best_of
		var d: int = s.difficulty
		var start := func(): ready_then("Table Tennis", func(): go_tt(pts, bo, d))
		if _tt_tutorial_seen or Prefs.get_value("tutorial_hidden", "tt", false):
			start.call()
		else:
			var t := TutorialScreen.new()
			t.pages = TutorialScreen.TABLE_TENNIS
			t.title = "How to play table tennis"
			t.finish_text = "Let's play!"
			t.done.connect(func(x):
				_tt_tutorial_seen = true
				if x == "never":
					Prefs.set_value("tutorial_hidden", "tt", true)
				start.call())
			_switch(t))
	_switch(s)


func go_tt(pts := 11, bo := 1, difficulty := 1) -> void:
	_again = func(): ready_then("Table Tennis", func(): go_tt(pts, bo, difficulty))
	var g := TTGame.new()
	g.roster = roster
	g.points_to = pts
	g.best_of = bo
	g.difficulty = difficulty
	g.finished.connect(func(a):
		if a == "again":
			ready_then("Table Tennis", func(): go_tt(pts, bo, difficulty))
		else:
			go_sports())
	g.phone_message.connect(_route_game_message)
	_switch(g)


var _kart_tutorial_seen := false
var _fight_tutorial_seen := false


func go_fight(difficulty := 1) -> void:
	_again = func(): ready_then("Fight", func(): go_fight(difficulty))
	var g := FightGame.new()
	g.roster = roster
	g.difficulty = difficulty
	g.finished.connect(func(a):
		if a == "again":
			ready_then("Fight", func(): go_fight(difficulty))
		else:
			go_sports())
	g.phone_message.connect(_route_game_message)
	_switch(g)


func go_kart_options() -> void:
	var s := KartOptions.new()
	s.roster = roster
	s.done.connect(func(a):
		if a == "back":
			go_lobby("kart")
			return
		var lp: int = s.laps
		var d: int = s.difficulty
		var start := func(): ready_then("Kart", func(): go_kart(lp, d))
		if _kart_tutorial_seen or Prefs.get_value("tutorial_hidden", "kart", false):
			start.call()
		else:
			var t := TutorialScreen.new()
			t.pages = TutorialScreen.KART
			t.title = "How to race"
			t.finish_text = "Let's race!"
			t.done.connect(func(x):
				_kart_tutorial_seen = true
				if x == "never":
					Prefs.set_value("tutorial_hidden", "kart", true)
				start.call())
			_switch(t))
	_switch(s)


func go_kart(laps := 3, difficulty := 1) -> void:
	_again = func(): ready_then("Kart", func(): go_kart(laps, difficulty))
	var g := KartGame.new()
	g.roster = roster
	g.laps = laps
	g.difficulty = difficulty
	for arg in OS.get_cmdline_user_args(): # test helpers
		if arg.begins_with("--laps="):
			g.laps = int(arg.get_slice("=", 1))
	g.finished.connect(func(a):
		if a == "again":
			ready_then("Kart", func(): go_kart(laps, difficulty))
		else:
			go_sports())
	g.phone_message.connect(_route_game_message)
	_switch(g)


func _open_lobby_state() -> void:
	roster.lock_to("")
	if not roster.lobby_open:
		roster.lobby_open = true
		roster.refresh()


func _start_from_lobby() -> void:
	roster.lobby_open = false
	roster.ensure_keyboard_player()
	roster.refresh()
	if _tutorial_seen or Prefs.get_value("tutorial_hidden", "bowling", false):
		ready_then("Bowling", go_bowling)
	else:
		go_tutorial()


func go_tutorial() -> void:
	var s := TutorialScreen.new()
	s.done.connect(func(a):
		_tutorial_seen = true
		if a == "never":
			Prefs.set_value("tutorial_hidden", "bowling", true)
		ready_then("Bowling", go_bowling))
	_switch(s)


func go_bowling() -> void:
	_again = func(): ready_then("Bowling", go_bowling)
	var g := BowlingGame.new()
	g.roster = roster
	g.finished.connect(func(a):
		if a == "again":
			ready_then("Bowling", go_bowling)
		else:
			go_sports())
	g.phone_message.connect(_route_game_message)
	_switch(g)


func go_cricket(overs := 1, super_over := true, difficulty := 1) -> void:
	_again = func(): ready_then("Cricket", func(): go_cricket(overs, super_over, difficulty))
	var g := CricketGame.new()
	g.roster = roster
	g.overs = overs
	g.super_over = super_over
	g.difficulty = difficulty
	for arg in OS.get_cmdline_user_args(): # test helpers
		if arg.begins_with("--overs="):
			g.overs = int(arg.get_slice("=", 1))
			g.super_over = false
	g.finished.connect(func(a):
		if a == "again":
			ready_then("Cricket", func(): go_cricket(overs, super_over, difficulty))
		else:
			go_sports())
	g.phone_message.connect(_route_game_message)
	_switch(g)


func _route_game_message(m: Dictionary) -> void:
	var to := str(m.get("to", "*"))
	var data := m.duplicate()
	data.erase("to")
	if to == "*":
		server.broadcast(data)
	else:
		roster.send_to_phone(to, data)


# ------------------------------------------------------------ calibration

## Compulsory before every game: every connected phone calibrates in turn.
## Before every match: everyone holds A to register, then the compulsory
## calibration of every phone, then the match.
func ready_then(sport: String, then: Callable) -> void:
	var s := ReadyScreen.new()
	s.roster = roster
	s.sport = sport
	s.done.connect(func(_a): calibrate_all(func(): _loading(sport, then)))
	_switch(s)


func _loading(sport: String, then: Callable) -> void:
	var s := LoadingScreen.new()
	s.sport = sport
	s.done.connect(func(_a): then.call())
	_switch(s)


func calibrate_all(then: Callable) -> void:
	roster.reset_calibration()
	_keyboard_ok = false
	_calib_then = then
	_next_calibration()


func _next_calibration() -> void:
	if _calib:
		return
	var queue := roster.phones_needing_calibration()
	if not queue.is_empty():
		_show_calibration(queue[0])
		return
	if _calib_then.is_valid() and not roster.any_connected() and not _keyboard_ok:
		_show_calibration(null) # keyboard players confirm with Enter
		return
	var then := _calib_then
	_calib_then = Callable()
	Pad.blocked = false
	if then.is_valid():
		then.call()
	else:
		server.broadcast({"type": "hint", "text": _screen_hint})


func _show_calibration(phone: Players.Phone) -> void:
	_calib = CalibrationScreen.new()
	_calib.roster = roster
	_calib.phone = phone
	_calib.done.connect(_on_calibrated)
	_overlay.add_child(_calib)
	Pad.blocked = true
	if phone:
		roster.set_active(phone.pid)
		for ph in roster.connected_phones():
			var mine := ph == phone
			server.send_to(ph.cid, {"type": "turn", "mine": mine,
				"text": "" if mine else "Waiting for %s to calibrate…" % roster.label_for_phone(phone.pid)})
		roster.send_to_phone(phone.pid, {"type": "hint", "text": "Point at the target on screen and press A"})


func _on_calibrated(action: String) -> void:
	if _calib and _calib.phone == null and action == "ok":
		_keyboard_ok = true
	if _calib:
		_calib.queue_free()
		_calib = null
	server.broadcast({"type": "turn", "mine": true, "text": ""})
	_next_calibration()
	_check_resume()


# ------------------------------------------------------------------ pause

func _game_running() -> bool:
	return _screen != null and not (_screen is Screen) and is_instance_valid(_screen)


func pause_game(reason: String, title: String, text: String) -> void:
	if not _game_running():
		return
	_paused_for = reason
	get_tree().paused = true
	Engine.time_scale = 1.0
	Pad.release_all()
	_pause_ov.title = title
	_pause_ov.text = text
	_pause_ov.keys = "Esc  Resume    R  Restart    M  Change sport    T  Title" if reason == "host" else "M  Change sport    T  Title"
	_pause_ov.showing = true
	var acts := ["resume", "restart", "sports", "quit"] if reason == "host" else ["sports", "quit"]
	var host := roster.host_pid()
	for ph in roster.connected_phones():
		var t2 := text if ph.pid == host else ("The host has paused the game" if reason == "host" else text)
		server.send_to(ph.cid, {"type": "paused", "on": true, "title": title, "text": t2, "actions": acts})


func resume_game() -> void:
	_paused_for = ""
	_waiting.clear()
	get_tree().paused = false
	_pause_ov.showing = false
	server.broadcast({"type": "paused", "on": false})


func _pause_action(act: String) -> void:
	if _paused_for == "":
		return
	match act:
		"resume":
			if _paused_for == "host":
				resume_game()
		"restart":
			if _paused_for == "host" and _again.is_valid():
				resume_game()
				_again.call()
		"sports":
			resume_game()
			go_sports()
		"quit":
			resume_game()
			go_title()


## A player's phone dropped (or its screen went off) mid-match: wait for it.
func _wait_for_phone(pid: String) -> void:
	if not _game_running() or roster.players_of(pid).is_empty():
		return
	if not _waiting.has(pid):
		_waiting.append(pid)
	var names: Array[String] = []
	for w in _waiting:
		names.append(roster.label_for_phone(w))
	pause_game("phones", "Waiting for %s" % ", ".join(names),
		"Reconnecting… open the controller page again\nand keep the phone screen on.")


## Resume once every phone we waited for is back (and has calibrated).
func _check_resume() -> void:
	if _paused_for != "phones" or _calib != null:
		return
	for w in _waiting:
		if not roster.is_phone_connected(w) or roster.players_of(w).any(func(p): return p.away):
			return
	if not roster.phones_needing_calibration().is_empty():
		_next_calibration()
		return
	resume_game()
	toast("Back in the game!")


func _on_extra(cid: int, msg: Dictionary) -> void:
	var pid: String = roster._cid_to_pid.get(cid, "")
	if pid == "" or pid != roster.host_pid():
		return
	match str(msg.get("type", "")):
		"pause":
			if _paused_for == "" and _game_running():
				pause_game("host", "Paused", "The host can resume on their phone")
		"pause_action":
			_pause_action(str(msg.get("act", "")))


# ----------------------------------------------------------------- phones

func _on_phone_joined(pid: String) -> void:
	var mine := roster.players_of(pid)
	toast(("%s joined!" % mine[0].name) if not mine.is_empty() else "Phone connected (game in progress)")
	server.broadcast({"type": "hint", "text": _screen_hint})
	_next_calibration()
	if _paused_for != "":
		# tell the phone the game is paused
		var host := roster.host_pid()
		var acts := ["resume", "restart", "sports", "quit"] if _paused_for == "host" else ["sports", "quit"]
		roster.send_to_phone(pid, {"type": "paused", "on": true, "title": _pause_ov.title,
			"text": _pause_ov.text if pid == host else "Paused", "actions": acts})
	_check_resume()


func _on_phone_left(pid: String) -> void:
	var who := roster.label_for_phone(pid)
	toast("%s's phone disconnected" % who)
	if _screen is LobbyScreen:
		roster.prune_disconnected()
	_wait_for_phone(pid)


func _on_phone_away(pid: String, away: bool) -> void:
	if away:
		toast("%s's phone screen is off – keep it awake!" % roster.label_for_phone(pid), 3.0)
		_wait_for_phone(pid)
	else:
		_check_resume()


func _on_message(cid: int, msg: Dictionary) -> void:
	if not roster.handle(cid, msg):
		_on_extra(cid, msg)


func _switch(node: Node) -> void:
	var tw := create_tween()
	if _screen:
		tw.tween_property(_wipe, "progress", 1.0, 0.28).from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	if get_tree().paused:
		resume_game()
	_skip.active = false
	if not (node is Screen):
		node.process_mode = Node.PROCESS_MODE_PAUSABLE # games stop while paused
	tw.tween_callback(func():
		if _screen:
			_screen.queue_free()
		_screen = node
		_update_audio(node)
		PillButton.reset_stagger()
		_update_backdrop(node)
		if node is Control:
			_ui.add_child(node)
		else:
			add_child(node)
		if node is Screen:
			_screen_hint = (node as Screen).phone_hint
			if _calib == null:
				server.broadcast({"type": "turn", "mine": true, "text": ""})
				server.broadcast({"type": "hint", "text": _screen_hint}))
	if _fade.color.a > 0.0:
		tw.tween_property(_fade, "color:a", 0.0, 0.25)
	else:
		tw.tween_property(_wipe, "progress", 2.0, 0.34).from(1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Menu music in the menus; each sport has its own sound: a crowd in the
## stadiums, birds in the park, a funky groove in the bowling alley.
func _update_audio(node: Node) -> void:
	if node is Screen:
		Sfx.music("menu")
		Sfx.ambience("")
	elif node is BowlingGame:
		Sfx.music("alley")
		Sfx.ambience("")
	elif node is TTGame:
		Sfx.music("")
		Sfx.ambience("park")
	elif node is CricketGame:
		Sfx.music("")
		Sfx.ambience("stadium", 1.0)
	elif node is TennisGame:
		Sfx.music("")
		Sfx.ambience("stadium", 0.55) # tennis crowds hush during points
	elif node is FenceGame:
		Sfx.music("")
		Sfx.ambience("stadium", 0.7)
	elif node is KartGame:
		Sfx.music("race")
		Sfx.ambience("")
	elif node is FightGame:
		Sfx.music("fight")
		Sfx.ambience("park", 0.35)


## Live 3D island behind the menus; removed while a game is running.
func _update_backdrop(node: Node) -> void:
	var want := node is Screen and not (node is TutorialScreen or node is SafetyScreen)
	Screen.backdrop = want
	if want and _backdrop == null:
		_backdrop = MenuBackdrop.new()
		add_child(_backdrop)
		move_child(_backdrop, 0)
	elif not want and _backdrop != null:
		_backdrop.queue_free()
		_backdrop = null


func toast(text: String, secs := 2.0) -> void:
	_toast.text = text
	_toast_t = secs


func _update_qr() -> void:
	var ip := "127.0.0.1" if _ips.is_empty() else _ips[_ip_index]
	_url = "https://%s:%d/" % [ip, ControllerServer.HTTPS_PORT]
	server.redirect_host = ip
	var others := PackedStringArray()
	for i in _ips.size():
		if i != _ip_index:
			others.append(_ips[i])
	var img := QRCode.encode(_url).to_image(8, 2)
	_qr_tex = ImageTexture.create_from_image(img)
	_connect.set_qr(img, _url, others)
	if _screen is LobbyScreen:
		(_screen as LobbyScreen).qr = _qr_tex
		(_screen as LobbyScreen).url = _url


func _process(delta: float) -> void:
	var connected := roster.any_connected()
	var on_bowling := _screen is BowlingGame
	if _calib:
		Pad.pointer_visible = false
	elif _screen is Screen:
		Pad.pointer_visible = (_screen as Screen).wants_pointer
	elif on_bowling:
		Pad.pointer_visible = (_screen as BowlingGame).state == BowlingGame.State.OVER
	elif _screen is CricketGame:
		Pad.pointer_visible = (_screen as CricketGame).phase == CricketGame.Phase.OVER
	elif _screen is TennisGame:
		Pad.pointer_visible = (_screen as TennisGame).phase == TennisGame.Phase.OVER
	elif _screen is FenceGame:
		Pad.pointer_visible = (_screen as FenceGame).phase == FenceGame.Phase.OVER
	elif _screen is TTGame:
		Pad.pointer_visible = (_screen as TTGame).phase == TTGame.Phase.OVER
	elif _screen is FightGame:
		Pad.pointer_visible = (_screen as FightGame).phase == FightGame.Phase.OVER and (_screen as FightGame).hud.results >= 0
	elif _screen is KartGame:
		Pad.pointer_visible = (_screen as KartGame).phase == KartGame.Phase.OVER and (_screen as KartGame).hud.results
	if _game_running():
		var rp = _screen.get("replay")
		if rp != null and rp.playing:
			Pad.pointer_visible = false # highlight replay showing
	_cursor.visible = Pad.pointer_visible
	_skip.active = _paused_for == "" and _calib == null and _game_running() and _screen.has_method("skippable") and _screen.skippable()
	_connect.want_visible = not connected and not (_screen is LobbyScreen)
	_connect.compact = not (_calib != null or _screen is SafetyScreen or _screen is HomeScreen)
	if _screen is HomeScreen:
		(_screen as HomeScreen).connected = connected
	if _toast_t > 0.0:
		_toast_t -= delta
		_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F11:
				var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			KEY_Q:
				_connect.user_hidden = not _connect.user_hidden
			KEY_ESCAPE:
				if _paused_for == "host":
					resume_game()
				elif _paused_for == "" and _game_running():
					pause_game("host", "Paused", "Press Esc to resume")
			KEY_R:
				if _paused_for == "host":
					_pause_action("restart")
			KEY_M:
				if _paused_for != "":
					_pause_action("sports")
			KEY_T:
				if _paused_for != "":
					_pause_action("quit")
			KEY_TAB:
				if _ips.size() > 1:
					_ip_index = (_ip_index + 1) % _ips.size()
					_update_qr()


## Test helper: `-- --screenshot=out.png --delay=5 [--wait-phone]`.
func _maybe_screenshot() -> void:
	var path := ""
	var delay := 5.0
	var wait_phone := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			path = arg.get_slice("=", 1)
		elif arg.begins_with("--delay="):
			delay = float(arg.get_slice("=", 1))
		elif arg == "--wait-phone":
			wait_phone = true
	if path == "":
		return
	if wait_phone:
		while not roster.any_connected():
			await get_tree().process_frame
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	if OS.get_cmdline_user_args().has("--quit"):
		get_tree().quit()


# ------------------------------------------------------------ small views

class CursorView:
	extends Control

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	var _tilt := 0.0
	var _last := Vector2.ZERO

	func _process(delta: float) -> void:
		# lean a little in the direction of movement
		var vx := (Pad.pointer.x - _last.x) / maxf(delta, 0.001)
		_last = Pad.pointer
		_tilt = lerpf(_tilt, clampf(vx / 4000.0, -0.25, 0.25), 1.0 - exp(-delta * 10.0))
		queue_redraw()

	## Pointing hand; the fingertip is the hotspot.
	func _draw() -> void:
		var p := Pad.pointer
		var s := 1.15
		draw_set_transform(p + Vector2(5, 7), -0.35 + _tilt, Vector2.ONE * s)
		_hand(Color(0, 0, 0, 0.18), 3.5)
		draw_set_transform(p, -0.35 + _tilt, Vector2.ONE * s)
		_hand(UI.BLUE_DARK, 3.5) # outline
		_hand(Color.WHITE, 0.0) # fill
		# knuckle creases + cuff
		draw_line(Vector2(6, 33), Vector2(6, 40), Color("c5d3dc"), 2.0, true)
		draw_line(Vector2(13, 35), Vector2(13, 42), Color("c5d3dc"), 2.0, true)
		draw_line(Vector2(-6, 58), Vector2(22, 58), UI.BLUE, 5.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _hand(c: Color, grow: float) -> void:
		var cap := func(a: Vector2, b: Vector2, r: float):
			draw_line(a, b, c, (r + grow) * 2.0, true)
			draw_circle(a, r + grow, c)
			draw_circle(b, r + grow, c)
		cap.call(Vector2(0, 6), Vector2(0, 30), 6.5) # index finger
		cap.call(Vector2(7, 32), Vector2(7, 40), 5.8) # folded fingers
		cap.call(Vector2(13.5, 34), Vector2(13.5, 42), 5.6)
		cap.call(Vector2(19.5, 37), Vector2(19.5, 44), 5.2)
		cap.call(Vector2(-9, 44), Vector2(-14, 33), 5.5) # thumb
		var palm := StyleBoxFlat.new()
		palm.bg_color = c
		palm.set_corner_radius_all(int(9 + grow))
		draw_style_box(palm, Rect2(Vector2(-11 - grow, 30 - grow), Vector2(36 + grow * 2, 28 + grow * 2)))


class ConnectCard:
	extends PanelContainer
	var want_visible := true
	var user_hidden := false
	var compact := false
	var _full: VBoxContainer
	var _pill: Label
	var _qr: TextureRect
	var _url: Label
	var _others: Label

	func _init() -> void:
		add_theme_stylebox_override("panel", UI.panel_style(UI.WHITE, UI.BLUE, 24, 3))
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		add_child(v)
		_full = v
		_pill = UI.label("●  Phone not connected (press Q for QR code)", 18, Color("d9822b"), true)
		add_child(_pill)
		v.add_child(UI.label("Connect your phone", 20, UI.INK_DARK, true, HORIZONTAL_ALIGNMENT_CENTER))
		_qr = TextureRect.new()
		_qr.custom_minimum_size = Vector2(190, 190)
		_qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_qr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		v.add_child(_qr)
		_url = UI.label("", 17, UI.BLUE_DARK, true, HORIZONTAL_ALIGNMENT_CENTER)
		v.add_child(_url)
		v.add_child(UI.label("Same Wi-Fi · scan with camera\nOn the warning page: Show Details →\nvisit this website", 14, UI.INK, false, HORIZONTAL_ALIGNMENT_CENTER))
		_others = UI.label("", 13, UI.INK_SOFT, false, HORIZONTAL_ALIGNMENT_CENTER)
		v.add_child(_others)

	func set_qr(img: Image, url: String, others: PackedStringArray) -> void:
		_qr.texture = ImageTexture.create_from_image(img)
		_url.text = url
		_others.text = "" if others.is_empty() else "Not working? Tab: " + ", ".join(others)

	func _process(_d: float) -> void:
		visible = want_visible and (not user_hidden or compact)
		_full.visible = not compact
		_pill.visible = compact
		if compact and user_hidden:
			_full.visible = true
			_pill.visible = false
		reset_size()
		var vs := get_viewport().get_visible_rect().size
		position = Vector2(vs.x - size.x - 24, vs.y - size.y - 24)
