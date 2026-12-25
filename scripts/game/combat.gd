extends "res://scripts/game/actions.gd"
## Combat: shots, hits, dents, cracks and destroying planets.

# =====================================================================
# Combat
# =====================================================================
func fire(p: Planet, b: Dictionary, tg: Planet) -> void:
	p.energy -= SHOT_COST
	b["cd"] = CANNON_RELOAD
	b["recoil"] = 1.0
	var muzzle := bpoint(p, b, Vector2(0, -14) + Vector2(0, -38).rotated(float(b["aim"])))
	var vel := (tg.pos - muzzle).normalized() * BOLT_SPEED
	bolts.append({"owner": p, "target": tg, "pos": muzzle, "vel": vel, "dmg": cannon_dmg(p),
		"life": attack_range(p) / BOLT_SPEED + 1.5, "shielded": false})
	fx.append({"k": "flash", "pos": muzzle, "life": 1.0, "r": 28.0, "col": p.color.lightened(0.4)})


func update_bolts(delta: float) -> void:
	for i in range(bolts.size() - 1, -1, -1):
		var bo: Dictionary = bolts[i]
		bo["life"] = float(bo["life"]) - delta
		var tg: Planet = bo["target"]
		if float(bo["life"]) <= 0.0 or not tg.alive:
			bolts.remove_at(i)
			continue
		var to: Vector2 = tg.pos - bo["pos"]
		bo["vel"] = (bo["vel"] as Vector2).lerp(to.normalized() * BOLT_SPEED, minf(1.0, delta * 2.0))
		bo["pos"] = bo["pos"] + bo["vel"] * delta
		var pos: Vector2 = bo["pos"]
		var d := pos.distance_to(tg.pos)
		if tg.shield_hp > 0.0 and d < PLANET_R + 95.0 and not bo["shielded"]:
			bo["shielded"] = true
			var absorb := minf(tg.shield_hp, float(bo["dmg"]))
			tg.shield_hp -= absorb
			bo["dmg"] = float(bo["dmg"]) - absorb
			tg.shield_flash = 1.0
			tg.shield_hit_a = (pos - tg.pos).angle()
			add_sparks(pos, Color("80d8ff"), 12, 180.0)
			if float(bo["dmg"]) <= 0.5:
				bolts.remove_at(i)
				continue
		var la := (pos - tg.pos).angle() - tg.spin
		if d <= surface_r(tg, la) + 4.0:
			apply_hit(tg, bo["owner"], float(bo["dmg"]), pos)
			bolts.remove_at(i)


func apply_hit(tg: Planet, att: Planet, dmg: float, wpos: Vector2) -> void:
	if not tg.alive:
		return
	var la := (wpos - tg.pos).angle() - tg.spin
	tg.hp -= dmg
	add_dent(tg, la, dmg)
	if rng.randf() < 0.6:
		add_crack(tg, la, dmg)
	tg.flash = 1.0
	tg.last_hit_by = att
	tg.last_hit_t = clock
	var n := (wpos - tg.pos).normalized()
	add_sparks(wpos, Color("fff59d"), 16, 260.0)
	add_sparks(wpos, Color("ff7043"), 10, 180.0)
	for i in 7:
		fx.append({"k": "chunk", "pos": wpos, "vel": (n.rotated(rng.randf_range(-1.0, 1.0))) * rng.randf_range(60, 220),
			"life": 1.0, "rot": rng.randf() * TAU, "rs": rng.randf_range(-6, 6), "col": tg.land_col.darkened(0.3), "size": rng.randf_range(4, 9)})
	add_smoke(wpos, Color(0.35, 0.3, 0.28), 40.0)
	fx.append({"k": "flash", "pos": wpos, "life": 1.0, "r": 60.0, "col": Color(1, 0.8, 0.5)})
	add_floater(tg, "-%d" % int(dmg), Color("ff8a80"))
	# blasts can wreck buildings and hurt workers standing nearby
	for b in tg.buildings:
		if absf(angle_difference(la, float(b["a"]))) < 0.14 and rng.randf() < 0.07 + dmg / 500.0:
			wreck_building(tg, b, att)
			break
	for w in tg.workers:
		if not w.hidden and absf(angle_difference(la, w.ang)) < 0.1 and rng.randf() < 0.15:
			remove_worker(tg, w)
			say(tg, "A %s was caught in the blast!" % w.role, Color("ff8a80"))
			break
	if tg == watch:
		shake = maxf(shake, 9.0)
	if tg == me and toast_t < 1.5:
		say(tg, "%s is attacking you!" % att.name, Color("ff8a80"))
	if tg.hp <= 0.0:
		destroy_planet(tg, att)


func add_dent(p: Planet, la: float, dmg: float) -> void:
	var depth := dmg * 0.32
	for d in p.dents:
		if absf(angle_difference(la, float(d["a"]))) < 0.07:
			d["depth"] = minf(float(d["depth"]) + depth * 0.7, PLANET_R * 0.33)
			d["w"] = minf(float(d["w"]) + 0.006, 0.2)
			p.shape_dirty = true
			return
	if p.dents.size() >= 70:
		var best: Dictionary = p.dents[0]
		for d in p.dents:
			if absf(angle_difference(la, float(d["a"]))) < absf(angle_difference(la, float(best["a"]))):
				best = d
		best["depth"] = minf(float(best["depth"]) + depth * 0.7, PLANET_R * 0.33)
	else:
		p.dents.append({"a": la, "depth": depth, "w": rng.randf_range(0.05, 0.1)})
	p.shape_dirty = true


func add_crack(p: Planet, la: float, dmg: float) -> void:
	var pts := PackedVector2Array()
	var pos := Vector2.from_angle(la) * (surface_r(p, la) - 4.0)
	pts.append(pos)
	var dir := -Vector2.from_angle(la)
	var n := rng.randi_range(4, 7) + int(dmg / 20.0)
	for i in n:
		dir = dir.rotated(rng.randf_range(-0.6, 0.6))
		pos += dir * rng.randf_range(10.0, 24.0)
		if pos.length() > PLANET_R * 0.92:
			break
		pts.append(pos)
	if pts.size() < 2:
		return
	p.cracks.append({"pts": pts, "amt": 0.0, "goal": 1.0, "w": rng.randf_range(1.8, 3.4), "seed": rng.randf() * 10.0})
	if rng.randf() < 0.45 and pts.size() >= 3:
		var bp := PackedVector2Array()
		var start: Vector2 = pts[rng.randi_range(1, pts.size() - 2)]
		bp.append(start)
		var bd := dir.rotated(rng.randf_range(0.6, 1.2) * (1.0 if rng.randf() < 0.5 else -1.0))
		var q := start
		for i in rng.randi_range(2, 4):
			bd = bd.rotated(rng.randf_range(-0.5, 0.5))
			q += bd * rng.randf_range(8.0, 18.0)
			if q.length() > PLANET_R * 0.92:
				break
			bp.append(q)
		if bp.size() >= 2:
			p.cracks.append({"pts": bp, "amt": 0.0, "goal": 1.0, "w": rng.randf_range(1.2, 2.2), "seed": rng.randf() * 10.0})
	while p.cracks.size() > 50:
		p.cracks.remove_at(0)


func wreck_building(p: Planet, b: Dictionary, att: Planet) -> void:
	var where := bpoint(p, b, Vector2(0, -16))
	b["dead"] = true
	p.buildings.erase(b)
	add_sparks(where, Color("ffab40"), 24, 220.0)
	for i in 10:
		fx.append({"k": "chunk", "pos": where, "vel": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(40, 200),
			"life": 1.0, "rot": rng.randf() * TAU, "rs": rng.randf_range(-6, 6), "col": Color("78909c"), "size": rng.randf_range(3, 8)})
	add_smoke(where, Color(0.3, 0.3, 0.3), 50.0)
	# pilots and explorers whose building blew up are lost if their ship was parked there
	if b["kind"] == "hangar" or b["kind"] == "pad":
		for w in p.workers.duplicate():
			if w.job == b and w.ship != null and w.ship.state == "docked":
				remove_worker(p, w)
	assign_jobs(p)
	say(p, "%s destroyed your %s!" % [att.name, shop_item(str(b["kind"]))["name"]], Color("ff8a80"))


## killer is null when the planet went down with a collapsing ring.
func destroy_planet(p: Planet, killer: Planet) -> void:
	p.alive = false
	p.hp = 0.0
	deaths += 1
	p.death_order = deaths
	p.killed_by = killer.name if killer != null else "the collapse"
	# break the planet into pieces that drift apart
	var k := 9
	var looks: Array = Looks.colors(p.color, p.look[0])   # the pieces have the colors of its surface
	var ovel := Vector2.from_angle(p.theta + PI / 2.0) * orbit_w(p.orbit_r) * p.orbit_r
	for i in k:
		var a0 := i * TAU / k + rng.randf_range(-0.1, 0.1)
		var a1 := (i + 1) * TAU / k
		var pts := PackedVector2Array([Vector2.ZERO])
		for j in 7:
			var a := lerpf(a0, a1, j / 6.0)
			pts.append(Vector2.from_angle(a) * surface_r(p, a))
		var centroid := Vector2.from_angle((a0 + a1) * 0.5) * PLANET_R * 0.55
		for j in pts.size():
			pts[j] = pts[j] - centroid
		pieces.append({"poly": pts, "pos": p.pos + centroid.rotated(p.spin), "rot": p.spin,
			"vel": Vector2.from_angle((a0 + a1) * 0.5 + p.spin) * rng.randf_range(40.0, 120.0) + ovel * 0.6,
			"rs": rng.randf_range(-0.35, 0.35), "col": (looks[1] as Color).lightened(0.12), "land": looks[0], "t": 0.0})
	fx.append({"k": "ring", "pos": p.pos, "life": 1.0, "r0": PLANET_R, "r1": PLANET_R * 6.0, "col": Color(1, 0.7, 0.4)})
	fx.append({"k": "flash", "pos": p.pos, "life": 1.0, "r": PLANET_R * 2.5, "col": Color(1, 0.9, 0.7)})
	add_sparks(p.pos, Color("ffcc80"), 90, 520.0)
	add_sparks(p.pos, p.color, 50, 380.0)
	for i in 16:
		var rk := spawn_rock(p.pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(PLANET_R * 0.5, PLANET_R * 1.6), true)
		rk.vel = (rk.pos - p.pos).normalized() * rng.randf_range(20.0, 60.0)
	if killer != null:
		take_loot(p, killer)
	else:
		add_feed("%s went down with its ring!" % p.name, Color("ff8a80"))
	# everything on the planet is gone
	for w in p.workers:
		if w.ship != null:
			var s: Ship = w.ship
			if s.target is Rock:
				s.target.claims = maxi(0, s.target.claims - 1)
			elif s.target is Satellite:
				s.target.claimed = null
			ships.erase(s)
	p.workers.clear()
	p.buildings.clear()
	p.ore.clear()
	for o in planets:
		if o.target == p:
			o.target = null
			o.firing = false
	if p == watch or p == me:
		shake = 30.0
	if p == me:
		shop_open = false


## The killer gets a kill and takes part of the loot (easier bots get less).
func take_loot(p: Planet, killer: Planet) -> void:
	killer.kills += 1
	var share: float = LOOT_SHARE * (float(BOTS[bot_level]["loot"]) if killer.control == "bot" else 1.0)
	var e_loot := p.energy * share + KILL_BONUS * share / LOOT_SHARE
	var f_loot := p.food * share
	killer.energy += e_loot
	killer.food += f_loot
	var m_loot := {}
	for m in p.mats:
		var n := int(round(float(p.mats[m]) * share))
		if n > 0:
			m_loot[m] = n
	add_mats(killer, m_loot)
	var stolen_tech := ""
	for id in p.tech:
		if not has_tech(killer, id):
			killer.tech.append(id)
			stolen_tech = TECH[id]["name"]
			break
	var msg := "You destroyed %s! Loot: +%d energy, +%d food" % [p.name, int(e_loot), int(f_loot)]
	for m in m_loot:
		msg += ", +%d %s" % [int(m_loot[m]), MATS[m]["name"]]
	if stolen_tech != "":
		msg += ", %s" % stolen_tech
	say(killer, msg, Color("ffe082"))
	add_feed("%s destroyed %s!" % [killer.name, p.name], killer.color.lightened(0.3))
