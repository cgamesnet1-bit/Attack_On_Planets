extends "res://scripts/drawing/draw_world.gd"
## Drawing the inside of a satellite as a side-view cutaway (like the rest of the game), plus its top bar.
## The satellite has no gravity: your alien flies around with a little jetpack.
## Map positions are turned into screen positions by sv_screen_xf (see game/salvage.gd).

const SV_FLOOR := Color("3b4351")
const SV_FLOOR_DARK := Color("323946")
const SV_WALLC := Color("1c222c")
const SV_HULL := Color("2c3441")


func draw_salvage(ci: CanvasItem, size: Vector2, u: float) -> void:
	var xf := sv_screen_xf(size)
	var mp := sv_to_map(mouse)
	var you: Dictionary = salv["you"]
	var yp: Vector2 = you["pos"]
	var rooms: Array = salv["rooms"]
	var st: float = salv["t"]

	# space (the shader background) shows around the hull

	ci.draw_set_transform_matrix(xf)
	# ---- hull: riveted outer plating ----
	var cells: Array = salv["cells"]
	for c in cells:
		var cr := Rect2(Vector2(c) * SV_CELL, SV_CELL).grow(14.0)
		ci.draw_rect(cr, Color("2a313c"))
		for k in 5:   # plate seams
			var x := lerpf(cr.position.x, cr.end.x, (k + 0.5) / 5.0)
			ci.draw_line(Vector2(x, cr.position.y), Vector2(x, cr.position.y + 14.0), Color(0, 0, 0, 0.4), 2.0)
			ci.draw_line(Vector2(x, cr.end.y - 14.0), Vector2(x, cr.end.y), Color(0, 0, 0, 0.4), 2.0)
		ci.draw_rect(Rect2(cr.position, Vector2(cr.size.x, 3.0)), Color(0.75, 0.8, 0.9, 0.35))
		ci.draw_rect(cr, Color(0.5, 0.55, 0.65, 0.4), false, 3.0)
		for k in 9:
			var f := (k + 0.5) / 9.0
			ci.draw_circle(Vector2(lerpf(cr.position.x, cr.end.x, f), cr.position.y + 7.0), 2.4, Color(0.65, 0.7, 0.8, 0.6))
			ci.draw_circle(Vector2(lerpf(cr.position.x, cr.end.x, f), cr.end.y - 7.0), 2.4, Color(0.65, 0.7, 0.8, 0.6))
	# gold foil patches on the outside corners, like the satellite you saw in space
	for c in cells:
		var cr2 := Rect2(Vector2(c) * SV_CELL, SV_CELL).grow(14.0)
		for corner in [cr2.position, Vector2(cr2.end.x - 60.0, cr2.end.y - 22.0)]:
			ci.draw_rect(Rect2(corner + Vector2(0, 0), Vector2(60, 22)), Color(0.85, 0.66, 0.26, 0.55))
			ci.draw_line(corner + Vector2(4, 8), corner + Vector2(56, 13), Color(1.0, 0.86, 0.5, 0.5), 1.5)
	# ---- rooms: back wall, pipes, consoles, portholes, lights, floor grate ----
	for i in rooms.size():
		draw_sv_room(ci, i, rooms[i], st)
	# warning stripes by the airlock
	var al: Vector2 = salv["airlock"]
	for k in 6:
		var y0 := al.y - 75.0 + k * 25.0
		ci.draw_colored_polygon(PackedVector2Array([al + Vector2(12, y0 - al.y), al + Vector2(30, y0 - al.y), al + Vector2(42, y0 - al.y + 12), al + Vector2(24, y0 - al.y + 12)]), Color(0.95, 0.75, 0.1, 0.35) if k % 2 == 0 else Color(0, 0, 0, 0.25))

	# ---- doors ----
	for d in salv["doors"]:
		draw_sv_door(ci, d)
	# ---- airlock ----
	var near_al := yp.distance_to(al) < SV_REACH
	var hov_al := mp.distance_to(al) < 50.0
	var pc: Color = (salv["p"] as Planet).color
	ci.draw_circle(al, 58.0, Color("37474f"))
	for k in 16:
		var ha := k * TAU / 16.0
		ci.draw_arc(al, 52.0, ha, ha + TAU / 16.0, 3, Color(0.95, 0.75, 0.1) if k % 2 == 0 else Color(0.1, 0.1, 0.1), 8.0)
	for k in 8:
		ci.draw_circle(al + Vector2.from_angle(k * TAU / 8.0) * 45.0, 2.5, Color("b0bec5"))
	ci.draw_circle(al, 40.0, Color("263238"))
	ci.draw_arc(al, 36.0, 0.0, TAU, 32, pc, 6.0, true)
	var lamp := Color(0.3, 1.0, 0.4) if salv["leaving"] else Color(1.0, 0.6, 0.2)
	ci.draw_circle(al + Vector2(0, -66), 6.0, Color(lamp, 0.3))
	ci.draw_circle(al + Vector2(0, -66), 3.5, Color(lamp, 0.6 + 0.4 * sin(st * 4.0)))
	for k in 6:
		var a := k * TAU / 6.0 + st * (0.8 if salv["leaving"] else 0.1)
		ci.draw_line(al + Vector2.from_angle(a) * 8.0, al + Vector2.from_angle(a) * 30.0, Color("90a4ae"), 4.0)
	ci.draw_circle(al, 9.0, Color("cfd8dc"))
	if hov_al or salv["leaving"]:
		ci.draw_arc(al, 48.0, 0.0, TAU, 32, Color(0.6, 1.0, 0.7, 0.6 + 0.4 * sin(st * 6.0)), 3.0, true)
	# ---- vents ----
	for v in salv["vents"]:
		var vp: Vector2 = v["pos"]
		ci.draw_rect(Rect2(vp - Vector2(28, 28), Vector2(56, 56)), Color("37474f"))
		ci.draw_rect(Rect2(vp - Vector2(24, 24), Vector2(48, 48)), Color("0b0f14"))
		for k in 4:   # fan spinning behind the grill
			var fa := k * TAU / 4.0 + st * 9.0
			ci.draw_colored_polygon(PackedVector2Array([vp, vp + Vector2.from_angle(fa) * 20.0, vp + Vector2.from_angle(fa + 0.6) * 18.0]), Color("37474f"))
		ci.draw_circle(vp, 4.0, Color("78909c"))
		for k in 5:
			ci.draw_rect(Rect2(vp + Vector2(-20, -20 + k * 9), Vector2(40, 3)), Color("607d8b"))
		for corner in [Vector2(-24, -24), Vector2(20, -24), Vector2(-24, 20), Vector2(20, 20)]:
			ci.draw_circle(vp + corner + Vector2(2, 2), 2.0, Color("b0bec5"))
		ci.draw_rect(Rect2(vp - Vector2(24, 24), Vector2(48, 48)), Color(1.0, 0.2, 0.1, float(v["t"]) * 0.6))
	# ---- boxes ----
	for b in salv["boxes"]:
		draw_sv_box(ci, b, yp, mp)
	# ---- loot on the floor ----
	for it in salv["pickups"]:
		var ip: Vector2 = it["pos"]
		var bob := sin(st * 4.0 + ip.x * 0.1) * 3.0
		ci.draw_circle(ip, 22.0, Color(1, 1, 0.8, 0.12 + 0.06 * sin(st * 5.0 + ip.y)))
		draw_sv_item(ci, ip + Vector2(0, bob), it["m"], 1.7)
	# ---- crates and junk ----
	var dr: Dictionary = salv["drag"]
	for o in salv["objs"]:
		draw_sv_obj(ci, o, yp, mp, dr.has("obj") and is_same(dr["obj"], o))
	# ---- scrap-mites ----
	for e in salv["enemies"]:
		draw_sv_enemy(ci, e)
	# ---- you ----
	# (a faint dashed ring shows how far you can reach)
	for k in 36:
		if k % 2 == 0:
			var a0 := k * TAU / 36.0 + st * 0.2
			ci.draw_arc(yp, SV_REACH, a0, a0 + TAU / 36.0, 4, Color(1, 1, 1, 0.12), 2.0)
	draw_sv_you(ci, you, pc)
	# ---- shots and sparks ----
	for s in salv["shots"]:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var f := float(s["t"]) / 0.14
		ci.draw_line(a, b, Color(0.4, 0.85, 1.0, 0.5 * f), 10.0)
		ci.draw_line(a, b, Color(0.9, 1.0, 1.0, f), 3.0)
	for f in salv["sfx"]:
		ci.draw_rect(Rect2((f["pos"] as Vector2) - Vector2(2.5, 2.5), Vector2(5, 5)), Color(f["col"], clampf(float(f["life"]) * 2.0, 0.0, 1.0)))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# floating text (screen space so it stays readable)
	for tx in salv["texts"]:
		ctext(ci, xf * (tx["pos"] as Vector2), tx["s"], int(17 * u), Color(tx["col"], minf(1.0, float(tx["t"]) * 1.5)))
	# what E would do right now
	var use := sv_usable() if salv["end"] == "" else {}
	if not use.is_empty():
		var up: Vector2 = al if use.has("airlock") else use["pos"]
		var label := "E  Go home" if use.has("airlock") else ("E  Open the vault" if use["k"] == "vault" else "E  Open")
		var lp := xf * (up + (Vector2(30, 84) if use.has("airlock") else Vector2(0, -50 if use["k"] == "vault" else -38)))
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * u)).x + 18 * u
		ci.draw_rect(Rect2(lp - Vector2(lw * 0.5, 15 * u), Vector2(lw, 22 * u)), Color(0.02, 0.05, 0.1, 0.85))
		ci.draw_rect(Rect2(lp - Vector2(lw * 0.5, 15 * u), Vector2(lw, 22 * u)), Color(0.6, 1.0, 0.7, 0.8), false, 1.5)
		ctext(ci, lp, label, int(14 * u), Color(0.8, 1.0, 0.85))
	# crosshair
	if salv["end"] == "" and mouse.y > 66 * u:
		var cc := Color(1, 1, 1, 0.85)
		ci.draw_arc(mouse, 8 * u, 0, TAU, 20, cc, 1.5, true)
		for k in 4:
			var cd := Vector2.from_angle(k * PI / 2.0)
			ci.draw_line(mouse + cd * 5 * u, mouse + cd * 12 * u, cc, 1.5)
	# what will a click do? a small hint next to the mouse
	var hint := sv_hover_hint(mp, yp)
	if hint != "" and salv["end"] == "":
		text(ci, mouse + Vector2(18, 26) * u, hint, int(13 * u), Color(1, 1, 0.85, 0.9))

	# hurt: red edges
	var hurt := float(you["hurt"])
	var low := 1.0 - clampf(float(salv["hp"]) / SV_HP, 0.0, 1.0)
	if hurt > 0.0 or low > 0.5:
		var a := maxf(hurt * 1.2, (low - 0.5) * 0.8 * (0.7 + 0.3 * sin(st * 6.0)))
		for k in 4:
			var w := (40.0 - k * 9.0) * u
			ci.draw_rect(Rect2(0, 0, size.x, w), Color(0.8, 0, 0, a * 0.18))
			ci.draw_rect(Rect2(0, size.y - w, size.x, w), Color(0.8, 0, 0, a * 0.18))
			ci.draw_rect(Rect2(0, 0, w, size.y), Color(0.8, 0, 0, a * 0.18))
			ci.draw_rect(Rect2(size.x - w, 0, w, size.y), Color(0.8, 0, 0, a * 0.18))

	draw_sv_bar(ci, size, u)

	# entering and leaving
	var fade := 1.0 - float(salv["fade"])
	if salv["end"] != "":
		fade = clampf(1.0 - (float(salv["end_t"]) - 0.6) / 1.4, 0.0, 1.0)
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, fade * 0.9))
		var msg := "Flying home with your loot..."
		var mcol := Color("b9f6ca")
		if salv["end"] == "hurt":
			msg = "Knocked out! Your crew drags you home... (half the loot is lost)"
			mcol = Color("ff8a80")
		elif salv["end"] == "air":
			msg = "Out of air! Your crew drags you home... (half the loot is lost)"
			mcol = Color("ffab91")
		ctext(ci, size * 0.5, msg, int(24 * u), Color(mcol, fade))
	elif fade > 0.0:
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, fade))
		ctext(ci, size * 0.5, "Docking with the satellite...", int(24 * u), Color(1, 1, 1, fade))


## The top bar: title, air, health, what is in your bag, your planet, and the leave button.
func draw_sv_bar(ci: CanvasItem, size: Vector2, u: float) -> void:
	var r := Rect2(8 * u, 6 * u, size.x - 16 * u, 58 * u)
	panel(ci, r, 0.88)
	var x := r.position.x + 14 * u
	text(ci, Vector2(x, r.position.y + 24 * u), "INSIDE A BROKEN SATELLITE", int(16 * u), Color("80d8ff"))
	var air := clampf(float(salv["air"]) / SV_AIR, 0.0, 1.0)
	var hp := clampf(float(salv["hp"]) / SV_HP, 0.0, 1.0)
	text(ci, Vector2(x, r.position.y + 47 * u), "Air", int(12 * u), Color(1, 1, 1, 0.7))
	bar(ci, Rect2(x + 30 * u, r.position.y + 37 * u, 100 * u, 12 * u), air, Color("4fc3f7") if air > 0.25 else Color("ff7043"))
	text(ci, Vector2(x + 142 * u, r.position.y + 47 * u), "Health", int(12 * u), Color(1, 1, 1, 0.7))
	bar(ci, Rect2(x + 190 * u, r.position.y + 37 * u, 100 * u, 12 * u), hp, hp_col(hp))
	# the bag
	var bx := x + 320 * u
	text(ci, Vector2(bx, r.position.y + 24 * u), "Bag:", int(14 * u), Color(1, 1, 1, 0.75))
	var bag: Dictionary = salv["bag"]
	var cx := bx + 40 * u
	var any := false
	for m in MAT_ORDER:
		if int(bag.get(m, 0)) > 0:
			mat_icon(ci, Vector2(cx + 8 * u, r.position.y + 19 * u), 1.1 * u, m)
			text(ci, Vector2(cx + 20 * u, r.position.y + 25 * u), str(int(bag[m])), int(15 * u), (MATS[m]["color"] as Color).lightened(0.3))
			cx += 52 * u
			any = true
	if int(bag.get("energy", 0)) > 0:
		bolt(ci, Vector2(cx + 6 * u, r.position.y + 15 * u), 1.0 * u, Color("ffd54f"))
		text(ci, Vector2(cx + 18 * u, r.position.y + 25 * u), str(int(bag["energy"])), int(15 * u), Color("ffe082"))
		cx += 58 * u
		any = true
	if int(bag.get("food", 0)) > 0:
		apple(ci, Vector2(cx + 6 * u, r.position.y + 14 * u), 0.9 * u)
		text(ci, Vector2(cx + 18 * u, r.position.y + 25 * u), str(int(bag["food"])), int(15 * u), Color("c5e1a5"))
		cx += 52 * u
		any = true
	for id in salv["bag_tech"]:
		text(ci, Vector2(cx, r.position.y + 25 * u), TECH[id]["name"], int(14 * u), Color("80d8ff"))
		cx += font.get_string_size(TECH[id]["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * u)).x + 14 * u
		any = true
	if not any:
		text(ci, Vector2(cx, r.position.y + 25 * u), "empty", int(14 * u), Color(1, 1, 1, 0.4))
	# your planet back home
	var p: Planet = salv["p"]
	var under_fire := clock - p.last_hit_t < 3.0
	var hx := bx
	text(ci, Vector2(hx, r.position.y + 47 * u), "Your planet:", int(12 * u), Color(1, 1, 1, 0.7))
	bar(ci, Rect2(hx + 78 * u, r.position.y + 37 * u, 90 * u, 12 * u), p.hp_frac(), hp_col(p.hp_frac()))
	if under_fire:
		text(ci, Vector2(hx + 178 * u, r.position.y + 47 * u), "UNDER ATTACK!  (F fire back, R repair)", int(12 * u), Color(1, 0.35, 0.3, 0.6 + 0.4 * sin(t * 8.0)))
	# leave
	var lr := Rect2(r.end.x - 170 * u, r.position.y + 10 * u, 156 * u, 38 * u)
	button(ci, lr, "LEAVE  (%s)" % key_name("light"), "sv_leave", null, salv["end"] == "", Color("66bb6a"), int(16 * u))
	ui_buttons.append({"r": Rect2(0, 0, size.x, r.end.y), "id": "block", "arg": null, "on": false})
	# hint line under the bar
	if float(salv["msg_t"]) > 0.0:
		var a := minf(1.0, float(salv["msg_t"]))
		var w := font.get_string_size(salv["msg"], HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * u)).x + 30 * u
		ci.draw_rect(Rect2(size.x / 2.0 - w / 2.0, r.end.y + 8 * u, w, 28 * u), Color(0.02, 0.04, 0.1, 0.8 * a))
		ctext(ci, Vector2(size.x / 2.0, r.end.y + 28 * u), salv["msg"], int(16 * u), Color(1, 0.95, 0.7, a))


## What the mouse is on, for the little hint next to it.
func sv_hover_hint(mp: Vector2, yp: Vector2) -> String:
	for o in salv["objs"]:
		var r := sv_obj_rect(o)
		if r.grow(6.0).has_point(mp):
			if o["k"] == "wood":
				return "Wood: shoot to break"
			return "Metal: right click and drag" if sv_dist(yp, r) <= SV_REACH else "Metal box (move closer)"
	for b in salv["boxes"]:
		if sv_box_rect(b).grow(8.0).has_point(mp):
			if b["done"]:
				return "Empty"
			return "%s: open" % key_name("use") if sv_dist(yp, sv_box_rect(b)) <= SV_REACH else "Move closer to open"
	return ""


## A gap in the wall with a frame around it. Nothing shuts it except a box standing in it.
func draw_sv_door(ci: CanvasItem, d: Dictionary) -> void:
	var c: Vector2 = d["c"]
	var vert: bool = d["vert"]
	var dr := sv_door_rect(d)
	ci.draw_rect(dr.grow(1.0), SV_FLOOR)
	ci.draw_rect(dr.grow(1.0), Color(0, 0, 0, 0.18))
	var along := Vector2(0, 1) if vert else Vector2(1, 0)
	var across := Vector2(1, 0) if vert else Vector2(0, 1)
	for sgn in [-1.0, 1.0]:
		var edge: Vector2 = c + along * sgn * (SV_DOOR_W * 0.5 + 5.0)
		var post := Rect2(edge - along * 5.0 - across * 23.0, along * 10.0 + across * 46.0)
		ci.draw_rect(post, Color("546e7a"))
		ci.draw_rect(post, Color("263238"), false, 2.0)
	var lc := Color(1.0, 0.3, 0.2) if sv_door_blocked(d) else Color(0.3, 1.0, 0.4)
	var lp: Vector2 = c - along * (SV_DOOR_W * 0.5 + 5.0)
	ci.draw_circle(lp, 7.0, Color(lc, 0.3))
	ci.draw_circle(lp, 3.5, lc)


## Boxes are drawn exactly as big as their hitbox.
func draw_sv_obj(ci: CanvasItem, o: Dictionary, yp: Vector2, mp: Vector2, dragging: bool) -> void:
	var r := sv_obj_rect(o)
	var wood: bool = o["k"] == "wood"
	ci.draw_rect(Rect2(r.position + Vector2(7, 9), r.size), Color(0, 0, 0, 0.28))
	if wood:
		var body := Color("a9784e")
		ci.draw_rect(r, body.darkened(0.25))
		var n := 4
		for k in n:
			var ph := (r.size.y - 8.0) / n
			var pl := Rect2(r.position.x + 4.0, r.position.y + 4.0 + k * ph, r.size.x - 8.0, ph - 2.0)
			ci.draw_rect(pl, body.lightened(0.06 * ((k * 7) % 3)))
			ci.draw_line(pl.position + Vector2(6, ph * 0.5), pl.position + Vector2(pl.size.x * 0.7, ph * 0.45), Color(0.3, 0.17, 0.08, 0.35), 1.5)
		var w := 9.0
		for x in [r.position.x, r.end.x - w]:
			ci.draw_rect(Rect2(x, r.position.y, w, r.size.y), body.darkened(0.35))
			for y in [r.position.y + 7.0, r.end.y - 7.0]:
				ci.draw_circle(Vector2(x + w * 0.5, y), 1.8, Color("cfd8dc"))
		ci.draw_line(r.position + Vector2(w, r.size.y - 5), Vector2(r.end.x - w, r.position.y + 5), body.darkened(0.4), 8.0)
		ci.draw_rect(r, Color("3e2723"), false, 3.0)
		# cracks: more with every hit
		var hits := SV_WOOD_HP - int(o["hp"])
		for k in hits * 3:
			var a := float(k) * 2.2 + r.size.x
			var p0 := r.get_center() + Vector2.from_angle(a) * r.size.x * 0.08
			var p1 := r.get_center() + Vector2.from_angle(a + 0.3) * r.size.x * 0.26
			var p2 := r.get_center() + Vector2.from_angle(a - 0.05) * r.size.x * 0.45
			ci.draw_polyline(PackedVector2Array([p0, p1, p2]), Color(0.1, 0.05, 0.02, 0.9), 3.0)
	else:
		var body := Color("607d8b")
		ci.draw_rect(r, body.darkened(0.3))
		ci.draw_rect(r.grow(-6.0), body)
		ci.draw_rect(Rect2(r.position + Vector2(6, 6), Vector2(r.size.x - 12, r.size.y * 0.3)), body.lightened(0.15))
		# pressed ribs along the long side
		var tall := r.size.y > r.size.x
		var ln := r.size.y if tall else r.size.x
		var n := int(ln / 22.0)
		for k in range(1, n):
			var f := k * ln / n
			if tall:
				ci.draw_line(r.position + Vector2(10, f), r.position + Vector2(r.size.x - 10, f), body.darkened(0.3), 3.0)
			else:
				ci.draw_line(r.position + Vector2(f, 10), r.position + Vector2(f, r.size.y - 10), body.darkened(0.3), 3.0)
		# hazard stripe across the middle
		var c := r.get_center()
		var half := r.size.x * 0.5 - 8.0
		ci.draw_rect(Rect2(c - Vector2(half, 7), Vector2(half * 2.0, 14)), Color("ffca28"))
		var k := 0
		while (k + 1) * 14.0 < half * 2.0:
			if k % 2 == 0:
				var sx := c.x - half + k * 14.0
				ci.draw_colored_polygon(PackedVector2Array([Vector2(sx + 6, c.y - 7), Vector2(sx + 14, c.y - 7), Vector2(sx + 8, c.y + 7), Vector2(sx, c.y + 7)]), Color("212121"))
			k += 1
		for corner in [r.position, Vector2(r.end.x - 13, r.position.y), Vector2(r.position.x, r.end.y - 13), r.end - Vector2(13, 13)]:
			ci.draw_rect(Rect2(corner, Vector2(13, 13)), Color("b0bec5"))
			ci.draw_circle(corner + Vector2(6.5, 6.5), 2.5, Color("546e7a"))
		ci.draw_rect(r, Color("1c262b"), false, 3.0)
	if float(o["hurt"]) > 0.0:
		ci.draw_rect(r, Color(1, 1, 1, 0.45))
	if dragging or r.grow(6.0).has_point(mp):
		var near := sv_dist(yp, r) <= SV_REACH
		var hc := Color("ff8a65") if wood else (Color(1, 0.9, 0.4) if near or dragging else Color(1, 1, 1, 0.35))
		ci.draw_rect(r.grow(4.0), hc, false, 3.0)


func draw_sv_box(ci: CanvasItem, b: Dictionary, yp: Vector2, mp: Vector2) -> void:
	var pos: Vector2 = b["pos"]
	var vault: bool = b["k"] == "vault"
	var sz := Vector2(96, 70) if vault else Vector2(64, 44)
	var hs := sz * 0.5
	var op := float(b["open"])
	ci.draw_rect(Rect2(pos - hs + Vector2(5, 7), sz), Color(0, 0, 0, 0.35))
	var body := Color("37474f") if vault else Color("455a64")
	ci.draw_rect(Rect2(pos - hs, sz), body)
	ci.draw_rect(Rect2(pos - hs, sz), Color("ffca28") if vault else Color("263238"), false, 3.0)
	if b["done"]:
		ci.draw_rect(Rect2(pos - hs + Vector2(6, 6), sz - Vector2(12, 12)), Color("101418"))
	# the lid lifts as it opens
	var lid := Rect2(pos - hs - Vector2(0, op * 14.0), Vector2(sz.x, sz.y * 0.42))
	ci.draw_rect(lid, body.lightened(0.15))
	ci.draw_rect(lid, Color(0, 0, 0, 0.4), false, 2.0)
	if vault:
		var dial := pos + Vector2(0, 8)
		ci.draw_circle(dial, 16.0, Color("90a4ae"))
		for k in 8:
			var a := k * TAU / 8.0 + op * 12.0
			ci.draw_line(dial + Vector2.from_angle(a) * 10.0, dial + Vector2.from_angle(a) * 15.0, Color("37474f"), 2.0)
		ci.draw_circle(pos, 60.0, Color(1.0, 0.85, 0.3, 0.06 + 0.04 * sin(salv["t"] * 3.0)))
	var lc := Color(0.3, 1.0, 0.4) if b["done"] else Color(1.0, 0.3, 0.25)
	ci.draw_circle(pos + Vector2(hs.x - 9, -hs.y + 9), 4.0, lc)
	if b["opening"] and not b["done"]:
		ci.draw_arc(pos, hs.x + 12.0, -PI / 2.0, -PI / 2.0 + TAU * op, 32, Color(1, 0.9, 0.4), 4.0)
	var hov := sv_box_rect(b).grow(8.0).has_point(mp)
	if hov and not b["done"]:
		ci.draw_rect(Rect2(pos - hs, sz).grow(5.0), Color(1, 0.9, 0.4, 0.9) if sv_dist(yp, sv_box_rect(b)) <= SV_REACH else Color(1, 1, 1, 0.35), false, 2.5)


func draw_sv_item(ci: CanvasItem, pos: Vector2, m: String, s: float) -> void:
	if MATS.has(m):
		mat_icon(ci, pos, s, m)
	elif m == "energy":
		bolt(ci, pos - Vector2(0, 8) * s, s * 1.3, Color("ffd54f"))
	elif m == "food":
		apple(ci, pos - Vector2(0, 6) * s, s * 1.1)
	else:   # a tech chip
		ci.draw_rect(Rect2(pos - Vector2(9, 9) * s, Vector2(18, 18) * s), Color("1565c0"))
		ci.draw_rect(Rect2(pos - Vector2(5, 5) * s, Vector2(10, 10) * s), Color("80d8ff"))
		for k in 3:
			var o := (k - 1) * 5.0 * s
			ci.draw_line(pos + Vector2(o, -9 * s), pos + Vector2(o, -13 * s), Color("b0bec5"), 1.5 * s)
			ci.draw_line(pos + Vector2(o, 9 * s), pos + Vector2(o, 13 * s), Color("b0bec5"), 1.5 * s)
		ci.draw_circle(pos, 20.0 * s, Color(0.5, 0.85, 1.0, 0.12))


func draw_sv_enemy(ci: CanvasItem, e: Dictionary) -> void:
	var pos: Vector2 = e["pos"]
	var r: float = e["r"]
	var face: float = e["face"]
	var an: float = e["anim"]
	var born := clampf(1.0 - float(e["born"]) / 0.6, 0.15, 1.0)
	r *= born
	var flash := float(e["hurt"]) > 0.0
	var dir := 1.0 if cos(face) >= 0.0 else -1.0
	if e["k"] == "mite":
		# a scrap-mite seen from the side: rusty shell in segments, six jointed legs, glowing eyes
		var body := Color.WHITE if flash else Color("8d4a2b")
		for k in 3:
			for sgn in [-1.0, 1.0]:
				var hip := pos + Vector2((k - 1) * r * 0.55 * dir, r * 0.2)
				var swing := sin(an * 1.5 + k * 2.0 + (0.0 if sgn > 0 else PI)) * 0.5
				var knee := hip + Vector2(sgn * r * 0.5 + swing * r * 0.3, -r * 0.35)
				var foot := knee + Vector2(sgn * r * 0.35, r * 0.95)
				ci.draw_polyline(PackedVector2Array([hip, knee, foot]), Color("3e2723") if sgn > 0 else Color("2b1b16"), 3.0, true)
		ci.draw_colored_polygon(Art.ellipse(pos, r * 1.15, r * 0.75, 18), body.darkened(0.25))
		ci.draw_colored_polygon(Art.ellipse(pos + Vector2(0, -r * 0.12), r * 1.0, r * 0.55, 18), body)
		for k in 3:
			var sx := pos.x + (k - 1) * r * 0.5
			ci.draw_arc(Vector2(sx, pos.y), r * 0.6, PI * 1.15, PI * 1.85, 8, body.darkened(0.4), 2.0)
		ci.draw_colored_polygon(Art.ellipse(pos + Vector2(-r * 0.3, -r * 0.35), r * 0.45, r * 0.15, 10), Color(1, 1, 1, 0.25))
		var head := pos + Vector2(r * 1.0 * dir, -r * 0.1)
		ci.draw_circle(head, r * 0.45, body.darkened(0.15))
		ci.draw_line(head, head + Vector2(r * 0.6 * dir, -r * 0.8 + sin(an * 2.0) * 2.0), Color("3e2723"), 2.0)
		ci.draw_line(head, head + Vector2(r * 0.9 * dir, -r * 0.5 + cos(an * 2.0) * 2.0), Color("3e2723"), 2.0)
		ci.draw_circle(head + Vector2(r * 0.2 * dir, -r * 0.08), r * 0.2, Color(1.0, 0.25, 0.1))
		ci.draw_circle(head + Vector2(r * 0.2 * dir, -r * 0.08), r * 0.38, Color(1.0, 0.25, 0.1, 0.25))
		ci.draw_line(head + Vector2(r * 0.35 * dir, r * 0.2), head + Vector2(r * 0.55 * dir, r * 0.35), Color("212121"), 2.5)
	else:
		# a scrap drone: a little saucer with spinning rotors and a red eye
		var bodyc := Color.WHITE if flash else Color("546e7a")
		for sgn in [-1.0, 1.0]:
			var rp := pos + Vector2(sgn * r * 1.1, -r * 0.5)
			ci.draw_line(pos + Vector2(sgn * r * 0.6, -r * 0.2), rp, Color("37474f"), 3.0)
			var spin := absf(sin(an * 8.0 + sgn))
			ci.draw_colored_polygon(Art.ellipse(rp + Vector2(0, -3), r * 0.7 * spin + 2.0, 2.0, 8), Color(0.8, 0.85, 0.9, 0.6))
			ci.draw_circle(rp, 2.5, Color("263238"))
		ci.draw_colored_polygon(Art.ellipse(pos, r * 1.1, r * 0.45, 20), bodyc.darkened(0.3))
		ci.draw_colored_polygon(Art.ellipse(pos + Vector2(0, -r * 0.1), r * 1.0, r * 0.3, 20), bodyc)
		ci.draw_colored_polygon(Art.ellipse(pos + Vector2(0, -r * 0.35), r * 0.55, r * 0.4, 16), bodyc.lightened(0.15))
		var eye := pos + Vector2(r * 0.45 * dir, -r * 0.05)
		ci.draw_circle(eye, r * 0.28, Color("1a1a1a"))
		ci.draw_circle(eye, r * 0.17, Color(1.0, 0.15 + 0.15 * sin(an), 0.1))
		ci.draw_circle(eye, r * 0.45, Color(1.0, 0.2, 0.1, 0.2))
		for k in 4:
			ci.draw_circle(pos + Vector2((k - 1.5) * r * 0.45, r * 0.32), 2.0, Color(0.3, 1.0, 0.5, 0.5 + 0.5 * sin(an * 3.0 + k)))
	if float(e["hp"]) < (4.0 if e["k"] == "drone" else 2.0):
		ci.draw_rect(Rect2(pos + Vector2(-r, -r - 14), Vector2(2 * r, 5)), Color(0, 0, 0, 0.6))
		ci.draw_rect(Rect2(pos + Vector2(-r, -r - 14), Vector2(2 * r * float(e["hp"]) / (4.0 if e["k"] == "drone" else 2.0), 5)), Color("ff5252"))

func draw_sv_you(ci: CanvasItem, you: Dictionary, pc: Color) -> void:
	var pos: Vector2 = you["pos"]
	var face: float = you["aim"]
	var aim := face
	var st: float = salv["t"]
	var moving: bool = you["moving"]
	var vel: Vector2 = you["vel"]
	var dir := 1.0 if cos(face) >= 0.0 else -1.0
	var flash := float(you["hurt"]) > 0.0
	# floating: a slow bob, and a tilt toward where you are flying
	var bob := Vector2(0, sin(st * 2.0) * 4.0)
	var tilt := (vel.x / SV_SPEED * 0.2) if moving else sin(st * 0.8) * 0.06
	var feet := pos + bob + Vector2(0, 40)
	var sc := 5.0
	# jetpack flame while moving
	var pack := pos + bob + Vector2(-dir * 18.0, -2.0)
	ci.draw_rect(Rect2(pack - Vector2(10, 22), Vector2(20, 36)), pc.darkened(0.35))
	ci.draw_rect(Rect2(pack - Vector2(10, 22), Vector2(20, 6)), pc.lightened(0.1))
	ci.draw_rect(Rect2(pack + Vector2(-6, 14), Vector2(12, 8)), Color("455a64"))
	if moving:
		var fl := 26.0 + 10.0 * absf(sin(st * 30.0))
		ci.draw_colored_polygon(PackedVector2Array([pack + Vector2(-6, 22), pack + Vector2(0, 22 + fl), pack + Vector2(6, 22)]), Color(1.0, 0.55, 0.15, 0.85))
		ci.draw_colored_polygon(PackedVector2Array([pack + Vector2(-3, 22), pack + Vector2(0, 22 + fl * 0.6), pack + Vector2(3, 22)]), Color(1.0, 0.95, 0.7))
		ci.draw_circle(pack + Vector2(0, 26), 10.0, Color(1.0, 0.6, 0.2, 0.25))
	var col := pc.lerp(Color("aed581"), 0.4)
	if flash:
		col = Color(1, 0.5, 0.5)
	var base_xf := sv_screen_xf(get_viewport().get_visible_rect().size)
	Art.draw_alien(ci, base_xf * Transform2D(tilt, Vector2(dir, 1.0) * sc, 0.0, feet), "explorer", col, st * 1.4, moving, fposmod(st, 3.5) < 0.12, 0.6, false, 1.0)
	ci.draw_set_transform_matrix(base_xf)
	# space helmet: a glass bubble over the head
	var head := feet + Vector2(0, -13.0 * sc).rotated(tilt)
	ci.draw_circle(head, 25.0, Color(0.6, 0.9, 1.0, 0.12))
	ci.draw_arc(head, 25.0, 0, TAU, 32, Color(0.75, 0.95, 1.0, 0.55), 2.5, true)
	ci.draw_arc(head, 20.0, PI * 1.1, PI * 1.5, 10, Color(1, 1, 1, 0.6), 3.0, true)
	ci.draw_rect(Rect2(head + Vector2(-16, 21), Vector2(32, 6)), Color("90a4ae"))
	# blaster arm pointing where you aim
	var af := Vector2.from_angle(aim)
	var shoulder := feet + Vector2(0, -7.5 * sc).rotated(tilt)
	var gun := shoulder + af * 30.0
	ci.draw_line(shoulder, gun, col.darkened(0.2), 7.0)
	ci.draw_circle(gun, 5.0, col.lightened(0.2))
	var gp := PackedVector2Array([gun - af * 6.0 + af.orthogonal() * 5.0, gun + af * 18.0 + af.orthogonal() * 3.0, gun + af * 18.0 - af.orthogonal() * 3.0, gun - af * 6.0 - af.orthogonal() * 5.0])
	ci.draw_colored_polygon(gp, Color("37474f"))
	ci.draw_line(gun + af * 2.0, gun + af * 16.0, Color("607d8b"), 2.0)
	ci.draw_circle(gun + af * 18.0, 3.0, Color("80d8ff"))
	ci.draw_circle(gun + af * 18.0, 6.0, Color(0.5, 0.85, 1.0, 0.3 + 0.2 * sin(st * 6.0)))


## One room seen from the side: a shaded back wall with panels, pipes along the top, a console,
## a porthole when the room is at the outer hull, flickering ceiling lights and a floor grate.
func draw_sv_room(ci: CanvasItem, i: int, r: Rect2, st: float) -> void:
	var seed := float(i) * 13.7
	var flick := 1.0
	if i % 2 == 1:
		flick = 0.55 + 0.45 * absf(sin(st * 7.0 + i * 3.0) * sin(st * 2.3 + i))
	# back wall, darker toward the floor
	var bands := 8
	for k in bands:
		var bh := r.size.y / bands
		var l := 0.36 - k * 0.022
		ci.draw_rect(Rect2(r.position.x, r.position.y + k * bh, r.size.x, bh + 0.5), Color(l * 0.62, l * 0.68, l * 0.8))
	# wall panels with seams and bolts
	var pw := 96.0
	var x := r.position.x
	var col_i := 0
	while x < r.end.x - 1.0:
		var w := minf(pw, r.end.x - x)
		ci.draw_line(Vector2(x, r.position.y + 70.0), Vector2(x, r.end.y - 40.0), Color(0, 0, 0, 0.35), 2.0)
		ci.draw_line(Vector2(x + 2.0, r.position.y + 70.0), Vector2(x + 2.0, r.end.y - 40.0), Color(1, 1, 1, 0.05), 1.0)
		ci.draw_circle(Vector2(x + 10.0, r.position.y + 82.0), 2.0, Color(0.6, 0.65, 0.75, 0.4))
		ci.draw_circle(Vector2(x + 10.0, r.end.y - 52.0), 2.0, Color(0.6, 0.65, 0.75, 0.4))
		if fposmod(seed + col_i * 1.7, 3.0) < 1.0:
			ci.draw_rect(Rect2(x + 18.0, r.position.y + 170.0, w - 36.0, 44.0), Color(0, 0, 0, 0.15))
		x += pw
		col_i += 1
	ci.draw_line(Vector2(r.position.x, r.position.y + 70.0), Vector2(r.end.x, r.position.y + 70.0), Color(0, 0, 0, 0.4), 2.0)
	# pipes along the top with joints and a valve
	for k in 2:
		var py := r.position.y + 34.0 + k * 18.0
		var pc := Color("6d7b8a") if k == 0 else Color("8d6e52")
		ci.draw_line(Vector2(r.position.x, py), Vector2(r.end.x, py), pc.darkened(0.4), 12.0)
		ci.draw_line(Vector2(r.position.x, py - 2.0), Vector2(r.end.x, py - 2.0), pc, 7.0)
		ci.draw_line(Vector2(r.position.x, py - 4.0), Vector2(r.end.x, py - 4.0), pc.lightened(0.3), 2.0)
		var jx := r.position.x + 60.0 + fposmod(seed * 31.0 + k * 50.0, 80.0)
		while jx < r.end.x - 20.0:
			ci.draw_rect(Rect2(jx - 6.0, py - 9.0, 12.0, 16.0), pc.darkened(0.25))
			ci.draw_rect(Rect2(jx - 6.0, py - 9.0, 12.0, 3.0), pc.lightened(0.2))
			jx += 150.0
	var vx := r.position.x + r.size.x * (0.3 + fposmod(seed, 0.4))
	ci.draw_circle(Vector2(vx, r.position.y + 52.0), 11.0, Color("c62828"))
	for k in 4:
		var va := k * PI / 2.0 + st * 0.2
		ci.draw_line(Vector2(vx, r.position.y + 52.0), Vector2(vx, r.position.y + 52.0) + Vector2.from_angle(va) * 10.0, Color("ef9a9a"), 2.0)
	# a dripping leak from a broken pipe in some rooms
	if i % 3 == 0:
		var lx := r.position.x + r.size.x * 0.72
		var ph := fposmod(st * 0.8 + seed, 1.0)
		ci.draw_circle(Vector2(lx, r.position.y + 60.0 + ph * 80.0), 3.0, Color(0.6, 0.85, 1.0, (1.0 - ph) * 0.7))
		ci.draw_circle(Vector2(lx, r.position.y + 58.0), 4.0, Color(0.6, 0.85, 1.0, 0.4))
	# porthole on outer walls: stars drift past outside
	var cells: Array = salv["cells"]
	var cell := Vector2i(int(r.position.x / SV_CELL.x), int(r.position.y / SV_CELL.y))
	var outer_left := not cells.has(cell + Vector2i(-1, 0))
	var outer_right := not cells.has(cell + Vector2i(1, 0))
	var al: Vector2 = salv["airlock"]
	var wc := Vector2(r.position.x + 90.0 if outer_left else r.end.x - 90.0, r.position.y + r.size.y * 0.42)
	if (outer_left or outer_right) and wc.distance_to(al) > 160.0:
		ci.draw_circle(wc, 50.0, Color("455a64"))
		ci.draw_circle(wc, 42.0, Color("05070e"))
		for k in 14:
			var sp := wc + Vector2(fposmod(k * 37.0 - st * 12.0 * (1 + k % 3), 80.0) - 40.0, fposmod(k * 53.0, 80.0) - 40.0)
			if sp.distance_to(wc) < 40.0:
				ci.draw_circle(sp, 1.0 + (k % 3) * 0.5, Color(0.85, 0.9, 1.0, 0.8))
		if i % 2 == 0:
			ci.draw_circle(wc + Vector2(14, 10), 13.0, Color("4fc3f7").darkened(0.2))
			ci.draw_circle(wc + Vector2(10, 6), 9.0, Color("4fc3f7"))
		ci.draw_arc(wc, 42.0, PI * 1.1, PI * 1.6, 10, Color(1, 1, 1, 0.3), 4.0)
		for k in 8:
			ci.draw_circle(wc + Vector2.from_angle(k * TAU / 8.0) * 46.0, 2.2, Color("b0bec5"))
	# a wall console with a flickering screen
	var cx := r.position.x + r.size.x * (0.55 + fposmod(seed * 0.37, 0.25)) - 50.0
	var cy := r.end.y - 140.0
	ci.draw_rect(Rect2(cx, cy, 100.0, 70.0), Color("263238"))
	ci.draw_rect(Rect2(cx + 8.0, cy + 8.0, 84.0, 40.0), Color(0.05, 0.2, 0.15, flick))
	for k in 4:
		var lw := 20.0 + fposmod(seed * 17.0 + k * 29.0 + floorf(st * 2.0) * 7.0, 50.0)
		ci.draw_line(Vector2(cx + 14.0, cy + 16.0 + k * 8.0), Vector2(cx + 14.0 + lw, cy + 16.0 + k * 8.0), Color(0.3, 1.0, 0.6, 0.6 * flick), 2.0)
	for k in 5:
		var on := fposmod(st * 1.5 + k * 0.37 + seed, 1.0) < 0.5
		ci.draw_circle(Vector2(cx + 14.0 + k * 17.0, cy + 58.0), 3.0, Color(1.0, 0.3, 0.2) if on else Color(0.3, 0.1, 0.1))
	# hanging loose cable
	var hx := r.position.x + r.size.x * 0.2
	var sway := sin(st * 0.9 + seed) * 10.0
	ci.draw_polyline(PackedVector2Array([Vector2(hx, r.position.y + 64.0), Vector2(hx + sway * 0.5, r.position.y + 110.0), Vector2(hx + sway, r.position.y + 150.0)]), Color("212121"), 3.0, true)
	if fposmod(st * 3.0 + seed, 2.0) < 0.15:
		for k in 4:
			ci.draw_line(Vector2(hx + sway, r.position.y + 150.0), Vector2(hx + sway, r.position.y + 150.0) + Vector2.from_angle(k * 1.6 + st) * 10.0, Color(1.0, 0.9, 0.5), 1.5)
	# ceiling lights with soft cones
	for k in 2:
		var lx2 := r.position.x + r.size.x * (0.28 + k * 0.44)
		ci.draw_rect(Rect2(lx2 - 40.0, r.position.y + 6.0, 80.0, 10.0), Color("37474f"))
		ci.draw_rect(Rect2(lx2 - 34.0, r.position.y + 12.0, 68.0, 5.0), Color(0.75, 0.92, 1.0, 0.85 * flick))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(lx2 - 34.0, r.position.y + 17.0), Vector2(lx2 + 34.0, r.position.y + 17.0), Vector2(lx2 + 110.0, r.end.y - 30.0), Vector2(lx2 - 110.0, r.end.y - 30.0)]), Color(0.7, 0.9, 1.0, 0.05 * flick))
	# floor grate
	var fy := r.end.y - 30.0
	ci.draw_rect(Rect2(r.position.x, fy, r.size.x, 30.0), Color("263038"))
	ci.draw_rect(Rect2(r.position.x, fy, r.size.x, 4.0), Color("78909c"))
	var gx := r.position.x + 6.0
	while gx < r.end.x - 6.0:
		ci.draw_line(Vector2(gx, fy + 6.0), Vector2(gx + 10.0, r.end.y - 2.0), Color("37474f"), 3.0)
		gx += 14.0
	ci.draw_rect(r, Color(0, 0, 0.02, (1.0 - flick) * 0.35))
	ci.draw_rect(r, Color(0, 0, 0, 0.45), false, 5.0)
