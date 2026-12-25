extends "res://scripts/game/effects.gd"
## Starting a match: planets, their looks and shape, buildings, workers, rocks and satellites.

# =====================================================================
# Match setup
# =====================================================================
func start_match() -> void:
	planets.clear()
	rocks.clear()
	sats.clear()
	ships.clear()
	bolts.clear()
	fx.clear()
	pieces.clear()
	feed.clear()
	bot_level = difficulty
	deaths = 0
	dead_seen = false
	end_t = 0.0
	score_gain = 0
	ranked_match = net_seats.filter(func(st): return str(st[1]) != "bot").size() >= 2
	n_lanes = n_players
	match_len = float(MATCH_LENGTHS[len_idx]) * 60.0
	match_t = match_len
	collapsing = false
	collapse_t = 0.0
	collapse_on = 0.0
	lanes_left = n_lanes
	breaking = -1
	broken.clear()
	clock = 0.0
	uid_next = 1
	var lanes: Array = range(n_lanes)
	for i in range(lanes.size() - 1, 0, -1):   # shuffle with the match's own random numbers (the same on every computer online)
		var j := rng.randi_range(0, i)
		var tmp = lanes[i]
		lanes[i] = lanes[j]
		lanes[j] = tmp
	var a0 := rng.randf() * TAU
	var order: Array = range(NAMES.size())
	if not net_seats.is_empty():   # online: the players' planets first, in lobby order, then the bots
		order.clear()
		for st in net_seats:
			order.append(int(st[0]))
	elif not demo:
		order.erase(my_pick)
		order.push_front(my_pick)
	my_sats = 0
	if awards != null:
		awards.match_start()
	sat_sel = 0
	for i in n_players:
		var p := Planet.new()
		p.id = i
		p.name = NAMES[order[i]]
		p.color = COLORS[order[i]]
		p.look = Looks.BOT_LOOKS[order[i]]
		if not net_seats.is_empty():
			p.control = str(net_seats[i][1])
			p.player = str(net_seats[i][2])
			if net_seats[i].size() > 3:   # what the player picked on their Account page
				p.look = Looks.clean(net_seats[i][3])
		else:
			p.control = "human" if (i == 0 and not demo) else "bot"
			if p.control == "human":
				p.look = my_look.duplicate()
		p.lane = lanes[i]
		p.target_lane = p.lane
		p.orbit_r = lane_r(p.lane)
		p.theta = a0 + i * TAU / n_players + rng.randf_range(-0.2, 0.2)
		p.pos = Vector2.from_angle(p.theta) * p.orbit_r
		p.spin = rng.randf() * TAU
		p.energy = START_ENERGY
		p.food = START_FOOD
		p.max_hp = BASE_HP
		p.hp = BASE_HP
		p.aggression = rng.randf_range(0.2, 0.9)
		p.bot_t = rng.randf_range(0.5, 2.0)
		make_planet_look(p)
		rebuild_shape(p)
		planets.append(p)
		for kind in ["hangar", "mill", "farm", "cannon", "pad"]:
			var b := add_building(p, kind)
			b["built"] = 1.0
		# no pilots or grinders yet: at the start you mine rocks and grind ore by hand
		for role in ["farmer", "farmer"]:
			add_worker(p, role)
	me = null if demo else planets[0]
	if not net_seats.is_empty():
		me = null
		for p in planets:
			if p.control == "human":
				me = p
	watch = me if me != null else planets[0]
	var area := PI * (pow(field_r(), 2) - pow(SUN_R + 500.0, 2))
	var n_rocks := int(area * ROCK_DENSITY)
	for i in n_rocks:
		spawn_rock()
	for i in sat_count():
		spawn_sat()
	state = "playing"
	paused = false
	shop_open = false
	zoom_goal = START_ZOOM
	cam_off = Vector2.ZERO
	boost_hold = 0.0
	cam.zoom = Vector2(START_ZOOM, START_ZOOM)
	cam.position = watch.pos
	cam.rotation = watch.theta + PI / 2.0
	if me != null:
		say(me, "Welcome! Click the floating rocks near your planet to mine ore.", Color("b9f6ca"))


func make_planet_look(p: Planet) -> void:
	var h := p.color.h
	p.ocean = Color.from_hsv(h, 0.6, 0.33)
	p.land_col = Color.from_hsv(fposmod(h + 0.09, 1.0), 0.42, 0.58)
	var high := Color.from_hsv(fposmod(h + 0.12, 1.0), 0.3, 0.72)
	var dry := Color.from_hsv(fposmod(h - 0.05, 1.0), 0.35, 0.5)
	var ph := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var rough := PackedFloat32Array()
	for i in NSEG:
		var a := i * TAU / NSEG
		rough.append(0.012 * sin(3.0 * a + ph[0]) + 0.008 * sin(7.0 * a + ph[1]) + 0.005 * sin(13.0 * a + ph[2]))
	p.rough = rough
	p.continents.clear()
	var centers: Array = []
	for i in 6:
		var c := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * PLANET_R * 0.72
		var rad := rng.randf_range(45.0, 110.0)
		centers.append([c, rad])
		p.continents.append({"poly": blob(c, rad, 16, 0.62), "col": p.land_col if i % 3 != 2 else dry})
	for i in 4:
		var cc: Array = centers[rng.randi() % centers.size()]
		var c: Vector2 = cc[0] + Vector2.from_angle(rng.randf() * TAU) * float(cc[1]) * 0.3
		p.continents.append({"poly": blob(c, float(cc[1]) * rng.randf_range(0.3, 0.5), 12, 0.6), "col": high})
	p.details.clear()
	var lights := PackedVector2Array()
	for i in 26:
		var cc: Array = centers[rng.randi() % centers.size()]
		var pos: Vector2 = cc[0] + Vector2.from_angle(rng.randf() * TAU) * float(cc[1]) * rng.randf() * 0.55
		var kind := rng.randi() % 3
		p.details.append({"k": kind, "pos": pos, "s": rng.randf_range(5.0, 11.0)})
	for i in 46:
		var cc: Array = centers[rng.randi() % centers.size()]
		lights.append(cc[0] + Vector2.from_angle(rng.randf() * TAU) * float(cc[1]) * rng.randf() * 0.6)
	p.lights = lights
	p.clouds.clear()
	for i in 8:
		var cl := {"r": rng.randf_range(0.3, 0.82) * PLANET_R, "a": rng.randf() * TAU,
			"len": rng.randf_range(0.4, 1.1), "w": rng.randf_range(8.0, 18.0), "sp": rng.randf_range(-0.02, 0.035)}
		# merge a string of puffs into one smooth outline (plus a brighter core)
		cl["shape"] = cloud_shape(cl, 1.0, i)
		cl["core"] = cloud_shape(cl, 0.55, i)
		p.clouds.append(cl)


func blob(c: Vector2, rad: float, n: int, low: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2.from_angle(i * TAU / n) * rad * rng.randf_range(low, 1.0))
	return pts


func rebuild_shape(p: Planet) -> void:
	var shape := PackedFloat32Array()
	var poly := PackedVector2Array()
	for i in NSEG:
		var a := i * TAU / NSEG
		var r := PLANET_R * (1.0 + p.rough[i])
		for d in p.dents:
			var da := angle_difference(a, float(d["a"]))
			var w: float = d["w"]
			r -= float(d["depth"]) * exp(-(da * da) / (w * w))
		r = maxf(r, PLANET_R * 0.5)
		shape.append(r)
		poly.append(Vector2.from_angle(a) * r)
	p.shape = shape
	p.poly = poly
	var inner := PackedVector2Array()
	for v in poly:
		inner.append(v * 0.965)
	p.land.clear()
	for c in p.continents:
		for part in Geometry2D.intersect_polygons(c["poly"], inner):
			if part.size() >= 3:
				p.land.append([part, c["col"]])
	# craters, cut to the planet's outline so they never stick out into space
	p.craters.clear()
	for d in p.dents:
		var depth: float = d["depth"]
		if depth < 4.0:
			continue
		var a: float = d["a"]
		var cr := minf(depth * 0.8 + 6.0, 48.0)
		var c := Vector2.from_angle(a) * (surface_r(p, a) - cr * 0.1)
		var inward := -Vector2.from_angle(a)
		for layer in [[c, cr, Color(0.1, 0.07, 0.06, 0.92)], [c + inward * cr * 0.25, cr * 0.62, Color(0.16, 0.11, 0.09, 0.95)]]:
			var circ := PackedVector2Array()
			for i in 18:
				circ.append(layer[0] + Vector2.from_angle(i * TAU / 18.0) * float(layer[1]))
			for part in Geometry2D.intersect_polygons(circ, poly):
				if part.size() >= 3:
					p.craters.append([part, layer[2]])
	var lo := INF
	for r in shape:
		lo = minf(lo, r)
	p.min_r = lo
	p.look_mesh = null
	p.night_mesh = null
	p.shape_dirty = false


func add_building(p: Planet, kind: String) -> Dictionary:
	var slot := pick_slot(p, kind)
	if slot < 0:
		return {}
	var b := {"kind": kind, "slot": slot, "a": slot * TAU / NSLOT, "anim": rng.randf() * 10.0, "busy": 0.0,
		"door": 0.0, "aim": 0.0, "recoil": 0.0, "cd": rng.randf() * CANNON_RELOAD, "grow": rng.randf(),
		"staff": 0, "built": 0.0, "dead": false}
	p.buildings.append(b)
	assign_jobs(p)
	return b


func pick_slot(p: Planet, kind: String) -> int:
	var used := {}
	for b in p.buildings:
		used[int(b["slot"])] = true
	var best := -1
	var best_score := -1.0
	for s in NSLOT:
		if used.has(s):
			continue
		var score := 10.0 + rng.randf() * 0.5
		for b in p.buildings:
			var gap := absf(angle_difference(s * TAU / NSLOT, float(b["a"])))
			if b["kind"] == kind:
				score = minf(score, gap * 3.0)
			else:
				score = minf(score, gap * 1.0 + 1.5)
		if score > best_score:
			best_score = score
			best = s
	return best


func add_worker(p: Planet, role: String) -> Worker:
	var w := Worker.new()
	w.owner = p
	w.role = role
	w.ang = rng.randf() * TAU
	w.anim = rng.randf() * 10.0
	p.workers.append(w)
	if role == "pilot" or role == "explorer":
		var s := Ship.new()
		s.owner = p
		s.pilot = w
		s.t = rng.randf_range(0.5, 2.0)
		w.ship = s
		ships.append(s)
	assign_jobs(p)
	if w.job != null:
		w.ang = float(w.job["a"]) + rng.randf_range(-0.08, 0.08)
	w.goal = w.ang
	return w


## Every worker needs a building to work at (pilots need a hangar for their ship, and so on).
func assign_jobs(p: Planet) -> void:
	for b in p.buildings:
		b["staff"] = 0
	for w in p.workers:
		if w.job != null and not w.job["dead"]:
			w.job["staff"] = int(w.job["staff"]) + 1
		else:
			w.job = null
	for w in p.workers:
		if w.job != null:
			continue
		var kind: String = ROLE_HOME[w.role]
		for b in p.buildings:
			if b["kind"] == kind and int(b["staff"]) < int(ROOM[kind]):
				w.job = b
				b["staff"] = int(b["staff"]) + 1
				w.wt = 0.0
				break


func spawn_rock(at := Vector2.INF, rich := false) -> Rock:
	var rk := Rock.new()
	rk.uid = uid_next
	uid_next += 1
	if at != Vector2.INF:
		rk.pos = at
	else:
		for attempt in 25:
			var ang := rng.randf() * TAU
			var dist := sqrt(rng.randf_range(pow(SUN_R + 500.0, 2), pow(field_r(), 2)))
			rk.pos = Vector2.from_angle(ang) * dist
			var ok := true
			for p in planets:
				if p.alive and p.pos.distance_to(rk.pos) < PLANET_R + 260.0:
					ok = false
					break
			if ok:
				break
	var kind: Dictionary = ROCK_KINDS[0]
	if rich:
		kind = ROCK_KINDS[3] if rng.randf() < 0.5 else ROCK_KINDS[2]
	else:
		var roll := rng.randi_range(1, 100)
		var acc := 0
		for k in ROCK_KINDS:
			acc += int(k["weight"])
			if roll <= acc:
				kind = k
				break
	rk.kind = kind["name"]
	rk.color = kind["color"]
	rk.value = kind["value"]
	rk.drops = (kind["drops"] as Dictionary).duplicate()
	if rich:
		rk.drops["alloy"] = 0.25
	rk.r = rng.randf_range(28.0, 64.0)
	if rk.kind == "gold":
		rk.r = rng.randf_range(24.0, 40.0)
	rk.max_chunks = maxi(2, int(rk.r / 10.0))
	rk.chunks = rk.max_chunks
	rk.vel = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 14.0)
	rk.rot = rng.randf() * TAU
	rk.rspin = rng.randf_range(-0.5, 0.5)
	var n := rng.randi_range(9, 13)
	for i in n:
		rk.pts.append(Vector2.from_angle(i * TAU / n) * rng.randf_range(0.74, 1.0))
	for i in rng.randi_range(2, 4):
		var c := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.1, 0.5)
		rk.craters.append(Vector3(c.x, c.y, rng.randf_range(0.1, 0.22)))
	if rk.kind == "gold" or rk.kind == "ice" or rk.kind == "iron":
		for i in rng.randi_range(2, 4):
			var s := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 0.5)
			rk.veins.append([s, s + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.25, 0.5)])
	rocks.append(rk)
	return rk


func spawn_sat() -> void:
	var s := Satellite.new()
	s.uid = uid_next
	uid_next += 1
	var ang := rng.randf() * TAU
	var dist := rng.randf_range(LANE0 - 400.0, field_r() - 300.0)
	s.pos = Vector2.from_angle(ang) * dist
	s.vel = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(6.0, 18.0)
	s.rot = rng.randf() * TAU
	s.rspin = rng.randf_range(-0.15, 0.15)
	s.style = rng.randi() % 3
	var roll := rng.randf()
	while s.mode < EXPLORE_MODES.size() - 1 and roll >= float(EXPLORE_MODES[s.mode]["chance"]):
		roll -= float(EXPLORE_MODES[s.mode]["chance"])
		s.mode += 1
	s.seed = rng.randf() * 100.0
	s.bots_from = clock + rng.randf_range(BOT_SAT_WAIT[0], BOT_SAT_WAIT[1])
	sats.append(s)




func remove_worker(p: Planet, w: Worker) -> void:
	var where := p.pos + Vector2.from_angle(w.ang + p.spin) * surface_r(p, w.ang)
	add_sparks(where, p.color, 10, 120.0)
	p.workers.erase(w)
	if w.ship != null:
		var s: Ship = w.ship
		if s.target is Rock:
			s.target.claims = maxi(0, s.target.claims - 1)
		elif s.target is Satellite:
			s.target.claimed = null
		if s.state != "docked":
			add_sparks(s.pos, Color("ffab40"), 14, 160.0)
		ships.erase(s)
	assign_jobs(p)


func cloud_shape(cl: Dictionary, k: float, seed_i: int) -> PackedVector2Array:
	var r: float = cl["r"]
	var ln: float = cl["len"]
	var w: float = cl["w"]
	var n := int(ln * r / (w * 0.9)) + 2
	var shape := PackedVector2Array()
	for j in n:
		var a := ln * j / float(n - 1)
		var pr := w * k * (0.8 + 0.45 * sin(j * 2.3 + seed_i * 1.7))
		var pc := Vector2.from_angle(a) * (r + sin(j * 1.3 + seed_i) * w * 0.35)
		var circ := PackedVector2Array()
		for s in 14:
			circ.append(pc + Vector2.from_angle(s * TAU / 14.0) * pr)
		if shape.is_empty():
			shape = circ
			continue
		var merged := Geometry2D.merge_polygons(shape, circ)
		var best := shape
		var best_area := 0.0
		for m in merged:
			var ar := absf(poly_area(m))
			if ar > best_area:
				best_area = ar
				best = m
		shape = best
	return shape


func poly_area(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5
