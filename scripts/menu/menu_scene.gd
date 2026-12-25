extends CanvasLayer
## The main menu's pictures: the animated space scene, the title, the main buttons, the practice match page,
## how to play and the records.
##
## The menu is its own scene (scenes/menu/main_menu.tscn) and its scripts build on each other:
##   menu_scene (this file) -> menu_pages -> main_menu
## They know nothing about how a match works. What the menu shares with the game (settings, the lobby,
## drawing helpers, starting a match) goes through `game`.

const Game := preload("res://scripts/drawing/draw_world.gd")
const Art := preload("res://scripts/drawing/art.gd")
const Prim := preload("res://scripts/drawing/prim.gd")
const Extras := preload("res://scripts/drawing/planet_extras.gd")
const Rock := preload("res://scripts/entities/rock.gd")
const Satellite := preload("res://scripts/entities/satellite.gd")

var game: Game = null          # the running game, given by setup() in main_menu.gd

var menu_page: String = "main" # main, servers, lobby, play (offline), how, settings, records, account
var menu_t: float = 0.0        # when the current menu page opened (for fades)
var menu_sel: int = 0          # keyboard selection on the main page
var how_page: int = 0
var how_seen: int = 0          # the furthest how-to-play page a new player has reached

const GAME_VERSION := "v0.5"
const TIPS := [
	"Tip: at the start, click rocks near your planet, then click your planet to grind the ore.",
	"Tip: ice rocks drop crystal, iron rocks drop metal and copper, gold rocks drop gold.",
	"Tip: Explorers can reach any satellite, even on the other side of the sun.",
	"Tip: hold the middle mouse button to look around. Press Space to go back to your planet.",
	"Tip: buy Long-Range Barrels to hit planets that are farther away.",
	"Tip: hold A or D for 2 seconds to boost along your lane. Great for dodging!",
	"Tip: you can't repair while you are being shot. Change lanes to escape.",
	"Tip: every alien eats. Build farms before your workers start to starve.",
	"Tip: destroy a planet and you take half of its energy, food and materials.",
	"Tip: Hard satellites take longest to search, but they usually hold rare tech.",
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
var mn_extras: Extras = null   # your planet's rings and moons
var pics = null                # the small planet pictures (planet_pics.gd)
var mn_worlds: Array = []      # the shaded planets that go around the sun
## What each of those worlds looks like: land, sea, air, size and seed.
const MN_WORLDS := [
	{"name": "ocean", "land": Color("5d8f4a"), "sea": Color("12457e"), "air": Color("8fd3ff"), "r": 17.0, "seed": 11.0},
	{"name": "desert", "land": Color("c9894a"), "sea": Color("7a3d1f"), "air": Color("ffcc80"), "r": 14.0, "seed": 23.0},
	{"name": "ice", "land": Color("e3f2fd"), "sea": Color("6fa8c7"), "air": Color("d0f0ff"), "r": 15.0, "seed": 5.0},
	{"name": "lava", "land": Color("3b2a26"), "sea": Color("ff5a1f"), "air": Color("ff8a65"), "r": 12.0, "seed": 37.0},
	{"name": "giant", "land": Color("b39ddb"), "sea": Color("6a4fa3"), "air": Color("e1bee7"), "r": 24.0, "seed": 61.0},
]
var mn_sat = null


func make_menu_globe_node(layer: Node, col: Color, seed_v: float, dmg: float) -> Node2D:
	var n := Node2D.new()
	n.visible = false
	for mode in [1, 0]:
		var pl := Polygon2D.new()
		var m := ShaderMaterial.new()
		m.shader = game.PLANET_SHADER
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


func menu_globe_colors(n: Node2D, col: Color, surface := 0) -> void:
	for c in n.get_children():
		game.Looks.paint((c as Polygon2D).material, col, surface)
	n.set_meta("col", col)
	n.set_meta("surface", surface)


## Makes a globe and its rings and moons look like your planet (only when something changed).
func my_globe_look(n: Node2D, ex: Extras) -> void:
	var col: Color = game.COLORS[game.my_pick]
	var surface := int(game.my_look[0])
	if n.get_meta("col", Color.BLACK) != col or n.get_meta("surface", -1) != surface:
		menu_globe_colors(n, col, surface)
		for c in n.get_children():
			((c as Polygon2D).material as ShaderMaterial).set_shader_parameter("seed", game.globe_seed(col))
	if ex != null:
		ex.set_look(game.my_look)


func place_menu_globe(n: Node2D, c: Vector2, r: float, light: Vector2, flash: float) -> void:
	if n == null:
		return
	n.visible = true
	n.position = c
	n.scale = Vector2(r, r)
	if n.is_inside_tree():   # not the small pictures, which are painted only once anyway
		game.low_paint.globe(n, game.opt_quality == 0)
	for ch in n.get_children():
		var m: ShaderMaterial = (ch as Polygon2D).material
		m.set_shader_parameter("light_dir", light)
		m.set_shader_parameter("cloud_rot", game.t * 0.02)
		m.set_shader_parameter("flash", flash)
		m.set_shader_parameter("quality", game.opt_quality)


func hide_menu_fx() -> void:
	if mn_sun != null:
		mn_sun.visible = false
		mn_you.visible = false
		mn_extras.hide()
		mn_rival.visible = false
		for n in mn_worlds:
			(n as Node2D).visible = false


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
		mn_orbits.append({"a": r.randf() * TAU, "sp": r.randf_range(0.07, 0.13) / (1.0 + i * 0.35), "col": game.COLORS[(i + 2) % game.COLORS.size()],
			"r": r.randf_range(7.0, 13.0), "moon": r.randf() < 0.5})
	for i in 4:
		mn_ships.append({"ph": r.randf(), "sp": r.randf_range(0.05, 0.09), "side": r.randf_range(-1.0, 1.0)})


# =====================================================================
# Drawing: main menu
# =====================================================================
func draw_menu(ci: CanvasItem) -> void:
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	if game.opt_fps and game.state != "menu":
		game.text(ci, Vector2(size.x - 92 * u, size.y - 10 * u), "%d FPS" % Engine.get_frames_per_second(), int(13 * u), Color(0.7, 1.0, 0.7, 0.8))
	if game.state != "menu":
		hide_menu_fx()
		return
	if not mn_ready:
		menu_init()
	game.batch_begin(ci)
	var dt := clampf(game.t - mn_last_t, 0.0, 0.1)
	mn_last_t = game.t
	draw_menu_scene(ci, size, u, dt)
	var fade := clampf((game.t - menu_t) / 0.35, 0.0, 1.0)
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
	if game.opt_fps:
		game.text(ci, Vector2(size.x - 92 * u, size.y - 10 * u), "%d FPS" % Engine.get_frames_per_second(), int(13 * u), Color(0.7, 1.0, 0.7, 0.8))
	pages_toast(ci, size, u)
	# the whole menu fades in from black when you arrive from a match or at startup
	if game.t < 1.2:
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1.0 - game.t / 1.2))


## Filled in by menu_pages.gd: the achievement pop-up.
func pages_toast(_ci: CanvasItem, _size: Vector2, _u: float) -> void:
	pass


## The planets going around the sun, and their orbit lanes. The far half of every orbit is drawn on a
## layer under the sun (front = false, see draw_menu_back), so planets really pass behind it.
func draw_menu_orbits(ci: CanvasItem, size: Vector2, u: float, front: bool) -> void:
	var sun := menu_sun_pos(size)
	for i in mn_orbits.size():
		var o: Dictionary = mn_orbits[i]
		var er := menu_orbit_size(size, i)
		var rx := er.x
		var ry := er.y
		var pts := PackedVector2Array()
		for j in 65:
			var la := j * PI / 64.0 + (0.0 if front else PI)
			pts.append(sun + Vector2(cos(la) * rx, sin(la) * ry))
		ci.draw_polyline(pts, Color(o["col"], 0.18), 1.5 * u, true)
		var a := menu_orbit_angle(o)
		if (sin(a) >= 0.0) != front:
			continue
		var pp := sun + Vector2(cos(a) * rx, sin(a) * ry)
		var w: Dictionary = MN_WORLDS[i % MN_WORLDS.size()]
		var pr := menu_world_r(i, a, u)
		var to_sun := (sun - pp).normalized()
		if i < mn_worlds.size():
			var wn: Node2D = mn_worlds[i]
			place_menu_globe(wn, pp, pr, to_sun, 0.0)
			wn.z_index = 0 if front else -1
			# in front of the sun you look at its night side
			wn.modulate = Color.WHITE.darkened(0.55 * smoothstep(0.6, 1.0, sin(a)))
		else:
			draw_menu_ball(ci, pp, pr, o["col"], to_sun)
		if w["name"] == "giant":
			menu_rings(ci, pp, pr, to_sun, 1.0)
		if w["name"] == "lava":   # glowing cracks of lava light up its dark side
			Prim.disc(ci, pp - to_sun * pr * 0.35, pr * 0.5, Color(1.0, 0.35, 0.1, 0.12))
		if o["moon"]:   # while it is on the near side of its planet (see draw_menu_far_moons for the far side)
			draw_orbit_moon(ci, i, pp, pr, sun, true)


## How wide and how tall orbit i looks. Flat enough that even the widest one goes behind the sun, not above it.
func menu_orbit_size(size: Vector2, i: int) -> Vector2:
	var rx := size.y * 0.3 * 1.55 + i * size.y * 0.15
	return Vector2(rx, rx * 0.2)


func menu_orbit_angle(o: Dictionary) -> float:
	return fposmod(float(o["a"]) + float(o["sp"]) * game.t, TAU)


## The size of menu planet i: bigger when it is closer to you.
func menu_world_r(i: int, a: float, u: float) -> float:
	return float(MN_WORLDS[i % MN_WORLDS.size()]["r"]) * u * (1.0 + 0.25 * sin(a))


## The moon of menu planet i, but only if it is on that side of its planet (near = the side facing you).
func draw_orbit_moon(ci: CanvasItem, i: int, pp: Vector2, pr: float, sun: Vector2, near: bool) -> void:
	var ma := game.t * 0.8 + i
	if (sin(ma) >= 0.0) != near:
		return
	var mp := pp + Vector2(cos(ma) * pr * 2.2, sin(ma) * pr * 0.8)
	menu_moon(ci, mp, pr * 0.3, (sun - mp).normalized(), 1.0)


## Moons on the far side of their planet. Drawn by their own views under the planets, so the planet covers them
## bit by bit. front: the planets on the near half of their orbit; the others are under the sun as well.
func draw_menu_far_moons(ci: CanvasItem, front: bool) -> void:
	if game.state != "menu" or not mn_ready:
		return
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	var sun := menu_sun_pos(size)
	for i in mn_orbits.size():
		var a := menu_orbit_angle(mn_orbits[i])
		if mn_orbits[i]["moon"] and (sin(a) >= 0.0) == front:
			draw_orbit_moon(ci, i, sun + Vector2.from_angle(a) * menu_orbit_size(size, i), menu_world_r(i, a, u), sun, false)


## Where the menu's sun is (the mouse moves it a little).
func menu_sun_pos(size: Vector2) -> Vector2:
	return Vector2(size.x * 1.02, size.y * 0.5) - (game.mouse - size * 0.5) / size * 8.0


## Everything that is behind the menu's sun. Drawn by its own view, under the sun.
func draw_menu_back(ci: CanvasItem) -> void:
	if game.state != "menu" or not mn_ready:
		return
	var size := ci.get_viewport_rect().size
	game.batch_begin(ci)
	draw_menu_orbits(ci, size, clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6), false)


# ---------------------------------------------------------------------
# The space scene behind the menu
# ---------------------------------------------------------------------
func draw_menu_scene(ci: CanvasItem, size: Vector2, u: float, dt: float) -> void:
	var h := size.y
	var par := (game.mouse - size * 0.5) / size   # the mouse tilts the view a little (parallax)
	# the nebula and star layers are painted by the space shader behind this layer (see sync_fancy);
	# a few extra bright foreground stars drift past on top
	for s in game.stars:
		if s.z < 0.75:
			continue
		var depth: float = s.z
		var x: float = fposmod(s.x * size.x - game.t * (3.0 + depth * 10.0) - par.x * depth * 30.0, size.x)
		var y: float = s.y * size.y - par.y * depth * 30.0
		var tw := 0.35 + 0.65 * absf(sin(game.t * (0.6 + depth) + s.x * 40.0))
		game.batch_dot(Vector2(x, y), (0.5 + depth * 1.4) * u, Color(0.85, 0.9, 1.0, (0.2 + 0.6 * depth) * tw), 6)
	game.batch_flush(ci)
	# shooting stars every few seconds
	var sp := fmod(game.t, 6.5) / 1.1
	if sp < 1.0:
		var k := int(game.t / 6.5)
		var s0 := Vector2(fposmod(k * 0.37, 0.7) + 0.2, fposmod(k * 0.23, 0.3)) * size
		var dir := Vector2(-1.0, 0.45).normalized()
		var head := s0 + dir * sp * size.x * 0.35
		for j in 10:
			var a := head - dir * j * 9.0 * u
			ci.draw_line(a, a - dir * 9.0 * u, Color(1, 1, 1, (1.0 - j / 10.0) * (1.0 - sp) * 0.8), (2.4 - j * 0.2) * u)

	# ---- the sun on the right, with planets going around it ----
	var sun := menu_sun_pos(size)
	var sr := h * 0.3
	if mn_sun != null:
		var half := sr / 0.3
		mn_sun.visible = true
		(mn_sun.material as ShaderMaterial).set_shader_parameter("quality", game.opt_quality)
		game.low_paint.sun(mn_sun.material, game.opt_quality == 0)
		mn_sun.position = sun - Vector2(half, half)
		mn_sun.size = Vector2(half, half) * 2.0
	draw_menu_orbits(ci, size, u, true)

	# ---- the broken satellite tumbling past ----
	var sat_p := fposmod(game.t * 0.018, 1.0)
	var sat_c := Vector2(lerpf(size.x * 1.1, -size.x * 0.1, sat_p), h * (0.3 + 0.08 * sin(sat_p * 6.0))) - par * 20.0
	if mn_sat == null:
		mn_sat = Satellite.new()
		mn_sat.seed = 7.0
		mn_sat.broken_side = 1
	mn_sat.pos = sat_c
	mn_sat.rot = game.t * 0.18
	mn_sat.size = 0.9 * u
	game.paint_satellite(ci, mn_sat, (sun - sat_c).normalized(), 0.0, 1.0)
	var ping := fposmod(game.t * 0.5, 1.0)
	ci.draw_arc(sat_c, (30.0 + ping * 70.0) * u, 0, TAU, 40, Color(1.0, 0.85, 0.3, (1.0 - ping) * 0.35), 1.5 * u, true)

	# ---- the rival planet (top left), cracked from your shots ----
	var rv := Vector2(size.x * 0.13, h * 0.2) + Vector2(sin(game.t * 0.2), cos(game.t * 0.17)) * 6.0 * u - par * 30.0
	var rr2 := h * 0.075
	var flash := 0.0
	var cycle := fmod(game.t, 4.0)
	if cycle > 1.35 and cycle < 1.65:
		flash = 1.0 - (cycle - 1.35) / 0.3
	place_menu_globe(mn_rival, rv, rr2, (sun - rv).normalized(), flash)
	# smoke from the burning side
	for k in 4:
		var ph := fposmod(game.t * 0.3 + k / 4.0, 1.0)
		var sp0 := rv + Vector2.from_angle(2.6 + k * 0.25) * rr2 * 0.8
		Prim.disc(ci, sp0 + Vector2(-ph * 30.0, -ph * 50.0) * u, (4.0 + ph * 14.0) * u, Color(0.2, 0.17, 0.16, (1.0 - ph) * 0.35))
	for k in 5:   # cracks
		var a0 := 2.2 + k * 0.5
		var c0 := rv + Vector2.from_angle(a0) * rr2 * 0.95
		var c1 := c0 + Vector2.from_angle(a0 + PI + 0.4) * rr2 * 0.35
		ci.draw_polyline(PackedVector2Array([c0, c1, c1 + Vector2.from_angle(a0 + PI - 0.3) * rr2 * 0.2]), Color(0.15, 0.03, 0.02, 0.8), 2.0 * u)
	if flash > 0.0:
		Prim.disc(ci, rv, rr2 * (1.0 + 0.3 * flash), Color(1.0, 0.8, 0.5, 0.25 * flash))

	# ---- your planet (bottom left) ----
	var yp := Vector2(size.x * 0.11, h * 0.92) - par * 45.0
	var yr := h * 0.25
	var pc: Color = game.COLORS[game.my_pick]
	var to_sun := (sun - yp).normalized()
	my_globe_look(mn_you, mn_extras)
	place_menu_globe(mn_you, yp, yr, to_sun, 0.0)
	mn_extras.place(yp, yr, 0.0, to_sun, game.t)
	# the same buildings and homes as in the game, standing on the top edge
	var bsc := game.BSCALE * u * 0.95
	var gun_a := -1.02
	for k in (3 if game.opt_quality > 0 else 0):   # homes, on both sides of the bigger buildings
		var ha: float = [-2.27, -1.97, -0.1][k]
		game.cur_dark = clampf(-Vector2.from_angle(ha).dot(to_sun) * 0.5 + 0.05, 0.0, 0.45)
		ci.draw_set_transform(yp + Vector2.from_angle(ha) * (yr - 4.0 * u), ha + PI / 2.0, Vector2(bsc, bsc) * 0.85)
		game.draw_home_shape(ci, ["flats", "house", "dome"][k], k + 3, pc)
	var bdirs := [[-1.66, "farm"], [-1.33, "hangar"], [-0.7, "mill"], [-0.4, "shield"]]
	var dummy := {"anim": game.t, "busy": 1.0, "door": 0.5 + 0.5 * sin(game.t * 0.7), "aim": 0.0, "recoil": 0.0, "cd": 0.0, "grow": 0.75 + 0.2 * sin(game.t * 0.4), "slot": 0}
	for bd in bdirs:
		var ba: float = bd[0]
		var bp := yp + Vector2.from_angle(ba) * (yr - 3.0 * u)
		game.cur_dark = clampf(-Vector2.from_angle(ba).dot(to_sun) * 0.5 + 0.05, 0.0, 0.45)
		ci.draw_set_transform(bp, ba + PI / 2.0, Vector2(bsc, bsc))
		game.draw_building_shape(ci, bd[1], dummy, pc)
		if game.opt_quality > 0:
			game.building_extras(ci, bd[1], dummy, pc)
	# the cannon turns to aim at the rival planet, and kicks back when it fires
	var gun_base := yp + Vector2.from_angle(gun_a) * (yr - 3.0 * u)
	var pivot := gun_base + Vector2.from_angle(gun_a) * 14.0 * bsc
	var aim := (rv - pivot).normalized()
	var cyc0 := fmod(game.t, 4.0)
	var gun := {"anim": game.t, "aim": aim.angle() - gun_a, "recoil": maxf(0.0, 1.0 - cyc0 / 0.3) if cyc0 < 0.3 else 0.0, "cd": 0.0, "slot": 1}
	game.cur_dark = 0.0
	ci.draw_set_transform(gun_base, gun_a + PI / 2.0, Vector2(bsc, bsc))
	game.draw_building_shape(ci, "cannon", gun, pc)
	game.building_extras(ci, "cannon", gun, pc)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var muzzle := pivot + aim * 44.0 * bsc
	# laser shots at the rival planet every 4 seconds
	if cycle < 1.4:
		var f := cycle / 1.35
		if f <= 1.0:
			var head := muzzle.lerp(rv, f)
			var tail := muzzle.lerp(rv, maxf(0.0, f - 0.12))
			ci.draw_line(tail, head, Color(pc, 0.35), 10.0 * u)
			ci.draw_line(tail, head, Color(1, 1, 1, 0.95), 3.0 * u)
			Prim.disc(ci, muzzle, (8.0 - f * 6.0) * u, Color(1, 1, 0.8, 0.8))
	var shot := int(game.t / 4.0)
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
			game.batch_dot(s["p"], 2.2 * u, Color(s["c"], float(s["l"])), 6)

	# ---- mining ships flying out to the rocks and back ----
	for sh in mn_ships:
		var ph := fposmod(float(sh["ph"]) + game.t * float(sh["sp"]), 1.0)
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
			game.batch_dot(p - dir * (8.0 + j * 4.0) * u, (3.0 - j * 0.3) * u, Color(game.Looks.trail_color(game.my_look[4], Color(0.5, 0.85, 1.0), game.t, j * 0.1), 0.5 - j * 0.06), 6)
		var pcol: Color = game.COLORS[game.my_pick]
		game.ship_trail = [game.my_look[3], game.my_look[4]]
		game.paint_ship(ci, Transform2D(dir.angle(), Vector2(0.75, 0.75) * u, 0.0, p), "miner", pcol, game.t + float(sh["ph"]) * 10.0, 1.0, 0 if go else 4, 1.0, Color("a1887f"), 1.0)
		game.ship_trail = [0, 0]
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# ---- asteroids drifting across the bottom ----
	# the nearer, bigger ones are real game rocks (chipped faces, craters, minerals, a dark side),
	# the far small ones stay simple and are drawn together in one go
	var near: Array = []
	for i in mn_rocks.size():
		var rk: Dictionary = mn_rocks[i]
		var depth: float = rk["d"]
		if game.opt_quality == 0 and depth < 0.45:   # Low: only the nearer ones
			continue
		var x := fposmod(float(rk["x"]) * size.x * 1.2 - game.t * (6.0 + depth * 22.0) * u - par.x * depth * 60.0, size.x * 1.2) - size.x * 0.1
		var y := float(rk["y"]) * h - par.y * depth * 40.0
		var rad: float = float(rk["r"]) * u
		if rad > 10.0 * u and game.opt_quality > 0:
			near.append([i, Vector2(x, y), rad, float(rk["rot"]) + game.t * float(rk["rs"])])
			continue
		var xf := Transform2D(float(rk["rot"]) + game.t * float(rk["rs"]), Vector2(rad, rad), 0.0, Vector2(x, y))
		var tris: PackedVector2Array = mn_rock_tris[int(rk["s"])]
		var col: Color = (rk["col"] as Color).darkened(0.5 - depth * 0.4)
		var to_sun_r := Vector2(1.0, -0.15).normalized()
		var rot := float(rk["rot"]) + game.t * float(rk["rs"])
		game.batch_v.append_array(xf * tris)
		var cols := PackedColorArray()
		cols.resize(tris.size())
		cols.fill(col.darkened(0.35))
		game.batch_c.append_array(cols)
		var xf2 := Transform2D(rot, Vector2(rad, rad) * 0.82, 0.0, Vector2(x, y) + to_sun_r * rad * 0.1)
		game.batch_v.append_array(xf2 * tris)
		var cols2 := PackedColorArray()
		cols2.resize(tris.size())
		cols2.fill(col)
		game.batch_c.append_array(cols2)
		var xf3 := Transform2D(rot, Vector2(rad, rad) * 0.5, 0.0, Vector2(x, y) + to_sun_r * rad * 0.3)
		game.batch_v.append_array(xf3 * tris)
		var cols3 := PackedColorArray()
		cols3.resize(tris.size())
		cols3.fill(col.lightened(0.2))
		game.batch_c.append_array(cols3)
		if rad > 12.0:
			game.batch_dot(Vector2(x, y) + Vector2(-0.2, 0.25).rotated(rot) * rad, rad * 0.2, col.darkened(0.45), 10)
			game.batch_dot(Vector2(x, y) + Vector2(0.25, -0.15).rotated(rot) * rad, rad * 0.14, col.darkened(0.4), 8)
			if (rk["col"] as Color) == Color("9e8a50"):
				game.batch_dot(Vector2(x, y) + Vector2(0.1, 0.1).rotated(rot) * rad, rad * 0.08, Color(1.0, 0.9, 0.5, 0.6 + 0.4 * sin(game.t * 3.0 + x)), 6)
			elif (rk["col"] as Color) == Color("8fa3b8"):
				game.batch_dot(Vector2(x, y) + Vector2(-0.1, -0.2).rotated(rot) * rad, rad * 0.1, Color(1.0, 1.0, 1.0, 0.5), 6)
	game.batch_flush(ci)
	game.rock_light = Vector2(1.0, -0.15).normalized()   # the sun is off to the right
	for nr in near:
		var rock := menu_rock(int(nr[0]))
		rock.pos = nr[1]
		rock.r = nr[2]
		rock.rot = nr[3]
		game.draw_rock(ci, rock)
	game.rock_light = Vector2.ZERO
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# darken the edges so the menu stands out
	for k in 6:
		var w := (90.0 - k * 15.0) * u
		ci.draw_rect(Rect2(0, 0, size.x, w), Color(0, 0, 0, 0.07))
		ci.draw_rect(Rect2(0, h - w, size.x, w), Color(0, 0, 0, 0.07))


## A small far planet with a lit side and a dark side.
## A small planet: a picture made by the real planet shader. look is [surface, ring, ring color], if it has one.
func draw_menu_ball(ci: CanvasItem, c: Vector2, r: float, col: Color, light: Vector2, look: Array = []) -> void:
	if look.is_empty():
		look = [0, 0, 0]
	if int(look[1]) == 0:
		look = [look[0], 0, 0]
	var full := Color(col, 1.0)
	var extent := 2.35 if int(look[1]) > 0 else 1.36
	var tex: Texture2D = pics.pic("%s%s" % [full.to_html(false), look], extent, r, func(holder: Node2D) -> void:
		var n := make_menu_globe_node(holder, full, game.globe_seed(full), 0.0)
		menu_globe_colors(n, full, int(look[0]))
		place_menu_globe(n, Vector2.ZERO, 1.0, Vector2(0.7, -0.7), 0.0)
		if int(look[1]) > 0:
			var ex := Extras.new(n)
			ex.set_look([look[0], look[1], look[2], 0, 0, 0, 1, 0, 1, 0, 1])
			ex.place(Vector2.ZERO, 1.0, 0.0, Vector2(0.7, -0.7), 0.0))
	if tex == null:   # for a moment, while its picture is being painted
		draw_plain_ball(ci, c, r, col, light)
		return
	ci.draw_set_transform(c, light.angle() + PI * 0.25, Vector2.ONE)   # the picture is lit from the top right
	ci.draw_texture_rect(tex, Rect2(Vector2(-r, -r) * extent, Vector2(r, r) * extent * 2.0), false, Color(1, 1, 1, col.a))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func draw_plain_ball(ci: CanvasItem, c: Vector2, r: float, col: Color, light: Vector2) -> void:
	for k in 3:
		Prim.disc(ci, c, r * (1.15 + k * 0.18), Color(col.lightened(0.3), 0.07))
	Prim.disc(ci, c, r, col.darkened(0.25))
	Prim.disc(ci, c + light * r * 0.12, r * 0.88, col.darkened(0.05))
	Prim.disc(ci, c + light * r * 0.25, r * 0.66, col.lightened(0.1))
	# cloud bands
	ci.draw_arc(c, r * 0.55, light.angle() + 1.2, light.angle() + 2.4, 8, Color(1, 1, 1, 0.25), r * 0.14)
	ci.draw_arc(c, r * 0.3, light.angle() - 2.0, light.angle() - 0.8, 8, Color(1, 1, 1, 0.2), r * 0.1)
	Prim.disc(ci, c + light * r * 0.5, r * 0.2, Color(1, 1, 1, 0.35))
	var shadow := Geometry2D.clip_polygons(menu_circle(c, r, 24), menu_circle(c + light * r * 0.55, r * 1.05, 24))
	for part in shadow:
		if part.size() >= 3:
			Prim.fill(ci, part, Color(0, 0, 0.05, 0.55))
	ci.draw_arc(c, r * 0.98, light.angle() - 1.1, light.angle() + 1.1, 16, Color(col.lightened(0.6), 0.6), maxf(1.0, r * 0.08), true)


## Tilted rings around a giant planet: the back half goes behind the planet, the front half
## in front of it, with gaps between the bands and a shadow where the planet blocks the sun.
func menu_rings(ci: CanvasItem, c: Vector2, r: float, light: Vector2, fade: float) -> void:
	var tilt := -0.32
	var bands := [[1.45, 1.6, Color(0.85, 0.78, 0.95, 0.55)], [1.64, 1.9, Color(0.75, 0.66, 0.88, 0.45)], [1.95, 2.05, Color(0.9, 0.85, 1.0, 0.3)]]
	for bd in bands:
		var r0: float = bd[0]
		var r1: float = bd[1]
		var col: Color = bd[2]
		for k in 48:
			var a0 := k * TAU / 48.0
			var a1 := (k + 1) * TAU / 48.0
			var q := PackedVector2Array([
				c + Vector2(cos(a0) * r * r0, sin(a0) * r * r0 * 0.3).rotated(tilt),
				c + Vector2(cos(a1) * r * r0, sin(a1) * r * r0 * 0.3).rotated(tilt),
				c + Vector2(cos(a1) * r * r1, sin(a1) * r * r1 * 0.3).rotated(tilt),
				c + Vector2(cos(a0) * r * r1, sin(a0) * r * r1 * 0.3).rotated(tilt)])
			var mid := (q[0] + q[2]) * 0.5
			var back := sin((a0 + a1) * 0.5) < 0.0
			if back and mid.distance_to(c) < r * 0.98:
				continue   # behind the planet
			var cc := col
			if (mid - c).dot(light) < -r * 0.2 and absf((mid - c).cross(light)) < r * 0.95:
				cc = col.darkened(0.6)   # in the planet's shadow
			game.batch_quad(q[0], q[1], q[2], q[3], Color(cc, cc.a * fade))
	game.batch_flush(ci)


## A small grey moon with craters and a dark side.
func menu_moon(ci: CanvasItem, c: Vector2, r: float, light: Vector2, fade: float) -> void:
	Prim.disc(ci, c, r, Color(0.45, 0.47, 0.5, fade))
	Prim.disc(ci, c + light * r * 0.15, r * 0.82, Color(0.68, 0.7, 0.74, fade))
	for k in 3:
		var cp := c + Vector2.from_angle(k * 2.1 + 0.5) * r * 0.45
		Prim.disc(ci, cp, r * 0.2, Color(0.4, 0.42, 0.46, fade))
		Prim.disc(ci, cp + light * r * 0.05, r * 0.13, Color(0.55, 0.57, 0.6, fade))
	var shadow := Geometry2D.clip_polygons(menu_circle(c, r, 20), menu_circle(c + light * r * 0.6, r * 1.05, 20))
	for part in shadow:
		if part.size() >= 3:
			Prim.fill(ci, part, Color(0, 0, 0.04, 0.65 * fade))


func menu_circle(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(c + Vector2.from_angle(i * TAU / n) * r)
	return pts


## A big planet that turns: continents slide across and squash at the edges, with clouds,
## a night side with city lights, and a glowing atmosphere.
func draw_menu_globe(ci: CanvasItem, c: Vector2, r: float, col: Color, land: Array, spin: float, light: Vector2, land_col: Color, lights := false) -> void:
	for k in 6:
		Prim.disc(ci, c, r * (1.02 + k * 0.035), Color(col, 0.07 - k * 0.01))
	Prim.disc(ci, c, r, col.darkened(0.35))
	Prim.disc(ci, c - light * r * 0.04, r * 0.96, col.darkened(0.15))
	var night: Array = []
	for blob in land:
		var lon: float = float(blob[0]) + spin
		var front := cos(lon)
		if front <= 0.05:
			continue
		var lat: float = blob[1]
		var p := c + Vector2(sin(lon) * cos(lat * 1.2), sin(lat)) * r * 0.92
		var sz: float = float(blob[2]) * r
		game.mb_ell(p, sz * front, sz * 0.8 * cos(lat), land_col, 16)
		game.mb_ell(p + Vector2(-0.15, -0.2) * sz * front, sz * front * 0.55, sz * 0.45 * cos(lat), land_col.lightened(0.12), 12)
		if lights:
			night.append([p, sz * front])
	var land_mesh := game.mb_take()
	if land_mesh != null:
		ci.draw_mesh(land_mesh, null)
		ci.get_meta(&"kept").append(land_mesh)
	# polar caps
	for cap in Geometry2D.intersect_polygons(menu_circle(c, r * 0.97, 32), menu_circle(c - Vector2(0, r * 1.62), r * 0.75, 32)):
		if cap.size() >= 3:
			Prim.fill(ci, cap, Color(0.92, 0.96, 1.0, 0.8))
	# clouds go around a bit faster than the ground
	for cl in mn_clouds:
		var lon: float = float(cl[0]) + spin * 1.6
		var front := cos(lon)
		if front <= 0.1:
			continue
		var lat: float = cl[1]
		var p := c + Vector2(sin(lon) * cos(lat), sin(lat)) * r * 0.9
		var sz: float = float(cl[2]) * r
		game.mb_ell(p, sz * 1.6 * front, sz * 0.45, Color(1, 1, 1, 0.42), 14)
	var cloud_mesh := game.mb_take()
	if cloud_mesh != null:
		ci.draw_mesh(cloud_mesh, null)
		ci.get_meta(&"kept").append(cloud_mesh)
	# the night side
	var dark := Geometry2D.clip_polygons(menu_circle(c, r, 48), menu_circle(c + light * r * 0.5, r * 1.08, 48))
	for part in dark:
		if part.size() >= 3:
			Prim.fill(ci, part, Color(0.0, 0.01, 0.06, 0.62))
	# city lights where land is in the dark
	if lights:
		for nl in night:
			var p: Vector2 = nl[0]
			if (p - c).dot(light) < -r * 0.25:
				var n := int(nl[1] / (r * 0.03))
				for j in mini(n, 7):
					var off := Vector2(sin(j * 2.3), cos(j * 1.7)) * float(nl[1]) * 0.5
					game.batch_dot(p + off, r * 0.012 + 0.6, Color(1.0, 0.85, 0.45, 0.55 + 0.3 * sin(game.t * 3.0 + j)), 6)
		game.batch_flush(ci)
	# rim light from the sun
	ci.draw_arc(c, r * 0.985, light.angle() - 1.2, light.angle() + 1.2, 40, Color(col.lightened(0.5), 0.55), r * 0.03, true)


# ---------------------------------------------------------------------
# Menu pages
# ---------------------------------------------------------------------
func draw_menu_title(ci: CanvasItem, size: Vector2, u: float, y: float, fs: int) -> void:
	var mx := size.x * 0.5
	var bob := sin(game.t * 0.8) * 3.0 * u
	var title := "ATTACK ON PLANETS"
	var w := game.font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var ty := y + bob
	# soft pulsing glow behind the letters
	var pulse := 0.75 + 0.25 * sin(game.t * 1.5)
	for k in (8 if game.opt_quality > 0 else 0):
		var o := Vector2.from_angle(k * TAU / 8.0 + game.t * 0.5) * (7.0 + k % 2 * 4.0) * u
		game.ctext(ci, Vector2(mx, ty) + o, title, fs, Color(1.0, 0.5, 0.05, 0.06 * pulse))
	# deep shadow, then a thick dark-bronze outline
	game.ctext(ci, Vector2(mx + 5 * u, ty + 7 * u), title, fs, Color(0, 0, 0, 0.75))
	var edges := 12 if game.opt_quality > 0 else 4
	for k in edges:
		var o := Vector2.from_angle(k * TAU / edges) * 4.0 * u
		game.ctext(ci, Vector2(mx, ty) + o, title, fs, Color(0.24, 0.08, 0.0))
	# metal bands: a deep orange base, bright gold, and a pale top shine
	game.ctext(ci, Vector2(mx, ty + 3.0 * u), title, fs, Color("e65100"))
	game.ctext(ci, Vector2(mx, ty), title, fs, Color("ffc107"))
	game.ctext(ci, Vector2(mx, ty - 2.0 * u), title, fs, Color(1.0, 0.95, 0.7, 0.3))
	# sparkles that pop on the letters
	for k in 5:
		var ph := fposmod(game.t * 0.35 + k * 0.23, 1.0)
		var sx := mx - w * 0.5 + fposmod(k * 0.37 + floorf(game.t * 0.35 + k * 0.23) * 0.29, 1.0) * w
		var sy := ty - fs * (0.2 + 0.45 * fposmod(k * 0.61, 1.0))
		var a := sin(ph * PI)
		var len := (6.0 + 8.0 * a) * u
		ci.draw_line(Vector2(sx - len, sy), Vector2(sx + len, sy), Color(1, 1, 0.9, a), 2.0 * u)
		ci.draw_line(Vector2(sx, sy - len), Vector2(sx, sy + len), Color(1, 1, 0.9, a), 2.0 * u)
		Prim.disc(ci, Vector2(sx, sy), 3.0 * u * a, Color(1, 1, 1, a))
	# a laser line sweeping under the title, with little planet markers at both ends
	var ly := ty + fs * 0.32
	ci.draw_line(Vector2(mx - w * 0.5, ly), Vector2(mx + w * 0.5, ly), Color(1.0, 0.6, 0.2, 0.3), 2.0 * u)
	var sx2 := mx - w * 0.5 + fposmod(game.t * 0.45, 1.0) * w
	for k in 14:
		ci.draw_line(Vector2(sx2 - k * 6.0 * u, ly), Vector2(sx2 - (k + 1) * 6.0 * u, ly), Color(1.0, 0.9, 0.6, 0.9 - k * 0.065), (3.2 - k * 0.2) * u)
	Art.glow(ci, Vector2(sx2, ly), 4.0 * u, Color(1.0, 0.8, 0.4, 0.9))
	for side in [-1.0, 1.0]:
		var ep := Vector2(mx + side * (w * 0.5 + 18 * u), ly)
		Prim.disc(ci, ep, 7.0 * u, Color("ffb300").darkened(0.3))
		Prim.disc(ci, ep + Vector2(-1.5, -1.5) * u, 5.0 * u, Color("ffca28"))
		ci.draw_arc(ep, 12.0 * u, game.t * side, game.t * side + 4.4, 16, Color(1.0, 0.75, 0.3, 0.7), 1.5 * u, true)


## A big slanted menu button. sel = picked with the keyboard.
func menu_button(ci: CanvasItem, r: Rect2, label: String, sub: String, id: String, sel: bool, accent: Color, u: float, fade: float) -> void:
	var hov := r.has_point(game.mouse) or sel
	var slide := (10.0 * u) if hov else 0.0
	var rr := Rect2(r.position + Vector2(slide, 0), r.size)
	var sk := 14.0 * u
	var pts := PackedVector2Array([rr.position + Vector2(sk, 0), Vector2(rr.end.x, rr.position.y), Vector2(rr.end.x - sk, rr.end.y), Vector2(rr.position.x, rr.end.y)])
	if hov:
		var glow := PackedVector2Array()
		for p in pts:
			glow.append(rr.get_center() + (p - rr.get_center()) * Vector2(1.03, 1.18))
		Prim.fill(ci, glow, Color(accent, 0.18 * fade))
	Prim.fill(ci, pts, Color(accent.darkened(0.72 if not hov else 0.45), 0.92 * fade))
	var outline := pts.duplicate()
	outline.append(pts[0])
	ci.draw_polyline(outline, Color(accent, (1.0 if hov else 0.55) * fade), 2.0 * u, true)
	Prim.fill(ci, PackedVector2Array([pts[0], pts[0] + Vector2(7 * u, 0), pts[3] + Vector2(7 * u, 0), pts[3]]), Color(accent, fade))
	# little tech notches along the bottom edge
	for k in 6:
		var nx := rr.end.x - sk - 20.0 * u - k * 9.0 * u
		ci.draw_line(Vector2(nx, rr.end.y - 5 * u), Vector2(nx - 4 * u, rr.end.y - 5 * u), Color(accent, 0.45 * fade), 2.0 * u)
	# a light sheen that sweeps across when the mouse is on it
	if hov:
		var ph := fposmod(game.t * 0.9, 1.4)
		if ph < 1.0:
			var sx := rr.position.x + ph * rr.size.x
			var sheen := PackedVector2Array([Vector2(sx, rr.position.y), Vector2(sx + 26 * u, rr.position.y), Vector2(sx + 26 * u - sk, rr.end.y), Vector2(sx - sk, rr.end.y)])
			var clipped := Geometry2D.intersect_polygons(sheen, pts)
			for part in clipped:
				if part.size() >= 3:
					Prim.fill(ci, part, Color(1, 1, 1, 0.12 * fade))
	var icon_c := rr.position + Vector2(38 * u, rr.size.y * 0.5)
	menu_icon(ci, id, icon_c, u, Color(accent.lightened(0.35), fade), hov)
	var tx := 64.0 * u
	game.text(ci, rr.position + Vector2(tx, rr.size.y * 0.5 + (2 if sub == "" else -4) * u + 8 * u), label, int(24 * u), Color(1, 1, 1, fade))
	if sub != "":
		game.text(ci, rr.position + Vector2(tx, rr.size.y * 0.5 + 22 * u), sub, int(12 * u), Color(1, 1, 1, 0.55 * fade))
	if hov:
		var ax := rr.end.x - 34 * u + sin(game.t * 6.0) * 3.0 * u
		var ay := rr.get_center().y
		Prim.fill(ci, PackedVector2Array([Vector2(ax, ay - 8 * u), Vector2(ax + 10 * u, ay), Vector2(ax, ay + 8 * u)]), Color(accent.lightened(0.3), fade))
	game.ui_buttons.append({"r": r, "id": id, "arg": null, "on": true})


## Small icons on the big menu buttons.
func menu_icon(ci: CanvasItem, id: String, c: Vector2, u: float, col: Color, hov: bool) -> void:
	var s := u * (1.1 if hov else 1.0)
	match id:
		"m_play", "play":
			Prim.disc(ci, c, 13.0 * s, Color(col, 0.18))
			Prim.fill(ci, PackedVector2Array([c + Vector2(-5, -8) * s, c + Vector2(9, 0) * s, c + Vector2(-5, 8) * s]), col)
		"m_how":
			Prim.fill(ci, PackedVector2Array([c + Vector2(-11, -7) * s, c + Vector2(-1, -9) * s, c + Vector2(-1, 9) * s, c + Vector2(-11, 7) * s]), col)
			Prim.fill(ci, PackedVector2Array([c + Vector2(1, -9) * s, c + Vector2(11, -7) * s, c + Vector2(11, 7) * s, c + Vector2(1, 9) * s]), col.darkened(0.2))
			for k in 3:
				ci.draw_line(c + Vector2(-9, -4 + k * 4) * s, c + Vector2(-3, -5 + k * 4) * s, Color(0, 0, 0, 0.4), 1.0 * s)
				ci.draw_line(c + Vector2(3, -5 + k * 4) * s, c + Vector2(9, -4 + k * 4) * s, Color(0, 0, 0, 0.4), 1.0 * s)
		"m_settings":
			game.gear(ci, c, 11.0 * s, 8, game.t * (1.5 if hov else 0.3), col)
			Prim.disc(ci, c, 4.0 * s, Color(0, 0, 0, 0.5))
		"m_records":
			Prim.fill(ci, PackedVector2Array([c + Vector2(-8, -9) * s, c + Vector2(8, -9) * s, c + Vector2(6, -1) * s, c + Vector2(2, 3) * s, c + Vector2(-2, 3) * s, c + Vector2(-6, -1) * s]), col)
			ci.draw_arc(c + Vector2(-8, -5) * s, 4.0 * s, PI * 0.5, PI * 1.5, 8, col, 2.0 * s)
			ci.draw_arc(c + Vector2(8, -5) * s, 4.0 * s, -PI * 0.5, PI * 0.5, 8, col, 2.0 * s)
			ci.draw_rect(Rect2(c + Vector2(-1.5, 3) * s, Vector2(3, 4) * s), col)
			ci.draw_rect(Rect2(c + Vector2(-6, 7) * s, Vector2(12, 3) * s), col)
			Prim.disc(ci, c + Vector2(-2.5, -6) * s, 1.4 * s, Color(1, 1, 1, 0.7))
		"m_awards":   # a star
			var star := PackedVector2Array()
			for k in 10:
				star.append(c + Vector2.from_angle(-PI * 0.5 + k * PI / 5.0) * (12.0 if k % 2 == 0 else 5.0) * s)
			for k in 10:
				Prim.fill(ci, PackedVector2Array([c, star[k], star[(k + 1) % 10]]), col)
		"m_leaders":   # a winners' podium
			ci.draw_rect(Rect2(c + Vector2(-4, -4) * s, Vector2(8, 14) * s), col)
			ci.draw_rect(Rect2(c + Vector2(-13, 1) * s, Vector2(8, 9) * s), col.darkened(0.15))
			ci.draw_rect(Rect2(c + Vector2(5, 4) * s, Vector2(8, 6) * s), col.darkened(0.3))
			Prim.disc(ci, c + Vector2(0, -9) * s, 3.2 * s, Color(1.0, 0.85, 0.35, col.a))
		"m_account":
			Prim.disc(ci, c + Vector2(0, -4) * s, 6.0 * s, col)
			Prim.fill(ci, PackedVector2Array([c + Vector2(-11, 11) * s, c + Vector2(-8, 4) * s, c + Vector2(0, 2) * s, c + Vector2(8, 4) * s, c + Vector2(11, 11) * s]), col)
		"net_host", "net_start":
			ci.draw_line(c + Vector2(-7, 11) * s, c + Vector2(-7, -11) * s, col, 2.5 * s)
			Prim.fill(ci, PackedVector2Array([c + Vector2(-6, -11) * s, c + Vector2(10, -6) * s, c + Vector2(-6, -1) * s]), col)
		"m_offline":
			play_icon(ci, "bot", c, s, col)
		"net_ready":
			ci.draw_arc(c, 11.0 * s, 0, TAU, 20, col, 2.0 * s)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-6, 0) * s, c + Vector2(-2, 5) * s, c + Vector2(7, -5) * s]), col, 2.5 * s)
		"m_quit":
			ci.draw_arc(c, 9.0 * s, -PI * 0.3, PI * 1.3, 20, col, 3.0 * s, true)
			ci.draw_line(c + Vector2(0, -11) * s, c + Vector2(0, -2) * s, col, 3.0 * s)
		_:
			Prim.disc(ci, c, 6.0 * s, col)


const MAIN_ITEMS := [["PLAY", "Online games, or practice against bots", "m_play", "66bb6a"],
	["ACCOUNT", "Your planet, achievements, leaderboard", "m_account", "29b6f6"],
	["SETTINGS", "Graphics, audio, controls, tutorial", "m_settings", "ab47bc"],
	["RECORDS", "Your wins and best matches", "m_records", "ffb300"],
	["QUIT", "", "m_quit", "ef5350"]]


func draw_menu_main(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	draw_menu_title(ci, size, u, size.y * 0.17, int(74 * u))
	game.ctext(ci, Vector2(size.x * 0.5, size.y * 0.17 + 46 * u), "Mine space rocks. Feed your aliens. Loot old satellites. Blow up rival planets.", int(17 * u), Color(0.85, 0.9, 1.0, 0.85 * fade))
	var bw := 360 * u
	var bh := 50 * u
	var y0 := size.y * 0.35
	var back := Rect2(size.x * 0.5 - bw * 0.5 - 26 * u, y0 - 20 * u, bw + 62 * u, MAIN_ITEMS.size() * (bh + 9 * u) + 31 * u)
	ci.draw_rect(back, Color(0.02, 0.04, 0.1, 0.45 * fade))
	for k in int(back.size.y / (4 * u)):
		if k % 2 == 0:
			ci.draw_line(Vector2(back.position.x, back.position.y + k * 4 * u), Vector2(back.end.x, back.position.y + k * 4 * u), Color(0.5, 0.7, 1.0, 0.025 * fade), 1.0)
	var scan_y := back.position.y + fposmod(game.t * 0.25, 1.0) * back.size.y
	ci.draw_line(Vector2(back.position.x, scan_y), Vector2(back.end.x, scan_y), Color(0.6, 0.85, 1.0, 0.12 * fade), 2.0 * u)
	menu_brackets(ci, back, u, Color(1.0, 0.75, 0.3, 0.8 * fade))
	for i in MAIN_ITEMS.size():
		var it: Array = MAIN_ITEMS[i]
		var r := Rect2(size.x * 0.5 - bw * 0.5, y0 + i * (bh + 9 * u), bw, bh)
		if r.has_point(game.mouse):
			menu_sel = i
		menu_button(ci, r, it[0], it[1], it[2], menu_sel == i, Color(it[3]), u, fade)
	# quick look at the match you would start
	var info := "%s  ·  playing as %s  ·  ID #%s" % [game.acct_name, game.NAMES[game.my_pick], game.acct_id]
	game.ctext(ci, Vector2(size.x * 0.5, y0 + MAIN_ITEMS.size() * (bh + 9 * u) + 28 * u), info, int(14 * u), Color(1, 1, 1, 0.55 * fade))
	# tip of the moment, bottom center
	var tip: String = TIPS[int(game.t / 7.0) % TIPS.size()]
	if not game.opt_tips:
		tip = ""
	var ta := 0.0 if tip == "" else clampf(minf(fmod(game.t, 7.0), 7.0 - fmod(game.t, 7.0)) * 2.0, 0.0, 1.0)
	var tw := game.font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x + 40 * u
	var tip_r := Rect2(size.x * 0.5 - tw * 0.5 - 16 * u, size.y - 52 * u, tw + 16 * u, 30 * u)
	ci.draw_rect(tip_r, Color(0.02, 0.04, 0.1, 0.75 * ta))
	ci.draw_rect(tip_r, Color(1.0, 0.8, 0.3, 0.35 * ta), false, 1.0)
	var bulb := tip_r.position + Vector2(16 * u, 15 * u)
	Prim.disc(ci, bulb, 7.0 * u, Color(1.0, 0.85, 0.3, 0.25 * ta))
	Prim.disc(ci, bulb, 4.5 * u, Color(1.0, 0.9, 0.45, ta))
	ci.draw_rect(Rect2(bulb + Vector2(-2.5, 4) * u, Vector2(5, 3) * u), Color(0.7, 0.72, 0.75, ta))
	game.ctext(ci, Vector2(size.x * 0.5 + 8 * u, size.y - 32 * u), tip, int(15 * u), Color(1.0, 0.93, 0.7, ta))
	game.text(ci, Vector2(size.x - 70 * u, size.y - 12 * u), GAME_VERSION, int(12 * u), Color(1, 1, 1, 0.35))
	game.text(ci, Vector2(14 * u, size.y - 12 * u), "Up/Down to pick, Enter to choose", int(12 * u), Color(1, 1, 1, 0.35))


## Corner brackets around a box (the "sci-fi frame" look).
func menu_brackets(ci: CanvasItem, r: Rect2, u: float, col: Color) -> void:
	var c := 18.0 * u
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var sx := 1.0 if is_equal_approx(corner.x, r.position.x) else -1.0
		var sy := 1.0 if is_equal_approx(corner.y, r.position.y) else -1.0
		ci.draw_line(corner, corner + Vector2(c * sx, 0), col, 3.0 * u)
		ci.draw_line(corner, corner + Vector2(0, c * sy), col, 3.0 * u)
		Prim.disc(ci, corner + Vector2(5 * sx, 5 * sy) * u, 1.8 * u, col)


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
	var scan := r.position.y + fposmod(game.t * 0.2, 1.0) * r.size.y
	ci.draw_line(Vector2(r.position.x, scan), Vector2(r.end.x, scan), Color(0.6, 0.85, 1.0, 0.08 * fade), 3.0 * u)
	ci.draw_rect(r, Color(0.5, 0.7, 1.0, 0.3 * fade), false, 2.0)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), Color(1.0, 0.75, 0.2, 0.8 * fade))
	menu_brackets(ci, r.grow(6 * u), u, Color(1.0, 0.75, 0.3, 0.9 * fade))
	# a small animated planet badge next to the page title
	var badge := r.position + Vector2(r.size.x - 170 * u, 37 * u)
	draw_menu_ball(ci, badge, 11 * u, game.COLORS[game.my_pick], Vector2(0.7, -0.7), [game.my_look[0], 0, 0])
	ci.draw_arc(badge, 18 * u, game.t, game.t + 4.5, 20, Color(1.0, 0.8, 0.4, 0.6 * fade), 1.5 * u, true)
	game.text(ci, r.position + Vector2(28 * u, 46 * u), title, int(30 * u), Color(1.0, 0.85, 0.35, fade))
	if game.tut_done or menu_page != "how":
		menu_back_button(ci, Rect2(r.end.x - 140 * u, r.position.y + 18 * u, 120 * u, 40 * u), u, fade)
	else:   # a new player has to finish the tutorial first
		game.text(ci, Vector2(r.end.x - 134 * u, r.position.y + 44 * u), "Page %d of 4" % (how_page + 1), int(17 * u), Color(1.0, 0.85, 0.35, fade))
	# a thin glowing line under the page title
	var tw := game.font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(30 * u)).x
	var ly := r.position.y + 56 * u
	ci.draw_line(Vector2(r.position.x + 28 * u, ly), Vector2(r.position.x + 28 * u + tw, ly), Color(1.0, 0.75, 0.2, 0.6 * fade), 2.0 * u)
	var lx := r.position.x + 28 * u + fposmod(game.t * 0.6, 1.0) * tw
	Art.glow(ci, Vector2(lx, ly), 3.0 * u, Color(1.0, 0.85, 0.4, 0.8 * fade))
	return r


func menu_back_button(ci: CanvasItem, r: Rect2, u: float, fade: float) -> void:
	var hov := r.has_point(game.mouse)
	var col := Color("90a4ae") if not hov else Color("ffca28")
	ci.draw_rect(Rect2(r.position + Vector2(2, 3) * u, r.size), Color(0, 0, 0, 0.4 * fade))
	ci.draw_rect(r, Color(0.08, 0.1, 0.16, 0.95 * fade) if not hov else Color(0.2, 0.16, 0.06, 0.95 * fade))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.45)), Color(1, 1, 1, 0.05 * fade))
	ci.draw_rect(r, Color(col, 0.8 * fade), false, 1.5 * u)
	var ax := r.position.x + 20 * u - (sin(game.t * 6.0) * 3.0 * u if hov else 0.0)
	var ay := r.get_center().y
	Prim.fill(ci, PackedVector2Array([Vector2(ax, ay), Vector2(ax + 9 * u, ay - 7 * u), Vector2(ax + 9 * u, ay + 7 * u)]), Color(col, fade))
	ci.draw_rect(Rect2(ax + 8 * u, ay - 2.5 * u, 8 * u, 5 * u), Color(col, fade))
	game.text(ci, Vector2(r.position.x + 38 * u, ay + 6 * u), "BACK", int(16 * u), Color(1, 1, 1, fade))
	game.text(ci, Vector2(r.end.x - 34 * u, ay + 5 * u), "Esc", int(11 * u), Color(1, 1, 1, 0.45 * fade))
	game.ui_buttons.append({"r": r, "id": "m_back", "arg": null, "on": true})


## A rounded pill shape (for switches and badges).
func pill(ci: CanvasItem, r: Rect2, col: Color) -> void:
	var rad := r.size.y * 0.5
	ci.draw_rect(Rect2(r.position + Vector2(rad, 0), Vector2(r.size.x - rad * 2.0, r.size.y)), col)
	Prim.disc(ci, r.position + Vector2(rad, rad), rad, col)
	Prim.disc(ci, Vector2(r.end.x - rad, r.position.y + rad), rad, col)


func draw_menu_play(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "PRACTICE MATCH")
	var x := r.position.x + 30 * u
	var y := r.position.y + 100 * u
	var lab := Color(1, 1, 1, 0.9 * fade)
	var dim := Color(0.8, 0.86, 1.0, 0.6 * fade)
	# your planet
	play_label(ci, Vector2(x, y), "Your planet", "planet", u, lab)
	for i in game.NAMES.size():
		var c := Vector2(x + 20 * u + i * 52 * u, y + 34 * u)
		var br := Rect2(c - Vector2(22, 22) * u, Vector2(44, 44) * u)
		var hov := br.has_point(game.mouse)
		if i == game.my_pick:
			Art.glow(ci, c, 18 * u, Color(game.COLORS[i], 0.35 * fade))
			for k in 8:
				var a0 := game.t * 0.8 + k * TAU / 8.0
				ci.draw_arc(c, 24 * u, a0, a0 + 0.45, 6, Color(1, 1, 1, fade), 3.0 * u, true)
		elif hov:
			ci.draw_arc(c, 23 * u, 0, TAU, 28, Color(1, 1, 1, 0.4 * fade), 2.0 * u, true)
		draw_menu_ball(ci, c + Vector2(0, -3 * u if hov else 0.0), 16 * u, game.COLORS[i], Vector2(0.7, -0.7))
		if hov and i != game.my_pick:
			game.ctext(ci, c + Vector2(0, 40 * u), game.NAMES[i], int(12 * u), Color(game.COLORS[i].lightened(0.3), fade))
		game.ui_buttons.append({"r": br, "id": "m_pick", "arg": i, "on": true})
	y += 110 * u
	play_label(ci, Vector2(x, y), "Players", "players", u, lab)
	game.button(ci, Rect2(x + 170 * u, y - 26 * u, 40 * u, 36 * u), "-", "players-", null, game.n_players > game.MIN_PLAYERS, Color("5c6bc0"), int(22 * u))
	game.ctext(ci, Vector2(x + 240 * u, y), str(game.n_players), int(26 * u), Color(1.0, 0.88, 0.5, fade))
	game.button(ci, Rect2(x + 270 * u, y - 26 * u, 40 * u, 36 * u), "+", "players+", null, game.n_players < game.MAX_PLAYERS, Color("5c6bc0"), int(22 * u))
	game.text(ci, Vector2(x + 325 * u, y - 8 * u), "you + %d bot%s" % [game.n_players - 1, "" if game.n_players == 2 else "s"], int(13 * u), dim)
	for i in game.n_players:
		var bc: Color = game.COLORS[game.my_pick] if i == 0 else game.COLORS[(game.my_pick + i) % game.COLORS.size()]
		draw_menu_ball(ci, Vector2(x + 332 * u + i * 17 * u, y + 6 * u), 6 * u, bc, Vector2(0.7, -0.7))
	y += 54 * u
	play_label(ci, Vector2(x, y), "Match length", "time", u, lab)
	for i in game.MATCH_LENGTHS.size():
		game.button(ci, Rect2(x + 170 * u + i * 92 * u, y - 26 * u, 84 * u, 36 * u), "%d min" % game.MATCH_LENGTHS[i], "len", i, true,
			Color("ffb300") if i == game.len_idx else Color("5c6bc0"), int(16 * u))
	y += 54 * u
	play_label(ci, Vector2(x, y), "Bots", "bot", u, lab)
	var dcol := [Color("66bb6a"), Color("ffb300"), Color("ef5350")]
	for i in game.DIFFS.size():
		game.button(ci, Rect2(x + 170 * u + i * 92 * u, y - 26 * u, 84 * u, 36 * u), game.DIFFS[i], "m_diff", i, true,
			dcol[i] if i == game.difficulty else Color("5c6bc0"), int(16 * u))
	y += 30 * u
	var ddesc := ["Bots stay small, hit softly and leave you alone at first.", "Bots grow at a fair pace and attack later on.", "Bots grow fast, hit hard and attack early."]
	game.text(ci, Vector2(x + 170 * u, y), ddesc[game.difficulty], int(13 * u), dim)
	y += 44 * u
	var rules := ["Last planet standing wins. When time is up, the rings break apart!",
		"Every player gets an orbit lane. W / S moves you to the next lane.",
		"Start by clicking rocks near your planet, then click your planet to grind the ore."]
	var ricons := ["best", "lanes", "rock"]
	for i in rules.size():
		play_icon(ci, ricons[i], Vector2(x + 8 * u, y - 5 * u), u * 0.7, Color(1.0, 0.8, 0.3, 0.9 * fade))
		game.text(ci, Vector2(x + 24 * u, y), rules[i], int(14 * u), Color(0.8, 0.86, 1.0, 0.8 * fade))
		y += 24 * u
	# preview on the right: your planet and the lanes
	var pc := Vector2(r.end.x - 200 * u, r.position.y + 230 * u)
	for i in game.n_players:
		var orr := (60.0 + i * 15.0) * u
		ci.draw_arc(pc, orr, 0, TAU, 48, Color(1, 1, 1, 0.08 * fade), 1.0, true)
		var a := game.t * 0.25 / (1.0 + i * 0.3) + i * 2.4
		var col: Color = game.COLORS[game.my_pick] if i == 0 else game.COLORS[(game.my_pick + i) % game.COLORS.size()]
		var pp := pc + Vector2.from_angle(a) * orr
		draw_menu_ball(ci, pp, (6.5 if i == 0 else 4.5) * u, col, (pc - pp).normalized())
		if i == 0:
			ci.draw_arc(pp, 11.0 * u, 0, TAU, 16, Color(1, 1, 1, 0.7 * fade), 1.5, true)
			game.text(ci, pp + Vector2(12, -8) * u, "YOU", int(11 * u), Color(1, 1, 1, 0.85 * fade))
	for k in 16:
		var ra := k * TAU / 16.0 + game.t * 0.15
		var rl := (44.0 + 8.0 * sin(game.t * 1.7 + k * 2.3)) * u
		Prim.fill(ci, PackedVector2Array([pc + Vector2.from_angle(ra - 0.09) * 26 * u, pc + Vector2.from_angle(ra) * rl, pc + Vector2.from_angle(ra + 0.09) * 26 * u]), Color(1.0, 0.7, 0.25, 0.22 * fade))
	Art.glow(ci, pc, 30 * u, Color(1.0, 0.55, 0.1, 0.5 * fade))
	Prim.disc(ci, pc, 30 * u, Color("f57c00"))
	Prim.disc(ci, pc + Vector2(-2, -2) * u, 26 * u, Color("fb8c00"))
	for k in 10:
		var cp := pc + Vector2.from_angle(k * 2.4 + game.t * 0.2) * (6.0 + fposmod(k * 7.3, 17.0)) * u
		Prim.disc(ci, cp, (2.5 + fposmod(k * 3.1, 3.0)) * u, Color(1.0, 0.85, 0.45, 0.35 + 0.2 * sin(game.t * 2.0 + k)))
	Prim.disc(ci, pc + Vector2(-8, -8) * u, 8 * u, Color(1.0, 0.95, 0.75, 0.35))
	game.ctext(ci, pc + Vector2(0, 170 * u), game.NAMES[game.my_pick], int(26 * u), Color(game.COLORS[game.my_pick], fade))
	game.ctext(ci, pc + Vector2(0, 194 * u), "%d orbit lanes" % game.n_players, int(13 * u), dim)
	# start
	var sb := Rect2(r.end.x - 300 * u, r.end.y - 84 * u, 270 * u, 60 * u)
	menu_button(ci, sb, "START MATCH", "Enter", "play", false, Color("66bb6a"), u, fade)


## A row label on the New Match page, with a small icon in front.
func play_label(ci: CanvasItem, p: Vector2, label: String, icon: String, u: float, col: Color) -> void:
	play_icon(ci, icon, p + Vector2(10 * u, -7 * u), u * 0.8, Color(1.0, 0.8, 0.35, col.a))
	game.text(ci, p + Vector2(26 * u, 0), label, int(19 * u), col)


func play_icon(ci: CanvasItem, icon: String, c: Vector2, u: float, col: Color) -> void:
	match icon:
		"planet":
			Prim.disc(ci, c, 8 * u, col)
			ci.draw_arc(c, 12 * u, -0.4, PI - 0.4, 12, col, 1.5 * u)
		"players":
			Prim.disc(ci, c + Vector2(-5, -3) * u, 4 * u, col)
			Prim.disc(ci, c + Vector2(5, -3) * u, 4 * u, col)
			ci.draw_rect(Rect2(c + Vector2(-10, 2) * u, Vector2(9, 7) * u), col)
			ci.draw_rect(Rect2(c + Vector2(1, 2) * u, Vector2(9, 7) * u), col)
		"bot":
			var dc: Color = [Color("66bb6a"), Color("ffb300"), Color("ef5350")][game.difficulty]
			ci.draw_rect(Rect2(c - Vector2(9, 7) * u, Vector2(18, 14) * u), dc)
			ci.draw_line(c + Vector2(0, -7) * u, c + Vector2(0, -12) * u, dc, 1.5 * u)
			Prim.disc(ci, c + Vector2(0, -12) * u, 2 * u, dc)
			Prim.disc(ci, c + Vector2(-4, -1) * u, 2 * u, Color(0, 0, 0, 0.8))
			Prim.disc(ci, c + Vector2(4, -1) * u, 2 * u, Color(0, 0, 0, 0.8))
			if game.difficulty == 2:
				ci.draw_line(c + Vector2(-7, -5) * u, c + Vector2(-2, -3) * u, Color(0, 0, 0, 0.8), 1.5 * u)
				ci.draw_line(c + Vector2(7, -5) * u, c + Vector2(2, -3) * u, Color(0, 0, 0, 0.8), 1.5 * u)
			ci.draw_line(c + Vector2(-4, 4) * u, c + Vector2(4, 4) * u, Color(0, 0, 0, 0.8), 1.5 * u)
		"lanes":
			for k in 3:
				ci.draw_arc(c + Vector2(-10, 8) * u, (6 + k * 5) * u, -PI * 0.5, 0, 8, col, 1.5 * u)
		"rock":
			Prim.fill(ci, PackedVector2Array([c + Vector2(-8, 3) * u, c + Vector2(-4, -6) * u, c + Vector2(5, -7) * u, c + Vector2(9, 1) * u, c + Vector2(3, 8) * u, c + Vector2(-5, 7) * u]), col)
		_:
			record_icon(ci, icon, c, u, col)


func draw_menu_how(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "HOW TO PLAY" if game.tut_done else "WELCOME! HERE IS HOW TO PLAY")
	var tabs := ["Getting started", "Workers & shop", "Fighting", "Satellites"]
	for i in tabs.size():
		game.button(ci, Rect2(r.position.x + 28 * u + i * 150 * u, r.position.y + 72 * u, 142 * u, 34 * u), tabs[i], "m_howtab", i, game.tut_done or i <= how_seen,
			Color("ffb300") if i == how_page else Color("455a64"), int(14 * u))
	var art := Rect2(r.position.x + 30 * u, r.position.y + 130 * u, 330 * u, 330 * u)
	ci.draw_rect(art, Color(0.01, 0.02, 0.05, fade))
	for i in 46:
		var sp := art.position + Vector2(fposmod(i * 0.371 + game.t * 0.004 * (1 + i % 3), 1.0), fposmod(i * 0.619, 1.0)) * art.size
		var tw := 0.4 + 0.6 * absf(sin(game.t * (0.5 + fposmod(i * 0.13, 1.0)) + i))
		ci.draw_rect(Rect2(sp, Vector2(1.5, 1.5) * u), Color(0.85, 0.9, 1.0, 0.5 * tw * fade))
	ci.draw_rect(art, Color(0.5, 0.7, 1.0, 0.25 * fade), false, 1.5)
	menu_brackets(ci, art.grow(4 * u), u, Color(1.0, 0.75, 0.3, 0.7 * fade))
	how_rect = art
	how_fade = fade
	how_drawn_at = game.t
	var x := art.end.x + 30 * u
	var y := art.position.y + 20 * u
	var lines: Array = []
	match how_page:
		0:
			lines = ["You start with a small planet, two farmers and a little energy.",
				"",
				"1.  Click the floating rocks near your planet (inside the dashed",
				"     circle). Three clicks break off a chunk, and it flies home.",
				"2.  Click your planet. Four clicks grind one ore into energy.",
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
				"Farmer: grows food on a Farm. Workers with no food slow down and die.",
				"Engineer: faster cannons and cheaper repairs. Needs a Workshop.",
				"Explorer: searches satellites for loot. Needs a Scout Pad.",
				"",
				"Buildings make room for more workers. Defense gives you cannons",
				"and shields. Upgrades make your ships, armor and lasers better."]
		2:
			lines = ["Planets in range can shoot each other. Buy barrels to reach farther.",
				"",
				"Click a planet (or press %s) to target it. Press %s to fire." % [game.key_name("target"), game.key_name("fire")],
				"Every hit dents and cracks the planet, and can wreck buildings.",
				"Repair with %s, but not while you are under fire." % game.key_name("repair"),
				"",
				"Move to another orbit lane with %s (out) or %s (in) to chase" % [game.key_name("lane_out"), game.key_name("lane_in")],
				"or escape. A lane change costs energy and snaps you onto the lane.",
				"Hold %s or %s for 2 seconds to boost left or right along your lane." % [game.key_name("boost_left"), game.key_name("boost_right")],
				"",
				"Destroy a planet to take half of its loot."]
		3:
			lines = ["Broken satellites are full of materials and rare tech.",
				"",
				"Hire an Explorer in the SHOP. There is room for 2 on each Scout Pad.",
				"Click a satellite, or a small dot on the round map, to look at it.",
				"Explorers can fly to any satellite, however far away it is.",
				"",
				"Every satellite is Easy, Medium or Hard. Its tag shows which:",
				"Easy: quick, a little loot.  Medium: longer, more loot.",
				"Hard: the longest, the best loot, and usually rare tech.",
				"",
				"Each satellite can only be searched once, so get there first!"]
	for ln in lines:
		game.text(ci, Vector2(x, y), ln, int(16 * u), Color(0.88, 0.92, 1.0, 0.92 * fade))
		y += 28 * u
	var last := how_page == tabs.size() - 1
	game.button(ci, Rect2(r.end.x - 250 * u, r.end.y - 62 * u, 100 * u, 38 * u), "< Prev", "m_howprev", null, how_page > 0, Color("5c6bc0"), int(15 * u))
	game.button(ci, Rect2(r.end.x - 140 * u, r.end.y - 62 * u, 110 * u, 38 * u), "Let's play!" if last and not game.tut_done else "Next >", "m_hownext", null, not last or not game.tut_done, Color("43a047") if last and not game.tut_done else Color("5c6bc0"), int(15 * u))
	for i in tabs.size():
		Prim.disc(ci, Vector2(r.position.x + r.size.x * 0.5 + (i - (tabs.size() - 1) * 0.5) * 20 * u, r.end.y - 43 * u), 5 * u, Color(1, 1, 1, (0.9 if i == how_page else 0.25) * fade))


## Each how-to-play page has a short looping clip made from the real game art: a cursor shows
## what to click, things react like they do in the game, and a caption explains each step.
## It is framed like a video player (captions, a play bar and a clock).
const HOW_LEN := 10.0
var how_rocks: Dictionary = {}


## The game rock behind menu asteroid i (made once, the same way the game makes its rocks).
var mn_rock_objs: Dictionary = {}


func menu_rock(i: int) -> Rock:
	if mn_rock_objs.has(i):
		return mn_rock_objs[i]
	var kinds := ["stone", "iron", "ice", "gold"]
	var cols := [Color("6d5f55"), Color("7b6b5e"), Color("8fa3b8"), Color("9e8a50")]
	var kind: String = kinds[maxi(0, cols.find(mn_rocks[i]["col"]))]
	var rk := how_rock("menu%d" % i, kind, 20.0, 1000 + i * 17)
	mn_rock_objs[i] = rk
	return rk


## Smooth 0..1 between two times.
func hw(x: float, a: float, b: float) -> float:
	return smoothstep(a, b, x)


## A rock for the clips, made the same way as in the game (so it gets the same close-up look).
func how_rock(key: String, kind: String, rad: float, seed_v: int) -> Rock:
	if how_rocks.has(key):
		return how_rocks[key]
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var rk := Rock.new()
	rk.kind = kind
	for kd in game.ROCK_KINDS:
		if kd["name"] == kind:
			rk.color = kd["color"]
	rk.r = rad
	rk.max_chunks = 3
	rk.chunks = 3
	var n := r.randi_range(9, 12)
	for i in n:
		rk.pts.append(Vector2.from_angle(i * TAU / n) * r.randf_range(0.74, 1.0))
	for i in 3:
		var c := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.1, 0.45)
		rk.craters.append(Vector3(c.x, c.y, r.randf_range(0.12, 0.2)))
	if kind != "stone":
		for i in 3:
			var v0 := Vector2.from_angle(r.randf() * TAU) * r.randf_range(0.2, 0.6)
			rk.veins.append([v0, v0 + Vector2.from_angle(r.randf() * TAU) * 0.4])
	how_rocks[key] = rk
	return rk


## A rock at a spot in the clip. The light comes from the top left of the clip.
func how_draw_rock(ci: CanvasItem, rk: Rock, p: Vector2, rad: float, rot: float, flash: float) -> void:
	rk.r = rad
	rk.rot = rot
	rk.hit_flash = flash
	rk.pos = p
	# in the clip the sun is up in the top-left corner
	game.rock_light = Vector2(-0.6, -0.8)
	game.draw_rock(ci, rk)
	game.rock_light = Vector2.ZERO
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A building standing on the ground at p, leaning with the ground.
func how_building(ci: CanvasItem, kind: String, p: Vector2, ang: float, sc: float, busy: float, grow := 0.8, home := 1) -> void:
	var dummy := {"anim": game.t, "busy": busy, "door": 0.5 + 0.5 * sin(game.t * 0.7), "aim": -0.4, "recoil": 0.0, "cd": 0.0, "grow": grow, "slot": 0, "home": home}
	game.cur_dark = 0.0
	ci.draw_set_transform(p, ang, Vector2(sc, sc))
	game.draw_building_shape(ci, kind, dummy, game.COLORS[game.my_pick])
	game.building_extras(ci, kind, dummy, game.COLORS[game.my_pick])
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A round picture of a worker, like in the shop.
func how_portrait(ci: CanvasItem, role: String, c: Vector2, sc: float) -> void:
	Prim.disc(ci, c, 23 * sc, Color(0.05, 0.07, 0.13, 0.95))
	ci.draw_arc(c, 23 * sc, 0, TAU, 32, game.ROLE_SUIT[role], 2.0 * sc, true)
	Art.draw_alien(ci, Transform2D(0.0, Vector2(2.3, 2.3) * sc, 0.0, c + Vector2(0, 17) * sc), role, game.COLORS[game.my_pick].lerp(Color("aed581"), 0.4),
		game.t * 1.3, false, fposmod(game.t + c.x * 0.01, 3.2) < 0.12, 0.0, false, 1.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A keyboard key cap; it sinks and lights up while pressed.
func how_key(ci: CanvasItem, c: Vector2, label: String, down: bool, s: float) -> void:
	var r := Rect2(c - Vector2(13, 13) * s, Vector2(26, 26) * s)
	ci.draw_rect(Rect2(r.position + Vector2(0, 3) * s, r.size), Color(0.05, 0.06, 0.08))
	if down:
		r.position.y += 2.0 * s
	ci.draw_rect(r, Color("ffca28") if down else Color("cfd8dc"))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * s)), Color(1, 1, 1, 0.5))
	ci.draw_rect(r, Color(0, 0, 0, 0.5), false, 1.0)
	game.ctext(ci, r.get_center() + Vector2(0, 5) * s, label, int(13 * s), Color(0.1, 0.1, 0.12))


## A little number that floats up and fades, like "+12".
func how_pop(ci: CanvasItem, p: Vector2, txt: String, age: float, col: Color, s: float) -> void:
	if age < 0.0 or age > 1.2:
		return
	var a := 1.0 - age / 1.2
	game.ctext(ci, p + Vector2(0, -age * 30.0) * s + Vector2(1, 1) * s, txt, int(15 * s), Color(0, 0, 0, a * 0.7))
	game.ctext(ci, p + Vector2(0, -age * 30.0) * s, txt, int(15 * s), Color(col, a))


## A spray of sparks at p, 'age' seconds after a hit.
func how_sparks(ci: CanvasItem, p: Vector2, age: float, s: float, col := Color(1.0, 0.85, 0.4)) -> void:
	if age < 0.0 or age > 0.45:
		return
	var f := age / 0.45
	for k in 9:
		var d := Vector2.from_angle(k * 2.4 + p.x)
		var a0 := p + d * (4.0 + f * 26.0 * (0.6 + 0.4 * fposmod(k * 0.37, 1.0))) * s
		ci.draw_line(a0, a0 - d * 7.0 * s * (1.0 - f), Color(col, 1.0 - f), 2.0 * s)
	Prim.disc(ci, p, (10.0 - 8.0 * f) * s, Color(1, 1, 0.9, 0.7 * (1.0 - f)))


## The planet surface across the bottom of the clip (a big curved horizon), kept inside the frame.
func how_ground(ci: CanvasItem, a: Rect2, c: Vector2, r: float, col: Color) -> void:
	var box := PackedVector2Array([a.position, Vector2(a.end.x, a.position.y), a.end, Vector2(a.position.x, a.end.y)])
	var bands := [[1.0, col.darkened(0.15)], [0.985, col], [0.95, col.darkened(0.1)], [0.9, col.darkened(0.22)]]
	for bd in bands:
		for part in Geometry2D.intersect_polygons(menu_circle(c, r * float(bd[0]), 96), box):
			Prim.fill(ci, part, bd[1])
	# glow of air along the horizon and pebbles on the ground
	var half := asin(clampf((a.size.x * 0.5 - 4.0) / (r * 1.03), 0.0, 1.0))
	var mid := (Vector2(a.get_center().x, a.position.y) - c).angle()
	ci.draw_arc(c, r * 1.01, mid - half, mid + half, 40, Color(0.6, 0.85, 1.0, 0.35), 3.0, true)
	ci.draw_arc(c, r * 1.03, mid - half, mid + half, 40, Color(0.6, 0.85, 1.0, 0.12), 5.0, true)
	for k in 14:
		var ang := -PI * 0.5 + (k - 7) * 0.075 + 0.02 * sin(k * 3.0)
		var pp := c + Vector2.from_angle(ang) * r * (0.955 - 0.03 * fposmod(k * 0.61, 1.0))
		if a.has_point(pp):
			Prim.disc(ci, pp, (2.0 + fposmod(k * 0.43, 1.0) * 3.0) * a.size.x / 330.0, col.darkened(0.35))


## Video frame: a caption bar along the bottom, a play bar with a clock, and a "TUTORIAL" tag.
func how_frame(ci: CanvasItem, a: Rect2, s: float, vt: float, cap: String, step: int, steps: int) -> void:
	var cb := Rect2(a.position.x, a.end.y - 54 * s, a.size.x, 40 * s)
	ci.draw_rect(cb, Color(0.0, 0.0, 0.02, 0.78))
	ci.draw_rect(Rect2(cb.position, Vector2(4 * s, cb.size.y)), Color("ffb300"))
	game.text(ci, cb.position + Vector2(12, 15) * s, "STEP %d / %d" % [step, steps], int(10 * s), Color(1.0, 0.8, 0.35, 0.9))
	game.text(ci, cb.position + Vector2(12, 32) * s, cap, int(13 * s), Color(1, 1, 1, 0.95))
	var pb := Rect2(a.position.x, a.end.y - 14 * s, a.size.x, 14 * s)
	ci.draw_rect(pb, Color(0.02, 0.03, 0.06))
	Prim.fill(ci, PackedVector2Array([pb.position + Vector2(7, 3) * s, pb.position + Vector2(14, 7) * s, pb.position + Vector2(7, 11) * s]), Color(1, 1, 1, 0.85))
	var bar := Rect2(pb.position.x + 22 * s, pb.position.y + 5.5 * s, pb.size.x - 92 * s, 3 * s)
	ci.draw_rect(bar, Color(1, 1, 1, 0.2))
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * vt / HOW_LEN, bar.size.y)), Color("ef5350"))
	Prim.disc(ci, bar.position + Vector2(bar.size.x * vt / HOW_LEN, bar.size.y * 0.5), 4.5 * s, Color.WHITE)
	game.text(ci, Vector2(bar.end.x + 8 * s, pb.position.y + 11 * s), "0:%02d / 0:%02d" % [int(vt), int(HOW_LEN)], int(10 * s), Color(1, 1, 1, 0.7))
	var tg := Rect2(a.end.x - 84 * s, a.position.y + 8 * s, 76 * s, 18 * s)
	ci.draw_rect(tg, Color(0, 0, 0, 0.55))
	Prim.disc(ci, tg.position + Vector2(9, 9) * s, 3.5 * s, Color(1.0, 0.25, 0.2, 0.5 + 0.5 * sin(game.t * 4.0)))
	game.text(ci, tg.position + Vector2(17, 13) * s, "TUTORIAL", int(10 * s), Color(1, 1, 1, 0.85))


## Which caption is showing at time vt: beats is [[start time, caption], ...].
func how_beat(vt: float, beats: Array) -> int:
	var k := 0
	for i in beats.size():
		if vt >= float(beats[i][0]):
			k = i
	return k


## The clip is drawn in its own window above the menu page (made in main.gd with how_fx_setup), so it
## can use the same shader-painted planets as the main menu: land, seas, clouds, night lights,
## atmosphere, and scorched, lava-cracked ground when hit. The window cuts off anything that sticks out.
var how_clip: Control = null        # cuts the picture to the video frame
var how_space: Node2D = null        # moves screen positions into the window
var how_globes: Array = []          # shader planets for the clips
var how_rect := Rect2()
var how_fade := 1.0
var how_drawn_at := -1.0
var how_used := 0


## A shader planet in the clip. kind is "you", "rival" or "ground"; damage 0..1 scorches and cracks it.
func how_globe(c: Vector2, r: float, light: Vector2, kind: String, damage := 0.0, flash := 0.0) -> void:
	if how_used >= how_globes.size():
		return
	var n: Node2D = how_globes[how_used]
	how_used += 1
	var col: Color = Color("ef5350") if kind == "rival" else game.COLORS[game.my_pick]
	if n.get_meta("col", Color.BLACK) != col or n.get_meta("kind", "") != kind or (kind == "you" and n.get_meta("surface", 0) != game.my_look[0]):
		menu_globe_colors(n, col)
		n.set_meta("kind", kind)
		if kind == "you":
			menu_globe_colors(n, col, int(game.my_look[0]))
		for ch in n.get_children():
			var m: ShaderMaterial = (ch as Polygon2D).material
			m.set_shader_parameter("seed", 41.0 if kind == "rival" else 3.0)
	for ch in n.get_children():
		var m: ShaderMaterial = (ch as Polygon2D).material
		m.set_shader_parameter("damage", damage)
		m.set_shader_parameter("halo_r", 1.12 if kind == "ground" else 1.35)
	place_menu_globe(n, c, r, light, flash)


## Draws the clip in its window (called by the "how" view every time the menu is drawn).
func draw_how_front(ci: CanvasItem) -> void:
	how_used = 0
	var showing := game.state == "menu" and menu_page == "how" and how_drawn_at >= game.t - 0.5
	if how_clip != null:
		how_clip.visible = showing
	if not showing:
		return
	how_clip.position = how_rect.position
	how_clip.size = how_rect.size
	how_clip.modulate = Color(1, 1, 1, how_fade)
	how_space.position = -how_rect.position
	draw_how_art(ci, how_rect, how_rect.size.x / 330.0)
	for i in range(how_used, how_globes.size()):
		(how_globes[i] as Node2D).visible = false


func draw_how_art(ci: CanvasItem, a: Rect2, u: float) -> void:
	var s := a.size.x / 330.0
	var vt := fmod(game.t, HOW_LEN)
	var o := a.position
	match how_page:
		0:
			how_clip_start(ci, a, s, vt, o)
		1:
			how_clip_workers(ci, a, s, vt, o)
		2:
			how_clip_fight(ci, a, s, vt, o)
		3:
			how_clip_satellite(ci, a, s, vt, o)


# ---- page 1: mine a rock, grind the ore, open the shop ----
func how_clip_start(ci: CanvasItem, a: Rect2, s: float, vt: float, o: Vector2) -> void:
	var beats := [[0.0, "Click a floating rock near your planet."], [3.0, "Three clicks break off a chunk of ore."],
		[4.4, "Click your planet to grind the ore."], [7.4, "Each ore turns into energy!"], [8.2, "Now open the SHOP and hire workers."]]
	var pc: Vector2 = o + Vector2(92, 250) * s
	var pr := 78.0 * s
	ci.draw_arc(pc, 205 * s, -1.25, -0.25, 40, Color(0.5, 1.0, 0.6, 0.18), 1.5, true)
	for k in 16:   # the dashed "reach" circle
		var a0 := -1.25 + k * 0.0625
		ci.draw_arc(pc, 205 * s, a0, a0 + 0.035, 3, Color(0.6, 1.0, 0.7, 0.55), 2.0, true)
	how_globe(pc, pr, Vector2(1, -0.6).normalized(), "you")
	var mill_a := -0.75
	var mill_p := pc + Vector2.from_angle(mill_a) * (pr - 2 * s)
	var grinding := vt > 5.0 and vt < 7.4
	how_building(ci, "farm", pc + Vector2.from_angle(-1.75) * (pr - 2 * s), -1.75 + PI / 2.0, 0.75 * s, 1.0)
	how_building(ci, "mill", mill_p, mill_a + PI / 2.0, 0.85 * s, 1.0 if grinding else 0.0)
	# the rock: shrinks when the chunk breaks off
	var rk := how_rock("start", "iron", 36, 77)
	var rp := o + Vector2(236, 92) * s + Vector2(sin(game.t * 0.7), cos(game.t * 0.5)) * 3.0 * s
	var clicks := [1.4, 2.0, 2.6]
	var flash := 0.0
	for ck in clicks:
		if vt > ck and vt < ck + 0.25:
			flash = 1.0 - (vt - ck) / 0.25
	var broke := vt > 3.0
	rk.chunks = 2 if broke else 3
	how_draw_rock(ci, rk, rp, 36 * s, game.t * 0.25, flash)
	for i in clicks.size():
		how_sparks(ci, rp + Vector2(-8, 10) * s, vt - float(clicks[i]), s)
		if i == clicks.size() - 1 or vt < float(clicks[i + 1]):
			how_pop(ci, rp + Vector2(0, -40) * s, "%d / 3" % (i + 1), vt - float(clicks[i]), Color("ffe082"), s)
	if vt < 3.0:   # cracks grow with each click
		var nc := 0
		for ck in clicks:
			if vt > ck:
				nc += 1
		for k in nc:
			var c0 := rp + Vector2.from_angle(0.8 + k * 1.9) * 6 * s
			ci.draw_polyline(PackedVector2Array([c0, c0 + Vector2.from_angle(0.8 + k * 1.9) * 12 * s + Vector2(3, -2) * s, c0 + Vector2.from_angle(0.6 + k * 1.9) * 24 * s]), Color(0.05, 0.02, 0.0, 0.85), 2.0 * s)
	# the chunk flies home along a curve and drops into the mill
	var fly := hw(vt, 3.0, 4.4)
	if fly > 0.0 and fly < 1.0:
		var mid := (rp + mill_p) * 0.5 + Vector2(30, -40) * s
		var q := rp.lerp(mid, fly).lerp(mid.lerp(mill_p + Vector2(0, -20) * s, fly), fly)
		var ck := how_rock("chunk", "iron", 12, 5)
		how_draw_rock(ci, ck, q, 12 * s, game.t * 4.0, 0.0)
		for k in 5:
			Prim.disc(ci, q - (mill_p - rp).normalized() * (k + 1) * 6 * s, (4.0 - k * 0.6) * s, Color(1.0, 0.8, 0.5, 0.3 - k * 0.05))
	# ore waiting by the mill
	if vt > 4.4 and vt < 7.4:
		var left := 1.0 - hw(vt, 5.0, 7.4)
		game.ore_icon(ci, mill_p + Vector2(-34, -8) * s, (0.6 + 0.6 * left) * s)
	var mclicks := [5.2, 5.75, 6.3, 6.85]
	for i in mclicks.size():
		how_sparks(ci, mill_p + Vector2(10, -34) * s, vt - float(mclicks[i]), s, Color(0.7, 0.9, 1.0))
		if i == mclicks.size() - 1 or vt < float(mclicks[i + 1]):
			how_pop(ci, mill_p + Vector2(8, -58) * s, "%d / 4" % (i + 1), vt - float(mclicks[i]), Color("80deea"), s)
	how_pop(ci, mill_p + Vector2(10, -64) * s, "+12 energy", vt - 7.4, Color("ffd54f"), s)
	# energy read-out in the corner
	var en := 31 + (12 if vt > 7.5 else 0)
	var eb := Rect2(o + Vector2(8, 8) * s, Vector2(74, 24) * s)
	ci.draw_rect(eb, Color(0.03, 0.03, 0.02, 0.85))
	ci.draw_rect(eb, Color(1.0, 0.85, 0.3, 0.5 if vt < 7.4 or vt > 8.4 else 1.0), false, 1.0)
	game.bolt(ci, eb.position + Vector2(12, 12) * s, 0.8 * s, Color("ffd54f"))
	game.text(ci, eb.position + Vector2(24, 18) * s, str(en), int(15 * s), Color("ffe082"))
	# the shop button lights up at the end
	var sb := Rect2(o + Vector2(248, 228) * s, Vector2(72, 36) * s)
	var glow_on := vt > 8.2
	ci.draw_rect(sb, Color("ffb300").darkened(0.2 if glow_on else 0.6))
	ci.draw_rect(Rect2(sb.position, Vector2(sb.size.x, 4 * s)), Color(1, 1, 1, 0.3))
	if glow_on:
		ci.draw_rect(sb.grow((2.0 + 2.0 * sin(game.t * 8.0)) * s), Color(1.0, 0.85, 0.3, 0.9), false, 2.0)
	game.ctext(ci, sb.get_center() + Vector2(0, 5) * s, "SHOP", int(15 * s), Color.WHITE)
	# the cursor's path: to the rock, to the planet, to the shop
	var cur := o + Vector2(160, 190) * s
	cur = cur.lerp(rp + Vector2(4, 6) * s, hw(vt, 0.3, 1.2))
	cur = cur.lerp(pc + Vector2(14, -26) * s, hw(vt, 4.2, 5.0))
	cur = cur.lerp(sb.get_center(), hw(vt, 8.4, 9.2))
	var down := false
	for ck in clicks + mclicks + [9.4]:
		if vt > ck - 0.05 and vt < ck + 0.12:
			down = true
	draw_menu_cursor(ci, cur, s, down)
	var b := how_beat(vt, beats)
	how_frame(ci, a, s, vt, beats[b][1], b + 1, beats.size())


# ---- page 2: hire workers; each one does a job ----
func how_clip_workers(ci: CanvasItem, a: Rect2, s: float, vt: float, o: Vector2) -> void:
	var beats := [[0.0, "Buy workers in the SHOP. Here: a Pilot."], [2.6, "Pilots fly ships out to mine rocks."],
		[5.4, "Grinders turn the ore into energy."], [7.6, "Farmers grow food. Every alien eats!"]]
	var gc := o + Vector2(165, 720) * s
	var gr := 520.0 * s
	how_globe(gc, gr, Vector2(-0.4, -1).normalized(), "ground")
	var spot := func(x: float) -> Array:
		var ang := -PI * 0.5 + (x - 165.0) * s / gr
		return [gc + Vector2.from_angle(ang) * gr, ang + PI * 0.5]
	var h: Array = spot.call(62.0)
	var m: Array = spot.call(165.0)
	var f: Array = spot.call(268.0)
	var mining := vt > 2.6 and vt < 5.4
	how_building(ci, "hangar", h[0], h[1], 0.95 * s, 1.0)
	how_building(ci, "mill", m[0], m[1], 0.95 * s, 1.0 if vt > 5.4 else 0.0)
	how_building(ci, "farm", f[0], f[1], 0.95 * s, 1.0, 0.55 + 0.4 * hw(vt, 7.6, 9.6))
	# rock up in the sky that the ship mines
	var rk := how_rock("workers", "ice", 26, 31)
	var rp := o + Vector2(250, 70) * s
	how_draw_rock(ci, rk, rp, 26 * s, game.t * 0.2, 0.0)
	# the pilot gets into the ship and flies off
	var pop := hw(vt, 1.4, 1.9)
	var hp: Vector2 = h[0]
	if vt > 1.4 and vt < 4.6:
		how_portrait(ci, "pilot", hp + Vector2(-6, -66) * s, s * pop)
	var ship_p := hp + Vector2(34, -10) * s
	var ship_a := 0.0
	var thrust := 0.0
	var cargo := 0
	if vt >= 2.6:
		var go := hw(vt, 2.6, 3.8)
		var back := hw(vt, 4.6, 5.6)
		var at_rock := rp + Vector2(-34, 18) * s
		ship_p = ship_p.lerp(at_rock, go).lerp(hp + Vector2(34, -10) * s, back)
		ship_a = lerpf(-0.6, 0.0, back) if back > 0.0 else lerpf(0.0, -0.6, go * 4.0)
		if back > 0.0 and back < 1.0:
			ship_a = PI - 0.5
		thrust = 1.0 if (go > 0.0 and go < 1.0) or (back > 0.0 and back < 1.0) else 0.0
		cargo = 1 if vt > 4.4 else 0
		if go >= 1.0 and back <= 0.0:
			# mining beam and bits of ice
			ci.draw_line(ship_p + Vector2(18, -6) * s, rp + Vector2(-10, 6) * s, Color(0.5, 0.9, 1.0, 0.5 + 0.5 * sin(game.t * 20.0)), 3.0 * s)
			ci.draw_line(ship_p + Vector2(18, -6) * s, rp + Vector2(-10, 6) * s, Color(1, 1, 1, 0.9), 1.0 * s)
			how_sparks(ci, rp + Vector2(-10, 6) * s, fmod(vt, 0.45), s, Color(0.7, 0.95, 1.0))
	Art.draw_ship(ci, Transform2D(ship_a, Vector2(1.1, 1.1) * s, 0.0, ship_p), "miner", game.COLORS[game.my_pick], game.t, thrust, cargo,
		game.COLORS[game.my_pick].lerp(Color("aed581"), 0.4), vt >= 2.5, 1.0, Color("9ad7ee"))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# the grinder hammers at the mill; the farmer waters the crops
	var mp: Vector2 = m[0]
	how_portrait(ci, "grinder", mp + Vector2(0, -92) * s, s)
	if vt > 5.6:
		how_pop(ci, mp + Vector2(0, -60) * s, "+4 energy", fmod(vt - 5.6, 0.9), Color("ffd54f"), s)
	var fp: Vector2 = f[0]
	how_portrait(ci, "farmer", fp + Vector2(0, -66) * s, s)
	if vt > 7.6:
		for k in 6:   # water drops
			var ph := fposmod(game.t * 1.5 + k / 6.0, 1.0)
			Prim.disc(ci, fp + Vector2(-20 + ph * 10, -26 + ph * 22).rotated(float(f[1])) * s, 1.8 * s, Color(0.5, 0.8, 1.0, 1.0 - ph))
	# a ring around whoever the caption is about
	var b := how_beat(vt, beats)
	var focus: Vector2 = [hp + Vector2(20, -20) * s, rp, mp + Vector2(-20, -24) * s, fp + Vector2(-20, -24) * s][b]
	ci.draw_arc(focus, (40.0 + 3.0 * sin(game.t * 6.0)) * s, 0, TAU, 40, Color(1.0, 0.85, 0.3, 0.8), 2.0 * s, true)
	# a little shop card that slides in at the start; the cursor clicks it
	var slide := hw(vt, 0.1, 0.6) * (1.0 - hw(vt, 2.0, 2.4))
	if slide > 0.0:
		var card := Rect2(o + Vector2(330 - 150 * slide, 40) * s, Vector2(140, 74) * s)
		ci.draw_rect(Rect2(card.position + Vector2(3, 4) * s, card.size), Color(0, 0, 0, 0.5))
		ci.draw_rect(card, Color(0.1, 0.12, 0.18))
		ci.draw_rect(Rect2(card.position, Vector2(card.size.x, 3 * s)), Color("ffb300"))
		var bought := vt > 1.3
		ci.draw_rect(card, Color("66bb6a") if bought else Color(1, 1, 1, 0.2), false, 1.5)
		how_portrait(ci, "pilot", card.position + Vector2(27, 40) * s, 0.9 * s)
		game.text(ci, card.position + Vector2(48, 26) * s, "Pilot", int(15 * s), Color.WHITE)
		game.bolt(ci, card.position + Vector2(54, 44) * s, 0.7 * s, Color("ffd54f"))
		game.text(ci, card.position + Vector2(62, 50) * s, "45", int(13 * s), Color("ffe082"))
		var bb := Rect2(card.position + Vector2(92, 46) * s, Vector2(40, 20) * s)
		ci.draw_rect(bb, Color("43a047") if not bought else Color("2e7d32"))
		game.ctext(ci, bb.get_center() + Vector2(0, 4) * s, "HIRED" if bought else "BUY", int(10 * s), Color.WHITE)
		var cur := (o + Vector2(200, 200) * s).lerp(bb.get_center() + Vector2(-2, 0), hw(vt, 0.5, 1.1))
		draw_menu_cursor(ci, cur, s, vt > 1.2 and vt < 1.35)
	how_frame(ci, a, s, vt, beats[b][1], b + 1, beats.size())


# ---- page 3: target, fire, dents and cracks, shields and repairs ----
func how_clip_fight(ci: CanvasItem, a: Rect2, s: float, vt: float, o: Vector2) -> void:
	var beats := [[0.0, "Click an enemy planet to target it (T)."], [1.6, "Press F to fire your cannons."],
		[4.6, "Every hit dents and cracks the planet."], [5.6, "Shields soak up shots coming at you."], [7.6, "Repair with R when nobody is shooting."]]
	var yp := o + Vector2(96, 196) * s
	var yr := 54.0 * s
	var ep := o + Vector2(238, 98) * s + Vector2(0, sin(game.t * 0.6) * 3.0) * s
	var er := 46.0 * s
	var light := Vector2(-0.3, -1).normalized()
	var landed := 0
	for st: float in [1.9, 2.8, 3.7]:
		if vt > st + 0.5:
			landed += 1
	var hit_flash := 0.0
	for st: float in [1.9, 2.8, 3.7]:
		var since := vt - st - 0.5
		if since > 0.0 and since < 0.3:
			hit_flash = 1.0 - since / 0.3
	how_globe(ep, er, light, "rival", 0.15 + landed * 0.2, hit_flash)
	how_globe(yp, yr, light, "you", 0.2 if vt > 6.4 and vt < 8.0 else 0.0)
	# your cannon on top, aiming at the enemy
	var gun_a := -0.75
	var base := yp + Vector2.from_angle(gun_a) * (yr - 2 * s)
	var aim := (ep - base).normalized()
	var shots := [1.9, 2.8, 3.7]
	var recoil := 0.0
	for sh_t in shots:
		if vt > sh_t and vt < sh_t + 0.25:
			recoil = 1.0 - (vt - sh_t) / 0.25
	var gun := {"anim": game.t, "aim": aim.angle() - gun_a, "recoil": recoil, "cd": 0.0, "slot": 1}
	game.cur_dark = 0.0
	ci.draw_set_transform(base, gun_a + PI / 2.0, Vector2(0.8, 0.8) * s)
	game.draw_building_shape(ci, "cannon", gun, game.COLORS[game.my_pick])
	game.building_extras(ci, "cannon", gun, game.COLORS[game.my_pick])
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var muzzle := base + aim * 34 * s
	# shots fly across; each one that lands leaves a dent and a crack
	var hits := 0
	for i in shots.size():
		var f := (vt - float(shots[i])) / 0.5
		if f > 0.0 and f < 1.0:
			var q := muzzle.lerp(ep - aim * er * 0.9, f)
			ci.draw_line(q - aim * 16 * s, q, Color(1.0, 0.5, 0.3, 0.5), 6 * s)
			ci.draw_line(q - aim * 12 * s, q, Color(1, 0.95, 0.8), 2.5 * s)
			Prim.disc(ci, q, 4 * s, Color(1, 1, 0.9))
		if f >= 1.0:
			hits += 1
			how_sparks(ci, ep - aim * er * 0.9, vt - float(shots[i]) - 0.5, s * 1.4, Color(1.0, 0.6, 0.3))
	for k in hits:   # a glowing crater where each shot landed (the shader scorches and cracks the ground)
		var ang := (-aim).angle() + (k - 1) * 0.45
		var dp := ep + Vector2.from_angle(ang) * er * 0.8
		ci.draw_circle(dp, 4.5 * s, Color(0.12, 0.04, 0.02, 0.55))
		ci.draw_circle(dp, 2.5 * s, Color(1.0, 0.55, 0.2, 0.55 + 0.35 * sin(game.t * 6.0 + k)))
	# enemy health bar over it
	var ehp := 1.0 - hits * 0.15
	var eb := Rect2(ep + Vector2(-40, -er / s - 22) * s, Vector2(80, 7) * s)
	ci.draw_rect(eb.grow(1.0), Color(0, 0, 0, 0.8))
	ci.draw_rect(Rect2(eb.position, Vector2(eb.size.x * ehp, eb.size.y)), game.hp_col(ehp))
	# the target lock: brackets close in after the click
	var lock := hw(vt, 0.9, 1.4)
	if lock > 0.0:
		var rr := er * (1.9 - 0.6 * lock)
		for k in 4:
			var cang := PI * 0.25 + k * PI * 0.5 + game.t * 0.5
			var cp := ep + Vector2.from_angle(cang) * rr
			ci.draw_line(cp, cp + Vector2.from_angle(cang + PI * 0.75) * 12 * s, Color(1.0, 0.3, 0.25, lock), 2.5 * s)
			ci.draw_line(cp, cp + Vector2.from_angle(cang - PI * 0.75) * 12 * s, Color(1.0, 0.3, 0.25, lock), 2.5 * s)
		if vt < 4.6:
			game.ctext(ci, ep + Vector2(0, er / s + 20) * s, "TARGET LOCKED", int(11 * s), Color(1.0, 0.4, 0.35, lock))
	# the enemy shoots back; your shield bubble catches it
	var back := (vt - 5.8) / 0.6
	var shield_on := vt > 5.6 and vt < 7.6
	if shield_on:
		var sa := 0.35 + 0.15 * sin(game.t * 5.0)
		Prim.disc(ci, yp, yr * 1.28, Color(0.3, 0.8, 1.0, 0.08))
		ci.draw_arc(yp, yr * 1.28, 0, TAU, 60, Color(0.5, 0.9, 1.0, sa + 0.4), 2.0 * s, true)
		for k in 10:   # hex shimmer
			var hp2 := yp + Vector2.from_angle(k * TAU / 10.0 + game.t * 0.3) * yr * 1.15
			ci.draw_arc(hp2, 9 * s, 0, TAU, 6, Color(0.6, 0.95, 1.0, 0.2), 1.0)
	if back > 0.0 and back < 1.0:
		var q2 := ep.lerp(yp + (ep - yp).normalized() * yr * 1.28, back)

		ci.draw_line(q2 + (ep - yp).normalized() * 14 * s, q2, Color(1.0, 0.3, 0.3, 0.6), 5 * s)
		Prim.disc(ci, q2, 4 * s, Color(1, 0.8, 0.8))
	how_sparks(ci, yp + (ep - yp).normalized() * yr * 1.28, vt - 6.4, s * 1.3, Color(0.5, 0.9, 1.0))
	# your health bar; it refills while you repair
	var yhp := 0.62 + 0.38 * hw(vt, 8.0, 9.6)
	var yb := Rect2(yp + Vector2(-44, -yr / s - 30) * s, Vector2(88, 7) * s)
	if vt > 7.6:
		ci.draw_rect(yb.grow(1.0), Color(0, 0, 0, 0.8))
		ci.draw_rect(Rect2(yb.position, Vector2(yb.size.x * yhp, yb.size.y)), game.hp_col(yhp))
		var wr := yp + Vector2(0, -8) * s
		ci.draw_set_transform(wr, sin(game.t * 8.0) * 0.5, Vector2(s, s))
		ci.draw_rect(Rect2(-3, -2, 6, 22), Color("b0bec5"))
		ci.draw_arc(Vector2(0, -6), 8.0, PI * 0.15, PI * 1.85, 12, Color("b0bec5"), 5.0)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		how_pop(ci, yp + Vector2(0, -30) * s, "+ repair", fmod(vt - 7.8, 1.0), Color("a5d6a7"), s)
	# key caps for this step
	var keys_y := o.y + 24 * s
	how_key(ci, Vector2(o.x + 24 * s, keys_y), game.key_name("target"), vt > 0.9 and vt < 1.3, s)
	how_key(ci, Vector2(o.x + 56 * s, keys_y), game.key_name("fire"), shots.any(func(x): return vt > x - 0.05 and vt < x + 0.15), s)
	how_key(ci, Vector2(o.x + 88 * s, keys_y), game.key_name("repair"), vt > 7.8 and vt < 8.2, s)
	var cur := (o + Vector2(170, 200) * s).lerp(ep + Vector2(8, 10) * s, hw(vt, 0.2, 0.9))
	if vt < 1.6:
		draw_menu_cursor(ci, cur, s, vt > 0.85 and vt < 1.0)
	var b := how_beat(vt, beats)
	how_frame(ci, a, s, vt, beats[b][1], b + 1, beats.size())


# ---- page 4: click a satellite, send an Explorer; it flies there, searches and comes home ----
func how_clip_satellite(ci: CanvasItem, a: Rect2, s: float, vt: float, o: Vector2) -> void:
	var beats := [[0.0, "Click a satellite, on the map or in space."], [2.0, "This one is Hard. Send an Explorer!"],
		[4.0, "Your Explorer flies there, however far."], [5.6, "Hard satellites take longer..."], [7.6, "...but hold much better loot!"]]
	var b := how_beat(vt, beats)
	var pc: Vector2 = o + Vector2(70, 262) * s
	var pr := 70.0 * s
	how_globe(pc, pr, Vector2(1, -0.6).normalized(), "you")
	var pad_a := -0.8
	how_building(ci, "pad", pc + Vector2.from_angle(pad_a) * (pr - 2 * s), pad_a + PI / 2.0, 0.8 * s, 1.0, 0.8, 0 if vt > 4.0 and vt < 9.0 else 1)
	# the satellite, far away in the corner
	var sp := o + Vector2(252, 84) * s
	if mn_sat == null:
		mn_sat = Satellite.new()
		mn_sat.seed = 7.0
		mn_sat.broken_side = 1
	var keep_pos: Vector2 = mn_sat.pos
	var keep_size: float = mn_sat.size
	mn_sat.pos = sp
	mn_sat.size = 1.1 * s
	Art.draw_satellite(ci, mn_sat, Vector2(-1, -0.4).normalized(), game.t)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	mn_sat.pos = keep_pos
	mn_sat.size = keep_size
	var ping := fposmod(game.t * 0.8, 1.0)
	ci.draw_arc(sp, (30 + ping * 40) * s, 0, TAU, 40, Color(1.0, 0.85, 0.3, (1.0 - ping) * 0.5), 1.5, true)
	# the ship: out, searching, back
	var home := pc + Vector2.from_angle(pad_a) * (pr + 26 * s)
	var at := sp + Vector2(-40, 32) * s
	var go := hw(vt, 4.0, 5.5)
	var back := hw(vt, 7.6, 9.0)
	if go > 0.0 and back < 1.0:
		var ship_p := home.lerp(at, go).lerp(home, back)
		var ang := (at - home).angle() + (PI if back > 0.0 else 0.0)
		if go >= 1.0 and back <= 0.0:
			Prim.fill(ci, PackedVector2Array([ship_p, sp + Vector2(-18, -14) * s, sp + Vector2(16, 18) * s]), Color(0.5, 0.9, 1.0, 0.16 + 0.06 * sin(game.t * 6.0)))
			var br := Rect2(sp + Vector2(-34, -52) * s, Vector2(68, 7) * s)
			ci.draw_rect(br, Color(0, 0, 0, 0.7))
			ci.draw_rect(Rect2(br.position, Vector2(br.size.x * hw(vt, 5.5, 7.6), br.size.y)), Color("ef5350"))
		Art.draw_ship(ci, Transform2D(ang, Vector2(1.1, 1.1) * s, 0.0, ship_p), "scout", game.COLORS[game.my_pick], game.t, 1.0 if go < 1.0 or back > 0.0 else 0.1, 0,
			game.COLORS[game.my_pick].lerp(Color("aed581"), 0.4), true, 1.0, Color.GRAY)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# loot pops out when it is home
	var loot := ["gold", "crystal", "alloy"]
	for i in loot.size():
		var age := vt - 9.0 - i * 0.12
		if age > 0.0:
			game.mat_icon(ci, home + Vector2(-12 + i * 26, -14 - minf(age, 0.5) * 50) * s, 1.4 * s, loot[i])
	# its tag, and the window with the SEND button
	var md: Dictionary = game.EXPLORE_MODES[2]
	var col: Color = md["col"]
	var tag := Rect2(sp + Vector2(-20, 46) * s, Vector2(48, 15) * s)
	ci.draw_rect(tag, col.darkened(0.45))
	ci.draw_rect(tag, col, false, 1.5)
	game.ctext(ci, tag.get_center() + Vector2(0, 4) * s, "HARD", int(10 * s), Color.WHITE)
	var slide := hw(vt, 1.4, 1.9) * (1.0 - hw(vt, 3.7, 4.0))
	var cr := Rect2(o + Vector2(80, 126 + (1.0 - slide) * 30) * s, Vector2(150, 84) * s)
	var pick := cr.position + Vector2(75, 64) * s
	if slide > 0.0:
		ci.draw_rect(cr, Color(0.06, 0.08, 0.14, slide))
		ci.draw_rect(Rect2(cr.position, Vector2(cr.size.x, 3 * s)), Color(col, slide))
		game.ctext(ci, cr.position + Vector2(75, 22) * s, "HARD SATELLITE", int(13 * s), Color(col.lightened(0.25), slide))
		game.ctext(ci, cr.position + Vector2(75, 40) * s, "Search takes " + game.mmss(md["time"]), int(10 * s), Color(1, 1, 1, 0.8 * slide))
		ci.draw_rect(Rect2(cr.position + Vector2(35, 52) * s, Vector2(80, 24) * s), Color(col.lightened(0.15) if vt > 3.05 else col.darkened(0.25), slide))
		game.ctext(ci, cr.position + Vector2(75, 69) * s, "SEND", int(12 * s), Color(1, 1, 1, slide))
	var cur := (o + Vector2(150, 230) * s).lerp(sp + Vector2(4, 4) * s, hw(vt, 0.3, 1.0)).lerp(pick, hw(vt, 2.0, 2.9))
	if vt < 3.9:
		draw_menu_cursor(ci, cur, s, (vt > 1.15 and vt < 1.35) or (vt > 3.05 and vt < 3.25))
	how_frame(ci, a, s, vt, beats[b][1], b + 1, beats.size())


func draw_menu_cursor(ci: CanvasItem, p: Vector2, s: float, clicking: bool) -> void:
	var pts := PackedVector2Array([p, p + Vector2(0, 22) * s, p + Vector2(6, 17) * s, p + Vector2(11, 26) * s, p + Vector2(15, 24) * s, p + Vector2(10, 15) * s, p + Vector2(17, 15) * s])
	Prim.fill(ci, pts, Color.WHITE)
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
					pts.append(c + Vector2(xx, -6 + k * 12 + sin(xx * 0.4 + game.t * 3.0 + off) * 4.0) * u)
				ci.draw_polyline(pts, col, 2.0 * u, true)
		"o_fps":    # a little speed gauge
			ci.draw_arc(c + Vector2(0, 6) * u, 16 * u, PI, TAU, 20, col, 2.5 * u, true)
			for i in 5:
				var a := PI + i * PI / 4.0
				ci.draw_line(c + Vector2(0, 6) * u + Vector2.from_angle(a) * 12 * u, c + Vector2(0, 6) * u + Vector2.from_angle(a) * 16 * u, col, 1.5 * u)
			var na := PI + PI * (0.75 + 0.15 * sin(game.t * 2.0) if on else 0.25)
			ci.draw_line(c + Vector2(0, 6) * u, c + Vector2(0, 6) * u + Vector2.from_angle(na) * 13 * u, Color(1.0, 0.4, 0.3, col.a), 2.5 * u)
			Prim.disc(ci, c + Vector2(0, 6) * u, 3 * u, col)
		"o_shake":  # a camera that wobbles
			var wob := Vector2(sin(game.t * 30.0), cos(game.t * 27.0)) * 2.0 * u if on else Vector2.ZERO
			var cc := c + wob
			ci.draw_rect(Rect2(cc - Vector2(15, 9) * u, Vector2(30, 20) * u), col)
			ci.draw_rect(Rect2(cc + Vector2(-8, -13) * u, Vector2(10, 5) * u), col)
			Prim.disc(ci, cc + Vector2(0, 1) * u, 7 * u, Color(0.05, 0.05, 0.1, col.a))
			Prim.disc(ci, cc + Vector2(0, 1) * u, 4 * u, Color(0.4, 0.7, 1.0, col.a))
			if on:
				for sx in [-1.0, 1.0]:
					ci.draw_arc(c, 21 * u, PI * 0.5 - 0.5 + (PI * 0.5 + 0.5) * (1.0 - sx) * 0.0 + (0.0 if sx > 0 else PI), PI * 0.5 + 0.5 + (0.0 if sx > 0 else PI), 8, col, 1.5 * u)


## The little monitor on the settings page.
func draw_settings_preview(ci: CanvasItem, pv: Rect2, u: float, fade: float) -> void:
	var bezel := 4.0 * u if game.opt_fullscreen else 12.0 * u
	ci.draw_rect(pv.grow(bezel), Color(0.16, 0.18, 0.23, fade))
	ci.draw_rect(pv.grow(bezel), Color(0.5, 0.6, 0.75, 0.4 * fade), false, 1.5 * u)
	Prim.disc(ci, Vector2(pv.get_center().x, pv.end.y + bezel * 0.5), 1.8 * u, Color(0.3, 1.0, 0.4, fade))
	ci.draw_rect(pv, Color(0.01, 0.015, 0.04, fade))
	# every few seconds a laser hits a planet; with screen shake on, the picture jumps
	var cyc := fmod(game.t, 3.0)
	var hit := cyc > 1.0 and cyc < 1.4
	var jolt := Vector2.ZERO
	if game.opt_shake and hit:
		jolt = Vector2(sin(game.t * 70.0), cos(game.t * 63.0)) * 5.0 * u * (1.4 - cyc) / 0.4
	var o := pv.position + jolt
	for i in 40:
		var sp := o + Vector2(fposmod(i * 0.37 * pv.size.x + game.t * 8.0 * (1 + i % 3), pv.size.x), fposmod(i * 0.61, 1.0) * pv.size.y)
		if pv.has_point(sp):
			ci.draw_rect(Rect2(sp, Vector2(1.5, 1.5) * u), Color(0.85, 0.9, 1.0, (0.3 + 0.5 * fposmod(i * 0.29, 1.0)) * fade))
	var p1 := o + Vector2(70, 150) * u
	var p2 := o + Vector2(240, 70) * u
	draw_menu_ball(ci, p1, 30 * u, game.COLORS[game.my_pick], Vector2(0.7, -0.7))
	draw_menu_ball(ci, p2, 22 * u, Color("ef5350"), Vector2(-0.7, 0.7))
	var ma := game.t * 1.2
	Prim.disc(ci, p1 + Vector2(cos(ma) * 46, sin(ma) * 18) * u, 5 * u, Color(0.75, 0.78, 0.82, fade))
	if cyc < 1.0:
		var a0 := p1 + (p2 - p1).normalized() * 32 * u
		var b0 := p2 - (p2 - p1).normalized() * 22 * u
		ci.draw_line(a0.lerp(b0, maxf(0.0, cyc - 0.25)), a0.lerp(b0, cyc), Color(1, 1, 1, fade), 2.5 * u)
	elif hit:
		Art.glow(ci, p2 - (p2 - p1).normalized() * 20 * u, (14.0 - (cyc - 1.0) * 25.0) * u, Color(1.0, 0.7, 0.3, 0.9 * fade))
	# with V-Sync off, a tear line rolls down the picture
	if not game.opt_vsync:
		var ty := pv.position.y + fposmod(game.t * 0.7, 1.0) * pv.size.y
		ci.draw_rect(Rect2(pv.position.x, ty, pv.size.x, 18 * u), Color(0.01, 0.015, 0.04, 0.85 * fade))
		ci.draw_line(Vector2(pv.position.x, ty), Vector2(pv.end.x, ty), Color(0.8, 0.9, 1.0, 0.5 * fade), 1.0)
	if game.opt_fps:
		ci.draw_rect(Rect2(pv.end.x - 62 * u, pv.position.y + 6 * u, 56 * u, 20 * u), Color(0, 0, 0, 0.6 * fade))
		game.text(ci, Vector2(pv.end.x - 58 * u, pv.position.y + 21 * u), "%d FPS" % Engine.get_frames_per_second(), int(12 * u), Color(0.6, 1.0, 0.6, fade))
	# glass reflection
	Prim.fill(ci, PackedVector2Array([pv.position, pv.position + Vector2(pv.size.x * 0.35, 0), pv.position + Vector2(pv.size.x * 0.15, pv.size.y), pv.position + Vector2(0, pv.size.y)]), Color(1, 1, 1, 0.03 * fade))


func draw_menu_records(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "RECORDS", 960.0, 580.0)
	var played := int(game.records["played"])
	var wins := int(game.records["wins"])
	var rate := float(wins) / maxf(1.0, played)
	# win rate ring
	var rc := r.position + Vector2(118 * u, 170 * u)
	var rr := 66.0 * u
	ci.draw_arc(rc, rr, 0, TAU, 64, Color(0.15, 0.18, 0.26, fade), 14 * u, true)
	var shown := rate * clampf((game.t - menu_t) / 1.2, 0.0, 1.0)
	if shown > 0.0:
		ci.draw_arc(rc, rr, -PI / 2.0, -PI / 2.0 + TAU * shown, 64, Color("66bb6a").lerp(Color("ffca28"), 1.0 - shown), 14 * u, true)
		Art.glow(ci, rc + Vector2.from_angle(-PI / 2.0 + TAU * shown) * rr, 6 * u, Color(1.0, 0.95, 0.6, 0.7 * fade))
	for k in 24:
		var a := k * TAU / 24.0
		ci.draw_line(rc + Vector2.from_angle(a) * (rr + 11 * u), rc + Vector2.from_angle(a) * (rr + 15 * u), Color(1, 1, 1, 0.15 * fade), 1.0)
	game.ctext(ci, rc + Vector2(0, 8 * u), "%d%%" % int(round(rate * 100.0)), int(32 * u), Color(1, 1, 1, fade))
	game.ctext(ci, rc + Vector2(0, 30 * u), "win rate", int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
	game.ctext(ci, rc + Vector2(0, rr + 42 * u), "%d wins in %d matches" % [wins, played], int(13 * u), Color(0.8, 0.86, 1.0, 0.7 * fade))
	# stat cards
	var cards := [["Matches", str(played), Color("90caf9"), "matches"],
		["Wins", str(wins), Color("a5d6a7"), "wins"],
		["Planets destroyed", str(int(game.records["kills"])), Color("ef9a9a"), "kills"],
		["Most in one match", str(int(game.records["best_kills"])), Color("ffcc80"), "best"],
		["Satellites looted", str(int(game.records["sats"])), Color("80deea"), "sats"],
		["Score points", str(game.Score.points(game.ranked_stats())), Color("ffd54f"), "best"]]
	var gx := r.position.x + 250 * u
	var full := r.end.x - 28 * u - gx
	var cwid := (full - 24 * u) / 3.0
	for i in cards.size():
		var cr := Rect2(gx + (i % 3) * (cwid + 12 * u), r.position.y + 84 * u + int(i / 3) * 104 * u, cwid, 92 * u)
		var acc: Color = cards[i][2]
		var hov := cr.has_point(game.mouse)
		ci.draw_rect(Rect2(cr.position + Vector2(3, 4) * u, cr.size), Color(0, 0, 0, 0.35 * fade))
		ci.draw_rect(cr, Color(0.06, 0.08, 0.14, 0.92 * fade) if not hov else Color(0.09, 0.12, 0.2, 0.95 * fade))
		ci.draw_rect(Rect2(cr.position, Vector2(cr.size.x, 3 * u)), Color(acc, 0.8 * fade))
		var sh := cr.position.x + fposmod(game.t * 0.3 + i * 0.17, 1.0) * cr.size.x
		ci.draw_line(Vector2(sh, cr.position.y + 1.5 * u), Vector2(minf(sh + 30 * u, cr.end.x), cr.position.y + 1.5 * u), Color(1, 1, 1, 0.6 * fade), 3 * u)
		ci.draw_rect(cr, Color(acc, (0.5 if hov else 0.15) * fade), false, 1.0)
		record_icon(ci, cards[i][3], cr.end - Vector2(30, 56) * u, u, Color(acc, 0.85 * fade))
		game.text(ci, cr.position + Vector2(16 * u, 30 * u), cards[i][0], int(14 * u), Color(1, 1, 1, 0.6 * fade))
		game.text(ci, cr.position + Vector2(18 * u, 72 * u), cards[i][1], int(32 * u), Color(0, 0, 0, 0.5 * fade))
		game.text(ci, cr.position + Vector2(16 * u, 70 * u), cards[i][1], int(32 * u), Color(acc, fade))
	# match history table
	var tx := r.position.x + 28 * u
	var ty := r.position.y + 318 * u
	var tw := r.size.x - 56 * u
	game.text(ci, Vector2(tx, ty), "LAST MATCHES", int(15 * u), Color(1.0, 0.85, 0.35, fade))
	ty += 14 * u
	var cols := [["Date", 0.0], ["Result", 0.14], ["Planet", 0.29], ["Players", 0.45], ["Bots", 0.56], ["Kills", 0.69], ["Time", 0.8]]
	ci.draw_rect(Rect2(tx, ty, tw, 28 * u), Color(0.12, 0.16, 0.28, 0.9 * fade))
	for c in cols:
		game.text(ci, Vector2(tx + 12 * u + tw * float(c[1]), ty + 19 * u), c[0], int(12 * u), Color(0.75, 0.85, 1.0, 0.8 * fade))
	ty += 30 * u
	var last: Array = game.records["last"]
	if last.is_empty():
		var box := Rect2(tx, ty, tw, 150 * u)
		ci.draw_rect(box, Color(0.04, 0.05, 0.1, 0.7 * fade))
		var al := box.position + Vector2(90 * u, 120 * u + sin(game.t * 1.5) * 6 * u)
		Art.draw_alien(ci, Transform2D(sin(game.t * 0.8) * 0.15, Vector2(4.0, 4.0) * u, 0.0, al), "pilot", game.COLORS[game.my_pick].lerp(Color("aed581"), 0.4), game.t, false, fmod(game.t, 3.5) < 0.12, sin(game.t * 0.6), false, 1.0)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		game.text(ci, box.position + Vector2(170 * u, 62 * u), "No matches yet.", int(20 * u), Color(1, 1, 1, 0.85 * fade))
		game.text(ci, box.position + Vector2(170 * u, 88 * u), "Your pilot is waiting. Play a match and your results show up here.", int(14 * u), Color(0.8, 0.86, 1.0, 0.65 * fade))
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
		# matches from before the collapse could end with more than one planet left: those count as lost
		var res := "WON" if won else ("LOST" if alive else "DESTROYED")
		var rcol := Color("66bb6a") if won else Color("ef5350")
		game.text(ci, Vector2(tx + 12 * u, ty + 18 * u), str(m["date"]), int(13 * u), Color(1, 1, 1, 0.55 * fade))
		var bx := tx + 12 * u + tw * 0.14
		var bwid := game.font.get_string_size(res, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * u)).x + 18 * u
		pill(ci, Rect2(bx, ty + 4 * u, bwid, 18 * u), Color(rcol, 0.85 * fade))
		game.text(ci, Vector2(bx + 9 * u, ty + 17 * u), res, int(11 * u), Color(0, 0, 0, 0.85 * fade))
		var pcol: Color = game.COLORS[game.NAMES.find(str(m["name"]))] if game.NAMES.has(str(m["name"])) else Color.WHITE
		Prim.disc(ci, Vector2(tx + 20 * u + tw * 0.29, ty + 13 * u), 6 * u, Color(pcol, fade))
		game.text(ci, Vector2(tx + 32 * u + tw * 0.29, ty + 18 * u), str(m["name"]), int(13 * u), Color(pcol.lightened(0.3), fade))
		game.text(ci, Vector2(tx + 12 * u + tw * 0.45, ty + 18 * u), str(int(m["players"])), int(13 * u), Color(1, 1, 1, 0.85 * fade))
		game.text(ci, Vector2(tx + 12 * u + tw * 0.56, ty + 18 * u), game.DIFFS[int(m["diff"])], int(13 * u), Color(1, 1, 1, 0.85 * fade))
		var kills := int(m["kills"])
		for k in mini(kills, 6):
			Prim.disc(ci, Vector2(tx + 18 * u + tw * 0.69 + k * 11 * u, ty + 13 * u), 4 * u, Color(1.0, 0.5, 0.4, fade))
		if kills == 0:
			game.text(ci, Vector2(tx + 12 * u + tw * 0.69, ty + 18 * u), "-", int(13 * u), Color(1, 1, 1, 0.5 * fade))
		game.text(ci, Vector2(tx + 12 * u + tw * 0.8, ty + 18 * u), "%d min" % int(float(m["min"])), int(13 * u), Color(1, 1, 1, 0.85 * fade))
		ty += 28 * u
		row += 1


## Icons for the record cards.
func record_icon(ci: CanvasItem, kind: String, c: Vector2, u: float, col: Color) -> void:
	match kind:
		"matches":   # a little game controller
			pill(ci, Rect2(c - Vector2(14, 7) * u, Vector2(28, 14) * u), col)
			ci.draw_rect(Rect2(c + Vector2(-9, -1) * u, Vector2(6, 2) * u), Color(0, 0, 0, 0.6))
			ci.draw_rect(Rect2(c + Vector2(-7, -3) * u, Vector2(2, 6) * u), Color(0, 0, 0, 0.6))
			Prim.disc(ci, c + Vector2(6, -1) * u, 1.6 * u, Color(0, 0, 0, 0.6))
			Prim.disc(ci, c + Vector2(9, 1.5) * u, 1.6 * u, Color(0, 0, 0, 0.6))
		"wins":
			menu_icon(ci, "m_records", c, u, col, false)
		"kills":     # a planet breaking apart
			Prim.disc(ci, c + Vector2(-3, 0) * u, 8 * u, col)
			Prim.fill(ci, PackedVector2Array([c + Vector2(4, -6) * u, c + Vector2(11, -3) * u, c + Vector2(8, 3) * u]), col)
			Prim.fill(ci, PackedVector2Array([c + Vector2(6, 5) * u, c + Vector2(12, 7) * u, c + Vector2(8, 11) * u]), col)
			ci.draw_line(c + Vector2(-3, -8) * u, c + Vector2(0, 2) * u, Color(0, 0, 0, 0.6), 1.5 * u)
		"best":      # a star
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (11.0 if i % 2 == 0 else 5.0) * u)
			Prim.fill(ci, pts, col)
		"sats":
			ci.draw_rect(Rect2(c - Vector2(4, 4) * u, Vector2(8, 8) * u), col)
			ci.draw_rect(Rect2(c + Vector2(-15, -3) * u, Vector2(9, 6) * u), Color(col, col.a * 0.7))
			ci.draw_rect(Rect2(c + Vector2(6, -3) * u, Vector2(9, 6) * u), Color(col, col.a * 0.7))
			ci.draw_arc(c + Vector2(0, -7) * u, 5 * u, PI * 0.2, PI * 0.8, 8, col, 1.5 * u)


## Pages that live in menu_pages.gd (servers, lobby, account, settings).
func draw_menu_extra(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	draw_menu_main(ci, size, u, fade)
