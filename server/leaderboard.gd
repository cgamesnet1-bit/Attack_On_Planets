extends RefCounted
## The leaderboard: every player's stats and score points, best first.
## It is kept in memory and in a file (LEADERBOARD_FILE, or leaderboard.json in the user folder).
## NOTE: a free server on Render forgets its files each time it goes to sleep. Then the board starts
## empty, and every player is back on it the next time their game connects.

const Score := preload("res://server/score.gd")
const MOST := 5000         # players remembered; the lowest scores go first

var rows: Dictionary = {}  # account id -> {name, planet, look, score, stats, lock}
var order: Array = []      # account ids, best first
var path: String = ""
var save_in: float = -1.0  # seconds until the next save, or -1


func open(_root: Node) -> void:
	path = OS.get_environment("LEADERBOARD_FILE")
	if path == "":
		path = "user://leaderboard.json"
	if FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			for id in data:
				var e = data[id]
				if e is Dictionary and e.has("lock"):
					rows[id] = {"name": str(e.get("name", "Player")), "planet": int(e.get("planet", 0)), "look": e.get("look", []),
						"stats": Score.clean(e.get("stats")), "lock": str(e["lock"])}
					rows[id]["score"] = Score.points(rows[id]["stats"])
	sort()
	print("Leaderboard: %d players" % rows.size())


func update(delta: float) -> void:
	if save_in >= 0.0:
		save_in -= delta
		if save_in < 0.0:
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify(rows))


## A player's newest stats. The key is a secret of that player's computer: only who has it can change the entry.
func put(id: String, key: String, stats, who: String, planet: int, look: Array) -> void:
	if id.length() < 4 or id.length() > 16 or not id.is_valid_hex_number() or key.length() < 16 or key.length() > 64:
		return
	var lock := key.sha256_text()
	if rows.has(id) and rows[id]["lock"] != lock:
		return
	var s: Dictionary = Score.clean(stats)
	if s["played"] == 0:
		return
	rows[id] = {"name": who, "planet": planet, "look": look, "stats": s, "score": Score.points(s), "lock": lock}
	sort()
	if order.size() > MOST:
		rows.erase(order.pop_back())
	if save_in < 0.0:
		save_in = 3.0


func sort() -> void:
	order = rows.keys()
	order.sort_custom(func(a, b): return rows[a]["score"] > rows[b]["score"] if rows[a]["score"] != rows[b]["score"] else a < b)


## The ten best, and the place of one account (0 if it is not on the board). Never sends ids or keys.
func top_for(id: String) -> Dictionary:
	var top: Array = []
	for k in order.slice(0, 10):
		var e: Dictionary = rows[k]
		var out := {"name": e["name"], "planet": e["planet"], "look": e["look"], "score": e["score"], "you": k == id}
		out.merge(e["stats"])
		top.append(out)
	return {"t": "leaders", "top": top, "total": rows.size(), "rank": order.find(id) + 1}
