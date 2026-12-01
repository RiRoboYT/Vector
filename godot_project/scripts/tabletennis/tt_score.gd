class_name TTScore
extends RefCounted
## Table tennis scoring: games to 11 (or a quick 6), win by 2. Serve changes
## every 2 points, and every point from 10-all (5-all in a quick game).
## Match: best of `best_of` games. Player 0 = near end, 1 = far end.

var points_to := 11
var best_of := 1
var games_to_win := 1
var points := [0, 0]
var games := [0, 0]
var server_team := 0
var _first_server := 0 # served first in this game
var game_count := 0


func setup(p_points_to: int, p_best_of: int, first_server: int) -> void:
	points_to = p_points_to
	best_of = p_best_of
	games_to_win = best_of / 2 + 1
	points = [0, 0]
	games = [0, 0]
	_first_server = first_server
	server_team = first_server
	game_count = 0


func deuce() -> bool:
	return points[0] >= points_to - 1 and points[1] >= points_to - 1


## Returns "point", "game" or "match".
func point_to(team: int) -> String:
	points[team] += 1
	var a: int = points[team]
	var b: int = points[1 - team]
	if a >= points_to and a - b >= 2:
		games[team] += 1
		game_count += 1
		points = [0, 0]
		_first_server = 1 - _first_server
		server_team = _first_server
		return "match" if games[team] >= games_to_win else "game"
	var total: int = points[0] + points[1]
	if deuce():
		server_team = _first_server if total % 2 == 0 else 1 - _first_server
	else:
		server_team = _first_server if (total / 2) % 2 == 0 else 1 - _first_server
	return "point"


func point_label(team: int) -> String:
	return str(points[team])


## e.g. "5–3", "10–10 · Deuce", "Game point".
func call_text(names: Array) -> String:
	var s := "%d–%d" % [points[server_team], points[1 - server_team]]
	if deuce() and points[0] == points[1]:
		return s + "  ·  Deuce"
	for t in 2:
		if points[t] >= points_to - 1 and points[t] > points[1 - t]:
			var match_pt: bool = games[t] + 1 >= games_to_win
			return s + "  ·  %s point %s" % ["Match" if match_pt else "Game", str(names[t])]
	return s


func winner() -> int:
	return 0 if games[0] > games[1] else 1
