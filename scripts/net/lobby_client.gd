extends RefCounted
## Talks to the lobby server (server/lobby_server.gd) over a WebSocket.
## The menu calls poll() every frame and reads `status`, `rooms`, `room` and `my_id`.
## Free servers on Render go to sleep when nobody uses them, and the first connection wakes
## them up, which can take up to a minute. That is the "waking" status.

const VERSION := 8   # the same number as in server/lobby_server.gd

var url: String = ""
var ws: WebSocketPeer = null
var status: String = "off"    # off, connecting, waking, online, error
var error: String = ""        # why we could not connect, or the last error from the server
var error_t: float = 0.0      # how long ago the error came in
var my_id: String = ""
var motd: String = ""
var rooms: Array = []
var room: Dictionary = {}     # the game you are in, or {}
var started: Dictionary = {}  # set when the host starts the match (the menu picks it up)
var started_seed: int = 0     # the seed of that match (every computer builds the same world from it)
var game_msgs: Array = []      # [from lobby id, message] during an online match
var left_why: String = ""     # set when you are removed from a game
var t_try: float = 0.0        # time since we started connecting
var t_list: float = 0.0
var ping_ms: int = -1
var ping_sent: int = 0
var name: String = "Player"
var planet: int = 0
var look: Array = []          # how your planet is customized (see drawing/looks.gd)
# the leaderboard
var leaders: Array = []       # the ten best: {name, planet, look, score, played, wins, kills, sats, you}
var leaders_in: bool = false  # has the server sent it yet?
var leaders_total: int = 0
var my_rank: int = 0          # your place, or 0
var leaders_t: float = 99.0   # seconds since we last asked
var told: String = ""         # the score the server already has from us


func connect_to(u: String) -> void:
	close()
	url = u
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 18
	var err := ws.connect_to_url(url)
	if err != OK:
		status = "error"
		error = "That server address doesn't look right."
		ws = null
		return
	status = "connecting"
	error = ""
	t_try = 0.0


func close() -> void:
	if ws != null:
		ws.close()
	ws = null
	status = "off"
	room = {}
	rooms = []
	my_id = ""
	ping_ms = -1
	told = ""
	leaders_in = false
	leaders_t = 99.0


func online() -> bool:
	return status == "online"


func poll(delta: float) -> void:
	error_t += delta
	leaders_t += delta
	if ws == null:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_CONNECTING:
		t_try += delta
		if t_try > 4.0:
			status = "waking"   # most likely a sleeping free server starting up
		if t_try > 75.0:
			fail("The server didn't answer.")
		return
	if st == WebSocketPeer.STATE_CLOSED:
		var was_online := status == "online"
		fail("Lost the connection to the server." if was_online else "Couldn't reach the server.")
		return
	if st != WebSocketPeer.STATE_OPEN:
		return
	if status != "online" and my_id == "" and t_try >= 0.0:
		t_try = -1.0
		send({"t": "hello", "name": name, "planet": planet, "look": look, "ver": VERSION})
		ping_sent = Time.get_ticks_msec()
	while ws.get_available_packet_count() > 0:
		var msg = JSON.parse_string(ws.get_packet().get_string_from_utf8())
		if msg is Dictionary:
			handle(msg)
	# refresh the list every few seconds while browsing
	t_list += delta
	if online() and room.is_empty() and t_list > 5.0:
		t_list = 0.0
		ping_sent = Time.get_ticks_msec()
		send({"t": "list"})


func handle(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"welcome":
			my_id = str(m.get("id", ""))
			motd = str(m.get("motd", ""))
			status = "online"
			ping_ms = Time.get_ticks_msec() - ping_sent
		"rooms":
			rooms = m.get("list", [])
			if ping_sent > 0:
				ping_ms = Time.get_ticks_msec() - ping_sent
				ping_sent = 0
		"room":
			error = ""
			room = m.get("room", {})
		"leaders":
			leaders = m.get("top", [])
			leaders_total = int(m.get("total", 0))
			my_rank = int(m.get("rank", 0))
			leaders_in = true
		"left":
			room = {}
			left_why = str(m.get("why", ""))
		"started":
			room = m.get("room", {})
			started = room
			started_seed = int(m.get("seed", 1))
			game_msgs.clear()
		"g":
			if game_msgs.size() < 4000:
				game_msgs.append([str(m.get("from", "")), m.get("d")])
		"error":
			error = str(m.get("msg", ""))
			error_t = 0.0
		"ping":
			send({"t": "pong"})   # so the server knows we are still here


func fail(why: String) -> void:
	status = "error"
	error = why
	error_t = 0.0
	if ws != null:
		ws.close()
	ws = null
	room = {}
	my_id = ""


func send(m: Dictionary) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(m, "", false, true))


func refresh() -> void:
	t_list = 0.0
	ping_sent = Time.get_ticks_msec()
	send({"t": "list"})


func host(settings: Dictionary) -> void:
	send({"t": "host", "room": settings})


func join(id: String) -> void:
	send({"t": "join", "id": id})


func leave() -> void:
	send({"t": "leave"})
	room = {}


## Back from a finished match: the room opens again for the next one.
func again() -> void:
	send({"t": "again"})


func set_ready(on: bool) -> void:
	send({"t": "ready", "on": on})


func set_room(settings: Dictionary) -> void:
	send({"t": "set", "room": settings})


func kick(id: String) -> void:
	send({"t": "kick", "id": id})


func start() -> void:
	send({"t": "start"})


func profile(n: String, p: int, lk: Array) -> void:
	name = n
	planet = p
	look = lk
	send({"t": "profile", "name": n, "planet": p, "look": lk})


## Send your stats for the leaderboard, if they changed since last time. The server counts the points itself.
func tell_score(id: String, key: String, records: Dictionary) -> void:
	var stats := {}
	for k in ["played", "wins", "kills", "best_kills", "sats"]:
		stats[k] = int(records.get(k, 0))
	var sig := str([id, stats, name, planet, look])
	if sig == told or stats["played"] == 0:
		return
	told = sig
	send({"t": "score", "id": id, "key": key, "stats": stats})
	leaders_t = minf(leaders_t, 9.0)


## Ask for the leaderboard, at most every 10 seconds.
func ask_leaders(id: String) -> void:
	if leaders_t >= 10.0:
		leaders_t = 0.0
		send({"t": "leaders", "id": id})


func is_host() -> bool:
	return not room.is_empty() and str(room.get("host", "")) == my_id


func me_in_room() -> Dictionary:
	for p in room.get("players", []):
		if str(p["id"]) == my_id:
			return p
	return {}


## Send a match message: the host's go to everyone, a player's go to the host.
func send_game(d: Dictionary) -> void:
	send({"t": "g", "d": d})


func take_game_msgs() -> Array:
	var out := game_msgs
	game_msgs = []
	return out
