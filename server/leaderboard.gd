extends RefCounted
## The leaderboard: every player's stats and score points, best first.
## It is kept in a small Supabase database (DB_URL), which remembers it for good. Two functions there do the work:
## aop_score_put saves a player and aop_score_top gives the ten best. The key below is the public one: it can only
## call functions like those, and the table itself is closed. Set LEADERBOARD_DB=off to run without the database (tests).
## The server also keeps its own copy, in memory and in a file (LEADERBOARD_FILE, or leaderboard.json in the user
## folder), for when the database does not answer. A free server on Render forgets that copy when it goes to sleep.

const Score := preload("res://server/score.gd")
const DB_URL := "https://ttvqvuvywxtkpobgljgy.supabase.co/rest/v1/rpc/"
const DB_KEY := "sb_publishable_jbirgtDAB_doGzTDfdCe-A_hPyvZ873"
const DB_MOST := 12          # requests at the same time
const DB_RETRY := 20.0       # seconds to wait after one went wrong
const MOST := 5000         # players remembered; the lowest scores go first

var rows: Dictionary = {}  # account id -> {name, planet, look, score, stats, lock}
var order: Array = []      # account ids, best first
var path: String = ""
var save_in: float = -1.0  # seconds until the next save, or -1

var host: Node = null      # the requests hang under this node; null without a database
var busy: int = 0          # requests on their way
var waiting: Dictionary = {}   # entries to save in the database: id and lock -> what to send
var saving: bool = false
var rest: float = 0.0      # seconds until the next try
var saved: Dictionary = {} # id and lock -> what the database already has


func open(root: Node) -> void:
	if OS.get_environment("LEADERBOARD_DB") != "off":
		host = root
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
	print("Leaderboard: %d players here, database %s" % [rows.size(), "on" if host != null else "off"])


func update(delta: float) -> void:
	rest = maxf(0.0, rest - delta)
	if not waiting.is_empty() and not saving and rest <= 0.0:
		save_next()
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
	var s: Dictionary = Score.clean(stats)
	if s["played"] == 0:
		return
	if host != null and waiting.size() < 500:   # the database checks the key itself
		var body := {"p_id": id, "p_key": key, "p_name": who, "p_planet": planet, "p_look": look, "p_stats": s, "p_rules": 2}
		if saved.get(id + lock) != hash(body):
			waiting[id + lock] = body
	if rows.has(id) and rows[id]["lock"] != lock:
		return
	rows[id] = {"name": who, "planet": planet, "look": look, "stats": s, "score": Score.points(s), "lock": lock}
	sort()
	if order.size() > MOST:
		rows.erase(order.pop_back())
	if save_in < 0.0:
		save_in = 3.0


func save_next() -> void:
	var k: String = waiting.keys()[0]
	var body: Dictionary = waiting[k]
	saving = true
	ask_db("aop_score_put", body, func(answer) -> void:
		saving = false
		if answer == null:   # try again later, after the others
			rest = DB_RETRY
			var newest = waiting[k]
			waiting.erase(k)
			waiting[k] = newest
			return
		if saved.size() > MOST:
			saved.clear()
		saved[k] = hash(body)
		if waiting.get(k) == body:   # nothing newer came in meanwhile
			waiting.erase(k))


## Calls a function in the database. done gets its answer, or null when that did not work.
func ask_db(what: String, body: Dictionary, done: Callable) -> void:
	if host == null or busy >= DB_MOST:
		done.call(null)
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	host.add_child(http)
	busy += 1
	http.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, data: PackedByteArray) -> void:
		busy -= 1
		http.queue_free()
		var fine := result == HTTPRequest.RESULT_SUCCESS and code == 200
		if not fine:
			print("Leaderboard database: %s did not work (result %d, code %d)" % [what, result, code])
		done.call(JSON.parse_string(data.get_string_from_utf8()) if fine else null))
	var err := http.request(DB_URL + what, ["apikey: " + DB_KEY, "Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		busy -= 1
		http.queue_free()
		done.call(null)


## The leaderboard for one account, from the database, or from the server's own copy if that does not answer.
func fetch(id: String, done: Callable) -> void:
	if host == null:
		done.call(top_for(id))
		return
	ask_db("aop_score_top", {"p_id": id.substr(0, 16)}, func(answer) -> void:
		if answer is Dictionary and answer.get("top") is Array:
			answer["t"] = "leaders"
			done.call(answer)
		else:
			done.call(top_for(id)))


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
