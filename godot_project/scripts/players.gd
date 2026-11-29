class_name Players
extends Node
## Phones and players.
##
## Every phone scans the same QR code. On connect the page sends "hello" with
## a persistent id (kept in the phone's browser), so a phone that drops out
## and reconnects gets its own slot back. Each phone has its own MotionInput
## (its own calibration). A phone can host extra "guest" players who share it.
##
## Input routing: in menus any phone can drive the pointer (the last one that
## pressed a button takes over). During a turn input is locked to the current
## player's phone.

signal changed
signal phone_button(pid: String, id: String, down: bool)
signal gyro_sample(t_ms: float, rate_x: float, rate_y: float, rate_z: float) # active phone only
signal phone_joined(pid: String)
signal phone_left(pid: String)
signal phone_away(pid: String, away: bool)

const MAX_PLAYERS := 8
## A player who has not chosen yet shows this grey.
const UNSET := Color(0.74, 0.76, 0.8)
const COLOR_NAMES := ["Sky blue", "Red", "Green", "Orange", "Purple", "Pink", "Teal", "Brown"]
const COLORS := [
	Color("31b8e8"), Color("ff6b5a"), Color("4cc76a"), Color("ffb020"),
	Color("a77cf0"), Color("ff7fb5"), Color("2fc4b2"), Color("8a6a4f"),
]

var server: ControllerServer
var phones := {} # pid -> Phone
var players: Array[Player] = []
var active_pid := ""
var locked := false
var lobby_open := true # new phones become players while true

var _cid_to_pid := {}


class Phone:
	var pid := ""
	var cid := -1
	var motion: MotionInput
	var calibrated := false

	func connected() -> bool:
		return cid >= 0


class Player:
	var name := ""
	var pid := ""
	var color := Color.WHITE
	var guest := false
	## Chosen on the phone each session: name, colour, gender (+ random look).
	var set_up := true
	var avatar := {}
	var sensitivity := 1.0 # swing sensitivity multiplier
	var away := false # phone screen off / app in the background


func _ready() -> void:
	server.client_connected.connect(func(_cid): pass) # wait for "hello"
	server.client_disconnected.connect(_on_disconnect)


# ------------------------------------------------------------- messages

## Returns true if the message was handled here.
func handle(cid: int, msg: Dictionary) -> bool:
	var t := str(msg.get("type", ""))
	if t == "hello":
		_on_hello(cid, msg)
		return true
	var pid: String = _cid_to_pid.get(cid, "")
	if pid == "":
		return true # ignore phones that have not said hello
	var ph: Phone = phones[pid]
	match t:
		"sensor":
			ph.motion.handle_sensor(msg)
		"btn":
			var id := str(msg.get("id", ""))
			var down := bool(msg.get("down", false))
			phone_button.emit(pid, id, down)
			if not locked and down:
				set_active(pid)
			if pid == active_pid:
				Pad.phone_button(id, down)
		"names":
			var names: Array = msg.get("names", [])
			var mine := players_of(pid)
			for i in mine.size():
				if i < names.size():
					var n := str(names[i]).strip_edges().left(14)
					mine[i].name = n if n != "" else _default_name(mine[i])
			_after_change()
		"hands":
			var left: Array = msg.get("left", [])
			var mine2 := players_of(pid)
			for i in mine2.size():
				if i < left.size():
					mine2[i].set_meta("left", bool(left[i]))
			_after_change()
		"profile":
			_on_profile(pid, msg)
		"look":
			var mine3 := players_of(pid)
			var li := int(msg.get("index", 0))
			if li >= 0 and li < mine3.size():
				var pl := mine3[li]
				var g := str(msg.get("gender", pl.avatar.get("gender", "boy")))
				pl.avatar = Toon.random_avatar("girl" if g == "girl" else "boy")
				_after_change()
		"prefs":
			var mine4 := players_of(pid)
			var pi := int(msg.get("index", 0))
			if pi >= 0 and pi < mine4.size():
				if msg.has("left"):
					mine4[pi].set_meta("left", bool(msg["left"]))
				if msg.has("sens"):
					mine4[pi].sensitivity = clampf(float(msg["sens"]), 0.5, 2.0)
				_after_change()
		"kick":
			if pid == host_pid():
				kick(int(msg.get("num", 0)) - 1)
		"rejoin":
			_kicked.erase(pid)
			if lobby_open and players_of(pid).is_empty() and players.size() < MAX_PLAYERS:
				_new_player(pid)
				_after_change()
		"away":
			_set_away(pid, true)
		"back":
			_set_away(pid, false)
		"add_guest":
			add_guest(pid)
		"remove_guest":
			remove_player_at(int(msg.get("index", -1)), pid)
		"calibrate":
			if ph.motion.has_data:
				ph.motion.calibrate()
			ph.set_meta("center_request", true) # kart steering: re-centre too
		"kartaxis":
			ph.set_meta("kart_axis", clampf(float(msg.get("axis", -1)), -1.0, 1.0))
		_:
			return false
	return true


func _on_hello(cid: int, msg: Dictionary) -> void:
	var pid := str(msg.get("pid", "")).left(40)
	if pid == "":
		pid = "cid%d" % cid
	var ph: Phone = phones.get(pid)
	var is_new := ph == null
	if is_new:
		ph = Phone.new()
		ph.pid = pid
		ph.motion = MotionInput.new()
		add_child(ph.motion)
		ph.motion.gyro_sample.connect(func(t, rx, ry, rz):
			if pid == active_pid:
				gyro_sample.emit(t, rx, ry, rz))
		phones[pid] = ph
	elif ph.cid >= 0:
		_cid_to_pid.erase(ph.cid)
	ph.cid = cid
	ph.calibrated = false # every (re)connect must calibrate again
	ph.motion.reset_connection()
	_cid_to_pid[cid] = pid
	if players_of(pid).is_empty() and lobby_open and players.size() < MAX_PLAYERS and not _kicked.has(pid):
		_new_player(pid)
	for p in players_of(pid):
		p.away = false
	if active_pid == "" or not is_phone_connected(active_pid):
		set_active(pid)
	phone_joined.emit(pid)
	_after_change()


func _on_disconnect(cid: int) -> void:
	var pid: String = _cid_to_pid.get(cid, "")
	_cid_to_pid.erase(cid)
	if pid == "" or not phones.has(pid):
		return
	var ph: Phone = phones[pid]
	if ph.cid == cid:
		ph.cid = -1
		ph.motion.reset_connection()
		if pid == active_pid:
			Pad.release_all()
			if not locked:
				var other := first_connected_pid()
				if other != "":
					set_active(other)
		phone_left.emit(pid)
		_after_change()


# --------------------------------------------------------------- players

## A new player from a phone: name, colour and gender are chosen on the
## phone (a fresh choice every session).
func _new_player(pid: String) -> Player:
	var p := Player.new()
	p.pid = pid
	p.set_up = false
	p.color = UNSET
	p.avatar = Toon.random_avatar("boy")
	players.append(p)
	p.name = _default_name(p)
	return p


## Phone confirms a player's setup. The colour goes to whoever confirms it
## first: if someone else has just taken it, the phone is told to pick again.
func _on_profile(pid: String, msg: Dictionary) -> void:
	var mine := players_of(pid)
	var i := int(msg.get("index", 0))
	if i < 0 or i >= mine.size():
		return
	var p := mine[i]
	var editable := lobby_open or not p.set_up
	var want := Color.html(str(msg.get("color", ""))) if Color.html_is_valid(str(msg.get("color", ""))) else UNSET
	if editable:
		var owner := color_owner(want)
		if want == UNSET or not COLORS.has(want):
			send_to_phone(pid, {"type": "profile_err", "index": i, "text": "Pick a colour first"})
			return
		if owner != null and owner != p:
			send_to_phone(pid, {"type": "profile_err", "index": i,
				"text": "%s was just taken by %s – pick another colour" % [color_name(want), owner.name]})
			_after_change()
			return
		p.color = want
		var g := "girl" if str(msg.get("gender", "boy")) == "girl" else "boy"
		if str(p.avatar.get("gender", "")) != g:
			p.avatar = Toon.random_avatar(g)
	var n := str(msg.get("name", "")).strip_edges().left(14)
	if n != "":
		p.name = _unique_name(n, p)
	elif p.name == "":
		p.name = _default_name(p)
	if msg.has("left"):
		p.set_meta("left", bool(msg["left"]))
	if msg.has("sens"):
		p.sensitivity = clampf(float(msg["sens"]), 0.5, 2.0)
	p.set_up = true
	_after_change()


func _unique_name(n: String, p: Player) -> String:
	var base := n
	var k := 2
	while true:
		var clash := false
		for o in players:
			if o != p and o.name.to_lower() == n.to_lower():
				clash = true
		if not clash:
			return n
		n = "%s %d" % [base.left(11), k]
		k += 1
	return n


## The set-up player wearing colour c (null if free).
func color_owner(c: Color) -> Player:
	for o in players:
		if o.set_up and o.color == c:
			return o
	return null


static func color_name(c: Color) -> String:
	var i := COLORS.find(c)
	return COLOR_NAMES[i] if i >= 0 else "That colour"


func all_set_up() -> bool:
	for p in players:
		if not p.set_up:
			return false
	return true


## Phone of the first player = the host (can pause, remove players).
func host_pid() -> String:
	for p in players:
		if p.pid != "keyboard" and is_phone_connected(p.pid):
			return p.pid
	return ""


var _kicked := {} # pid -> true: removed by the host (until they ask to rejoin)


## Host removes the player at roster index i (with any guests on that phone
## if it is the phone's own player). The host's own player stays.
func kick(i: int) -> void:
	if not lobby_open or i < 0 or i >= players.size():
		return
	var p := players[i]
	if p.pid == host_pid() and not p.guest:
		return
	if p.guest:
		players.erase(p)
	else:
		for q in players_of(p.pid):
			players.erase(q)
		_kicked[p.pid] = true
		send_to_phone(p.pid, {"type": "kicked"})
	_after_change()


func _set_away(pid: String, v: bool) -> void:
	var changed_any := false
	for p in players_of(pid):
		if p.away != v:
			p.away = v
			changed_any = true
	if changed_any:
		phone_away.emit(pid, v)
		_after_change()


func add_guest(pid: String) -> void:
	if not lobby_open or players.size() >= MAX_PLAYERS or not phones.has(pid):
		return
	var p := Player.new()
	p.pid = pid
	p.guest = true
	p.set_up = false
	p.color = UNSET
	p.avatar = Toon.random_avatar("boy")
	# keep a phone's players next to each other
	var insert_at := players.size()
	for i in players.size():
		if players[i].pid == pid:
			insert_at = i + 1
	players.insert(insert_at, p)
	p.name = "Guest %d" % (insert_at + 1)
	_after_change()


func remove_player_at(index: int, pid: String) -> void:
	if not lobby_open:
		return
	var mine := players_of(pid)
	if index <= 0 or index >= mine.size(): # the phone's own player stays
		return
	players.erase(mine[index])
	_after_change()


## Keyboard / mouse play when no phone is connected.
## In the lobby, a phone that leaves takes its players with it.
func prune_disconnected() -> void:
	var keep: Array[Player] = []
	for p in players:
		if p.pid == "keyboard" or is_phone_connected(p.pid):
			keep.append(p)
	if keep.size() != players.size():
		players = keep
		_after_change()


func ensure_keyboard_player() -> void:
	if players.is_empty():
		var p := Player.new()
		p.pid = "keyboard"
		p.color = COLORS[0]
		p.name = "Player 1"
		p.avatar = Toon.random_avatar("boy")
		players.append(p)
		_after_change()


func players_of(pid: String) -> Array[Player]:
	var out: Array[Player] = []
	for p in players:
		if p.pid == pid:
			out.append(p)
	return out


func index_of(p: Player) -> int:
	return players.find(p)


func is_phone_connected(pid: String) -> bool:
	return phones.has(pid) and (phones[pid] as Phone).connected()


func connected_phones() -> Array[Phone]:
	var out: Array[Phone] = []
	for ph in phones.values():
		if ph.connected():
			out.append(ph)
	return out


func first_connected_pid() -> String:
	# prefer the phone of the first player (the host)
	for p in players:
		if is_phone_connected(p.pid):
			return p.pid
	for ph in phones.values():
		if ph.connected():
			return ph.pid
	return ""


func any_connected() -> bool:
	return first_connected_pid() != ""


func active_motion() -> MotionInput:
	var ph: Phone = phones.get(active_pid)
	return ph.motion if ph else null


func set_active(pid: String) -> void:
	if pid == active_pid:
		return
	Pad.release_all()
	active_pid = pid
	var ph: Phone = phones.get(pid)
	Pad.instance_motion = ph.motion if ph else null


## During a turn only `pid` controls the game (falls back to the host's
## phone if that player's phone is not connected). "" unlocks.
func lock_to(pid: String) -> void:
	if pid == "":
		locked = false
		return
	var target := pid if is_phone_connected(pid) else first_connected_pid()
	if target != "":
		set_active(target)
	locked = true


## Phones that still need the compulsory calibration (players' phones first).
func phones_needing_calibration() -> Array[Phone]:
	var out: Array[Phone] = []
	for p in players:
		var ph: Phone = phones.get(p.pid)
		if ph and ph.connected() and not ph.calibrated and not out.has(ph):
			out.append(ph)
	for ph in phones.values():
		if ph.connected() and not ph.calibrated and not out.has(ph):
			out.append(ph)
	return out


func reset_calibration() -> void:
	for ph in phones.values():
		ph.calibrated = false


func label_for_phone(pid: String) -> String:
	var mine := players_of(pid)
	if mine.is_empty():
		return "Spectator"
	var names: Array[String] = []
	for p in mine:
		names.append(p.name)
	return ", ".join(names)


func send_to_phone(pid: String, data: Dictionary) -> void:
	var ph: Phone = phones.get(pid)
	if ph and ph.connected():
		server.send_to(ph.cid, data)


func refresh() -> void:
	_after_change()


func _after_change() -> void:
	# the chosen looks, so every sport dresses players as they chose
	Toon.registered.clear()
	for p in players:
		if not p.avatar.is_empty():
			var av: Dictionary = p.avatar.duplicate()
			if p.set_up:
				av["color"] = p.color
			Toon.registered[Character.seed_for(p.name)] = av
	# colours already taken (by players who confirmed)
	var taken := {}
	for p in players:
		if p.set_up and COLORS.has(p.color):
			taken[p.color.to_html(false)] = p.name
	var palette: Array = []
	for i in COLORS.size():
		palette.append({"color": (COLORS[i] as Color).to_html(false), "name": COLOR_NAMES[i]})
	var roster_list: Array = []
	for p in players:
		roster_list.append({"num": index_of(p) + 1, "name": p.name, "color": p.color.to_html(false),
			"guest": p.guest, "host": p.pid == host_pid() and not p.guest, "on": p.pid == "keyboard" or is_phone_connected(p.pid)})
	var host := host_pid()
	for ph in phones.values():
		var own := players_of(ph.pid)
		ph.motion.sensitivity = own[0].sensitivity if not own.is_empty() else 1.0
	# tell every phone who it is
	for ph in phones.values():
		if not ph.connected():
			continue
		var slots: Array = []
		for p in players_of(ph.pid):
			slots.append({"name": p.name, "num": index_of(p) + 1, "color": p.color.to_html(false), "guest": p.guest,
				"left": p.get_meta("left", false), "setup": p.set_up, "gender": p.avatar.get("gender", "boy"),
				"sens": p.sensitivity})
		server.send_to(ph.cid, {"type": "you", "slots": slots, "lobby": lobby_open,
			"can_add": lobby_open and players.size() < MAX_PLAYERS, "taken": taken, "palette": palette,
			"host": ph.pid == host, "players": roster_list, "kicked": _kicked.has(ph.pid)})
	changed.emit()


func _default_name(p: Player) -> String:
	return "Player %d" % (index_of(p) + 1) if index_of(p) >= 0 else "Player %d" % (players.size() + 1)


func _free_color() -> Color:
	for c in COLORS:
		var used := false
		for p in players:
			if p.color == c:
				used = true
		if not used:
			return c
	return COLORS[players.size() % COLORS.size()]
