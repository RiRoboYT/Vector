class_name SessionStats
## This session's stats and records per sport (wiped when the game closes):
## wins, best bowling score, strikes, fastest serve, longest rally, sixes...
## Only human players are counted.

## Called with a line of text when someone sets a new session record.
static var on_record := Callable()

## sport -> key -> name -> value
static var data := {}
## Names of the human players (set by the game's roster).
static var roster: Players


static func _human(who: String) -> bool:
	if who == "":
		return false
	if roster == null:
		return not who.begins_with("CPU")
	for p in roster.players:
		if p.name == who:
			return true
	return false

const SPORTS := ["Bowling", "Cricket", "Tennis", "Table Tennis", "Fencing", "Kart", "Fight"]
## key -> [label, kind] kind: "sum" (total) or "max" (best), shown in this order
const KEYS := {
	"wins": ["Wins", "sum"],
	"played": ["Matches", "sum"],
	"best_score": ["Best game", "max"],
	"strikes": ["Strikes", "sum"],
	"spares": ["Spares", "sum"],
	"fastest_serve": ["Fastest serve (km/h)", "max"],
	"aces": ["Aces", "sum"],
	"longest_rally": ["Longest rally (shots)", "max"],
	"touches": ["Touches", "sum"],
	"sixes": ["Sixes", "sum"],
	"podiums": ["Podiums (top 3)", "sum"],
	"rounds": ["Rounds won", "sum"],
	"fours": ["Fours", "sum"],
}
const RECORD_TEXT := {
	"best_score": "best bowling game",
	"fastest_serve": "fastest serve",
	"longest_rally": "longest rally",
}


static func _cell(sport: String, key: String) -> Dictionary:
	if not data.has(sport):
		data[sport] = {}
	if not data[sport].has(key):
		data[sport][key] = {}
	return data[sport][key]


static func add(sport: String, key: String, who: String, v := 1.0) -> void:
	if not _human(who):
		return
	var c := _cell(sport, key)
	c[who] = float(c.get(who, 0.0)) + v


## Keep the best value; announces a new session record (over everyone).
static func best(sport: String, key: String, who: String, v: float) -> void:
	if not _human(who):
		return
	var c := _cell(sport, key)
	var top := -INF
	for k in c:
		top = maxf(top, float(c[k]))
	if v > float(c.get(who, -INF)):
		c[who] = v
	if v > top and top > -INF and on_record.is_valid() and RECORD_TEXT.has(key):
		on_record.call("New session record! %s – %s: %d" % [who, RECORD_TEXT[key], roundi(v)])


## A finished match: everyone played, the winners won.
static func match_result(sport: String, players: Array, winners: Array) -> void:
	for p in players:
		add(sport, "played", str(p))
	for w in winners:
		add(sport, "wins", str(w))


static func is_empty() -> bool:
	return data.is_empty()


## Rows for one sport: [[label, [[name, value], ...sorted best first]], ...]
static func rows(sport: String) -> Array:
	var out := []
	var d: Dictionary = data.get(sport, {})
	for key in KEYS:
		if not d.has(key) or (d[key] as Dictionary).is_empty():
			continue
		var pairs := []
		for who in d[key]:
			pairs.append([who, float(d[key][who])])
		pairs.sort_custom(func(a, b): return a[1] > b[1])
		out.append([KEYS[key][0], pairs])
	return out
