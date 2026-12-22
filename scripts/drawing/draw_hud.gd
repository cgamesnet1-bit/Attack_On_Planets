extends "res://scripts/drawing/draw_shop.gd"
## Drawing the HUD: stats, minimap, lanes, target, results.

# =====================================================================
# Drawing: HUD
# =====================================================================
var hud_tip: String = ""
var panel_buttons: Array = []   # buttons from the last time the panels were drawn
var panel_n: int = 0            # how many of them are in ui_buttons right now


## Labels, arrows, satellite tags and floating text. Drawn every frame.
func draw_hud(ci: CanvasItem) -> void:
	panel_n = 0
	if state == "menu" or planets.is_empty() or watch == null:
		return
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	var xf := ci.get_viewport().get_canvas_transform()
	var P: Planet = watch
	var ctl := can_control() and not paused
	var z := cam.zoom.x
	var screen := Rect2(Vector2.ZERO, size)

	# ---- labels on planets, arrows to planets off screen ----
	var arrow_labels: Array[Rect2] = []
	for o in planets:
		if not o.alive:
			continue
		var sp: Vector2 = xf * o.pos
		var rad := PLANET_R * z
		var top_m := 120.0 * u
		var bot_m := 120.0 * u
		var inner := Rect2(Vector2(40 * u, top_m), size - Vector2(80 * u, top_m + bot_m))
		var in_rng: bool = me != null and me.alive and o != me and me.in_range.has(o)
		if screen.grow(rad * 0.5).has_point(sp):
			var ly := sp.y - rad - 34.0 * u
			if o == P:
				# the watched planet fills the view and its name is in the stats panel
				pass
			else:
				var tag: String = " · " + o.player if o.control == "remote" and o.player != "" else ""
				if me != null and me.target == o:
					tag += "  [TARGET]"
				var nw := font.get_string_size(o.name + tag, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * u)).x + 20 * u
				var nr := Rect2(sp.x - maxf(nw, 110 * u) / 2.0, ly - 19 * u, maxf(nw, 110 * u), 36 * u)
				ci.draw_rect(Rect2(nr.position + Vector2(2, 3), nr.size), Color(0, 0, 0, 0.45))
				ci.draw_rect(nr, Color(0.05, 0.06, 0.09))
				ci.draw_rect(Rect2(nr.position, Vector2(nr.size.x, 2 * u)), o.color)
				ci.draw_rect(nr, Color(o.color, 0.5), false, 1.0)
				ctext(ci, Vector2(sp.x, ly), o.name + tag, int(16 * u), o.color.lightened(0.35))
				bar(ci, Rect2(sp.x - 50 * u, ly + 6 * u, 100 * u, 7 * u), o.hp_frac(), hp_col(o.hp_frac()))
				if in_rng:
					ctext(ci, Vector2(sp.x, ly + 28 * u), "in range", int(12 * u), Color("ff8a80"))
		elif o != P or cam_off != Vector2.ZERO:
			var mid := inner.get_center()
			var dir := (sp - mid).normalized()
			var half := inner.size * 0.5
			var edge: Vector2 = mid + dir * minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
			var col: Color = o.color
			var tri := PackedVector2Array([edge + dir * 15 * u, edge + dir.rotated(2.4) * 12 * u, edge + dir.rotated(-2.4) * 12 * u])
			if in_rng:
				Prim.disc(ci, edge, 18 * u, Color(1, 0.3, 0.3, 0.25 + 0.15 * sin(t * 6.0)))
			Prim.fill(ci, tri, col)
			var dist := P.pos.distance_to(o.pos)
			# stack labels that would overlap a label already placed
			var lp := edge - dir * 28 * u + Vector2(0, 5 * u)
			for tries in 6:
				var lr := Rect2(lp - Vector2(52, 14) * u, Vector2(104, 18) * u)
				var hit := false
				for r in arrow_labels:
					if r.intersects(lr):
						hit = true
						break
				if not hit:
					break
				lp.y += (-17.0 if dir.y > 0.0 else 17.0) * u
			arrow_labels.append(Rect2(lp - Vector2(52, 14) * u, Vector2(104, 18) * u))
			ctext(ci, lp, "Your planet" if o == me else "%s %.1fk" % [o.name, dist / 1000.0], int(13 * u), col.lightened(0.3))
			if ctl:
				ui_buttons.append({"r": Rect2(edge - Vector2(30, 22) * u, Vector2(60, 44) * u), "id": "center" if o == me else "target", "arg": o.id, "on": true})

	# satellite markers and hover tooltips
	var tip := ""
	for s in sats:
		if s.explored:
			continue
		var sp: Vector2 = xf * s.pos
		if not screen.has_point(sp):
			continue
		var mk := sp + Vector2(0, -minf(150.0 * z, 120.0 * u) - 14 * u)
		var mine: bool = s.claimed != null and s.claimed.owner == me
		var md: Dictionary = EXPLORE_MODES[s.mode]
		var tag := Rect2(mk.x - 27 * u, mk.y - 9 * u, 54 * u, 18 * u)   # a tag in the color of its difficulty
		ci.draw_rect(tag, Color((md["col"] as Color).darkened(0.45), 0.92))
		ci.draw_rect(tag, md["col"] if s.claimed == null else s.claimed.owner.color, false, 1.5 if s.claimed == null else 3.0)
		ctext(ci, mk + Vector2(0, 5 * u), str(md["name"]).to_upper(), int(12 * u), Color.WHITE)
		if s.uid == sat_sel:
			ci.draw_rect(tag.grow(4 * u), Color(1.0, 0.85, 0.3), false, 2.5)
		if s.claimed != null and s.claimed.state == "salvage":   # how far the search is
			bar(ci, Rect2(mk.x - 27 * u, mk.y - 20 * u, 54 * u, 7 * u), 1.0 - s.claimed.t / float(md["time"]), md["col"])
		if sp.distance_to(mouse) < maxf(90.0 * z, 30.0 * u) and me != null and me.alive:
			if mine:
				tip = "%s satellite\n" % md["name"] + "Your Explorer is " + ("searching it" if s.claimed.state == "salvage" else "flying there")
			elif s.claimed != null:
				tip = "%s satellite\n" % md["name"] + "%s is already exploring it" % s.claimed.owner.name
			else:
				tip = "%s satellite\n" % md["name"] + "Click to send an Explorer"

	# floating text over planets
	for o in planets:
		if not o.alive:
			continue
		var sp: Vector2 = xf * o.pos
		if not screen.has_point(sp):
			continue
		var i := 0
		for f in o.floaters:
			var life: float = float(f["t"]) / 1.8
			var fp := sp + Vector2(float(f["x"]) * u, -PLANET_R * z * 0.5 - (1.0 - life) * 70 * u - i * 4 * u)
			var fc: Color = f["col"]
			ctext(ci, fp, f["text"], int(18 * u), Color(fc, minf(1.0, life * 2.0)))
			i += 1

	hud_tip = tip
	ui_buttons.append_array(panel_buttons)
	panel_n = panel_buttons.size()


## The panels, windows and messages that stay in one place. Drawn a bit less often (see views_tick).
func draw_panels(ci: CanvasItem) -> void:
	ui_buttons.resize(ui_buttons.size() - panel_n)   # the old ones make way for new ones
	panel_n = 0
	panel_buttons = []
	if state == "menu" or planets.is_empty() or watch == null:
		return
	var labels := ui_buttons
	ui_buttons = []
	draw_panel_parts(ci)
	panel_buttons = ui_buttons
	panel_n = panel_buttons.size()
	labels.append_array(panel_buttons)
	ui_buttons = labels


func draw_panel_parts(ci: CanvasItem) -> void:
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	var P: Planet = watch
	var ctl := can_control() and not paused
	var screen := Rect2(Vector2.ZERO, size)
	var tip := hud_tip
	draw_stats_panel(ci, P, u, ctl)
	draw_top_center(ci, size, u)
	if cam_off.length() > PLANET_R and state == "playing" and not paused:
		button(ci, Rect2(size.x / 2.0 - 120 * u, 80 * u, 240 * u, 30 * u), "Back to %s (%s)" % ["your planet" if P == me else P.name, key_name("center")], "center", null, true, Color("4fc3f7"), int(14 * u))
	if not (shop_open and ctl and shop_rect(size, u).position.y < 190 * u):
		draw_minimap(ci, size, u, ctl)
	if ctl:
		draw_lane_panel(ci, size, u)
		draw_target_panel(ci, size, u)
		draw_shop_button(ci, size, u)
		if shop_open:
			draw_shop(ci, size, u)
		draw_explore_window(ci, size, u)
	elif me == null and state == "playing":
		ctext(ci, Vector2(size.x / 2.0, size.y - 24 * u), "Watching the bots play. Scroll to zoom, hold the middle mouse button to look around. ESC to pause.", int(15 * u), Color(1, 1, 1, 0.6))

	if tip != "":
		var lines := tip.split("\n")
		var w := 0.0
		for ln in lines:
			w = maxf(w, font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * u)).x)
		var r := Rect2(mouse + Vector2(18, 10) * u, Vector2(w + 20 * u, lines.size() * 20 * u + 10 * u))
		if r.end.x > size.x:
			r.position.x = mouse.x - r.size.x - 10 * u
		ci.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.5))
		ci.draw_rect(r, Color(0.05, 0.07, 0.11))
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 3 * u)), Color("4fc3f7"))
		ci.draw_rect(r, Color(0.4, 0.8, 1.0, 0.6), false, 1.0)
		for li in lines.size():
			text(ci, r.position + Vector2(10 * u, 22 * u + li * 20 * u), lines[li], int(14 * u), Color("80d8ff") if li == 0 else Color.WHITE)

	# overlays
	if state == "over":
		draw_results(ci, size, u)
	elif paused:
		ci.draw_rect(screen, Color(0, 0, 0, 0.6))
		ctext(ci, Vector2(size.x / 2.0, size.y * 0.38), "MENU" if net_on else "PAUSED", int(56 * u), Color.WHITE)
		if net_on:
			ctext(ci, Vector2(size.x / 2.0, size.y * 0.42), "Online matches keep going while this is open.", int(16 * u), Color(1, 1, 1, 0.7))
		button(ci, Rect2(size.x / 2.0 - 160 * u, size.y * 0.46, 150 * u, 50 * u), "Resume", "resume", null, true, Color("66bb6a"), int(18 * u))
		button(ci, Rect2(size.x / 2.0 + 10 * u, size.y * 0.46, 150 * u, 50 * u), "Quit to menu", "menu", null, true, Color("ef5350"), int(18 * u))
	elif me != null and not me.alive and not dead_seen:
		var r := Rect2(size.x / 2.0 - 280 * u, size.y * 0.3, 560 * u, 190 * u)
		ci.draw_rect(screen, Color(0.2, 0, 0, 0.35))
		panel(ci, r, 0.92)
		ctext(ci, Vector2(size.x / 2.0, r.position.y + 50 * u), "YOUR PLANET WAS DESTROYED", int(30 * u), Color("ff8a80"))
		ctext(ci, Vector2(size.x / 2.0, r.position.y + 86 * u), "%s took it down and grabbed your loot." % me.killed_by, int(17 * u), Color(1, 1, 1, 0.85))
		button(ci, Rect2(size.x / 2.0 - 200 * u, r.position.y + 116 * u, 190 * u, 50 * u), "Keep watching", "watch", null, true, Color("5c6bc0"), int(17 * u))
		button(ci, Rect2(size.x / 2.0 + 10 * u, r.position.y + 116 * u, 190 * u, 50 * u), "Main menu", "menu", null, true, Color("ef5350"), int(17 * u))


func draw_stats_panel(ci: CanvasItem, P: Planet, u: float, ctl: bool) -> void:
	var px := 14 * u
	var py := 14 * u
	var pw := 340 * u
	var ph := ((338 if (ctl and P.hp < P.max_hp - 1.0) else 308) + 16 + (14 if P.tech.size() > 2 else 0)) * u
	panel(ci, Rect2(px, py, pw, ph))
	var x := px + 16 * u
	var w := pw - 32 * u
	var y := py + 30 * u
	sphere_icon(ci, Vector2(x + 9 * u, y - 7 * u), 10 * u, P.color)
	var who := "(you)" if P == me else "(watching)"
	text(ci, Vector2(x + 26 * u, y), "%s  %s" % [P.name, who], int(20 * u), Color.WHITE)
	text(ci, Vector2(px + pw - 126 * u, y), "Lane %d / %d" % [P.lane + 1, n_lanes], int(15 * u), P.color.lightened(0.3), HORIZONTAL_ALIGNMENT_RIGHT, 106 * u)
	y += 12 * u
	# energy and food in two read-out boxes
	var hungry := P.food <= 0.0
	var e_box := Rect2(x, y, w * 0.5 - 4 * u, 48 * u)
	var f_box := Rect2(x + w * 0.5 + 4 * u, y, w * 0.5 - 4 * u, 48 * u)
	lcd_box(ci, e_box, u)
	lcd_box(ci, f_box, u)
	bolt(ci, e_box.position + Vector2(16, 20) * u, 1.25 * u, Color("ffd54f"))
	text(ci, e_box.position + Vector2(32, 29) * u, "%d" % int(P.energy), int(25 * u), Color("ffe082"))
	text(ci, e_box.position + Vector2(32, 43) * u, "ENERGY  +%.1f/s" % P.energy_rate, int(10 * u), Color(1, 0.85, 0.4, 0.65))
	apple(ci, f_box.position + Vector2(16, 20) * u, 1.15 * u)
	var fcol := Color("ff5252") if hungry else Color("c5e1a5")
	text(ci, f_box.position + Vector2(32, 29) * u, "%d" % int(P.food), int(25 * u), fcol)
	var rate_col := Color("a5d6a7") if P.food_rate >= 0.0 else Color("ff8a80")
	text(ci, f_box.position + Vector2(32, 43) * u, "FOOD  %+.2f/s" % P.food_rate, int(10 * u), Color(rate_col, 0.8))
	if hungry:
		ci.draw_rect(f_box.grow(2.0), Color(1, 0.3, 0.3, 0.5 + 0.5 * sin(t * 8.0)), false, 1.5)
	y += 70 * u
	# materials
	divider(ci, x, y, w, "STORES", u)
	y += 8 * u
	var sw := (w - 4 * 4 * u) / 5.0
	for i in MAT_ORDER.size():
		var m: String = MAT_ORDER[i]
		var have := int(P.mats.get(m, 0))
		var sr := Rect2(x + i * (sw + 4 * u), y, sw, 28 * u)
		ci.draw_rect(sr, Color(0.02, 0.03, 0.05))
		ci.draw_line(sr.position, Vector2(sr.end.x, sr.position.y), Color(0, 0, 0, 1), 1.0)
		ci.draw_rect(sr, Color(1, 1, 1, 0.09), false, 1.0)
		mat_icon(ci, sr.position + Vector2(12, 14) * u, u, m)
		text(ci, sr.position + Vector2(24, 20) * u, str(have), int(14 * u), (MATS[m]["color"] as Color).lightened(0.3) if have > 0 else Color(1, 1, 1, 0.3))
	y += 46 * u
	ore_icon(ci, Vector2(x + 8 * u, y - 5 * u), 1.1 * u)
	text(ci, Vector2(x + 22 * u, y), "Ore waiting: %d" % P.ore.size(), int(13 * u), Color(1, 1, 1, 0.85))
	text(ci, Vector2(x + w * 0.5 + 8 * u, y), "Power: %d" % power(P), int(13 * u), Color(0.75, 0.85, 1.0, 0.9))
	y += 12 * u
	# health and shield
	var hpf := P.hp_frac()
	bar(ci, Rect2(x, y, w, 16 * u), hpf, hp_col(hpf))
	ctext(ci, Vector2(x + w / 2.0, y + 13 * u), "HULL  %d / %d" % [int(P.hp), int(P.max_hp)], int(12 * u), Color(0, 0, 0, 0.7))
	ctext(ci, Vector2(x + w / 2.0, y + 12 * u), "HULL  %d / %d" % [int(P.hp), int(P.max_hp)], int(12 * u), Color.WHITE)
	y += 20 * u
	var sm := shield_max(P)
	if sm > 0.0:
		bar(ci, Rect2(x, y, w, 7 * u), P.shield_hp / sm, Color("4fc3f7"))
		text(ci, Vector2(x + w - 120 * u, y + 19 * u), "Shield %d/%d" % [int(P.shield_hp), int(sm)], int(11 * u), Color("80d8ff"), HORIZONTAL_ALIGNMENT_RIGHT, 120 * u)
	y += 10 * u
	if ctl and P.hp < P.max_hp - 1.0:
		var rc := repair_cost(P)
		var on := P.energy >= 10.0 * REPAIR_COST and can_repair_now(P)
		button(ci, Rect2(x, y, 196 * u, 26 * u), "REPAIR (%s)   %d energy" % [key_name("repair"), rc], "repair", null, on, Color("66bb6a"), int(13 * u))
		if not can_repair_now(P):
			text(ci, Vector2(x + 204 * u, y + 18 * u), "under fire!", int(12 * u), Color("ff8a80"))
		elif P.energy < rc:
			text(ci, Vector2(x + 204 * u, y + 18 * u), "(partial)", int(12 * u), Color(1, 1, 1, 0.55))
		y += 44 * u
	else:
		y += 14 * u
	# crew: one badge per job with a little alien head, how many, and how many fit
	divider(ci, x, y, w, "CREW", u)
	y += 8 * u
	var roles := [["pilot", "Pilots"], ["grinder", "Grinders"], ["farmer", "Farmers"], ["engineer", "Engineers"], ["explorer", "Explorers"]]
	var bw := (w - 4 * 4 * u) / 5.0
	var no_job := 0
	for i in roles.size():
		var role: String = roles[i][0]
		var n := count_w(P, role)
		var cap := capacity(P, role)
		var rc2: Color = ROLE_SUIT[role]
		var br := Rect2(x + i * (bw + 4 * u), y, bw, 40 * u)
		ci.draw_rect(br, rc2.darkened(0.72))
		ci.draw_rect(Rect2(br.position, Vector2(br.size.x, 2 * u)), rc2)
		ci.draw_rect(br, Color(rc2, 0.45), false, 1.0)
		var hc := br.position + Vector2(13, 17) * u
		Prim.disc(ci, hc, 8 * u, Color("8bc34a").lerp(P.color, 0.35))
		Prim.disc(ci, hc + Vector2(-3, -1) * u, 2.2 * u, Color.WHITE)
		Prim.disc(ci, hc + Vector2(3, -1) * u, 2.2 * u, Color.WHITE)
		Prim.disc(ci, hc + Vector2(-3, -1) * u, 1.1 * u, Color.BLACK)
		Prim.disc(ci, hc + Vector2(3, -1) * u, 1.1 * u, Color.BLACK)
		ci.draw_line(hc + Vector2(-4, -7) * u, hc + Vector2(-6, -11) * u, Color("8bc34a"), 1.2 * u)
		ci.draw_line(hc + Vector2(4, -7) * u, hc + Vector2(6, -11) * u, Color("8bc34a"), 1.2 * u)
		ci.draw_rect(Rect2(hc + Vector2(-8, -8) * u, Vector2(16, 4) * u), rc2.lightened(0.1))
		text(ci, br.position + Vector2(26, 22) * u, "%d/%d" % [n, cap], int(13 * u), Color.WHITE if n > 0 else Color(1, 1, 1, 0.5))
		text(ci, br.position + Vector2(4, 36) * u, roles[i][1], int(9 * u), rc2.lightened(0.35))
		no_job += n - staffed(P, role)
	y += 62 * u
	if hungry:
		var a := 0.6 + 0.4 * sin(t * 8.0)
		text(ci, Vector2(x, y), "STARVING! Workers are slow. Hire Farmers!", int(13 * u), Color(1, 0.35, 0.3, a))
		y += 18 * u
	elif no_job > 0:
		text(ci, Vector2(x, y), "%d worker(s) have no building to work in" % no_job, int(13 * u), Color("ffab91"))
		y += 18 * u
	elif P.food_rate < 0.0:
		text(ci, Vector2(x, y), "Food is going down. Get more Farmers.", int(13 * u), Color("ffcc80"))
		y += 18 * u
	var tnames: Array = []
	for id in P.tech:
		tnames.append(TECH[id]["name"])
	var tline := "Rare tech: " + (", ".join(PackedStringArray(tnames)) if not tnames.is_empty() else "none yet (send Explorers to satellites!)")
	ci.draw_multiline_string(font, Vector2(x, y), tline, HORIZONTAL_ALIGNMENT_LEFT, w, int(12 * u), 2, Color("80d8ff"))


## An engraved section line with a small label, like the markings on a control panel.
func divider(ci: CanvasItem, x: float, y: float, w: float, label: String, u: float) -> void:
	var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(9 * u)).x
	text(ci, Vector2(x, y - 4 * u), label, int(9 * u), Color(1, 0.8, 0.45, 0.7))
	ci.draw_line(Vector2(x + lw + 8 * u, y - 7 * u), Vector2(x + w, y - 7 * u), Color(0, 0, 0, 0.8), 1.0)
	ci.draw_line(Vector2(x + lw + 8 * u, y - 6 * u), Vector2(x + w, y - 6 * u), Color(1, 1, 1, 0.1), 1.0)


## A tiny shaded ball in a planet's color.
func sphere_icon(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	Prim.disc(ci, c, r + 1.5, Color(0, 0, 0, 0.6))
	Prim.disc(ci, c, r, col.darkened(0.45))
	Prim.disc(ci, c - Vector2(r, r) * 0.15, r * 0.82, col.darkened(0.1))
	Prim.disc(ci, c - Vector2(r, r) * 0.3, r * 0.5, col.lightened(0.2))
	Prim.disc(ci, c - Vector2(r, r) * 0.42, r * 0.18, Color(1, 1, 1, 0.8))


func draw_top_center(ci: CanvasItem, size: Vector2, u: float) -> void:
	var mins := int(match_t) / 60
	var secs := int(match_t) % 60
	var mx := size.x / 2.0
	var shopping := shop_open and can_control()
	if shopping:
		mx = (354 * u + shop_rect(size, u).position.x) / 2.0
	var tr := Rect2(mx - 120 * u, 6 * u, 240 * u, 66 * u)
	panel(ci, tr, 1.0)
	var lr := Rect2(tr.position + Vector2(52, 10) * u, Vector2(136, 34) * u)
	lcd_box(ci, lr, u)
	var tcol := Color("80deea") if match_t > 60 else Color("ff8a80")
	ctext(ci, Vector2(mx, lr.position.y + 28 * u), "%d:%02d" % [mins, secs], int(26 * u), tcol)
	text(ci, tr.position + Vector2(14, 31) * u, "TIME", int(9 * u), Color(1, 0.8, 0.45, 0.7))
	var alive_n := alive_planets().size()
	for i in planets.size():   # one light per planet still alive
		var lp := Vector2(mx - (planets.size() - 1) * 7.0 * u + i * 14.0 * u, tr.end.y - 14 * u)
		var lit: bool = (planets[i] as Planet).alive
		Prim.disc(ci, lp, 4.5 * u, Color(0, 0, 0))
		Prim.disc(ci, lp, 3.5 * u, (planets[i] as Planet).color if lit else Color(0.2, 0.2, 0.22))
		if lit:
			Prim.disc(ci, lp - Vector2(1, 1) * u, 1.3 * u, Color(1, 1, 1, 0.7))
	text(ci, Vector2(tr.end.x - 46 * u, tr.position.y + 31 * u), "%d/%d" % [alive_n, planets.size()], int(12 * u), Color(1, 1, 1, 0.75))
	var y := 88 * u
	# getting started: what to click, until a pilot and a grinder do it for you
	if opt_hints and me != null and me.alive and state == "playing" and (count_w(me, "pilot") == 0 or count_w(me, "grinder") == 0):
		var step := ""
		var need_p := count_w(me, "pilot") == 0
		var need_g := count_w(me, "grinder") == 0
		if me.ore.is_empty() and carried.is_empty() and me.energy < 45.0:
			step = "STEP 1:  Click floating rocks inside the dashed circle (3 clicks break off a chunk of ore)"
		elif not me.ore.is_empty() and me.energy < 45.0:
			step = "STEP 2:  Click your Grinder Mill to grind ore into energy (4 clicks per ore)"
		else:
			step = "STEP 3:  Open the SHOP and hire a %s so this happens by itself" % ("Pilot" if need_p else "Grinder")
			if need_p and need_g:
				step = "STEP 3:  Open the SHOP and hire a Pilot and a Grinder so this happens by itself"
		if shopping:
			step = "Not enough energy yet: mine rocks and grind ore" if me.energy < 45.0 else "STEP 3:  Hire a Pilot and a Grinder"
		var w := font.get_string_size(step, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x + 30 * u
		var pulse := 0.75 + 0.25 * sin(t * 4.0)
		var sr := Rect2(mx - w / 2.0, y - 18 * u, w, 26 * u)
		ci.draw_rect(Rect2(sr.position + Vector2(3, 4), sr.size), Color(0, 0, 0, 0.5))
		ci.draw_rect(sr, Color(0.04, 0.1, 0.06))
		ci.draw_rect(Rect2(sr.position, Vector2(4 * u, sr.size.y)), Color(0.5, 1.0, 0.6, pulse))
		ci.draw_rect(sr, Color(0.5, 1.0, 0.6, 0.5 * pulse), false, 1.5)
		ctext(ci, Vector2(mx, y), step, int(15 * u), Color(0.75, 1.0, 0.8, pulse))
		y += 32 * u
	for f in feed:
		var fc: Color = f["col"]
		ctext(ci, Vector2(mx, y), f["text"], int(15 * u), Color(fc, minf(1.0, float(f["t"]))))
		y += 20 * u
	if toast_t > 0.0:
		var a := minf(1.0, toast_t * 1.5)
		var w := font.get_string_size(toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * u)).x + 40 * u
		var ty := size.y * 0.27
		var room := shop_rect(size, u).position.x - 380 * u
		if shopping and w > room:
			# too long to fit beside the shop: wrap it
			var th := font.get_multiline_string_size(toast_text, HORIZONTAL_ALIGNMENT_CENTER, room - 20 * u, int(16 * u)).y
			var wr := Rect2(mx - room / 2.0, ty - 24 * u, room, th + 14 * u)
			ci.draw_rect(Rect2(wr.position + Vector2(3, 4), wr.size), Color(0, 0, 0, 0.5 * a))
			ci.draw_rect(wr, Color(0.05, 0.06, 0.1, a))
			ci.draw_rect(wr, Color(toast_col, 0.6 * a), false, 1.5)
			ci.draw_rect(Rect2(wr.position, Vector2(wr.size.x, 3 * u)), Color(toast_col, a))
			ci.draw_multiline_string(font, Vector2(mx - room / 2.0 + 10 * u, ty - 2 * u), toast_text, HORIZONTAL_ALIGNMENT_CENTER, room - 20 * u, int(16 * u), -1, Color(toast_col, a))
			return
		ci.draw_rect(Rect2(mx - w / 2.0 + 3, ty - 21 * u, w, 34 * u), Color(0, 0, 0, 0.5 * a))
		ci.draw_rect(Rect2(mx - w / 2.0, ty - 24 * u, w, 34 * u), Color(0.05, 0.06, 0.1, a))
		ci.draw_rect(Rect2(mx - w / 2.0, ty - 24 * u, w, 34 * u), Color(toast_col, 0.6 * a), false, 1.5)
		ci.draw_rect(Rect2(mx - w / 2.0, ty - 24 * u, w, 3 * u), Color(toast_col, a))
		ctext(ci, Vector2(mx, ty), toast_text, int(18 * u), Color(toast_col, a))


func draw_minimap(ci: CanvasItem, size: Vector2, u: float, ctl: bool) -> void:
	var mr := 82.0 * u
	var mc := Vector2(size.x - mr - 16 * u, 16 * u + mr)
	# radar housing: metal bezel with tick marks and screws, a dark screen and a sweeping beam
	cached_ui(ci, "r%s|%.2f" % [mc, mr], build_radar.bind(mc, mr, u))
	var sa := fposmod(t * 1.2, TAU)
	var wedge := PackedVector2Array([mc])
	var wcols := PackedColorArray([Color(0.3, 1.0, 0.7, 0.22)])
	for k in 9:
		var wa := sa - k * 0.09
		wedge.append(mc + Vector2.from_angle(wa) * mr)
		wcols.append(Color(0.3, 1.0, 0.7, 0.2 * (1.0 - k / 8.0)))
	ci.draw_polygon(wedge, wcols)
	ci.draw_line(mc, mc + Vector2.from_angle(sa) * mr, Color(0.5, 1.0, 0.8, 0.6), 1.5, true)
	ui_buttons.append({"r": Rect2(mc - Vector2(mr, mr), Vector2(mr, mr) * 2.0), "id": "block", "arg": null, "on": false})
	var msc := mr / field_r()
	var rot := -cam.rotation
	Prim.disc(ci, mc, SUN_R * msc + 2.0, Color("ffb300"))
	for i in n_lanes:
		ci.draw_arc(mc, lane_r(i) * msc, 0, TAU, 64, Color(1, 1, 1, 0.1), 1.0, true)
	for s in sats:
		if not s.explored:
			var mp: Vector2 = mc + s.pos.rotated(rot) * msc
			var hot := ctl and mp.distance_to(mouse) < 7 * u
			Prim.disc(ci, mp, (4.0 if hot or s.uid == sat_sel else 2.4) * u, Color(1.0, 0.85, 0.3) if hot or s.uid == sat_sel else EXPLORE_MODES[s.mode]["col"])
			if ctl:   # click a satellite on the map to explore it
				ui_buttons.append({"r": Rect2(mp - Vector2(7, 7) * u, Vector2(14, 14) * u), "id": "sat", "arg": s.uid, "on": true})
	if me != null and me.alive:
		ci.draw_arc(mc + me.pos.rotated(rot) * msc, attack_range(me) * msc, 0, TAU, 32, Color(1, 0.4, 0.4, 0.3), 1.0, true)
	if cam_off != Vector2.ZERO:   # where you are looking
		ci.draw_arc(mc + view_c.rotated(rot) * msc, 5 * u, 0, TAU, 16, Color(1, 1, 1, 0.9), 1.5, true)
	for o in planets:
		if not o.alive:
			continue
		var pp: Vector2 = mc + o.pos.rotated(rot) * msc
		Prim.disc(ci, pp, (5.0 if o == watch else 3.5) * u, o.color)
		if o == watch:
			ci.draw_arc(pp, 8.0 * u, 0, TAU, 16, Color.WHITE, 1.5, true)
		if me != null and me.target == o:
			ci.draw_arc(pp, 8.0 * u, 0, TAU, 16, Color(1, 0.3, 0.3), 1.5, true)
	if shop_open and ctl:
		return
	# list of every planet (click one to target it)
	var y := mc.y + mr + 16 * u
	var rx := size.x - 214 * u
	panel(ci, Rect2(rx, y, 200 * u, planets.size() * 22 * u + 10 * u))
	y += 18 * u
	for o in planets:
		var row := Rect2(rx + 2 * u, y - 15 * u, 196 * u, 21 * u)
		if ctl and o != me and o.alive:
			if row.has_point(mouse):
				ci.draw_rect(row, Color(1, 1, 1, 0.08))
			ui_buttons.append({"r": row, "id": "target", "arg": o.id, "on": true})
		var a := 1.0 if o.alive else 0.35
		Prim.disc(ci, Vector2(rx + 14 * u, y - 5 * u), 6 * u, Color(o.color, a))
		# other players show their own name (the dot is their planet's color), cut short to fit beside the bar
		var nm: String = o.name + (" (you)" if o == me else "")
		if o.control == "remote" and o.player != "":
			nm = o.player
			while nm.length() > 3 and font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u)).x > 80 * u:
				nm = nm.trim_suffix("…").left(-1) + "…"
		if me != null and me.target == o:
			nm += " *"
		text(ci, Vector2(rx + 26 * u, y), nm, int(13 * u), Color(1, 1, 1, a))
		if o.alive:
			bar(ci, Rect2(rx + 118 * u, y - 10 * u, 72 * u, 7 * u), o.hp_frac(), hp_col(o.hp_frac()))
		else:
			text(ci, Vector2(rx + 118 * u, y), "destroyed", int(12 * u), Color(1, 0.5, 0.5, 0.6))
		y += 22 * u
	draw_trips(ci, rx, y + 6 * u, u)


func draw_lane_panel(ci: CanvasItem, size: Vector2, u: float) -> void:
	var r := Rect2(14 * u, size.y - 106 * u, 300 * u, 92 * u)
	draw_boost_bar(ci, Rect2(r.position.x, r.position.y - 42 * u, r.size.x, 36 * u), u)
	panel(ci, r)
	var title := "ORBIT LANE %d of %d" % [me.lane + 1, n_lanes]
	if me.moving():
		title = "Moving to lane %d..." % (me.target_lane + 1)
	text(ci, r.position + Vector2(12, 24) * u, title, int(16 * u), Color("ffcc80"))
	text(ci, r.position + Vector2(168, 24) * u, "%d energy a move" % int(LANE_MOVE_COST), int(11 * u), Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_RIGHT, 120 * u)
	var can := not me.moving() and me.energy >= LANE_MOVE_COST
	var b1 := Rect2(r.position + Vector2(10, 36) * u, Vector2(136, 44) * u)
	var b2 := Rect2(r.position + Vector2(154, 36) * u, Vector2(136, 44) * u)
	var out_ok := can and me.lane < n_lanes - 1
	var in_ok := can and me.lane > 0
	button(ci, b1, "", "lane_out", null, out_ok, Color("ffa726"))
	button(ci, b2, "", "lane_in", null, in_ok, Color("ffa726"))
	arrow_icon(ci, b1.position + Vector2(24, 22) * u, 1.1 * u, true, Color(1, 1, 1, 1.0 if out_ok else 0.35))
	text(ci, b1.position + Vector2(44, 28) * u, "OUT  (%s)" % key_name("lane_out"), int(15 * u), Color(1, 1, 1, 1.0 if out_ok else 0.4))
	arrow_icon(ci, b2.position + Vector2(24, 22) * u, 1.1 * u, false, Color(1, 1, 1, 1.0 if in_ok else 0.35))
	text(ci, b2.position + Vector2(44, 28) * u, "IN  (%s)" % key_name("lane_in"), int(15 * u), Color(1, 1, 1, 1.0 if in_ok else 0.4))


## The strip over the lane panel: how to boost, and how far it is charged.
func draw_boost_bar(ci: CanvasItem, r: Rect2, u: float) -> void:
	panel(ci, r)
	var can := me.energy >= BOOST_COST
	var mid := r.get_center()
	var half := r.size.x / 2.0 - 8 * u
	var f := clampf(boost_hold / BOOST_HOLD, -1.0, 1.0)
	var label := "Boost: hold 2 s, %d energy" % int(BOOST_COST)
	if me.boost_t > 0.0:
		f = me.boost_dir * me.boost_t / BOOST_TIME
		label = "BOOSTING!"
	elif f != 0.0:
		label = "Charging..." if can else "Not enough energy"
	# fills from the middle toward the side you are going
	ci.draw_rect(Rect2(minf(mid.x, mid.x + half * f), r.position.y + 6 * u, half * absf(f), r.size.y - 12 * u), Color(0.25, 0.65, 1.0, 0.6) if can or me.boost_t > 0.0 else Color(1.0, 0.35, 0.3, 0.45))
	text(ci, Vector2(r.position.x + 14 * u, mid.y + 5 * u), "< %s" % key_name("boost_left"), int(15 * u), Color("80d8ff"))
	text(ci, Vector2(r.end.x - 74 * u, mid.y + 5 * u), "%s >" % key_name("boost_right"), int(15 * u), Color("80d8ff"), HORIZONTAL_ALIGNMENT_RIGHT, 60 * u)
	ctext(ci, mid + Vector2(0, 5 * u), label, int(13 * u), Color(1, 1, 1, 0.9 if can or me.boost_t > 0.0 else 0.45))


func draw_target_panel(ci: CanvasItem, size: Vector2, u: float) -> void:
	var tw := 460 * u
	var r := Rect2(size.x / 2.0 - tw / 2.0, size.y - 106 * u, tw, 92 * u)
	panel(ci, r)
	var x := r.position.x + 14 * u
	if me.target == null:
		text(ci, Vector2(x, r.position.y + 26 * u), "NO TARGET", int(17 * u), Color(1, 1, 1, 0.8))
		text(ci, Vector2(x, r.position.y + 48 * u), "Click an enemy planet (or its arrow) to target it.  %s: next in range" % key_name("target"), int(12 * u), Color(1, 1, 1, 0.6))
		if me.in_range.is_empty():
			text(ci, Vector2(x, r.position.y + 76 * u), "Nobody is in range right now. Keep building!", int(13 * u), Color(0.75, 0.85, 1.0, 0.8))
		else:
			text(ci, Vector2(x, r.position.y + 78 * u), "In range:", int(13 * u), Color("ff8a80"))
			var bx := x + 70 * u
			for o in me.in_range:
				if bx > r.end.x - 90 * u:
					break
				button(ci, Rect2(bx, r.position.y + 58 * u, 84 * u, 26 * u), o.name, "target", o.id, true, o.color, int(13 * u))
				bx += 90 * u
		return
	var o: Planet = me.target
	Prim.disc(ci, Vector2(x + 8 * u, r.position.y + 20 * u), 8 * u, o.color)
	text(ci, Vector2(x + 22 * u, r.position.y + 27 * u), "TARGET: %s" % o.name, int(17 * u), o.color.lightened(0.35))
	bar(ci, Rect2(x, r.position.y + 36 * u, 270 * u, 10 * u), o.hp_frac(), hp_col(o.hp_frac()))
	var d := me.pos.distance_to(o.pos)
	var status := ""
	var scol := Color.WHITE
	var cannons := count_b(me, "cannon")
	if cannons == 0:
		status = "You have no Laser Cannons (Shop > Defense)"
		scol = Color("ff8a80")
	elif d > attack_range(me):
		status = "Out of range  (%.1fk away, you reach %.1fk)" % [d / 1000.0, attack_range(me) / 1000.0]
		scol = Color("ffcc80")
	else:
		status = "In range. Your %s can hit it." % ("cannon" if cannons == 1 else "%d cannons" % cannons)
		scol = Color("a5d6a7")
	ci.draw_multiline_string(font, Vector2(x, r.position.y + 64 * u), status, HORIZONTAL_ALIGNMENT_LEFT, 285 * u, int(12 * u), 1, scol)
	text(ci, Vector2(x, r.position.y + 84 * u), "Each shot costs %d energy.  Its health: %d / %d" % [int(SHOT_COST), int(o.hp), int(o.max_hp)], int(11 * u), Color(1, 1, 1, 0.5))
	var br := Rect2(r.end.x - 150 * u, r.position.y + 14 * u, 138 * u, 64 * u)
	if me.firing:
		var pulse := 0.5 + 0.5 * sin(t * 8.0)
		button(ci, br, "STOP (%s)" % key_name("fire"), "attack", null, true, Color(1.0, 0.3 + 0.2 * pulse, 0.3), int(18 * u))
	else:
		button(ci, br, "ATTACK (%s)" % key_name("fire"), "attack", null, cannons > 0, Color("ef5350"), int(18 * u))


## The dark read-out box used for numbers (looks like a little LCD sunk into the panel).
func lcd_box(ci: CanvasItem, r: Rect2, u: float) -> void:
	cached_ui(ci, "l%s" % r, build_lcd.bind(r))


func build_lcd(r: Rect2) -> void:
	mb_rect(r.grow(2.0), Color(0.32, 0.35, 0.4))
	mb_rect(r.grow(1.0), Color(0.0, 0.0, 0.0))
	mb_rect(r, Color(0.06, 0.05, 0.02))
	var y := r.position.y + 2.0
	while y < r.end.y:   # scan lines
		mb_hline(r.position.x, r.end.x, y, 1.0, Color(0, 0, 0, 0.35))
		y += 3.0
	mb_hline(r.position.x, r.end.x, r.position.y + 1.0, 2.0, Color(0, 0, 0, 0.9))


func draw_results(ci: CanvasItem, size: Vector2, u: float) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.08, 0.85))
	var ranked := planets.duplicate()
	ranked.sort_custom(func(a, b):
		if a.alive != b.alive:
			return a.alive
		if not a.alive:
			return a.death_order > b.death_order
		return power(a) > power(b))
	var w: Planet = ranked[0]
	var mx := size.x / 2.0
	var head := "%s WINS!" % w.name
	if w == me:
		head = "YOU WIN!"
	ctext(ci, Vector2(mx, 110 * u), head, int(56 * u), w.color.lightened(0.2))
	var why := "Last planet standing" if alive_planets().size() <= 1 else "Time is up: highest Power wins"
	ctext(ci, Vector2(mx, 148 * u), why, int(17 * u), Color(1, 1, 1, 0.65))
	var y := 200 * u
	for i in ranked.size():
		var p: Planet = ranked[i]
		Prim.disc(ci, Vector2(mx - 300 * u, y - 8 * u), 12 * u, p.color)
		text(ci, Vector2(mx - 276 * u, y), "%d.  %s%s" % [i + 1, p.name, " (you)" if p == me else (" · " + p.player if p.player != "" else "")], int(22 * u), Color.WHITE)
		var info := "destroyed by %s" % p.killed_by
		if p.alive:
			info = "Power %d   Kills %d   Tech %d" % [power(p), p.kills, p.tech.size()]
		text(ci, Vector2(mx + 20 * u, y), info, int(17 * u), Color(1, 1, 1, 0.75) if p.alive else Color(1, 0.6, 0.6, 0.7))
		y += 38 * u
	if net_match:
		button(ci, Rect2(mx - 170 * u, y + 20 * u, 160 * u, 50 * u), "Back to lobby", "to_lobby", null, true, Color("66bb6a"), int(18 * u))
	else:
		button(ci, Rect2(mx - 170 * u, y + 20 * u, 160 * u, 50 * u), "Play again", "play", null, true, Color("66bb6a"), int(18 * u))
	button(ci, Rect2(mx + 10 * u, y + 20 * u, 160 * u, 50 * u), "Main menu", "menu", null, true, Color("5c6bc0"), int(18 * u))




func build_radar(mc: Vector2, mr: float, u: float) -> void:
	mb_disc(mc + Vector2(3, 4), mr + 12 * u, Color(0, 0, 0, 0.45))
	mb_disc(mc, mr + 12 * u, Color(0.12, 0.13, 0.16))
	mb_disc(mc, mr + 11 * u, Color(0.22, 0.24, 0.29))
	for k in 36:
		var ta := k * TAU / 36.0
		mb_line(mc + Vector2.from_angle(ta) * (mr + 3 * u), mc + Vector2.from_angle(ta) * (mr + (8.0 if k % 3 == 0 else 5.5) * u), 1.0, Color(0.6, 0.65, 0.72, 0.8 if k % 3 == 0 else 0.4))
	for k in 24:   # lit edge of the bezel
		var a0 := PI * 1.05 + k * PI * 0.55 / 24.0
		mb_line(mc + Vector2.from_angle(a0) * (mr + 10.5 * u), mc + Vector2.from_angle(a0 + PI * 0.55 / 24.0) * (mr + 10.5 * u), 1.5, Color(1, 1, 1, 0.25))
	for k in 4:
		var sp := mc + Vector2.from_angle(PI / 4.0 + k * PI / 2.0) * (mr + 8.5 * u)
		mb_disc(sp, 2.6 * u, Color(0.06, 0.07, 0.09))
		mb_disc(sp - Vector2(0.4, 0.4), 2.0 * u, Color(0.6, 0.64, 0.7))
	mb_disc(mc, mr + 2 * u, Color(0, 0, 0))
	mb_disc(mc, mr, Color(0.02, 0.05, 0.06))
	for k in 3:
		var rr := mr * (k + 1) / 3.0
		for j in 64:
			mb_line(mc + Vector2.from_angle(j * TAU / 64.0) * rr, mc + Vector2.from_angle((j + 1) * TAU / 64.0) * rr, 1.0, Color(0.3, 0.9, 0.7, 0.08))
	mb_line(mc - Vector2(mr, 0), mc + Vector2(mr, 0), 1.0, Color(0.3, 0.9, 0.7, 0.08))
	mb_line(mc - Vector2(0, mr), mc + Vector2(0, mr), 1.0, Color(0.3, 0.9, 0.7, 0.08))


## Under the planet list: what each of your Explorers is doing right now.
func draw_trips(ci: CanvasItem, rx: float, y: float, u: float) -> void:
	if me == null or not me.alive:
		return
	var out: Array = me.workers.filter(func(w): return w.role == "explorer" and w.ship != null and w.ship.state != "docked")
	if out.is_empty():
		return
	panel(ci, Rect2(rx, y, 200 * u, (out.size() * 30 + 14) * u))
	y += 21 * u
	for w in out:
		var s: Ship = w.ship
		var md: Dictionary = EXPLORE_MODES[s.mode]
		var col: Color = md["col"]
		var fly_t := s.pos.distance_to(me.pos) / explorer_speed(me)
		var what := "flying home  " + mmss(fly_t)
		var full := 0.0 if s.haul.is_empty() else 1.0
		if s.state == "explore" and s.target != null:
			what = "flying there  " + mmss(s.pos.distance_to(s.target.pos) / explorer_speed(me))
		elif s.state == "salvage":
			what = "searching  " + mmss(s.t)
			full = 1.0 - s.t / float(md["time"])
		text(ci, Vector2(rx + 12 * u, y), md["name"], int(12 * u), col.lightened(0.25))
		text(ci, Vector2(rx + 72 * u, y), what, int(12 * u), Color(1, 1, 1, 0.85))
		bar(ci, Rect2(rx + 12 * u, y + 5 * u, 176 * u, 6 * u), full, col)
		y += 30 * u


## The window that opens when you click a satellite: how hard it is, what can be inside, and a SEND button.
func draw_explore_window(ci: CanvasItem, size: Vector2, u: float) -> void:
	var s := sel_sat()
	if s == null:
		sat_sel = 0
		return
	var md: Dictionary = EXPLORE_MODES[s.mode]
	var col: Color = md["col"]
	var r := Rect2(size.x / 2.0 - 200 * u, size.y * 0.5 - 140 * u, 400 * u, 282 * u)
	ui_buttons.append({"r": r, "id": "block", "arg": null, "on": false})
	panel(ci, r, 0.97)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), col)
	var x := r.position.x + 20 * u
	var y := r.position.y
	var w := r.size.x - 40 * u
	text(ci, Vector2(x, y + 34 * u), "%s SATELLITE" % str(md["name"]).to_upper(), int(20 * u), col.lightened(0.25))
	for k in 3:   # one to three lit dots
		Prim.disc(ci, Vector2(x + (6 + k * 17) * u, y + 51 * u), 5 * u, col if k <= s.mode else Color(1, 1, 1, 0.12))
	text(ci, Vector2(x + 58 * u, y + 56 * u), "%.1fk away" % (me.pos.distance_to(s.pos) / 1000.0), int(13 * u), Color(1, 1, 1, 0.7))
	button(ci, Rect2(r.end.x - 116 * u, y + 14 * u, 30 * u, 28 * u), "<", "sat_step", -1, true, Color("78909c"), int(15 * u))
	button(ci, Rect2(r.end.x - 82 * u, y + 14 * u, 30 * u, 28 * u), ">", "sat_step", 1, true, Color("78909c"), int(15 * u))
	button(ci, Rect2(r.end.x - 44 * u, y + 14 * u, 30 * u, 28 * u), "X", "sat_close", null, true, Color("ef5350"), int(15 * u))
	text(ci, Vector2(x, y + 84 * u), "Search takes %s.  Back in about %s." % [mmss(md["time"]), mmss(explore_time(me, s))], int(14 * u), Color.WHITE)
	divider(ci, x, y + 104 * u, w, "WHAT'S INSIDE", u)
	bolt(ci, Vector2(x + 7 * u, y + 125 * u), 0.9 * u, Color("ffd54f"))
	text(ci, Vector2(x + 22 * u, y + 130 * u), "%d-%d energy" % [md["energy"][0], md["energy"][1]], int(14 * u), Color("ffe082"))
	var tc := int(round(float(md["tech"]) * 100.0))
	text(ci, Vector2(x + 180 * u, y + 130 * u), "%d%% chance of rare tech" % tc if tc > 0 else "No rare tech", int(14 * u), Color("80d8ff") if tc > 0 else Color(1, 1, 1, 0.4))
	var n := 0
	for m in MAT_ORDER:
		if md["mats"].has(m):
			var mp := Vector2(x + (8 + n * 72) * u, y + 160 * u)
			mat_icon(ci, mp + Vector2(0, -5 * u), u, m)
			text(ci, mp + Vector2(15 * u, 0), "%d-%d" % [md["mats"][m][0], md["mats"][m][1]], int(14 * u), (MATS[m]["color"] as Color).lightened(0.35))
			n += 1
	# ---- send someone, or say why you can't ----
	var why := explore_block(me, s)
	var br := Rect2(x, r.end.y - 58 * u, w, 40 * u)
	if why == "":
		var home: int = me.workers.filter(func(q): return q.role == "explorer" and q.job != null and q.ship != null and q.ship.state == "docked").size()
		text(ci, Vector2(x, y + 208 * u), "Explorers ready: %d of %d" % [home, count_w(me, "explorer")], int(13 * u), Color("a5d6a7"))
		button(ci, br, "SEND AN EXPLORER", "send", null, true, col, int(17 * u))
		return
	text(ci, Vector2(x, y + 208 * u), why, int(13 * u), Color("ffab91"))
	if s.claimed == null:
		var need := "explorer" if count_b(me, "pad") > 0 and count_w(me, "explorer") < capacity(me, "explorer") else "pad"
		button(ci, br, "Hire an Explorer" if need == "explorer" else "Get a Scout Pad", "sat_shop", need, true, Color("26a69a"), int(16 * u))
