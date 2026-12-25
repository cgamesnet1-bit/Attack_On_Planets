extends "res://scripts/drawing/draw_helpers.gd"
## Drawing the background and the world: sun, planets, buildings, homes, ships, rocks, satellites.
## The space background, the sun and the planet globes are painted by shaders (see res://shaders/),
## and ships, rocks and satellites use the detailed drawings in drawing/art.gd.

const Art := preload("res://scripts/drawing/art.gd")
const SPACE_SHADER := preload("res://shaders/space.gdshader")
const SUN_SHADER := preload("res://shaders/sun.gdshader")
const PLANET_SHADER := preload("res://shaders/planet.gdshader")
const Extras := preload("res://scripts/drawing/planet_extras.gd")
const LowPaint := preload("res://scripts/drawing/low_paint.gd")
const HALO_R := 1.35

var bg_mat: ShaderMaterial = null
var sun_rect: ColorRect = null
var planet_layer: Node2D = null
var low_paint := LowPaint.new()       # the simple pictures of Low quality
var planet_nodes: Dictionary = {}
var planet_extras: Dictionary = {}   # planet -> its rings and moons


## Creates the shader background (inside bg_layer), the sun and the layer that holds the planet globes.
## Call before the "world" view is added so these draw underneath it.
func setup_fancy(bg_layer: CanvasLayer) -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_mat = ShaderMaterial.new()
	bg_mat.shader = SPACE_SHADER
	bg.material = bg_mat
	bg_layer.add_child(bg)
	add_child(low_paint)
	sun_rect = ColorRect.new()
	var sm := ShaderMaterial.new()
	sm.shader = SUN_SHADER
	sm.set_shader_parameter("core", 0.3)
	sun_rect.material = sm
	var half := SUN_R / 0.3
	sun_rect.size = Vector2(half, half) * 2.0
	sun_rect.position = -Vector2(half, half)
	sun_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sun_rect)
	planet_layer = Node2D.new()
	add_child(planet_layer)


func make_planet_node(p: Planet) -> Node2D:
	var n := Node2D.new()
	for mode in [1, 0]:
		var poly2 := Polygon2D.new()
		var m := ShaderMaterial.new()
		m.shader = PLANET_SHADER
		m.set_shader_parameter("mode", mode)
		m.set_shader_parameter("planet_r", PLANET_R)
		m.set_shader_parameter("halo_r", HALO_R)
		Looks.paint(m, p.color, int(p.look[Looks.SURFACE]))
		m.set_shader_parameter("seed", globe_seed(p.color))
		poly2.material = m
		if mode == 1:
			var hr := PLANET_R * HALO_R
			poly2.polygon = PackedVector2Array([Vector2(-hr, -hr), Vector2(hr, -hr), Vector2(hr, hr), Vector2(-hr, hr)])
		else:
			poly2.antialiased = true
		n.add_child(poly2)
	planet_layer.add_child(n)
	var ex := Extras.new(n)
	ex.set_look(p.look)
	planet_extras[p] = ex
	return n


## Which continents a planet has: the same ones in the menu as in a match.
func globe_seed(col: Color) -> float:
	return 3.0 + 21.3 * maxi(0, COLORS.find(col))


## Keeps the shader background, the sun and the planet globes in step with the game. Runs every frame.
func sync_fancy(ci: CanvasItem) -> void:
	if bg_mat == null:
		return
	var vs := ci.get_viewport_rect().size
	var cpos := cam.get_screen_center_position() if cam != null else Vector2.ZERO
	var crot := cam.rotation if cam != null else 0.0
	if state == "menu":
		# behind the menu the camera does not move, so let space drift slowly and tilt with the mouse
		cpos = Vector2(t * 40.0, t * 6.0) + (mouse - vs * 0.5) * 0.6
		crot = 0.0
	bg_mat.set_shader_parameter("cam_pos", cpos)
	bg_mat.set_shader_parameter("cam_rot", crot)
	bg_mat.set_shader_parameter("zoom", cam.zoom.x if cam != null else 1.0)
	bg_mat.set_shader_parameter("screen_size", vs)
	bg_mat.set_shader_parameter("quality", opt_quality)
	(sun_rect.material as ShaderMaterial).set_shader_parameter("quality", opt_quality)
	low_paint.space(bg_mat, opt_quality == 0)
	if state != "menu":
		low_paint.sun(sun_rect.material, opt_quality == 0)
	var hide_world: bool = state == "menu" or planets.is_empty()
	sun_rect.visible = state != "menu"
	for key in planet_nodes.keys():
		if not planets.has(key):
			planet_nodes[key].queue_free()
			planet_nodes.erase(key)
			planet_extras[key].free_nodes()
			planet_extras.erase(key)
	for p in planets:
		var n: Node2D = planet_nodes.get(p)
		if n == null:
			n = make_planet_node(p)
			planet_nodes[p] = n
		n.visible = p.alive and not hide_world and on_screen(p.pos, PLANET_R * HALO_R + 40.0)
		var ex: Extras = planet_extras[p]
		if p.alive and not hide_world and on_screen(p.pos, PLANET_R * Extras.REACH):
			ex.place(p.pos, PLANET_R, crot, -p.pos.normalized(), t)
		else:
			ex.hide()
		if not n.visible:
			continue
		low_paint.globe(n, opt_quality == 0)
		n.position = p.pos
		n.rotation = p.spin
		var surf: Polygon2D = n.get_child(1)
		if p.look_mesh == null and p.poly.size() > 2:
			surf.polygon = p.poly
			p.look_mesh = ArrayMesh.new()   # marks the outline as up to date
		var light: Vector2 = (-p.pos.normalized()).rotated(-p.spin)
		for c in n.get_children():
			var m: ShaderMaterial = (c as Polygon2D).material
			m.set_shader_parameter("light_dir", light)
			m.set_shader_parameter("cloud_rot", t * 0.01)
			m.set_shader_parameter("damage", 1.0 - p.hp_frac())
			m.set_shader_parameter("flash", p.flash)
			m.set_shader_parameter("quality", opt_quality)

## Set up in main.gd, which has the menu's planet pictures.
func menu_ball(_ci: CanvasItem, _c: Vector2, _r: float, _col: Color, _look: Array) -> void:
	pass


# =====================================================================
# Drawing: background
# =====================================================================
func draw_bg(ci: CanvasItem) -> void:
	var size := ci.get_viewport_rect().size
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color("03050c"))
	batch_begin(ci)
	var cpos := cam.position if cam != null else Vector2.ZERO
	var crot := cam.rotation if cam != null else 0.0
	var tile := size.length()
	var center := size * 0.5
	for n in nebulae:
		var bp := Vector2(float(n["x"]) * tile, float(n["y"]) * tile) - cpos * 0.01
		bp = Vector2(fposmod(bp.x, tile), fposmod(bp.y, tile)) - Vector2(tile, tile) * 0.5
		var sp := center + bp.rotated(-crot)
		var r: float = float(n["r"]) * tile * 0.5
		var nc: Color = n["col"]
		for k in 7:
			batch_dot(sp, r * (1.0 - k * 0.13), Color(nc, 0.02), 64)
	for s in stars:
		var f: float = 0.006 + s.z * 0.05
		var bp := Vector2(s.x * tile, s.y * tile) - cpos * f
		bp = Vector2(fposmod(bp.x, tile), fposmod(bp.y, tile)) - Vector2(tile, tile) * 0.5
		var sp := center + bp.rotated(-crot)
		if sp.x < -4 or sp.y < -4 or sp.x > size.x + 4 or sp.y > size.y + 4:
			continue
		var tw := 0.5 + 0.5 * sin(t * (0.6 + s.z * 2.0) + s.x * 40.0)
		var a: float = 0.2 + 0.6 * tw * (0.4 + s.z * 0.6)
		var col := Color(0.85, 0.9, 1.0, a) if int(s.x * 100) % 5 != 0 else Color(1.0, 0.85, 0.7, a)
		batch_dot(sp, 0.6 + s.z * 1.6, col, 10)
		if s.z > 0.94:
			ci.draw_line(sp - Vector2(6, 0), sp + Vector2(6, 0), Color(col, a * 0.5), 1.0)
			ci.draw_line(sp - Vector2(0, 6), sp + Vector2(0, 6), Color(col, a * 0.5), 1.0)

	batch_flush(ci)

# =====================================================================
# Drawing: the world
# =====================================================================
func draw_world(ci: CanvasItem) -> void:
	view_c = cam.get_screen_center_position() if cam != null else Vector2.ZERO
	view_r = ci.get_viewport_rect().size.length() * 0.5 / (cam.zoom.x if cam != null else 1.0)
	sync_fancy(ci)
	if state == "menu" or planets.is_empty():
		return
	var vs := ci.get_viewport_rect().size
	view_c = cam.get_screen_center_position()
	view_r = vs.length() * 0.5 / cam.zoom.x
	var lw := 1.6 / cam.zoom.x

	for br in broken:
		draw_broken_ring(ci, br, lw)

	var us := Time.get_ticks_usec()
	batch_begin(ci)
	for s in sats:
		if on_screen(s.pos, 170.0):
			draw_satellite(ci, s, lw)
	us = bench_mark("sats", us)
	# far-away (small on screen) rocks are batched into one mesh, close ones get full detail
	var lod: float = ROCK_LOD_PX * [6.0, 1.5, 1.0][opt_quality] / cam.zoom.x
	for rk in rocks:
		if on_screen(rk.pos, rk.r * 1.6):
			if rk.size() < lod:
				batch_rock(rk)
			else:
				draw_rock(ci, rk)
	batch_flush(ci)
	us = bench_mark("rocks", us)
	draw_hand_mining(ci, lw)
	for pc in pieces:
		if on_screen(pc["pos"], PLANET_R):
			draw_piece(ci, pc)
	for p in planets:
		if p.alive and on_screen(p.pos, PLANET_R + 160.0):
			draw_planet(ci, p)
	us = bench_mark("planets", us)

	# target marker
	if me != null and me.alive and me.target != null and me.target.alive:
		var tg: Planet = me.target
		var rr := PLANET_R + 120.0
		var col := Color(1, 0.3, 0.3, 0.85) if me.firing else Color(1, 0.6, 0.6, 0.6)
		for k in 4:
			var a0 := t * 0.6 + k * PI / 2.0
			ci.draw_arc(tg.pos, rr, a0, a0 + 0.6, 12, col, lw * 2.5, true)

	for s in ships:
		if s.state != "docked" and on_screen(s.pos, 80.0):
			draw_ship(ci, s)
	batch_flush(ci)   # flames of the small ones
	for bo in bolts:
		var p: Planet = bo["owner"]
		var pos: Vector2 = bo["pos"]
		if not on_screen(pos, 100.0):
			continue
		var dir: Vector2 = (bo["vel"] as Vector2).normalized()
		ci.draw_line(pos - dir * 80.0, pos, Color(p.color, 0.35), 14.0, true)
		ci.draw_line(pos - dir * 55.0, pos, Color(1, 1, 1, 0.95), 4.5, true)
		Prim.disc(ci, pos, 10.0, Color(p.color.lightened(0.5), 0.6))
		Art.glow(ci, pos, 7.0, Color(p.color.lightened(0.4), 0.8))
	draw_fx(ci)
	bench_mark("ships+fx", us)


func draw_sun(ci: CanvasItem) -> void:
	var R := SUN_R
	for k in range(12, 0, -1):
		Prim.disc(ci, Vector2.ZERO, R * (1.0 + k * 0.26), Color(1.0, 0.5, 0.12, 0.03))
	# corona streamers
	for k in 44:
		var a := k * TAU / 44.0 + t * 0.01 + sin(k * 3.7) * 0.05
		var ln := R * (0.2 + 0.25 * (0.5 + 0.5 * sin(t * 0.6 + k * 1.93)))
		var d := Vector2.from_angle(a)
		ci.draw_line(d * R * 0.92, d * (R + ln), Color(1.0, 0.75, 0.35, 0.07), 34.0)
	Prim.disc(ci, Vector2.ZERO, R, Color("e65100"))
	Prim.disc(ci, Vector2.ZERO, R * 0.97, Color("fb8c00"))
	Prim.disc(ci, Vector2.ZERO, R * 0.88, Color("ffa726"))
	Prim.disc(ci, Vector2.ZERO, R * 0.72, Color("ffb74d"))
	Prim.disc(ci, Vector2.ZERO, R * 0.5, Color(1.0, 0.86, 0.58, 0.8))
	Prim.disc(ci, Vector2.ZERO, R * 0.28, Color(1.0, 0.96, 0.8, 0.5))
	# boiling surface
	for c in sun_cells:
		var a: float = c.x + t * 0.012
		var pos: Vector2 = Vector2.from_angle(a) * c.y * R
		var fl := 0.5 + 0.5 * sin(t * (0.8 + c.z) + c.z * 30.0)
		var sz: float = 10.0 + c.z * 24.0
		var col := Color(1.0, 0.93, 0.6, 0.13 * fl) if c.z > 0.4 else Color(0.85, 0.32, 0.03, 0.16 * fl)
		Prim.disc(ci, pos, sz, col)
	# sunspots
	for i in 3:
		var a := 1.3 + i * 2.2 + t * 0.012
		var pos := Vector2.from_angle(a) * R * (0.35 + 0.18 * i)
		Prim.disc(ci, pos, 28.0 - i * 5.0, Color(0.55, 0.2, 0.02, 0.5))
		Prim.disc(ci, pos, 15.0 - i * 3.0, Color(0.3, 0.08, 0.0, 0.7))
	ci.draw_arc(Vector2.ZERO, R * 0.985, 0, TAU, 128, Color(0.75, 0.25, 0.0, 0.5), 14.0)
	# solar prominences
	for i in 5:
		var a := i * 1.37 + 0.4 + t * 0.004
		var h := 0.6 + 0.4 * sin(t * 0.35 + i * 2.0)
		var base := Vector2.from_angle(a) * R * 0.99
		var lr := (60.0 + i * 16.0) * h
		ci.draw_arc(base, lr, a - PI * 0.5, a + PI * 0.5, 20, Color(1.0, 0.42, 0.08, 0.55), 12.0, true)
		ci.draw_arc(base, lr, a - PI * 0.45, a + PI * 0.45, 20, Color(1.0, 0.8, 0.4, 0.5), 4.0, true)


const HOME_KINDS := ["house", "flats", "radio", "house", "dome"]

## Homes for the crew, on free building spots: the more workers a planet has, the bigger its town.
## Only for looks. They make way when you put a real building there.
func planet_homes(p: Planet) -> Array:
	if opt_quality == 0:
		return []
	var used := {}
	for b in p.buildings:
		used[int(b["slot"])] = true
	var want := mini(12, 3 + p.workers.size() / 2)
	var out: Array = []
	for i in NSLOT:
		if out.size() >= want:
			break
		var slot := (i * 7 + p.id * 5) % NSLOT   # 7 steps at a time spreads them around the planet
		if not used.has(slot):
			out.append({"slot": slot, "a": slot * TAU / NSLOT, "kind": HOME_KINDS[slot % HOME_KINDS.size()]})
	return out


func draw_planet(ci: CanvasItem, p: Planet) -> void:
	var R := PLANET_R
	var sun_w := (-p.pos).normalized()
	var sun_l := sun_w.rotated(-p.spin)
	var hpf := p.hp_frac()
	# the globe itself (oceans, land, clouds, night side, city lights) is painted by the planet shader.
	# On top of it: craters, dents and cracks from hits.
	ci.draw_set_transform(p.pos, p.spin, Vector2.ONE)
	for cp in p.craters:
		var cc: Color = cp[1]
		Prim.fill(ci, cp[0], Color(cc, cc.a * 0.85))
	for d in p.dents:
		var depth: float = d["depth"]
		if depth < 4.0:
			continue
		var a: float = d["a"]
		var cr := minf(depth * 0.8 + 6.0, 48.0)
		var c := Vector2.from_angle(a) * (surface_r(p, a) - cr * 0.1)
		var lit := clampf(0.5 + 0.5 * Vector2.from_angle(a).dot(sun_l), 0.15, 1.0)
		ci.draw_arc(c, cr * 0.95, a + PI * 0.6, a + PI * 1.4, 12, Color(p.land_col.lightened(0.25), 0.55 * lit), 2.5)
		ci.draw_arc(c, cr * 1.25, a + PI * 0.7, a + PI * 1.3, 12, Color(0.08, 0.06, 0.05, 0.35), 4.0)
		# little rubble around each crater
		for j in 4:
			var ra := a + PI + (j - 1.5) * 0.35
			Prim.disc(ci, c + Vector2.from_angle(ra) * cr * 1.3, 2.2, Color(0.2, 0.16, 0.13, 0.7))
		if hpf < 0.5:
			var glow := (0.5 - hpf) * 1.6 * (0.7 + 0.3 * sin(t * 3.0 + a * 5.0))
			Prim.disc(ci, c - Vector2.from_angle(a) * cr * 0.4, cr * 0.3, Color(1.0, 0.4, 0.1, glow))
			# smoke rising from burning craters
			for j in 3:
				var ph := fposmod(t * 0.35 + j / 3.0 + a, 1.0)
				var sp := c + Vector2.from_angle(a) * (ph * 70.0) + Vector2.from_angle(a + PI / 2.0) * sin(ph * 6.0 + j) * 8.0
				Prim.disc(ci, sp, 6.0 + ph * 16.0, Color(0.18, 0.16, 0.15, (1.0 - ph) * 0.35))
	for c in p.cracks:
		draw_crack(ci, p, c, Color(0.05, 0.03, 0.03, 0.95), float(c["w"]))
	# glowing cracks when badly hurt
	if hpf < 0.65:
		var g := (0.65 - hpf) / 0.65
		for c in p.cracks:
			draw_crack(ci, p, c, Color(1.0, 0.45, 0.1, g * (0.5 + 0.4 * sin(t * 4.0 + float(c["seed"])))), float(c["w"]) * 0.4)
	if p.flash > 0.0:
		Prim.fill(ci, p.poly, Color(1.0, 0.35, 0.2, p.flash * 0.22))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# far away (planet under ~60 px wide): buildings become simple blocks, in one batch
	if PLANET_R * cam.zoom.x < 60.0:
		for b in p.buildings:
			var a: float = b["a"]
			var up := Vector2.from_angle(a + p.spin)
			var base := p.pos + up * (surface_r(p, a) - 3.0)
			var dk := clampf(-up.dot(sun_w) * 0.5 + 0.05, 0.0, 0.5)
			var h := 30.0 * BSCALE * maxf(0.05, float(b["built"]))
			var side := up.orthogonal() * 24.0 * BSCALE
			batch_quad(base - side, base + side, base + side + up * h, base - side + up * h, Color("607d8b").darkened(dk))
			batch_quad(base - side + up * h * 0.75, base + side + up * h * 0.75, base + side + up * h, base - side + up * h, p.color.darkened(dk))
		for hm in planet_homes(p):
			var up := Vector2.from_angle(float(hm["a"]) + p.spin)
			var base := p.pos + up * (surface_r(p, float(hm["a"])) - 3.0)
			var h := (34.0 if hm["kind"] == "flats" else 20.0) * BSCALE
			var side := up.orthogonal() * 13.0 * BSCALE
			batch_quad(base - side, base + side, base + side + up * h, base - side + up * h, Color("b0a99f").darkened(clampf(-up.dot(sun_w) * 0.5 + 0.05, 0.0, 0.5)))
		batch_flush(ci)
	else:
		# buildings
		for b in p.buildings:
			var a: float = b["a"]
			var wa := a + p.spin
			var base := p.pos + Vector2.from_angle(wa) * (surface_r(p, a) - 3.0)
			if not on_screen(base, 90.0):
				continue
			cur_dark = clampf(-Vector2.from_angle(wa).dot(sun_w) * 0.5 + 0.05, 0.0, 0.5)
			bld_light = sun_w.rotated(-(wa + PI / 2.0))
			ci.draw_set_transform(base, wa + PI / 2.0, Vector2(BSCALE, BSCALE * maxf(0.05, float(b["built"]))))
			if b["kind"] == "pad":   # a scout ship stands on the pad while an Explorer is home
				b["home"] = p.workers.filter(func(w): return w.job == b and w.ship != null and w.ship.state == "docked").size()
			draw_building_shape(ci, b["kind"], b, p.color)
			if opt_quality > 0:
				building_extras(ci, b["kind"], b, p.color)
		# the homes your crew lives in
		for hm in planet_homes(p):
			var a: float = hm["a"]
			var wa := a + p.spin
			var base := p.pos + Vector2.from_angle(wa) * (surface_r(p, a) - 3.0)
			if not on_screen(base, 90.0):
				continue
			cur_dark = clampf(-Vector2.from_angle(wa).dot(sun_w) * 0.5 + 0.05, 0.0, 0.5)
			bld_light = sun_w.rotated(-(wa + PI / 2.0))
			ci.draw_set_transform(base, wa + PI / 2.0, Vector2(BSCALE, BSCALE))
			draw_home_shape(ci, hm["kind"], int(hm["slot"]), p.color)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	cur_dark = 0.0
	bld_light = BLD_LIGHT_DEFAULT

	# shield bubble
	var sm := shield_max(p)
	if sm > 0.0 and p.shield_hp > 0.0:
		var sa := p.shield_hp / sm
		var sr := R + 90.0
		Prim.disc(ci, p.pos, sr, Color(0.4, 0.8, 1.0, 0.035 * sa))
		ci.draw_arc(p.pos, sr, 0, TAU, 96, Color(0.55, 0.88, 1.0, 0.1 + 0.3 * sa), 3.0, true)
		for k in 3:
			var a0 := t * (0.3 + k * 0.17) + k * 2.0
			ci.draw_arc(p.pos, sr - 6.0, a0, a0 + 0.8, 16, Color(0.7, 0.95, 1.0, 0.15 * sa), 2.0, true)
		if p.shield_flash > 0.0:
			ci.draw_arc(p.pos, sr, p.shield_hit_a - 0.55, p.shield_hit_a + 0.55, 24, Color(0.85, 0.97, 1.0, p.shield_flash), 12.0, true)
	# repair welding sparkles
	if p.weld > 0.0:
		for k in 6:
			var a := t * 2.0 + k * TAU / 6.0
			Prim.disc(ci, p.pos + Vector2.from_angle(a) * (R + 10.0), 5.0 + 3.0 * sin(t * 20.0 + k), Color(0.6, 1.0, 0.7, p.weld * 0.4))
	# engines that push the planet to another lane
	if p.moving():
		var out := p.pos.normalized()
		var push := out * signf(lane_r(p.target_lane) - p.orbit_r)
		var side := push.orthogonal()
		for k in 3:
			var base := p.pos - push * (R - 10.0) + side * (k - 1) * 90.0
			var ln := 90.0 + sin(t * 30.0 + k) * 18.0
			planet_blast(ci, p, base, -push, 22.0, ln, Color(1.0, 0.55, 0.2), Color(1.0, 0.95, 0.75), 1.0)
	# big blue engines for a boost along the lane; they glow and flicker while you charge one
	var power_f := sin(PI * p.boost_t / BOOST_TIME)
	var bdir := float(p.boost_dir)
	if p.boost_t <= 0.0 and p == me and boost_hold != 0.0:
		power_f = 0.3 * absf(boost_hold) / BOOST_HOLD
		bdir = signf(boost_hold)
	if power_f > 0.0:
		var push := p.pos.normalized().orthogonal() * -bdir
		var side := push.orthogonal()
		for k in 3:
			var base := p.pos - push * (R * (0.97 if k == 1 else 0.88)) + side * (k - 1) * 105.0
			var ln := (190.0 + sin(t * 34.0 + k * 2.0) * 30.0) * power_f
			planet_blast(ci, p, base, -push, 30.0, ln, Color(0.25, 0.65, 1.0), Color(0.85, 0.97, 1.0), power_f)


## One of the big engines that push a planet, with its owner's trail. outer and inner are the usual flame colors.
func planet_blast(ci: CanvasItem, p: Planet, base: Vector2, dir: Vector2, w: float, ln: float, outer: Color, inner: Color, power: float) -> void:
	var trail := int(p.look[Looks.TRAIL])
	var tc := int(p.look[Looks.TRAIL_COL])
	if trail > 0:
		Looks.blast(ci, base, dir, w * 0.8, ln * 1.5, t, trail, tc, outer, clampf(power * 1.5, 0.0, 1.0))
		return
	if tc > 0:
		outer = Looks.trail_color(tc, outer, t, 0.0)
		inner = outer.lightened(0.7)
	var side := dir.orthogonal()
	poly(ci, [base + side * w, base - side * w, base + dir * ln], Color(outer, 0.75))
	poly(ci, [base + side * w * 0.46, base - side * w * 0.46, base + dir * ln * 0.6], Color(inner, 0.92))


func draw_crack(ci: CanvasItem, p: Planet, c: Dictionary, col: Color, w: float) -> void:
	var pts: PackedVector2Array = c["pts"]
	var amt: float = c["amt"]
	var n := pts.size()
	var segs := amt * (n - 1)
	if segs <= 0.01:
		return
	var out := PackedVector2Array()
	for i in n:
		var q: Vector2
		var last := false
		if i <= segs:
			q = pts[i]
		else:
			q = pts[i - 1].lerp(pts[i], segs - (i - 1))
			last = true
		# keep cracks inside the (dented) surface
		var lim := surface_r(p, q.angle()) - 3.0
		if q.length() > lim:
			if out.size() >= 2:
				ci.draw_polyline(out, col, w, true)
			out = PackedVector2Array()
		else:
			out.append(q)
		if last:
			break
	if out.size() >= 2:
		ci.draw_polyline(out, col, w, true)


func draw_building_shape(ci: CanvasItem, kind: String, b: Dictionary, col: Color) -> void:
	var anim: float = b.get("anim", t)
	var busy: bool = float(b.get("busy", 0.0)) > 0.0
	var slot: int = int(b.get("slot", 0))
	var day := 1.0 - clampf(cur_dark * 1.8, 0.0, 1.0)
	match kind:
		"hangar":
			# a metal dome hangar on a slab, with panel rings, a skylight, team stripe and a big door
			sground(ci, 30.0)
			var dome := PackedVector2Array()
			for i in 25:
				var a := PI + i * PI / 24.0
				dome.append(Vector2(cos(a) * 26.0, -3.0 + sin(a) * 30.0))
			spoly(ci, dome, Color("8fa3ad"))
			for ring in [0.36, 0.62, 0.84]:   # panel seams across the dome
				var pts := PackedVector2Array()
				for i in 17:
					var a := PI + i * PI / 16.0
					pts.append(Vector2(cos(a) * 26.0, -3.0 + sin(a) * 30.0 * ring))
				ci.draw_polyline(pts, Color(0.1, 0.14, 0.17, 0.45), 1.0)
			for k in 5:   # ribs
				var a := PI + (k + 1) * PI / 6.0
				ci.draw_line(Vector2(0, -3) + Vector2(cos(a) * 26.0, sin(a) * 30.0), Vector2(0, -3) + Vector2(cos(a) * 8.0, sin(a) * 9.0), Color(0.1, 0.14, 0.17, 0.35), 1.0)
			# light on the sunny side of the dome, shade on the other
			var sx := signf(bld_light.x) if absf(bld_light.x) > 0.05 else -1.0
			ci.draw_arc(Vector2(0, -3), 23.0, PI * 1.5 + sx * PI * 0.12 - 0.5, PI * 1.5 + sx * PI * 0.12 + 0.5, 12, Color(1, 1, 1, 0.3 * day), 3.0)
			ci.draw_arc(Vector2(0, -3), 26.0, PI * (1.5 - sx * 0.3) - 0.35, PI * (1.5 - sx * 0.3) + 0.35, 10, Color(0, 0, 0, 0.25), 4.0)
			ci.draw_arc(Vector2(0, -3), 26.5, PI * 1.03, PI * 1.97, 24, lit(col, 0.05), 3.0)
			# skylight on top
			var sky := Rect2(-8, -33, 16, 4)
			swin(ci, sky, true)
			# door frame and door
			var door: float = b.get("door", 0.0)
			sbox(ci, Rect2(-13, -26, 26, 23), Color("455a64"))
			ci.draw_rect(Rect2(-11, -24, 22, 21), Color("0d1418"))
			if door > 0.0:
				ci.draw_primitive(PackedVector2Array([Vector2(-10, -23), Vector2(10, -23), Vector2(10, -4), Vector2(-10, -4)]),
					PackedColorArray([Color(1.0, 0.85, 0.5, 0.15 * door), Color(1.0, 0.85, 0.5, 0.15 * door), Color(1.0, 0.75, 0.4, 0.6 * door), Color(1.0, 0.75, 0.4, 0.6 * door)]), PackedVector2Array())
			var dh := 21.0 * (1.0 - door)
			if dh > 0.5:
				sbox(ci, Rect2(-11, -24, 22, dh), Color("5f7682"), false)
				var y := -24.0 + 4.0
				while y < -24.0 + dh:
					ci.draw_line(Vector2(-11, y), Vector2(11, y), Color(0, 0, 0, 0.3), 1.0)
					ci.draw_line(Vector2(-11, y + 1.0), Vector2(11, y + 1.0), Color(1, 1, 1, 0.08 * day), 1.0)
					y += 4.0
			Art.hazard_strip(ci, Vector2(-13, -26.5), Vector2(13, -26.5), 1.6, 1.0 - cur_dark, 3.0)
			var blink := fmod(t + slot * 0.3, 1.0) < 0.5
			Prim.disc(ci, Vector2(-23, -2), 2.3, Color(1, 0.3, 0.2) if blink else Color(0.4, 0.1, 0.1))
			Prim.disc(ci, Vector2(23, -2), 2.3, Color(0.3, 1, 0.4) if not blink else Color(0.1, 0.3, 0.1))
			ci.draw_line(Vector2(7, -32), Vector2(10, -46), lit(Color("b0bec5"), 0.0), 1.5)
			Prim.disc(ci, Vector2(10, -46), 2.0, Color(1, 0.3, 0.3) if fmod(t, 1.4) < 0.3 else Color(0.5, 0.2, 0.2))
		"mill":
			# an ore mill: a riveted steel shed, a hopper on top, a brick chimney and a furnace window
			sground(ci, 26.0)
			for x in [-18, -6, 6, 18]:
				sball(ci, Vector2(x, -2), 2.4, Color("37474f"))
			sbox(ci, Rect2(-22, -31, 44, 27), Color("62788a"))
			for x in [-11.0, 0.0, 11.0]:   # panel seams
				ci.draw_line(Vector2(x, -26), Vector2(x, -5), Color(0, 0, 0, 0.28), 1.0)
				ci.draw_line(Vector2(x + 1.0, -26), Vector2(x + 1.0, -5), Color(1, 1, 1, 0.08 * day), 1.0)
			sbox(ci, Rect2(-22, -31, 44, 5), Color("455a64"))
			rivets(ci, Vector2(-21, -28.5), Vector2(21, -28.5), 8)
			ci.draw_line(Vector2(-22, -26), Vector2(22, -26), lit(col, 0.05), 2.0)
			spoly(ci, PackedVector2Array([Vector2(-14, -31), Vector2(14, -31), Vector2(20, -45), Vector2(-20, -45)]), Color("586f7c"))
			ci.draw_line(Vector2(-20, -45), Vector2(20, -45), lit(Color("a7b6be"), 0.1), 2.0)
			for k in 3:
				ci.draw_line(Vector2(-12 + k * 12, -32), Vector2(-17 + k * 17, -44), Color(0, 0, 0, 0.2), 1.0)
			if busy:
				for k in 4:
					sball(ci, Vector2(-9 + k * 6, -45 + sin(anim * 6.0 + k) * 1.5), 3.0, Color("8d8478").lightened(k * 0.05))
			# brick chimney
			scyl(ci, Rect2(-19, -58, 8, 27), Color("6d4c41"))
			for k in 8:
				var y := -56.0 + k * 3.2
				ci.draw_line(Vector2(-19, y), Vector2(-11, y), Color(0, 0, 0, 0.22), 1.0)
				var bx := -17.0 if k % 2 == 0 else -14.0
				ci.draw_line(Vector2(bx, y), Vector2(bx, y + 3.2), Color(0, 0, 0, 0.18), 1.0)
			sbox(ci, Rect2(-20.5, -60, 11, 3), Color("3e2723"))
			# furnace window
			ci.draw_rect(Rect2(-18, -18, 14, 10), lit(Color("263238"), 0.0))
			ci.draw_primitive(PackedVector2Array([Vector2(-17, -17), Vector2(-5, -17), Vector2(-5, -9), Vector2(-17, -9)]),
				PackedColorArray([Color(1.0, 0.75, 0.3, 0.95 if busy else 0.35), Color(1.0, 0.75, 0.3, 0.95 if busy else 0.35), Color(1.0, 0.35, 0.05, 0.95 if busy else 0.3), Color(1.0, 0.35, 0.05, 0.95 if busy else 0.3)]), PackedVector2Array())
			for k in 3:
				ci.draw_line(Vector2(-14 + k * 3, -17), Vector2(-14 + k * 3, -9), lit(Color("37474f"), 0.0), 1.0)
			if busy:
				ci.draw_rect(Rect2(-20, -20, 18, 14), Color(1.0, 0.5, 0.1, 0.15))
			# the big gear, shaded, with a hub
			gear(ci, Vector2(10.6, -15.4), 10.0, 8, anim * 2.0, Color(0, 0, 0, 0.35))
			gear(ci, Vector2(10, -16), 10.0, 8, anim * 2.0, lit(Color("cfd8dc"), -0.05))
			ci.draw_arc(Vector2(10, -16), 7.5, 0, TAU, 16, lit(Color("90a4ae"), 0.0), 1.5)
			sball(ci, Vector2(10, -16), 3.5, Color("546e7a"))
		"farm":
			# a crop bed of dark soil with furrows, leafy crops, and a red-capped grain silo
			ci.draw_primitive(PackedVector2Array([Vector2(-34, 3.5), Vector2(34, 3.5), Vector2(30, -1), Vector2(-30, -1)]),
				PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.4), Color(0, 0, 0, 0.4)]), PackedVector2Array())
			spoly(ci, PackedVector2Array([Vector2(-29, 1), Vector2(29, 1), Vector2(26, -6), Vector2(-26, -6)]), Color("5d4037"))
			for k in 4:
				var y := -5.0 + k * 1.5
				ci.draw_line(Vector2(-25 + k * 1.5, y), Vector2(25 - k * 1.5, y), Color(0.2, 0.12, 0.08, 0.6), 1.0)
				ci.draw_line(Vector2(-25 + k * 1.5, y + 0.7), Vector2(25 - k * 1.5, y + 0.7), Color(0.6, 0.45, 0.3, 0.25 * day), 0.6)
			ci.draw_line(Vector2(-26, -6), Vector2(26, -6), lit(Color("8d6e63"), 0.1), 1.0)
			var grow: float = b.get("grow", 0.5)
			for k in 7:
				var x := -23.0 + k * 6.3
				var h := 4.0 + 13.0 * grow * (0.8 + 0.2 * sin(k * 2.3))
				var sway := sin(t * 1.5 + k) * 1.5
				ci.draw_line(Vector2(x, -5), Vector2(x + sway, -5 - h), lit(Color("4f7d2a"), 0.0), 2.0)
				for j in 2:
					var lp := Vector2(x + sway * (0.5 + j * 0.2) + (-3.0 if j == 0 else 3.0), -5 - h * (0.5 + j * 0.2))
					ell(ci, lp + Vector2(0.4, 0.5), 3.2, 1.6, lit(Color("33691e"), 0.0), 8)
					ell(ci, lp, 3.0, 1.4, lit(Color("7cb342") if j == 0 else Color("8bc34a"), 0.05 * signf(bld_light.x) * (1.0 if j == 1 else -1.0)), 8)
				if grow > 0.7:
					sball(ci, Vector2(x + sway, -6 - h), 2.4, Color("ffca28"))
			# silo
			scyl(ci, Rect2(19, -31, 9, 30), Color("c9b8b0"))
			for y in [-24.0, -16.0, -8.0]:
				ci.draw_line(Vector2(19, y), Vector2(28, y), Color(0, 0, 0, 0.3), 1.0)
			var cap := PackedVector2Array()
			for i in 13:
				var a := PI + i * PI / 12.0
				cap.append(Vector2(23.5 + cos(a) * 5.0, -31.0 + sin(a) * 5.5))
			spoly(ci, cap, Color("c62828"))
			Prim.disc(ci, Vector2(23.5, -31) + bld_light * 2.5, 1.2, Color(1, 1, 1, 0.5 * day))
			ci.draw_line(Vector2(-29, -5), Vector2(-29, -13), lit(Color("8d6e63"), 0.0), 1.5)
			ci.draw_line(Vector2(-29, -10), Vector2(-24, -10), lit(Color("8d6e63"), 0.0), 1.0)
			sbox(ci, Rect2(-31, -15, 4, 3), col, false)
		"workshop":
			# a workshop: steel walls with panel seams, a tiled roof, lit windows, a door and a crane
			sground(ci, 25.0)
			sbox(ci, Rect2(-23, -25, 46, 23), Color("5b7380"))
			for x in [-11.5, 11.5]:
				ci.draw_line(Vector2(x, -24), Vector2(x, -3), Color(0, 0, 0, 0.25), 1.0)
			var roof := PackedVector2Array([Vector2(-26, -25), Vector2(26, -25), Vector2(19, -35), Vector2(-19, -35)])
			spoly(ci, roof, Color("3a4a52"))
			for k in 4:   # roof tiles
				var f := (k + 1) / 5.0
				ci.draw_line(Vector2(lerpf(-26, -19, f), lerpf(-25, -35, f)), Vector2(lerpf(26, 19, f), lerpf(-25, -35, f)), Color(0, 0, 0, 0.25), 1.0)
			ci.draw_line(Vector2(-26, -25), Vector2(26, -25), Color(0, 0, 0, 0.35), 1.5)
			for x in [-19, -6, 7]:
				swin(ci, Rect2(x, -20, 10, 7), busy or cur_dark > 0.22)
				ci.draw_line(Vector2(x + 5, -20), Vector2(x + 5, -13), lit(Color("37474f"), 0.0), 1.0)
			sbox(ci, Rect2(-5, -11, 10, 11), Color("2b3a42"))
			ci.draw_line(Vector2(2.5, -6), Vector2(2.5, -5), lit(Color("ffca28"), 0.0), 1.5)
			# crane: yellow steel with cross bracing
			sbox(ci, Rect2(14.5, -54, 3, 19), Color("ffb300"), false)
			sbox(ci, Rect2(-8, -55.5, 25.5, 3), Color("ffb300"), false)
			for k in 4:
				ci.draw_line(Vector2(-6 + k * 6, -55.5), Vector2(-3 + k * 6, -52.5), Color(0.4, 0.25, 0.0, 0.7), 1.0)
			var hy := -46.0 + sin(anim * 1.5) * 3.0
			ci.draw_line(Vector2(-6, -54), Vector2(-6, hy), lit(Color("90a4ae"), 0.0), 1.0)
			ci.draw_arc(Vector2(-6, hy + 2.0), 2.5, 0.0, PI * 1.3, 6, lit(Color("b0bec5"), 0.0), 1.5)
			gear(ci, Vector2(0, -30), 4.5, 6, anim, lit(col, 0.05))
			sball(ci, Vector2(0, -30), 1.6, Color("37474f"))
			if busy and fmod(t * 7.0 + slot, 1.0) < 0.5:
				for k in 3:
					Prim.disc(ci, Vector2(-10 + randf() * 8.0, -4 - randf() * 6.0), 1.2, Color(1, 0.9, 0.5))
		"cannon":
			# a laser cannon: a bolted base, a round turret and a long barrel with cooling rings
			sground(ci, 20.0)
			spoly(ci, PackedVector2Array([Vector2(-18, 0), Vector2(18, 0), Vector2(13, -12), Vector2(-13, -12)]), Color("4b5f69"))
			ci.draw_line(Vector2(-15, -5), Vector2(15, -5), lit(col, 0.05), 2.0)
			var piv := Vector2(0, -14)
			var aim: float = b.get("aim", 0.0)
			var dir := Vector2(0, -1).rotated(aim)
			var perp := dir.orthogonal()
			var rec: float = float(b.get("recoil", 0.0)) * 7.0
			var st := piv + dir * (4.0 - rec)
			var en := piv + dir * (38.0 - rec)
			# barrel: light along the sun side, dark along the other
			var sun_side := 1.0 if perp.dot(bld_light) > 0.0 else -1.0
			tri_fill(ci, PackedVector2Array([st + perp * 4.5, en + perp * 3.4, en - perp * 3.4, st - perp * 4.5]),
				PackedColorArray([lit(Color("a3b3bb"), 0.18 * sun_side), lit(Color("a3b3bb"), 0.18 * sun_side), lit(Color("a3b3bb"), -0.25 * sun_side), lit(Color("a3b3bb"), -0.25 * sun_side)]))
			ci.draw_line(st + perp * 2.0 * sun_side, en + perp * 1.6 * sun_side, Color(1, 1, 1, 0.35 * day), 1.0)
			ci.draw_polyline(PackedVector2Array([st + perp * 4.5, en + perp * 3.4, en - perp * 3.4, st - perp * 4.5, st + perp * 4.5]), Color(0.02, 0.03, 0.05, 0.5), 1.0)
			for k in 3:
				var rp := st.lerp(en, 0.35 + k * 0.12)
				ci.draw_line(rp + perp * 4.6, rp - perp * 4.6, lit(Color("546e7a"), 0.0), 2.0)
			spoly(ci, PackedVector2Array([en + perp * 5.0, en + dir * 6.0 + perp * 5.0, en + dir * 6.0 - perp * 5.0, en - perp * 5.0]), col)
			sball(ci, piv, 12.0, Color("62788a"))
			ci.draw_arc(piv, 8.5, 0, TAU, 20, Color(0, 0, 0, 0.3), 1.0)
			for k in 6:
				Prim.disc(ci, piv + Vector2.from_angle(k * TAU / 6.0) * 10.0, 0.8, lit(Color("cfd8dc"), 0.0))
			sball(ci, piv, 4.0, Color("37474f"))
			var ready := 1.0 - float(b.get("cd", 0.0)) / CANNON_RELOAD
			if ready >= 1.0:
				Prim.disc(ci, en + dir * 4.0, 5.5 + sin(t * 8.0) * 1.0, Color(col.lightened(0.5), 0.25))
				Prim.disc(ci, en + dir * 4.0, 3.5 + sin(t * 8.0) * 1.0, Color(col.lightened(0.5), 0.85))
			else:
				Prim.disc(ci, en + dir * 4.0, 2.0 + ready * 2.0, Color(col.lightened(0.3), 0.3 + 0.4 * ready))
		"pad":
			# a launch pad: steel legs, a deck with hazard stripes, a scout rocket and a radar dish
			ci.draw_primitive(PackedVector2Array([Vector2(-34, 3.5), Vector2(34, 3.5), Vector2(28, -1), Vector2(-28, -1)]),
				PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35)]), PackedVector2Array())
			for x in [-19.0, 19.0]:
				ci.draw_line(Vector2(x * 1.15, 1), Vector2(x * 0.8, -9), lit(Color("78909c"), 0.1 * signf(x) * signf(bld_light.x)), 3.0)
				ci.draw_line(Vector2(x * 1.15, 1), Vector2(x * 0.8, -9), Color(0, 0, 0, 0.3), 1.0)
			ci.draw_line(Vector2(-19, -5), Vector2(19, -5), lit(Color("607d8b"), 0.0), 1.5)
			sbox(ci, Rect2(-27, -13, 54, 5), Color("4f636d"))
			ci.draw_rect(Rect2(-27, -14, 54, 2), lit(col, 0.05))
			Art.hazard_strip(ci, Vector2(-26, -10), Vector2(26, -10), 2.0, 1.0 - cur_dark, 4.0)
			scyl(ci, Rect2(20, -34, 2.5, 21), Color("90a4ae"))
			var da := sin(t * 0.8 + slot) * 0.6 - PI * 0.5
			ci.draw_arc(Vector2(21, -37) - Vector2.from_angle(da) * 2.0, 7.0, da + PI * 0.55, da + PI * 1.45, 12, lit(Color("eceff1"), 0.0), 3.0)
			ci.draw_arc(Vector2(21, -37) - Vector2.from_angle(da) * 2.0, 5.5, da + PI * 0.6, da + PI * 1.4, 10, Color(0, 0, 0, 0.2), 1.0)
			ci.draw_line(Vector2(21, -37), Vector2(21, -37) + Vector2.from_angle(da) * 6.0, lit(Color("b0bec5"), 0.0), 1.2)
			Prim.disc(ci, Vector2(21, -37) + Vector2.from_angle(da) * 6.0, 1.2, Color(1, 0.4, 0.3))
			if int(b.get("home", 1)) > 0:
				spoly(ci, PackedVector2Array([Vector2(-14, -14), Vector2(-7, -26), Vector2(-5, -14)]), col.darkened(0.2))
				spoly(ci, PackedVector2Array([Vector2(12, -14), Vector2(5, -26), Vector2(3, -14)]), col.darkened(0.35))
				# rocket body: lit like a cylinder
				var hi := bld_light.x * 2.5
				tri_fill(ci, PackedVector2Array([Vector2(-6, -15), Vector2(-6, -36), Vector2(-1, -48), Vector2(4, -36), Vector2(4, -15)]),
					PackedColorArray([lit(Color("dfe6ea"), -0.2 - hi * 0.06), lit(Color("dfe6ea"), -0.2 - hi * 0.06), lit(Color("dfe6ea"), 0.1), lit(Color("dfe6ea"), -0.2 + hi * 0.06), lit(Color("dfe6ea"), -0.2 + hi * 0.06)]))
				ci.draw_line(Vector2(-1 + hi, -16), Vector2(-1 + hi, -44), Color(1, 1, 1, 0.45 * day), 1.5)
				ci.draw_polyline(PackedVector2Array([Vector2(-6, -15), Vector2(-6, -36), Vector2(-1, -48), Vector2(4, -36), Vector2(4, -15)]), Color(0.02, 0.03, 0.05, 0.5), 1.0)
				ci.draw_line(Vector2(-6, -22), Vector2(4, -22), lit(col, 0.05), 2.0)
				ci.draw_line(Vector2(-6, -38), Vector2(4, -38), lit(col, 0.0), 1.5)
				sball(ci, Vector2(-1, -31), 2.8, Color("4dd0e1"))
			var bl := fposmod(t * 1.4 + slot * 0.2, 1.0) < 0.5
			for x in [-26.0, 26.0]:
				Prim.disc(ci, Vector2(x, -15), 1.8, Color(0.4, 1.0, 0.6) if bl else Color(0.1, 0.3, 0.2))
		"shield":
			# a shield tower: a tapered steel mast with ribs, a coil and the glowing orb
			sground(ci, 13.0)
			spoly(ci, PackedVector2Array([Vector2(-10, -1), Vector2(10, -1), Vector2(4, -34), Vector2(-4, -34)]), Color("7d8f99"))
			ci.draw_line(Vector2(0, -2), Vector2(0, -33), Color(0, 0, 0, 0.2), 1.0)
			for y in [-8, -18, -27]:
				var hw := 9.0 - absf(float(y)) * 0.16
				sbox(ci, Rect2(-hw - 2.0, y - 1.5, hw * 2.0 + 4.0, 3.0), Color("455a64"), false)
			ci.draw_arc(Vector2(0, -36), 12.0, 0.25, PI - 0.25, 14, lit(Color("b0bec5"), 0.0), 3.0)
			ci.draw_arc(Vector2(0, -36), 12.0, 0.25, PI - 0.25, 14, Color(0, 0, 0, 0.25), 1.0)
			for k in 5:
				ci.draw_line(Vector2(-3, -36 + k * 1.2), Vector2(3, -36 + k * 1.2), lit(Color("ffb74d"), 0.0), 1.0)
			var pulse := 0.5 + 0.5 * sin(t * 3.0 + slot)
			Prim.disc(ci, Vector2(0, -42), 15.0, Color(0.5, 0.85, 1.0, 0.15 + 0.1 * pulse))
			Prim.disc(ci, Vector2(0, -42), 8.0, Color(0.55, 0.88, 1.0, 0.7 + 0.3 * pulse))
			Prim.disc(ci, Vector2(-2, -44), 3.0, Color(1, 1, 1, 0.7))
			ci.draw_line(Vector2(-6, -2), Vector2(6, -2), lit(col, 0.05), 2.0)


## One home, in the same building space as draw_building_shape (y negative is up).
func draw_home_shape(ci: CanvasItem, kind: String, seed_n: int, col: Color) -> void:
	var day := 1.0 - clampf(cur_dark * 1.8, 0.0, 1.0)
	match kind:
		"house":
			# two little houses: siding walls, shingle roofs with eaves, windows, doors, a smoking chimney
			sground(ci, 26.0)
			for k in 2:
				var x := -23.0 + k * 25.0
				var h := 14.0 + k * 4.0
				var wall := Color("e3d7cf") if k == 0 else Color("cfd8dc")
				sbox(ci, Rect2(x, -h, 20, h - 2.0), wall)
				for j in int(h / 3.0):   # siding boards
					ci.draw_line(Vector2(x + 0.5, -h + 3.0 + j * 3.0), Vector2(x + 19.5, -h + 3.0 + j * 3.0), Color(0, 0, 0, 0.1), 1.0)
				if k == 1:
					scyl(ci, Rect2(x + 13, -h - 14, 4, 12), Color("8d5a45"))
					for j in 3:
						ci.draw_line(Vector2(x + 13, -h - 12 + j * 3.5), Vector2(x + 17, -h - 12 + j * 3.5), Color(0, 0, 0, 0.25), 1.0)
					for j in 3:
						var ph := fposmod(t * 0.3 + j / 3.0 + seed_n * 0.17, 1.0)
						Prim.disc(ci, Vector2(x + 15 + sin(ph * 5.0 + j) * 2.0, -h - 15 - ph * 18.0), 1.5 + ph * 3.5, Color(0.75, 0.75, 0.8, (1.0 - ph) * 0.35))
				var roof := PackedVector2Array([Vector2(x - 3, -h + 0.5), Vector2(x + 23, -h + 0.5), Vector2(x + 10, -h - 10)])
				spoly(ci, roof, col.darkened(0.2 + k * 0.12))
				for j in 3:   # shingle rows
					var f := (j + 1) / 4.0
					ci.draw_line(Vector2(lerpf(x - 3, x + 10, f), lerpf(-h + 0.5, -h - 10, f)), Vector2(lerpf(x + 23, x + 10, f), lerpf(-h + 0.5, -h - 10, f)), Color(0, 0, 0, 0.22), 1.0)
				ci.draw_line(Vector2(x - 1, -h + 1.5), Vector2(x + 21, -h + 1.5), Color(0, 0, 0, 0.3), 1.5)
				swin(ci, Rect2(x + 3, -h + 4, 5, 5), fposmod(seed_n * 0.31 + k * 0.5, 1.0) > 0.3)
				sbox(ci, Rect2(x + 11, -9, 5, 7), Color("6d4c41"), false)
				Prim.disc(ci, Vector2(x + 15, -5.5), 0.6, lit(Color("ffca28"), 0.0))
		"flats":
			# a tall block of flats: concrete with floor lines, balconies, lots of windows, a water tank
			sground(ci, 18.0)
			sbox(ci, Rect2(-14, -50, 28, 48), Color("9aa7ae"))
			sbox(ci, Rect2(-16, -53, 32, 4), col.darkened(0.1))
			for r in 5:
				ci.draw_line(Vector2(-14, -40 + r * 9), Vector2(14, -40 + r * 9), Color(0, 0, 0, 0.2), 1.0)
				for c in 3:
					var on := fposmod(seed_n * 0.37 + r * 0.61 + c * 0.29, 1.0) > 0.35
					swin(ci, Rect2(-11 + c * 8, -47 + r * 9, 5, 5), on)
				ci.draw_line(Vector2(-15, -41.5 + r * 9), Vector2(-11, -41.5 + r * 9), lit(Color("cfd8dc"), 0.0), 1.0)
			sbox(ci, Rect2(-4, -8, 8, 6), Color("37474f"), false)
			scyl(ci, Rect2(-9, -61, 9, 8), Color("8d6e63"))
			spoly(ci, PackedVector2Array([Vector2(-10, -61), Vector2(1, -61), Vector2(-4.5, -66)]), Color("4e342e"))
			ci.draw_line(Vector2(6, -53), Vector2(6, -60), lit(Color("b0bec5"), 0.0), 1.0)
			Prim.disc(ci, Vector2(6, -60), 1.2, Color(1, 0.3, 0.25) if fposmod(t + seed_n * 0.4, 1.6) < 0.4 else Color(0.4, 0.12, 0.1))
		"radio":
			# a radio mast with a little hut
			sground(ci, 22.0)
			sbox(ci, Rect2(-18, -14, 17, 12), Color("b7c4cb"))
			sbox(ci, Rect2(-19, -17, 19, 4), col)
			swin(ci, Rect2(-14, -10, 6, 5), true)
			for sx in [-1.0, 1.0]:
				ci.draw_line(Vector2(9 + sx * 7, 0), Vector2(9, -54), lit(Color("cfd8dc"), 0.12 * sx * signf(bld_light.x)), 2.0)
				ci.draw_line(Vector2(9 + sx * 7, 0), Vector2(9, -54), Color(0, 0, 0, 0.25), 0.8)
			for k in 5:
				var hw := 7.0 * (1.0 - k * 0.19)
				ci.draw_line(Vector2(9 - hw, -k * 10.0), Vector2(9 + hw * 0.82, -(k + 1) * 10.0), lit(Color("90a4ae"), 0.0), 1.0)
				ci.draw_line(Vector2(9 + hw, -k * 10.0), Vector2(9 - hw * 0.82, -(k + 1) * 10.0), lit(Color("78909c"), 0.0), 1.0)
			sball(ci, Vector2(9, -30), 2.2, Color("eceff1"))
			var ph := fposmod(t * 0.7 + seed_n * 0.21, 1.0)
			ci.draw_arc(Vector2(9, -56), 4.0 + ph * 12.0, -PI * 0.85, -PI * 0.15, 12, Color(0.6, 0.9, 1.0, (1.0 - ph) * 0.6), 1.2)
			var on := fposmod(t + seed_n * 0.3, 1.2) < 0.4
			if on:
				Prim.disc(ci, Vector2(9, -56), 5.0, Color(1.0, 0.3, 0.25, 0.25))
			Prim.disc(ci, Vector2(9, -56), 2.5, Color(1.0, 0.3, 0.25) if on else Color(0.45, 0.15, 0.15))
		"dome":
			# a glass garden dome: shaded trees inside, a steel frame, glass that catches the light
			sground(ci, 26.0)
			for k in 3:
				var x := -11.0 + k * 11.0
				ci.draw_line(Vector2(x, -1), Vector2(x, -8), lit(Color("6d4c41"), 0.0), 2.0)
				sball(ci, Vector2(x, -11 - (k % 2) * 4), 5.5, Color("558b2f") if k % 2 == 0 else Color("7cb342"))
			var pts := PackedVector2Array()
			for k in 25:
				pts.append(Vector2.from_angle(PI + k * PI / 24.0) * Vector2(23, 25) + Vector2(0, -1))
			Prim.fill(ci, pts, Color(0.55, 0.88, 1.0, 0.16))
			for k in 3:   # frame ribs
				var a := PI + (k + 1) * PI / 4.0
				ci.draw_line(Vector2(0, -1), Vector2(0, -1) + Vector2(cos(a) * 23.0, sin(a) * 25.0), lit(Color("cfd8dc"), 0.0), 1.0)
			ci.draw_arc(Vector2(0, -1), 14.0, PI, TAU, 16, lit(Color("cfd8dc"), 0.0), 1.0)
			ci.draw_polyline(pts, lit(Color("e0e6ea"), 0.0), 1.8)
			var sx := -1.0 if bld_light.x < 0.0 else 1.0
			ci.draw_arc(Vector2(0, -1), 20.0, PI * 1.5 + sx * 0.25 - 0.45, PI * 1.5 + sx * 0.25 + 0.25, 12, Color(1, 1, 1, 0.5 * day + 0.1), 2.5)
			sbox(ci, Rect2(-25, -4, 50, 4), Color("546e7a"))
			ci.draw_line(Vector2(-25, -4), Vector2(25, -4), lit(col, 0.05), 1.5)


## Extra moving details on top of each building: lights, smoke, sparks, belts, sprinklers and energy arcs.
## Drawn in the same building space as draw_building_shape (y negative is up, away from the planet).
func building_extras(ci: CanvasItem, kind: String, b: Dictionary, col: Color) -> void:
	var sh := 1.0 - cur_dark
	var night := cur_dark > 0.22
	var anim: float = b.get("anim", t)
	var busy := float(b.get("busy", 0.0)) > 0.0
	var slot := int(b.get("slot", 0))
	match kind:
		"hangar":
			Art.hazard_strip(ci, Vector2(-28, 2.5), Vector2(28, 2.5), 2.2, sh, 4.0)
			for k in 5:
				var a := PI + (k + 1) * PI / 6.0
				ci.draw_line(Vector2(0, -4) + Vector2.from_angle(a) * 13.0, Vector2(0, -4) + Vector2.from_angle(a) * 25.5, S(Color("78909c")), 1.0)
			for wx in [-19.0, 19.0]:
				Prim.disc(ci, Vector2(wx, -12), 3.4, S(Color("455a64")))
				Prim.disc(ci, Vector2(wx, -12), 2.4, Color(1.0, 0.85, 0.45, 0.95) if night else S(Color("80deea")))
			var dp := Vector2(-12, -32)
			ci.draw_line(dp, dp + Vector2(0, -7), S(Color("b0bec5")), 1.5)
			var ra := t * 2.0 + slot
			ci.draw_line(dp + Vector2(-cos(ra) * 6.0, -7.0 - sin(ra) * 1.5), dp + Vector2(cos(ra) * 6.0, -7.0 + sin(ra) * 1.5), S(Color("eceff1")), 2.5)
			for k in 7:
				var on := fposmod(t * 1.5 - k * 0.13 + slot * 0.1, 1.0) < 0.18
				Prim.disc(ci, Vector2(-24 + k * 8, 6), 1.4, Color(1.0, 0.8, 0.3) if on else Color(0.3, 0.25, 0.15))
			var door: float = b.get("door", 0.0)
			if door > 0.05:
				poly(ci, [Vector2(-11, -4), Vector2(11, -4), Vector2(22, 8), Vector2(-22, 8)], Color(1.0, 0.85, 0.5, 0.18 * door))
		"mill":
			ci.draw_rect(Rect2(-36, -7, 13, 4), S(Color("263238")))
			for k in 3:
				var x := -36.0 + fposmod((t * 10.0 if busy else 0.0) + k * 4.4, 13.0)
				Prim.disc(ci, Vector2(x, -8.5), 1.8, S(Color("8d8478")))
			for x in [-19.0, -13.0, -7.0, 13.0, 19.0]:
				Prim.disc(ci, Vector2(x, -7), 0.9, S(Color("90a4ae")))
			Art.hazard_strip(ci, Vector2(-22, -4.5), Vector2(22, -4.5), 1.8, sh, 3.0)
			ci.draw_rect(Rect2(-19, -50, 8, 2.2), S(Color("c62828")))
			ci.draw_rect(Rect2(-19, -42, 8, 2.2), S(Color("eceff1")))
			if busy:
				for k in 5:
					var ph := fposmod(t * 0.55 + k / 5.0, 1.0)
					Prim.disc(ci, Vector2(-15.0 + sin(ph * 5.0 + k) * 3.0 + ph * 8.0, -62.0 - ph * 42.0), 3.0 + ph * 9.0, Color(0.55, 0.55, 0.58, (1.0 - ph) * 0.42))
				Art.glow(ci, Vector2(-15, -60), 3.0, Color(1.0, 0.5, 0.1, 0.5))
				ci.draw_rect(Rect2(-16, -16, 10, 6), Color(1.0, 0.9, 0.4, 0.3 + 0.3 * sin(t * 17.0)))
				if fposmod(t * 5.0, 1.0) < 0.5:
					for k in 3:
						var d := Vector2.from_angle(Art.hash1(floorf(t * 10.0) + k) * TAU)
						ci.draw_line(Vector2(10, -16) + d * 10.0, Vector2(10, -16) + d * 15.0, Color(1.0, 0.85, 0.4, 0.9), 1.0)
			Art.glow(ci, Vector2(18, -34), 1.4, Color(0.3, 1.0, 0.4, 0.9) if busy else Color(1.0, 0.6, 0.2, 0.7))
		"farm":
			var spr := Vector2(-8, -5)
			ci.draw_line(spr, spr + Vector2(0, -4), S(Color("90a4ae")), 1.2)
			for k in 8:
				var ph := fposmod(t * 0.8 + k / 8.0, 1.0)
				var dir := -1.0 if k % 2 == 0 else 1.0
				var pos := spr + Vector2(0, -4) + Vector2(dir * ph * 18.0, -ph * (1.0 - ph) * 34.0 + ph * 4.0)
				Prim.disc(ci, pos, 1.0, Color(0.6, 0.85, 1.0, 0.75 * (1.0 - ph)))
			for y in range(-28, -4, 4):
				ci.draw_line(Vector2(27.5, y), Vector2(29.0, y), S(Color("8d6e63")), 0.8)
			ci.draw_line(Vector2(19, -27), Vector2(28, -27), S(Color("eceff1")), 1.0)
			ci.draw_rect(Rect2(-31, -3, 6, 3), S(Color("4fc3f7")))
			for k in 3:
				var bp := Vector2(-20.0 + k * 13.0 + sin(t * 1.3 + k) * 6.0, -24.0 - k * 3.0 + cos(t * 1.7 + k * 2.0) * 5.0)
				if night:
					Art.glow(ci, bp, 1.1, Color(1.0, 1.0, 0.5, 0.5 + 0.4 * sin(t * 4.0 + k)))
				else:
					var flap := absf(sin(t * 14.0 + k)) * 2.2
					ell(ci, bp + Vector2(-1.4, 0), flap, 1.4, S(Color("fff59d")), 6)
					ell(ci, bp + Vector2(1.4, 0), flap, 1.4, S(Color("fff59d")), 6)
		"workshop":
			ci.draw_rect(Rect2(-19, -33.5, 38, 2.6), Color(col, 0.55 + 0.4 * sin(t * 2.0)))
			for k in 3:
				var ph := fposmod(t * 0.5 + k / 3.0, 1.0)
				Prim.disc(ci, Vector2(-14.0 + ph * 5.0, -37.0 - ph * 28.0), 2.5 + ph * 6.0, Color(0.85, 0.88, 0.9, (1.0 - ph) * 0.3))
			for x in [-21.0, -11.0, 11.0, 21.0]:
				Prim.disc(ci, Vector2(x, -23), 0.9, S(Color("90a4ae")))
			Art.hazard_strip(ci, Vector2(-23, -1.5), Vector2(23, -1.5), 1.8, sh, 3.0)
			if busy and fposmod(t * 3.0 + slot, 1.0) < 0.3:
				Art.glow(ci, Vector2(-0.5, -16.5), 3.0, Color(0.6, 0.85, 1.0, 0.85))
		"cannon":
			Art.hazard_strip(ci, Vector2(-17, -1.5), Vector2(17, -1.5), 2.0, sh, 3.0)
			for x in [-12.0, -6.0, 6.0, 12.0]:
				Prim.disc(ci, Vector2(x, -9), 0.8, S(Color("b0bec5")))
			var ready := clampf(1.0 - float(b.get("cd", 0.0)) / CANNON_RELOAD, 0.0, 1.0)
			for side in [-1.0, 1.0]:
				var cp := Vector2(side * 14.0, -8.0)
				Prim.disc(ci, cp, 3.2, S(Color("37474f")))
				Prim.disc(ci, cp, 2.0, Color(col.lightened(0.4), 0.25 + 0.75 * ready))
			var rec := float(b.get("recoil", 0.0))
			if rec > 0.05:
				var dir := Vector2(0, -1).rotated(float(b.get("aim", 0.0)))
				var mz := Vector2(0, -14) + dir * (44.0 - rec * 7.0)
				Art.glow(ci, mz, 5.0 * rec + 1.0, Color(1.0, 0.55, 0.15, rec))
				for k in 3:
					var ph := fposmod(t * 1.2 + k / 3.0, 1.0)
					Prim.disc(ci, mz + dir * ph * 10.0 + dir.orthogonal() * sin(ph * 6.0 + k) * 3.0, 2.0 + ph * 5.0, Color(0.6, 0.6, 0.62, (1.0 - ph) * 0.4 * rec))
		"shield":
			var orb := Vector2(0, -42)
			for k in 2:
				var a0 := t * (1.5 + k) * (1.0 if k == 0 else -1.0)
				ci.draw_arc(orb, 19.0 + k * 4.0, a0, a0 + 2.2, 16, Color(0.6, 0.92, 1.0, 0.6), 1.5, true)
				ci.draw_arc(orb, 19.0 + k * 4.0, a0 + PI, a0 + PI + 2.2, 16, Color(0.6, 0.92, 1.0, 0.6), 1.5, true)
			Art.glow(ci, orb, 6.0, Color(0.5, 0.85, 1.0, 0.35))
			var f := floorf(t * 12.0)
			for side in [-1.0, 1.0]:
				if Art.hash1(f + slot + side) > 0.45:
					var pts := PackedVector2Array([orb])
					for k in 3:
						var q := orb.lerp(Vector2(side * 9.0, -6.0), (k + 1) / 4.0)
						pts.append(q + Vector2(Art.hash1(f + k * 3.0 + side) - 0.5, 0) * 7.0)
					pts.append(Vector2(side * 9.0, -6.0))
					ci.draw_polyline(pts, Color(0.75, 0.95, 1.0, 0.9), 1.0, true)



func draw_ship_shape(ci: CanvasItem, col: Color, thrust: bool, cargo: bool, cargo_col: Color, skin: Color) -> void:
	if thrust:
		var fl := 12.0 + sin(t * 40.0) * 4.0
		poly(ci, [Vector2(-4.5, 11), Vector2(4.5, 11), Vector2(0, 11 + fl)], Color(1.0, 0.6, 0.2, 0.85))
		poly(ci, [Vector2(-2, 11), Vector2(2, 11), Vector2(0, 11 + fl * 0.6)], Color(1.0, 1.0, 0.8, 0.95))
	poly(ci, [Vector2(-7, 0), Vector2(-18, 12), Vector2(-16, 14), Vector2(-6, 9)], col.darkened(0.2))
	poly(ci, [Vector2(7, 0), Vector2(18, 12), Vector2(16, 14), Vector2(6, 9)], col.darkened(0.2))
	poly(ci, [Vector2(0, -20), Vector2(6, -10), Vector2(8, 4), Vector2(6, 11), Vector2(-6, 11), Vector2(-8, 4), Vector2(-6, -10)], Color("cfd8dc"))
	poly(ci, [Vector2(0, -20), Vector2(6, -10), Vector2(8, 4), Vector2(6, 11), Vector2(0, 11)], Color(0, 0, 0, 0.15))
	ci.draw_line(Vector2(-7, 3), Vector2(7, 3), col, 2.5)
	ci.draw_rect(Rect2(-4, 9, 8, 3), Color("37474f"))
	ell(ci, Vector2(0, -8), 4.0, 6.0, Color("4dd0e1"), 12)
	ell(ci, Vector2(0, -7), 2.4, 2.2, skin, 8)
	Prim.disc(ci, Vector2(-1.5, -11), 1.2, Color(1, 1, 1, 0.8))
	var blink := fmod(t * 1.3, 1.0) < 0.3
	Prim.disc(ci, Vector2(-17, 13), 1.6, Color(1, 0.2, 0.2) if blink else Color(0.4, 0.1, 0.1))
	Prim.disc(ci, Vector2(17, 13), 1.6, Color(0.2, 1, 0.3) if blink else Color(0.1, 0.4, 0.1))
	if cargo:
		ci.draw_line(Vector2(-4, 12), Vector2(-5, 17), Color("90a4ae"), 1.5)
		ci.draw_line(Vector2(4, 12), Vector2(5, 17), Color("90a4ae"), 1.5)
		Prim.disc(ci, Vector2(0, 18), 5.5, cargo_col)
		Prim.disc(ci, Vector2(-1.5, 16.5), 2.0, cargo_col.lightened(0.3))


func draw_ship(ci: CanvasItem, s: Ship) -> void:
	var p: Planet = s.owner
	var nose := s.pos + Vector2.from_angle(s.face) * 18.0
	if s.state == "mine" and s.target != null:
		var rk: Rock = s.target
		var tp := rk.pos + (s.pos - rk.pos).normalized() * rk.size() * 0.7
		ci.draw_line(nose, tp, Color(1.0, 0.3, 0.3, 0.35), 8.0, true)
		ci.draw_line(nose, tp, Color(1.0, 0.85, 0.8, 0.9), 2.0 + sin(t * 50.0), true)
	elif s.state == "salvage" and s.target != null:
		var sat: Satellite = s.target
		var perp := (sat.pos - nose).normalized().orthogonal()
		poly(ci, [nose + perp * 4.0, nose - perp * 4.0, sat.pos - perp * 34.0, sat.pos + perp * 34.0], Color(0.5, 0.9, 1.0, 0.12 + 0.05 * sin(t * 6.0)))
	var has_cargo := not s.cargo.is_empty() or not s.haul.is_empty()
	var kind := "scout" if s.pilot.role == "explorer" else "miner"
	var cargo_n: int = mini(s.cargo.size() * 2, 4) if s.haul.is_empty() else 0
	var lit := 0.75 + 0.25 * Vector2.from_angle(s.face).dot((-s.pos).normalized())
	ship_trail = [p.look[Looks.TRAIL], p.look[Looks.TRAIL_COL]]
	paint_ship(ci, Transform2D(s.face, Vector2(1.15, 1.15), 0.0, s.pos), kind, p.color, t + float(p.id), 1.0 if s.thrust else 0.15,
			cargo_n if has_cargo else 0, lit, s.cargo_col, cam.zoom.x)
	ship_trail = [0, 0]
	if not s.haul.is_empty():
		Art.glow(ci, s.pos - Vector2.from_angle(s.face) * 6.0, 4.0, Color(0.5, 0.85, 1.0, 0.6 + 0.3 * sin(t * 5.0)))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


var ship_trail: Array = [0, 0]   # the trail and its color for the ships painted next

## Where the sun is for rocks drawn outside the game world (menu, tutorial); zero means the real sun.
var rock_light := Vector2.ZERO


func draw_rock(ci: CanvasItem, rk: Rock) -> void:
	var sc := rk.size()
	if rk.detail == null:
		build_rock_look(rk)
	var sdir := (rock_light if rock_light != Vector2.ZERO else (-rk.pos).normalized()).rotated(-rk.rot)
	ci.draw_set_transform(rk.pos, rk.rot, Vector2(sc, sc))
	# 1) all the surface detail, made once: facets, craters, cracks, pebbles, minerals (one draw)
	ci.draw_mesh(rk.detail, null)
	# 2) sunlight: a soft light-to-shadow gradient over the whole rock (one draw, only colors change)
	for i in rk.shade_pts.size():
		var f := rk.shade_pts[i].dot(sdir)
		if f >= 0.0:
			rk.shade_cols[i] = Color(1.0, 0.95, 0.85, 0.2 * f) if f > 0.25 else Color(0.0, 0.0, 0.03, (0.25 - f) * 0.6)
		else:
			rk.shade_cols[i] = Color(0.0, 0.0, 0.03, minf(0.88, 0.15 - f * 1.05))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), rk.shade_idx, rk.shade_pts, rk.shade_cols)
	# 3) a bright rim on the edge that faces the sun (one draw)
	var lit := rk.color.lightened(0.55)
	for i in rk.rim_pts.size():
		var f := rk.rim_pts[i].normalized().dot(sdir)
		rk.rim_cols[i] = Color(lit, clampf((f - 0.15) * 1.3, 0.0, 0.9))
	ci.draw_polyline_colors(rk.rim_pts, rk.rim_cols, 0.035)
	# 4) a few sparkles on minerals that catch the light
	if opt_quality > 0 and (rk.kind == "ice" or rk.kind == "gold"):
		var gc := Color(1, 1, 1) if rk.kind == "ice" else Color(1, 0.95, 0.7)
		for i in rk.glints.size():
			var gp := rk.glints[i]
			var tw := sin(t * 2.6 + float(i) * 2.1 + rk.rot * 3.0)
			if tw > 0.55 and gp.dot(sdir) > -0.1:
				var l := 0.09 * (tw - 0.55) / 0.45 + 0.03
				ci.draw_line(gp - Vector2(l, 0), gp + Vector2(l, 0), Color(gc, tw), 0.022)
				ci.draw_line(gp - Vector2(0, l), gp + Vector2(0, l), Color(gc, tw), 0.022)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if rk.hit_flash > 0.0:
		Prim.disc(ci, rk.pos, sc * 0.9, Color(1, 1, 1, 0.3 * rk.hit_flash))


## A zig-zag crack with a light edge beside it.
func mb_crack(a: Vector2, b: Vector2, r: RandomNumberGenerator, w: float, dark: Color, light: Color) -> void:
	var prev := a
	var side := (b - a).orthogonal().normalized()
	for k in range(1, 5):
		var p := a.lerp(b, k / 4.0) + side * r.randf_range(-0.06, 0.06) * (0.0 if k == 4 else 1.0)
		mb_line(prev + side * w * 0.6, p + side * w * 0.6, w * 0.5, light)
		mb_line(prev, p, w, dark)
		prev = p


## Builds a rock's close-up look once: a jagged outline, chiselled facets with ridges, rock layers,
## dark edges, deep craters with lit rims, pebbles, cracks, dust and its minerals (rust, ice crystals or gold).
func build_rock_look(rk: Rock) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(rk.pts[0]) if rk.pts.size() > 0 else 1
	var col := rk.color
	if rk.kind == "gold":
		col = Color("8a7a5c")   # gold sits in brown-grey rock
	elif rk.kind == "ice":
		col = Color("7fa8b8")
	# jagged outline (each edge split in three and roughened)
	var d := PackedVector2Array()
	var n := rk.pts.size()
	for i in n:
		var a: Vector2 = rk.pts[i]
		var b: Vector2 = rk.pts[(i + 1) % n]
		for k in 3:
			d.append(a.lerp(b, k / 3.0) * (1.0 if k == 0 else r.randf_range(0.94, 1.03)))
	var dn := d.size()
	mb_poly(d, col.darkened(0.42))
	# rough surface plates: overlapping chipped faces in slightly different tones, each with a
	# lit top edge and a dark lower edge (cut to the outline, so nothing sticks out)
	for k in r.randi_range(7, 10):
		var pc := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.0, 0.7)
		var prad := r.randf_range(0.22, 0.42)
		var plate := PackedVector2Array()
		var nv := r.randi_range(5, 7)
		var a0 := r.randf() * TAU
		for j in nv:
			plate.append(pc + Vector2.from_angle(a0 + j * TAU / nv + r.randf_range(-0.3, 0.3)) * prad * r.randf_range(0.7, 1.1))
		var dk := r.randf_range(0.0, 0.28)
		var tone := col.darkened(dk) if dk >= 0.0 else col.lightened(-dk)
		for part in Geometry2D.intersect_polygons(plate, d):
			if Geometry2D.is_polygon_clockwise(part):
				continue
			mb_poly(part, tone)
			var np := part.size()
			for j in np:
				var e0 := part[j]
				var e1 := part[(j + 1) % np]
				if e0.length() > 0.9 and e1.length() > 0.9:
					continue   # skip edges on the rock's outline
				var en := (e1 - e0).orthogonal().normalized()
				var up := en.dot(Vector2(-0.6, -0.8))
				mb_line(e0, e1, 0.022, Color(col.lightened(0.3), 0.35) if up > 0.0 else Color(0, 0, 0, 0.35))
	# rock layers across the stone
	if rk.kind == "stone" or rk.kind == "iron" or rk.kind == "gold":
		var ang := r.randf() * PI
		for k in 3:
			var off := r.randf_range(-0.5, 0.5)
			var dir := Vector2.from_angle(ang)
			var nrm := dir.orthogonal()
			var band := PackedVector2Array()
			var th := r.randf_range(0.04, 0.09)
			for j in 9:
				var x := -1.2 + j * 0.3
				band.append(dir * x + nrm * (off + sin(x * 3.0 + k) * 0.05))
			for j in range(8, -1, -1):
				var x2 := -1.2 + j * 0.3
				band.append(dir * x2 + nrm * (off + th + sin(x2 * 3.0 + k) * 0.05))
			for part in Geometry2D.intersect_polygons(band, d):
				if not Geometry2D.is_polygon_clockwise(part):
					mb_poly(part, Color(col.darkened(0.25) if k % 2 == 0 else col.lightened(0.08), 0.45))
	# dark, soft edges so it looks round and solid
	var ring := PackedVector2Array()
	for v in d:
		ring.append(v * 0.84)
	var edge := Color(0, 0, 0, 0.42)
	var clear := Color(0, 0, 0, 0.0)
	for i in dn:
		var o0 := d[i]
		var o1 := d[(i + 1) % dn]
		var i0 := ring[i]
		var i1 := ring[(i + 1) % dn]
		mb_v.append_array(PackedVector2Array([o0, o1, i1, o0, i1, i0]))
		mb_c.append_array(PackedColorArray([edge, edge, clear, edge, clear, clear]))
	# craters: dark floor, shadowed wall, lit rim, scattered bits around
	for c in rk.craters:
		var cc := Vector2(c.x, c.y)
		var cr: float = c.z
		var rim_in := PackedVector2Array()
		for k in 20:
			rim_in.append(cc + Vector2.from_angle(k * TAU / 20.0) * cr * r.randf_range(0.95, 1.05))
		for k in 20:
			var a0 := rim_in[k]
			var a1 := rim_in[(k + 1) % 20]
			var b0 := cc + (a0 - cc) * 1.28
			var b1 := cc + (a1 - cc) * 1.28
			var rc := Color(col.lightened(0.18), 0.75)
			mb_v.append_array(PackedVector2Array([a0, a1, b1, a0, b1, b0]))
			mb_c.append_array(PackedColorArray([rc, rc, Color(rc, 0.0), rc, Color(rc, 0.0), Color(rc, 0.0)]))
		mb_poly(rim_in, col.darkened(0.55))
		mb_disc(cc + Vector2(0.18, 0.2) * cr, cr * 0.72, col.darkened(0.38), 16)
		mb_disc(cc + Vector2(0.3, 0.32) * cr, cr * 0.4, col.darkened(0.28), 12)
		for k in 5:
			var ep := cc + Vector2.from_angle(r.randf() * TAU) * cr * r.randf_range(1.4, 1.9)
			if ep.length() < 0.78:
				mb_disc(ep, r.randf_range(0.012, 0.022), col.darkened(0.45), 6)
	# small craters
	for k in r.randi_range(4, 7):
		var sp := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.1, 0.65)
		var sr := r.randf_range(0.03, 0.06)
		mb_disc(sp, sr * 1.25, Color(col.lightened(0.15), 0.5), 10)
		mb_disc(sp, sr, col.darkened(0.5), 10)
		mb_disc(sp + Vector2(sr * 0.25, sr * 0.25), sr * 0.6, col.darkened(0.35), 8)
	# pebbles and bumps, each with a shadow and a shine
	for k in r.randi_range(10, 16):
		var pp := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.0, 0.7)
		var pr := r.randf_range(0.022, 0.055)
		mb_disc(pp + Vector2(pr * 0.35, pr * 0.4), pr, Color(0, 0, 0, 0.35), 8)
		mb_disc(pp, pr, col.darkened(r.randf_range(0.05, 0.3)), 8)
		mb_disc(pp - Vector2(pr * 0.3, pr * 0.3), pr * 0.4, Color(col.lightened(0.3), 0.7), 6)
	# cracks
	for k in r.randi_range(2, 3):
		var ca := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.5, 0.75)
		var cb := ca.lerp(Vector2(r.randf_range(-0.2, 0.2), r.randf_range(-0.2, 0.2)), r.randf_range(0.4, 0.8))
		mb_crack(ca, cb, r, 0.025, Color(0, 0, 0, 0.6), Color(col.lightened(0.3), 0.3))
	# fine dust and grit
	for k in 36:
		var gp := Vector2.from_angle(r.randf() * TAU) * sqrt(r.randf()) * 0.75
		mb_disc(gp, r.randf_range(0.007, 0.014), Color(1, 1, 1, 0.18) if k % 2 == 0 else Color(0, 0, 0, 0.25), 5)
	# minerals
	rk.glints = PackedVector2Array()
	match rk.kind:
		"iron":
			for k in 5:
				var rp := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.0, 0.55)
				var rx := r.randf_range(0.1, 0.2)
				mb_ell(rp, rx, rx * 0.65, Color(0.62, 0.28, 0.12, 0.45), 12)
				mb_ell(rp + Vector2(0.02, -0.01), rx * 0.6, rx * 0.35, Color(0.85, 0.45, 0.2, 0.5), 10)
				mb_disc(rp - Vector2(rx * 0.3, 0.0), rx * 0.15, Color(0.95, 0.6, 0.3, 0.6), 6)
			for k in 7:   # shiny metal flecks
				var mp := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.05, 0.65)
				mb_poly(PackedVector2Array([mp + Vector2(-0.03, 0), mp + Vector2(0, -0.02), mp + Vector2(0.035, 0.005), mp + Vector2(0, 0.02)]), Color("cfd8dc"))
		"ice":
			for k in 4:   # frost
				var fp2 := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.0, 0.5)
				mb_ell(fp2, r.randf_range(0.15, 0.3), r.randf_range(0.08, 0.15), Color(0.95, 0.99, 1.0, 0.28), 14)
			for v in rk.veins:   # frozen seams
				mb_line(v[0], v[1], 0.07, Color(0.85, 0.97, 1.0, 0.55))
				mb_line(v[0], v[1], 0.025, Color(1, 1, 1, 0.9))
			for k in r.randi_range(2, 3):   # crystal clusters
				var base := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.15, 0.55)
				var up := base.normalized() if base.length() > 0.01 else Vector2.UP
				for j in r.randi_range(3, 5):
					var dirc := up.rotated(r.randf_range(-0.7, 0.7))
					var ln := r.randf_range(0.14, 0.3)
					var wd := ln * 0.22
					var sd := dirc.orthogonal() * wd
					var tip := base + dirc * ln
					var mid := base + dirc * ln * 0.75
					mb_poly(PackedVector2Array([base - sd, mid - sd, tip, mid]), Color(0.75, 0.92, 1.0, 0.95))
					mb_poly(PackedVector2Array([base, mid, tip, mid + sd, base + sd]), Color(0.45, 0.72, 0.9, 0.95))
					mb_line(base, tip, 0.012, Color(1, 1, 1, 0.9))
					rk.glints.append(tip - dirc * 0.02)
		"gold":
			for v in rk.veins:
				mb_crack(v[0], v[1], r, 0.075, Color("9c7a18"), Color(1, 0.9, 0.5, 0.6))
				mb_crack(v[0], v[1], r, 0.03, Color("ffd54f"), Color(1, 1, 0.8, 0.0))
			for k in r.randi_range(5, 8):
				var np := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.05, 0.6)
				var nr := r.randf_range(0.04, 0.08)
				var ng := PackedVector2Array()
				for j in 6:
					ng.append(np + Vector2.from_angle(j * TAU / 6.0 + r.randf()) * nr * r.randf_range(0.7, 1.1))
				mb_disc(np + Vector2(nr * 0.3, nr * 0.35), nr, Color(0, 0, 0, 0.4), 8)
				mb_poly(ng, Color("e0a82e"))
				mb_disc(np - Vector2(nr * 0.15, nr * 0.15), nr * 0.6, Color("ffd54f"), 8)
				mb_disc(np - Vector2(nr * 0.35, nr * 0.35), nr * 0.25, Color(1, 1, 0.85), 6)
				rk.glints.append(np - Vector2(nr * 0.35, nr * 0.35))
		_:
			for k in 6:   # pale mineral grains
				var sp2 := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.1, 0.6)
				mb_disc(sp2, r.randf_range(0.02, 0.035), Color(0.92, 0.9, 0.85, 0.55), 6)
	rk.detail = mb_take()
	# the light gradient: centre, a middle ring and the outline, as fixed triangles
	rk.shade_pts = PackedVector2Array([Vector2.ZERO])
	for v in d:
		rk.shade_pts.append(v * 0.55)
	for v in d:
		rk.shade_pts.append(v)
	rk.shade_idx = PackedInt32Array()
	for i in dn:
		var j := (i + 1) % dn
		rk.shade_idx.append_array(PackedInt32Array([0, 1 + i, 1 + j]))
		rk.shade_idx.append_array(PackedInt32Array([1 + i, 1 + dn + i, 1 + dn + j, 1 + i, 1 + dn + j, 1 + j]))
	rk.shade_cols = PackedColorArray()
	rk.shade_cols.resize(rk.shade_pts.size())
	rk.rim_pts = PackedVector2Array()
	for v in d:
		rk.rim_pts.append(v * 0.985)
	rk.rim_pts.append(d[0] * 0.985)
	rk.rim_cols = PackedColorArray()
	rk.rim_cols.resize(rk.rim_pts.size())


## Fade a shaded color for satellites that were already explored.
func SF(c: Color, fa: float) -> Color:
	return Color(S(c), fa)


func draw_satellite(ci: CanvasItem, s: Satellite, lw: float) -> void:
	if s.size <= 0.0:
		s.size = 1.9 + fposmod(s.seed * 7.3, 0.6)
		s.broken_side = 1 if fposmod(s.seed * 3.1, 1.0) < 0.5 else -1
	paint_satellite(ci, s, (-s.pos).normalized(), cam.rotation, cam.zoom.x)
	if not s.explored:
		var rr := 140.0 + 8.0 * sin(t * 3.0 + s.seed)
		ci.draw_arc(s.pos, rr, 0, TAU, 48, Color(0.5, 0.9, 1.0, 0.25 if s.claimed == null else 0.1), lw * 1.5, true)
		var ph := fposmod(t * 0.4 + s.seed, 1.0)
		ci.draw_arc(s.pos, 80.0 + ph * 200.0, 0, TAU, 48, Color(1.0, 0.85, 0.3, (1.0 - ph) * 0.3), lw * 1.5, true)


func draw_piece(ci: CanvasItem, pc: Dictionary) -> void:
	var pt: float = pc["t"]
	var a := clampf(1.0 - (pt - 10.0) / 6.0, 0.0, 1.0)
	var pts: PackedVector2Array = pc["poly"]
	var col: Color = pc["col"]
	var lcol: Color = pc["land"]
	ci.draw_set_transform(pc["pos"], float(pc["rot"]), Vector2.ONE)
	Prim.fill(ci, pts, Color(col, a))
	var inner := PackedVector2Array()
	for v in pts:
		inner.append(v * 0.7)
	Prim.fill(ci, inner, Color(lcol, 0.5 * a))
	var lava := clampf(1.0 - pt / 10.0, 0.0, 1.0)
	if lava > 0.0:
		var edge := PackedVector2Array([pts[1], pts[0], pts[pts.size() - 1]])
		ci.draw_polyline(edge, Color(1.0, 0.45, 0.1, a * lava), 7.0, true)
		ci.draw_polyline(edge, Color(1.0, 0.9, 0.5, a * lava), 2.5, true)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func draw_fx(ci: CanvasItem) -> void:
	for f in fx:
		var pos: Vector2 = f["pos"]
		if not on_screen(pos, 800.0):
			continue
		var life: float = f["life"]
		var col: Color = f["col"]
		if f["k"] in ["flash", "ring", "chunk"]:
			batch_flush(ci)   # what came before stays under it
		match str(f["k"]):
			"spark":   # a hot streak along its path
				var v: Vector2 = f["vel"]
				var tail := pos - v * 0.035
				var side := v.orthogonal().normalized()
				var s1 := side * (1.5 * life + 0.5)
				batch_quad(tail + s1, pos + s1, pos - s1, tail - s1, Color(col, life * 0.6))
				var half := tail.lerp(pos, 0.5)
				batch_quad(half + side * 0.7, pos + side * 0.7, pos - side * 0.7, half - side * 0.7, Color(col.lightened(0.6), life))
				batch_dot(pos, 1.0 + 1.6 * life, Color(1.0, 1.0, 0.9, life), 10)
			"chunk":   # a tumbling bit of rock, lit on one side, glowing hot at first
				var s: float = f["size"]
				var a := minf(1.0, life * 2.0)
				ci.draw_set_transform(pos, float(f["rot"]), Vector2.ONE)
				Prim.fill(ci, PackedVector2Array([Vector2(-s * 0.6, -s * 0.3), Vector2(-s * 0.1, -s * 0.6), Vector2(s * 0.6, -s * 0.2), Vector2(s * 0.4, s * 0.5), Vector2(-s * 0.4, s * 0.5)]), Color(col.darkened(0.35), a))
				Prim.fill(ci, PackedVector2Array([Vector2(-s * 0.45, -s * 0.25), Vector2(-s * 0.1, -s * 0.5), Vector2(s * 0.45, -s * 0.15), Vector2(0, s * 0.05)]), Color(col.lightened(0.15), a))
				if life > 0.6:
					Prim.disc(ci, Vector2.ZERO, s * 0.25, Color(1.0, 0.55, 0.15, (life - 0.6) * 2.0))
				ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"smoke":   # soft puff made of a few overlapping circles
				var sz := float(f["size"]) * (1.6 - life)
				for k in opt_quality + 1:
					var o := Vector2.from_angle(k * 2.1 + float(f["size"])) * sz * 0.35
					batch_dot(pos + o, sz * (0.75 - k * 0.1), Color(col.lightened(k * 0.08), 0.13 * life), 32)
			"flash":   # bright core with a wide glow
				var fr := float(f["r"]) * (1.3 - life * 0.3)
				Prim.disc(ci, pos, fr * 1.8, Color(col, life * 0.12))
				Prim.disc(ci, pos, fr * 1.25, Color(col, life * 0.25))
				Prim.disc(ci, pos, fr, Color(col, life * 0.5))
				Prim.disc(ci, pos, fr * 0.45, Color(1.0, 1.0, 0.92, life * 0.8))
			"ring":    # shockwave with a soft inner echo
				var rr := lerpf(float(f["r0"]), float(f["r1"]), 1.0 - life)
				ci.draw_arc(pos, rr * 0.92, 0, TAU, 96, Color(col, life * 0.25), 30.0 * life + 2.0, true)
				ci.draw_arc(pos, rr, 0, TAU, 96, Color(col, life), 18.0 * life + 2.0, true)
				ci.draw_arc(pos, rr * 1.02, 0, TAU, 96, Color(1, 1, 1, life * 0.5), 3.0 * life + 1.0, true)
	batch_flush(ci)




## The planet's surface as one mesh (local coordinates): ocean, land, details and craters.
func build_look_mesh(p: Planet) -> ArrayMesh:
	mb_poly(p.poly, p.ocean)
	for L in p.land:
		mb_poly(L[0], L[1])
	for dt in p.details:
		var dp: Vector2 = dt["pos"]
		if dp.length() > surface_r(p, dp.angle()) - 14.0:
			continue
		var s: float = dt["s"]
		match int(dt["k"]):
			0:   # mountains
				mb_poly(PackedVector2Array([dp + Vector2(-s, s * 0.5), dp + Vector2(0, -s), dp + Vector2(s, s * 0.5)]), p.land_col.darkened(0.3))
				mb_poly(PackedVector2Array([dp + Vector2(-s * 0.3, -s * 0.4), dp + Vector2(0, -s), dp + Vector2(s * 0.3, -s * 0.4)]), Color(0.95, 0.95, 1.0, 0.85))
			1:   # forest
				for j in 4:
					mb_disc(dp + Vector2.from_angle(j * 1.7) * s * 0.5, s * 0.45, p.land_col.darkened(0.35))
			2:   # lake
				mb_ell(dp, s * 0.9, s * 0.6, p.ocean.lightened(0.1), 10)
	# craters where the planet got hit
	for cp in p.craters:
		mb_poly(cp[0], cp[1])
	return mb_take()


## The night-side shadow as one mesh: thin strips with a per-vertex fade, then solid night.
func build_night_mesh(p: Planet, sun_l: Vector2) -> ArrayMesh:
	var R := PLANET_R
	var night := Color(0.0, 0.01, 0.05)
	var d_top := 0.35 * R
	var d_bot := -0.6 * R
	var strips := 6
	for k in strips:
		var hi := d_top + (d_bot - d_top) * k / float(strips)
		var lo := d_top + (d_bot - d_top) * (k + 1) / float(strips)
		for part in Geometry2D.intersect_polygons(p.poly, half_plane(sun_l, hi)):
			for piece in Geometry2D.clip_polygons(part, half_plane(sun_l, lo)):
				if piece.size() < 3:
					continue
				var cols := PackedColorArray()
				for v in piece:
					var al := clampf((d_top - v.dot(sun_l)) / (d_top - d_bot), 0.0, 1.0) * 0.72
					cols.append(Color(night, al))
				mb_poly_cols(piece, cols)
	for part in Geometry2D.intersect_polygons(p.poly, half_plane(sun_l, d_bot)):
		if part.size() >= 3:
			mb_poly(part, Color(night, 0.72))
	return mb_take()


## Caches a cloud's triangles, colors and how far out it reaches.
func cache_cloud(cl: Dictionary) -> void:
	var maxr := 0.0
	for layer in [["shape", 0.13], ["core", 0.12]]:
		var src: PackedVector2Array = cl[layer[0]]
		var tri := PackedVector2Array()
		for j in Geometry2D.triangulate_polygon(src):
			tri.append(src[j])
		for v in src:
			maxr = maxf(maxr, v.length())
		var cols := PackedColorArray()
		cols.resize(tri.size())
		cols.fill(Color(1, 1, 1, float(layer[1])))
		cl["tri_" + layer[0]] = tri
		cl["col_" + layer[0]] = cols
	cl["maxr"] = maxr


## Hand mining: ore chunks flying home, your reach circle, and highlights on what the mouse is over.
func draw_hand_mining(ci: CanvasItem, lw: float) -> void:
	for c in carried:
		var pos: Vector2 = c["pos"]
		if on_screen(pos, 40.0):
			batch_dot(pos, 16.0, Color(c["col"], 0.25), 12)
			batch_dot(pos, 9.0, (c["col"] as Color).lightened(0.2), 8)
	batch_flush(ci)
	if me == null or not me.alive or state != "playing":
		return
	var wp := ci.get_global_mouse_position()
	var hit := pick_at(wp)
	var rk = hit[1] if hit[0] == "mine" else null
	var mill = hand_mill(me) if hit[0] == "grind" and not me.ore.is_empty() else null
	var early := count_w(me, "pilot") == 0
	# the dashed reach circle: always at the start, otherwise while pointing at a rock
	if early or rk != null:
		var segs := 120
		var a_col := Color(0.6, 1.0, 0.7, 0.28 if early else 0.18)
		for k in segs:
			if k % 2 == 0:
				var a0 := k * TAU / segs - t * 0.03
				var p0 := me.pos + Vector2.from_angle(a0) * hand_range(me)
				var p1 := me.pos + Vector2.from_angle(a0 + TAU / segs) * hand_range(me)
				var n := (p1 - p0).orthogonal().normalized() * lw * 1.4
				batch_quad(p0 - n, p1 - n, p1 + n, p0 + n, a_col)
		batch_flush(ci)
	if rk != null:
		var ok: bool = rk.pos.distance_to(me.pos) <= hand_range(me)
		var col := Color(0.5, 1.0, 0.6, 0.9) if ok else Color(1.0, 0.4, 0.35, 0.9)
		ci.draw_arc(rk.pos, rk.size() + 10.0, 0.0, TAU, 32, col, lw * 2.2, true)
		# cracks show how close the next chunk is to breaking off
		for h in rk.hits:
			var a: float = float(h) * 2.1 + rk.rot
			ci.draw_line(rk.pos + Vector2.from_angle(a) * rk.size() * 0.2, rk.pos + Vector2.from_angle(a + 0.3) * rk.size() * 0.9, Color(0.1, 0.05, 0.02, 0.9), maxf(lw * 1.5, 3.0))
	if mill != null:
		# pointing at your planet with ore waiting: a ring that fills up with every click
		var prog := float(mill.get("hand", 0.0))
		ci.draw_arc(me.pos, PLANET_R + 12.0, 0.0, TAU, 96, Color(1.0, 0.85, 0.3, 0.45), lw * 2.0, true)
		if prog > 0.0:
			ci.draw_arc(me.pos, PLANET_R + 12.0, -PI / 2.0 + cam.rotation, -PI / 2.0 + cam.rotation + TAU * prog, 96, Color(1.0, 0.95, 0.6), lw * 5.0, true)


# =====================================================================
# Orbit lanes and the range ring: kept pictures, only drawn again when they change
# =====================================================================
var ring_keys: Dictionary = {}


func rings_changed(role: String, view: Node2D) -> bool:
	view.visible = state != "menu" and not planets.is_empty() and (role == "lanes" or (me != null and me.alive))
	if not view.visible or cam == null:
		return false
	var key: Array = [roundi(log(cam.zoom.x) * 40.0), opt_quality]   # line widths follow the zoom
	if role == "range":
		view.position = me.pos
		view.rotation = t * 0.02
		key.append(attack_range(me))
	else:
		key.append(safe_lanes())
		if watch != null and watch.alive:
			key.append_array([watch.lane, watch.target_lane, watch.color])
		for i in n_lanes:
			key.append(lane_seen(i))
	if ring_keys.get(role) == key:
		return false
	ring_keys[role] = key
	return true


func lane_seen(i: int) -> bool:
	return absf(view_c.length() - lane_r(i)) <= view_r + 60.0


## A ring that breaks apart: it blinks red while there is still time to leave it, and its pieces drift out into space.
func draw_broken_ring(ci: CanvasItem, br: Dictionary, lw: float) -> void:
	var age: float = br["t"]
	var r := lane_r(int(br["lane"]))
	var warn := age < COLLAPSE_TIME
	var a := 0.35 + 0.6 * (0.5 + 0.5 * cos(age * TAU * 1.6)) if warn else 0.6 * clampf((14.0 - age) / 9.0, 0.0, 1.0)
	var col := Color(1.0, 0.2, 0.15, a) if warn else Color(1.0, 0.35, 0.2, a)
	var n := 36
	var half := PI / n * (1.0 - 0.3 * minf(1.0, age / COLLAPSE_TIME))   # the gaps between the pieces open up
	var drift := pow(age, 1.7)
	for i in n:
		var h := fposmod(sin(i * 12.9898 + r) * 43758.5453, 1.0)   # a fixed random number for each piece
		var mid := (i + 0.5) * TAU / n
		var c := Vector2.from_angle(mid) * (r + drift * (6.0 + 16.0 * h))
		if not on_screen(c, r * half + 40.0):
			continue
		var tilt := (h - 0.5) * 0.03 * drift
		var home := Vector2.from_angle(mid) * r
		var pts := PackedVector2Array()
		for k in 9:
			pts.append(c + (Vector2.from_angle(mid + half * (k / 4.0 - 1.0)) * r - home).rotated(tilt))
		if warn:
			ci.draw_polyline(pts, Color(col, a * 0.25), maxf(lw * 9.0, 26.0))
		ci.draw_polyline(pts, col, maxf(lw * 2.5, 7.0), true)


## One orbit lane per player.
func draw_lanes(ci: CanvasItem) -> void:
	var lw := 1.6 / cam.zoom.x
	for i in safe_lanes():
		if not lane_seen(i):
			continue
		var col := Color(1, 1, 1, 0.07)
		var w := lw
		if watch != null and watch.alive and (watch.lane == i or watch.target_lane == i):
			col = Color(watch.color, 0.3)
			w = lw * 1.8
		ci.draw_arc(Vector2.ZERO, lane_r(i), 0.0, TAU, 720, col, w, true)


## The dashed ring that shows how far your cannons reach (the view itself moves and turns).
func draw_range(ci: CanvasItem) -> void:
	if me == null:
		return
	var rr := attack_range(me)
	for k in range(0, 90, 2):
		ci.draw_arc(Vector2.ZERO, rr, k * TAU / 90.0, (k + 1) * TAU / 90.0, 6, Color(1, 0.4, 0.4, 0.14), 1.92 / cam.zoom.x, true)


# =====================================================================
# Satellites and ships: full detail up close. When they are small on the screen (or on Low) they are one
# ready-made shape with the same outline and colors, so a whole map full of them costs next to nothing.
# =====================================================================
const SMALL_SAT_PX := [100000.0, 130.0, 90.0]    # narrower than this on the screen = the simple shape (Low, Medium, High)
const SMALL_SHIP_PX := [100000.0, 40.0, 26.0]
var small_meshes: Dictionary = {}
var small_meshes_old: Dictionary = {}   # still used by what is on screen just after a clean-out


func paint_satellite(ci: CanvasItem, s: Satellite, sun_dir: Vector2, up_rot: float, zoom: float) -> void:
	if s.size * 130.0 * zoom >= SMALL_SAT_PX[opt_quality]:
		Art.draw_satellite(ci, s, sun_dir, t, up_rot)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	# the same rocking and light as Art.draw_satellite
	var rock := up_rot + sin(t * 0.32 + s.seed) * 0.09 + sin(t * 0.13 + s.seed * 2.0) * 0.05
	var bob := Vector2(0, sin(t * 0.55 + s.seed) * 3.0).rotated(up_rot)
	var ls := sun_dir.rotated(-rock)
	var side := 1 if ls.x > 0.0 else -1
	var bright := snappedf(clampf(0.75 + 0.25 * absf(ls.x), 0.6, 1.0) * (0.6 if s.explored else 1.0), 0.05)
	var key := "sat%d|%d|%.2f|%s" % [side, s.broken_side, bright, s.explored]
	if not small_meshes.has(key):
		build_small_satellite(float(side), s.broken_side, bright, s.explored)
		small_meshes[key] = mb_take()
	var xf := Transform2D(rock, Vector2(s.size, s.size), 0.0, s.pos + bob)
	ci.draw_mesh(small_meshes[key], null, xf, Color(1, 1, 1, s.fade))
	var on := Art.blink(t, 0.8, s.seed) * s.fade
	Prim.disc(ci, xf * Vector2(-15, -38), 2.6 * s.size, Color(Color(0.3, 1.0, 0.4) if s.explored else Color(1.0, 0.2, 0.15), on * 0.8))


func build_small_satellite(lit: float, broken: int, b: float, explored: bool) -> void:
	for side in [-1.0, 1.0]:
		mb_line(Vector2(side * 14.0, -1), Vector2(side * 25.0, -1), 3.0, Art.sh(Art.METAL, b * 0.8))
		for k in 3:
			var px: float = side * (25.0 + k * 13.5)
			var x_l := minf(px, px + side * 12.5)
			var face := b * (1.1 if side == lit else 0.8)
			var xf := Transform2D.IDENTITY
			if int(side) == broken and k == 2:   # the snapped panel hangs down
				var hinge := Vector2(side * 52.0, -1)
				xf = Transform2D(0.75 * side, hinge) * Transform2D(0.0, -hinge)
			mb_poly(xf * Art.rect_pts(Rect2(x_l, -14.0, 12.5, 26.0).grow(0.8)), Art.sh(Color(0.75, 0.62, 0.28), face))
			for cx in 2:
				var cell := Color(0.17, 0.31, 0.68) if (cx + k) % 2 == 0 else Color(0.19, 0.34, 0.72)
				mb_poly(xf * Art.rect_pts(Rect2(x_l + 0.6 + cx * 5.9, -13.4, 5.4, 24.8)), Art.sh(cell, face))
	for i in 5:
		var f := (i + 0.5) / 5.0
		var k := (0.55 + 0.5 * sin(f * PI) + 0.25 * lit * (f - 0.5)) * b
		mb_rect(Rect2(-14.0 + i * 5.6, -22.0, 5.7, 42.0), Art.sh(Color(0.88, 0.69, 0.3), k))
	for y in [-15.0, 13.0]:
		mb_rect(Rect2(-14.4, y, 28.8, 1.8), Art.sh(Art.METAL, b))
	mb_ell(Vector2(0, -22), 14.0, 2.6, Art.sh(Color(0.7, 0.72, 0.76), b), 14)
	mb_ell(Vector2(-6.0, 4.0), 4.5, 3.0, Color(0.12, 0.08, 0.04, 0.55), 10)
	mb_rect(Rect2(3.0, 2.0, 7.0, 7.0), Color(0.05, 0.05, 0.07))
	mb_disc(Vector2(-6.0, -8.0), 3.4, Art.sh(Art.METAL_DARK, b), 12)
	mb_disc(Vector2(-6.0, -8.0), 1.8, Color(0.2, 0.45, 0.8), 10)
	mb_rect(Rect2(-19.0 if lit > 0.0 else 14.0, -12.0, 5.0, 22.0), Art.sh(Color(0.9, 0.92, 0.95), b * 0.85))
	mb_poly(PackedVector2Array([Vector2(-5, 20), Vector2(5, 20), Vector2(8.5, 30), Vector2(-8.5, 30)]), Art.sh(Color(0.43, 0.41, 0.39), b))
	mb_ell(Vector2(0, 30), 8.5, 1.8, Color(0.06, 0.05, 0.05), 12)
	mb_line(Vector2(2, -24), Vector2(2, -33), 1.2, Art.sh(Art.METAL_LIGHT, b))
	var da := -PI / 2.0 - 0.5 * lit
	var dish := PackedVector2Array()
	for i in 9:
		dish.append(Vector2(2, -36) + Vector2.from_angle(da - 1.1 + i * 2.2 / 8.0) * 11.0 - Vector2.from_angle(da) * 7.0)
	for i in range(8, -1, -1):
		dish.append(Vector2(2, -36) + Vector2.from_angle(da - 1.1 + i * 2.2 / 8.0) * 8.5 - Vector2.from_angle(da) * 5.0)
	mb_poly(dish, Art.sh(Color(0.88, 0.9, 0.93), b))
	mb_line(Vector2(-10, -23), Vector2(-15, -38), 0.5, Art.sh(Art.METAL_LIGHT, b))
	if explored:
		mb_rect(Rect2(-14.0, -9.0, 5.0, 10.0), Color(0.03, 0.03, 0.04))


func paint_ship(ci: CanvasItem, xf: Transform2D, kind: String, col: Color, at: float, thrust: float, cargo_n: int, lit: float, cargo_col: Color, zoom: float) -> void:
	var pilot := col.lerp(Color("aed581"), 0.4)
	if xf.get_scale().x * 42.0 * zoom >= SMALL_SHIP_PX[opt_quality]:
		Art.draw_ship(ci, xf, kind, col, at, thrust, cargo_n, pilot, true, lit, cargo_col, ship_trail)
		return
	var shade := snappedf(lit, 0.1)
	var key := "%s|%s|%.1f|%s" % [kind, col.to_html(), shade, cargo_col.to_html() if cargo_n > 0 else ""]
	if not small_meshes.has(key):
		if small_meshes.size() > 300:
			small_meshes_old = small_meshes
			small_meshes = {}
		build_small_ship(kind, col, pilot, shade, cargo_n > 0, cargo_col)
		small_meshes[key] = mb_take()
	ci.draw_mesh(small_meshes[key], null, xf)
	var trail: int = ship_trail[0]
	for side in [-5.0, 5.0]:
		var fl := (10.0 + 12.0 * thrust) * (0.8 + 0.3 * Art.hash1(floorf(at * 30.0) + side))
		if ship_trail[1] == 0 and trail == 0:
			batch_v.append_array(xf * PackedVector2Array([Vector2(-19, side - 3), Vector2(-19 - fl, side), Vector2(-19, side + 3)]))
			batch_c.append_array(PackedColorArray([Color(1.0, 0.7, 0.35, 0.85), Color(1.0, 0.45, 0.1, 0.75), Color(1.0, 0.7, 0.35, 0.85)]))
			continue
		var tc: Color = Looks.trail_color(ship_trail[1], Color(1.0, 0.45, 0.1), at, 0.0)
		if trail in [0, 1, 6]:
			var ln := fl if trail == 0 else 12.0 + 50.0 * thrust
			batch_v.append_array(xf * PackedVector2Array([Vector2(-19, side - 3), Vector2(-19 - ln, side), Vector2(-19, side + 3)]))
			batch_c.append_array(PackedColorArray([Color(tc.lightened(0.5), 0.85), Color(tc, 0.7), Color(tc.lightened(0.5), 0.85)]))
		else:   # pieces drifting behind the ship
			for k in 4:
				var ph := fposmod(at * 1.4 + k * 0.25, 1.0)
				batch_dot(xf * Vector2(-19 - ph * (12.0 + 50.0 * thrust), side * (1.0 + 0.4 * ph)), 3.4 * (1.0 - 0.5 * ph) * xf.get_scale().x,
					Color(Looks.trail_color(ship_trail[1], Color(1.0, 0.55, 0.2), at, ph).lightened(0.2), 0.8 * (1.0 - ph)), 6)


func build_small_ship(kind: String, col: Color, pilot: Color, shade: float, cargo: bool, cargo_col: Color) -> void:
	var hull := Art.sh(Color(0.80, 0.82, 0.86), shade)
	var under := Art.sh(Color(0.50, 0.52, 0.57), shade)
	var wing := Art.sh(col.darkened(0.2), shade)
	for s in [-1.0, 1.0]:
		mb_poly(PackedVector2Array([Vector2(0, s * 6), Vector2(-13, s * 17.5), Vector2(-18.5, s * 16.5), Vector2(-13, s * 6)]), wing)
	if kind == "scout":
		mb_poly(PackedVector2Array([Vector2(22, 0), Vector2(12, -4), Vector2(-8, -6), Vector2(-18, -5), Vector2(-20, 0), Vector2(-18, 5), Vector2(-8, 6), Vector2(12, 4)]), hull)
		mb_poly(PackedVector2Array([Vector2(22, 0), Vector2(12, 4), Vector2(-8, 6), Vector2(-18, 5), Vector2(-18, 2), Vector2(14, 1)]), under)
		mb_line(Vector2(-16, 0), Vector2(6, 0), 1.2, Art.sh(col, shade))
	else:
		mb_poly(PackedVector2Array([Vector2(21, 0), Vector2(13, -6), Vector2(-2, -9), Vector2(-16, -8.5), Vector2(-19, -4), Vector2(-19, 4), Vector2(-16, 8.5), Vector2(-2, 9), Vector2(13, 6)]), hull)
		mb_poly(PackedVector2Array([Vector2(21, 0), Vector2(13, 6), Vector2(-2, 9), Vector2(-16, 8.5), Vector2(-19, 4), Vector2(-19, 1), Vector2(16, 1)]), under)
		mb_line(Vector2(-14, -6.5), Vector2(10, -4.6), 1.4, Art.sh(col, shade))
		mb_line(Vector2(-14, 6.5), Vector2(10, 4.6), 1.4, Art.sh(col, shade))
		mb_rect(Rect2(-15, -2.4, 18, 4.8), Art.sh(cargo_col if cargo else Color(0.22, 0.22, 0.25), shade))
	mb_ell(Vector2(10, 0), 5.8, 4.0, Art.sh(Color(0.3, 0.5, 0.62), shade), 12)
	mb_disc(Vector2(9.5, 0), 2.2, Art.sh(pilot, shade), 8)
