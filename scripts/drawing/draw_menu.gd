extends "res://scripts/drawing/draw_hud.gd"
## Drawing the main menu: an animated space scene behind the title, and the menu pages
## (main buttons, match setup, how to play, settings, records).

const GAME_VERSION := "v0.5"
const TIPS := [
	"Tip: at the start, click rocks near your planet, then click your Grinder Mill.",
	"Tip: ice rocks drop crystal, iron rocks drop metal and copper, gold rocks drop gold.",
	"Tip: inside a satellite, shoot wooden boxes to break them. Most have loot inside!",
	"Tip: you can't repair while you are being shot. Move lanes with W and S to escape.",
	"Tip: every alien eats. Build farms before your workers start to starve.",
	"Tip: destroy a planet and you take half of its energy, food and materials.",
	"Tip: metal boxes block satellite doorways. Right click and drag them away.",
	"Tip: Engineers make your cannons reload faster and repairs cheaper.",
]

# the scene is made once (random shapes), then only animated
var mn_ready: bool = false
var mn_land: Array = []       # continents on your planet: [longitude, latitude, size]
var mn_clouds: Array = []
var mn_rival_land: Array = []
var mn_rocks: Array = []      # drifting asteroids
var mn_rock_tris: Array = []  # a few rock shapes, already cut into triangles
var mn_orbits: Array = []     # planets going around the sun
var mn_ships: Array = []
var mn_sparks: Array = []
var mn_last_shot: int = -1
var mn_last_t: float = 0.0
# shader-painted sun and planets behind the menu (made by menu_fx_setup)
var mn_sun: ColorRect = null
var mn_you: Node2D = null
var mn_rival: Node2D = null
var mn_sat = null


## Makes the shader sun and the two shader planets that sit under the menu drawing.
## Called once from main.gd, before the menu view is added to the same layer.
func menu_fx_setup(layer: CanvasLayer) -> void:
	mn_sun = ColorRect.new()
	var sm := ShaderMaterial.new()
	sm.shader = SUN_SHADER
	sm.set_shader_parameter("core", 0.3)
	mn_sun.material = sm
	mn_sun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mn_sun.visible = false
	layer.add_child(mn_sun)
	mn_you = make_menu_globe_node(layer, COLORS[0], 3.0, 0.0)
	mn_rival = make_menu_globe_node(layer, Color("ef5350"), 41.0, 0.55)


func make_menu_globe_node(layer: CanvasLayer, col: Color, seed_v: float, dmg: float) -> Node2D:
	var n := Node2D.new()
	n.visible = false
	for mode in [1, 0]:
		var pl := Polygon2D.new()
		var m := ShaderMaterial.new()
		m.shader = PLANET_SHADER
		m.set_shader_parameter("mode", mode)
		m.set_shader_parameter("planet_r", 1.0)
		m.set_shader_parameter("halo_r", 1.35)
		m.set_shader_parameter("seed", seed_v)
		m.set_shader_parameter("damage", dmg)
		pl.material = m
		if mode == 1:
			pl.polygon = PackedVector2Array([Vector2(-1.35, -1.35), Vector2(1.35, -1.35), Vector2(1.35, 1.35), Vector2(-1.35, 1.35)])
		else:
			pl.polygon = menu_circle(Vector2.ZERO, 1.0, 96)
			pl.antialiased = true
		n.add_child(pl)
	layer.add_child(n)
	menu_globe_colors(n, col)
	return n


func menu_globe_colors(n: Node2D, col: Color) -> void:
	var land := col.lerp(Color(0.35, 0.55, 0.3), 0.35).darkened(0.15)
	var ocean := Color(0.04, 0.14, 0.34).lerp(col.darkened(0.55), 0.3)
	var atmo := col.lightened(0.25).lerp(Color(0.6, 0.85, 1.0), 0.35)
	for c in n.get_children():
		var m: ShaderMaterial = (c as Polygon2D).material
		m.set_shader_parameter("land_col", Vector3(land.r, land.g, land.b))
		m.set_shader_parameter("ocean_col", Vector3(ocean.r, ocean.g, ocean.b))
		m.set_shader_parameter("atmo_col", Vector3(atmo.r, atmo.g, atmo.b))
		n.set_meta("col", col)


func place_menu_globe(n: Node2D, c: Vector2, r: float, light: Vector2, flash: float) -> void:
	if n == null:
		return
	n.visible = true
	n.position = c
	n.scale = Vector2(r, r)
	for ch in n.get_children():
		var m: ShaderMaterial = (ch as Polygon2D).material
		m.set_shader_parameter("light_dir", light)
		m.set_shader_parameter("cloud_rot", t * 0.02)
		m.set_shader_parameter("flash", flash)


func hide_menu_fx() -> void:
	if mn_sun != null:
		mn_sun.visible = false
		mn_you.visible = false
		mn_rival.visible = false


func menu_init() -> void:
	mn_ready = true
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for i in 14:
		mn_land.append([r.randf() * TAU, r.randf_range(-0.8, 0.8), r.randf_range(0.1, 0.26)])
	for i in 9:
		mn_clouds.append([r.randf() * TAU, r.randf_range(-0.85, 0.85), r.randf_range(0.08, 0.2)])
	for i in 8:
		mn_rival_land.append([r.randf() * TAU, r.randf_range(-0.7, 0.7), r.randf_range(0.15, 0.3)])
	for k in 5:
		var pts := PackedVector2Array()
		var n := r.randi_range(7, 10)
		for j in n:
			pts.append(Vector2.from_angle(j * TAU / n + r.randf_range(-0.2, 0.2)) * r.randf_range(0.7, 1.0))
		var tris := PackedVector2Array()
		for idx in Geometry2D.triangulate_polygon(pts):
			tris.append(pts[idx])
		mn_rock_tris.append(tris)
	for i in 46:
		var depth := r.randf()
		mn_rocks.append({"x": r.randf(), "y": r.randf_range(0.5, 1.05), "d": depth, "s": r.randi() % 5,
			"r": lerpf(5.0, 26.0, depth * depth), "rot": r.randf() * TAU, "rs": r.randf_range(-0.6, 0.6),
			"col": [Color("6d5f55"), Color("7b6b5e"), Color("8fa3b8"), Color("9e8a50")][r.randi() % 4]})
	for i in 5:
		mn_orbits.append({"a": r.randf() * TAU, "sp": r.randf_range(0.03, 0.07) / (1.0 + i * 0.35), "col": COLORS[(i + 2) % COLORS.size()],
			"r": r.randf_range(7.0, 13.0), "moon": r.randf() < 0.5})
	for i in 4:
		mn_ships.append({"ph": r.randf(), "sp": r.randf_range(0.05, 0.09), "side": r.randf_range(-1.0, 1.0)})


# =====================================================================
# Drawing: main menu
# =====================================================================
func draw_menu(ci: CanvasItem) -> void:
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	if opt_fps and state != "menu":
		text(ci, Vector2(size.x - 92 * u, size.y - 10 * u), "%d FPS" % Engine.get_frames_per_second(), int(13 * u), Color(0.7, 1.0, 0.7, 0.8))
	if state != "menu":
		hide_menu_fx()
		return
	if not mn_ready:
		menu_init()
	batch_begin(ci)
	var dt := clampf(t - mn_last_t, 0.0, 0.1)
	mn_last_t = t
	draw_menu_scene(ci, size, u, dt)
	var fade := clampf((t - menu_t) / 0.35, 0.0, 1.0)
	match menu_page:
		"play":
			draw_menu_play(ci, size, u, fade)
		"how":
			draw_menu_how(ci, size, u, fade)
		"records":
			draw_menu_records(ci, size, u, fade)
		"main":
			draw_menu_main(ci, size, u, fade)
		_:
			draw_menu_extra(ci, size, u, fade)
	if opt_fps:
		text(ci, Vector2(size.x - 92 * u, size.y - 10 * u), "%d FPS" % Engine.get_frames_per_second(), int(13 * u), Color(0.7, 1.0, 0.7, 0.8))
	# the whole menu fades in from black when you arrive from a match or at startup
	if t < 1.2:
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1.0 - t / 1.2))


# ---------------------------------------------------------------------
# The space scene behind the menu
# ---------------------------------------------------------------------
func draw_menu_scene(ci: CanvasItem, size: Vector2, u: float, dt: float) -> void:
	var h := size.y
	var par := (mouse - size * 0.5) / size   # the mouse tilts the view a little (parallax)
	# the nebula and star layers are painted by the space shader behind this layer (see sync_fancy);
	# a few extra bright foreground stars drift past on top
	for s in stars:
		if s.z < 0.75:
			continue
		var depth: float = s.z
		var x: float = fposmod(s.x * size.x - t * (3.0 + depth * 10.0) - par.x * depth * 30.0, size.x)
		var y: float = s.y * size.y - par.y * depth * 30.0
		var tw := 0.35 + 0.65 * absf(sin(t * (0.6 + depth) + s.x * 40.0))
		batch_dot(Vector2(x, y), (0.5 + depth * 1.4) * u, Color(0.85, 0.9, 1.0, (0.2 + 0.6 * depth) * tw), 6)
	batch_flush(ci)
	# shooting stars every few seconds
	var sp := fmod(t, 6.5) / 1.1
	if sp < 1.0:
		var k := int(t / 6.5)
		var s0 := Vector2(fposmod(k * 0.37, 0.7) + 0.2, fposmod(k * 0.23, 0.3)) * size
		var dir := Vector2(-1.0, 0.45).normalized()
		var head := s0 + dir * sp * size.x * 0.35
		for j in 10:
			var a := head - dir * j * 9.0 * u
			ci.draw_line(a, a - dir * 9.0 * u, Color(1, 1, 1, (1.0 - j / 10.0) * (1.0 - sp) * 0.8), (2.4 - j * 0.2) * u)

	# ---- the sun on the right, with planets going around it ----
	var sun := Vector2(size.x * 1.02, h * 0.5) - par * 8.0
	var sr := h * 0.3
	if mn_sun != null:
		var half := sr / 0.3
		mn_sun.visible = true
		mn_sun.position = sun - Vector2(half, half)
		mn_sun.size = Vector2(half, half) * 2.0
	# orbit lanes (seen at an angle) and planets on them
	for i in mn_orbits.size():
		var o: Dictionary = mn_orbits[i]
		var rx := sr * 1.55 + i * h * 0.15
		var ry := rx * 0.32
		var pts := PackedVector2Array()
		for j in 65:
			var a := PI * 0.5 + j * PI / 64.0
			pts.append(sun + Vector2(cos(a) * rx, sin(a) * ry))
		ci.draw_polyline(pts, Color(o["col"], 0.18), 1.5 * u, true)
		o["a"] = float(o["a"]) + float(o["sp"]) * dt
		var a: float = PI * 0.5 + fposmod(float(o["a"]), PI)
		var pp := sun + Vector2(cos(a) * rx, sin(a) * ry)
		var pr: float = float(o["r"]) * u * (0.8 + 0.4 * (1.0 + sin(a)) * 0.5)
		draw_menu_ball(ci, pp, pr, o["col"], (sun - pp).normalized())
		if o["moon"]:
			var ma := t * 0.8 + i
			ci.draw_circle(pp + Vector2(cos(ma) * pr * 2.2, sin(ma) * pr * 0.8), pr * 0.28, Color("b0bec5"))

	# ---- the broken satellite tumbling past ----
	var sat_p := fposmod(t * 0.018, 1.0)
	var sat_c := Vector2(lerpf(size.x * 1.1, -size.x * 0.1, sat_p), h * (0.3 + 0.08 * sin(sat_p * 6.0))) - par * 20.0
	if mn_sat == null:
		mn_sat = Satellite.new()
		mn_sat.seed = 7.0
		mn_sat.broken_side = 1
	mn_sat.pos = sat_c
	mn_sat.rot = t * 0.18
	mn_sat.size = 0.9 * u
	Art.draw_satellite(ci, mn_sat, (sun - sat_c).normalized(), t)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var ping := fposmod(t * 0.5, 1.0)
	ci.draw_arc(sat_c, (30.0 + ping * 70.0) * u, 0, TAU, 40, Color(1.0, 0.85, 0.3, (1.0 - ping) * 0.35), 1.5 * u, true)

	# ---- the rival planet (top left), cracked from your shots ----
	var rv := Vector2(size.x * 0.13, h * 0.2) + Vector2(sin(t * 0.2), cos(t * 0.17)) * 6.0 * u - par * 30.0
	var rr2 := h * 0.075
	var flash := 0.0
	var cycle := fmod(t, 4.0)
	if cycle > 1.35 and cycle < 1.65:
		flash = 1.0 - (cycle - 1.35) / 0.3
	place_menu_globe(mn_rival, rv, rr2, (sun - rv).normalized(), flash)
	# smoke from the burning side
	for k in 4:
		var ph := fposmod(t * 0.3 + k / 4.0, 1.0)
		var sp0 := rv + Vector2.from_angle(2.6 + k * 0.25) * rr2 * 0.8
		ci.draw_circle(sp0 + Vector2(-ph * 30.0, -ph * 50.0) * u, (4.0 + ph * 14.0) * u, Color(0.2, 0.17, 0.16, (1.0 - ph) * 0.35))
	for k in 5:   # cracks
		var a0 := 2.2 + k * 0.5
		var c0 := rv + Vector2.from_angle(a0) * rr2 * 0.95
		var c1 := c0 + Vector2.from_angle(a0 + PI + 0.4) * rr2 * 0.35
		ci.draw_polyline(PackedVector2Array([c0, c1, c1 + Vector2.from_angle(a0 + PI - 0.3) * rr2 * 0.2]), Color(0.15, 0.03, 0.02, 0.8), 2.0 * u)
	if flash > 0.0:
		ci.draw_circle(rv, rr2 * (1.0 + 0.3 * flash), Color(1.0, 0.8, 0.5, 0.25 * flash))
	text(ci, rv + Vector2(-rr2, rr2 + 20 * u), "Rival planet", int(12 * u), Color(1, 0.6, 0.55, 0.55))

	# ---- your planet (bottom left) ----
	var yp := Vector2(size.x * 0.11, h * 0.92) - par * 45.0
	var yr := h * 0.25
	var pc: Color = COLORS[my_pick]
	var to_sun := (sun - yp).normalized()
	if mn_you != null and mn_you.get_meta("col", Color.BLACK) != pc:
		menu_globe_colors(mn_you, pc)
	place_menu_globe(mn_you, yp, yr, to_sun, 0.0)
	# the same buildings and aliens as in the game, standing on the top edge
	var bsc := BSCALE * u * 0.95
	var gun_a := -1.02
	var bdirs := [[-1.66, "farm"], [-1.33, "hangar"], [-0.7, "mill"], [-0.4, "shield"]]
	var dummy := {"anim": t, "busy": 1.0, "door": 0.5 + 0.5 * sin(t * 0.7), "aim": 0.0, "recoil": 0.0, "cd": 0.0, "grow": 0.75 + 0.2 * sin(t * 0.4), "slot": 0}
	for bd in bdirs:
		var ba: float = bd[0]
		var bp := yp + Vector2.from_angle(ba) * (yr - 3.0 * u)
		cur_dark = clampf(-Vector2.from_angle(ba).dot(to_sun) * 0.5 + 0.05, 0.0, 0.45)
		ci.draw_set_transform(bp, ba + PI / 2.0, Vector2(bsc, bsc))
		draw_building_shape(ci, bd[1], dummy, pc)
		building_extras(ci, bd[1], dummy, pc)
	# the cannon turns to aim at the rival planet, and kicks back when it fires
	var gun_base := yp + Vector2.from_angle(gun_a) * (yr - 3.0 * u)
	var pivot := gun_base + Vector2.from_angle(gun_a) * 14.0 * bsc
	var aim := (rv - pivot).normalized()
	var cyc0 := fmod(t, 4.0)
	var gun := {"anim": t, "aim": aim.angle() - gun_a, "recoil": maxf(0.0, 1.0 - cyc0 / 0.3) if cyc0 < 0.3 else 0.0, "cd": 0.0, "slot": 1}
	cur_dark = 0.0
	ci.draw_set_transform(gun_base, gun_a + PI / 2.0, Vector2(bsc, bsc))
	draw_building_shape(ci, "cannon", gun, pc)
	building_extras(ci, "cannon", gun, pc)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var muzzle := pivot + aim * 44.0 * bsc
	# aliens strolling between the buildings
	for k in 3:
		var wa: float = [-1.5, -1.17, -0.86][k] + sin(t * 0.25 + k * 2.0) * 0.05
		var walking := absf(cos(t * 0.25 + k * 2.0)) > 0.2
		var face := 1.0 if cos(t * 0.25 + k * 2.0) > 0.0 else -1.0
		var role: String = ["pilot", "farmer", "engineer"][k]
		var base := yp + Vector2.from_angle(wa) * (yr - 1.0 * u)
		Art.draw_alien(ci, Transform2D(wa + PI / 2.0, Vector2(face, 1.0) * 2.25 * bsc, 0.0, base), role, pc.lerp(Color("aed581"), 0.4), t * 1.3 + k, walking, fmod(t + k, 4.0) < 0.12, 0.6, false, 1.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# laser shots at the rival planet every 4 seconds
	if cycle < 1.4:
		var f := cycle / 1.35
		if f <= 1.0:
			var head := muzzle.lerp(rv, f)
			var tail := muzzle.lerp(rv, maxf(0.0, f - 0.12))
			ci.draw_line(tail, head, Color(pc, 0.35), 10.0 * u)
			ci.draw_line(tail, head, Color(1, 1, 1, 0.95), 3.0 * u)
			ci.draw_circle(muzzle, (8.0 - f * 6.0) * u, Color(1, 1, 0.8, 0.8))
	var shot := int(t / 4.0)
	if cycle > 1.35 and shot != mn_last_shot:
		mn_last_shot = shot
		var hit := rv - aim * rr2 * 0.9
		for j in 18:
			mn_sparks.append({"p": hit, "v": Vector2.from_angle(randf() * TAU) * randf_range(30.0, 160.0) * u, "l": randf_range(0.4, 1.0), "c": Color(1.0, randf_range(0.5, 0.9), 0.3)})
	for i in range(mn_sparks.size() - 1, -1, -1):
		var s: Dictionary = mn_sparks[i]
		s["l"] = float(s["l"]) - dt
		s["p"] = (s["p"] as Vector2) + (s["v"] as Vector2) * dt
		if float(s["l"]) <= 0.0:
			mn_sparks.remove_at(i)
		else:
			batch_dot(s["p"], 2.2 * u, Color(s["c"], float(s["l"])), 6)

	# ---- mining ships flying out to the rocks and back ----
	for sh in mn_ships:
		var ph := fposmod(float(sh["ph"]) + t * float(sh["sp"]), 1.0)
		var go := ph < 0.5
		var f := ph * 2.0 if go else (1.0 - ph) * 2.0
		var a := yp + Vector2.from_angle(-0.35 + float(sh["side"]) * 0.25) * yr * 1.02
		var b := Vector2(size.x * (0.45 + float(sh["side"]) * 0.15), h * (0.82 + float(sh["side"]) * 0.08))
		var mid := (a + b) * 0.5 + Vector2(0, -h * 0.12)
		var e := smoothstep(0.0, 1.0, f)
		var p := a.lerp(mid, e).lerp(mid.lerp(b, e), e)
		var p2 := a.lerp(mid, e + 0.01).lerp(mid.lerp(b, e + 0.01), e + 0.01)
		var dir := (p2 - p).normalized() * (1.0 if go else -1.0)
		for j in 8:
			batch_dot(p - dir * (8.0 + j * 4.0) * u, (3.0 - j * 0.3) * u, Color(0.5, 0.85, 1.0, 0.5 - j * 0.06), 6)
		var pcol: Color = COLORS[my_pick]
		Art.draw_ship(ci, Transform2D(dir.angle(), Vector2(0.75, 0.75) * u, 0.0, p), "miner", pcol, t + float(sh["ph"]) * 10.0, 1.0,
				0 if go else 4, pcol.lerp(Color("aed581"), 0.4), true, 1.0, Color("a1887f"))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# ---- asteroids drifting across the bottom ----
	for rk in mn_rocks:
		var depth: float = rk["d"]
		var x := fposmod(float(rk["x"]) * size.x * 1.2 - t * (6.0 + depth * 22.0) * u - par.x * depth * 60.0, size.x * 1.2) - size.x * 0.1
		var y := float(rk["y"]) * h - par.y * depth * 40.0
		var rad: float = float(rk["r"]) * u
		var xf := Transform2D(float(rk["rot"]) + t * float(rk["rs"]), Vector2(rad, rad), 0.0, Vector2(x, y))
		var tris: PackedVector2Array = mn_rock_tris[int(rk["s"])]
		var col: Color = (rk["col"] as Color).darkened(0.5 - depth * 0.4)
		var to_sun_r := Vector2(1.0, -0.15).normalized()
		var rot := float(rk["rot"]) + t * float(rk["rs"])
		batch_v.append_array(xf * tris)
		var cols := PackedColorArray()
		cols.resize(tris.size())
		cols.fill(col.darkened(0.35))
		batch_c.append_array(cols)
		var xf2 := Transform2D(rot, Vector2(rad, rad) * 0.82, 0.0, Vector2(x, y) + to_sun_r * rad * 0.1)
		batch_v.append_array(xf2 * tris)
		var cols2 := PackedColorArray()
		cols2.resize(tris.size())
		cols2.fill(col)
		batch_c.append_array(cols2)
		var xf3 := Transform2D(rot, Vector2(rad, rad) * 0.5, 0.0, Vector2(x, y) + to_sun_r * rad * 0.3)
		batch_v.append_array(xf3 * tris)
		var cols3 := PackedColorArray()
		cols3.resize(tris.size())
		cols3.fill(col.lightened(0.2))
		batch_c.append_array(cols3)
		if rad > 12.0:
			batch_dot(Vector2(x, y) + Vector2(-0.2, 0.25).rotated(rot) * rad, rad * 0.2, col.darkened(0.45), 10)
			batch_dot(Vector2(x, y) + Vector2(0.25, -0.15).rotated(rot) * rad, rad * 0.14, col.darkened(0.4), 8)
			if (rk["col"] as Color) == Color("9e8a50"):
				batch_dot(Vector2(x, y) + Vector2(0.1, 0.1).rotated(rot) * rad, rad * 0.08, Color(1.0, 0.9, 0.5, 0.6 + 0.4 * sin(t * 3.0 + x)), 6)
			elif (rk["col"] as Color) == Color("8fa3b8"):
				batch_dot(Vector2(x, y) + Vector2(-0.1, -0.2).rotated(rot) * rad, rad * 0.1, Color(1.0, 1.0, 1.0, 0.5), 6)
	batch_flush(ci)
	# darken the edges so the menu stands out
	for k in 6:
		var w := (90.0 - k * 15.0) * u
		ci.draw_rect(Rect2(0, 0, size.x, w), Color(0, 0, 0, 0.07))
		ci.draw_rect(Rect2(0, h - w, size.x, w), Color(0, 0, 0, 0.07))


## A small far planet with a lit side and a dark side.
func draw_menu_ball(ci: CanvasItem, c: Vector2, r: float, col: Color, light: Vector2) -> void:
	for k in 3:
		ci.draw_circle(c, r * (1.15 + k * 0.18), Color(col.lightened(0.3), 0.07))
	ci.draw_circle(c, r, col.darkened(0.25))
	ci.draw_circle(c + light * r * 0.12, r * 0.88, col.darkened(0.05))
	ci.draw_circle(c + light * r * 0.25, r * 0.66, col.lightened(0.1))
	# cloud bands
	ci.draw_arc(c, r * 0.55, light.angle() + 1.2, light.angle() + 2.4, 8, Color(1, 1, 1, 0.25), r * 0.14)
	ci.draw_arc(c, r * 0.3, light.angle() - 2.0, light.angle() - 0.8, 8, Color(1, 1, 1, 0.2), r * 0.1)
	ci.draw_circle(c + light * r * 0.5, r * 0.2, Color(1, 1, 1, 0.35))
	var shadow := Geometry2D.clip_polygons(menu_circle(c, r, 24), menu_circle(c + light * r * 0.55, r * 1.05, 24))
	for part in shadow:
		if part.size() >= 3:
			ci.draw_colored_polygon(part, Color(0, 0, 0.05, 0.55))
	ci.draw_arc(c, r * 0.98, light.angle() - 1.1, light.angle() + 1.1, 16, Color(col.lightened(0.6), 0.6), maxf(1.0, r * 0.08), true)


func menu_circle(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2.from_angle(i * TAU / n) * r)
	return pts


## A big planet that turns: continents slide across and squash at the edges, with clouds,
## a night side with city lights, and a glowing atmosphere.
func draw_menu_globe(ci: CanvasItem, c: Vector2, r: float, col: Color, land: Array, spin: float, light: Vector2, land_col: Color, lights := false) -> void:
	for k in 6:
		ci.draw_circle(c, r * (1.02 + k * 0.035), Color(col, 0.07 - k * 0.01))
	ci.draw_circle(c, r, col.darkened(0.35))
	ci.draw_circle(c - light * r * 0.04, r * 0.96, col.darkened(0.15))
	var night: Array = []
	for blob in land:
		var lon: float = float(blob[0]) + spin
		var front := cos(lon)
		if front <= 0.05:
			continue
		var lat: float = blob[1]
		var p := c + Vector2(sin(lon) * cos(lat * 1.2), sin(lat)) * r * 0.92
		var sz: float = float(blob[2]) * r
		mb_ell(p, sz * front, sz * 0.8 * cos(lat), land_col, 16)
		mb_ell(p + Vector2(-0.15, -0.2) * sz * front, sz * front * 0.55, sz * 0.45 * cos(lat), land_col.lightened(0.12), 12)
		if lights:
			night.append([p, sz * front])
	var land_mesh := mb_take()
	if land_mesh != null:
		ci.draw_mesh(land_mesh, null)
		ci.get_meta(&"kept").append(land_mesh)
	# polar caps
	for cap in Geometry2D.intersect_polygons(menu_circle(c, r * 0.97, 32), menu_circle(c - Vector2(0, r * 1.62), r * 0.75, 32)):
		if cap.size() >= 3:
			ci.draw_colored_polygon(cap, Color(0.92, 0.96, 1.0, 0.8))
	# clouds go around a bit faster than the ground
	for cl in mn_clouds:
		var lon: float = float(cl[0]) + spin * 1.6
		var front := cos(lon)
		if front <= 0.1:
			continue
		var lat: float = cl[1]
		var p := c + Vector2(sin(lon) * cos(lat), sin(lat)) * r * 0.9
		var sz: float = float(cl[2]) * r
		mb_ell(p, sz * 1.6 * front, sz * 0.45, Color(1, 1, 1, 0.42), 14)
	var cloud_mesh := mb_take()
	if cloud_mesh != null:
		ci.draw_mesh(cloud_mesh, null)
		ci.get_meta(&"kept").append(cloud_mesh)
	# the night side
	var dark := Geometry2D.clip_polygons(menu_circle(c, r, 48), menu_circle(c + light * r * 0.5, r * 1.08, 48))
	for part in dark:
		if part.size() >= 3:
			ci.draw_colored_polygon(part, Color(0.0, 0.01, 0.06, 0.62))
	# city lights where land is in the dark
	if lights:
		for nl in night:
			var p: Vector2 = nl[0]
			if (p - c).dot(light) < -r * 0.25:
				var n := int(nl[1] / (r * 0.03))
				for j in mini(n, 7):
					var off := Vector2(sin(j * 2.3), cos(j * 1.7)) * float(nl[1]) * 0.5
					batch_dot(p + off, r * 0.012 + 0.6, Color(1.0, 0.85, 0.45, 0.55 + 0.3 * sin(t * 3.0 + j)), 6)
		batch_flush(ci)
	# rim light from the sun
	ci.draw_arc(c, r * 0.985, light.angle() - 1.2, light.angle() + 1.2, 40, Color(col.lightened(0.5), 0.55), r * 0.03, true)


# ---------------------------------------------------------------------
# Menu pages
# ---------------------------------------------------------------------
func draw_menu_title(ci: CanvasItem, size: Vector2, u: float, y: float, fs: int) -> void:
	var mx := size.x * 0.5
	var bob := sin(t * 0.8) * 3.0 * u
	var title := "ATTACK ON PLANETS"
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var ty := y + bob
	# soft pulsing glow behind the letters
	var pulse := 0.75 + 0.25 * sin(t * 1.5)
	for k in 8:
		var o := Vector2.from_angle(k * TAU / 8.0 + t * 0.5) * (7.0 + k % 2 * 4.0) * u
		ctext(ci, Vector2(mx, ty) + o, title, fs, Color(1.0, 0.5, 0.05, 0.06 * pulse))
	# deep shadow, then a thick dark-bronze outline
	ctext(ci, Vector2(mx + 5 * u, ty + 7 * u), title, fs, Color(0, 0, 0, 0.75))
	for k in 12:
		var o := Vector2.from_angle(k * TAU / 12.0) * 4.0 * u
		ctext(ci, Vector2(mx, ty) + o, title, fs, Color(0.24, 0.08, 0.0))
	# metal bands: a deep orange base, bright gold, and a pale top shine
	ctext(ci, Vector2(mx, ty + 3.0 * u), title, fs, Color("e65100"))
	ctext(ci, Vector2(mx, ty), title, fs, Color("ffc107"))
	ctext(ci, Vector2(mx, ty - 2.0 * u), title, fs, Color(1.0, 0.95, 0.7, 0.3))
	# sparkles that pop on the letters
	for k in 5:
		var ph := fposmod(t * 0.35 + k * 0.23, 1.0)
		var sx := mx - w * 0.5 + fposmod(k * 0.37 + floorf(t * 0.35 + k * 0.23) * 0.29, 1.0) * w
		var sy := ty - fs * (0.2 + 0.45 * fposmod(k * 0.61, 1.0))
		var a := sin(ph * PI)
		var len := (6.0 + 8.0 * a) * u
		ci.draw_line(Vector2(sx - len, sy), Vector2(sx + len, sy), Color(1, 1, 0.9, a), 2.0 * u)
		ci.draw_line(Vector2(sx, sy - len), Vector2(sx, sy + len), Color(1, 1, 0.9, a), 2.0 * u)
		ci.draw_circle(Vector2(sx, sy), 3.0 * u * a, Color(1, 1, 1, a))
	# a laser line sweeping under the title, with little planet markers at both ends
	var ly := ty + fs * 0.32
	ci.draw_line(Vector2(mx - w * 0.5, ly), Vector2(mx + w * 0.5, ly), Color(1.0, 0.6, 0.2, 0.3), 2.0 * u)
	var sx2 := mx - w * 0.5 + fposmod(t * 0.45, 1.0) * w
	for k in 14:
		ci.draw_line(Vector2(sx2 - k * 6.0 * u, ly), Vector2(sx2 - (k + 1) * 6.0 * u, ly), Color(1.0, 0.9, 0.6, 0.9 - k * 0.065), (3.2 - k * 0.2) * u)
	Art.glow(ci, Vector2(sx2, ly), 4.0 * u, Color(1.0, 0.8, 0.4, 0.9))
	for side in [-1.0, 1.0]:
		var ep := Vector2(mx + side * (w * 0.5 + 18 * u), ly)
		ci.draw_circle(ep, 7.0 * u, Color("ffb300").darkened(0.3))
		ci.draw_circle(ep + Vector2(-1.5, -1.5) * u, 5.0 * u, Color("ffca28"))
		ci.draw_arc(ep, 12.0 * u, t * side, t * side + 4.4, 16, Color(1.0, 0.75, 0.3, 0.7), 1.5 * u, true)


## A big slanted menu button. sel = picked with the keyboard.
func menu_button(ci: CanvasItem, r: Rect2, label: String, sub: String, id: String, sel: bool, accent: Color, u: float, fade: float) -> void:
	var hov := r.has_point(mouse) or sel
	var slide := (10.0 * u) if hov else 0.0
	var rr := Rect2(r.position + Vector2(slide, 0), r.size)
	var sk := 14.0 * u
	var pts := PackedVector2Array([rr.position + Vector2(sk, 0), Vector2(rr.end.x, rr.position.y), Vector2(rr.end.x - sk, rr.end.y), Vector2(rr.position.x, rr.end.y)])
	if hov:
		var glow := PackedVector2Array()
		for p in pts:
			glow.append(rr.get_center() + (p - rr.get_center()) * Vector2(1.03, 1.18))
		ci.draw_colored_polygon(glow, Color(accent, 0.18 * fade))
	ci.draw_colored_polygon(pts, Color(accent.darkened(0.72 if not hov else 0.45), 0.92 * fade))
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_polyline(outline, Color(accent, (1.0 if hov else 0.55) * fade), 2.0 * u, true)
	ci.draw_colored_polygon(PackedVector2Array([pts[0], pts[0] + Vector2(7 * u, 0), pts[3] + Vector2(7 * u, 0), pts[3]]), Color(accent, fade))
	# little tech notches along the bottom edge
	for k in 6:
		var nx := rr.end.x - sk - 20.0 * u - k * 9.0 * u
		ci.draw_line(Vector2(nx, rr.end.y - 5 * u), Vector2(nx - 4 * u, rr.end.y - 5 * u), Color(accent, 0.45 * fade), 2.0 * u)
	# a light sheen that sweeps across when the mouse is on it
	if hov:
		var ph := fposmod(t * 0.9, 1.4)
		if ph < 1.0:
			var sx := rr.position.x + ph * rr.size.x
			var sheen := PackedVector2Array([Vector2(sx, rr.position.y), Vector2(sx + 26 * u, rr.position.y), Vector2(sx + 26 * u - sk, rr.end.y), Vector2(sx - sk, rr.end.y)])
			var clipped := Geometry2D.intersect_polygons(sheen, pts)
			for part in clipped:
				if part.size() >= 3:
					ci.draw_colored_polygon(part, Color(1, 1, 1, 0.12 * fade))
	var icon_c := rr.position + Vector2(38 * u, rr.size.y * 0.5)
	menu_icon(ci, id, icon_c, u, Color(accent.lightened(0.35), fade), hov)
	var tx := 64.0 * u
	text(ci, rr.position + Vector2(tx, rr.size.y * 0.5 + (2 if sub == "" else -4) * u + 8 * u), label, int(24 * u), Color(1, 1, 1, fade))
	if sub != "":
		text(ci, rr.position + Vector2(tx, rr.size.y * 0.5 + 22 * u), sub, int(12 * u), Color(1, 1, 1, 0.55 * fade))
	if hov:
		var ax := rr.end.x - 34 * u + sin(t * 6.0) * 3.0 * u
		var ay := rr.get_center().y
		ci.draw_colored_polygon(PackedVector2Array([Vector2(ax, ay - 8 * u), Vector2(ax + 10 * u, ay), Vector2(ax, ay + 8 * u)]), Color(accent.lightened(0.3), fade))
	ui_buttons.append({"r": r, "id": id, "arg": null, "on": true})


## Small icons on the big menu buttons.
func menu_icon(ci: CanvasItem, id: String, c: Vector2, u: float, col: Color, hov: bool) -> void:
	var s := u * (1.1 if hov else 1.0)
	match id:
		"m_play", "play":
			ci.draw_circle(c, 13.0 * s, Color(col, 0.18))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -8) * s, c + Vector2(9, 0) * s, c + Vector2(-5, 8) * s]), col)
		"m_how":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -7) * s, c + Vector2(-1, -9) * s, c + Vector2(-1, 9) * s, c + Vector2(-11, 7) * s]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(1, -9) * s, c + Vector2(11, -7) * s, c + Vector2(11, 7) * s, c + Vector2(1, 9) * s]), col.darkened(0.2))
			for k in 3:
				ci.draw_line(c + Vector2(-9, -4 + k * 4) * s, c + Vector2(-3, -5 + k * 4) * s, Color(0, 0, 0, 0.4), 1.0 * s)
				ci.draw_line(c + Vector2(3, -5 + k * 4) * s, c + Vector2(9, -4 + k * 4) * s, Color(0, 0, 0, 0.4), 1.0 * s)
		"m_settings":
			gear(ci, c, 11.0 * s, 8, t * (1.5 if hov else 0.3), col)
			ci.draw_circle(c, 4.0 * s, Color(0, 0, 0, 0.5))
		"m_records":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -9) * s, c + Vector2(8, -9) * s, c + Vector2(6, -1) * s, c + Vector2(2, 3) * s, c + Vector2(-2, 3) * s, c + Vector2(-6, -1) * s]), col)
			ci.draw_arc(c + Vector2(-8, -5) * s, 4.0 * s, PI * 0.5, PI * 1.5, 8, col, 2.0 * s)
			ci.draw_arc(c + Vector2(8, -5) * s, 4.0 * s, -PI * 0.5, PI * 0.5, 8, col, 2.0 * s)
			ci.draw_rect(Rect2(c + Vector2(-1.5, 3) * s, Vector2(3, 4) * s), col)
			ci.draw_rect(Rect2(c + Vector2(-6, 7) * s, Vector2(12, 3) * s), col)
			ci.draw_circle(c + Vector2(-2.5, -6) * s, 1.4 * s, Color(1, 1, 1, 0.7))
		"m_account":
			ci.draw_circle(c + Vector2(0, -4) * s, 6.0 * s, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-11, 11) * s, c + Vector2(-8, 4) * s, c + Vector2(0, 2) * s, c + Vector2(8, 4) * s, c + Vector2(11, 11) * s]), col)
		"net_host", "net_start":
			ci.draw_line(c + Vector2(-7, 11) * s, c + Vector2(-7, -11) * s, col, 2.5 * s)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -11) * s, c + Vector2(10, -6) * s, c + Vector2(-6, -1) * s]), col)
		"m_offline":
			play_icon(ci, "bot", c, s, col)
		"net_ready":
			ci.draw_arc(c, 11.0 * s, 0, TAU, 20, col, 2.0 * s)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-6, 0) * s, c + Vector2(-2, 5) * s, c + Vector2(7, -5) * s]), col, 2.5 * s)
		"m_quit":
			ci.draw_arc(c, 9.0 * s, -PI * 0.3, PI * 1.3, 20, col, 3.0 * s, true)
			ci.draw_line(c + Vector2(0, -11) * s, c + Vector2(0, -2) * s, col, 3.0 * s)
		_:
			ci.draw_circle(c, 6.0 * s, col)


const MAIN_ITEMS := [["PLAY", "Online games, or practice against bots", "m_play", "66bb6a"],
	["ACCOUNT", "Your name, your planet, your stats", "m_account", "29b6f6"],
	["SETTINGS", "Graphics, audio, controls, tutorial", "m_settings", "ab47bc"],
	["RECORDS", "Your wins and best matches", "m_records", "ffb300"],
	["QUIT", "", "m_quit", "ef5350"]]


func draw_menu_main(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	draw_menu_title(ci, size, u, size.y * 0.17, int(74 * u))
	ctext(ci, Vector2(size.x * 0.5, size.y * 0.17 + 46 * u), "Mine space rocks. Feed your aliens. Loot old satellites. Blow up rival planets.", int(17 * u), Color(0.85, 0.9, 1.0, 0.85 * fade))
	var bw := 360 * u
	var bh := 58 * u
	var y0 := size.y * 0.36
	var back := Rect2(size.x * 0.5 - bw * 0.5 - 26 * u, y0 - 20 * u, bw + 62 * u, MAIN_ITEMS.size() * (bh + 12 * u) + 28 * u)
	ci.draw_rect(back, Color(0.02, 0.04, 0.1, 0.45 * fade))
	for k in int(back.size.y / (4 * u)):
		if k % 2 == 0:
			ci.draw_line(Vector2(back.position.x, back.position.y + k * 4 * u), Vector2(back.end.x, back.position.y + k * 4 * u), Color(0.5, 0.7, 1.0, 0.025 * fade), 1.0)
	var scan_y := back.position.y + fposmod(t * 0.25, 1.0) * back.size.y
	ci.draw_line(Vector2(back.position.x, scan_y), Vector2(back.end.x, scan_y), Color(0.6, 0.85, 1.0, 0.12 * fade), 2.0 * u)
	menu_brackets(ci, back, u, Color(1.0, 0.75, 0.3, 0.8 * fade))
	for i in MAIN_ITEMS.size():
		var it: Array = MAIN_ITEMS[i]
		var r := Rect2(size.x * 0.5 - bw * 0.5, y0 + i * (bh + 12 * u), bw, bh)
		if r.has_point(mouse):
			menu_sel = i
		menu_button(ci, r, it[0], it[1], it[2], menu_sel == i, Color(it[3]), u, fade)
	# quick look at the match you would start
	var info := "%s  ·  playing as %s  ·  ID #%s" % [acct_name, NAMES[my_pick], acct_id]
	ctext(ci, Vector2(size.x * 0.5, y0 + 5 * (bh + 12 * u) + 18 * u), info, int(14 * u), Color(1, 1, 1, 0.55 * fade))
	# tip of the moment, bottom center
	var tip: String = TIPS[int(t / 7.0) % TIPS.size()]
	if not opt_tips:
		tip = ""
	var ta := 0.0 if tip == "" else clampf(minf(fmod(t, 7.0), 7.0 - fmod(t, 7.0)) * 2.0, 0.0, 1.0)
	var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x + 40 * u
	var tip_r := Rect2(size.x * 0.5 - tw * 0.5 - 16 * u, size.y - 52 * u, tw + 16 * u, 30 * u)
	ci.draw_rect(tip_r, Color(0.02, 0.04, 0.1, 0.75 * ta))
	ci.draw_rect(tip_r, Color(1.0, 0.8, 0.3, 0.35 * ta), false, 1.0)
	var bulb := tip_r.position + Vector2(16 * u, 15 * u)
	ci.draw_circle(bulb, 7.0 * u, Color(1.0, 0.85, 0.3, 0.25 * ta))
	ci.draw_circle(bulb, 4.5 * u, Color(1.0, 0.9, 0.45, ta))
	ci.draw_rect(Rect2(bulb + Vector2(-2.5, 4) * u, Vector2(5, 3) * u), Color(0.7, 0.72, 0.75, ta))
	ctext(ci, Vector2(size.x * 0.5 + 8 * u, size.y - 32 * u), tip, int(15 * u), Color(1.0, 0.93, 0.7, ta))
	text(ci, Vector2(size.x - 70 * u, size.y - 12 * u), GAME_VERSION, int(12 * u), Color(1, 1, 1, 0.35))
	text(ci, Vector2(14 * u, size.y - 12 * u), "Up/Down to pick, Enter to choose", int(12 * u), Color(1, 1, 1, 0.35))


## Corner brackets around a box (the "sci-fi frame" look).
func menu_brackets(ci: CanvasItem, r: Rect2, u: float, col: Color) -> void:
	var c := 18.0 * u
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var sx := 1.0 if is_equal_approx(corner.x, r.position.x) else -1.0
		var sy := 1.0 if is_equal_approx(corner.y, r.position.y) else -1.0
		ci.draw_line(corner, corner + Vector2(c * sx, 0), col, 3.0 * u)
		ci.draw_line(corner, corner + Vector2(0, c * sy), col, 3.0 * u)
		ci.draw_circle(corner + Vector2(5 * sx, 5 * sy) * u, 1.8 * u, col)


## The dark panel the other pages sit on, with a title and a BACK button.
func menu_page_panel(ci: CanvasItem, size: Vector2, u: float, fade: float, title: String, w := 940.0, hgt := 560.0) -> Rect2:
	var r := Rect2(size.x * 0.5 - w * u * 0.5, size.y * 0.5 - hgt * u * 0.5 + (1.0 - fade) * 30.0 * u, w * u, hgt * u)
	ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35 * fade))
	ci.draw_rect(Rect2(r.position + Vector2(6, 8) * u, r.size), Color(0, 0, 0, 0.45 * fade))
	# a dark glass panel that gets a little lighter toward the top
	var bands := 12
	for k in bands:
		var bh := r.size.y / bands
		var shade := 0.11 - k * 0.007
		ci.draw_rect(Rect2(r.position.x, r.position.y + k * bh, r.size.x, bh + 1.0), Color(0.02 + shade * 0.3, 0.03 + shade * 0.4, 0.08 + shade, 0.93 * fade))
	# faint grid
	var gs := 40.0 * u
	var gx := r.position.x + gs
	while gx < r.end.x:
		ci.draw_line(Vector2(gx, r.position.y), Vector2(gx, r.end.y), Color(0.5, 0.7, 1.0, 0.03 * fade), 1.0)
		gx += gs
	var gy := r.position.y + gs
	while gy < r.end.y:
		ci.draw_line(Vector2(r.position.x, gy), Vector2(r.end.x, gy), Color(0.5, 0.7, 1.0, 0.03 * fade), 1.0)
		gy += gs
	var scan := r.position.y + fposmod(t * 0.2, 1.0) * r.size.y
	ci.draw_line(Vector2(r.position.x, scan), Vector2(r.end.x, scan), Color(0.6, 0.85, 1.0, 0.08 * fade), 3.0 * u)
	ci.draw_rect(r, Color(0.5, 0.7, 1.0, 0.3 * fade), false, 2.0)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), Color(1.0, 0.75, 0.2, 0.8 * fade))
	menu_brackets(ci, r.grow(6 * u), u, Color(1.0, 0.75, 0.3, 0.9 * fade))
	# a small animated planet badge next to the page title
	var badge := r.position + Vector2(r.size.x - 170 * u, 37 * u)
	draw_menu_ball(ci, badge, 11 * u, COLORS[my_pick], Vector2(0.7, -0.7))
	ci.draw_arc(badge, 18 * u, t, t + 4.5, 20, Color(1.0, 0.8, 0.4, 0.6 * fade), 1.5 * u, true)
	text(ci, r.position + Vector2(28 * u, 46 * u), title, int(30 * u), Color(1.0, 0.85, 0.35, fade))
	menu_back_button(ci, Rect2(r.end.x - 140 * u, r.position.y + 18 * u, 120 * u, 40 * u), u, fade)
	# a thin glowing line under the page title
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(30 * u)).x
	var ly := r.position.y + 56 * u
	ci.draw_line(Vector2(r.position.x + 28 * u, ly), Vector2(r.position.x + 28 * u + tw, ly), Color(1.0, 0.75, 0.2, 0.6 * fade), 2.0 * u)
	var lx := r.position.x + 28 * u + fposmod(t * 0.6, 1.0) * tw
	Art.glow(ci, Vector2(lx, ly), 3.0 * u, Color(1.0, 0.85, 0.4, 0.8 * fade))
	return r


func menu_back_button(ci: CanvasItem, r: Rect2, u: float, fade: float) -> void:
	var hov := r.has_point(mouse)
	var col := Color("90a4ae") if not hov else Color("ffca28")
	ci.draw_rect(Rect2(r.position + Vector2(2, 3) * u, r.size), Color(0, 0, 0, 0.4 * fade))
	ci.draw_rect(r, Color(0.08, 0.1, 0.16, 0.95 * fade) if not hov else Color(0.2, 0.16, 0.06, 0.95 * fade))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.45)), Color(1, 1, 1, 0.05 * fade))
	ci.draw_rect(r, Color(col, 0.8 * fade), false, 1.5 * u)
	var ax := r.position.x + 20 * u - (sin(t * 6.0) * 3.0 * u if hov else 0.0)
	var ay := r.get_center().y
	ci.draw_colored_polygon(PackedVector2Array([Vector2(ax, ay), Vector2(ax + 9 * u, ay - 7 * u), Vector2(ax + 9 * u, ay + 7 * u)]), Color(col, fade))
	ci.draw_rect(Rect2(ax + 8 * u, ay - 2.5 * u, 8 * u, 5 * u), Color(col, fade))
	text(ci, Vector2(r.position.x + 38 * u, ay + 6 * u), "BACK", int(16 * u), Color(1, 1, 1, fade))
	text(ci, Vector2(r.end.x - 34 * u, ay + 5 * u), "Esc", int(11 * u), Color(1, 1, 1, 0.45 * fade))
	ui_buttons.append({"r": r, "id": "m_back", "arg": null, "on": true})


## A rounded pill shape (for switches and badges).
func pill(ci: CanvasItem, r: Rect2, col: Color) -> void:
	var rad := r.size.y * 0.5
	ci.draw_rect(Rect2(r.position + Vector2(rad, 0), Vector2(r.size.x - rad * 2.0, r.size.y)), col)
	ci.draw_circle(r.position + Vector2(rad, rad), rad, col)
	ci.draw_circle(Vector2(r.end.x - rad, r.position.y + rad), rad, col)


func draw_menu_play(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "PRACTICE MATCH")
	var x := r.position.x + 30 * u
	var y := r.position.y + 100 * u
	var lab := Color(1, 1, 1, 0.9 * fade)
	var dim := Color(0.8, 0.86, 1.0, 0.6 * fade)
	# your planet
	play_label(ci, Vector2(x, y), "Your planet", "planet", u, lab)
	for i in NAMES.size():
		var c := Vector2(x + 20 * u + i * 52 * u, y + 34 * u)
		var br := Rect2(c - Vector2(22, 22) * u, Vector2(44, 44) * u)
		var hov := br.has_point(mouse)
		if i == my_pick:
			Art.glow(ci, c, 18 * u, Color(COLORS[i], 0.35 * fade))
			for k in 8:
				var a0 := t * 0.8 + k * TAU / 8.0
				ci.draw_arc(c, 24 * u, a0, a0 + 0.45, 6, Color(1, 1, 1, fade), 3.0 * u, true)
		elif hov:
			ci.draw_arc(c, 23 * u, 0, TAU, 28, Color(1, 1, 1, 0.4 * fade), 2.0 * u, true)
		draw_menu_ball(ci, c + Vector2(0, -3 * u if hov else 0.0), 16 * u, COLORS[i], Vector2(0.7, -0.7))
		if hov and i != my_pick:
			ctext(ci, c + Vector2(0, 40 * u), NAMES[i], int(12 * u), Color(COLORS[i].lightened(0.3), fade))
		ui_buttons.append({"r": br, "id": "m_pick", "arg": i, "on": true})
	y += 110 * u
	play_label(ci, Vector2(x, y), "Players", "players", u, lab)
	button(ci, Rect2(x + 170 * u, y - 26 * u, 40 * u, 36 * u), "-", "players-", null, n_players > MIN_PLAYERS, Color("5c6bc0"), int(22 * u))
	ctext(ci, Vector2(x + 240 * u, y), str(n_players), int(26 * u), Color(1.0, 0.88, 0.5, fade))
	button(ci, Rect2(x + 270 * u, y - 26 * u, 40 * u, 36 * u), "+", "players+", null, n_players < MAX_PLAYERS, Color("5c6bc0"), int(22 * u))
	text(ci, Vector2(x + 325 * u, y - 8 * u), "you + %d bots" % (n_players - 1), int(13 * u), dim)
	for i in n_players:
		var bc: Color = COLORS[my_pick] if i == 0 else COLORS[(my_pick + i) % COLORS.size()]
		draw_menu_ball(ci, Vector2(x + 332 * u + i * 17 * u, y + 6 * u), 6 * u, bc, Vector2(0.7, -0.7))
	y += 54 * u
	play_label(ci, Vector2(x, y), "Match length", "time", u, lab)
	for i in MATCH_LENGTHS.size():
		button(ci, Rect2(x + 170 * u + i * 92 * u, y - 26 * u, 84 * u, 36 * u), "%d min" % MATCH_LENGTHS[i], "len", i, true,
			Color("ffb300") if i == len_idx else Color("5c6bc0"), int(16 * u))
	y += 54 * u
	play_label(ci, Vector2(x, y), "Bots", "bot", u, lab)
	var dcol := [Color("66bb6a"), Color("ffb300"), Color("ef5350")]
	for i in DIFFS.size():
		button(ci, Rect2(x + 170 * u + i * 92 * u, y - 26 * u, 84 * u, 36 * u), DIFFS[i], "m_diff", i, true,
			dcol[i] if i == difficulty else Color("5c6bc0"), int(16 * u))
	y += 30 * u
	var ddesc := ["Bots think slowly and earn less energy. Good for learning.", "A fair fight.", "Bots think fast and earn 30% more energy."]
	text(ci, Vector2(x + 170 * u, y), ddesc[difficulty], int(13 * u), dim)
	y += 44 * u
	var rules := ["Last planet standing wins, or the most Power when time is up.",
		"Every player gets an orbit lane. W / S moves you to the next lane.",
		"Start by clicking rocks near your planet, then your Grinder Mill."]
	var ricons := ["best", "lanes", "rock"]
	for i in rules.size():
		play_icon(ci, ricons[i], Vector2(x + 8 * u, y - 5 * u), u * 0.7, Color(1.0, 0.8, 0.3, 0.9 * fade))
		text(ci, Vector2(x + 24 * u, y), rules[i], int(14 * u), Color(0.8, 0.86, 1.0, 0.8 * fade))
		y += 24 * u
	# preview on the right: your planet and the lanes
	var pc := Vector2(r.end.x - 200 * u, r.position.y + 230 * u)
	for i in n_players:
		var orr := (60.0 + i * 15.0) * u
		ci.draw_arc(pc, orr, 0, TAU, 48, Color(1, 1, 1, 0.08 * fade), 1.0, true)
		var a := t * 0.25 / (1.0 + i * 0.3) + i * 2.4
		var col: Color = COLORS[my_pick] if i == 0 else COLORS[(my_pick + i) % COLORS.size()]
		var pp := pc + Vector2.from_angle(a) * orr
		draw_menu_ball(ci, pp, (6.5 if i == 0 else 4.5) * u, col, (pc - pp).normalized())
		if i == 0:
			ci.draw_arc(pp, 11.0 * u, 0, TAU, 16, Color(1, 1, 1, 0.7 * fade), 1.5, true)
			text(ci, pp + Vector2(12, -8) * u, "YOU", int(11 * u), Color(1, 1, 1, 0.85 * fade))
	for k in 16:
		var ra := k * TAU / 16.0 + t * 0.15
		var rl := (44.0 + 8.0 * sin(t * 1.7 + k * 2.3)) * u
		ci.draw_colored_polygon(PackedVector2Array([pc + Vector2.from_angle(ra - 0.09) * 26 * u, pc + Vector2.from_angle(ra) * rl, pc + Vector2.from_angle(ra + 0.09) * 26 * u]), Color(1.0, 0.7, 0.25, 0.22 * fade))
	Art.glow(ci, pc, 30 * u, Color(1.0, 0.55, 0.1, 0.5 * fade))
	ci.draw_circle(pc, 30 * u, Color("f57c00"))
	ci.draw_circle(pc + Vector2(-2, -2) * u, 26 * u, Color("fb8c00"))
	for k in 10:
		var cp := pc + Vector2.from_angle(k * 2.4 + t * 0.2) * (6.0 + fposmod(k * 7.3, 17.0)) * u
		ci.draw_circle(cp, (2.5 + fposmod(k * 3.1, 3.0)) * u, Color(1.0, 0.85, 0.45, 0.35 + 0.2 * sin(t * 2.0 + k)))
	ci.draw_circle(pc + Vector2(-8, -8) * u, 8 * u, Color(1.0, 0.95, 0.75, 0.35))
	ctext(ci, pc + Vector2(0, 170 * u), NAMES[my_pick], int(26 * u), Color(COLORS[my_pick], fade))
	ctext(ci, pc + Vector2(0, 194 * u), "%d orbit lanes" % n_players, int(13 * u), dim)
	# start
	var sb := Rect2(r.end.x - 300 * u, r.end.y - 84 * u, 270 * u, 60 * u)
	menu_button(ci, sb, "START MATCH", "Enter", "play", false, Color("66bb6a"), u, fade)


## A row label on the New Match page, with a small icon in front.
func play_label(ci: CanvasItem, p: Vector2, label: String, icon: String, u: float, col: Color) -> void:
	play_icon(ci, icon, p + Vector2(10 * u, -7 * u), u * 0.8, Color(1.0, 0.8, 0.35, col.a))
	text(ci, p + Vector2(26 * u, 0), label, int(19 * u), col)


func play_icon(ci: CanvasItem, icon: String, c: Vector2, u: float, col: Color) -> void:
	match icon:
		"planet":
			ci.draw_circle(c, 8 * u, col)
			ci.draw_arc(c, 12 * u, -0.4, PI - 0.4, 12, col, 1.5 * u)
		"players":
			ci.draw_circle(c + Vector2(-5, -3) * u, 4 * u, col)
			ci.draw_circle(c + Vector2(5, -3) * u, 4 * u, col)
			ci.draw_rect(Rect2(c + Vector2(-10, 2) * u, Vector2(9, 7) * u), col)
			ci.draw_rect(Rect2(c + Vector2(1, 2) * u, Vector2(9, 7) * u), col)
		"bot":
			var dc: Color = [Color("66bb6a"), Color("ffb300"), Color("ef5350")][difficulty]
			ci.draw_rect(Rect2(c - Vector2(9, 7) * u, Vector2(18, 14) * u), dc)
			ci.draw_line(c + Vector2(0, -7) * u, c + Vector2(0, -12) * u, dc, 1.5 * u)
			ci.draw_circle(c + Vector2(0, -12) * u, 2 * u, dc)
			ci.draw_circle(c + Vector2(-4, -1) * u, 2 * u, Color(0, 0, 0, 0.8))
			ci.draw_circle(c + Vector2(4, -1) * u, 2 * u, Color(0, 0, 0, 0.8))
			if difficulty == 2:
				ci.draw_line(c + Vector2(-7, -5) * u, c + Vector2(-2, -3) * u, Color(0, 0, 0, 0.8), 1.5 * u)
				ci.draw_line(c + Vector2(7, -5) * u, c + Vector2(2, -3) * u, Color(0, 0, 0, 0.8), 1.5 * u)
			ci.draw_line(c + Vector2(-4, 4) * u, c + Vector2(4, 4) * u, Color(0, 0, 0, 0.8), 1.5 * u)
		"lanes":
			for k in 3:
				ci.draw_arc(c + Vector2(-10, 8) * u, (6 + k * 5) * u, -PI * 0.5, 0, 8, col, 1.5 * u)
		"rock":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 3) * u, c + Vector2(-4, -6) * u, c + Vector2(5, -7) * u, c + Vector2(9, 1) * u, c + Vector2(3, 8) * u, c + Vector2(-5, 7) * u]), col)
		_:
			record_icon(ci, icon, c, u, col)


func draw_menu_how(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "HOW TO PLAY")
	var tabs := ["Getting started", "Workers & shop", "Fighting", "Satellites", "Controls"]
	for i in tabs.size():
		button(ci, Rect2(r.position.x + 28 * u + i * 150 * u, r.position.y + 72 * u, 142 * u, 34 * u), tabs[i], "m_howtab", i, true,
			Color("ffb300") if i == how_page else Color("455a64"), int(14 * u))
	var art := Rect2(r.position.x + 30 * u, r.position.y + 130 * u, 330 * u, 330 * u)
	ci.draw_rect(art, Color(0.01, 0.02, 0.05, fade))
	for i in 46:
		var sp := art.position + Vector2(fposmod(i * 0.371 + t * 0.004 * (1 + i % 3), 1.0), fposmod(i * 0.619, 1.0)) * art.size
		var tw := 0.4 + 0.6 * absf(sin(t * (0.5 + fposmod(i * 0.13, 1.0)) + i))
		ci.draw_rect(Rect2(sp, Vector2(1.5, 1.5) * u), Color(0.85, 0.9, 1.0, 0.5 * tw * fade))
	ci.draw_rect(art, Color(0.5, 0.7, 1.0, 0.25 * fade), false, 1.5)
	menu_brackets(ci, art.grow(4 * u), u, Color(1.0, 0.75, 0.3, 0.7 * fade))
	draw_how_art(ci, art, u)
	var x := art.end.x + 30 * u
	var y := art.position.y + 20 * u
	var lines: Array = []
	match how_page:
		0:
			lines = ["You start with a small planet, two farmers and a little energy.",
				"",
				"1.  Click the floating rocks near your planet (inside the dashed",
				"     circle). Three clicks break off a chunk, and it flies home.",
				"2.  Click your Grinder Mill. Four clicks turn one ore into energy.",
				"3.  Open the SHOP (bottom right, or B) and hire a Pilot and a",
				"     Grinder. They do the work for you, and the rest of the shop",
				"     unlocks once you have bought one of each.",
				"",
				"Rocks can also drop Metal, Copper, Crystal and Gold.",
				"Most things in the shop need materials as well as energy."]
		1:
			lines = ["Every worker is an alien, and every alien eats.",
				"",
				"Pilot: flies a mining ship to rocks. Lives in a Hangar.",
				"Grinder: turns ore into energy. Works in a Grinder Mill.",
				"Farmer: grows food on a Farm. No food means slow, then dead, workers.",
				"Engineer: faster cannons and cheaper repairs. Needs a Workshop.",
				"",
				"Buildings make room for more workers. Defense gives you cannons",
				"and shields. Upgrades make your ships, armor and lasers better."]
		2:
			lines = ["Planets in range can shoot each other.",
				"",
				"Click a planet (or press T) to target it. Press F to fire.",
				"Every hit dents and cracks the planet, and can wreck buildings.",
				"Repair with R, but not while you are under fire.",
				"",
				"Move to another orbit lane with W (out) or S (in) to chase",
				"or escape. A lane change costs energy and snaps you onto the lane.",
				"",
				"Destroy a planet to take half of its loot."]
		3:
			lines = ["Broken satellites drift through space. Click one to fly inside.",
				"",
				"W A S D: move around. Walls and boxes are solid.",
				"Left click: shoot. Wooden boxes break, and most have loot inside.",
				"Right click and drag: move metal boxes. Some block the doorways.",
				"E: open the locker or vault next to you. The vault is the best one!",
				"Scrap-mites and drones crawl in, so keep shooting.",
				"",
				"Watch your air and health. Fly back to the airlock and press E to",
				"go home. Knocked out? You lose half your bag."]
		4:
			lines = ["W / S ........ move one orbit lane out / in",
				"Click ......... mine a rock, grind ore, target a planet,",
				"                   enter a satellite",
				"T ................ next target in range",
				"F ................ start / stop firing",
				"R ................ repair",
				"B / Tab ....... open the shop (1-4 tabs, Z X C V buy)",
				"Wheel / + / - . zoom",
				"In a satellite: WASD move, left click shoot, right click drag, E use",
				"Esc ............ pause / close the shop"]
	for ln in lines:
		text(ci, Vector2(x, y), ln, int(16 * u), Color(0.88, 0.92, 1.0, 0.92 * fade))
		y += 28 * u
	button(ci, Rect2(r.end.x - 250 * u, r.end.y - 62 * u, 100 * u, 38 * u), "< Prev", "m_howprev", null, how_page > 0, Color("5c6bc0"), int(15 * u))
	button(ci, Rect2(r.end.x - 140 * u, r.end.y - 62 * u, 110 * u, 38 * u), "Next >", "m_hownext", null, how_page < tabs.size() - 1, Color("5c6bc0"), int(15 * u))
	for i in tabs.size():
		ci.draw_circle(Vector2(r.position.x + r.size.x * 0.5 - 40 * u + i * 20 * u, r.end.y - 43 * u), 5 * u, Color(1, 1, 1, (0.9 if i == how_page else 0.25) * fade))


## A small animated picture for each how-to-play page.
func draw_how_art(ci: CanvasItem, a: Rect2, u: float) -> void:
	var c := a.get_center()
	var s := a.size.x / 330.0
	match how_page:
		0:
			draw_menu_globe(ci, c + Vector2(-60, 70) * s, 80 * s, COLORS[my_pick], mn_land, t * 0.05, Vector2(1, -0.5).normalized(), Color("689f38"), false)
			ci.draw_arc(c + Vector2(-60, 70) * s, 190 * s, -1.4, 0.2, 40, Color(1, 1, 1, 0.3), 2.0, true)
			var rk := c + Vector2(80, -60) * s
			var tris: PackedVector2Array = mn_rock_tris[1]
			var shades := [[1.0, Vector2.ZERO, Color("7b6b5e").darkened(0.45)], [0.85, Vector2(0.08, -0.08), Color("7b6b5e")], [0.55, Vector2(0.22, -0.22), Color("7b6b5e").lightened(0.2)]]
			for sh in shades:
				ci.draw_set_transform(rk + (sh[1] as Vector2) * 34.0 * s, t * 0.3, Vector2.ONE * 34.0 * s * float(sh[0]))
				for j in range(0, tris.size(), 3):
					ci.draw_colored_polygon(tris.slice(j, j + 3), sh[2])
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			ci.draw_circle(rk + Vector2(-8, 6) * s, 6 * s, Color("7b6b5e").darkened(0.5))
			ci.draw_circle(rk + Vector2(10, 10) * s, 4 * s, Color("7b6b5e").darkened(0.45))
			ci.draw_circle(rk + Vector2(4, -6) * s, 2.5 * s, Color(1.0, 0.85, 0.4, 0.6 + 0.4 * sin(t * 3.0)))
			ci.draw_arc(rk, 44 * s, 0, TAU, 32, Color(0.4, 1.0, 0.5, 0.8), 2.0, true)
			var ck := fmod(t, 1.2) < 0.15
			draw_menu_cursor(ci, rk + Vector2(10, 12) * s, s, ck)
			var ch := fmod(t, 2.4) / 2.4
			ci.draw_circle(rk.lerp(c + Vector2(-60, 70) * s, ch), 6 * s, Color("a1887f"))
			text(ci, a.position + Vector2(12, 24) * s, "click, click, click!", int(15 * s), Color(1, 1, 0.8, 0.8))
		1:
			for i in 4:
				var p := c + Vector2(-110 + i * 73, 40) * s
				var role: String = ["pilot", "grinder", "farmer", "engineer"][i]
				var cols := [Color("4fc3f7"), Color("ffb74d"), Color("9ccc65"), Color("ce93d8")]
				var hop := absf(sin(t * 3.0 + i)) * 8.0 * s
				ci.draw_rect(Rect2(p + Vector2(-26, 26) * s, Vector2(52, 6) * s), Color(cols[i], 0.5))
				Art.draw_alien(ci, Transform2D(0.0, Vector2(3.6, 3.6) * s, 0.0, p + Vector2(0, 26) * s - Vector2(0, hop)), role,
						COLORS[my_pick].lerp(Color("aed581"), 0.4), t + i, false, fmod(t + i, 3.0) < 0.12, sin(t + i), false, 1.0)
				ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				ctext(ci, p + Vector2(0, 52) * s, role.capitalize(), int(13 * s), cols[i])
			gear(ci, c + Vector2(0, -90) * s, 34 * s, 10, t, Color("90a4ae"))
			bolt(ci, c + Vector2(0, -90) * s, 2.0 * s, Color("ffd54f"))
		2:
			var p1 := c + Vector2(-90, 60) * s
			var p2 := c + Vector2(90, -70) * s
			draw_menu_ball(ci, p1, 52 * s, COLORS[my_pick], Vector2(0.6, -0.8))
			draw_menu_ball(ci, p2, 44 * s, Color("ef5350"), Vector2(-0.6, 0.8))
			var f := fmod(t, 1.4) / 1.0
			if f < 1.0:
				var a0 := p1 + (p2 - p1).normalized() * 55 * s
				var b0 := p2 - (p2 - p1).normalized() * 44 * s
				ci.draw_line(a0.lerp(b0, maxf(0.0, f - 0.2)), a0.lerp(b0, f), Color(1, 1, 1, 0.95), 3.0)
			else:
				ci.draw_circle(p2 - (p2 - p1).normalized() * 40 * s, (20.0 - (f - 1.0) * 40.0) * s, Color(1, 0.7, 0.3, 0.6))
			for k in 4:
				var a1 := 2.5 + k * 0.35
				ci.draw_line(p2 + Vector2.from_angle(a1) * 42 * s, p2 + Vector2.from_angle(a1) * 26 * s + Vector2(4, 0) * s, Color(0.15, 0.03, 0.02), 2.0)
			text(ci, a.position + Vector2(12, 24) * s, "T target   F fire   R repair", int(15 * s), Color(1, 1, 0.8, 0.8))
		3:
			var room := Rect2(a.position + Vector2(30, 60) * s, Vector2(270, 200) * s)
			ci.draw_rect(room.grow(10 * s), Color("1c222c"))
			ci.draw_rect(room, Color("3b4351"))
			for gx in 6:
				for gy in 5:
					if (gx + gy) % 2 == 0:
						ci.draw_rect(Rect2(room.position + Vector2(gx * 45, gy * 40) * s, Vector2(45, 40) * s), Color("323946"))
			# a metal box being dragged off a doorway
			ci.draw_rect(Rect2(room.position + Vector2(268, 55) * s, Vector2(14, 70) * s), Color("3b4351"))
			var cr := room.position + Vector2(225 + sin(t * 0.8) * 30.0, 90) * s
			ci.draw_rect(Rect2(cr - Vector2(20, 32) * s, Vector2(40, 64) * s), Color("607d8b"))
			ci.draw_rect(Rect2(cr - Vector2(20, 32) * s, Vector2(40, 64) * s), Color("263238"), false, 3.0)
			ci.draw_rect(Rect2(cr - Vector2(16, 5) * s, Vector2(32, 10) * s), Color("ffca28"))
			draw_menu_cursor(ci, cr + Vector2(6, 6) * s, s, true)
			# a wooden box
			var wb := Rect2(room.position + Vector2(95, 25) * s, Vector2(40, 40) * s)
			ci.draw_rect(wb, Color("a9784e"))
			ci.draw_rect(wb, Color("3e2723"), false, 3.0)
			ci.draw_line(wb.position, wb.end, Color("5d4037"), 4.0)
			var you := room.position + Vector2(70, 140) * s
			ci.draw_circle(you, 16 * s, Color("eceff1"))
			ci.draw_circle(you + Vector2(3, 0) * s, 9 * s, Color("1e3a5f"))
			var mite := room.position + Vector2(220 - fmod(t * 40.0, 80.0), 170) * s
			ci.draw_circle(mite, 11 * s, Color("8d4a2b"))
			ci.draw_circle(mite + Vector2(-6, -3) * s, 2.5 * s, Color(1, 0.2, 0.1))
			if fmod(t, 1.0) < 0.12:
				ci.draw_line(you, mite, Color(0.7, 0.95, 1.0), 3.0)
			text(ci, a.position + Vector2(12, 24) * s, "WASD   shoot   drag", int(15 * s), Color(1, 1, 0.8, 0.8))
		4:
			var keys := [["W", Vector2(-40, -60)], ["S", Vector2(-40, -10)], ["F", Vector2(30, -10)], ["R", Vector2(-75, 40)], ["T", Vector2(60, -60)], ["B", Vector2(40, 40)], ["E", Vector2(8, -60)]]
			for kk in keys:
				var kp: Vector2 = c + (kk[1] as Vector2) * s * 1.4
				var down := fmod(t * 1.5 + kp.x * 0.01, 3.0) < 0.2
				var kr := Rect2(kp - Vector2(26, 26) * s + (Vector2(0, 4) * s if down else Vector2.ZERO), Vector2(52, 52) * s)
				ci.draw_rect(Rect2(kp - Vector2(26, 20) * s, Vector2(52, 52) * s), Color("263238"))
				ci.draw_rect(kr, Color("546e7a") if not down else Color("ffb300"))
				ci.draw_rect(kr, Color(1, 1, 1, 0.25), false, 2.0)
				ctext(ci, kr.get_center() + Vector2(0, 8) * s, kk[0], int(24 * s), Color.WHITE)


func draw_menu_cursor(ci: CanvasItem, p: Vector2, s: float, clicking: bool) -> void:
	var pts := PackedVector2Array([p, p + Vector2(0, 22) * s, p + Vector2(6, 17) * s, p + Vector2(11, 26) * s, p + Vector2(15, 24) * s, p + Vector2(10, 15) * s, p + Vector2(17, 15) * s])
	ci.draw_colored_polygon(pts, Color.WHITE)
	var o := pts.duplicate()
	o.append(p)
	ci.draw_polyline(o, Color.BLACK, 1.5)
	if clicking:
		ci.draw_arc(p, 14 * s, 0, TAU, 16, Color(1, 1, 0.6, 0.8), 2.0)


var mn_knob: Dictionary = {}   # where each settings switch knob is (slides between 0 and 1)


## The icon for each setting.
func menu_opt_icon(ci: CanvasItem, key: String, c: Vector2, u: float, col: Color, on: bool) -> void:
	match key:
		"o_full":   # a screen with arrows pointing out (or in)
			ci.draw_rect(Rect2(c - Vector2(16, 11) * u, Vector2(32, 22) * u), col, false, 2.0 * u)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner := c + Vector2(16 * sx, 11 * sy) * u
					var inner := c + Vector2(7 * sx, 4 * sy) * u
					var a: Vector2 = inner if on else corner
					var b: Vector2 = corner if on else inner
					ci.draw_line(a, b, col, 2.0 * u)
					var d := (b - a).normalized()
					ci.draw_line(b, b - d.rotated(0.6) * 5 * u, col, 2.0 * u)
					ci.draw_line(b, b - d.rotated(-0.6) * 5 * u, col, 2.0 * u)
		"o_vsync":  # two waves that line up when V-Sync is on
			for k in 2:
				var pts := PackedVector2Array()
				var off: float = 0.0 if (on or k == 0) else 6.0
				for i in 17:
					var xx := -16.0 + i * 2.0
					pts.append(c + Vector2(xx, -6 + k * 12 + sin(xx * 0.4 + t * 3.0 + off) * 4.0) * u)
				ci.draw_polyline(pts, col, 2.0 * u, true)
		"o_fps":    # a little speed gauge
			ci.draw_arc(c + Vector2(0, 6) * u, 16 * u, PI, TAU, 20, col, 2.5 * u, true)
			for i in 5:
				var a := PI + i * PI / 4.0
				ci.draw_line(c + Vector2(0, 6) * u + Vector2.from_angle(a) * 12 * u, c + Vector2(0, 6) * u + Vector2.from_angle(a) * 16 * u, col, 1.5 * u)
			var na := PI + PI * (0.75 + 0.15 * sin(t * 2.0) if on else 0.25)
			ci.draw_line(c + Vector2(0, 6) * u, c + Vector2(0, 6) * u + Vector2.from_angle(na) * 13 * u, Color(1.0, 0.4, 0.3, col.a), 2.5 * u)
			ci.draw_circle(c + Vector2(0, 6) * u, 3 * u, col)
		"o_shake":  # a camera that wobbles
			var wob := Vector2(sin(t * 30.0), cos(t * 27.0)) * 2.0 * u if on else Vector2.ZERO
			var cc := c + wob
			ci.draw_rect(Rect2(cc - Vector2(15, 9) * u, Vector2(30, 20) * u), col)
			ci.draw_rect(Rect2(cc + Vector2(-8, -13) * u, Vector2(10, 5) * u), col)
			ci.draw_circle(cc + Vector2(0, 1) * u, 7 * u, Color(0.05, 0.05, 0.1, col.a))
			ci.draw_circle(cc + Vector2(0, 1) * u, 4 * u, Color(0.4, 0.7, 1.0, col.a))
			if on:
				for sx in [-1.0, 1.0]:
					ci.draw_arc(c, 21 * u, PI * 0.5 - 0.5 + (PI * 0.5 + 0.5) * (1.0 - sx) * 0.0 + (0.0 if sx > 0 else PI), PI * 0.5 + 0.5 + (0.0 if sx > 0 else PI), 8, col, 1.5 * u)


## The little monitor on the settings page.
func draw_settings_preview(ci: CanvasItem, pv: Rect2, u: float, fade: float) -> void:
	var bezel := 4.0 * u if opt_fullscreen else 12.0 * u
	ci.draw_rect(pv.grow(bezel), Color(0.16, 0.18, 0.23, fade))
	ci.draw_rect(pv.grow(bezel), Color(0.5, 0.6, 0.75, 0.4 * fade), false, 1.5 * u)
	ci.draw_circle(Vector2(pv.get_center().x, pv.end.y + bezel * 0.5), 1.8 * u, Color(0.3, 1.0, 0.4, fade))
	ci.draw_rect(pv, Color(0.01, 0.015, 0.04, fade))
	# every few seconds a laser hits a planet; with screen shake on, the picture jumps
	var cyc := fmod(t, 3.0)
	var hit := cyc > 1.0 and cyc < 1.4
	var jolt := Vector2.ZERO
	if opt_shake and hit:
		jolt = Vector2(sin(t * 70.0), cos(t * 63.0)) * 5.0 * u * (1.4 - cyc) / 0.4
	var o := pv.position + jolt
	for i in 40:
		var sp := o + Vector2(fposmod(i * 0.37 * pv.size.x + t * 8.0 * (1 + i % 3), pv.size.x), fposmod(i * 0.61, 1.0) * pv.size.y)
		if pv.has_point(sp):
			ci.draw_rect(Rect2(sp, Vector2(1.5, 1.5) * u), Color(0.85, 0.9, 1.0, (0.3 + 0.5 * fposmod(i * 0.29, 1.0)) * fade))
	var p1 := o + Vector2(70, 150) * u
	var p2 := o + Vector2(240, 70) * u
	draw_menu_ball(ci, p1, 30 * u, COLORS[my_pick], Vector2(0.7, -0.7))
	draw_menu_ball(ci, p2, 22 * u, Color("ef5350"), Vector2(-0.7, 0.7))
	var ma := t * 1.2
	ci.draw_circle(p1 + Vector2(cos(ma) * 46, sin(ma) * 18) * u, 5 * u, Color(0.75, 0.78, 0.82, fade))
	if cyc < 1.0:
		var a0 := p1 + (p2 - p1).normalized() * 32 * u
		var b0 := p2 - (p2 - p1).normalized() * 22 * u
		ci.draw_line(a0.lerp(b0, maxf(0.0, cyc - 0.25)), a0.lerp(b0, cyc), Color(1, 1, 1, fade), 2.5 * u)
	elif hit:
		Art.glow(ci, p2 - (p2 - p1).normalized() * 20 * u, (14.0 - (cyc - 1.0) * 25.0) * u, Color(1.0, 0.7, 0.3, 0.9 * fade))
	# with V-Sync off, a tear line rolls down the picture
	if not opt_vsync:
		var ty := pv.position.y + fposmod(t * 0.7, 1.0) * pv.size.y
		ci.draw_rect(Rect2(pv.position.x, ty, pv.size.x, 18 * u), Color(0.01, 0.015, 0.04, 0.85 * fade))
		ci.draw_line(Vector2(pv.position.x, ty), Vector2(pv.end.x, ty), Color(0.8, 0.9, 1.0, 0.5 * fade), 1.0)
	if opt_fps:
		ci.draw_rect(Rect2(pv.end.x - 62 * u, pv.position.y + 6 * u, 56 * u, 20 * u), Color(0, 0, 0, 0.6 * fade))
		text(ci, Vector2(pv.end.x - 58 * u, pv.position.y + 21 * u), "%d FPS" % Engine.get_frames_per_second(), int(12 * u), Color(0.6, 1.0, 0.6, fade))
	# glass reflection
	ci.draw_colored_polygon(PackedVector2Array([pv.position, pv.position + Vector2(pv.size.x * 0.35, 0), pv.position + Vector2(pv.size.x * 0.15, pv.size.y), pv.position + Vector2(0, pv.size.y)]), Color(1, 1, 1, 0.03 * fade))


func draw_menu_records(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "RECORDS", 960.0, 580.0)
	var played := int(records["played"])
	var wins := int(records["wins"])
	var rate := float(wins) / maxf(1.0, played)
	# win rate ring
	var rc := r.position + Vector2(118 * u, 170 * u)
	var rr := 66.0 * u
	ci.draw_arc(rc, rr, 0, TAU, 64, Color(0.15, 0.18, 0.26, fade), 14 * u, true)
	var shown := rate * clampf((t - menu_t) / 1.2, 0.0, 1.0)
	if shown > 0.0:
		ci.draw_arc(rc, rr, -PI / 2.0, -PI / 2.0 + TAU * shown, 64, Color("66bb6a").lerp(Color("ffca28"), 1.0 - shown), 14 * u, true)
		Art.glow(ci, rc + Vector2.from_angle(-PI / 2.0 + TAU * shown) * rr, 6 * u, Color(1.0, 0.95, 0.6, 0.7 * fade))
	for k in 24:
		var a := k * TAU / 24.0
		ci.draw_line(rc + Vector2.from_angle(a) * (rr + 11 * u), rc + Vector2.from_angle(a) * (rr + 15 * u), Color(1, 1, 1, 0.15 * fade), 1.0)
	ctext(ci, rc + Vector2(0, 8 * u), "%d%%" % int(round(rate * 100.0)), int(32 * u), Color(1, 1, 1, fade))
	ctext(ci, rc + Vector2(0, 30 * u), "win rate", int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
	ctext(ci, rc + Vector2(0, rr + 42 * u), "%d wins in %d matches" % [wins, played], int(13 * u), Color(0.8, 0.86, 1.0, 0.7 * fade))
	# stat cards
	var cards := [["Matches", str(played), Color("90caf9"), "matches"],
		["Wins", str(wins), Color("a5d6a7"), "wins"],
		["Planets destroyed", str(int(records["kills"])), Color("ef9a9a"), "kills"],
		["Most in one match", str(int(records["best_kills"])), Color("ffcc80"), "best"],
		["Satellites looted", str(int(records["sats"])), Color("80deea"), "sats"],
		["Longest survival", "%d min" % int(float(records["best_min"])), Color("ce93d8"), "time"]]
	var gx := r.position.x + 250 * u
	var cwid := (r.end.x - 28 * u - gx - 24 * u) / 3.0
	for i in cards.size():
		var cr := Rect2(gx + (i % 3) * (cwid + 12 * u), r.position.y + 84 * u + int(i / 3) * 104 * u, cwid, 92 * u)
		var acc: Color = cards[i][2]
		var hov := cr.has_point(mouse)
		ci.draw_rect(Rect2(cr.position + Vector2(3, 4) * u, cr.size), Color(0, 0, 0, 0.35 * fade))
		ci.draw_rect(cr, Color(0.06, 0.08, 0.14, 0.92 * fade) if not hov else Color(0.09, 0.12, 0.2, 0.95 * fade))
		ci.draw_rect(Rect2(cr.position, Vector2(cr.size.x, 3 * u)), Color(acc, 0.8 * fade))
		var sh := cr.position.x + fposmod(t * 0.3 + i * 0.17, 1.0) * cr.size.x
		ci.draw_line(Vector2(sh, cr.position.y + 1.5 * u), Vector2(minf(sh + 30 * u, cr.end.x), cr.position.y + 1.5 * u), Color(1, 1, 1, 0.6 * fade), 3 * u)
		ci.draw_rect(cr, Color(acc, (0.5 if hov else 0.15) * fade), false, 1.0)
		record_icon(ci, cards[i][3], cr.end - Vector2(30, 56) * u, u, Color(acc, 0.85 * fade))
		text(ci, cr.position + Vector2(16 * u, 30 * u), cards[i][0], int(14 * u), Color(1, 1, 1, 0.6 * fade))
		text(ci, cr.position + Vector2(18 * u, 72 * u), cards[i][1], int(32 * u), Color(0, 0, 0, 0.5 * fade))
		text(ci, cr.position + Vector2(16 * u, 70 * u), cards[i][1], int(32 * u), Color(acc, fade))
	# match history table
	var tx := r.position.x + 28 * u
	var ty := r.position.y + 318 * u
	var tw := r.size.x - 56 * u
	text(ci, Vector2(tx, ty), "LAST MATCHES", int(15 * u), Color(1.0, 0.85, 0.35, fade))
	ty += 14 * u
	var cols := [["Date", 0.0], ["Result", 0.14], ["Planet", 0.29], ["Players", 0.45], ["Bots", 0.56], ["Kills", 0.69], ["Time", 0.8]]
	ci.draw_rect(Rect2(tx, ty, tw, 28 * u), Color(0.12, 0.16, 0.28, 0.9 * fade))
	for c in cols:
		text(ci, Vector2(tx + 12 * u + tw * float(c[1]), ty + 19 * u), c[0], int(12 * u), Color(0.75, 0.85, 1.0, 0.8 * fade))
	ty += 30 * u
	var last: Array = records["last"]
	if last.is_empty():
		var box := Rect2(tx, ty, tw, 150 * u)
		ci.draw_rect(box, Color(0.04, 0.05, 0.1, 0.7 * fade))
		var al := box.position + Vector2(90 * u, 120 * u + sin(t * 1.5) * 6 * u)
		Art.draw_alien(ci, Transform2D(sin(t * 0.8) * 0.15, Vector2(4.0, 4.0) * u, 0.0, al), "pilot", COLORS[my_pick].lerp(Color("aed581"), 0.4), t, false, fmod(t, 3.5) < 0.12, sin(t * 0.6), false, 1.0)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		text(ci, box.position + Vector2(170 * u, 62 * u), "No matches yet.", int(20 * u), Color(1, 1, 1, 0.85 * fade))
		text(ci, box.position + Vector2(170 * u, 88 * u), "Your pilot is waiting. Play a match and your results show up here.", int(14 * u), Color(0.8, 0.86, 1.0, 0.65 * fade))
		var pb := Rect2(box.end.x - 200 * u, box.position.y + 92 * u, 180 * u, 42 * u)
		menu_button(ci, pb, "PLAY NOW", "", "m_play", false, Color("66bb6a"), u, fade)
		return
	var row := 0
	for m in last:
		if ty + 26 * u > r.end.y - 10 * u:
			break
		var rect := Rect2(tx, ty, tw, 26 * u)
		ci.draw_rect(rect, Color(1, 1, 1, (0.04 if row % 2 == 0 else 0.015) * fade))
		var won: bool = m["won"]
		var alive: bool = m["alive"]
		var res := "WON" if won else ("SURVIVED" if alive else "DESTROYED")
		var rcol := Color("66bb6a") if won else (Color("fdd835") if alive else Color("ef5350"))
		text(ci, Vector2(tx + 12 * u, ty + 18 * u), str(m["date"]), int(13 * u), Color(1, 1, 1, 0.55 * fade))
		var bx := tx + 12 * u + tw * 0.14
		var bwid := font.get_string_size(res, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u)).x + 18 * u
		pill(ci, Rect2(bx, ty + 4 * u, bwid, 18 * u), Color(rcol, 0.85 * fade))
		text(ci, Vector2(bx + 9 * u, ty + 17 * u), res, int(11 * u), Color(0, 0, 0, 0.85 * fade))
		var pcol: Color = COLORS[NAMES.find(str(m["name"]))] if NAMES.has(str(m["name"])) else Color.WHITE
		ci.draw_circle(Vector2(tx + 20 * u + tw * 0.29, ty + 13 * u), 6 * u, Color(pcol, fade))
		text(ci, Vector2(tx + 32 * u + tw * 0.29, ty + 18 * u), str(m["name"]), int(13 * u), Color(pcol.lightened(0.3), fade))
		text(ci, Vector2(tx + 12 * u + tw * 0.45, ty + 18 * u), str(int(m["players"])), int(13 * u), Color(1, 1, 1, 0.85 * fade))
		text(ci, Vector2(tx + 12 * u + tw * 0.56, ty + 18 * u), DIFFS[int(m["diff"])], int(13 * u), Color(1, 1, 1, 0.85 * fade))
		var kills := int(m["kills"])
		for k in mini(kills, 6):
			ci.draw_circle(Vector2(tx + 18 * u + tw * 0.69 + k * 11 * u, ty + 13 * u), 4 * u, Color(1.0, 0.5, 0.4, fade))
		if kills == 0:
			text(ci, Vector2(tx + 12 * u + tw * 0.69, ty + 18 * u), "-", int(13 * u), Color(1, 1, 1, 0.5 * fade))
		text(ci, Vector2(tx + 12 * u + tw * 0.8, ty + 18 * u), "%d min" % int(float(m["min"])), int(13 * u), Color(1, 1, 1, 0.85 * fade))
		ty += 28 * u
		row += 1


## Icons for the record cards.
func record_icon(ci: CanvasItem, kind: String, c: Vector2, u: float, col: Color) -> void:
	match kind:
		"matches":   # a little game controller
			pill(ci, Rect2(c - Vector2(14, 7) * u, Vector2(28, 14) * u), col)
			ci.draw_rect(Rect2(c + Vector2(-9, -1) * u, Vector2(6, 2) * u), Color(0, 0, 0, 0.6))
			ci.draw_rect(Rect2(c + Vector2(-7, -3) * u, Vector2(2, 6) * u), Color(0, 0, 0, 0.6))
			ci.draw_circle(c + Vector2(6, -1) * u, 1.6 * u, Color(0, 0, 0, 0.6))
			ci.draw_circle(c + Vector2(9, 1.5) * u, 1.6 * u, Color(0, 0, 0, 0.6))
		"wins":
			menu_icon(ci, "m_records", c, u, col, false)
		"kills":     # a planet breaking apart
			ci.draw_circle(c + Vector2(-3, 0) * u, 8 * u, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(4, -6) * u, c + Vector2(11, -3) * u, c + Vector2(8, 3) * u]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(6, 5) * u, c + Vector2(12, 7) * u, c + Vector2(8, 11) * u]), col)
			ci.draw_line(c + Vector2(-3, -8) * u, c + Vector2(0, 2) * u, Color(0, 0, 0, 0.6), 1.5 * u)
		"best":      # a star
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (11.0 if i % 2 == 0 else 5.0) * u)
			ci.draw_colored_polygon(pts, col)
		"sats":
			ci.draw_rect(Rect2(c - Vector2(4, 4) * u, Vector2(8, 8) * u), col)
			ci.draw_rect(Rect2(c + Vector2(-15, -3) * u, Vector2(9, 6) * u), Color(col, col.a * 0.7))
			ci.draw_rect(Rect2(c + Vector2(6, -3) * u, Vector2(9, 6) * u), Color(col, col.a * 0.7))
			ci.draw_arc(c + Vector2(0, -7) * u, 5 * u, PI * 0.2, PI * 0.8, 8, col, 1.5 * u)
		"time":      # a clock
			ci.draw_arc(c, 10 * u, 0, TAU, 24, col, 2.0 * u, true)
			ci.draw_line(c, c + Vector2.from_angle(t * 0.5) * 7 * u, col, 2.0 * u)
			ci.draw_line(c, c + Vector2.from_angle(t * 3.0) * 8.5 * u, col, 1.2 * u)


## Pages that live in draw_online.gd (servers, lobby, account, settings).
func draw_menu_extra(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	draw_menu_main(ci, size, u, fade)
