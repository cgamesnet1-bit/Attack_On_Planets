extends "res://scripts/game/simulation.gd"
## Online matches.
##
## Every computer runs the very same match: it starts from the same seed, and the match moves in
## steps of 1/60 of a second (sim_step). Only what players DO is sent over the internet:
##   1. You click or press a key. act() sends that action to the host (the host keeps its own).
##   2. Ten times a second the host packs every action it got into a "turn" and sends it to everyone.
##   3. Every computer does the actions of a turn at the same step, then runs the steps after it.
## So everyone sees the same planets, rocks, ships and shots, and bots think the same way everywhere.
## Every 2 seconds the host also sends the true numbers of each planet (energy, hull, ...), so a
## computer that drifted a little is put right again.
## If the host leaves, everyone else carries on alone and the other players' planets become bots.

const LobbyClient := preload("res://scripts/net/lobby_client.gd")
var lobby = LobbyClient.new()      # the connection to the lobby server (also used by the menu)

const NET_TURN := 6        # steps in one turn (10 turns a second)
const NET_SYNC := 120      # steps between the host's true numbers (2 seconds)

var net_tick: int = 0              # the next step to run
var net_until: int = 0             # players: steps up to here may run (the host has sent them)
var net_turns: Dictionary = {}     # step -> turn from the host
var net_pending: Array = []        # host: [planet id, action] waiting for the next turn
var net_host_id: String = ""       # the host's lobby id
var net_seat_ids: Dictionary = {}  # lobby id -> planet id
var net_desyncs: int = 0           # times this computer's match did not match the host's (tests print it)
var net_log: bool = false          # print what happens (tests)


# ---------------------------------------------------------------------
# Starting and stopping
# ---------------------------------------------------------------------
## Start an online match from the lobby's room. Everyone calls this with the same room and seed.
func net_start(room: Dictionary, seed_n: int, my_id: String) -> void:
	var players: Array = room.get("players", [])
	var bots: bool = room.get("bots", true)
	n_players = clampi(int(room.get("max", 6)) if bots else players.size(), 2, MAX_PLAYERS)
	len_idx = clampi(int(room.get("len", 1)), 0, MATCH_LENGTHS.size() - 1)
	difficulty = clampi(int(room.get("diff", 1)), 0, DIFFS.size() - 1)
	net_seats.clear()
	net_seat_ids.clear()
	var used := {}
	for i in players.size():
		var pl: Dictionary = players[i]
		var look := clampi(int(pl.get("planet", 0)), 0, NAMES.size() - 1)
		used[look] = true
		var lid := str(pl.get("id", ""))
		net_seats.append([look, "human" if lid == my_id else "remote", str(pl.get("name", "")), pl.get("look", [])])
		net_seat_ids[lid] = i
	for k in NAMES.size():
		if net_seats.size() >= n_players:
			break
		if not used.has(k):
			net_seats.append([k, "bot", ""])
	net_host_id = str(room.get("host", ""))
	net_host = net_host_id == my_id
	net_on = true
	net_match = true
	net_tick = 0
	net_until = 0
	net_turns.clear()
	net_pending.clear()
	net_desyncs = 0
	rng.seed = seed_n
	start_match()
	net_seats.clear()
	if net_log:
		print("NET start host=%s seed=%d players=%d me=%s" % [net_host, seed_n, n_players, me.name if me else "-"])


## The match goes on without the internet: other players' planets become bots.
func net_go_offline(why: String) -> void:
	if not net_on:
		return
	net_on = false
	net_turns.clear()
	net_pending.clear()
	for p in planets:
		if p.control == "remote":
			p.control = "bot"
	if state == "playing" and why != "":
		say(me, why, Color("ffcc80"))
		add_feed(why, Color("ffcc80"))
	if net_log:
		print("NET offline: ", why)


## Leave the match for good (back to the menu).
func net_stop() -> void:
	net_on = false
	net_match = false
	net_host = false
	net_turns.clear()
	net_pending.clear()


# ---------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------
func act(cmd: Array) -> void:
	if me == null:
		return
	if not net_on:
		run_cmd(me, cmd)
	elif net_host:
		net_pending.append([me.id, cmd])
	else:
		net_send({"k": "cmd", "c": cmd})


## Do one action for planet p. Numbers that came over the internet are floats, so they are turned
## back into ints here.
func run_cmd(p: Planet, c: Array) -> void:
	if p == null or c.is_empty():
		return
	match str(c[0]):
		"buy":
			var id := str(c[1])
			var was := shop_unlocked(p)
			if do_buy(p, id) and p == me and not was and shop_unlocked(p):
				say(p, "The whole shop is unlocked!", Color("b9f6ca"))
		"lane":
			do_lane(p, 1 if int(c[1]) > 0 else -1)
		"boost":
			do_boost(p, 1 if int(c[1]) > 0 else -1)
		"fire":
			do_attack(p, bool(c[1]))
		"repair":
			do_repair(p)
		"target":
			do_target(p, planet_by_id(int(c[1])))
		"grind":
			var bi := int(c[1])
			if bi >= 0 and bi < p.buildings.size() and p.buildings[bi]["kind"] == "mill":
				do_hand_grind(p, p.buildings[bi])
		"mine":
			var rk = rock_by_uid(int(c[1]))
			if rk != null:
				do_hand_mine(p, rk)
		"explore":
			var s = sat_by_uid(int(c[1]))
			if s != null:
				do_explore(p, s)


## Actions only the host makes (pid -1 in a turn).
func run_host_cmd(c: Array) -> void:
	if c.is_empty():
		return
	match str(c[0]):
		"drop":   # a player left: a bot takes over their planet
			var p := planet_by_id(int(c[1]))
			if p != null and p.control != "bot":
				var who := p.player if p.player != "" else p.name
				p.control = "bot" if p != me else p.control
				if p.alive:
					add_feed("%s left. A bot flies %s now." % [who, p.name], Color("ffcc80"))


func planet_by_id(id: int) -> Planet:
	for p in planets:
		if p.id == id:
			return p
	return null


func rock_by_uid(uid: int):
	for rk in rocks:
		if rk.uid == uid:
			return rk
	return null


func sat_by_uid(uid: int):
	for s in sats:
		if s.uid == uid:
			return s
	return null


# ---------------------------------------------------------------------
# Running the steps
# ---------------------------------------------------------------------
func net_frame(delta: float) -> void:
	if not net_on or state != "playing":
		sim_step(delta)
		return
	if net_host:
		if net_tick % NET_TURN == 0:
			var turn := {"k": "turn", "n": net_tick, "c": net_pending}
			if net_log:   # tests: compare every turn
				turn["h"] = net_hash()
			if net_tick % NET_SYNC == 0:
				turn["s"] = Marshalls.variant_to_base64(net_sync_data())   # exact: text numbers can lose the last digit
				turn["h"] = net_hash()
			net_pending = []
			net_turns[net_tick] = turn
			net_send(turn)
		net_run_step(delta)
	else:
		# run the steps the host has sent; catch up a little faster when far behind
		var behind := net_until - net_tick
		var steps := 1 if behind <= NET_TURN * 3 else mini(8, behind / NET_TURN)
		for i in steps:
			if net_tick >= net_until or state != "playing" or not net_on:
				break
			net_run_step(delta)


func net_run_step(delta: float) -> void:
	var turn = net_turns.get(net_tick)
	if turn != null:
		net_turns.erase(net_tick)
		if net_log:
			print("NET det %d %s" % [net_tick, net_detail()])
		if turn.has("h") and not net_host:
			var mine := net_hash()
			if mine != str(turn["h"]):
				net_desyncs += 1
				if net_log:
					print("NET desync at step %d\n  host %s\n  mine %s" % [net_tick, turn["h"], mine])
		if turn.has("s"):
			net_apply_sync(Marshalls.base64_to_variant(str(turn["s"])))
		for pc in turn["c"]:
			if not (pc is Array) or pc.size() < 2 or not (pc[1] is Array):
				continue
			if int(pc[0]) < 0:
				run_host_cmd(pc[1])
			else:
				run_cmd(planet_by_id(int(pc[0])), pc[1])
			if net_log:
				print("NET cmd %d p%d %s" % [net_tick, int(pc[0]), str(pc[1])])
	sim_step(delta)
	net_tick += 1
	if net_log and net_tick % 600 == 0:
		print("NET hash %d %s" % [net_tick, net_hash()])


## A message from the lobby server: from = the sender's lobby id (the host gets players' actions).
func net_receive(from: String, d) -> void:
	if not net_on or not (d is Dictionary):
		return
	match str(d.get("k", "")):
		"cmd":
			if net_host and net_seat_ids.has(from) and d.get("c") is Array:
				var c: Array = d["c"]
				if c.size() <= 8:
					net_pending.append([int(net_seat_ids[from]), c])
		"turn":
			if not net_host and from == net_host_id:
				var n := int(d.get("n", -1))
				if n >= net_tick and d.get("c") is Array:
					net_turns[n] = d
					net_until = maxi(net_until, n + NET_TURN)


## A player is gone from the room (the host turns their planet into a bot).
func net_player_gone(lobby_id: String) -> void:
	if net_host and net_seat_ids.has(lobby_id):
		net_pending.append([-1, ["drop", int(net_seat_ids[lobby_id])]])
		net_seat_ids.erase(lobby_id)


## Sending goes through the lobby connection.
func net_send(d: Dictionary) -> void:
	lobby.send_game(d)


# ---------------------------------------------------------------------
# Keeping everyone the same
# ---------------------------------------------------------------------
func net_sync_data() -> Array:
	var out: Array = []
	for p in planets:
		out.append([p.id, p.energy, p.food, p.hp, p.max_hp, p.shield_hp, p.theta, p.orbit_r, p.lane, p.target_lane,
			p.mats.duplicate(), p.ore.duplicate(), p.target.id if p.target != null else -1, p.firing, p.boost_t, p.boost_dir])
	return out


func net_apply_sync(data) -> void:
	if not (data is Array):
		return
	for row in data:
		if not (row is Array) or row.size() < 16:
			continue
		var p := planet_by_id(int(row[0]))
		if p == null or not p.alive:
			continue
		p.energy = float(row[1])
		p.food = float(row[2])
		p.hp = float(row[3])
		p.max_hp = float(row[4])
		p.shield_hp = float(row[5])
		p.theta = float(row[6])
		p.orbit_r = float(row[7])
		p.lane = int(row[8])
		p.target_lane = int(row[9])
		if row[10] is Dictionary:
			var m := {}
			for k in row[10]:
				m[str(k)] = int(row[10][k])
			p.mats = m
		if row[11] is Array:
			var ore: Array = []
			for v in row[11]:
				ore.append(float(v))
			p.ore = ore
		var tg := int(row[12])
		p.target = planet_by_id(tg) if tg >= 0 else null
		p.firing = bool(row[13])
		p.boost_t = float(row[14])
		p.boost_dir = int(row[15])


## A short fingerprint of the match, to spot a computer whose match is not the same as the host's.
func net_hash() -> String:
	var rs := 0.0
	for rk in rocks:
		rs += rk.pos.x * 0.37 + rk.pos.y * 0.11 + rk.chunks
	var ps := 0.0
	for p in planets:
		ps += p.energy + p.hp * 3.0 + p.food * 0.5 + p.workers.size() * 7.0 + p.buildings.size() * 11.0 + p.pos.x * 0.01
	var h := "%d/%d/%d/%d/%.4f/%.4f" % [rocks.size(), ships.size(), bolts.size(), sats.size(), rs, ps]
	if net_log:
		h += "/r%d" % rng.state
	return h


## Tests only: everything about each planet, its workers and ships, to find where two computers differ.
func net_detail() -> String:
	var out := "r%d" % rng.state
	for p in planets:
		out += " |P%d e%.6f c%.4f b%.4f t%d" % [p.id, p.energy, p.hand_cd, p.bot_t, p.tech.size()]
		for w in p.workers:
			out += " w%s:%.5f:%.5f:%.5f:%d" % [w.role.substr(0, 2), w.wt, w.goal, w.ang, p.buildings.find(w.job) if w.job != null else -1]
	for s in ships:
		out += " |S%d:%s:%.4f:%.2f,%.2f" % [s.owner.id, s.state, s.t, s.pos.x, s.pos.y]
	return out


# ---------------------------------------------------------------------
# The lobby connection
# ---------------------------------------------------------------------
func net_connect() -> void:
	lobby.name = acct_name
	lobby.planet = my_pick
	lobby.look = my_look
	lobby.connect_to(server_url)


## The host pressed START: everyone builds the same match from the room and the seed.
func start_from_lobby(room: Dictionary) -> void:
	var keep := [n_players, len_idx, difficulty, my_pick]
	net_start(room, lobby.started_seed, lobby.my_id)
	n_players = keep[0]
	len_idx = keep[1]
	difficulty = keep[2]
	my_pick = keep[3]
	if me != null:
		say(me, "The match has started! Click the floating rocks near your planet to mine ore.", Color("b9f6ca"))


## During an online match: pass the host's turns and the players' actions on, and notice who left.
func net_update() -> void:
	if not net_on and lobby.started.is_empty():
		lobby.take_game_msgs()
		return
	if not net_on:
		return
	for gm in lobby.take_game_msgs():
		net_receive(str(gm[0]), gm[1])
	if state != "playing":
		return
	var room: Dictionary = lobby.room
	if lobby.status != "online" or room.is_empty():
		net_go_offline("Lost the connection to the server. The other players' planets are bots now.")
		net_match = false
		return
	if str(room.get("host", "")) != net_host_id:
		net_go_offline("The host left the match. The other players' planets are bots now.")
		return
	if net_host:
		var here := {}
		for p in room.get("players", []):
			here[str(p["id"])] = true
		for lid in net_seat_ids.keys():
			if not here.has(lid) and lid != lobby.my_id:
				net_player_gone(lid)
