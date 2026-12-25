extends "res://scripts/game/netplay.gd"
## Small drawing helpers shared by the world and HUD drawing.

const Prim := preload("res://scripts/drawing/prim.gd")

# =====================================================================
# Drawing helpers
# =====================================================================
## Shade a color for the night side of a planet.
func S(c: Color) -> Color:
	return c.darkened(cur_dark)


# ---------------------------------------------------------------------
# Lit drawing for buildings: the same sun that lights the planet lights every part of a building.
# bld_light points toward the sun in the building's own space (x right, y down, so -y is up).
# Each shape is drawn with a few colors at its corners, so the sun side is brighter, the far side
# falls into shadow and the top catches the light, in one cheap draw.
# ---------------------------------------------------------------------
const BLD_LIGHT_DEFAULT := Vector2(-0.55, -0.83)
var bld_light := BLD_LIGHT_DEFAULT


## A color brightened (f > 0) or darkened (f < 0), then shaded for the night side.
func lit(c: Color, f: float) -> Color:
	return S(c.lightened(f) if f > 0.0 else c.darkened(-f))


## How much the sun shines on a surface facing direction n (0 in shadow .. 1 full sun).
func sun_on(n: Vector2) -> float:
	return clampf(n.normalized().dot(bld_light), 0.0, 1.0) * (1.0 - cur_dark * 1.6)


## A lit box: brighter toward the sun and at the top, darker at the bottom, with a bevel,
## a warm rim on the sun side and a thin dark outline.
func sbox(ci: CanvasItem, r: Rect2, c: Color, edges := true) -> void:
	var lx := bld_light.x * 0.16
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var cols := PackedColorArray([lit(c, 0.12 - lx), lit(c, 0.12 + lx), lit(c, -0.16 + lx), lit(c, -0.16 - lx)])
	ci.draw_primitive(pts, cols, PackedVector2Array())
	if not edges:
		return
	var day := 1.0 - clampf(cur_dark * 1.8, 0.0, 1.0)
	ci.draw_line(r.position + Vector2(0.5, 0.6), Vector2(r.end.x - 0.5, r.position.y + 0.6), Color(1, 1, 1, 0.3 * day + 0.05), 1.0)
	var rx := r.end.x - 0.6 if bld_light.x > 0.0 else r.position.x + 0.6
	ci.draw_line(Vector2(rx, r.position.y + 1.0), Vector2(rx, r.end.y - 1.0), Color(1.0, 0.92, 0.75, 0.55 * absf(bld_light.x) * day), 1.0)
	ci.draw_rect(r, Color(0.02, 0.03, 0.05, 0.55), false, 1.0)


## A lit cylinder seen from the side (silos, chimneys, towers): a bright stripe on the sun side.
func scyl(ci: CanvasItem, r: Rect2, c: Color) -> void:
	var hi := 0.5 + bld_light.x * 0.28
	var xm := r.position.x + r.size.x * hi
	var top := r.position.y
	var bot := r.end.y
	var dark := lit(c, -0.32)
	var mid := lit(c, 0.2)
	var far := lit(c, -0.12)
	var left_c := dark if bld_light.x > 0.0 else far
	var right_c := far if bld_light.x > 0.0 else dark
	ci.draw_primitive(PackedVector2Array([Vector2(r.position.x, top), Vector2(xm, top), Vector2(xm, bot), Vector2(r.position.x, bot)]),
		PackedColorArray([left_c, mid, mid, left_c]), PackedVector2Array())
	ci.draw_primitive(PackedVector2Array([Vector2(xm, top), Vector2(r.end.x, top), Vector2(r.end.x, bot), Vector2(xm, bot)]),
		PackedColorArray([mid, right_c, right_c, mid]), PackedVector2Array())
	ci.draw_rect(r, Color(0.02, 0.03, 0.05, 0.5), false, 1.0)


## A lit polygon: each corner is brighter the more it faces the sun from the middle of the shape.
## Drawn as triangles that the engine groups with everything else (one draw for many shapes).
func spoly(ci: CanvasItem, pts: PackedVector2Array, c: Color, outline := true) -> void:
	var mid := Vector2.ZERO
	for v in pts:
		mid += v
	mid /= pts.size()
	var size := 0.0
	for v in pts:
		size = maxf(size, v.distance_to(mid))
	var cols := PackedColorArray()
	for v in pts:
		var d := (v - mid) / maxf(size, 0.001)
		cols.append(lit(c, d.dot(bld_light) * 0.2 - d.y * 0.06 - 0.02))
	tri_fill(ci, pts, cols)
	if outline:
		var segs := PackedVector2Array()
		for i in pts.size():
			segs.append(pts[i])
			segs.append(pts[(i + 1) % pts.size()])
		ci.draw_multiline(segs, Color(0.02, 0.03, 0.05, 0.5), 1.0)


## A polygon with a color at every corner, as groupable triangles.
func tri_fill(ci: CanvasItem, pts: PackedVector2Array, cols: PackedColorArray) -> void:
	var idx := Geometry2D.triangulate_polygon(pts)
	var none := PackedVector2Array()
	for i in range(0, idx.size(), 3):
		var c2 := pts[idx[i + 2]]
		var k2 := cols[idx[i + 2]]
		ci.draw_primitive(PackedVector2Array([pts[idx[i]], pts[idx[i + 1]], c2, c2]), PackedColorArray([cols[idx[i]], cols[idx[i + 1]], k2, k2]), none)


## A shaded ball or round part: dark rim, lit face toward the sun and a shine, as one gradient shape.
var _ball_ring: PackedVector2Array = PackedVector2Array()


func sball(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if _ball_ring.is_empty():
		for k in 12:
			_ball_ring.append(Vector2.from_angle(k * TAU / 12.0))
	var hot := c + bld_light * r * 0.42
	var hc := lit(col, 0.32)
	var rim := lit(col, -0.38)
	var face := lit(col, 0.02)
	var none := PackedVector2Array()
	for k in 12:
		var d0: Vector2 = _ball_ring[k]
		var d1: Vector2 = _ball_ring[(k + 1) % 12]
		var c0 := face.lerp(rim, clampf(0.5 - d0.dot(bld_light) * 0.6, 0.0, 1.0))
		var c1 := face.lerp(rim, clampf(0.5 - d1.dot(bld_light) * 0.6, 0.0, 1.0))
		var p1 := c + d1 * r
		ci.draw_primitive(PackedVector2Array([hot, c + d0 * r, p1, p1]), PackedColorArray([hc, c0, c1, c1]), none)


## A window: a frame, dark glass that reflects the sky in the day, a warm glow at night when lit.
func swin(ci: CanvasItem, r: Rect2, on := true) -> void:
	ci.draw_rect(r.grow(1.0), lit(Color("263238"), 0.0))
	var night := cur_dark > 0.22
	if night and on:
		ci.draw_rect(r.grow(2.5), Color(1.0, 0.7, 0.3, 0.12))
		ci.draw_primitive(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([Color(1.0, 0.9, 0.6), Color(1.0, 0.9, 0.6), Color(1.0, 0.65, 0.3), Color(1.0, 0.65, 0.3)]), PackedVector2Array())
	else:
		var top := Color(0.55, 0.78, 0.9) if on else Color(0.28, 0.36, 0.44)
		ci.draw_primitive(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([S(top), S(top), S(top.darkened(0.55)), S(top.darkened(0.55))]), PackedVector2Array())
		var w := r.size.x
		ci.draw_primitive(PackedVector2Array([r.position + Vector2(w * 0.2, 0), r.position + Vector2(w * 0.45, 0), Vector2(r.position.x + w * 0.1, r.end.y), Vector2(r.position.x, r.end.y - r.size.y * 0.1)]),
			PackedColorArray([Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]), PackedVector2Array())
	ci.draw_line(Vector2(r.position.x - 1.0, r.end.y + 1.0), Vector2(r.end.x + 1.0, r.end.y + 1.0), lit(Color("b0bec5"), 0.0), 1.0)


## Rivets along a line.
func rivets(ci: CanvasItem, a: Vector2, b: Vector2, n: int) -> void:
	for k in n:
		var q := a.lerp(b, (k + 0.5) / n)
		ci.draw_rect(Rect2(q - Vector2(0.8, 0.8), Vector2(1.6, 1.6)), lit(Color("cfd8dc"), 0.0))


## A soft dark patch where a building meets the ground, and a concrete slab it stands on.
func sground(ci: CanvasItem, hw: float) -> void:
	ci.draw_primitive(PackedVector2Array([Vector2(-hw - 8.0, 3.5), Vector2(hw + 8.0, 3.5), Vector2(hw + 2.0, -1.0), Vector2(-hw - 2.0, -1.0)]),
		PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.45)]), PackedVector2Array())
	sbox(ci, Rect2(-hw, -2.5, hw * 2.0, 4.0), Color("6b6f73"))
	for k in int(hw / 7.0):
		var x := -hw + 7.0 + k * 14.0
		ci.draw_line(Vector2(x, -2.0), Vector2(x, 1.0), Color(0, 0, 0, 0.25), 1.0)


func ell(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, n := 18) -> void:
	var pts := PackedVector2Array()
	for i in n:
		var a := i * TAU / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	Prim.fill(ci, pts, col)


func poly(ci: CanvasItem, pts: Array, col: Color) -> void:
	Prim.fill(ci, PackedVector2Array(pts), col)


func gear(ci: CanvasItem, c: Vector2, r: float, teeth: int, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var step := TAU / teeth
	for i in teeth:
		var a := rot + i * step
		pts.append(c + Vector2.from_angle(a - step * 0.3) * r * 0.75)
		pts.append(c + Vector2.from_angle(a - step * 0.18) * r)
		pts.append(c + Vector2.from_angle(a + step * 0.18) * r)
		pts.append(c + Vector2.from_angle(a + step * 0.3) * r * 0.75)
	Prim.fill(ci, pts, col)


func on_screen(pos: Vector2, rad: float) -> bool:
	return pos.distance_to(view_c) < view_r + rad


func half_plane(n: Vector2, off: float) -> PackedVector2Array:
	var tng := n.orthogonal()
	var big := PLANET_R * 3.0
	return PackedVector2Array([n * off + tng * big, n * off - tng * big, n * (off - big) - tng * big, n * (off - big) + tng * big])




# ---------------------------------------------------------------------
# Batched drawing. Every draw_polygon / draw_circle is its own draw call in the
# Compatibility renderer, so far-away rocks are collected here as plain triangles
# and drawn as ONE mesh (see batch_flush). Pixel-wise it is the same shapes.
# ---------------------------------------------------------------------
const ROCK_LOD_PX := 14.0       # rocks smaller than this on screen go into the batch (no craters/veins)
var batch_v := PackedVector2Array()
var batch_c := PackedColorArray()
var unit_disc := PackedVector2Array()
var glow_cols := PackedColorArray()


func batch_rock(rk: Rock) -> void:
	if rk.tri.is_empty():
		var idx := Geometry2D.triangulate_polygon(rk.pts)
		for j in idx:
			rk.tri.append(rk.pts[j])
		for col in [rk.color.darkened(0.5), rk.color.darkened(0.2), rk.color]:
			var cols := PackedColorArray()
			cols.resize(rk.tri.size())
			cols.fill(col)
			rk.tri_cols.append(cols)
	var sc := rk.size()
	var sd := (-rk.pos).normalized()
	# same three layers as draw_rock: dark base, mid tone, sunlit top
	batch_v.append_array(Transform2D(rk.rot, Vector2(sc, sc), 0.0, rk.pos) * rk.tri)
	batch_c.append_array(rk.tri_cols[0])
	batch_v.append_array(Transform2D(rk.rot, Vector2(sc, sc) * 0.86, 0.0, rk.pos + sd * sc * 0.08) * rk.tri)
	batch_c.append_array(rk.tri_cols[1])
	batch_v.append_array(Transform2D(rk.rot, Vector2(sc, sc) * 0.58, 0.0, rk.pos + sd * sc * 0.27) * rk.tri)
	batch_c.append_array(rk.tri_cols[2])
	if rk.kind == "gold":
		if unit_disc.is_empty():
			for k in 32:
				unit_disc.append_array(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(TAU * k / 32.0), Vector2.from_angle(TAU * (k + 1) / 32.0)]))
			glow_cols.resize(unit_disc.size())
		glow_cols.fill(Color(1.0, 0.85, 0.3, 0.07 + 0.03 * sin(t * 3.0)))
		batch_v.append_array(Transform2D(0.0, Vector2(sc, sc) * 1.5, 0.0, rk.pos) * unit_disc)
		batch_c.append_array(glow_cols)


## Draws everything collected by batch_* as one mesh (one draw call).
func batch_flush(ci: CanvasItem) -> void:
	if batch_v.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = batch_v
	arrays[Mesh.ARRAY_COLOR] = batch_c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ci.draw_mesh(mesh, null)
	ci.get_meta(&"kept").append(mesh)
	batch_v = PackedVector2Array()
	batch_c = PackedColorArray()


# ---------------------------------------------------------------------
# Mesh builder: collects shapes (as triangles) into one ArrayMesh that is kept
# and drawn with one draw call until what it shows changes.
# ---------------------------------------------------------------------
var mb_v := PackedVector2Array()
var mb_c := PackedColorArray()


func mb_poly(pts: PackedVector2Array, col: Color) -> void:
	for j in Geometry2D.triangulate_polygon(pts):
		mb_v.append(pts[j])
		mb_c.append(col)


func mb_poly_cols(pts: PackedVector2Array, cols: PackedColorArray) -> void:
	for j in Geometry2D.triangulate_polygon(pts):
		mb_v.append(pts[j])
		mb_c.append(cols[j])


func mb_disc(c: Vector2, r: float, col: Color, segs := 24) -> void:
	for k in segs:
		mb_v.append_array(PackedVector2Array([c, c + Vector2.from_angle(TAU * k / segs) * r, c + Vector2.from_angle(TAU * (k + 1) / segs) * r]))
		mb_c.append_array(PackedColorArray([col, col, col]))


func mb_ell(c: Vector2, rx: float, ry: float, col: Color, n := 18) -> void:
	var pts := PackedVector2Array()
	for i in n:
		var a := i * TAU / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	mb_poly(pts, col)


## Turns everything collected since the last call into a mesh (null if nothing).
func mb_take() -> ArrayMesh:
	if mb_v.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = mb_v
	arrays[Mesh.ARRAY_COLOR] = mb_c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mb_v = PackedVector2Array()
	mb_c = PackedColorArray()
	return mesh



## Call at the start of a layer's _draw: drops the meshes it kept from its last redraw.
func batch_begin(ci: CanvasItem) -> void:
	ci.set_meta(&"kept", [])
## A filled circle, added to the per-frame batch (a cached unit circle, scaled and moved natively).
var unit_discs: Dictionary = {}
var dot_cols: Dictionary = {}


func batch_dot(c: Vector2, r: float, col: Color, segs := 12) -> void:
	if not unit_discs.has(segs):
		var d := PackedVector2Array()
		for k in segs:
			d.append_array(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(TAU * k / segs), Vector2.from_angle(TAU * (k + 1) / segs)]))
		unit_discs[segs] = d
		var cols := PackedColorArray()
		cols.resize(d.size())
		dot_cols[segs] = cols
	var dc: PackedColorArray = dot_cols[segs]
	dc.fill(col)
	batch_v.append_array(Transform2D(0.0, Vector2(r, r), 0.0, c) * (unit_discs[segs] as PackedVector2Array))
	batch_c.append_array(dc)


## A filled four-corner shape, added to the per-frame batch.
func batch_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	batch_v.append_array(PackedVector2Array([a, b, c, a, c, d]))
	batch_c.append_array(PackedColorArray([col, col, col, col, col, col]))


## A small picture of a material, centered at c (s = scale, about 1 = 14 px).
func mat_icon(ci: CanvasItem, c: Vector2, s: float, m: String) -> void:
	var col: Color = MATS[m]["color"]
	var tw := 0.5 + 0.5 * sin(t * 3.0 + c.x * 0.05)
	match m:
		"metal":   # a stamped ingot with a shine
			Prim.fill(ci, PackedVector2Array([c + Vector2(-7.5, 4.5) * s, c + Vector2(7.5, 4.5) * s, c + Vector2(5.5, -2.5) * s, c + Vector2(-5.5, -2.5) * s]), col.darkened(0.35))
			Prim.fill(ci, PackedVector2Array([c + Vector2(-5.5, -2.5) * s, c + Vector2(5.5, -2.5) * s, c + Vector2(4.2, -5.5) * s, c + Vector2(-4.2, -5.5) * s]), col.lightened(0.35))
			Prim.fill(ci, PackedVector2Array([c + Vector2(5.5, -2.5) * s, c + Vector2(7.5, 4.5) * s, c + Vector2(6.0, 4.5) * s, c + Vector2(4.2, -5.5) * s]), col.darkened(0.5))
			ci.draw_rect(Rect2(c + Vector2(-2.5, 0.2) * s, Vector2(5.0, 2.4) * s), col.darkened(0.55), false, maxf(0.8, 0.7 * s))
			ci.draw_line(c + Vector2(-3.5, -4.6) * s, c + Vector2(1.0, -4.6) * s, Color(1, 1, 1, 0.5 + 0.4 * tw), maxf(1.0, 0.8 * s))
		"copper":  # a coil of wire with a loose end and a shiny turn
			ci.draw_arc(c, 6.0 * s, 0.0, TAU, 20, col.darkened(0.35), 3.4 * s)
			ci.draw_arc(c, 6.0 * s, 0.0, TAU, 20, col, 2.2 * s)
			ci.draw_arc(c, 3.6 * s, 0.0, TAU, 14, col.darkened(0.15), 2.0 * s)
			ci.draw_arc(c, 1.4 * s, 0.0, TAU, 10, col.darkened(0.3), 1.4 * s)
			ci.draw_arc(c, 6.0 * s, PI * 1.1, PI * 1.5, 6, col.lightened(0.45), 1.2 * s)
			ci.draw_line(c + Vector2(6.0, 0) * s, c + Vector2(9.0, 3.5) * s, col, 1.6 * s)
			Prim.disc(ci, c + Vector2(9.0, 3.5) * s, 0.9 * s, col.lightened(0.3))
		"crystal": # a faceted cluster that sparkles
			Prim.disc(ci, c, 7.5 * s, Color(col, 0.12 + 0.08 * tw))
			Prim.fill(ci, PackedVector2Array([c + Vector2(-4.5, 6) * s, c + Vector2(-6.5, -1) * s, c + Vector2(-4, -4) * s, c + Vector2(-2, 6) * s]), col.darkened(0.25))
			Prim.fill(ci, PackedVector2Array([c + Vector2(0, -8) * s, c + Vector2(4.0, -1) * s, c + Vector2(2.5, 6) * s, c + Vector2(-2.5, 6) * s, c + Vector2(-3.5, -1) * s]), col)
			Prim.fill(ci, PackedVector2Array([c + Vector2(0, -8) * s, c + Vector2(4.0, -1) * s, c + Vector2(0.5, 1) * s]), col.lightened(0.55))
			Prim.fill(ci, PackedVector2Array([c + Vector2(4.5, 6) * s, c + Vector2(6.5, 1) * s, c + Vector2(4.5, -2) * s, c + Vector2(3, 6) * s]), col.darkened(0.1))
			if tw > 0.7:
				ci.draw_line(c + Vector2(-2.2, -6) * s, c + Vector2(1.2, -6) * s, Color(1, 1, 1, tw), maxf(0.8, 0.6 * s))
				ci.draw_line(c + Vector2(-0.5, -7.7) * s, c + Vector2(-0.5, -4.3) * s, Color(1, 1, 1, tw), maxf(0.8, 0.6 * s))
		"gold":    # shiny nuggets with a glint
			Prim.disc(ci, c, 8.0 * s, Color(col, 0.1))
			Prim.disc(ci, c + Vector2(-2.5, 1.8) * s, 4.2 * s, col.darkened(0.3))
			Prim.disc(ci, c + Vector2(-3.0, 1.2) * s, 3.2 * s, col.darkened(0.1))
			Prim.disc(ci, c + Vector2(2.8, 0.8) * s, 3.6 * s, col.darkened(0.15))
			Prim.disc(ci, c + Vector2(2.4, 0.2) * s, 2.7 * s, col)
			Prim.disc(ci, c + Vector2(0.4, -3.0) * s, 2.8 * s, col.lightened(0.2))
			Prim.disc(ci, c + Vector2(-0.4, -3.8) * s, 1.0 * s, Color(1, 1, 0.9, 0.85))
			if tw > 0.75:
				var g := c + Vector2(3.2, -1.2) * s
				ci.draw_line(g - Vector2(2.5, 0) * s, g + Vector2(2.5, 0) * s, Color(1, 1, 1, tw), maxf(0.8, 0.6 * s))
				ci.draw_line(g - Vector2(0, 2.5) * s, g + Vector2(0, 2.5) * s, Color(1, 1, 1, tw), maxf(0.8, 0.6 * s))
		_:         # alien alloy: a glowing hexagon with circuit lines
			var pulse := 0.6 + 0.4 * sin(t * 4.0)
			Prim.disc(ci, c, 8.5 * s, Color(col, 0.15 * pulse))
			var hx := PackedVector2Array()
			var hi := PackedVector2Array()
			for i in 6:
				hx.append(c + Vector2.from_angle(i * TAU / 6.0 + PI / 6.0) * 6.8 * s)
				hi.append(c + Vector2.from_angle(i * TAU / 6.0 + PI / 6.0) * 4.6 * s)
			Prim.fill(ci, hx, col.darkened(0.45))
			Prim.fill(ci, hi, col.darkened(0.1))
			for i in 3:
				var a := i * TAU / 3.0 + PI / 2.0
				ci.draw_line(c + Vector2.from_angle(a) * 1.6 * s, c + Vector2.from_angle(a) * 4.4 * s, Color(col.lightened(0.6), pulse), maxf(0.8, 0.7 * s))
			Prim.disc(ci, c, 1.8 * s, Color(1, 0.9, 1, pulse))


# ---------------------------------------------------------------------
# UI helpers: text, panels, buttons, bars and small icons (used by the HUD and the satellite view)
# ---------------------------------------------------------------------
var on_panel: bool = false   # drawing the panels or the shop right now (hud.gd)

func text(ci: CanvasItem, pos: Vector2, s: String, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	if opt_quality > 0 or fs > 14 or not on_panel:   # Low: small text on a dark panel has no edge, which halves its cost
		var outline: int = maxi(3, fs / 5)
		ci.draw_string_outline(font, pos, s, align, width, fs, outline, Color(0, 0, 0, 0.75 * col.a))
	ci.draw_string(font, pos, s, align, width, fs, col)


func ctext(ci: CanvasItem, pos: Vector2, s: String, fs: int, col: Color) -> void:
	text(ci, pos - Vector2(800, 0), s, fs, col, HORIZONTAL_ALIGNMENT_CENTER, 1600.0)


## A dark box. It also stops clicks from going through to the world.
## Panels and buttons are built once into a mesh for each size and state, then reused,
## so a whole detailed panel costs one draw instead of dozens.
var ui_mesh_cache: Dictionary = {}
var ui_mesh_old: Dictionary = {}   # the cache before the last clean-out: pictures on screen may still use those


## A line as two triangles in the mesh builder.
func mb_line(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var n := (b - a).normalized().orthogonal() * w * 0.5
	mb_v.append_array(PackedVector2Array([a + n, b + n, b - n, a + n, b - n, a - n]))
	mb_c.append_array(PackedColorArray([col, col, col, col, col, col]))


func mb_rect(r: Rect2, col: Color) -> void:
	mb_v.append_array(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, r.position, r.end, Vector2(r.position.x, r.end.y)]))
	mb_c.append_array(PackedColorArray([col, col, col, col, col, col]))


func mb_hline(x0: float, x1: float, y: float, w: float, col: Color) -> void:
	mb_rect(Rect2(x0, y - w * 0.5, x1 - x0, w), col)


func mb_vline(x: float, y0: float, y1: float, w: float, col: Color) -> void:
	mb_rect(Rect2(x - w * 0.5, y0, w, y1 - y0), col)


func mb_frame(r: Rect2, w: float, col: Color) -> void:
	mb_rect(Rect2(r.position, Vector2(r.size.x, w)), col)
	mb_rect(Rect2(r.position.x, r.end.y - w, r.size.x, w), col)
	mb_rect(Rect2(r.position.x, r.position.y + w, w, r.size.y - 2 * w), col)
	mb_rect(Rect2(r.end.x - w, r.position.y + w, w, r.size.y - 2 * w), col)


func cached_ui(ci: CanvasItem, key: String, build: Callable) -> void:
	var m: ArrayMesh = ui_mesh_cache.get(key)
	if m == null:
		if ui_mesh_cache.size() > 400:
			ui_mesh_old = ui_mesh_cache
			ui_mesh_cache = {}
		build.call()
		m = mb_take()
		ui_mesh_cache[key] = m
	if m != null:
		ci.draw_mesh(m, null)


func panel(ci: CanvasItem, r: Rect2, a := 0.8) -> void:
	cached_ui(ci, "p%s|%.2f|%s" % [r, a, opt_quality == 0], build_panel.bind(r, a))
	ui_buttons.append({"r": r, "id": "block", "arg": null, "on": false})


## A solid metal console: hard drop shadow, bevelled gunmetal frame with screws, and a dark
## screen inset into it. Everything has crisp edges (no see-through glass, so nothing looks smudged).
func build_panel(r: Rect2, a: float) -> void:
	var fw := clampf(minf(r.size.x, r.size.y) * 0.05, 3.0, 6.0)
	if opt_quality == 0:   # Low: a plain frame and screen, so nothing is painted over and over
		mb_rect(r, Color(0.2, 0.22, 0.27))
		mb_hline(r.position.x, r.end.x, r.position.y + 0.5, 1.0, Color(0.55, 0.6, 0.68))
		mb_rect(r.grow(-fw), Color(0.042, 0.055, 0.09))
		return
	mb_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.45))
	mb_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.35))
	mb_rect(r, Color(0.17, 0.19, 0.23))
	var y := r.position.y + 1.0
	while y < r.end.y:   # brushed metal lines
		mb_hline(r.position.x, r.end.x, y, 1.0, Color(1, 1, 1, 0.025))
		y += 4.0
	mb_hline(r.position.x, r.end.x, r.position.y + 0.5, 1.0, Color(0.55, 0.6, 0.68))
	mb_vline(r.position.x + 0.5, r.position.y, r.end.y, 1.0, Color(0.42, 0.46, 0.53))
	mb_hline(r.position.x, r.end.x, r.end.y - 0.5, 1.0, Color(0.05, 0.06, 0.08))
	mb_vline(r.end.x - 0.5, r.position.y, r.end.y, 1.0, Color(0.07, 0.08, 0.1))
	var sr := r.grow(-fw)
	mb_rect(sr.grow(1.0), Color(0.03, 0.035, 0.05))
	var bands := 8
	for j in bands:
		var bh := sr.size.y / bands
		var l := 0.028 - j * 0.0032
		mb_rect(Rect2(sr.position.x, sr.position.y + j * bh, sr.size.x, bh + 0.5), Color(0.035 + l * 0.5, 0.045 + l * 0.7, 0.075 + l, maxf(a, 0.97)))
	var gx := sr.position.x + 24.0
	while gx < sr.end.x:
		mb_vline(gx, sr.position.y, sr.end.y, 1.0, Color(0.5, 0.7, 1.0, 0.025))
		gx += 24.0
	var gy := sr.position.y + 24.0
	while gy < sr.end.y:
		mb_hline(sr.position.x, sr.end.x, gy, 1.0, Color(0.5, 0.7, 1.0, 0.025))
		gy += 24.0
	mb_hline(sr.position.x, sr.end.x, sr.position.y + 1.0, 2.0, Color(0, 0, 0, 0.7))
	mb_vline(sr.position.x + 0.5, sr.position.y, sr.end.y, 1.0, Color(0, 0, 0, 0.5))
	mb_hline(sr.position.x, sr.end.x, sr.end.y - 0.5, 1.0, Color(0.6, 0.7, 0.85, 0.18))
	var gw := minf(sr.size.x * 0.35, 220.0)
	var gh := minf(sr.size.y, 90.0)
	mb_poly(PackedVector2Array([sr.position + Vector2(0, 2), sr.position + Vector2(gw, 2), sr.position + Vector2(gw * 0.55, gh), sr.position + Vector2(0, gh)]), Color(1, 1, 1, 0.022))
	if fw >= 4.5 and r.size.x > 120.0 and r.size.y > 60.0:
		for cpos in [r.position + Vector2(fw * 0.5 + 4.0, fw * 0.5 + 0.5), Vector2(r.end.x - fw * 0.5 - 4.0, r.position.y + fw * 0.5 + 0.5),
				Vector2(r.position.x + fw * 0.5 + 4.0, r.end.y - fw * 0.5 - 0.5), r.end - Vector2(fw * 0.5 + 4.0, fw * 0.5 + 0.5)]:
			var cp: Vector2 = cpos
			mb_disc(cp, 2.4, Color(0.08, 0.09, 0.11), 10)
			mb_disc(cp - Vector2(0.3, 0.3), 1.9, Color(0.62, 0.66, 0.72), 10)
			mb_line(cp + Vector2(-1.3, 1.0), cp + Vector2(1.3, -1.0), 0.9, Color(0.2, 0.22, 0.26))
	var c := minf(12.0, minf(sr.size.x, sr.size.y) * 0.25)
	var bc := Color(1.0, 0.78, 0.35, 0.6)
	for corner in [sr.position + Vector2(3, 3), Vector2(sr.end.x - 3, sr.position.y + 3), sr.end - Vector2(3, 3), Vector2(sr.position.x + 3, sr.end.y - 3)]:
		var cv: Vector2 = corner
		var sx := 1.0 if cv.x < sr.get_center().x else -1.0
		var sy := 1.0 if cv.y < sr.get_center().y else -1.0
		mb_rect(Rect2(cv - Vector2(0, 1), Vector2(c * sx, 2)).abs(), bc)
		mb_rect(Rect2(cv - Vector2(1, 0), Vector2(2, c * sy)).abs(), bc)


## A physical push button: bevelled cap in the accent color, lit top edge, dark bottom lip.
## Hovering lights it up with a crisp outline; it looks pressed in while the mouse is down.
func button(ci: CanvasItem, r: Rect2, label: String, id: String, arg = null, on := true, accent := Color("5c6bc0"), fs := 15) -> void:
	var hov := on and r.has_point(mouse)
	var down := hov and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var st := (1 if on else 0) + (2 if hov else 0) + (4 if down else 0)
	cached_ui(ci, "b%s|%s|%d" % [r, accent.to_html(), st], build_button.bind(r, accent, on, hov, down))
	var cap := r if not down else Rect2(r.position + Vector2(0, 1.5), r.size - Vector2(0, 1.5))
	if label != "":
		var ly := cap.position.y + cap.size.y * 0.5 + fs * 0.36 - (1.0 if not down else 0.0)
		if opt_quality > 0:
			ctext(ci, Vector2(cap.get_center().x, ly + 1.0), label, fs, Color(0, 0, 0, 0.55))   # engraved shadow
		ctext(ci, Vector2(cap.get_center().x, ly), label, fs, Color.WHITE if on else Color(1, 1, 1, 0.4))
	ui_buttons.append({"r": r, "id": id, "arg": arg, "on": on})


func build_button(r: Rect2, accent: Color, on: bool, hov: bool, down: bool) -> void:
	var base := accent.darkened(0.55) if on else Color(0.13, 0.14, 0.17)
	if hov:
		base = accent.darkened(0.3)
	if hov:
		mb_frame(r.grow(3.0), 1.0, Color(accent.lightened(0.4), 0.8))
	mb_rect(r.grow(1.0), Color(0.02, 0.02, 0.03))
	var cap := r if not down else Rect2(r.position + Vector2(0, 1.5), r.size - Vector2(0, 1.5))
	var bands := 5
	for j in bands:
		var bh := cap.size.y / bands
		var f := float(j) / (bands - 1)
		mb_rect(Rect2(cap.position.x, cap.position.y + j * bh, cap.size.x, bh + 0.5), base.lightened(0.14 * (1.0 - f)).darkened(0.12 * f))
	if not down:
		mb_rect(Rect2(cap.position.x, cap.end.y - 3.0, cap.size.x, 3.0), base.darkened(0.45))
	mb_hline(cap.position.x + 1, cap.end.x - 1, cap.position.y + 1.5, 1.0, Color(1, 1, 1, 0.3 if on else 0.08))
	mb_vline(cap.position.x + 1.5, cap.position.y + 1, cap.end.y - 3, 1.0, Color(1, 1, 1, 0.12 if on else 0.04))
	mb_frame(cap, 2.0 if hov else 1.5, accent.lightened(0.25) if hov else (accent.darkened(0.1) if on else Color(1, 1, 1, 0.12)))


## A gauge sunk into the panel: recessed track, glossy fill with a lit top, segment ticks and a end cap.
func bar(ci: CanvasItem, r: Rect2, frac: float, col: Color) -> void:
	ci.draw_rect(r.grow(1.0), Color(0.3, 0.34, 0.4))
	ci.draw_rect(r, Color(0.02, 0.025, 0.035))
	ci.draw_line(r.position, Vector2(r.end.x, r.position.y), Color(0, 0, 0, 0.9), 1.0)
	var w := r.size.x * clampf(frac, 0.0, 1.0)
	if w > 0.5:
		var fr := Rect2(r.position + Vector2(0, 1), Vector2(w, r.size.y - 1))
		ci.draw_rect(fr, col.darkened(0.25))
		ci.draw_rect(Rect2(fr.position, Vector2(w, fr.size.y * 0.55)), col)
		ci.draw_rect(Rect2(fr.position, Vector2(w, maxf(1.0, fr.size.y * 0.2))), col.lightened(0.35))
		ci.draw_line(Vector2(fr.end.x, fr.position.y), Vector2(fr.end.x, fr.end.y), col.lightened(0.6), 1.0)
		if w > 8.0:
			var sx := r.position.x + fposmod(t * 0.35, 1.0) * w
			ci.draw_rect(Rect2(sx, fr.position.y, minf(6.0, r.position.x + w - sx), fr.size.y * 0.55), Color(1, 1, 1, 0.22))
	var n := int(r.size.x / 18.0)
	if n > 1:
		var ticks := PackedVector2Array()
		for k in range(1, n):
			var x := floorf(r.position.x + k * r.size.x / n) + 0.5
			ticks.append_array(PackedVector2Array([Vector2(x, r.position.y + 1), Vector2(x, r.end.y)]))
		ci.draw_multiline(ticks, Color(0, 0, 0, 0.45), 1.0)
	ci.draw_line(Vector2(r.position.x, r.end.y), r.end, Color(1, 1, 1, 0.15), 1.0)


func hp_col(f: float) -> Color:
	return Color("66bb6a").lerp(Color("ef5350"), 1.0 - f)


func bolt(ci: CanvasItem, pos: Vector2, s: float, col: Color) -> void:
	poly(ci, [pos + Vector2(2, -10) * s, pos + Vector2(-6, 2) * s, pos + Vector2(0, 2) * s,
		pos + Vector2(-2, 10) * s, pos + Vector2(6, -2) * s, pos + Vector2(0, -2) * s], col)


func apple(ci: CanvasItem, pos: Vector2, s: float) -> void:
	Prim.disc(ci, pos + Vector2(-2.5, 1) * s, 5.5 * s, Color("e53935"))
	Prim.disc(ci, pos + Vector2(2.5, 1) * s, 5.5 * s, Color("e53935"))
	Prim.disc(ci, pos + Vector2(-3, -1) * s, 1.8 * s, Color(1, 1, 1, 0.5))
	ci.draw_line(pos + Vector2(0, -4) * s, pos + Vector2(1, -8) * s, Color("6d4c41"), 1.5 * s)
	ell(ci, pos + Vector2(4, -7) * s, 3.0 * s, 1.5 * s, Color("7cb342"), 8)


func ore_icon(ci: CanvasItem, pos: Vector2, s: float) -> void:
	poly(ci, [pos + Vector2(-7, 2) * s, pos + Vector2(-4, -6) * s, pos + Vector2(3, -7) * s, pos + Vector2(8, -1) * s, pos + Vector2(5, 6) * s, pos + Vector2(-3, 7) * s], Color("5d554e"))
	poly(ci, [pos + Vector2(-5, 1) * s, pos + Vector2(-3, -5) * s, pos + Vector2(3, -6) * s, pos + Vector2(6, -1) * s, pos + Vector2(2, 2) * s], Color("8d8478"))
	poly(ci, [pos + Vector2(-3, -5) * s, pos + Vector2(3, -6) * s, pos + Vector2(1, -3) * s], Color("b0a69b"))
	Prim.disc(ci, pos + Vector2(2, 2) * s, 1.8 * s, Color("ffd54f"))
	Prim.disc(ci, pos + Vector2(-3, 3) * s, 1.2 * s, Color("80deea"))
	Prim.disc(ci, pos + Vector2(1.5, 1.4) * s, 0.6 * s, Color(1, 1, 1, 0.8))


func arrow_icon(ci: CanvasItem, c: Vector2, s: float, up: bool, col: Color) -> void:
	var d := -1.0 if up else 1.0
	poly(ci, [c + Vector2(0, 9 * d) * s, c + Vector2(-8, 0) * s, c + Vector2(8, 0) * s], col)
	var y0 := 0.0 if up else -8.0
	ci.draw_rect(Rect2(c + Vector2(-3, y0) * s, Vector2(6, 8) * s), col)


func draw_padlock(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_arc(c + Vector2(0, -3) * s, 5.0 * s, PI, TAU, 12, col, 2.4 * s, true)
	ci.draw_rect(Rect2(c + Vector2(-7.5, -3) * s, Vector2(15, 12) * s), col)
	Prim.disc(ci, c + Vector2(0, 2) * s, 1.9 * s, Color("263238"))
	ci.draw_rect(Rect2(c + Vector2(-0.9, 2) * s, Vector2(1.8, 4) * s), Color("263238"))
