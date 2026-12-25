extends "res://scripts/game/bots.gd"
## The game simulation: camera, planets, workers, ships.

# =====================================================================
# Simulation
# =====================================================================
func _process(delta: float) -> void:
	t += delta
	views_tick()
	mouse = get_viewport().get_mouse_position()
	shop_anim = minf(1.0, shop_anim + delta * 5.0) if shop_open else 0.0
	toast_t = maxf(0.0, toast_t - delta)
	for f in feed:
		f["t"] = float(f["t"]) - delta
	while feed.size() > 0 and float(feed[0]["t"]) <= 0.0:
		feed.remove_at(0)
	if state == "over":
		update_ending(delta)
	elif not paused:
		update_fx(delta)
	update_boost_keys(delta)
	update_camera(delta)
	if bench:
		bench_step()
	if shot_file != "" and t > 4.0:
		var err := get_viewport().get_texture().get_image().save_png(shot_file)
		print("screenshot ", shot_file, " -> ", error_string(err))
		shot_file = ""
		get_tree().quit()


## Decides which views get a new picture this frame. The world and its labels always do; the panels and the
## menu do up to 60 times a second (less on lower quality), so a fast screen does not redraw them for nothing.
var view_key: Array = []
var panels_due: bool = true
var menu_due: bool = true
var panels_at: int = 0
var menu_at: int = 0

func views_tick() -> void:
	var now := Time.get_ticks_msec()
	var key := [state, paused, shop_open, sat_sel, opt_quality, get_viewport().get_visible_rect().size,
		opt_quality == 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)]   # so Low still answers a click at once
	var fresh := key != view_key
	view_key = key
	panels_due = fresh or now - panels_at >= [110, 28, 13][opt_quality]
	menu_due = fresh or now - menu_at >= [28, 13, 13][opt_quality]
	if panels_due:
		panels_at = now
	if menu_due:
		menu_at = now
	if state != "menu" or menu_due:   # a picture that stays keeps its buttons
		ui_buttons.clear()


func view_due(role: String, view: Node2D) -> bool:
	match role:
		"panels", "shop", "front":
			return panels_due
		"menu", "menu_back", "moons", "moons_back", "how":
			return menu_due
		"lanes", "range":
			return rings_changed(role, view)
	return true


## The orbit lanes and your range ring are only drawn again when they change (draw_world.gd).
func rings_changed(_role: String, _view: Node2D) -> bool:
	return true


## Holding a boost key (or the left or right arrow) for BOOST_HOLD seconds makes your planet boost.
## Keep holding to charge the next one. In the shop the arrows switch tabs instead.
func update_boost_keys(delta: float) -> void:
	var dir := 0
	if can_control() and not paused:
		if Input.is_physical_key_pressed(int(keys["boost_right"])) or not shop_open and Input.is_physical_key_pressed(KEY_RIGHT):
			dir += 1
		if Input.is_physical_key_pressed(int(keys["boost_left"])) or not shop_open and Input.is_physical_key_pressed(KEY_LEFT):
			dir -= 1
	if dir == 0 or signf(boost_hold) == -dir:
		boost_hold = 0.0
	if dir == 0 or me.boost_t > 0.0:
		return
	boost_hold += dir * delta
	if absf(boost_hold) >= BOOST_HOLD:
		boost_hold = 0.0
		act(["boost", dir])


## Does one of your actions (netplay.gd: right away offline, through the host online).
func act(_cmd: Array) -> void:
	pass


## The ending, after the last step of the match. Only for looks, so it may differ from computer to computer.
func update_ending(delta: float) -> void:
	if end_t == 0.0:
		paused = false
		shop_open = false
		sat_sel = 0
		cam_drag = false
		end_winner = null
		end_loser = null
		for p in planets:
			if p.alive or (end_winner == null and p.death_order == deaths):
				end_winner = p
		for p in planets:
			if p != end_winner and not p.alive and (end_loser == null or p.death_order > end_loser.death_order):
				end_loser = p
	var before := end_t
	end_t += delta
	if before < END_PARTY and end_t >= END_PARTY and sound != null:
		sound.fanfare(i_won())
	var slow := delta * lerpf(0.25, 1.0, clampf((end_t - 1.2) / 1.0, 0.0, 1.0))   # the last blast in slow motion
	update_fx(slow)
	for pc in pieces:
		pc["pos"] += pc["vel"] * slow
		pc["rot"] = float(pc["rot"]) + float(pc["rs"]) * slow
	if end_winner.alive:
		end_winner.spin += SPIN_SPEED * delta


## A click or a key goes straight to the results. Not in the first second: you may still be clicking from the fight.
func skip_ending() -> void:
	if end_t > 1.2 and end_t < END_SHOW:
		if end_t < END_PARTY and sound != null:
			sound.fanfare(i_won())
		end_t = END_SHOW


## First the last planet to blow up, then the winner, then the winner beside the results.
func ending_camera(delta: float) -> void:
	if end_winner == null:
		return
	var view := get_viewport().get_visible_rect().size
	var high := view.y
	var goal := end_winner.pos
	var z := high * 0.17 / PLANET_R
	if end_t < 1.9 and end_loser != null and end_loser.killed_by != "the collapse":
		goal = end_loser.pos
		z = high * 0.11 / PLANET_R
	elif end_t >= END_SHOW:
		var u := clampf(minf(view.x / 1280.0, view.y / 720.0), 0.7, 1.6)
		z = high * 0.15 / PLANET_R
		goal += (Vector2(320.0 * u, -0.08 * high) / z).rotated(cam.rotation)
	elif end_t >= END_PARTY - 0.6:
		goal += (Vector2(0.0, -0.14 * high) / z).rotated(cam.rotation)
	shake = maxf(0.0, shake - delta * 18.0)
	var jitter := Vector2(vrng.randf_range(-1, 1), vrng.randf_range(-1, 1)) * shake * (1.0 if opt_shake else 0.0)
	cam.position = cam.position.lerp(goal, 1.0 - exp(-4.5 * delta)) + jitter
	cam.rotation = lerp_angle(cam.rotation, end_winner.theta + PI / 2.0, 1.0 - exp(-3.0 * delta))
	z = lerpf(cam.zoom.x, z, 1.0 - exp(-3.5 * delta))
	cam.zoom = Vector2(z, z)


## The planet the camera was on last time (moving the camera starts over for a new one).
var cam_watch: Planet = null


func update_camera(delta: float) -> void:
	if state == "menu" or planets.is_empty():
		return
	if state == "over":
		ending_camera(delta)
		return
	if me != null and me.alive:
		watch = me
	elif watch == null or not watch.alive:
		var al := alive_planets()
		if not al.is_empty():
			watch = al[0]
	if watch == null:
		return
	if cam_drag and (state != "playing" or not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)):
		cam_drag = false
	if watch != cam_watch:   # someone else to look at now
		cam_watch = watch
		cam_off = Vector2.ZERO
	shake = maxf(0.0, shake - delta * 18.0)
	var jitter := Vector2(vrng.randf_range(-1, 1), vrng.randf_range(-1, 1)) * shake * (1.0 if opt_shake else 0.0)
	# stay inside the solar system
	var goal := (watch.pos + cam_off.rotated(cam.rotation)).limit_length(field_r())
	if cam_off != Vector2.ZERO:
		cam_off = (goal - watch.pos).rotated(-cam.rotation)
	cam.position = cam.position.lerp(goal, 1.0 - exp((-30.0 if cam_drag else -10.0) * delta)) + jitter
	cam.rotation = lerp_angle(cam.rotation, watch.theta + PI / 2.0, 1.0 - exp(-5.0 * delta))
	var z := lerpf(cam.zoom.x, zoom_goal, 1.0 - exp(-8.0 * delta))
	cam.zoom = Vector2(z, z)


func _physics_process(delta: float) -> void:
	net_frame(delta)


## Runs the match one step. Online matches (netplay.gd) decide when each step may run.
func net_frame(delta: float) -> void:
	sim_step(delta)


## One step of the match (1/60 of a second). Online, every computer runs exactly the same steps,
## so nothing here may depend on the screen, the mouse or which planet is yours.
func sim_step(delta: float) -> void:
	if state != "playing" or (paused and not net_on):
		return
	clock += delta
	match_t = maxf(0.0, match_t - delta)

	var fr := field_r()
	var near: Array = []          # planets that are still there, and how far each is from the sun
	var near_d := PackedFloat64Array()
	for p in planets:
		if p.alive:
			near.append(p)
			near_d.append(p.pos.length())
	var near_n := near.size()
	for rk in rocks:
		rk.pos += rk.vel * delta
		rk.rot += rk.rspin * delta
		rk.hit_flash = maxf(0.0, rk.hit_flash - delta * 4.0)
		var d: float = rk.pos.length()
		if (d > fr and rk.vel.dot(rk.pos) > 0.0) or (d < SUN_R + 400.0 and rk.vel.dot(rk.pos) < 0.0):
			rk.vel = rk.vel.bounce(rk.pos / d)
		var lim: float = PLANET_R + rk.r + 30.0
		for pi in near_n:
			if absf(d - near_d[pi]) > lim + 1.0:   # not even in the same ring around the sun: cannot touch
				continue
			var p: Planet = near[pi]
			var off: Vector2 = rk.pos - p.pos
			if off.length_squared() < lim * lim:
				var ol := off.length()
				var n := off / maxf(ol, 0.01)
				rk.pos = p.pos + n * lim
				d = rk.pos.length()
				if rk.vel.dot(n) < 0.0:
					rk.vel = rk.vel.bounce(n)
	for i in range(rocks.size() - 1, -1, -1):
		if rocks[i].dead:
			rocks.remove_at(i)
			spawn_rock()

	for i in range(sats.size() - 1, -1, -1):
		var s: Satellite = sats[i]
		s.pos += s.vel * delta
		s.rot += s.rspin * delta
		var d := s.pos.length()
		if (d > fr and s.vel.dot(s.pos) > 0.0) or (d < SUN_R + 600.0 and s.vel.dot(s.pos) < 0.0):
			s.vel = s.vel.bounce(s.pos / d)
		if s.explored:
			s.fade -= delta / 25.0
			if s.fade <= 0.0:
				sats.remove_at(i)
	sat_timer -= delta
	if sat_timer <= 0.0:
		sat_timer = 120.0 / planets.size()
		if sats.size() < sat_count():
			spawn_sat()

	for p in planets:
		if p.alive:
			update_planet(p, delta)
	separate_planets(delta)

	for i in range(ships.size() - 1, -1, -1):
		update_ship(ships[i], delta)

	update_bolts(delta)
	update_carried(delta)

	for i in range(pieces.size() - 1, -1, -1):
		var pc: Dictionary = pieces[i]
		pc["t"] = float(pc["t"]) + delta
		pc["pos"] = pc["pos"] + pc["vel"] * delta
		pc["vel"] = pc["vel"] * exp(-0.08 * delta)
		pc["rot"] = float(pc["rot"]) + float(pc["rs"]) * delta
		if rng.randf() < delta * 4.0 and float(pc["t"]) < 10.0:
			add_smoke(pc["pos"], Color(0.3, 0.2, 0.15), 30.0)
		if float(pc["t"]) > 16.0:
			pieces.remove_at(i)

	if match_t <= 0.0:
		update_collapse(delta)

	var al := alive_planets()
	if report and clock >= report_t:
		report_t += 60.0
		print_report()
	if al.size() <= 1:
		state = "over"
		if not demo:
			record_match()
		shop_open = false
		if report:
			print_report()
			print("MATCH OVER")
			get_tree().quit()


## Time is up: the rings break one by one, from the outside in. Whoever is still on a ring when it is gone goes
## down with it. The innermost ring stays, so the last planets have to fight it out.
func update_collapse(delta: float) -> void:
	if not collapsing:
		collapsing = true
		shake = 20.0
	collapse_on += delta
	for i in range(broken.size() - 1, -1, -1):
		broken[i]["t"] = float(broken[i]["t"]) + delta
		if float(broken[i]["t"]) > 14.0:
			broken.remove_at(i)
	collapse_t = maxf(0.0, collapse_t - delta)
	if collapse_t > 0.0:
		return
	if breaking >= 0:
		lanes_left = breaking
		breaking = -1
		collapse_t = COLLAPSE_GAP
		for p in planets:
			if p.alive and p.target_lane >= lanes_left:
				destroy_planet(p, null)
		if lanes_left == 1:
			add_feed("Only the last ring is left. Fight!", Color("ffcc80"))
	elif lanes_left > 1:
		breaking = lanes_left - 1
		collapse_t = COLLAPSE_TIME
		broken.append({"lane": breaking, "t": 0.0})
		add_feed("Ring %d is breaking apart!" % lanes_left, Color("ff8a80"))
		for p in planets:
			p.bot_run = rng.randf_range(0.4, 3.0)


func print_report() -> void:
	print("--- minute %d  rocks %d  sats %d  ships %d  bolts %d  fx %d" % [int(clock / 60.0), rocks.size(), sats.size(), ships.size(), bolts.size(), fx.size()])
	for p in planets:
		if not p.alive:
			print("  %-8s destroyed by %s" % [p.name, p.killed_by])
			continue
		print("  %-8s lane %d  E %5d (+%.1f/s)  food %4d (%+.2f)  hp %4d/%4d  ore %2d  P%d G%d F%d E%d  bld %d  tech %d  kills %d  mats %s  %s" % [
			p.name, p.lane + 1, int(p.energy), p.energy_rate, int(p.food), p.food_rate, int(p.hp), int(p.max_hp), p.ore.size(),
			count_w(p, "pilot"), count_w(p, "grinder"), count_w(p, "farmer"), count_w(p, "engineer"),
			p.buildings.size(), p.tech.size(), p.kills, str(p.mats), ("firing at " + p.target.name) if p.firing and p.target != null else ""])


func update_planet(p: Planet, delta: float) -> void:
	p.spin += SPIN_SPEED * delta
	p.hand_cd = maxf(0.0, p.hand_cd - delta)
	p.flash = maxf(0.0, p.flash - delta * 2.5)
	p.shield_flash = maxf(0.0, p.shield_flash - delta * 2.5)
	p.weld = maxf(0.0, p.weld - delta)
	for i in range(p.floaters.size() - 1, -1, -1):
		p.floaters[i]["t"] = float(p.floaters[i]["t"]) - delta
		if float(p.floaters[i]["t"]) <= 0.0:
			p.floaters.remove_at(i)

	# moving between lanes: you travel to the next lane, then snap onto it
	var goal_r := lane_r(p.target_lane)
	if absf(goal_r - p.orbit_r) > 0.01:
		var dist := absf(goal_r - p.orbit_r)
		var step := minf(LANE_MOVE_SPEED * delta * clampf(dist / 120.0 + 0.25, 0.25, 1.0), dist)
		p.orbit_r += signf(goal_r - p.orbit_r) * step
		if absf(goal_r - p.orbit_r) < 0.5:
			p.orbit_r = goal_r
			p.lane = p.target_lane
			add_floater(p, "Now in lane %d" % (p.lane + 1), Color("ffcc80"))
	elif p.lane != p.target_lane:
		p.lane = p.target_lane
	p.theta += orbit_w(p.orbit_r) * delta
	if p.boost_t > 0.0:
		p.boost_t = maxf(0.0, p.boost_t - delta)
		if boost_blocker(p, p.boost_dir) != null:
			p.boost_t = 0.0
		else:
			p.theta += p.boost_dir * BOOST_SPEED * sin(PI * p.boost_t / BOOST_TIME) * delta / p.orbit_r
	p.pos = Vector2.from_angle(p.theta) * p.orbit_r
	if p.shape_dirty:
		rebuild_shape(p)
	for c in p.cracks:
		c["amt"] = move_toward(float(c["amt"]), float(c["goal"]), delta * 2.5)

	if p.control == "bot":
		bot_think(p, delta)
		bot_hand(p, delta)

	# workers, food and energy
	var work := 0.5 if p.food <= 0.0 else 1.0
	var food_before := p.food
	var energy_before := p.energy
	p.energy += CORE_ENERGY * delta
	for b in p.buildings:
		b["busy"] = maxf(0.0, float(b["busy"]) - delta)
		b["door"] = maxf(0.0, float(b["door"]) - delta * 0.8)
		b["built"] = minf(1.0, float(b["built"]) + delta * 0.7)
		b["anim"] = float(b["anim"]) + delta * (1.0 if float(b["busy"]) > 0.0 else 0.15)
	for w in p.workers:
		update_worker(p, w, delta, work)
	p.food -= p.workers.size() * FOOD_EAT * delta
	if p.food <= 0.0:
		p.food = 0.0
		p.starving += delta
		if p.starving >= STARVE_TIME:
			p.starving = 0.0
			starve_one(p)
	else:
		p.starving = maxf(0.0, p.starving - delta)
	var k := 1.0 - exp(-delta / 4.0)
	p.food_rate = lerpf(p.food_rate, (p.food - food_before) / delta, k)
	p.energy_rate = lerpf(p.energy_rate, maxf(0.0, p.energy - energy_before) / delta, k)
	p.pending_t -= delta
	if p.pending_t <= 0.0 and p.pending_e > 0.0:
		add_floater(p, "+%d energy" % int(p.pending_e), Color("ffe082"))
		p.pending_e = 0.0
		p.pending_t = 2.0

	p.shield_hp = minf(shield_max(p), p.shield_hp + count_b(p, "shield") * SHIELD_REGEN * (1.5 if has_tech(p, "capacitor") else 1.0) * delta)

	# who is in range
	var now_in: Array = []
	for o in planets:
		if o != p and o.alive and p.pos.distance_to(o.pos) <= attack_range(p):
			now_in.append(o)
			if not p.in_range.has(o) and p == me:
				say(p, "%s is in range! Click it to target it." % o.name, o.color.lightened(0.3))
	p.in_range = now_in

	# cannons: they can shoot straight through their own planet, so every one can always fire
	var tg = p.target
	if tg != null and not tg.alive:
		p.target = null
		p.firing = false
		tg = null
	var tg_in := tg != null and p.in_range.has(tg)
	var rm := reload_mult(p)
	for b in p.buildings:
		if b["kind"] != "cannon":
			continue
		b["cd"] = maxf(0.0, float(b["cd"]) - delta * rm)
		b["recoil"] = maxf(0.0, float(b["recoil"]) - delta * 3.0)
		var want := 0.0
		if tg != null:
			var outward := float(b["a"]) + p.spin
			var off := angle_difference(outward, (tg.pos - bpoint(p, b, Vector2(0, -14))).angle())
			want = clampf(off, -1.7, 1.7)   # the barrel leans as far as it can without digging into the ground
		b["aim"] = lerp_angle(float(b["aim"]), want, 1.0 - exp(-5.0 * delta))
		if p.firing and tg_in and float(b["cd"]) <= 0.0 and float(b["built"]) >= 1.0 and p.energy >= SHOT_COST:
			fire(p, b, tg)


func update_worker(p: Planet, w: Worker, delta: float, work: float) -> void:
	w.anim += delta
	w.working = false
	if w.ship != null and w.ship.state != "docked":
		w.hidden = true
		return
	w.hidden = false
	var b = w.job
	w.wt -= delta
	if w.wt <= 0.0:
		w.wt = rng.randf_range(2.5, 6.0)
		w.visit = b
		if b == null:
			w.goal = w.ang + rng.randf_range(-0.4, 0.4)
		elif w.role == "engineer" and rng.randf() < 0.55:
			var opts: Array = []
			for ob in p.buildings:
				if ob["kind"] != "workshop":
					opts.append(ob)
			if not opts.is_empty():
				w.visit = opts[rng.randi() % opts.size()]
			w.goal = float(w.visit["a"]) + rng.randf_range(-0.07, 0.07)
		else:
			w.goal = float(b["a"]) + rng.randf_range(-0.09, 0.09)
	var diff := angle_difference(w.ang, w.goal)
	if absf(diff) > 0.003:
		w.ang += signf(diff) * minf(absf(diff), 0.1 * delta * work)
		w.walking = true
		w.facing = signf(diff)
	else:
		w.walking = false
	if b == null:
		return
	match w.role:
		"farmer":
			w.working = not w.walking
			p.food += FARM_RATE * farm_mult(p) * work * delta
			b["grow"] = float(b["grow"]) + delta * 0.02 * work
			b["busy"] = 0.3
			if float(b["grow"]) >= 1.0:
				b["grow"] = 0.1
				if p == watch:
					add_sparks(bpoint(p, b, Vector2(0, -10)), Color("c5e1a5"), 8, 50.0)
		"grinder":
			if w.t > 0.0:
				w.t -= delta * work * (1.4 if has_tech(p, "autogrind") else 1.0)
				w.working = not w.walking
				b["busy"] = 0.4
				if w.t <= 0.0:
					var gain: float = w.v * (float(BOTS[bot_level]["income"]) if p.control == "bot" else 1.0)
					p.energy += gain
					p.pending_e += gain
					if p == watch and vrng.randf() < 0.5:
						add_smoke(bpoint(p, b, Vector2(-14, -54)), Color(0.55, 0.55, 0.6), 18.0)
			elif not p.ore.is_empty():
				w.v = float(p.ore.pop_front())
				w.t = GRIND_TIME
		"engineer":
			w.working = not w.walking
			if w.working and w.visit != null:
				w.visit["busy"] = 0.3


func starve_one(p: Planet) -> void:
	var pick: Worker = null
	for w in p.workers:
		if w.role != "farmer" and not w.hidden:
			pick = w
	if pick == null and not p.workers.is_empty():
		pick = p.workers[0]
	if pick == null:
		return
	remove_worker(p, pick)
	if p == me and awards != null:
		awards.give("hungry")
	say(p, "A hungry %s left your planet! Get more farmers." % pick.role, Color("ff8a80"))


func separate_planets(delta: float) -> void:
	for i in planets.size():
		var a: Planet = planets[i]
		if not a.alive:
			continue
		for j in range(i + 1, planets.size()):
			var b: Planet = planets[j]
			if not b.alive or a.target_lane != b.target_lane:
				continue
			var sep := (PLANET_R * 2.0 + 160.0) / maxf(a.orbit_r, 1.0)
			var d := angle_difference(b.theta, a.theta)
			if absf(d) < sep:
				var push := (sep - absf(d)) * minf(1.0, delta * 1.5) * 0.5 * signf(d if d != 0.0 else 1.0)
				a.theta += push
				b.theta -= push


func update_ship(s: Ship, delta: float) -> void:
	var p: Planet = s.owner
	var w: Worker = s.pilot
	var hangar = w.job
	var work := 0.5 if p.food <= 0.0 else 1.0
	var spd := (explorer_speed(p) if w.role == "explorer" else ship_speed(p)) * (0.6 if work < 1.0 else 1.0)
	s.thrust = false
	match s.state:
		"docked":
			if hangar == null:
				s.pos = p.pos
				return
			s.pos = bpoint(p, hangar, Vector2(0, -30))
			s.face = float(hangar["a"]) + p.spin
			if w.role == "explorer":
				return   # waits on the pad until you send it (do_explore)
			s.t -= delta
			if s.t > 0.0:
				return
			s.t = rng.randf_range(0.6, 1.4)
			var rk = find_rock(p)
			if rk != null:
				s.target = rk
				rk.claims += 1
				s.state = "out"
				hangar["door"] = 1.0
		"out":
			var rk = s.target
			if rk == null or rk.dead or rk.chunks <= 0 or rk.pos.distance_to(p.pos) > ship_range(p) * 1.3:
				if rk != null:
					rk.claims = maxi(0, rk.claims - 1)
				s.target = null
				s.state = "back"
				return
			if fly(s, p, rk.pos, rk.size() + 18.0, spd, delta):
				s.state = "mine"
				s.t = MINE_TIME / (2.0 if has_tech(p, "drill") else 1.0)
		"mine":
			var rk = s.target
			if rk == null or rk.dead or rk.chunks <= 0:
				s.target = null
				s.state = "back"
				return
			var off: Vector2 = s.pos - rk.pos
			s.pos = rk.pos + off.normalized() * (rk.size() + 18.0)
			s.face = lerp_angle(s.face, (rk.pos - s.pos).angle(), 1.0 - exp(-8.0 * delta))
			s.t -= delta * work
			if rng.randf() < delta * 10.0 and rk.pos.distance_to(view_c) < view_r + 200.0:
				add_sparks(rk.pos + (s.pos - rk.pos).normalized() * rk.size() * 0.8, rk.color.lightened(0.3), 1, 70.0)
			if s.t <= 0.0:
				rk.chunks -= 1
				s.cargo.append(rk.value)
				var got := roll_drops(rk)
				for m in got:
					s.mats[m] = int(s.mats.get(m, 0)) + int(got[m])
				s.cargo_col = rk.color
				add_chunks(rk.pos, rk.color, 3, 60.0)
				if rk.chunks <= 0:
					rk.dead = true
					add_chunks(rk.pos, rk.color, 8, 90.0)
				if s.cargo.size() < SHIP_CARGO and not rk.dead:
					s.t = MINE_TIME / (2.0 if has_tech(p, "drill") else 1.0)
				else:
					rk.claims = maxi(0, rk.claims - 1)
					s.target = null
					s.state = "back"
		"explore":
			var sat = s.target
			if sat == null or sat.explored or not sats.has(sat):
				s.target = null
				s.state = "back"
				return
			if fly(s, p, sat.pos, 60.0, spd, delta):
				s.state = "salvage"
				s.t = float(EXPLORE_MODES[s.mode]["time"])
		"salvage":
			var sat = s.target
			if sat == null or not sats.has(sat):
				s.target = null
				s.state = "back"
				return
			var off: Vector2 = s.pos - sat.pos
			s.pos = sat.pos + off.normalized() * 60.0
			s.face = lerp_angle(s.face, (sat.pos - s.pos).angle(), 1.0 - exp(-6.0 * delta))
			s.t -= delta * work
			if rng.randf() < delta * 6.0:
				add_sparks(sat.pos + Vector2(rng.randf_range(-20, 20), rng.randf_range(-20, 20)), Color("80d8ff"), 1, 50.0)
			if s.t <= 0.0:
				s.haul = roll_haul(p, s.mode)
				sat.explored = true
				sat.claimed = null
				s.target = null
				s.state = "back"
		"back":
			var dest: Vector2
			if hangar != null:
				dest = bpoint(p, hangar, Vector2(0, -30))
			else:
				dest = p.pos + (s.pos - p.pos).normalized() * (PLANET_R + 30.0)
			if fly(s, p, dest, 14.0, spd, delta):
				for v in s.cargo:
					p.ore.append(v)
				s.cargo.clear()
				add_mats(p, s.mats)
				s.mats.clear()
				if not s.haul.is_empty():
					apply_haul(p, s)
				s.state = "docked"
				s.t = rng.randf_range(0.4, 1.0)
				if hangar != null:
					hangar["door"] = 1.0


func fly(s: Ship, p: Planet, dest: Vector2, arrive: float, spd: float, delta: float) -> bool:
	var to := dest - s.pos
	var d := to.length()
	if d <= arrive:
		return true
	var dir := to / d
	# fly around our own planet instead of through it
	var rel := s.pos - p.pos
	var rd := rel.length()
	var lim := surface_r(p, rel.angle() - p.spin) + 40.0
	if d > 70.0 and rd < lim + 40.0:
		var n := rel / maxf(rd, 1.0)
		var inward := dir.dot(n)
		if inward < 0.0:
			dir = dir - n * inward
			if dir.length() < 0.1:
				dir = n.orthogonal()
			dir = dir.normalized()
		if rd < lim:
			s.pos += n * (lim - rd) * minf(1.0, delta * 6.0)
	var step := minf(spd * delta, d)
	s.pos += dir * step
	s.face = lerp_angle(s.face, dir.angle(), 1.0 - exp(-10.0 * delta))
	s.thrust = true
	return d - step <= arrive


func find_rock(p: Planet):
	var best = null
	var best_score := INF
	var rr := ship_range(p)
	for rk in rocks:
		if rk.dead or rk.chunks - rk.claims <= 0:
			continue
		var d: float = rk.pos.distance_to(p.pos)
		if d > rr:
			continue
		var score: float = d / sqrt(rk.value / 6.0)
		if score < best_score:
			best_score = score
			best = rk
	return best


## What an Explorer finds in a satellite. Harder searches find more, and rare tech more often.
func roll_haul(p: Planet, mode: int) -> Dictionary:
	var md: Dictionary = EXPLORE_MODES[mode]
	var mats := {}
	for m in md["mats"]:
		mats[m] = rng.randi_range(int(md["mats"][m][0]), int(md["mats"][m][1]))
	var tech := ""
	if rng.randf() < float(md["tech"]):
		var left: Array = TECH.keys().filter(func(id): return not has_tech(p, id))
		if not left.is_empty():
			tech = left[rng.randi() % left.size()]
	return {"mats": mats, "energy": rng.randi_range(int(md["energy"][0]), int(md["energy"][1])), "tech": tech}


## An Explorer is home: unpack what they found.
func apply_haul(p: Planet, s: Ship) -> void:
	var parts: Array = ["+%d energy" % int(s.haul["energy"])]
	p.energy += float(s.haul["energy"])
	add_mats(p, s.haul["mats"])
	for m in s.haul["mats"]:
		if int(s.haul["mats"][m]) > 0:
			parts.append("+%d %s" % [int(s.haul["mats"][m]), MATS[m]["name"]])
	var msg := "Explorer is back: " + ", ".join(PackedStringArray(parts))
	var id: String = s.haul["tech"]
	if id != "":
		if has_tech(p, id):   # another Explorer brought the same one home first
			p.energy += 250.0
			msg += ", +250 energy for a spare %s" % TECH[id]["name"]
		else:
			p.tech.append(id)
			if id == "hull":
				p.max_hp += 500.0
				p.hp += 500.0
			msg += ". NEW TECH: %s! %s" % [TECH[id]["name"], TECH[id]["desc"]]
			add_feed("%s found %s" % [p.name, TECH[id]["name"]], p.color.lightened(0.3))
	say(p, msg, Color("80d8ff"))
	add_sparks(p.pos, Color("80d8ff"), 20, 200.0)
	s.haul = {}
	if p == me:
		my_sats += 1
		if awards != null and s.mode == 2:
			awards.add("hard_sats")



## Ore chunks knocked off rocks by hand fly home on their own, faster and faster.
func update_carried(delta: float) -> void:
	for i in range(carried.size() - 1, -1, -1):
		var c: Dictionary = carried[i]
		var p: Planet = c["p"]
		if not p.alive:
			carried.remove_at(i)
			continue
		var pos: Vector2 = c["pos"]
		var to := p.pos - pos
		var d := to.length()
		if d < PLANET_R + 20.0:
			p.ore.append(float(c["v"]))
			var got: Dictionary = c["mats"]
			add_mats(p, got)
			if p == me:
				var s := "+1 ore"
				for m in got:
					s += "  +%d %s" % [int(got[m]), MATS[m]["name"]]
				add_floater(p, s, Color("eceff1"))
			carried.remove_at(i)
			continue
		c["age"] = float(c["age"]) + delta
		c["pos"] = pos + to / d * minf(d, (300.0 + float(c["age"]) * 1400.0) * delta)
