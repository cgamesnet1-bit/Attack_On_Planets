extends "res://scripts/game/setup.gd"
## Player actions. Bots use these too, and online players can later.

# =====================================================================
# Player actions (bots use these too, and later online players)
# =====================================================================
func item_cost(p: Planet, id: String) -> int:
	var it := shop_item(id)
	# lost your only hangar, mill or farm? Rebuilding it is cheap so you can never get stuck
	if id in ["hangar", "mill", "farm"] and count_b(p, id) == 0:
		return int(float(it["base"]) * 0.4)
	var n: int = int(p.bought.get(id, 0))
	return int(round(float(it["base"]) * pow(float(it["grow"]), n)))


func owned(p: Planet, id: String) -> int:
	var it := shop_item(id)
	if it["kind"] == "worker":
		return count_w(p, id)
	if it["kind"] == "building":
		return count_b(p, id)
	return upg(p, id)


## At the start you can only buy a Pilot and a Grinder, so you learn what they do. Once you have
## bought one of each, everything else opens for the rest of the match. (A lost hangar, mill or
## farm can always be rebuilt, so you can never get stuck.)
func shop_locked(p: Planet, id: String) -> bool:
	if id in ["pilot", "grinder"] or (id in ["hangar", "mill", "farm"] and count_b(p, id) == 0):
		return false
	return not shop_unlocked(p)


func shop_unlocked(p: Planet) -> bool:
	return int(p.bought.get("pilot", 0)) > 0 and int(p.bought.get("grinder", 0)) > 0


## Why this can't be bought right now, or "" if it can.
func buy_block(p: Planet, id: String) -> String:
	var it := shop_item(id)
	if shop_locked(p, id):
		return "Locked: buy a Pilot and a Grinder first"
	if owned(p, id) >= int(it["max"]):
		return "Maxed out"
	if it["kind"] == "worker":
		var home: String = ROLE_HOME[id]
		if count_w(p, id) >= capacity(p, id):
			var hname: String = shop_item(home)["name"]
			return ("Build a %s first" % hname) if count_b(p, home) == 0 else ("Needs another %s" % hname)
	elif it["kind"] == "building":
		if p.buildings.size() >= NSLOT:   # no random numbers here: the shop asks this while drawing, and online every computer must use the same ones
			return "No room left on your planet"
	var cost := item_cost(p, id)
	if p.energy < cost:
		return "Need %d energy" % cost
	var mc := mat_cost(p, id)
	for m in MAT_ORDER:
		if mc.has(m) and int(p.mats.get(m, 0)) < int(mc[m]):
			return "Need %d %s" % [int(mc[m]), MATS[m]["name"]]
	return ""


func do_buy(p: Planet, id: String) -> bool:
	if p == null or not p.alive:
		return false
	var why := buy_block(p, id)
	if why != "":
		say(p, why, Color("ff8a80"))
		return false
	var it := shop_item(id)
	var cost := item_cost(p, id)
	p.energy -= cost
	var mc := mat_cost(p, id)
	for m in mc:
		p.mats[m] = int(p.mats.get(m, 0)) - int(mc[m])
	p.spent += cost
	p.bought[id] = int(p.bought.get(id, 0)) + 1
	var where := p.pos
	if it["kind"] == "worker":
		var w := add_worker(p, id)
		where = p.pos + Vector2.from_angle(w.ang + p.spin) * PLANET_R
	elif it["kind"] == "building":
		var b := add_building(p, id)
		where = bpoint(p, b, Vector2.ZERO)
	else:
		p.upgrades[id] = upg(p, id) + 1
		if id == "armor":
			p.max_hp += ARMOR_HP
			p.hp += ARMOR_HP
	add_floater(p, "New %s!" % it["name"], Color("b9f6ca"))
	add_sparks(where, p.color.lightened(0.3), 16, 140.0)
	return true


func do_lane(p: Planet, dir: int) -> bool:
	if p == null or not p.alive:
		return false
	var fleeing := dir < 0 and in_danger(p)   # off a breaking ring: always possible, and free
	if p.moving() and not fleeing:
		say(p, "Already moving to another lane", Color(1, 1, 1, 0.8))
		return false
	var nl := (p.target_lane if fleeing else p.lane) + dir
	if nl < 0 or nl >= n_lanes:
		if p == me and awards != null and dir > 0:
			awards.tick_up("edge", 10)
		say(p, "There is no lane further %s" % ("out" if dir > 0 else "in"), Color(1, 1, 1, 0.8))
		return false
	if nl >= safe_lanes():
		say(p, "That ring is breaking apart" if nl == breaking else "That ring is gone", Color("ff8a80"))
		return false
	if fleeing:
		p.target_lane = nl
		if p == me and awards != null and collapse_t <= 1.0 and not in_danger(p):
			awards.give("escape")
		add_floater(p, "Escaping to lane %d" % (nl + 1), Color("ffcc80"))
		return true
	if p.energy < LANE_MOVE_COST:
		say(p, "Moving lanes costs %d energy" % int(LANE_MOVE_COST), Color("ff8a80"))
		return false
	var sep := (PLANET_R * 2.0 + 200.0) / lane_r(nl)
	for o in planets:
		if o != p and o.alive and (o.lane == nl or o.target_lane == nl):
			if absf(angle_difference(o.theta, p.theta)) < sep:
				say(p, "%s is in the way on that lane" % o.name, Color("ff8a80"))
				return false
	p.energy -= LANE_MOVE_COST
	p.target_lane = nl
	add_floater(p, "Moving %s to lane %d" % ["out" if dir > 0 else "in", nl + 1], Color("ffcc80"))
	return true


## Boost along your own lane. dir: 1 right (the way planets go around the sun), -1 left.
func do_boost(p: Planet, dir: int) -> bool:
	if p == null or not p.alive or p.boost_t > 0.0:
		return false
	if p.energy < BOOST_COST:
		say(p, "A boost costs %d energy" % int(BOOST_COST), Color("ff8a80"))
		return false
	var o := boost_blocker(p, dir)
	if o != null:
		say(p, "%s is in the way" % o.name, Color("ff8a80"))
		return false
	p.energy -= BOOST_COST
	p.boost_t = BOOST_TIME
	p.boost_dir = dir
	add_floater(p, "Boost!", Color("80d8ff"))
	if p == me and awards != null:
		awards.add("boosts")
	return true


## The planet right in front of p on that side (or null). You can't boost through someone.
func boost_blocker(p: Planet, dir: int) -> Planet:
	for o in planets:
		if o != p and o.alive and (o.lane == p.lane or o.target_lane == p.target_lane):
			var gap := angle_difference(p.theta, o.theta) * dir * p.orbit_r
			if gap > 0.0 and gap < PLANET_R * 2.0 + 180.0:
				return o
	return null


func do_target(p: Planet, o: Planet) -> void:
	if p == null or o == null or o == p or not o.alive:
		return
	if p.target != o:
		p.target = o
		p.firing = false
		if p == me:
			say(p, "Target: %s. Press %s or ATTACK to fire." % [o.name, key_name("fire")], o.color.lightened(0.3))


func do_attack(p: Planet, on: bool) -> void:
	if p == null or not p.alive:
		return
	if on:
		if count_b(p, "cannon") == 0:
			say(p, "Build a Laser Cannon first (Defense tab in the shop)", Color("ff8a80"))
			return
		if p.target == null or not p.target.alive:
			say(p, "Click a planet to pick a target first", Color("ff8a80"))
			return
	p.firing = on


func do_repair(p: Planet) -> bool:
	if p == null or not p.alive:
		return false
	var missing := p.max_hp - p.hp
	if missing < 1.0:
		say(p, "Your planet is in perfect shape", Color(1, 1, 1, 0.8))
		return false
	if not can_repair_now(p):
		say(p, "Can't repair while you're under fire!", Color("ff8a80"))
		return false
	var per_hp := REPAIR_COST * (1.0 - repair_discount(p))
	var amount := minf(missing, p.energy / per_hp)
	if amount < 10.0:
		say(p, "Not enough energy to repair (%d for a full repair)" % repair_cost(p), Color("ff8a80"))
		return false
	p.energy -= amount * per_hp
	p.hp += amount
	# dents fill in and cracks close up as much as the planet was repaired
	var ratio := (p.max_hp - p.hp) / missing
	for i in range(p.dents.size() - 1, -1, -1):
		p.dents[i]["depth"] = float(p.dents[i]["depth"]) * ratio
		if float(p.dents[i]["depth"]) < 1.0:
			p.dents.remove_at(i)
	for i in range(p.cracks.size() - 1, -1, -1):
		p.cracks[i]["goal"] = float(p.cracks[i]["goal"]) * ratio
		if float(p.cracks[i]["goal"]) < 0.08:
			p.cracks.remove_at(i)
	p.shape_dirty = true
	p.weld = 2.0
	add_floater(p, "Repaired +%d health" % int(amount), Color("b9f6ca"))
	if p == me and awards != null and amount >= 300.0:
		awards.give("repair")
	return true


## Why p can't send an Explorer to this satellite, or "" if they can. There is no distance limit.
func explore_block(p: Planet, s: Satellite) -> String:
	if s == null or s.explored:
		return "That satellite is already empty"
	if s.claimed != null:
		return "Your Explorer is already on it" if s.claimed.owner == p else "%s got to that satellite first" % s.claimed.owner.name
	if count_w(p, "explorer") == 0:
		return "Hire an Explorer first (Workers in the shop)"
	if count_b(p, "pad") == 0:
		return "Your Explorers need a Scout Pad"
	if free_explorer(p) == null:
		return "All your Explorers are busy"
	return ""


## An Explorer who is home and has room on a Scout Pad (or null).
func free_explorer(p: Planet) -> Worker:
	for w in p.workers:
		if w.role == "explorer" and w.job != null and w.ship != null and w.ship.state == "docked":
			return w
	return null


## Send an Explorer. How long the search takes depends on the satellite (see EXPLORE_MODES).
func do_explore(p: Planet, s: Satellite) -> bool:
	if p == null or not p.alive:
		return false
	var why := explore_block(p, s)
	if why != "":
		say(p, why, Color("ff8a80"))
		return false
	var w := free_explorer(p)
	var ship: Ship = w.ship
	ship.mode = s.mode
	ship.target = s
	ship.state = "explore"
	ship.haul = {}
	s.claimed = ship
	w.job["door"] = 1.0
	say(p, "Explorer on the way! %s search, back in about %s." % [EXPLORE_MODES[ship.mode]["name"], mmss(explore_time(p, s))], Color("80d8ff"))
	return true




## Mining by hand: each click cracks the rock, every few clicks a chunk breaks off and flies home.
func do_hand_mine(p: Planet, rk: Rock) -> bool:
	if p == null or not p.alive or rk == null or rk.dead or rk.chunks <= 0 or p.hand_cd > 0.0:
		return false
	if rk.pos.distance_to(p.pos) > hand_range(p):
		say(p, "Too far! Click rocks inside the dashed circle around your planet.", Color("ff8a80"))
		p.hand_cd = 0.4
		return false
	p.hand_cd = 0.12
	rk.hits += 1
	rk.hit_flash = 1.0
	add_sparks(rk.pos + (p.pos - rk.pos).normalized() * rk.size() * 0.7, rk.color.lightened(0.4), 5, 120.0)
	if rk.hits < HAND_HITS:
		return true
	rk.hits = 0
	rk.chunks -= 1
	add_chunks(rk.pos, rk.color, 4, 80.0)
	if rk.chunks <= 0:
		rk.dead = true
		add_chunks(rk.pos, rk.color, 8, 90.0)
	carried.append({"p": p, "pos": rk.pos, "v": rk.value, "mats": roll_drops(rk), "col": rk.color, "age": 0.0})
	if p == me and awards != null:
		awards.add("mined")
	return true


## Grinding by hand: click your planet a few times to turn one ore into energy (it happens in mill b).
func do_hand_grind(p: Planet, b: Dictionary) -> bool:
	if p == null or not p.alive or b.is_empty() or p.hand_cd > 0.0:
		return false
	if p.ore.is_empty():
		say(p, "No ore to grind yet. Click the floating rocks to mine some!", Color("ffcc80"))
		p.hand_cd = 0.5
		if p == me and awards != null:
			awards.tick_up("tickle", 25)
		return false
	p.hand_cd = 0.1
	b["hand"] = float(b.get("hand", 0.0)) + 1.0 / HAND_GRIND
	b["busy"] = 0.5
	add_sparks(bpoint(p, b, Vector2(0, -30)), Color("ffe082"), 4, 90.0)
	if float(b["hand"]) >= 1.0:
		b["hand"] = 0.0
		var v := float(p.ore.pop_front())
		p.energy += v
		p.pending_e += v
		add_floater(p, "+%d energy" % int(v), Color("ffe082"))
		add_smoke(bpoint(p, b, Vector2(-14, -54)), Color(0.55, 0.55, 0.6), 18.0)
		if p == me and awards != null:
			awards.add("ground")
	return true


## Everything you do in a match goes through act(): ["buy", id], ["lane", 1], ["mine", rock uid] ...
## Offline it happens right away. Online (netplay.gd) it goes to the host first, so every computer
## does it at the same moment. run_cmd() does it (filled in by netplay.gd).
func act(cmd: Array) -> void:
	run_cmd(me, cmd)


func run_cmd(_p: Planet, _cmd: Array) -> void:
	pass
