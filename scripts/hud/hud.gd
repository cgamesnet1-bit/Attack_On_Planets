extends CanvasLayer
## Everything on the screen during a match (scenes/hud/hud.tscn): labels, stats, minimap, lanes, target,
## the explore window, pause and results. The shop is its own scene inside this one (shop.gd).
## It is drawn in four layers, back to front: labels, panels, shop, front (see hud_view.gd).

const Game := preload("res://scripts/drawing/draw_world.gd")
const Shop := preload("res://scripts/hud/shop.gd")
const Prim := preload("res://scripts/drawing/prim.gd")
const Planet := preload("res://scripts/entities/planet.gd")
const Ship := preload("res://scripts/entities/ship.gd")

var game: Game = null     # the running game, given by setup()
var hud_tip: String = ""  # the hint at the mouse (found while drawing the labels)
var layer_buttons: Dictionary = {"labels": [], "panels": [], "shop": [], "front": []}   # the buttons each layer drew last

@onready var shop: Shop = $Shop


## Called once by main.gd.
func setup(the_game: Game) -> void:
	game = the_game
	shop.setup(the_game, self)


## Draws one layer and collects its buttons. The labels are drawn every frame, the others a bit less often
## (see views_tick in simulation.gd), so the buttons of a layer that was not drawn are kept.
func draw_layer(role: String, ci: CanvasItem) -> void:
	if game == null or game.state == "menu" or game.planets.is_empty() or game.watch == null:
		return
	game.ui_buttons = []
	match role:
		"labels": draw_labels(ci)
		"panels": draw_panels(ci)
		"shop": shop.draw_all(ci)
		"front": draw_front(ci)
	layer_buttons[role] = game.ui_buttons
	var all: Array = []
	for r in layer_buttons:   # later layers are on top, and get clicks first
		all.append_array(layer_buttons[r])
	game.ui_buttons = all


# =====================================================================
# Drawing
# =====================================================================
## Labels, arrows, satellite tags and floating text. Drawn every frame.
func draw_labels(ci: CanvasItem) -> void:
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	var xf := ci.get_viewport().get_canvas_transform()
	var P: Planet = game.watch
	var ctl := game.can_control() and not game.paused
	var z := game.cam.zoom.x
	var screen := Rect2(Vector2.ZERO, size)

	# ---- labels on planets, arrows to planets off screen ----
	var arrow_labels: Array[Rect2] = []
	for o in game.planets:
		if not o.alive:
			continue
		var sp: Vector2 = xf * o.pos
		var rad := game.PLANET_R * z
		var top_m := 120.0 * u
		var bot_m := 120.0 * u
		var inner := Rect2(Vector2(40 * u, top_m), size - Vector2(80 * u, top_m + bot_m))
		var in_rng: bool = game.me != null and game.me.alive and o != game.me and game.me.in_range.has(o)
		if screen.grow(rad * 0.5).has_point(sp):
			var ly := sp.y - rad - 34.0 * u
			if o == P:
				# the watched planet fills the view and its name is in the stats panel
				pass
			else:
				var tag: String = " · " + o.player if o.control == "remote" and o.player != "" else ""
				if game.me != null and game.me.target == o:
					tag += "  [TARGET]"
				var nw := game.font.get_string_size(o.name + tag, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * u)).x + 20 * u
				var nr := Rect2(sp.x - maxf(nw, 110 * u) / 2.0, ly - 19 * u, maxf(nw, 110 * u), 36 * u)
				ci.draw_rect(Rect2(nr.position + Vector2(2, 3), nr.size), Color(0, 0, 0, 0.45))
				ci.draw_rect(nr, Color(0.05, 0.06, 0.09))
				ci.draw_rect(Rect2(nr.position, Vector2(nr.size.x, 2 * u)), o.color)
				ci.draw_rect(nr, Color(o.color, 0.5), false, 1.0)
				game.ctext(ci, Vector2(sp.x, ly), o.name + tag, int(16 * u), o.color.lightened(0.35))
				game.bar(ci, Rect2(sp.x - 50 * u, ly + 6 * u, 100 * u, 7 * u), o.hp_frac(), game.hp_col(o.hp_frac()))
				if in_rng:
					game.ctext(ci, Vector2(sp.x, ly + 28 * u), "in range", int(12 * u), Color("ff8a80"))
		elif o != P or game.cam_off != Vector2.ZERO:
			var mid := inner.get_center()
			var dir := (sp - mid).normalized()
			var half := inner.size * 0.5
			var edge: Vector2 = mid + dir * minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
			var col: Color = o.color
			var tri := PackedVector2Array([edge + dir * 15 * u, edge + dir.rotated(2.4) * 12 * u, edge + dir.rotated(-2.4) * 12 * u])
			if in_rng:
				Prim.disc(ci, edge, 18 * u, Color(1, 0.3, 0.3, 0.25 + 0.15 * sin(game.t * 6.0)))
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
			game.ctext(ci, lp, "Your planet" if o == game.me else "%s %.1fk" % [o.name, dist / 1000.0], int(13 * u), col.lightened(0.3))
			if ctl:
				game.ui_buttons.append({"r": Rect2(edge - Vector2(30, 22) * u, Vector2(60, 44) * u), "id": "center" if o == game.me else "target", "arg": o.id, "on": true})

	# satellite markers and hover tooltips
	var tip := ""
	for s in game.sats:
		if s.explored:
			continue
		var sp: Vector2 = xf * s.pos
		if not screen.has_point(sp):
			continue
		var mk := sp + Vector2(0, -minf(150.0 * z, 120.0 * u) - 14 * u)
		var mine: bool = s.claimed != null and s.claimed.owner == game.me
		var md: Dictionary = game.EXPLORE_MODES[s.mode]
		var tag := Rect2(mk.x - 27 * u, mk.y - 9 * u, 54 * u, 18 * u)   # a tag in the color of its difficulty
		ci.draw_rect(tag, Color((md["col"] as Color).darkened(0.45), 0.92))
		ci.draw_rect(tag, md["col"] if s.claimed == null else s.claimed.owner.color, false, 1.5 if s.claimed == null else 3.0)
		game.ctext(ci, mk + Vector2(0, 5 * u), str(md["name"]).to_upper(), int(12 * u), Color.WHITE)
		if ctl:
			game.ui_buttons.append({"r": tag.grow(3 * u), "id": "sat", "arg": s.uid, "on": true})
		if s.uid == game.sat_sel:
			ci.draw_rect(tag.grow(4 * u), Color(1.0, 0.85, 0.3), false, 2.5)
		if s.claimed != null and s.claimed.state == "salvage":   # how far the search is
			game.bar(ci, Rect2(mk.x - 27 * u, mk.y - 20 * u, 54 * u, 7 * u), 1.0 - s.claimed.t / float(md["time"]), md["col"])
		if sp.distance_to(game.mouse) < maxf(90.0 * z, 30.0 * u) and game.me != null and game.me.alive:
			if mine:
				tip = "%s satellite\n" % md["name"] + "Your Explorer is " + ("searching it" if s.claimed.state == "salvage" else "flying there")
			elif s.claimed != null:
				tip = "%s satellite\n" % md["name"] + "%s is already exploring it" % s.claimed.owner.name
			else:
				tip = "%s satellite\n" % md["name"] + "Click to send an Explorer"

	# floating text over planets
	for o in game.planets:
		if not o.alive:
			continue
		var sp: Vector2 = xf * o.pos
		if not screen.has_point(sp):
			continue
		var i := 0
		for f in o.floaters:
			var life: float = float(f["t"]) / 1.8
			var fp := sp + Vector2(float(f["x"]) * u, -game.PLANET_R * z * 0.5 - (1.0 - life) * 70 * u - i * 4 * u)
			var fc: Color = f["col"]
			game.ctext(ci, fp, f["text"], int(18 * u), Color(fc, minf(1.0, life * 2.0)))
			i += 1

	hud_tip = tip


## The panels that are always there.
func draw_panels(ci: CanvasItem) -> void:
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	var P: Planet = game.watch
	var ctl := game.can_control() and not game.paused
	draw_stats_panel(ci, P, u, ctl)
	draw_top_center(ci, size, u)
	if game.cam_off.length() > game.PLANET_R and game.state == "playing" and not game.paused:
		game.button(ci, Rect2(size.x / 2.0 - 120 * u, 80 * u, 240 * u, 30 * u), "Back to %s (%s)" % ["your planet" if P == game.me else P.name, game.key_name("center")], "center", null, true, Color("4fc3f7"), int(14 * u))
	if not (game.shop_open and ctl and shop.shop_rect(size, u).position.y < 190 * u):
		draw_minimap(ci, size, u, ctl)
	if ctl:
		draw_lane_panel(ci, size, u)
		draw_target_panel(ci, size, u)
	elif game.me == null and game.state == "playing":
		game.ctext(ci, Vector2(size.x / 2.0, size.y - 24 * u), "Watching the bots play. Scroll to zoom, hold the middle mouse button to look around. ESC to pause.", int(15 * u), Color(1, 1, 1, 0.6))


## What goes over everything else: the explore window, the hint at the mouse, and the pause and results screens.
func draw_front(ci: CanvasItem) -> void:
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	var screen := Rect2(Vector2.ZERO, size)
	var tip := hud_tip
	if game.can_control() and not game.paused:
		draw_explore_window(ci, size, u)
	if game.collapsing and game.state == "playing" and not game.paused:
		draw_collapse_warning(ci, size, u)
	if tip != "":
		var lines := tip.split("\n")
		var w := 0.0
		for ln in lines:
			w = maxf(w, game.font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * u)).x)
		var r := Rect2(game.mouse + Vector2(18, 10) * u, Vector2(w + 20 * u, lines.size() * 20 * u + 10 * u))
		if r.end.x > size.x:
			r.position.x = game.mouse.x - r.size.x - 10 * u
		ci.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.5))
		ci.draw_rect(r, Color(0.05, 0.07, 0.11))
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 3 * u)), Color("4fc3f7"))
		ci.draw_rect(r, Color(0.4, 0.8, 1.0, 0.6), false, 1.0)
		for li in lines.size():
			game.text(ci, r.position + Vector2(10 * u, 22 * u + li * 20 * u), lines[li], int(14 * u), Color("80d8ff") if li == 0 else Color.WHITE)

	# overlays
	if game.state == "over":
		draw_results(ci, size, u)
	elif game.paused:
		ci.draw_rect(screen, Color(0, 0, 0, 0.6))
		game.ctext(ci, Vector2(size.x / 2.0, size.y * 0.38), "MENU" if game.net_on else "PAUSED", int(56 * u), Color.WHITE)
		if game.net_on:
			game.ctext(ci, Vector2(size.x / 2.0, size.y * 0.42), "Online matches keep going while this is open.", int(16 * u), Color(1, 1, 1, 0.7))
		game.button(ci, Rect2(size.x / 2.0 - 160 * u, size.y * 0.46, 150 * u, 50 * u), "Resume", "resume", null, true, Color("66bb6a"), int(18 * u))
		game.button(ci, Rect2(size.x / 2.0 + 10 * u, size.y * 0.46, 150 * u, 50 * u), "Quit to menu", "menu", null, true, Color("ef5350"), int(18 * u))
	elif game.me != null and not game.me.alive and not game.dead_seen:
		var r := Rect2(size.x / 2.0 - 280 * u, size.y * 0.3, 560 * u, 190 * u)
		ci.draw_rect(screen, Color(0.2, 0, 0, 0.35))
		game.panel(ci, r, 0.92)
		game.ctext(ci, Vector2(size.x / 2.0, r.position.y + 50 * u), "YOUR PLANET WAS DESTROYED", int(30 * u), Color("ff8a80"))
		game.ctext(ci, Vector2(size.x / 2.0, r.position.y + 86 * u), ("It went down with its ring." if game.me.killed_by == "the collapse" else "%s took it down and grabbed your loot." % game.me.killed_by), int(17 * u), Color(1, 1, 1, 0.85))
		game.button(ci, Rect2(size.x / 2.0 - 200 * u, r.position.y + 116 * u, 190 * u, 50 * u), "Keep watching", "watch", null, true, Color("5c6bc0"), int(17 * u))
		game.button(ci, Rect2(size.x / 2.0 + 10 * u, r.position.y + 116 * u, 190 * u, 50 * u), "Main menu", "menu", null, true, Color("ef5350"), int(17 * u))


func draw_stats_panel(ci: CanvasItem, P: Planet, u: float, ctl: bool) -> void:
	var px := 14 * u
	var py := 14 * u
	var pw := 340 * u
	var ph := ((338 if (ctl and P.hp < P.max_hp - 1.0) else 308) + 16 + (14 if P.tech.size() > 2 else 0)) * u
	game.panel(ci, Rect2(px, py, pw, ph))
	var x := px + 16 * u
	var w := pw - 32 * u
	var y := py + 30 * u
	sphere_icon(ci, Vector2(x + 9 * u, y - 7 * u), 10 * u, P.color)
	var who := "(you)" if P == game.me else "(watching)"
	game.text(ci, Vector2(x + 26 * u, y), "%s  %s" % [P.name, who], int(20 * u), Color.WHITE)
	game.text(ci, Vector2(px + pw - 126 * u, y), "Lane %d / %d" % [P.lane + 1, game.lanes_left], int(15 * u), P.color.lightened(0.3), HORIZONTAL_ALIGNMENT_RIGHT, 106 * u)
	y += 12 * u
	# energy and food in two read-out boxes
	var hungry := P.food <= 0.0
	var e_box := Rect2(x, y, w * 0.5 - 4 * u, 48 * u)
	var f_box := Rect2(x + w * 0.5 + 4 * u, y, w * 0.5 - 4 * u, 48 * u)
	lcd_box(ci, e_box, u)
	lcd_box(ci, f_box, u)
	game.bolt(ci, e_box.position + Vector2(16, 20) * u, 1.25 * u, Color("ffd54f"))
	game.text(ci, e_box.position + Vector2(32, 29) * u, "%d" % int(P.energy), int(25 * u), Color("ffe082"))
	game.text(ci, e_box.position + Vector2(32, 43) * u, "ENERGY  +%.1f/s" % P.energy_rate, int(10 * u), Color(1, 0.85, 0.4, 0.65))
	game.apple(ci, f_box.position + Vector2(16, 20) * u, 1.15 * u)
	var fcol := Color("ff5252") if hungry else Color("c5e1a5")
	game.text(ci, f_box.position + Vector2(32, 29) * u, "%d" % int(P.food), int(25 * u), fcol)
	var rate_col := Color("a5d6a7") if P.food_rate >= 0.0 else Color("ff8a80")
	game.text(ci, f_box.position + Vector2(32, 43) * u, "FOOD  %+.2f/s" % P.food_rate, int(10 * u), Color(rate_col, 0.8))
	if hungry:
		ci.draw_rect(f_box.grow(2.0), Color(1, 0.3, 0.3, 0.5 + 0.5 * sin(game.t * 8.0)), false, 1.5)
	y += 70 * u
	# materials
	divider(ci, x, y, w, "STORES", u)
	y += 8 * u
	var sw := (w - 4 * 4 * u) / 5.0
	for i in game.MAT_ORDER.size():
		var m: String = game.MAT_ORDER[i]
		var have := int(P.mats.get(m, 0))
		var sr := Rect2(x + i * (sw + 4 * u), y, sw, 28 * u)
		ci.draw_rect(sr, Color(0.02, 0.03, 0.05))
		ci.draw_line(sr.position, Vector2(sr.end.x, sr.position.y), Color(0, 0, 0, 1), 1.0)
		ci.draw_rect(sr, Color(1, 1, 1, 0.09), false, 1.0)
		game.mat_icon(ci, sr.position + Vector2(12, 14) * u, u, m)
		game.text(ci, sr.position + Vector2(24, 20) * u, str(have), int(14 * u), (game.MATS[m]["color"] as Color).lightened(0.3) if have > 0 else Color(1, 1, 1, 0.3))
	y += 46 * u
	game.ore_icon(ci, Vector2(x + 8 * u, y - 5 * u), 1.1 * u)
	game.text(ci, Vector2(x + 22 * u, y), "Ore waiting: %d" % P.ore.size(), int(13 * u), Color(1, 1, 1, 0.85))
	game.text(ci, Vector2(x + w * 0.5 + 8 * u, y), "Power: %d" % game.power(P), int(13 * u), Color(0.75, 0.85, 1.0, 0.9))
	y += 12 * u
	# health and shield
	var hpf := P.hp_frac()
	game.bar(ci, Rect2(x, y, w, 16 * u), hpf, game.hp_col(hpf))
	game.ctext(ci, Vector2(x + w / 2.0, y + 13 * u), "HULL  %d / %d" % [int(P.hp), int(P.max_hp)], int(12 * u), Color(0, 0, 0, 0.7))
	game.ctext(ci, Vector2(x + w / 2.0, y + 12 * u), "HULL  %d / %d" % [int(P.hp), int(P.max_hp)], int(12 * u), Color.WHITE)
	y += 20 * u
	var sm := game.shield_max(P)
	if sm > 0.0:
		game.bar(ci, Rect2(x, y, w, 7 * u), P.shield_hp / sm, Color("4fc3f7"))
		game.text(ci, Vector2(x + w - 120 * u, y + 19 * u), "Shield %d/%d" % [int(P.shield_hp), int(sm)], int(11 * u), Color("80d8ff"), HORIZONTAL_ALIGNMENT_RIGHT, 120 * u)
	y += 10 * u
	if ctl and P.hp < P.max_hp - 1.0:
		var rc := game.repair_cost(P)
		var on := P.energy >= 10.0 * game.REPAIR_COST and game.can_repair_now(P)
		game.button(ci, Rect2(x, y, 196 * u, 26 * u), "REPAIR (%s)   %d energy" % [game.key_name("repair"), rc], "repair", null, on, Color("66bb6a"), int(13 * u))
		if not game.can_repair_now(P):
			game.text(ci, Vector2(x + 204 * u, y + 18 * u), "under fire!", int(12 * u), Color("ff8a80"))
		elif P.energy < rc:
			game.text(ci, Vector2(x + 204 * u, y + 18 * u), "(partial)", int(12 * u), Color(1, 1, 1, 0.55))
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
		var n := game.count_w(P, role)
		var cap := game.capacity(P, role)
		var rc2: Color = game.ROLE_SUIT[role]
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
		game.text(ci, br.position + Vector2(26, 22) * u, "%d/%d" % [n, cap], int(13 * u), Color.WHITE if n > 0 else Color(1, 1, 1, 0.5))
		game.text(ci, br.position + Vector2(4, 36) * u, roles[i][1], int(9 * u), rc2.lightened(0.35))
		no_job += n - game.staffed(P, role)
	y += 62 * u
	if hungry:
		var a := 0.6 + 0.4 * sin(game.t * 8.0)
		game.text(ci, Vector2(x, y), "STARVING! Workers are slow. Hire Farmers!", int(13 * u), Color(1, 0.35, 0.3, a))
		y += 18 * u
	elif no_job > 0:
		game.text(ci, Vector2(x, y), "%d worker(s) have no building to work in" % no_job, int(13 * u), Color("ffab91"))
		y += 18 * u
	elif P.food_rate < 0.0:
		game.text(ci, Vector2(x, y), "Food is going down. Get more Farmers.", int(13 * u), Color("ffcc80"))
		y += 18 * u
	var tnames: Array = []
	for id in P.tech:
		tnames.append(game.TECH[id]["name"])
	var tline := "Rare tech: " + (", ".join(PackedStringArray(tnames)) if not tnames.is_empty() else "none yet (send Explorers to satellites!)")
	ci.draw_multiline_string(game.font, Vector2(x, y), tline, HORIZONTAL_ALIGNMENT_LEFT, w, int(12 * u), 2, Color("80d8ff"))


## An engraved section line with a small label, like the markings on a control panel.
func divider(ci: CanvasItem, x: float, y: float, w: float, label: String, u: float) -> void:
	var lw := game.font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(9 * u)).x
	game.text(ci, Vector2(x, y - 4 * u), label, int(9 * u), Color(1, 0.8, 0.45, 0.7))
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
	var left := game.match_t if not game.collapsing else ceilf(game.collapse_t)   # in the collapse: until the next ring
	var mins := int(left) / 60
	var secs := int(left) % 60
	var last_ring := game.collapsing and game.lanes_left == 1
	var mx := size.x / 2.0
	var shopping := game.shop_open and game.can_control()
	if shopping:
		mx = (354 * u + shop.shop_rect(size, u).position.x) / 2.0
	var tr := Rect2(mx - 120 * u, 6 * u, 240 * u, 66 * u)
	game.panel(ci, tr, 1.0)
	var lr := Rect2(tr.position + Vector2(52, 10) * u, Vector2(136, 34) * u)
	lcd_box(ci, lr, u)
	var tcol := Color("80deea") if game.match_t > 60 else Color("ffcc80") if last_ring else Color("ff8a80")
	game.ctext(ci, Vector2(mx, lr.position.y + 28 * u), "FIGHT!" if last_ring else "%d:%02d" % [mins, secs], int(26 * u), tcol)
	game.text(ci, tr.position + Vector2(14, 31) * u, "RING" if game.collapsing else "TIME", int(9 * u), Color(1, 0.8, 0.45, 0.7))
	var alive_n := game.alive_planets().size()
	for i in game.planets.size():   # one light per planet still alive
		var lp := Vector2(mx - (game.planets.size() - 1) * 7.0 * u + i * 14.0 * u, tr.end.y - 14 * u)
		var lit: bool = (game.planets[i] as Planet).alive
		Prim.disc(ci, lp, 4.5 * u, Color(0, 0, 0))
		Prim.disc(ci, lp, 3.5 * u, (game.planets[i] as Planet).color if lit else Color(0.2, 0.2, 0.22))
		if lit:
			Prim.disc(ci, lp - Vector2(1, 1) * u, 1.3 * u, Color(1, 1, 1, 0.7))
	game.text(ci, Vector2(tr.end.x - 46 * u, tr.position.y + 31 * u), "%d/%d" % [alive_n, game.planets.size()], int(12 * u), Color(1, 1, 1, 0.75))
	var y := 88 * u
	# getting started: what to click, until a pilot and a grinder do it for you
	if game.opt_hints and game.me != null and game.me.alive and game.state == "playing" and (game.count_w(game.me, "pilot") == 0 or game.count_w(game.me, "grinder") == 0):
		var step := ""
		var need_p := game.count_w(game.me, "pilot") == 0
		var need_g := game.count_w(game.me, "grinder") == 0
		if game.me.ore.is_empty() and game.carried.is_empty() and game.me.energy < 45.0:
			step = "STEP 1:  Click floating rocks inside the dashed circle (3 clicks break off a chunk of ore)"
		elif not game.me.ore.is_empty() and game.me.energy < 45.0:
			step = "STEP 2:  Click your planet to grind the ore into energy (4 clicks per ore)"
		else:
			step = "STEP 3:  Open the SHOP and hire a %s so this happens by itself" % ("Pilot" if need_p else "Grinder")
			if need_p and need_g:
				step = "STEP 3:  Open the SHOP and hire a Pilot and a Grinder so this happens by itself"
		if shopping:
			step = "Not enough energy yet: mine rocks and grind ore" if game.me.energy < 45.0 else "STEP 3:  Hire a Pilot and a Grinder"
		var w := game.font.get_string_size(step, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x + 30 * u
		var pulse := 0.75 + 0.25 * sin(game.t * 4.0)
		var sr := Rect2(mx - w / 2.0, y - 18 * u, w, 26 * u)
		ci.draw_rect(Rect2(sr.position + Vector2(3, 4), sr.size), Color(0, 0, 0, 0.5))
		ci.draw_rect(sr, Color(0.04, 0.1, 0.06))
		ci.draw_rect(Rect2(sr.position, Vector2(4 * u, sr.size.y)), Color(0.5, 1.0, 0.6, pulse))
		ci.draw_rect(sr, Color(0.5, 1.0, 0.6, 0.5 * pulse), false, 1.5)
		game.ctext(ci, Vector2(mx, y), step, int(15 * u), Color(0.75, 1.0, 0.8, pulse))
		y += 32 * u
	for f in game.feed:
		var fc: Color = f["col"]
		game.ctext(ci, Vector2(mx, y), f["text"], int(15 * u), Color(fc, minf(1.0, float(f["t"]))))
		y += 20 * u
	if game.toast_t > 0.0:
		var a := minf(1.0, game.toast_t * 1.5)
		var w := game.font.get_string_size(game.toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * u)).x + 40 * u
		var ty := size.y * 0.27
		var room := shop.shop_rect(size, u).position.x - 380 * u
		if shopping and w > room:
			# too long to fit beside the shop: wrap it
			var th := game.font.get_multiline_string_size(game.toast_text, HORIZONTAL_ALIGNMENT_CENTER, room - 20 * u, int(16 * u)).y
			var wr := Rect2(mx - room / 2.0, ty - 24 * u, room, th + 14 * u)
			ci.draw_rect(Rect2(wr.position + Vector2(3, 4), wr.size), Color(0, 0, 0, 0.5 * a))
			ci.draw_rect(wr, Color(0.05, 0.06, 0.1, a))
			ci.draw_rect(wr, Color(game.toast_col, 0.6 * a), false, 1.5)
			ci.draw_rect(Rect2(wr.position, Vector2(wr.size.x, 3 * u)), Color(game.toast_col, a))
			ci.draw_multiline_string(game.font, Vector2(mx - room / 2.0 + 10 * u, ty - 2 * u), game.toast_text, HORIZONTAL_ALIGNMENT_CENTER, room - 20 * u, int(16 * u), -1, Color(game.toast_col, a))
			return
		ci.draw_rect(Rect2(mx - w / 2.0 + 3, ty - 21 * u, w, 34 * u), Color(0, 0, 0, 0.5 * a))
		ci.draw_rect(Rect2(mx - w / 2.0, ty - 24 * u, w, 34 * u), Color(0.05, 0.06, 0.1, a))
		ci.draw_rect(Rect2(mx - w / 2.0, ty - 24 * u, w, 34 * u), Color(game.toast_col, 0.6 * a), false, 1.5)
		ci.draw_rect(Rect2(mx - w / 2.0, ty - 24 * u, w, 3 * u), Color(game.toast_col, a))
		game.ctext(ci, Vector2(mx, ty), game.toast_text, int(18 * u), Color(game.toast_col, a))


func draw_minimap(ci: CanvasItem, size: Vector2, u: float, ctl: bool) -> void:
	var mr := 82.0 * u
	var mc := Vector2(size.x - mr - 16 * u, 16 * u + mr)
	# radar housing: metal bezel with tick marks and screws, a dark screen and a sweeping beam
	game.cached_ui(ci, "r%s|%.2f" % [mc, mr], build_radar.bind(mc, mr, u))
	var sa := fposmod(game.t * 1.2, TAU)
	var wedge := PackedVector2Array([mc])
	var wcols := PackedColorArray([Color(0.3, 1.0, 0.7, 0.22)])
	for k in 9:
		var wa := sa - k * 0.09
		wedge.append(mc + Vector2.from_angle(wa) * mr)
		wcols.append(Color(0.3, 1.0, 0.7, 0.2 * (1.0 - k / 8.0)))
	ci.draw_polygon(wedge, wcols)
	ci.draw_line(mc, mc + Vector2.from_angle(sa) * mr, Color(0.5, 1.0, 0.8, 0.6), 1.5, true)
	game.ui_buttons.append({"r": Rect2(mc - Vector2(mr, mr), Vector2(mr, mr) * 2.0), "id": "block", "arg": null, "on": false})
	var msc := mr / game.field_r()
	var rot := -game.cam.rotation
	Prim.disc(ci, mc, game.SUN_R * msc + 2.0, Color("ffb300"))
	for i in game.safe_lanes():
		ci.draw_arc(mc, game.lane_r(i) * msc, 0, TAU, 64, Color(1, 1, 1, 0.1), 1.0, true)
	if game.breaking >= 0:
		ci.draw_arc(mc, game.lane_r(game.breaking) * msc, 0, TAU, 64, Color(1, 0.25, 0.2, 0.55 + 0.4 * cos(game.t * 10.0)), 2.0 * u, true)
	for s in game.sats:
		if not s.explored:
			var mp: Vector2 = mc + s.pos.rotated(rot) * msc
			var hot := ctl and mp.distance_to(game.mouse) < 7 * u
			Prim.disc(ci, mp, (4.0 if hot or s.uid == game.sat_sel else 2.4) * u, Color(1.0, 0.85, 0.3) if hot or s.uid == game.sat_sel else game.EXPLORE_MODES[s.mode]["col"])
			if ctl:   # click a satellite on the map to explore it
				game.ui_buttons.append({"r": Rect2(mp - Vector2(7, 7) * u, Vector2(14, 14) * u), "id": "sat", "arg": s.uid, "on": true})
	if game.me != null and game.me.alive:
		ci.draw_arc(mc + game.me.pos.rotated(rot) * msc, game.attack_range(game.me) * msc, 0, TAU, 32, Color(1, 0.4, 0.4, 0.3), 1.0, true)
	if game.cam_off != Vector2.ZERO:   # where you are looking
		ci.draw_arc(mc + game.view_c.rotated(rot) * msc, 5 * u, 0, TAU, 16, Color(1, 1, 1, 0.9), 1.5, true)
	for o in game.planets:
		if not o.alive:
			continue
		var pp: Vector2 = mc + o.pos.rotated(rot) * msc
		Prim.disc(ci, pp, (5.0 if o == game.watch else 3.5) * u, o.color)
		if o == game.watch:
			ci.draw_arc(pp, 8.0 * u, 0, TAU, 16, Color.WHITE, 1.5, true)
		if game.me != null and game.me.target == o:
			ci.draw_arc(pp, 8.0 * u, 0, TAU, 16, Color(1, 0.3, 0.3), 1.5, true)
	if game.shop_open and ctl:
		return
	# list of every planet (click one to target it)
	var y := mc.y + mr + 16 * u
	var rx := size.x - 214 * u
	game.panel(ci, Rect2(rx, y, 200 * u, game.planets.size() * 22 * u + 10 * u))
	y += 18 * u
	for o in game.planets:
		var row := Rect2(rx + 2 * u, y - 15 * u, 196 * u, 21 * u)
		if ctl and o != game.me and o.alive:
			if row.has_point(game.mouse):
				ci.draw_rect(row, Color(1, 1, 1, 0.08))
			game.ui_buttons.append({"r": row, "id": "target", "arg": o.id, "on": true})
		var a := 1.0 if o.alive else 0.35
		Prim.disc(ci, Vector2(rx + 14 * u, y - 5 * u), 6 * u, Color(o.color, a))
		# other players show their own name (the dot is their planet's color), cut short to fit beside the bar
		var nm: String = o.name + (" (you)" if o == game.me else "")
		if o.control == "remote" and o.player != "":
			nm = o.player
			while nm.length() > 3 and game.font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u)).x > 80 * u:
				nm = nm.trim_suffix("…").left(-1) + "…"
		if game.me != null and game.me.target == o:
			nm += " *"
		game.text(ci, Vector2(rx + 26 * u, y), nm, int(13 * u), Color(1, 1, 1, a))
		if o.alive:
			game.bar(ci, Rect2(rx + 118 * u, y - 10 * u, 72 * u, 7 * u), o.hp_frac(), game.hp_col(o.hp_frac()))
		else:
			game.text(ci, Vector2(rx + 118 * u, y), "destroyed", int(12 * u), Color(1, 0.5, 0.5, 0.6))
		y += 22 * u
	draw_trips(ci, rx, y + 6 * u, u)


func draw_lane_panel(ci: CanvasItem, size: Vector2, u: float) -> void:
	var r := Rect2(14 * u, size.y - 106 * u, 300 * u, 92 * u)
	draw_boost_bar(ci, Rect2(r.position.x, r.position.y - 42 * u, r.size.x, 36 * u), u)
	game.panel(ci, r)
	var title := "ORBIT LANE %d of %d" % [game.me.lane + 1, game.lanes_left]
	if game.me.moving():
		title = "Moving to lane %d..." % (game.me.target_lane + 1)
	game.text(ci, r.position + Vector2(12, 24) * u, title, int(16 * u), Color("ffcc80"))
	game.text(ci, r.position + Vector2(168, 24) * u, "%d energy a move" % int(game.LANE_MOVE_COST), int(11 * u), Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_RIGHT, 120 * u)
	var can := not game.me.moving() and game.me.energy >= game.LANE_MOVE_COST
	var b1 := Rect2(r.position + Vector2(10, 36) * u, Vector2(136, 44) * u)
	var b2 := Rect2(r.position + Vector2(154, 36) * u, Vector2(136, 44) * u)
	var out_ok := can and game.me.lane < game.safe_lanes() - 1
	var in_ok := (can and game.me.lane > 0) or game.in_danger(game.me)
	game.button(ci, b1, "", "lane_out", null, out_ok, Color("ffa726"))
	game.button(ci, b2, "", "lane_in", null, in_ok, Color("ffa726"))
	game.arrow_icon(ci, b1.position + Vector2(24, 22) * u, 1.1 * u, true, Color(1, 1, 1, 1.0 if out_ok else 0.35))
	game.text(ci, b1.position + Vector2(44, 28) * u, "OUT  (%s)" % game.key_name("lane_out"), int(15 * u), Color(1, 1, 1, 1.0 if out_ok else 0.4))
	game.arrow_icon(ci, b2.position + Vector2(24, 22) * u, 1.1 * u, false, Color(1, 1, 1, 1.0 if in_ok else 0.35))
	game.text(ci, b2.position + Vector2(44, 28) * u, "IN  (%s)" % game.key_name("lane_in"), int(15 * u), Color(1, 1, 1, 1.0 if in_ok else 0.4))


## The strip over the lane panel: how to boost, and how far it is charged.
func draw_boost_bar(ci: CanvasItem, r: Rect2, u: float) -> void:
	game.panel(ci, r)
	var can := game.me.energy >= game.BOOST_COST
	var mid := r.get_center()
	var half := r.size.x / 2.0 - 8 * u
	var f := clampf(game.boost_hold / game.BOOST_HOLD, -1.0, 1.0)
	var label := "Boost: hold 2 s, %d energy" % int(game.BOOST_COST)
	if game.me.boost_t > 0.0:
		f = game.me.boost_dir * game.me.boost_t / game.BOOST_TIME
		label = "BOOSTING!"
	elif f != 0.0:
		label = "Charging..." if can else "Not enough energy"
	# fills from the middle toward the side you are going
	ci.draw_rect(Rect2(minf(mid.x, mid.x + half * f), r.position.y + 6 * u, half * absf(f), r.size.y - 12 * u), Color(0.25, 0.65, 1.0, 0.6) if can or game.me.boost_t > 0.0 else Color(1.0, 0.35, 0.3, 0.45))
	game.text(ci, Vector2(r.position.x + 14 * u, mid.y + 5 * u), "< %s" % game.key_name("boost_left"), int(15 * u), Color("80d8ff"))
	game.text(ci, Vector2(r.end.x - 74 * u, mid.y + 5 * u), "%s >" % game.key_name("boost_right"), int(15 * u), Color("80d8ff"), HORIZONTAL_ALIGNMENT_RIGHT, 60 * u)
	game.ctext(ci, mid + Vector2(0, 5 * u), label, int(13 * u), Color(1, 1, 1, 0.9 if can or game.me.boost_t > 0.0 else 0.45))


func draw_target_panel(ci: CanvasItem, size: Vector2, u: float) -> void:
	var tw := 460 * u
	var r := Rect2(size.x / 2.0 - tw / 2.0, size.y - 106 * u, tw, 92 * u)
	game.panel(ci, r)
	var x := r.position.x + 14 * u
	if game.me.target == null:
		game.text(ci, Vector2(x, r.position.y + 26 * u), "NO TARGET", int(17 * u), Color(1, 1, 1, 0.8))
		game.text(ci, Vector2(x, r.position.y + 48 * u), "Click an enemy planet (or its arrow) to target it.  %s: next in range" % game.key_name("target"), int(12 * u), Color(1, 1, 1, 0.6))
		if game.me.in_range.is_empty():
			game.text(ci, Vector2(x, r.position.y + 76 * u), "Nobody is in range right now. Keep building!", int(13 * u), Color(0.75, 0.85, 1.0, 0.8))
		else:
			game.text(ci, Vector2(x, r.position.y + 78 * u), "In range:", int(13 * u), Color("ff8a80"))
			var bx := x + 70 * u
			for o in game.me.in_range:
				if bx > r.end.x - 90 * u:
					break
				game.button(ci, Rect2(bx, r.position.y + 58 * u, 84 * u, 26 * u), o.name, "target", o.id, true, o.color, int(13 * u))
				bx += 90 * u
		return
	var o: Planet = game.me.target
	Prim.disc(ci, Vector2(x + 8 * u, r.position.y + 20 * u), 8 * u, o.color)
	game.text(ci, Vector2(x + 22 * u, r.position.y + 27 * u), "TARGET: %s" % o.name, int(17 * u), o.color.lightened(0.35))
	game.bar(ci, Rect2(x, r.position.y + 36 * u, 270 * u, 10 * u), o.hp_frac(), game.hp_col(o.hp_frac()))
	var d := game.me.pos.distance_to(o.pos)
	var status := ""
	var scol := Color.WHITE
	var cannons := game.count_b(game.me, "cannon")
	if cannons == 0:
		status = "You have no Laser Cannons (Shop > Defense)"
		scol = Color("ff8a80")
	elif d > game.attack_range(game.me):
		status = "Out of range  (%.1fk away, you reach %.1fk)" % [d / 1000.0, game.attack_range(game.me) / 1000.0]
		scol = Color("ffcc80")
	else:
		status = "In range. Your %s can hit it." % ("cannon" if cannons == 1 else "%d cannons" % cannons)
		scol = Color("a5d6a7")
	ci.draw_multiline_string(game.font, Vector2(x, r.position.y + 64 * u), status, HORIZONTAL_ALIGNMENT_LEFT, 285 * u, int(12 * u), 1, scol)
	game.text(ci, Vector2(x, r.position.y + 84 * u), "Each shot costs %d energy.  Its health: %d / %d" % [int(game.SHOT_COST), int(o.hp), int(o.max_hp)], int(11 * u), Color(1, 1, 1, 0.5))
	var br := Rect2(r.end.x - 150 * u, r.position.y + 14 * u, 138 * u, 64 * u)
	if game.me.firing:
		var pulse := 0.5 + 0.5 * sin(game.t * 8.0)
		game.button(ci, br, "STOP (%s)" % game.key_name("fire"), "attack", null, true, Color(1.0, 0.3 + 0.2 * pulse, 0.3), int(18 * u))
	else:
		game.button(ci, br, "ATTACK (%s)" % game.key_name("fire"), "attack", null, cannons > 0, Color("ef5350"), int(18 * u))


## The dark read-out box used for numbers (looks like a little LCD sunk into the panel).
func lcd_box(ci: CanvasItem, r: Rect2, u: float) -> void:
	game.cached_ui(ci, "l%s" % r, build_lcd.bind(r))


func build_lcd(r: Rect2) -> void:
	game.mb_rect(r.grow(2.0), Color(0.32, 0.35, 0.4))
	game.mb_rect(r.grow(1.0), Color(0.0, 0.0, 0.0))
	game.mb_rect(r, Color(0.06, 0.05, 0.02))
	var y := r.position.y + 2.0
	while y < r.end.y:   # scan lines
		game.mb_hline(r.position.x, r.end.x, y, 1.0, Color(0, 0, 0, 0.35))
		y += 3.0
	game.mb_hline(r.position.x, r.end.x, r.position.y + 1.0, 2.0, Color(0, 0, 0, 0.9))


## The warning when time is up, and again whenever the ring you are on is breaking.
func draw_collapse_warning(ci: CanvasItem, size: Vector2, u: float) -> void:
	var danger := game.can_control() and game.in_danger(game.me)
	if not danger and game.collapse_on > 6.0:
		return
	var pulse := 0.5 + 0.5 * cos(game.t * 10.0)
	if danger:   # the edges of the screen glow red
		for i in 4:
			var e := (4 - i) * 7.0 * u
			ci.draw_rect(Rect2(Vector2.ONE * e * 0.5, size - Vector2.ONE * e), Color(1, 0.1, 0.05, 0.1 + 0.2 * pulse), false, e)
	var mx := size.x / 2.0
	var w := 540.0 * u
	if game.shop_open and game.can_control():   # beside the shop
		var x1: float = shop.shop_rect(size, u).position.x - 10 * u
		w = minf(w, x1 - 364 * u)
		mx = x1 - w / 2.0
	var r := Rect2(mx - w / 2.0, 214 * u, w, (134 if danger else 92) * u)
	game.panel(ci, r, 0.95)
	ci.draw_rect(r, Color(1, 0.25, 0.2, 0.5 + 0.5 * pulse), false, 3.0 * u)
	var fs := int(minf(30.0 * u, w / 15.0))
	game.ctext(ci, Vector2(mx, r.position.y + 40 * u), "SOLAR SYSTEM COLLAPSING", fs, Color(1, 0.4, 0.35).lerp(Color.WHITE, pulse * 0.4))
	var line := "The rings break one by one, from the outside in. Fight!"
	if danger:
		line = "Your ring is breaking! Go down a ring: %d" % int(ceilf(game.collapse_t))
	game.ctext(ci, Vector2(mx, r.position.y + 70 * u), line, int(minf((19.0 if danger else 16.0) * u, w / 26.0)), Color.WHITE)
	if danger:
		game.button(ci, Rect2(mx - 110 * u, r.position.y + 84 * u, 220 * u, 38 * u), "GO IN  (%s)" % game.key_name("lane_in"), "lane_in", null, true, Color("ef5350"), int(18 * u))


func draw_results(ci: CanvasItem, size: Vector2, u: float) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.08, 0.85))
	var ranked := game.planets.duplicate()
	ranked.sort_custom(func(a, b):
		if a.alive != b.alive:
			return a.alive
		if not a.alive:
			return a.death_order > b.death_order
		return game.power(a) > game.power(b))
	var w: Planet = ranked[0]
	var mx := size.x / 2.0
	var head := "%s WINS!" % w.name
	if w == game.me:
		head = "YOU WIN!"
	game.ctext(ci, Vector2(mx, 110 * u), head, int(56 * u), w.color.lightened(0.2))
	var why := "Last planet standing" if w.alive else "The collapse took everyone: the last planet to go wins"
	game.ctext(ci, Vector2(mx, 148 * u), why, int(17 * u), Color(1, 1, 1, 0.65))
	var y := 200 * u
	for i in ranked.size():
		var p: Planet = ranked[i]
		Prim.disc(ci, Vector2(mx - 300 * u, y - 8 * u), 12 * u, p.color)
		game.text(ci, Vector2(mx - 276 * u, y), "%d.  %s%s" % [i + 1, p.name, " (you)" if p == game.me else (" · " + p.player if p.player != "" else "")], int(22 * u), Color.WHITE)
		var info := "destroyed by %s" % p.killed_by
		if p.alive:
			info = "Power %d   Kills %d   Tech %d" % [game.power(p), p.kills, p.tech.size()]
		game.text(ci, Vector2(mx + 20 * u, y), info, int(17 * u), Color(1, 1, 1, 0.75) if p.alive else Color(1, 0.6, 0.6, 0.7))
		y += 38 * u
	if game.net_match:
		game.button(ci, Rect2(mx - 170 * u, y + 20 * u, 160 * u, 50 * u), "Back to lobby", "to_lobby", null, true, Color("66bb6a"), int(18 * u))
	else:
		game.button(ci, Rect2(mx - 170 * u, y + 20 * u, 160 * u, 50 * u), "Play again", "play", null, true, Color("66bb6a"), int(18 * u))
	game.button(ci, Rect2(mx + 10 * u, y + 20 * u, 160 * u, 50 * u), "Main menu", "menu", null, true, Color("5c6bc0"), int(18 * u))




func build_radar(mc: Vector2, mr: float, u: float) -> void:
	game.mb_disc(mc + Vector2(3, 4), mr + 12 * u, Color(0, 0, 0, 0.45))
	game.mb_disc(mc, mr + 12 * u, Color(0.12, 0.13, 0.16))
	game.mb_disc(mc, mr + 11 * u, Color(0.22, 0.24, 0.29))
	for k in 36:
		var ta := k * TAU / 36.0
		game.mb_line(mc + Vector2.from_angle(ta) * (mr + 3 * u), mc + Vector2.from_angle(ta) * (mr + (8.0 if k % 3 == 0 else 5.5) * u), 1.0, Color(0.6, 0.65, 0.72, 0.8 if k % 3 == 0 else 0.4))
	for k in 24:   # lit edge of the bezel
		var a0 := PI * 1.05 + k * PI * 0.55 / 24.0
		game.mb_line(mc + Vector2.from_angle(a0) * (mr + 10.5 * u), mc + Vector2.from_angle(a0 + PI * 0.55 / 24.0) * (mr + 10.5 * u), 1.5, Color(1, 1, 1, 0.25))
	for k in 4:
		var sp := mc + Vector2.from_angle(PI / 4.0 + k * PI / 2.0) * (mr + 8.5 * u)
		game.mb_disc(sp, 2.6 * u, Color(0.06, 0.07, 0.09))
		game.mb_disc(sp - Vector2(0.4, 0.4), 2.0 * u, Color(0.6, 0.64, 0.7))
	game.mb_disc(mc, mr + 2 * u, Color(0, 0, 0))
	game.mb_disc(mc, mr, Color(0.02, 0.05, 0.06))
	for k in 3:
		var rr := mr * (k + 1) / 3.0
		for j in 64:
			game.mb_line(mc + Vector2.from_angle(j * TAU / 64.0) * rr, mc + Vector2.from_angle((j + 1) * TAU / 64.0) * rr, 1.0, Color(0.3, 0.9, 0.7, 0.08))
	game.mb_line(mc - Vector2(mr, 0), mc + Vector2(mr, 0), 1.0, Color(0.3, 0.9, 0.7, 0.08))
	game.mb_line(mc - Vector2(0, mr), mc + Vector2(0, mr), 1.0, Color(0.3, 0.9, 0.7, 0.08))


## Under the planet list: what each of your Explorers is doing right now.
func draw_trips(ci: CanvasItem, rx: float, y: float, u: float) -> void:
	if game.me == null or not game.me.alive:
		return
	var out: Array = game.me.workers.filter(func(w): return w.role == "explorer" and w.ship != null and w.ship.state != "docked")
	if out.is_empty():
		return
	game.panel(ci, Rect2(rx, y, 200 * u, (out.size() * 30 + 14) * u))
	y += 21 * u
	for w in out:
		var s: Ship = w.ship
		var md: Dictionary = game.EXPLORE_MODES[s.mode]
		var col: Color = md["col"]
		var fly_t := s.pos.distance_to(game.me.pos) / game.explorer_speed(game.me)
		var what := "flying home  " + game.mmss(fly_t)
		var full := 0.0 if s.haul.is_empty() else 1.0
		if s.state == "explore" and s.target != null:
			what = "flying there  " + game.mmss(s.pos.distance_to(s.target.pos) / game.explorer_speed(game.me))
		elif s.state == "salvage":
			what = "searching  " + game.mmss(s.t)
			full = 1.0 - s.t / float(md["time"])
		game.text(ci, Vector2(rx + 12 * u, y), md["name"], int(12 * u), col.lightened(0.25))
		game.text(ci, Vector2(rx + 72 * u, y), what, int(12 * u), Color(1, 1, 1, 0.85))
		game.bar(ci, Rect2(rx + 12 * u, y + 5 * u, 176 * u, 6 * u), full, col)
		y += 30 * u


## The window that opens when you click a satellite: how hard it is, what can be inside, and a SEND button.
func draw_explore_window(ci: CanvasItem, size: Vector2, u: float) -> void:
	var s := game.sel_sat()
	if s == null:
		game.sat_sel = 0
		return
	var md: Dictionary = game.EXPLORE_MODES[s.mode]
	var col: Color = md["col"]
	var r := Rect2(size.x / 2.0 - 200 * u, size.y * 0.5 - 140 * u, 400 * u, 282 * u)
	game.ui_buttons.append({"r": r, "id": "block", "arg": null, "on": false})
	game.panel(ci, r, 0.97)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), col)
	var x := r.position.x + 20 * u
	var y := r.position.y
	var w := r.size.x - 40 * u
	game.text(ci, Vector2(x, y + 34 * u), "%s SATELLITE" % str(md["name"]).to_upper(), int(20 * u), col.lightened(0.25))
	for k in 3:   # one to three lit dots
		Prim.disc(ci, Vector2(x + (6 + k * 17) * u, y + 51 * u), 5 * u, col if k <= s.mode else Color(1, 1, 1, 0.12))
	game.text(ci, Vector2(x + 58 * u, y + 56 * u), "%.1fk away" % (game.me.pos.distance_to(s.pos) / 1000.0), int(13 * u), Color(1, 1, 1, 0.7))
	game.button(ci, Rect2(r.end.x - 116 * u, y + 14 * u, 30 * u, 28 * u), "<", "sat_step", -1, true, Color("78909c"), int(15 * u))
	game.button(ci, Rect2(r.end.x - 82 * u, y + 14 * u, 30 * u, 28 * u), ">", "sat_step", 1, true, Color("78909c"), int(15 * u))
	game.button(ci, Rect2(r.end.x - 44 * u, y + 14 * u, 30 * u, 28 * u), "X", "sat_close", null, true, Color("ef5350"), int(15 * u))
	game.text(ci, Vector2(x, y + 84 * u), "Search takes %s.  Back in about %s." % [game.mmss(md["time"]), game.mmss(game.explore_time(game.me, s))], int(14 * u), Color.WHITE)
	divider(ci, x, y + 104 * u, w, "WHAT'S INSIDE", u)
	game.bolt(ci, Vector2(x + 7 * u, y + 125 * u), 0.9 * u, Color("ffd54f"))
	game.text(ci, Vector2(x + 22 * u, y + 130 * u), "%d-%d energy" % [md["energy"][0], md["energy"][1]], int(14 * u), Color("ffe082"))
	var tc := int(round(float(md["tech"]) * 100.0))
	game.text(ci, Vector2(x + 180 * u, y + 130 * u), "%d%% chance of rare tech" % tc if tc > 0 else "No rare tech", int(14 * u), Color("80d8ff") if tc > 0 else Color(1, 1, 1, 0.4))
	var n := 0
	for m in game.MAT_ORDER:
		if md["mats"].has(m):
			var mp := Vector2(x + (8 + n * 72) * u, y + 160 * u)
			game.mat_icon(ci, mp + Vector2(0, -5 * u), u, m)
			game.text(ci, mp + Vector2(15 * u, 0), "%d-%d" % [md["mats"][m][0], md["mats"][m][1]], int(14 * u), (game.MATS[m]["color"] as Color).lightened(0.35))
			n += 1
	# ---- send someone, or say why you can't ----
	var why := game.explore_block(game.me, s)
	var br := Rect2(x, r.end.y - 58 * u, w, 40 * u)
	if why == "":
		var home: int = game.me.workers.filter(func(q): return q.role == "explorer" and q.job != null and q.ship != null and q.ship.state == "docked").size()
		game.text(ci, Vector2(x, y + 208 * u), "Explorers ready: %d of %d" % [home, game.count_w(game.me, "explorer")], int(13 * u), Color("a5d6a7"))
		game.button(ci, br, "SEND AN EXPLORER", "send", null, true, col, int(17 * u))
		return
	game.text(ci, Vector2(x, y + 208 * u), why, int(13 * u), Color("ffab91"))
	if s.claimed == null:
		var need := "explorer" if game.count_b(game.me, "pad") > 0 and game.count_w(game.me, "explorer") < game.capacity(game.me, "explorer") else "pad"
		game.button(ci, br, "Hire an Explorer" if need == "explorer" else "Get a Scout Pad", "sat_shop", need, true, Color("26a69a"), int(16 * u))
