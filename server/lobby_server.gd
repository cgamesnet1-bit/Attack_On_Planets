extends SceneTree
## ATTACK ON PLANETS - lobby server
## Keeps the list of games people are hosting, and who is in each one. Players talk to it over a
## WebSocket with small JSON messages. It does not run matches (that is the next step).
##
## Run it on your own computer:
##   godot --headless --path . --script res://server/lobby_server.gd
## It listens on the port in the PORT environment variable (Render sets this), or 8910.
##
## Messages from a player ("t" is the type):
##   hello {name, planet, ver}      who you are (send first)
##   list                           send me the list of games
##   host {room}                    make a game: room = {name, max, len, diff, bots}
##   join {id}                      join a game
##   leave                          leave your game
##   ready {on}                     ready or not
##   set {room}                     change the game's settings (host only)
##   kick {id}                      remove a player (host only)
##   start                          start the match (host only)
##   profile {name, planet, look}   you changed your name, planet or how it looks
##   score {id, key, stats}         your stats for the leaderboard (id = account id, key = its secret)
##   leaders {id}                   send me the ten best players, and the place of this account
## Messages to a player:
##   welcome {id, motd, ver}  rooms {list}  room {room}  left {why}  started {room}  error {msg}  ping
##   leaders {top, total, rank}

const VERSION := 8          # raise this (and VERSION in lobby_client.gd) when the match rules or messages change
const MAX_ROOMS := 60
const MAX_CLIENTS := 400
const MAX_MSG := 16384
const N_PLANETS := 8
const MOTD := "Welcome to Attack On Planets!"

var server := TCPServer.new()
var clients: Dictionary = {}   # id -> {ws, name, planet, room, seen, hello}
var pending: Array = []        # [tcp stream, websocket, time] while the handshake runs
var rooms: Dictionary = {}     # id -> room
var next_id: int = 1
var clock: float = 0.0
var ping_t: float = 0.0
var dirty_list: bool = false
var board = preload("res://server/leaderboard.gd").new()


func _initialize() -> void:
	var port := int(OS.get_environment("PORT")) if OS.get_environment("PORT") != "" else 8910
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = int(a.substr(7))
	var err := server.listen(port, "*")
	if err != OK:
		printerr("Could not listen on port ", port, " (error ", err, ")")
		quit(1)
		return
	print("Lobby server listening on port ", port)
	board.open(root)
	Engine.max_fps = 240   # plenty for passing messages on, without using a whole CPU


func _process(delta: float) -> bool:
	clock += delta
	# new connections
	while server.is_connection_available():
		var tcp := server.take_connection()
		if clients.size() + pending.size() >= MAX_CLIENTS:
			tcp.disconnect_from_host()
			continue
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = MAX_MSG * 4
		ws.accept_stream(tcp)
		pending.append([ws, clock])
	for i in range(pending.size() - 1, -1, -1):
		var ws: WebSocketPeer = pending[i][0]
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			var id := str(next_id)
			next_id += 1
			clients[id] = {"ws": ws, "name": "Player", "planet": 0, "look": [], "room": "", "seen": clock, "hello": false}
			pending.remove_at(i)
		elif st == WebSocketPeer.STATE_CLOSED or clock - float(pending[i][1]) > 10.0:
			pending.remove_at(i)
	# messages
	for id in clients.keys():
		var c: Dictionary = clients[id]
		var ws: WebSocketPeer = c["ws"]
		ws.poll()
		if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			drop(id)
			continue
		while ws.get_available_packet_count() > 0:
			var pk := ws.get_packet()
			c["seen"] = clock
			if pk.size() > MAX_MSG:
				continue
			var msg = JSON.parse_string(pk.get_string_from_utf8())
			if msg is Dictionary:
				handle(id, msg)
		if clock - float(c["seen"]) > 75.0:   # gone quiet: drop it
			ws.close()
	# keep connections alive (and through proxies that close quiet sockets)
	ping_t += delta
	if ping_t > 20.0:
		ping_t = 0.0
		for id in clients:
			send(id, {"t": "ping"})
	board.update(delta)
	if dirty_list:
		dirty_list = false
		for id in clients:
			if clients[id]["room"] == "" and clients[id]["hello"]:
				send(id, {"t": "rooms", "list": room_list()})
	return false


func send(id: String, msg: Dictionary) -> void:
	var c = clients.get(id)
	if c != null and (c["ws"] as WebSocketPeer).get_ready_state() == WebSocketPeer.STATE_OPEN:
		(c["ws"] as WebSocketPeer).send_text(JSON.stringify(msg, "", false, true))


func handle(id: String, m: Dictionary) -> void:
	var c: Dictionary = clients[id]
	match str(m.get("t", "")):
		"hello":
			c["name"] = clean_name(m.get("name", "Player"))
			c["planet"] = clampi(int(m.get("planet", 0)), 0, N_PLANETS - 1)
			c["look"] = clean_look(m.get("look", []))
			c["hello"] = true
			c["ver"] = int(m.get("ver", 1))
			send(id, {"t": "welcome", "id": id, "motd": MOTD, "ver": VERSION})
			send(id, {"t": "rooms", "list": room_list()})
		"list":
			send(id, {"t": "rooms", "list": room_list()})
		"profile":
			c["name"] = clean_name(m.get("name", c["name"]))
			c["planet"] = clampi(int(m.get("planet", c["planet"])), 0, N_PLANETS - 1)
			c["look"] = clean_look(m.get("look", c["look"]))
			var rid: String = c["room"]
			if rid != "":
				var p = find_player(rooms[rid], id)
				p["look"] = c["look"]
				p["name"] = c["name"]
				p["planet"] = free_planet(rooms[rid], c["planet"], id)
				room_changed(rid)
		"score":
			if int(c.get("ver", 1)) == VERSION:   # older games also count matches against only bots
				board.put(str(m.get("id", "")), str(m.get("key", "")), m.get("stats"), c["name"], c["planet"], c["look"])
		"leaders":
			board.fetch(str(m.get("id", "")), func(msg: Dictionary) -> void: send(id, msg))
		"host":
			if not c["hello"]:
				return
			if too_old(id):
				return
			leave(id, "")
			if rooms.size() >= MAX_ROOMS:
				send(id, {"t": "error", "msg": "The server is full of games right now. Try again soon."})
				return
			var rid := "r" + str(next_id)
			next_id += 1
			var room := {"id": rid, "host": id, "state": "waiting", "players": [], "created": clock,
				"name": "", "max": 6, "len": 1, "diff": 1, "bots": true}
			apply_settings(room, m.get("room", {}))
			if room["name"] == "":
				room["name"] = c["name"] + "'s game"
			rooms[rid] = room
			add_player(rid, id)
		"join":
			if too_old(id):
				return
			var rid := str(m.get("id", ""))
			if not rooms.has(rid):
				send(id, {"t": "error", "msg": "That game is gone."})
				dirty_list = true
				return
			var room: Dictionary = rooms[rid]
			if room["state"] != "waiting":
				send(id, {"t": "error", "msg": "That game has already started."})
			elif room["players"].size() >= int(room["max"]):
				send(id, {"t": "error", "msg": "That game is full."})
			else:
				leave(id, "")
				add_player(rid, id)
		"leave":
			leave(id, "")
		"ready":
			var rid: String = c["room"]
			if rid != "":
				find_player(rooms[rid], id)["ready"] = bool(m.get("on", false))
				room_changed(rid)
		"set":
			var rid: String = c["room"]
			if rid != "" and rooms[rid]["host"] == id and rooms[rid]["state"] == "waiting":
				apply_settings(rooms[rid], m.get("room", {}))
				# fewer seats than players: the newest players have to go
				var room: Dictionary = rooms[rid]
				while room["players"].size() > int(room["max"]):
					var last: Dictionary = room["players"].back()
					leave(str(last["id"]), "The host made the game smaller.")
				room_changed(rid)
		"kick":
			var rid: String = c["room"]
			var who := str(m.get("id", ""))
			if rid != "" and rooms[rid]["host"] == id and who != id and find_player(rooms[rid], who) != null:
				leave(who, "The host removed you from the game.")
		"g":   # match messages: the host's go to every other player, a player's go to the host
			var rid: String = c["room"]
			if rid == "" or rooms[rid]["state"] != "playing":
				return
			var room: Dictionary = rooms[rid]
			var out := {"t": "g", "from": id, "d": m.get("d")}
			if room["host"] == id:
				for p in room["players"]:
					if str(p["id"]) != id:
						send(str(p["id"]), out)
			else:
				send(str(room["host"]), out)
		"again":   # the match is over and somebody went back to the lobby: open the room for the next one
			var rid: String = c["room"]
			if rid != "" and rooms[rid]["state"] == "playing":
				rooms[rid]["state"] = "waiting"
				for p in rooms[rid]["players"]:
					p["ready"] = false
				room_changed(rid)
		"pong":
			pass
		"start":
			var rid: String = c["room"]
			if rid == "" or rooms[rid]["host"] != id:
				return
			var room: Dictionary = rooms[rid]
			for p in room["players"]:
				if str(p["id"]) != id and not p["ready"]:
					send(id, {"t": "error", "msg": "Wait until everyone is ready."})
					return
			room["state"] = "playing"
			var seed_n := randi() % 2000000000 + 1
			for p in room["players"]:
				send(str(p["id"]), {"t": "started", "room": public_room(room), "seed": seed_n})
			dirty_list = true


## Every player in a match runs the same simulation, so everyone needs the same version of the game.
func too_old(id: String) -> bool:
	if int(clients[id].get("ver", 1)) == VERSION:
		return false
	send(id, {"t": "error", "msg": "Your game is a different version. Everyone needs the newest one to play online."})
	return true


func apply_settings(room: Dictionary, s) -> void:
	if not s is Dictionary:
		return
	if s.has("name"):
		room["name"] = clean_name(s["name"], 24)
	if s.has("max"):
		room["max"] = clampi(int(s["max"]), 2, 8)
	if s.has("len"):
		room["len"] = clampi(int(s["len"]), 0, 2)
	if s.has("diff"):
		room["diff"] = clampi(int(s["diff"]), 0, 2)
	if s.has("bots"):
		room["bots"] = bool(s["bots"])


func add_player(rid: String, id: String) -> void:
	var room: Dictionary = rooms[rid]
	var c: Dictionary = clients[id]
	room["players"].append({"id": id, "name": c["name"], "planet": free_planet(room, c["planet"], id), "look": c["look"], "ready": false})
	c["room"] = rid
	room_changed(rid)


## Your planet, or the next one nobody in the game has picked.
func free_planet(room: Dictionary, want: int, id: String) -> int:
	var used := {}
	for p in room["players"]:
		if str(p["id"]) != id:
			used[int(p["planet"])] = true
	for k in N_PLANETS:
		var pl := (want + k) % N_PLANETS
		if not used.has(pl):
			return pl
	return want


func leave(id: String, why: String) -> void:
	var c = clients.get(id)
	if c == null or c["room"] == "":
		return
	var rid: String = c["room"]
	c["room"] = ""
	var room: Dictionary = rooms[rid]
	for i in room["players"].size():
		if str(room["players"][i]["id"]) == id:
			room["players"].remove_at(i)
			break
	send(id, {"t": "left", "why": why})
	send(id, {"t": "rooms", "list": room_list()})
	if room["players"].is_empty():
		rooms.erase(rid)
		dirty_list = true
		return
	if room["host"] == id:   # the host left: the player who has waited longest takes over
		room["host"] = str(room["players"][0]["id"])
		room["players"][0]["ready"] = false
	room_changed(rid)


func drop(id: String) -> void:
	leave(id, "")
	clients.erase(id)


func room_changed(rid: String) -> void:
	var pr := public_room(rooms[rid])
	for p in rooms[rid]["players"]:
		send(str(p["id"]), {"t": "room", "room": pr})
	dirty_list = true


func public_room(room: Dictionary) -> Dictionary:
	var hn := ""
	for p in room["players"]:
		if str(p["id"]) == room["host"]:
			hn = p["name"]
	return {"id": room["id"], "name": room["name"], "host": room["host"], "host_name": hn, "state": room["state"],
		"max": room["max"], "len": room["len"], "diff": room["diff"], "bots": room["bots"],
		"players": room["players"].duplicate(true), "count": room["players"].size()}


func room_list() -> Array:
	var out: Array = []
	for rid in rooms:
		var pr := public_room(rooms[rid])
		pr.erase("players")
		out.append(pr)
	return out


func find_player(room: Dictionary, id: String):
	for p in room["players"]:
		if str(p["id"]) == id:
			return p
	return null


## A planet's look is up to 11 small whole numbers (the game knows what they mean).
func clean_look(a) -> Array:
	var out: Array = []
	if a is Array:
		for v in a.slice(0, 11):
			out.append(clampi(int(v), 0, 63) if (v is float or v is int) else 0)
	return out


func clean_name(s, n := 16) -> String:
	var out := ""
	for ch in str(s).strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	out = out.strip_edges().substr(0, n)
	return out if out != "" else "Player"
