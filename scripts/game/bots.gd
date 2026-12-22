extends "res://scripts/game/combat.gd"
## Bot players: what they buy, when they fight and where they move.

# =====================================================================
# Bots
# =====================================================================
func bot_think(p: Planet, delta: float) -> void:
	if in_danger(p):   # its ring is breaking: get off it
		p.bot_run -= delta
		if p.bot_run <= 0.0:
			do_lane(p, -1)
	p.bot_t -= delta
	if p.bot_t > 0.0:
		return
	var lv: Dictionary = BOTS[bot_level]
	p.bot_t = rng.randf_range(0.7, 1.5) * float(lv["think"])
	var hpf := p.hp_frac()
	var attacker = null
	if p.last_hit_by != null and p.last_hit_by.alive and clock - p.last_hit_t < 8.0:
		attacker = p.last_hit_by

	# repair when hurt (you can't repair while you're being shot)
	if hpf < float(lv["repair_at"]) and p.energy > 80.0 and can_repair_now(p) and rng.randf() < float(lv["repair"]):
		do_repair(p)

	# run away to another lane when losing a fight
	if attacker != null and hpf < 0.35 and not p.moving() and p.energy > LANE_MOVE_COST + 20.0 and rng.randf() < 0.5:
		var dir := 1 if attacker.orbit_r <= p.orbit_r else -1
		if p.lane + dir < 0 or p.lane + dir >= safe_lanes():
			dir = -dir
		do_lane(p, dir)
	# dodge along the lane, away from the attacker
	elif attacker != null and hpf < 0.6 and p.energy > BOOST_COST + 60.0 and rng.randf() < 0.25:
		do_boost(p, -1 if angle_difference(p.theta, attacker.theta) > 0.0 else 1)

	# fight
	if count_b(p, "cannon") > 0:
		if attacker != null and p.in_range.has(attacker):
			do_target(p, attacker)
			p.firing = p.energy > 30.0
		else:
			if p.target == null or not p.in_range.has(p.target) or (collapsing and not p.firing):
				var weakest = null
				for o in p.in_range:
					if weakest == null or o.hp_frac() < weakest.hp_frac():
						weakest = o
				# bots get bolder as the match goes on and as they get rich
				var bold: float = (p.aggression * 0.3 + clock / 1500.0 + (0.2 if p.energy > 800.0 else 0.0)) * float(lv["bold"])
				if weakest != null and (collapsing or (rng.randf() < bold and clock > float(lv["peace"]))):
					do_target(p, weakest)
					p.firing = true
				elif p.target != null and not p.in_range.has(p.target):
					p.firing = false
			if p.energy < 30.0:
				p.firing = false
		# save energy to rebuild a lost hangar, mill or farm before shooting more
		for role in ["farmer", "grinder", "pilot"]:
			if count_w(p, role) > capacity(p, role) and p.energy < 250.0 and attacker == null:
				p.firing = false

	# grow: buy the first thing on the wish list we can afford
	var reserve := 25.0 + (60.0 if p.firing else 0.0)
	for want in bot_wants(p):
		var why := buy_block(p, want)
		if why == "":
			if p.energy >= item_cost(p, want) + reserve:
				do_buy(p, want)
			break
		if why.begins_with("Need") and why.ends_with("energy"):
			break   # save up for it (missing materials: try the next thing instead)

	# send a waiting explorer to a satellite nearby; harder ones are worth a longer trip
	if free_explorer(p) != null and rng.randf() < 0.3:
		var best = null
		var best_d := INF
		for s in sats:
			if s.explored or s.claimed != null or clock < s.bots_from or s.mode > int(lv["sat_mode"]):
				continue
			var d: float = s.pos.distance_to(p.pos) / (1.0 + 0.5 * s.mode)
			if d < best_d:
				best_d = d
				best = s
		if best != null:
			do_explore(p, best)

	# the last ring: go to whoever is closest, there is nowhere else to go
	if collapsing and safe_lanes() == 1 and p.in_range.is_empty() and p.energy > BOOST_COST + 60.0:
		var close = null
		for o in planets:
			if o != p and o.alive and (close == null or o.pos.distance_to(p.pos) < close.pos.distance_to(p.pos)):
				close = o
		if close != null:
			do_boost(p, 1 if angle_difference(p.theta, close.theta) > 0.0 else -1)

	# change lanes: late in the match, rich bots go hunting for other planets
	if not p.moving() and p.energy > 320.0:
		var dir := 0
		var hunt := 0.04 + p.aggression * 0.05 + maxf(clock - 480.0, 0.0) / 8000.0
		if p.in_range.is_empty() and clock > maxf(480.0, float(lv["peace"])) and rng.randf() < hunt * float(lv["bold"]):
			# go after whoever is closest around the orbit
			var nearest = null
			var best_da := INF
			for o in planets:
				if o == p or not o.alive:
					continue
				var da := absf(angle_difference(p.theta, o.theta))
				if da < best_da:
					best_da = da
					nearest = o
			if nearest != null:
				# pick a lane close enough to shoot from (2 lanes or less) that moves at
				# the most different speed, so we actually catch up with the target
				var tw := orbit_w(lane_r(nearest.lane))
				var best_l := p.lane
				var best_rel := -1.0
				for dl in [-2, -1, 1, 2]:
					var l: int = nearest.lane + dl
					if l < 0 or l >= safe_lanes():
						continue
					var rel := absf(orbit_w(lane_r(l)) - tw) - absf(l - p.lane) * 0.0002
					if rel > best_rel:
						best_rel = rel
						best_l = l
				if best_l != p.lane:
					dir = 1 if best_l > p.lane else -1
		elif rng.randf() < 0.01:
			dir = 1 if rng.randf() < 0.5 else -1
		if dir != 0:
			if p.lane + dir < 0 or p.lane + dir >= safe_lanes():
				dir = -dir
			do_lane(p, dir)


## What a bot wants to buy next, most important first.
func bot_wants(p: Planet) -> Array:
	var lv: Dictionary = BOTS[bot_level]
	var out: Array = []
	# nothing automatic yet: first a pilot to fetch ore, then a grinder to grind it
	if count_w(p, "pilot") == 0:
		out.append(want_worker(p, "pilot"))
	if count_w(p, "grinder") == 0:
		out.append(want_worker(p, "grinder"))
	# workers without a building to work in come first (their building got blown up)
	for role in ["farmer", "grinder", "pilot"]:
		if count_w(p, role) > capacity(p, role):
			out.append(ROLE_HOME[role])
	var prod := staffed(p, "farmer") * FARM_RATE * farm_mult(p)
	var eat := (p.workers.size() + 1) * FOOD_EAT
	if prod < eat * 1.05 or p.food < 25.0:
		out.append(want_worker(p, "farmer"))
	var pilots := count_w(p, "pilot")
	var grinders := count_w(p, "grinder")
	if p.ore.size() > grinders * 4 + 2 or grinders * 2.5 < pilots:
		out.append(want_worker(p, "grinder"))
	if pilots >= 2 and grinders >= 1 and count_w(p, "explorer") < (1 if clock < 420.0 else int(lv["explorers"])):
		out.append(want_worker(p, "explorer"))
	var r := rng.randf()
	if count_b(p, "cannon") < int(lv["cannons"]) and count_b(p, "cannon") < 1 + int(clock / 300.0 * (0.5 + p.aggression)) and r < 0.3:
		out.append("cannon")
	if clock > 240.0 and count_b(p, "shield") < mini(int(lv["shields"]), 1 + int(clock / 600.0)) and r < 0.4:
		out.append("shield")
	if clock > 300.0 and count_w(p, "engineer") < 2 and r < 0.5:
		out.append(want_worker(p, "engineer"))
	if pilots >= 4 and upg(p, "engines") < mini(3, int(lv["upgrades"])) and r < 0.6:
		out.append("engines")
	if p.workers.size() < int(lv["crew"]):
		out.append(want_worker(p, "pilot"))
	# once the economy is full, everything goes into war (as far as this level goes)
	if clock > 400.0:
		for id in ["laser", "range", "cannon", "armor", "shield", "workshop", "engineer"]:
			var most: int = {"cannon": lv["cannons"], "shield": lv["shields"], "workshop": 9, "engineer": 99}.get(id, lv["upgrades"])
			var have := count_b(p, id) if id in ["cannon", "shield", "workshop"] else (count_w(p, id) if id == "engineer" else upg(p, id))
			if have < most and (id != "workshop" and id != "engineer" or p.workers.size() < int(lv["crew"])):
				out.append(id)
	return out


func want_worker(p: Planet, role: String) -> String:
	if count_w(p, role) < capacity(p, role):
		return role
	return ROLE_HOME[role]




## Early on bots "click" rocks and mills like a player, using the same actions.
func bot_hand(p: Planet, delta: float) -> void:
	if count_w(p, "pilot") >= 2 and count_w(p, "grinder") >= 2:
		return
	p.bot_hand_t -= delta
	if p.bot_hand_t > 0.0:
		return
	p.bot_hand_t = rng.randf_range(0.3, 0.55)
	if not p.ore.is_empty() and count_w(p, "grinder") < 2:
		for b in p.buildings:
			if b["kind"] == "mill" and float(b["built"]) >= 1.0:
				do_hand_grind(p, b)
				return
	if count_w(p, "pilot") < 2 and p.ore.size() < 4:
		var best = null
		var best_d := hand_range(p)
		for rk in rocks:
			if rk.dead:
				continue
			var d: float = rk.pos.distance_to(p.pos)
			if d < best_d:
				best_d = d
				best = rk
		if best != null:
			do_hand_mine(p, best)
