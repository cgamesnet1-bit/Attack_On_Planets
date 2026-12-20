extends RefCounted
## All the hand-drawn art for Attack On Planets: aliens, buildings, ships, space rocks, satellites and icons.
## Everything is drawn with code (no image files), so it stays sharp at any zoom.
## Each function draws into a CanvasItem `ci` using a Transform2D `xf` that places, rotates and scales it.

const METAL := Color(0.56, 0.59, 0.64)
const METAL_DARK := Color(0.30, 0.32, 0.36)
const METAL_LIGHT := Color(0.78, 0.81, 0.85)
const HAZARD := Color(0.98, 0.78, 0.12)
const GLASS := Color(0.55, 0.85, 1.0)
const WINDOW := Color(1.0, 0.86, 0.45)


static func sh(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)


static func with_a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


static func hash1(n: float) -> float:
	return fposmod(sin(n * 127.1 + 11.7) * 43758.5453, 1.0)


static func ellipse(c: Vector2, rx: float, ry: float, n: int = 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := i * TAU / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func arc_pts(c: Vector2, r: float, a0: float, a1: float, n: int = 12) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func rect_pts(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func poly_outline(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, col, w, true)


static func blink(t: float, rate: float, phase: float) -> float:
	return 1.0 if fposmod(t * rate + phase, 1.0) < 0.5 else 0.15


static func glow(ci: CanvasItem, p: Vector2, r: float, col: Color, strength: float = 1.0) -> void:
	for k in 4:
		var f := 1.0 + k * 0.7
		ci.draw_circle(p, r * f, with_a(col, col.a * 0.28 * strength / f))
	ci.draw_circle(p, r * 0.6, with_a(col.lerp(Color.WHITE, 0.5), col.a * strength))


static func rivets(ci: CanvasItem, pts: Array, col: Color, r: float = 0.6) -> void:
	for p in pts:
		ci.draw_circle(p, r, col)


static func hazard_strip(ci: CanvasItem, a: Vector2, b: Vector2, w: float, shade: float, seg: float = 3.0) -> void:
	var len := a.distance_to(b)
	var dir := (b - a) / len
	var n := int(len / seg)
	for i in n:
		var c := HAZARD if i % 2 == 0 else Color(0.12, 0.12, 0.12)
		ci.draw_line(a + dir * i * seg, a + dir * minf((i + 1) * seg, len), sh(c, shade), w)


# =====================================================================
# Aliens (origin at the feet, about 16 units tall, light comes from the upper left)
# =====================================================================
static func limb(ci: CanvasItem, a: Vector2, b: Vector2, w0: float, w1: float, col: Color) -> void:
	var d := (b - a)
	if d.length() < 0.001:
		return
	var n := d.normalized().orthogonal()
	ci.draw_colored_polygon(PackedVector2Array([a + n * w0, b + n * w1, b - n * w1, a - n * w0]), col)
	ci.draw_circle(a, w0, col)
	ci.draw_circle(b, w1, col)


static func blob(c: Vector2, rx: float, ry_top: float, ry_bot: float, n: int = 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := i * TAU / n
		var ry := ry_bot if sin(a) > 0.0 else ry_top
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func shaded_blob(ci: CanvasItem, c: Vector2, rx: float, ry_top: float, ry_bot: float, col: Color, shade: float, outline: bool = true) -> void:
	var dark := sh(col.darkened(0.45), shade)
	var mid := sh(col, shade)
	var light := sh(col.lightened(0.3), shade)
	var base := blob(c, rx, ry_top, ry_bot)
	ci.draw_colored_polygon(base, dark)
	ci.draw_colored_polygon(blob(c + Vector2(-rx * 0.08, -ry_top * 0.08), rx * 0.88, ry_top * 0.88, ry_bot * 0.84), mid)
	ci.draw_colored_polygon(blob(c + Vector2(-rx * 0.3, -ry_top * 0.32), rx * 0.42, ry_top * 0.38, ry_bot * 0.3, 14), with_a(light, 0.7))
	if outline:
		poly_outline(ci, base, sh(col.darkened(0.7), shade), 0.35)


static func draw_alien(ci: CanvasItem, xf: Transform2D, role: String, col: Color, t: float, walking: bool,
		blinking: bool, facing: float, carrying: bool = false, shade: float = 1.0) -> void:
	ci.draw_set_transform_matrix(xf)
	if role == "grinder":
		role = "operator"
	var skin := col
	var skin_d := sh(col.darkened(0.45), shade)
	var skin_m := sh(col, shade)
	var skin_l := sh(col.lightened(0.35), shade)
	var line := sh(col.darkened(0.72), shade)
	var bob := absf(sin(t * 9.0)) * 0.8 if walking else sin(t * 2.0) * 0.25
	var stp := sin(t * 9.0) if walking else 0.0
	var by := -6.4 - bob
	var hy := by - 6.2
	var cloth: Color = {"pilot": Color(0.22, 0.3, 0.45), "operator": Color(0.95, 0.5, 0.08), "farmer": Color(0.22, 0.42, 0.75),
			"engineer": Color(0.95, 0.55, 0.1), "explorer": Color(0.45, 0.5, 0.42)}.get(role, Color(0.4, 0.4, 0.45))
	var boot: Color = {"pilot": Color(0.15, 0.13, 0.12), "operator": Color(0.18, 0.18, 0.2), "farmer": Color(0.45, 0.28, 0.14),
			"engineer": Color(0.3, 0.32, 0.36), "explorer": Color(0.35, 0.27, 0.18)}.get(role, Color(0.2, 0.2, 0.2))

	# ground shadow
	ci.draw_colored_polygon(ellipse(Vector2(0.4, 0.25), 5.0, 1.3, 14), Color(0, 0, 0, 0.35))
	# backpack (behind everything)
	if role == "explorer" or role == "pilot":
		var bp := Rect2(-3.6, by - 2.8, 7.2, 5.6)
		ci.draw_rect(bp, sh(Color(0.36, 0.33, 0.3) if role == "explorer" else Color(0.3, 0.34, 0.4), shade))
		ci.draw_rect(Rect2(bp.position, Vector2(bp.size.x, 1.2)), sh(Color(0.5, 0.48, 0.45), shade))
		if role == "pilot":
			ci.draw_circle(Vector2(-2.4, by + 2.6), 0.9, sh(Color(0.75, 0.78, 0.82), shade))
			ci.draw_circle(Vector2(2.4, by + 2.6), 0.9, sh(Color(0.75, 0.78, 0.82), shade))

	# legs with knees, and boots
	for side in [-1.0, 1.0]:
		var swing: float = stp * side
		var hip := Vector2(side * 1.5, by + 2.4)
		var foot := Vector2(side * 1.8 + swing * 1.4, -0.9)
		var knee := (hip + foot) * 0.5 + Vector2(0.5 * absf(swing) + 0.2, 0)
		limb(ci, hip, knee, 0.95, 0.8, skin_d)
		limb(ci, knee, foot, 0.8, 0.7, skin_d)
		var bt := sh(boot, shade)
		var bpts := PackedVector2Array([foot + Vector2(-1.3, -1.3), foot + Vector2(1.1, -1.3), foot + Vector2(2.2 * signf(side + 0.01) * 0.0 + 1.9, 0.2), foot + Vector2(1.8, 0.9), foot + Vector2(-1.4, 0.9), foot + Vector2(-1.6, -0.2)])
		ci.draw_colored_polygon(bpts, bt)
		ci.draw_line(foot + Vector2(-1.4, 0.75), foot + Vector2(1.8, 0.75), sh(boot.darkened(0.5), shade), 0.35)
		ci.draw_line(foot + Vector2(-0.9, -1.0), foot + Vector2(0.6, -1.0), sh(boot.lightened(0.3), shade), 0.3)
		if role == "operator":
			ci.draw_circle(foot + Vector2(1.3, 0.0), 0.6, sh(Color(1.0, 0.8, 0.1), shade))

	# body: shaded pear shape
	shaded_blob(ci, Vector2(0, by), 3.3, 3.2, 3.7, skin, shade)
	ci.draw_colored_polygon(blob(Vector2(0.3, by + 0.9), 1.9, 1.8, 2.1, 14), with_a(skin_l, 0.45))
	for k in 3:
		ci.draw_circle(Vector2(-1.9 + k * 1.6, by - 1.6 + (k % 2) * 0.6), 0.32, with_a(skin_d, 0.6))

	# clothes
	var cl := sh(cloth, shade)
	var cl_d := sh(cloth.darkened(0.35), shade)
	var cl_l := sh(cloth.lightened(0.25), shade)
	match role:
		"pilot":   # flight suit with zipper, patch and belt
			var suit := blob(Vector2(0, by + 0.3), 3.15, 2.9, 3.4)
			ci.draw_colored_polygon(suit, cl)
			ci.draw_colored_polygon(blob(Vector2(1.2, by + 0.8), 1.6, 2.2, 2.6, 12), cl_d)
			ci.draw_line(Vector2(0, by - 2.4), Vector2(0, by + 3.2), sh(Color(0.8, 0.82, 0.86), shade), 0.3)
			ci.draw_rect(Rect2(-3.0, by + 1.3, 6.0, 0.8), sh(Color(0.25, 0.2, 0.15), shade))
			ci.draw_rect(Rect2(-0.5, by + 1.25, 1.0, 0.9), sh(Color(0.85, 0.75, 0.35), shade))
			ci.draw_circle(Vector2(-1.6, by - 0.8), 0.75, sh(Color(1.0, 0.8, 0.25), shade))
			ci.draw_circle(Vector2(-1.6, by - 0.8), 0.4, sh(Color(0.85, 0.25, 0.2), shade))
		"operator", "engineer":   # high-vis vest over a work shirt, tool belt
			ci.draw_colored_polygon(blob(Vector2(0, by + 0.3), 3.15, 2.9, 3.4), sh(Color(0.3, 0.33, 0.38) if role == "engineer" else Color(0.35, 0.3, 0.28), shade))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.9, by - 1.6), Vector2(-0.7, by - 2.6), Vector2(-0.6, by + 2.9), Vector2(-2.8, by + 2.4)]), cl)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(2.9, by - 1.6), Vector2(0.7, by - 2.6), Vector2(0.6, by + 2.9), Vector2(2.8, by + 2.4)]), cl_d)
			for yy in [by - 0.2, by + 1.3]:
				ci.draw_line(Vector2(-2.8, yy), Vector2(-0.7, yy), sh(Color(0.95, 0.95, 0.85), shade), 0.45)
				ci.draw_line(Vector2(0.7, yy), Vector2(2.8, yy), sh(Color(0.85, 0.85, 0.75), shade), 0.45)
			ci.draw_rect(Rect2(-3.1, by + 2.2, 6.2, 0.9), sh(Color(0.35, 0.25, 0.15), shade))
			ci.draw_rect(Rect2(-0.55, by + 2.15, 1.1, 1.0), sh(Color(0.85, 0.8, 0.5), shade))
			ci.draw_rect(Rect2(1.4, by + 2.4, 1.0, 1.6), sh(Color(0.6, 0.62, 0.66), shade))
			ci.draw_rect(Rect2(-2.5, by + 2.4, 0.8, 1.3), sh(Color(0.85, 0.3, 0.2), shade))
		"farmer":  # denim overalls with straps, pocket and buttons, plaid shirt
			ci.draw_colored_polygon(blob(Vector2(0, by - 0.4), 3.1, 2.6, 2.0), sh(Color(0.75, 0.25, 0.2), shade))
			for k in 3:
				ci.draw_line(Vector2(-2.6 + k * 2.4, by - 2.6), Vector2(-2.6 + k * 2.4, by + 0.6), sh(Color(0.55, 0.15, 0.12), shade), 0.3)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.5, by - 0.6), Vector2(2.5, by - 0.6), Vector2(3.0, by + 3.0), Vector2(-3.0, by + 3.0)]), cl)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0.4, by - 0.6), Vector2(2.5, by - 0.6), Vector2(3.0, by + 3.0), Vector2(0.6, by + 3.0)]), cl_d)
			ci.draw_line(Vector2(-1.8, by - 0.6), Vector2(-1.4, by - 2.9), cl, 0.75)
			ci.draw_line(Vector2(1.8, by - 0.6), Vector2(1.4, by - 2.9), cl, 0.75)
			ci.draw_circle(Vector2(-1.8, by - 0.5), 0.35, sh(Color(0.9, 0.8, 0.4), shade))
			ci.draw_circle(Vector2(1.8, by - 0.5), 0.35, sh(Color(0.9, 0.8, 0.4), shade))
			ci.draw_rect(Rect2(-1.1, by + 0.1, 2.2, 1.4), cl_l, false, 0.3)
			ci.draw_line(Vector2(-3.0, by + 2.95), Vector2(3.0, by + 2.95), sh(Color(0.85, 0.7, 0.4), shade), 0.25)
		"explorer":
			ci.draw_colored_polygon(blob(Vector2(0, by + 0.3), 3.15, 2.9, 3.4), cl)
			ci.draw_line(Vector2(-2.6, by - 2.0), Vector2(2.4, by + 2.4), sh(Color(0.35, 0.27, 0.18), shade), 0.7)
			ci.draw_rect(Rect2(0.6, by + 0.4, 1.6, 1.4), cl_d)

	# arms with sleeves and three-fingered hands
	var sw := sin(t * 9.0 + PI) * 1.3 if walking else sin(t * 1.6) * 0.4
	var sleeve := cl if role != "farmer" else sh(Color(0.75, 0.25, 0.2), shade)
	for side in [-1.0, 1.0]:
		var sh0 := Vector2(side * 2.7, by - 1.6)
		var hand: Vector2
		if carrying:
			hand = Vector2(side * 2.6, by - 4.2)
		else:
			hand = Vector2(side * 4.5, by + 1.7 + sw * side)
		var elbow := (sh0 + hand) * 0.5 + Vector2(side * 0.7, 0.2)
		limb(ci, sh0, elbow, 0.9, 0.75, sleeve)
		limb(ci, elbow, hand, 0.7, 0.6, skin_m)
		ci.draw_circle(hand, 0.85, skin_l)
		for f in 3:
			var fd := Vector2.from_angle(PI / 2.0 + (f - 1) * 0.55 + (0.0 if side > 0 else 0.0)) * 0.95
			ci.draw_circle(hand + fd, 0.32, skin_m)
	if carrying:
		ci.draw_rect(Rect2(-3.0, by - 6.8, 6.0, 3.2), sh(Color(0.62, 0.45, 0.25), shade))
		ci.draw_rect(Rect2(-3.0, by - 6.8, 6.0, 0.7), sh(Color(0.75, 0.56, 0.32), shade))
		ci.draw_line(Vector2(-1.0, by - 6.8), Vector2(-1.0, by - 3.6), sh(Color(0.45, 0.32, 0.17), shade), 0.3)
		ci.draw_line(Vector2(1.0, by - 6.8), Vector2(1.0, by - 3.6), sh(Color(0.45, 0.32, 0.17), shade), 0.3)
		ci.draw_circle(Vector2(-1.2, by - 7.1), 0.9, sh(Color(0.4, 0.85, 0.3), shade))
		ci.draw_circle(Vector2(0.9, by - 7.2), 0.9, sh(Color(0.95, 0.3, 0.25), shade))
		ci.draw_circle(Vector2(0.6, by - 7.5), 0.3, Color(1, 1, 1, 0.6))
	else:
		var hr := Vector2(4.5, by + 1.7 - sw)
		var hl := Vector2(-4.5, by + 1.7 + sw)
		if role == "farmer":
			ci.draw_line(hr + Vector2(0.2, 2.0), hr + Vector2(0.8, -5.5), sh(Color(0.55, 0.4, 0.22), shade), 0.55)
			for k in 3:
				ci.draw_line(hr + Vector2(0.2 + k * 0.5, -5.5), hr + Vector2(0.2 + k * 0.5, -7.2), sh(METAL_LIGHT, shade), 0.3)
			ci.draw_line(hr + Vector2(0.1, -5.5), hr + Vector2(1.4, -5.5), sh(METAL_LIGHT, shade), 0.3)
		elif role == "operator":
			ci.draw_line(hl, hl + Vector2(-1.6, -2.8), sh(METAL_LIGHT, shade), 0.7)
			ci.draw_rect(Rect2(hl + Vector2(-2.6, -4.0), Vector2(2.2, 1.4)), sh(Color(0.5, 0.52, 0.56), shade))
		elif role == "engineer":
			var wt := hr + Vector2(1.0, -3.4)
			ci.draw_line(hr, wt, sh(METAL_LIGHT, shade), 0.75)
			ci.draw_arc(wt, 1.0, 0.6, TAU - 0.6, 8, sh(METAL_LIGHT, shade), 0.6)
		elif role == "pilot":
			ci.draw_rect(Rect2(hl + Vector2(-1.2, -0.2), Vector2(2.0, 2.6)), sh(Color(0.2, 0.22, 0.25), shade))
			ci.draw_rect(Rect2(hl + Vector2(-0.9, 0.1), Vector2(1.4, 1.2)), Color(0.3, 0.9, 1.0, 0.8))

	# head
	shaded_blob(ci, Vector2(0, hy), 4.1, 3.9, 3.5, skin, shade)
	ci.draw_circle(Vector2(-1.6, hy - 1.9), 1.0, Color(1, 1, 1, 0.22 * shade))
	for k in 3:
		ci.draw_circle(Vector2(1.6 + k * 0.6, hy - 2.6 + k * 0.5), 0.28, with_a(skin_d, 0.55))
	# antennae: curved stalks with glowing bulbs
	var wob := sin(t * 3.0) * 0.5
	for side in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for k in 5:
			var f := k / 4.0
			pts.append(Vector2(side * (1.1 + f * 1.8) + wob * f * f, hy - 3.4 - f * 3.4 + f * f * 0.4))
		ci.draw_polyline(pts, skin_d, 0.75, true)
		ci.draw_polyline(pts, skin_m, 0.35, true)
		var tip: Vector2 = pts[4]
		var g := 0.6 + 0.4 * sin(t * 4.0 + side)
		ci.draw_circle(tip, 1.6, Color(1.0, 1.0, 0.6, 0.18 * g))
		ci.draw_circle(tip, 0.95, sh(col.lightened(0.5), shade))
		ci.draw_circle(tip, 0.6, Color(1.0, 1.0, 0.7, 0.6 + 0.4 * g))
		ci.draw_circle(tip + Vector2(-0.3, -0.3), 0.22, Color.WHITE)
	# eyes: whites, coloured iris, pupil, two shines, eyelids
	var look := clampf(facing, -1.0, 1.0) * 0.4
	var iris: Color = {"pilot": Color(0.3, 0.55, 0.95), "operator": Color(0.55, 0.35, 0.15), "farmer": Color(0.3, 0.6, 0.25),
			"engineer": Color(0.6, 0.3, 0.8), "explorer": Color(0.2, 0.6, 0.6)}.get(role, Color(0.3, 0.4, 0.6))
	for side in [-1.0, 1.0]:
		var ec := Vector2(side * 1.5, hy - 0.2)
		if blinking:
			ci.draw_arc(ec + Vector2(0, -0.4), 1.2, 0.3, PI - 0.3, 8, line, 0.45)
			for k in 2:
				ci.draw_line(ec + Vector2(-0.6 + k * 1.2, 0.5), ec + Vector2(-0.8 + k * 1.6, 1.0), line, 0.25)
		else:
			ci.draw_colored_polygon(ellipse(ec, 1.35, 1.55, 14), Color(0.98, 0.98, 1.0))
			ci.draw_arc(ec, 1.4, PI * 1.05, PI * 1.95, 8, line, 0.35)
			var ic := ec + Vector2(look, 0.15)
			ci.draw_circle(ic, 0.85, iris)
			ci.draw_circle(ic + Vector2(0.1, 0.1), 0.6, iris.darkened(0.3))
			ci.draw_circle(ic, 0.45, Color(0.04, 0.04, 0.08))
			ci.draw_circle(ic + Vector2(-0.35, -0.4), 0.28, Color.WHITE)
			ci.draw_circle(ic + Vector2(0.3, 0.35), 0.12, Color(1, 1, 1, 0.8))
			ci.draw_arc(ec, 1.5, PI * 1.1, PI * 1.9, 8, with_a(skin_d, 0.8), 0.5)
	# mouth and cheeks
	if walking:
		ci.draw_colored_polygon(ellipse(Vector2(0.2, hy + 1.7), 0.8, 0.55, 10), Color(0.25, 0.05, 0.1))
		ci.draw_colored_polygon(ellipse(Vector2(0.2, hy + 1.95), 0.45, 0.22, 8), Color(0.9, 0.4, 0.45))
	else:
		ci.draw_arc(Vector2(0.1, hy + 1.2), 1.1, 0.35, PI - 0.35, 8, Color(0.15, 0.05, 0.1, 0.9), 0.45)
	ci.draw_circle(Vector2(-2.6, hy + 1.0), 0.75, Color(1.0, 0.45, 0.55, 0.3))
	ci.draw_circle(Vector2(2.6, hy + 1.0), 0.75, Color(1.0, 0.45, 0.55, 0.3))

	# role headgear
	match role:
		"pilot":   # leather cap with goggles and a flying scarf
			var cap := PackedVector2Array()
			for i in 13:
				var a := PI + i * PI / 12.0
				cap.append(Vector2(0, hy - 1.4) + Vector2(cos(a) * 4.2, sin(a) * 2.9))
			ci.draw_colored_polygon(cap, sh(Color(0.42, 0.27, 0.15), shade))
			ci.draw_line(Vector2(0, hy - 4.2), Vector2(0, hy - 1.5), sh(Color(0.3, 0.18, 0.1), shade), 0.35)
			ci.draw_line(Vector2(-4.1, hy - 1.7), Vector2(4.1, hy - 1.7), Color(0.18, 0.12, 0.08), 0.9)
			for side in [-1.0, 1.0]:
				var gp := Vector2(side * 1.5, hy - 2.1)
				ci.draw_circle(gp, 1.25, sh(Color(0.55, 0.42, 0.25), shade))
				ci.draw_circle(gp, 0.95, Color(0.35, 0.75, 0.95, 0.9))
				ci.draw_circle(gp + Vector2(-0.35, -0.35), 0.3, Color(1, 1, 1, 0.9))
				ci.draw_arc(gp, 1.25, 0, TAU, 12, sh(Color(0.3, 0.22, 0.12), shade), 0.25)
			var flap := sin(t * 6.0) * 0.8
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-2.0, by - 3.2), Vector2(2.0, by - 3.2), Vector2(5.2, by - 2.6 + flap), Vector2(5.6, by - 1.9 + flap * 1.3), Vector2(4.4, by - 1.4 + flap)]), sh(Color(0.9, 0.18, 0.18), shade))
			ci.draw_line(Vector2(2.0, by - 2.9), Vector2(5.0, by - 2.2 + flap), sh(Color(0.65, 0.1, 0.1), shade), 0.3)
		"operator":  # hard hat with ridge, brim and headlamp
			var hat := PackedVector2Array()
			for i in 13:
				var a := PI + i * PI / 12.0
				hat.append(Vector2(0, hy - 1.3) + Vector2(cos(a) * 4.0, sin(a) * 3.7))
			ci.draw_colored_polygon(hat, sh(Color(1.0, 0.8, 0.1), shade))
			ci.draw_colored_polygon(ellipse(Vector2(-1.2, hy - 3.6), 1.4, 0.7, 10), Color(1, 1, 0.9, 0.45 * shade))
			ci.draw_line(Vector2(-4.8, hy - 1.3), Vector2(4.8, hy - 1.3), sh(Color(0.85, 0.62, 0.0), shade), 1.2)
			ci.draw_line(Vector2(0, hy - 5.0), Vector2(0, hy - 1.6), sh(Color(0.88, 0.66, 0.0), shade), 0.8)
			ci.draw_circle(Vector2(0, hy - 3.0), 0.9, sh(METAL_DARK, shade))
			ci.draw_circle(Vector2(0, hy - 3.0), 0.6, Color(1.0, 1.0, 0.8, 0.95))
			ci.draw_circle(Vector2(0, hy - 3.0), 1.6, Color(1.0, 1.0, 0.7, 0.15))
		"farmer":  # straw hat with weave lines and a band
			ci.draw_colored_polygon(ellipse(Vector2(0, hy - 2.7), 6.3, 1.6, 18), sh(Color(0.8, 0.64, 0.34), shade))
			ci.draw_colored_polygon(ellipse(Vector2(-0.3, hy - 2.9), 5.6, 1.1, 18), sh(Color(0.9, 0.76, 0.45), shade))
			ci.draw_colored_polygon(blob(Vector2(0, hy - 3.9), 3.1, 2.0, 0.9, 16), sh(Color(0.94, 0.82, 0.52), shade))
			ci.draw_line(Vector2(-3.0, hy - 3.2), Vector2(3.0, hy - 3.2), sh(Color(0.8, 0.2, 0.15), shade), 0.75)
			for k in 7:
				var x := -5.0 + k * 1.65
				ci.draw_line(Vector2(x, hy - 2.2), Vector2(x + 0.5, hy - 3.1), sh(Color(0.7, 0.55, 0.28), shade), 0.18)
			ci.draw_line(Vector2(3.5, hy - 3.6), Vector2(4.6, hy - 5.4), sh(Color(0.4, 0.7, 0.3), shade), 0.3)
		"engineer":  # welding goggles pushed up, headlamp spark
			ci.draw_line(Vector2(-4.1, hy - 2.4), Vector2(4.1, hy - 2.4), Color(0.22, 0.22, 0.22), 1.0)
			for side in [-1.0, 1.0]:
				var gr := Rect2(Vector2(side * 1.5 - 1.35, hy - 3.6), Vector2(2.7, 2.2))
				ci.draw_rect(gr, sh(Color(0.2, 0.22, 0.25), shade))
				ci.draw_rect(gr.grow(-0.35), Color(0.35, 0.95, 0.6, 0.85))
				ci.draw_line(gr.position + Vector2(0.5, 0.5), gr.position + Vector2(1.2, 0.5), Color(1, 1, 1, 0.8), 0.25)
			ci.draw_circle(Vector2(0, hy - 4.6), 0.65, with_a(Color(1.0, 0.85, 0.3), 0.6 + 0.4 * sin(t * 5.0)))
		"explorer":  # glass visor and a little radio antenna
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-3.4, hy - 1.6), Vector2(3.4, hy - 1.6), Vector2(3.0, hy + 1.0), Vector2(-3.0, hy + 1.0)]), Color(0.35, 0.95, 1.0, 0.4))
			ci.draw_line(Vector2(-3.4, hy - 1.6), Vector2(3.4, hy - 1.6), Color(0.7, 1.0, 1.0, 0.8), 0.35)
			ci.draw_line(Vector2(2.4, by - 2.8), Vector2(3.4, by - 15.0), sh(METAL_LIGHT, shade), 0.35)
			ci.draw_circle(Vector2(3.4, by - 15.0), 0.5, with_a(Color(1.0, 0.3, 0.3), blink(t, 1.1, 0.0)))


# =====================================================================
# Buildings (about 50 units across, "up" (-y) points away from the planet center)
# =====================================================================
static func draw_building(ci: CanvasItem, kind: String, xf: Transform2D, t: float, shade: float, info: Dictionary, col: Color) -> void:
	ci.draw_set_transform_matrix(xf)
	var night := clampf(1.0 - shade * 1.4, 0.0, 1.0)
	var active: bool = info.get("active", true)
	var staffed: bool = info.get("staffed", true)
	var seed: float = info.get("seed", 0.0)
	match kind:
		"hq":
			_hq(ci, xf, t, shade, night, col, seed)
		"hangar":
			_hangar(ci, t, shade, night, info, col, staffed)
		"grinder":
			_grinder(ci, t, shade, night, active, staffed, seed)
		"farm":
			_farm(ci, t, shade, night, staffed, info.get("growth", 1.0), seed)
		"scout":
			_scout(ci, t, shade, night, col, staffed, info)
		"cannon":
			_cannon(ci, xf, t, shade, night, col, info)
		"shield":
			_shield_gen(ci, t, shade, night, col, active, seed)
		"missile":
			_missile(ci, t, shade, night, info.get("open", 0.0))
		"drones":
			_drone_pad(ci, t, shade, night, col)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _status_light(ci: CanvasItem, p: Vector2, ok: bool, t: float) -> void:
	var c := Color(0.3, 1.0, 0.45) if ok else Color(1.0, 0.25, 0.2)
	glow(ci, p, 1.3, with_a(c, 0.6 + 0.4 * (sin(t * 4.0) if not ok else 1.0)), 1.0)


static func _hq(ci: CanvasItem, xf: Transform2D, t: float, shade: float, night: float, col: Color, seed: float) -> void:
	var hexo := PackedVector2Array()
	var hexi := PackedVector2Array()
	for i in 6:
		var a := i * TAU / 6.0 + PI / 6.0
		hexo.append(Vector2(cos(a), sin(a)) * 30.0)
		hexi.append(Vector2(cos(a), sin(a)) * 25.0)
	ci.draw_colored_polygon(hexo, sh(METAL_DARK, shade))
	ci.draw_colored_polygon(hexi, sh(METAL, shade))
	poly_outline(ci, hexi, sh(METAL_DARK, shade), 0.8)
	for i in 6:
		var a := i * TAU / 6.0
		var p := Vector2(cos(a), sin(a)) * 27.5
		ci.draw_circle(p, 1.2, with_a(Color(0.4, 0.9, 1.0), 0.4 + 0.6 * blink(t, 0.8, i / 6.0)))
	# docking modules on three sides
	for i in 3:
		var a := i * TAU / 3.0 + 0.5
		var d := Vector2(cos(a), sin(a))
		var pp := d * 19.0
		ci.draw_circle(pp, 5.6, sh(METAL_DARK, shade))
		ci.draw_circle(pp, 4.6, sh(METAL_LIGHT, shade))
		ci.draw_circle(pp, 2.2, WINDOW.lerp(sh(GLASS, shade), 1.0 - night))
	# main dome with window ring
	ci.draw_circle(Vector2.ZERO, 15.5, sh(METAL_DARK, shade))
	for i in 12:
		var a := i * TAU / 12.0
		var lit_win := hash1(seed + i) > 0.25
		var wc := WINDOW if lit_win else sh(Color(0.2, 0.25, 0.3), shade)
		if night < 0.3 and lit_win:
			wc = sh(GLASS, shade * 0.9)
		ci.draw_rect(Rect2(Vector2(cos(a), sin(a)) * 13.2 - Vector2(1.1, 1.1), Vector2(2.2, 2.2)), wc)
	var dome := sh(col.lerp(GLASS, 0.45), shade)
	for k in 6:
		ci.draw_circle(Vector2(-k * 0.5, -k * 0.5), 11.0 - k * 1.6, dome.lightened(k * 0.06))
	ci.draw_arc(Vector2.ZERO, 11.0, PI * 1.05, PI * 1.6, 10, Color(1, 1, 1, 0.55 * shade + 0.1), 1.2, true)
	ci.draw_line(Vector2(-11, 0), Vector2(11, 0), with_a(sh(METAL_DARK, shade), 0.6), 0.6)
	ci.draw_line(Vector2(0, -11), Vector2(0, 11), with_a(sh(METAL_DARK, shade), 0.6), 0.6)
	# antenna mast with a beacon and a waving flag
	ci.draw_line(Vector2(6, -4), Vector2(16, -26), sh(METAL_LIGHT, shade), 1.2)
	ci.draw_line(Vector2(11, -15), Vector2(16, -15), sh(METAL_LIGHT, shade), 0.6)
	glow(ci, Vector2(16, -26), 1.4, with_a(Color(1.0, 0.2, 0.2), blink(t, 0.9, 0.0)))
	ci.draw_line(Vector2(-6, -6), Vector2(-8, -24), sh(METAL_LIGHT, shade), 0.9)
	var wave := sin(t * 4.0)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-8, -24), Vector2(-17, -23 + wave), Vector2(-16, -19 + wave * 0.7), Vector2(-8, -19.5)]), sh(col, shade * 1.1))


static func _hangar(ci: CanvasItem, t: float, shade: float, night: float, info: Dictionary, col: Color, staffed: bool) -> void:
	var pad := Rect2(-23, -23, 46, 46)
	ci.draw_rect(pad.grow(2.0), sh(METAL_DARK, shade))
	ci.draw_rect(pad, sh(Color(0.2, 0.21, 0.24), shade))
	for i in 6:
		ci.draw_line(Vector2(-23, -23 + i * 9), Vector2(23, -23 + i * 9), sh(Color(0.25, 0.26, 0.3), shade), 0.5)
	hazard_strip(ci, Vector2(-23, -23), Vector2(23, -23), 2.2, shade)
	hazard_strip(ci, Vector2(-23, 23), Vector2(23, 23), 2.2, shade)
	hazard_strip(ci, Vector2(-23, -23), Vector2(-23, 23), 2.2, shade)
	hazard_strip(ci, Vector2(23, -23), Vector2(23, 23), 2.2, shade)
	var mark := sh(Color(0.92, 0.92, 0.92), shade)
	ci.draw_arc(Vector2.ZERO, 14.0, 0, TAU, 28, with_a(mark, 0.8), 1.0, true)
	if not info.get("docked", false):
		ci.draw_rect(Rect2(-7, -8, 2.6, 16), mark)
		ci.draw_rect(Rect2(4.4, -8, 2.6, 16), mark)
		ci.draw_rect(Rect2(-4.4, -1.3, 8.8, 2.6), mark)
	for i in 4:
		var cp := Vector2(-20 if i % 2 == 0 else 20, -20 if i < 2 else 20)
		glow(ci, cp, 1.3, with_a(Color(0.3, 1.0, 0.5), 0.3 + 0.7 * blink(t, 1.2, i * 0.25)))
	# control tower and fuel tank
	ci.draw_rect(Rect2(14, 10, 12, 12), sh(METAL_LIGHT, shade))
	ci.draw_rect(Rect2(15.5, 11.5, 9, 4), WINDOW if night > 0.3 else sh(GLASS, shade))
	ci.draw_line(Vector2(20, 10), Vector2(20, 4), sh(METAL_LIGHT, shade), 0.6)
	ci.draw_circle(Vector2(20, 4), 1.5, sh(METAL_LIGHT, shade))
	ci.draw_circle(Vector2(-19, 17), 5.5, sh(Color(0.8, 0.82, 0.85), shade))
	ci.draw_circle(Vector2(-19, 17), 3.5, sh(Color(0.9, 0.35, 0.25), shade))
	ci.draw_circle(Vector2(-20.5, 15.5), 1.3, Color(1, 1, 1, 0.5 * shade))
	ci.draw_line(Vector2(-14, 17), Vector2(-6, 12), sh(Color(0.2, 0.2, 0.2), shade), 0.9)
	_status_light(ci, Vector2(-19, -18), staffed, t)


static func _grinder(ci: CanvasItem, t: float, shade: float, night: float, active: bool, staffed: bool, seed: float) -> void:
	ci.draw_rect(Rect2(-24, -22, 48, 44), sh(METAL_DARK, shade))
	ci.draw_rect(Rect2(-22, -20, 44, 40), sh(Color(0.36, 0.38, 0.41), shade))
	# conveyor belt bringing ore in from the center side
	ci.draw_rect(Rect2(-5, 4, 10, 18), sh(Color(0.15, 0.15, 0.17), shade))
	var off := fposmod(t * 14.0, 4.0) if active else 0.0
	for i in 6:
		var y := 4.0 + fposmod(i * 4.0 + off, 18.0)
		ci.draw_line(Vector2(-5, y), Vector2(5, y), sh(Color(0.3, 0.3, 0.33), shade), 0.6)
	if active:
		for i in 3:
			var y2 := 22.0 - fposmod(t * 10.0 + i * 6.0, 18.0)
			ci.draw_colored_polygon(ellipse(Vector2(hash1(seed + i) * 4.0 - 2.0, y2), 2.0, 1.6, 7), sh(Color(0.55, 0.5, 0.45), shade))
	ci.draw_rect(Rect2(-6, 3, 1, 19), sh(HAZARD, shade))
	ci.draw_rect(Rect2(5, 3, 1, 19), sh(HAZARD, shade))
	# housing with panel lines and rivets
	var housing := Rect2(-18, -16, 36, 22)
	ci.draw_rect(housing, sh(Color(0.78, 0.62, 0.22), shade))
	ci.draw_rect(Rect2(-18, -16, 36, 4), sh(Color(0.62, 0.48, 0.15), shade))
	ci.draw_line(Vector2(-6, -12), Vector2(-6, 6), sh(Color(0.55, 0.42, 0.12), shade), 0.6)
	ci.draw_line(Vector2(6, -12), Vector2(6, 6), sh(Color(0.55, 0.42, 0.12), shade), 0.6)
	rivets(ci, [Vector2(-16.5, -10), Vector2(16.5, -10), Vector2(-16.5, 4.5), Vector2(16.5, 4.5), Vector2(0, -14)], sh(Color(0.4, 0.3, 0.1), shade))
	hazard_strip(ci, Vector2(-18, 6), Vector2(18, 6), 1.6, shade, 2.5)
	# twin crusher drums turning against each other
	var spin := t * 5.0 if active else 0.0
	for side in [-1, 1]:
		var cp := Vector2(side * 9.0, -3.0)
		ci.draw_circle(cp, 6.5, sh(Color(0.25, 0.25, 0.28), shade))
		ci.draw_circle(cp, 5.2, sh(METAL, shade))
		for k in 8:
			var a: float = spin * side + k * TAU / 8.0
			ci.draw_line(cp + Vector2(cos(a), sin(a)) * 2.0, cp + Vector2(cos(a), sin(a)) * 6.3, sh(METAL_LIGHT, shade), 1.0)
		ci.draw_circle(cp, 1.8, sh(METAL_DARK, shade))
	if active:
		for k in 4:
			var sp := Vector2(hash1(floorf(t * 12.0) + k) * 8.0 - 4.0, -3.0 + hash1(floorf(t * 12.0) + k + 9.0) * 4.0)
			ci.draw_circle(sp, 0.6, Color(1.0, 0.8, 0.4, 0.9))
	# hopper at the outer side
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-11, -26), Vector2(11, -26), Vector2(6, -16), Vector2(-6, -16)]), sh(METAL, shade))
	ci.draw_line(Vector2(-11, -26), Vector2(11, -26), sh(METAL_LIGHT, shade), 1.0)
	for i in 4:
		ci.draw_circle(Vector2(-6 + i * 4.0, -23.0 + hash1(seed + i) * 2.0), 1.6, sh(Color(0.5, 0.46, 0.42), shade))
	# energy cell output that glows while grinding
	var pulse := 0.5 + 0.5 * sin(t * 5.0)
	ci.draw_rect(Rect2(13, 9, 8, 10), sh(METAL_DARK, shade))
	ci.draw_rect(Rect2(14.5, 10.5, 5, 7), Color(1.0, 0.85, 0.25, 0.4 + 0.5 * pulse) if active else sh(Color(0.3, 0.3, 0.2), shade))
	if active:
		glow(ci, Vector2(17, 14), 3.0, Color(1.0, 0.8, 0.2, 0.35 * pulse))
	# smoke stack puffing while running
	ci.draw_circle(Vector2(-16, 14), 4.0, sh(METAL_DARK, shade))
	ci.draw_circle(Vector2(-16, 14), 2.6, Color(0.08, 0.08, 0.08))
	if active:
		for k in 5:
			var ph := fposmod(t * 0.7 + k / 5.0, 1.0)
			var spos := Vector2(-16 - ph * 10.0 + sin(ph * 6.0 + k) * 2.0, 14 - ph * 26.0)
			ci.draw_circle(spos, 2.0 + ph * 5.0, Color(0.6, 0.6, 0.62, (1.0 - ph) * 0.45))
	_status_light(ci, Vector2(-19, -18), staffed, t)


static func _farm(ci: CanvasItem, t: float, shade: float, night: float, staffed: bool, growth: float, seed: float) -> void:
	ci.draw_circle(Vector2.ZERO, 25.0, sh(METAL_DARK, shade))
	ci.draw_circle(Vector2.ZERO, 23.0, sh(Color(0.42, 0.28, 0.16), shade))
	var crop := Color(0.35, 0.78, 0.28).lerp(Color(0.6, 0.5, 0.25), 0.0 if staffed else 0.7)
	for row in 7:
		var y := -18.0 + row * 6.0
		var half := sqrt(maxf(23.0 * 23.0 - y * y, 0.0)) - 3.0
		ci.draw_line(Vector2(-half, y), Vector2(half, y), sh(Color(0.32, 0.2, 0.1), shade), 2.2)
		var n := int(half * 2.0 / 4.0)
		for k in n:
			var x := -half + 2.0 + k * 4.0
			var g := growth * (0.7 + 0.3 * hash1(seed + row * 13.0 + k))
			var sway := sin(t * 1.5 + x * 0.3 + row) * 0.5
			ci.draw_circle(Vector2(x + sway, y), 1.0 + g * 1.1, sh(crop, shade * (0.85 + 0.3 * hash1(seed + k))))
			if g > 0.8 and hash1(seed + row + k * 7.0) > 0.7:
				ci.draw_circle(Vector2(x + sway + 0.6, y - 0.6), 0.7, sh(Color(1.0, 0.45, 0.3), shade))
	# water tank and pipes
	ci.draw_circle(Vector2(-14, 14), 4.2, sh(METAL_LIGHT, shade))
	ci.draw_circle(Vector2(-14, 14), 3.0, sh(Color(0.3, 0.6, 0.95), shade))
	ci.draw_line(Vector2(-10, 14), Vector2(10, 14), sh(Color(0.6, 0.65, 0.7), shade), 0.7)
	# glass dome with frame and reflection
	ci.draw_circle(Vector2.ZERO, 23.0, Color(0.7, 0.92, 1.0, 0.12))
	for k in 3:
		var a := k * PI / 3.0
		ci.draw_line(Vector2(cos(a), sin(a)) * 23.0, -Vector2(cos(a), sin(a)) * 23.0, Color(1, 1, 1, 0.18 * shade + 0.04), 0.5)
	ci.draw_arc(Vector2.ZERO, 12.0, 0, TAU, 24, Color(1, 1, 1, 0.15 * shade + 0.03), 0.5)
	ci.draw_arc(Vector2.ZERO, 23.0, 0, TAU, 40, Color(0.85, 0.95, 1.0, 0.6 * shade + 0.1), 1.1, true)
	ci.draw_arc(Vector2(-3, -3), 17.0, PI * 1.1, PI * 1.55, 12, Color(1, 1, 1, 0.45 * shade), 2.0, true)
	if night > 0.4:
		ci.draw_circle(Vector2.ZERO, 22.0, Color(1.0, 0.55, 0.85, 0.10 * night))
		for k in 3:
			glow(ci, Vector2.from_angle(k * TAU / 3.0 + 0.4) * 12.0, 1.0, Color(1.0, 0.6, 0.9, 0.5 * night))
	# little wind turbine
	var hub := Vector2(18, -18)
	ci.draw_circle(hub, 2.0, sh(METAL_LIGHT, shade))
	for k in 3:
		var a := t * 3.0 + k * TAU / 3.0
		ci.draw_line(hub, hub + Vector2(cos(a), sin(a)) * 7.0, sh(Color(0.95, 0.95, 0.95), shade), 1.0)
	_status_light(ci, Vector2(-19, -17), staffed, t)


static func _scout(ci: CanvasItem, t: float, shade: float, night: float, col: Color, staffed: bool, info: Dictionary) -> void:
	ci.draw_circle(Vector2.ZERO, 24.0, sh(METAL_DARK, shade))
	ci.draw_circle(Vector2.ZERO, 22.0, sh(Color(0.22, 0.24, 0.28), shade))
	for k in 16:
		if k % 2 == 0:
			var a := k * TAU / 16.0
			ci.draw_arc(Vector2.ZERO, 19.0, a, a + TAU / 16.0, 4, sh(Color(0.3, 0.8, 1.0), shade * 0.9), 1.4)
	for k in 4:
		var a := k * TAU / 4.0 + PI / 4.0
		var d := Vector2(cos(a), sin(a))
		ci.draw_colored_polygon(PackedVector2Array([d * 9.0, d * 15.0 + d.orthogonal() * 3.0, d * 15.0 - d.orthogonal() * 3.0]), sh(Color(0.85, 0.85, 0.9), shade))
	if not info.get("docked", false):
		ci.draw_circle(Vector2.ZERO, 5.0, with_a(sh(col, shade), 0.6))
	# radar dish sweeping the sky
	var dp := Vector2(16, -16)
	ci.draw_circle(dp, 4.5, sh(METAL, shade))
	var a := t * 1.6
	ci.draw_arc(dp, 7.0, a - 0.9, a + 0.9, 10, sh(METAL_LIGHT, shade), 2.2, true)
	ci.draw_line(dp, dp + Vector2(cos(a), sin(a)) * 9.0, sh(METAL_LIGHT, shade), 0.6)
	ci.draw_colored_polygon(PackedVector2Array([dp, dp + Vector2(cos(a - 0.25), sin(a - 0.25)) * 26.0, dp + Vector2(cos(a + 0.25), sin(a + 0.25)) * 26.0]), Color(0.4, 1.0, 0.6, 0.08))
	ci.draw_rect(Rect2(-24, 14, 12, 9), sh(METAL_LIGHT, shade))
	ci.draw_rect(Rect2(-22.5, 15.5, 9, 3), WINDOW if night > 0.3 else sh(GLASS, shade))
	_status_light(ci, Vector2(-17, -17), staffed, t)


static func _cannon(ci: CanvasItem, xf: Transform2D, t: float, shade: float, night: float, col: Color, info: Dictionary) -> void:
	var octo := PackedVector2Array()
	for i in 8:
		var a := i * TAU / 8.0 + PI / 8.0
		octo.append(Vector2(cos(a), sin(a)) * 19.0)
	ci.draw_colored_polygon(octo, sh(METAL_DARK, shade))
	var octi := PackedVector2Array()
	for i in 8:
		var a := i * TAU / 8.0 + PI / 8.0
		octi.append(Vector2(cos(a), sin(a)) * 16.0)
	ci.draw_colored_polygon(octi, sh(Color(0.42, 0.44, 0.48), shade))
	for i in 8:
		var a := i * TAU / 8.0
		ci.draw_circle(Vector2(cos(a), sin(a)) * 17.5, 0.8, sh(METAL_LIGHT, shade))
	hazard_strip(ci, Vector2(-14, 14), Vector2(14, 14), 1.8, shade, 2.5)
	# ammo / capacitor boxes
	ci.draw_rect(Rect2(-22, 4, 7, 10), sh(Color(0.35, 0.42, 0.25), shade))
	ci.draw_rect(Rect2(15, 4, 7, 10), sh(Color(0.35, 0.42, 0.25), shade))
	ci.draw_line(Vector2(-22, 9), Vector2(-15, 9), sh(Color(0.25, 0.3, 0.18), shade), 0.6)
	ci.draw_line(Vector2(15, 9), Vector2(22, 9), sh(Color(0.25, 0.3, 0.18), shade), 0.6)
	# rotating turret
	var aim: float = info.get("aim", 0.0)
	var recoil: float = info.get("recoil", 0.0)
	var heat: float = info.get("heat", 0.0)
	ci.draw_set_transform_matrix(xf * Transform2D(aim, Vector2.ZERO))
	ci.draw_circle(Vector2(0, 2), 11.5, sh(METAL_DARK, shade))
	ci.draw_circle(Vector2.ZERO, 10.5, sh(METAL, shade))
	ci.draw_circle(Vector2(-2, -2), 6.0, sh(METAL_LIGHT, shade))
	ci.draw_arc(Vector2.ZERO, 10.5, 0, TAU, 24, sh(METAL_DARK, shade), 0.8)
	for side in [-1, 1]:
		var x: float = side * 4.0
		var y0 := -6.0 + recoil * 5.0
		ci.draw_rect(Rect2(x - 2.0, y0 - 24.0, 4.0, 24.0), sh(Color(0.26, 0.27, 0.3), shade))
		ci.draw_rect(Rect2(x - 1.0, y0 - 24.0, 1.0, 24.0), sh(METAL_LIGHT, shade))
		ci.draw_rect(Rect2(x - 2.6, y0 - 26.0, 5.2, 3.0), sh(col, shade))
		ci.draw_rect(Rect2(x - 2.4, y0 - 14.0, 4.8, 2.0), sh(METAL_DARK, shade))
		if heat > 0.02:
			glow(ci, Vector2(x, y0 - 25.0), 2.2, Color(1.0, 0.45, 0.1, heat))
	ci.draw_circle(Vector2(0, 3), 2.5, sh(METAL_DARK, shade))
	ci.draw_circle(Vector2(0, 3), 1.2, with_a(sh(col, 1.0), 0.9))
	ci.draw_set_transform_matrix(xf)


static func _shield_gen(ci: CanvasItem, t: float, shade: float, night: float, col: Color, active: bool, seed: float) -> void:
	ci.draw_rect(Rect2(-21, -21, 42, 42), sh(METAL_DARK, shade))
	ci.draw_rect(Rect2(-19, -19, 38, 38), sh(Color(0.38, 0.41, 0.46), shade))
	var cyan := Color(0.4, 0.9, 1.0)
	var nodes := [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14), Vector2(-14, 14)]
	for n in nodes:
		ci.draw_circle(n, 4.0, sh(METAL_LIGHT, shade))
		glow(ci, n, 1.6, with_a(cyan, 0.5 + 0.5 * sin(t * 6.0 + n.x)))
	ci.draw_circle(Vector2.ZERO, 11.0, sh(METAL_DARK, shade))
	for k in 3:
		var a := t * (1.5 + k) * (1 if k % 2 == 0 else -1)
		ci.draw_arc(Vector2.ZERO, 8.5 + k * 1.6, a, a + 2.4, 12, sh(Color(0.75, 0.8, 0.85), shade), 1.0, true)
		ci.draw_arc(Vector2.ZERO, 8.5 + k * 1.6, a + PI, a + PI + 2.4, 12, sh(Color(0.75, 0.8, 0.85), shade), 1.0, true)
	var pulse := 0.6 + 0.4 * sin(t * 5.0)
	glow(ci, Vector2.ZERO, 4.5, with_a(cyan, pulse))
	if active:
		var f := floorf(t * 14.0)
		for i in 4:
			if hash1(f + i + seed) > 0.45:
				var a2: Vector2 = nodes[i]
				var pts := PackedVector2Array([Vector2.ZERO])
				for s in 4:
					var p := a2 * (s + 1) / 5.0 + Vector2(hash1(f + s * 3.0 + i) - 0.5, hash1(f + s * 5.0 + i) - 0.5) * 6.0
					pts.append(p)
				pts.append(a2)
				ci.draw_polyline(pts, Color(0.7, 0.95, 1.0, 0.85), 0.8, true)


static func _missile(ci: CanvasItem, t: float, shade: float, night: float, open: float) -> void:
	ci.draw_circle(Vector2.ZERO, 22.0, sh(Color(0.5, 0.5, 0.48), shade))
	for k in 16:
		var a := k * TAU / 16.0
		ci.draw_arc(Vector2.ZERO, 20.0, a, a + TAU / 16.0, 3, sh(HAZARD if k % 2 == 0 else Color(0.1, 0.1, 0.1), shade), 2.5)
	ci.draw_circle(Vector2.ZERO, 15.0, Color(0.06, 0.06, 0.07))
	# missile nose visible inside
	ci.draw_circle(Vector2.ZERO, 6.0, sh(Color(0.85, 0.85, 0.88), shade))
	ci.draw_circle(Vector2.ZERO, 3.4, sh(Color(0.9, 0.2, 0.15), shade))
	ci.draw_circle(Vector2(-1, -1), 1.2, Color(1, 1, 1, 0.6 * shade))
	# sliding hatch doors
	var slide := open * 14.0
	ci.draw_rect(Rect2(-15 - slide, -15, 15, 30), sh(Color(0.4, 0.42, 0.45), shade))
	ci.draw_rect(Rect2(0 + slide, -15, 15, 30), sh(Color(0.4, 0.42, 0.45), shade))
	ci.draw_line(Vector2(-slide, -15), Vector2(-slide, 15), sh(METAL_DARK, shade), 1.0)
	ci.draw_line(Vector2(slide, -15), Vector2(slide, 15), sh(METAL_DARK, shade), 1.0)
	for k in 3:
		ci.draw_line(Vector2(-13 - slide, -10 + k * 10), Vector2(-3 - slide, -10 + k * 10), sh(METAL_DARK, shade), 0.6)
		ci.draw_line(Vector2(3 + slide, -10 + k * 10), Vector2(13 + slide, -10 + k * 10), sh(METAL_DARK, shade), 0.6)
	glow(ci, Vector2(0, -19), 1.3, with_a(Color(1.0, 0.25, 0.2), blink(t, 1.6, 0.0)))


static func _drone_pad(ci: CanvasItem, t: float, shade: float, night: float, col: Color) -> void:
	ci.draw_rect(Rect2(-19, -19, 38, 38), sh(METAL_DARK, shade))
	ci.draw_rect(Rect2(-17, -17, 34, 34), sh(Color(0.3, 0.32, 0.36), shade))
	ci.draw_line(Vector2(-17, 0), Vector2(17, 0), sh(Color(0.3, 0.85, 0.5), shade), 1.0)
	ci.draw_line(Vector2(0, -17), Vector2(0, 17), sh(Color(0.3, 0.85, 0.5), shade), 1.0)
	ci.draw_rect(Rect2(-6, -2, 12, 4), sh(Color(0.9, 0.9, 0.9), shade))
	ci.draw_rect(Rect2(-2, -6, 4, 12), sh(Color(0.9, 0.9, 0.9), shade))
	for k in 4:
		var p := Vector2(-10 if k % 2 == 0 else 10, -10 if k < 2 else 10)
		ci.draw_circle(p, 3.0, sh(Color(0.2, 0.2, 0.22), shade))
		glow(ci, p, 1.0, with_a(Color(0.3, 1.0, 0.5), blink(t, 1.0, k * 0.25)))


static func draw_drone(ci: CanvasItem, xf: Transform2D, t: float, col: Color) -> void:
	ci.draw_set_transform_matrix(xf)
	ci.draw_line(Vector2(-5, -5), Vector2(5, 5), METAL_DARK, 1.2)
	ci.draw_line(Vector2(-5, 5), Vector2(5, -5), METAL_DARK, 1.2)
	for p in [Vector2(-5, -5), Vector2(5, 5), Vector2(-5, 5), Vector2(5, -5)]:
		ci.draw_circle(p, 2.6, Color(0.8, 0.85, 0.9, 0.25))
		var a := t * 40.0
		ci.draw_line(p - Vector2(cos(a), sin(a)) * 2.6, p + Vector2(cos(a), sin(a)) * 2.6, Color(0.9, 0.9, 0.95, 0.8), 0.5)
	ci.draw_circle(Vector2.ZERO, 2.6, METAL_LIGHT)
	ci.draw_circle(Vector2.ZERO, 1.2, col)
	glow(ci, Vector2(0, 2.5), 0.7, with_a(Color(0.3, 1.0, 0.5), blink(t, 2.0, 0.0)))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


# =====================================================================
# Ships (nose points along +x, about 40 units long)
# =====================================================================
static func draw_ship(ci: CanvasItem, xf: Transform2D, kind: String, col: Color, t: float, thrust: float,
		cargo_n: int, pilot_col: Color, has_pilot: bool, shade: float, cargo_col: Color) -> void:
	ci.draw_set_transform_matrix(xf)
	var hull := sh(Color(0.80, 0.82, 0.86), shade)
	var hull_d := sh(Color(0.50, 0.52, 0.57), shade)
	var accent := sh(col, shade)
	# engine flames
	if thrust > 0.02:
		for side in [-1, 1]:
			var ey: float = side * 5.0
			var fl := (10.0 + 12.0 * thrust) * (0.8 + 0.3 * hash1(floorf(t * 30.0) + side))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-19, ey - 3), Vector2(-19 - fl, ey), Vector2(-19, ey + 3)]), Color(1.0, 0.45, 0.1, 0.75))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-19, ey - 1.6), Vector2(-19 - fl * 0.6, ey), Vector2(-19, ey + 1.6)]), Color(1.0, 0.95, 0.6, 0.95))
			glow(ci, Vector2(-20, ey), 3.0, Color(1.0, 0.6, 0.2, 0.5 * thrust))
	if kind == "scout":
		var body := PackedVector2Array([Vector2(22, 0), Vector2(12, -4), Vector2(-8, -6), Vector2(-18, -5), Vector2(-20, 0), Vector2(-18, 5), Vector2(-8, 6), Vector2(12, 4)])
		var wingl := PackedVector2Array([Vector2(2, -5), Vector2(-14, -17), Vector2(-19, -16), Vector2(-12, -5)])
		var wingr := PackedVector2Array([Vector2(2, 5), Vector2(-14, 17), Vector2(-19, 16), Vector2(-12, 5)])
		ci.draw_colored_polygon(wingl, sh(col.darkened(0.25), shade))
		ci.draw_colored_polygon(wingr, sh(col.darkened(0.25), shade))
		ci.draw_line(Vector2(-2, -9), Vector2(-15, -16), accent.lightened(0.2), 0.8)
		ci.draw_line(Vector2(-2, 9), Vector2(-15, 16), accent.lightened(0.2), 0.8)
		ci.draw_colored_polygon(body, hull)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(22, 0), Vector2(12, 4), Vector2(-8, 6), Vector2(-18, 5), Vector2(-18, 2), Vector2(14, 1)]), hull_d)
		poly_outline(ci, body, sh(Color(0.3, 0.32, 0.36), shade), 0.6)
		ci.draw_line(Vector2(-16, 0), Vector2(6, 0), accent, 1.2)
		# scanner dish on top
		ci.draw_circle(Vector2(-6, 0), 3.4, hull_d)
		ci.draw_arc(Vector2(-6, 0), 3.0, t * 3.0, t * 3.0 + 2.2, 8, sh(METAL_LIGHT, shade), 1.2)
		for side in [-1, 1]:
			ci.draw_rect(Rect2(-21, side * 5.0 - 2.5, 4, 5), sh(Color(0.25, 0.25, 0.28), shade))
	else:
		var body := PackedVector2Array([Vector2(21, 0), Vector2(13, -6), Vector2(-2, -9), Vector2(-16, -8.5), Vector2(-19, -4), Vector2(-19, 4), Vector2(-16, 8.5), Vector2(-2, 9), Vector2(13, 6)])
		var wingl := PackedVector2Array([Vector2(-2, -8), Vector2(-12, -18), Vector2(-18, -17), Vector2(-14, -8)])
		var wingr := PackedVector2Array([Vector2(-2, 8), Vector2(-12, 18), Vector2(-18, 17), Vector2(-14, 8)])
		ci.draw_colored_polygon(wingl, accent.darkened(0.2))
		ci.draw_colored_polygon(wingr, accent.darkened(0.2))
		hazard_strip(ci, Vector2(-12, -17.5), Vector2(-17.5, -16.5), 1.2, shade, 1.5)
		hazard_strip(ci, Vector2(-12, 17.5), Vector2(-17.5, 16.5), 1.2, shade, 1.5)
		ci.draw_colored_polygon(body, hull)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(21, 0), Vector2(13, 6), Vector2(-2, 9), Vector2(-16, 8.5), Vector2(-19, 4), Vector2(-19, 1), Vector2(16, 1)]), hull_d)
		poly_outline(ci, body, sh(Color(0.3, 0.32, 0.36), shade), 0.6)
		ci.draw_line(Vector2(-14, -6.5), Vector2(10, -4.6), accent, 1.4)
		ci.draw_line(Vector2(-14, 6.5), Vector2(10, 4.6), accent, 1.4)
		for x in [-10.0, -4.0, 2.0]:
			ci.draw_line(Vector2(x, -8.5), Vector2(x, 8.5), sh(Color(0.45, 0.47, 0.52), shade), 0.4)
		rivets(ci, [Vector2(-14, -3), Vector2(-14, 3), Vector2(6, -5), Vector2(6, 5)], sh(METAL_DARK, shade), 0.5)
		# mining laser emitter at the nose
		ci.draw_rect(Rect2(19, -1.2, 5, 2.4), sh(METAL_DARK, shade))
		ci.draw_circle(Vector2(24, 0), 1.2, Color(1.0, 0.4, 0.3, 0.8))
		# cargo pods filling up as ore is loaded
		for i in 4:
			var r := Rect2(-15 + i * 4.6, -2.4, 4.0, 4.8)
			ci.draw_rect(r, sh(Color(0.22, 0.22, 0.25), shade))
			if i < cargo_n:
				ci.draw_rect(r.grow(-0.7), sh(cargo_col, shade))
		if cargo_n > 4:
			ci.draw_rect(Rect2(-15, -6.6, 13, 3.2), sh(cargo_col, shade))
		for side in [-1, 1]:
			ci.draw_rect(Rect2(-21, side * 5.0 - 3.0, 4, 6), sh(Color(0.25, 0.25, 0.28), shade))
			ci.draw_circle(Vector2(-21, side * 5.0), 2.2, Color(0.08, 0.08, 0.08))
	# cockpit with the pilot inside
	ci.draw_colored_polygon(ellipse(Vector2(10, 0), 5.8, 4.0, 16), sh(Color(0.15, 0.25, 0.35), shade))
	if has_pilot:
		ci.draw_circle(Vector2(9.5, 0), 2.4, sh(pilot_col, shade))
		ci.draw_circle(Vector2(10.4, -0.9), 0.6, Color.WHITE)
		ci.draw_circle(Vector2(10.4, 0.9), 0.6, Color.WHITE)
	ci.draw_colored_polygon(ellipse(Vector2(10, 0), 5.8, 4.0, 16), Color(0.55, 0.88, 1.0, 0.35))
	ci.draw_arc(Vector2(11, -1), 3.6, PI * 1.2, PI * 1.75, 6, Color(1, 1, 1, 0.7), 0.8)
	# nav lights
	var wing_y := 17.0 if kind == "miner" else 16.5
	glow(ci, Vector2(-15, -wing_y), 1.0, with_a(Color(1.0, 0.2, 0.2), blink(t, 1.5, 0.0)))
	glow(ci, Vector2(-15, wing_y), 1.0, with_a(Color(0.2, 1.0, 0.3), blink(t, 1.5, 0.5)))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


# =====================================================================
# Space rocks
# =====================================================================
static func draw_rock(ci: CanvasItem, rk, sun_dir: Vector2, t: float, simple: bool) -> void:
	var scale: float = rk.r * (0.45 + 0.55 * float(rk.ore) / float(maxi(rk.max_ore, 1)))
	var xf := Transform2D(rk.rot, Vector2(scale, scale), 0.0, rk.pos)
	ci.draw_set_transform_matrix(xf)
	var col: Color = rk.col
	var ls: Vector2 = sun_dir.rotated(-rk.rot)
	if simple:
		ci.draw_colored_polygon(rk.pts, col.darkened(0.25))
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var base := PackedVector2Array()
	var mid := PackedVector2Array()
	var top := PackedVector2Array()
	for v in rk.pts:
		base.append(v)
		mid.append(v * 0.9 + ls * 0.07)
		top.append(v * 0.62 + ls * 0.24)
	ci.draw_colored_polygon(base, sh(col, 0.32))
	ci.draw_colored_polygon(mid, sh(col, 0.66))
	ci.draw_colored_polygon(top, sh(col, 0.95))
	# rim light on the sun side
	var n: int = rk.pts.size()
	for i in n:
		var a: Vector2 = rk.pts[i]
		var b: Vector2 = rk.pts[(i + 1) % n]
		var facing := ((a + b) * 0.5).normalized().dot(ls)
		if facing > 0.25:
			ci.draw_line(a * 0.97, b * 0.97, sh(col, 1.25 * facing), 0.05)
	# craters
	for c in rk.craters:
		var cp: Vector2 = Vector2(c.x, c.y)
		var cr: float = c.z
		ci.draw_circle(cp, cr, sh(col, 0.42))
		ci.draw_circle(cp + ls * cr * 0.25, cr * 0.7, sh(col, 0.55))
		ci.draw_arc(cp, cr, ls.angle() + PI * 0.4, ls.angle() + PI * 1.6, 8, sh(col, 1.15), 0.04)
	# minerals by type
	var kind: String = rk.kind
	for s in rk.specks:
		var sp: Vector2 = Vector2(s.x, s.y)
		var sz: float = s.z
		if kind == "ice":
			ci.draw_circle(sp, sz, Color(0.92, 0.98, 1.0, 0.55))
			var tw := 0.5 + 0.5 * sin(t * 3.0 + sp.x * 20.0)
			if tw > 0.8:
				ci.draw_line(sp - Vector2(sz * 1.6, 0), sp + Vector2(sz * 1.6, 0), Color(1, 1, 1, tw), 0.025)
				ci.draw_line(sp - Vector2(0, sz * 1.6), sp + Vector2(0, sz * 1.6), Color(1, 1, 1, tw), 0.025)
		elif kind == "gold":
			ci.draw_line(sp, sp + Vector2(sz * 2.2, sz * 0.8), Color(1.0, 0.85, 0.3), 0.06)
			ci.draw_line(sp + Vector2(sz * 2.2, sz * 0.8), sp + Vector2(sz * 3.4, -sz * 0.4), Color(1.0, 0.9, 0.45), 0.05)
			ci.draw_circle(sp, sz * 0.5, Color(1.0, 0.95, 0.6, 0.6 + 0.4 * sin(t * 2.0 + sp.y * 10.0)))
		elif kind == "iron":
			ci.draw_circle(sp, sz * 1.4, Color(0.75, 0.35, 0.15, 0.45))
			ci.draw_circle(sp, sz * 0.7, Color(0.85, 0.45, 0.2, 0.5))
		elif kind == "crystal":
			var dir := sp.normalized()
			var tip := sp + dir * sz * 3.0
			var side := dir.orthogonal() * sz * 0.6
			var gl := 0.6 + 0.4 * sin(t * 2.5 + sp.x * 9.0)
			ci.draw_circle(tip, sz * 1.6, Color(0.8, 0.5, 1.0, 0.18 * gl))
			ci.draw_colored_polygon(PackedVector2Array([sp - side, tip, sp + side]), Color(0.72, 0.45, 1.0, 0.95))
			ci.draw_colored_polygon(PackedVector2Array([sp, tip, sp + side]), Color(0.92, 0.78, 1.0, 0.95))
	if rk.flash > 0.0:
		ci.draw_colored_polygon(base, Color(1.0, 0.9, 0.7, rk.flash * 0.5))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


# =====================================================================
# Broken satellites, seen from the side like the planets and buildings.
# They stay upright on screen (up_rot is the camera's rotation) and rock gently as they drift.
# =====================================================================
static func draw_satellite(ci: CanvasItem, sat, sun_dir: Vector2, t: float, up_rot: float = 0.0) -> void:
	var sd: float = sat.seed
	var rock := sin(t * 0.32 + sd) * 0.09 + sin(t * 0.13 + sd * 2.0) * 0.05
	var bob := Vector2(0, sin(t * 0.55 + sd) * 3.0).rotated(up_rot)
	var xf := Transform2D(up_rot + rock, Vector2(sat.size, sat.size), 0.0, sat.pos + bob)
	ci.draw_set_transform_matrix(xf)
	var fade: float = sat.fade
	var explored: bool = sat.explored
	var dim := 0.6 if explored else 1.0
	var ls: Vector2 = sun_dir.rotated(-(up_rot + rock))
	var lit_side := 1.0 if ls.x > 0.0 else -1.0
	var bright := clampf(0.75 + 0.25 * absf(ls.x), 0.6, 1.0) * dim

	# booms with lattice
	for side in [-1.0, 1.0]:
		var x0: float = side * 14.0
		var x1: float = side * 24.0
		ci.draw_line(Vector2(x0, -3), Vector2(x1, -3), with_a(sh(METAL_LIGHT, bright), fade), 0.9)
		ci.draw_line(Vector2(x0, 1), Vector2(x1, 1), with_a(sh(METAL, bright), fade), 0.9)
		for k in 3:
			var xa: float = x0 + side * k * 3.4
			ci.draw_line(Vector2(xa, -3), Vector2(xa + side * 3.4, 1), with_a(sh(METAL, bright), fade), 0.45)
		# hinge
		ci.draw_circle(Vector2(x1, -1), 1.6, with_a(sh(METAL_DARK, bright), fade))
		ci.draw_circle(Vector2(x1, -1), 0.7, with_a(sh(METAL_LIGHT, bright), fade))
	# solar wings: three panels each side, one wing snapped and hanging
	for side in [-1.0, 1.0]:
		var broken: bool = int(side) == int(sat.broken_side)
		for k in 3:
			var px: float = side * (25.0 + k * 13.5)
			var pxf := Transform2D.IDENTITY
			if broken and k == 2:
				var hinge := Vector2(side * (25.0 + 2 * 13.5), -1)
				var droop := 0.75 + sin(t * 0.7 + sd) * 0.08
				pxf = Transform2D(droop * side, hinge) * Transform2D(0.0, -hinge)
			ci.draw_set_transform_matrix(xf * pxf)
			var x_l: float = minf(px, px + side * 12.5)
			var panel := Rect2(x_l, -14.0, 12.5, 26.0)
			var face := bright * (1.1 if side == lit_side else 0.8)
			ci.draw_rect(panel.grow(0.8), with_a(sh(Color(0.75, 0.62, 0.28), face), fade))
			ci.draw_rect(panel, with_a(sh(Color(0.08, 0.14, 0.34), face), fade))
			for cx in 2:
				for cy in 4:
					var cell := Rect2(panel.position.x + 0.7 + cx * 5.9, panel.position.y + 0.7 + cy * 6.3, 5.3, 5.7)
					var hv := hash1(sd * 3.0 + side * 17.0 + k * 7.0 + cx * 3.0 + cy * 11.0)
					if broken and hv < 0.28:
						ci.draw_rect(cell, with_a(Color(0.02, 0.02, 0.04), fade))
						ci.draw_line(cell.position, cell.end, with_a(Color(0.8, 0.5, 0.2), 0.6 * fade), 0.25)
						continue
					var cc := Color(0.14, 0.26, 0.6).lerp(Color(0.28, 0.48, 0.92), hv * 0.6)
					ci.draw_rect(cell, with_a(sh(cc, face), fade))
					ci.draw_line(cell.position + Vector2(0.4, 0.4), cell.position + Vector2(cell.size.x - 0.4, 0.4), with_a(Color(0.7, 0.85, 1.0), 0.35 * fade * face), 0.25)
					if hv > 0.9:
						ci.draw_line(cell.position + Vector2(1, 0.5), cell.end - Vector2(0.5, 1), with_a(Color(0.85, 0.92, 1.0), 0.7 * fade), 0.25)
			# glint sliding across the glass
			var gl := fposmod(t * 0.15 + k * 0.2 + sd, 1.0)
			ci.draw_line(Vector2(panel.position.x + gl * panel.size.x, panel.position.y), Vector2(panel.position.x + gl * panel.size.x - 3.0, panel.end.y), with_a(Color(1, 1, 1), 0.12 * fade * face), 1.2)
			if broken and k == 2:
				for w in 3:
					var wp := Vector2(x_l + (0.0 if side > 0 else 12.5), -10.0 + w * 6.0)
					ci.draw_line(wp, wp + Vector2(-side * (2.0 + w), 2.0 + sin(t + w) * 1.2), with_a(Color(0.85, 0.55, 0.2), fade), 0.35)
		ci.draw_set_transform_matrix(xf)
	# sparks where the wing snapped
	var hinge_b := Vector2(float(sat.broken_side) * 52.0, -1)
	if not explored and hash1(floorf(t * 7.0) + sd) > 0.55:
		for k in 5:
			var d := Vector2(hash1(t * 53.0 + k) - 0.5, hash1(t * 71.0 + k) - 0.5) * 9.0
			ci.draw_line(hinge_b, hinge_b + d, with_a(Color(1.0, 0.85, 0.4), 0.9 * fade), 0.35)
		glow(ci, hinge_b, 1.2, with_a(Color(1.0, 0.8, 0.4), 0.8 * fade))

	# main body: a gold-foil drum, shaded like a cylinder
	var bands := 7
	for i in bands:
		var f := (i + 0.5) / bands
		var x := -14.0 + i * 28.0 / bands
		var shade := 0.55 + 0.5 * sin(f * PI) + 0.25 * lit_side * (f - 0.5)
		ci.draw_rect(Rect2(x, -22.0, 28.0 / bands + 0.1, 42.0), with_a(sh(Color(0.86, 0.66, 0.26), shade * bright), fade))
	for i in 9:
		var y := -20.0 + i * 4.6
		var pts := PackedVector2Array()
		for k in 6:
			pts.append(Vector2(-14.0 + k * 5.6, y + (hash1(sd + i * 6.0 + k) - 0.5) * 1.8))
		ci.draw_polyline(pts, with_a(sh(Color(1.0, 0.86, 0.5), bright), 0.55 * fade), 0.35)
	for y in [-15.0, 13.0]:
		ci.draw_rect(Rect2(-14.4, y, 28.8, 1.8), with_a(sh(METAL, bright), fade))
		rivets(ci, [Vector2(-11, y + 0.9), Vector2(-4, y + 0.9), Vector2(4, y + 0.9), Vector2(11, y + 0.9)], with_a(sh(METAL_LIGHT, bright), fade), 0.35)
	ci.draw_colored_polygon(ellipse(Vector2(0, -22), 14.0, 2.6, 18), with_a(sh(Color(0.7, 0.72, 0.76), bright), fade))
	ci.draw_colored_polygon(ellipse(Vector2(0, -22), 10.0, 1.6, 16), with_a(sh(Color(0.5, 0.52, 0.56), bright), fade))
	# scorch marks and a dented panel with wires showing
	ci.draw_colored_polygon(ellipse(Vector2(-6.0, 4.0), 4.5, 3.0, 12), with_a(Color(0.12, 0.08, 0.04), 0.55 * fade))
	ci.draw_colored_polygon(ellipse(Vector2(7.0, -6.0), 2.5, 3.5, 10), with_a(Color(0.12, 0.08, 0.04), 0.4 * fade))
	ci.draw_rect(Rect2(3.0, 2.0, 7.0, 7.0), with_a(Color(0.05, 0.05, 0.07), fade))
	for k in 4:
		var wc: Color = [Color(0.9, 0.25, 0.2), Color(0.2, 0.6, 0.95), Color(0.95, 0.85, 0.2), Color(0.3, 0.85, 0.35)][k]
		ci.draw_line(Vector2(4.0 + k * 1.6, 2.5), Vector2(3.5 + k * 1.7 + sin(t * 2.0 + k) * 0.6, 10.5), with_a(wc, fade), 0.4)
	# camera lens and status lights on the front
	ci.draw_circle(Vector2(-6.0, -8.0), 3.4, with_a(sh(METAL_DARK, bright), fade))
	ci.draw_circle(Vector2(-6.0, -8.0), 2.4, with_a(Color(0.05, 0.1, 0.2), fade))
	ci.draw_circle(Vector2(-6.0, -8.0), 1.4, with_a(Color(0.25, 0.55, 0.95), fade))
	ci.draw_circle(Vector2(-6.8, -8.8), 0.6, with_a(Color.WHITE, 0.8 * fade))
	for k in 3:
		var on := blink(t, 1.3, k * 0.33) > 0.5 and not explored
		ci.draw_circle(Vector2(5.0 + k * 2.6, -11.0), 0.7, with_a(Color(0.3, 1.0, 0.4) if on else Color(0.15, 0.25, 0.15), fade))
	# white radiator fins on the side away from the sun
	var rx: float = -lit_side * 14.0
	ci.draw_rect(Rect2(minf(rx, rx - lit_side * 5.0), -12.0, 5.0, 22.0), with_a(sh(Color(0.9, 0.92, 0.95), bright * 0.9), fade))
	for k in 6:
		ci.draw_line(Vector2(rx, -10.0 + k * 3.8), Vector2(rx - lit_side * 5.0, -10.0 + k * 3.8), with_a(sh(METAL, bright), fade), 0.4)
	# thruster bell underneath, scorched
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-5, 20), Vector2(5, 20), Vector2(8.5, 30), Vector2(-8.5, 30)]), with_a(sh(Color(0.5, 0.48, 0.46), bright), fade))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-1, 20), Vector2(5, 20), Vector2(8.5, 30), Vector2(3.5, 30)]), with_a(sh(Color(0.35, 0.33, 0.31), bright), fade))
	ci.draw_colored_polygon(ellipse(Vector2(0, 30), 8.5, 1.8, 16), with_a(Color(0.06, 0.05, 0.05), fade))
	for side in [-1.0, 1.0]:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(side * 14.0, 16.0), Vector2(side * 16.5, 18.0), Vector2(side * 16.0, 20.0), Vector2(side * 14.0, 19.0)]), with_a(sh(METAL_DARK, bright), fade))
	# dish antenna on a mast, pointing up and away from the sun
	ci.draw_line(Vector2(2, -24), Vector2(2, -33), with_a(sh(METAL_LIGHT, bright), fade), 1.2)
	var dish_c := Vector2(2, -36)
	var da := -PI / 2.0 - 0.5 * lit_side
	var dish := PackedVector2Array()
	for i in 13:
		var a := da - 1.1 + i * 2.2 / 12.0
		dish.append(dish_c + Vector2(cos(a), sin(a)) * 11.0 - Vector2(cos(da), sin(da)) * 7.0)
	for i in range(12, -1, -1):
		var a := da - 1.1 + i * 2.2 / 12.0
		dish.append(dish_c + Vector2(cos(a), sin(a)) * 8.5 - Vector2(cos(da), sin(da)) * 5.0)
	ci.draw_colored_polygon(dish, with_a(sh(Color(0.88, 0.9, 0.93), bright), fade))
	var feed := dish_c + Vector2(cos(da), sin(da)) * 2.5
	for k in [-1.0, 1.0]:
		ci.draw_line(dish_c + Vector2(cos(da + k * 0.9), sin(da + k * 0.9)) * 3.5 - Vector2(cos(da), sin(da)) * 1.0, feed, with_a(sh(METAL, bright), fade), 0.35)
	ci.draw_circle(feed, 0.9, with_a(sh(METAL_DARK, bright), fade))
	# whip antennas and the beacon on top
	ci.draw_line(Vector2(-10, -23), Vector2(-15, -38), with_a(sh(METAL_LIGHT, bright), fade), 0.35)
	ci.draw_line(Vector2(10, -23), Vector2(13, -31), with_a(sh(METAL_LIGHT, bright), fade), 0.35)
	var lc := Color(0.3, 1.0, 0.4) if explored else Color(1.0, 0.2, 0.15)
	glow(ci, Vector2(-15, -38), 1.2, with_a(lc, blink(t, 0.8, sd) * fade))
	if explored:
		# the hatch the explorer opened, hanging loose
		ci.draw_set_transform_matrix(xf * Transform2D(0.9, Vector2(-14, -4)))
		ci.draw_rect(Rect2(-8.0, -5.0, 8.0, 10.0), with_a(sh(Color(0.75, 0.58, 0.24), bright), fade))
		ci.draw_rect(Rect2(-8.0, -5.0, 8.0, 10.0), with_a(sh(METAL_DARK, bright), fade), false, 0.4)
		ci.draw_set_transform_matrix(xf)
		ci.draw_rect(Rect2(-14.0, -9.0, 5.0, 10.0), with_a(Color(0.03, 0.03, 0.04), fade))

	# little pieces of debris drifting around it
	for k in 6:
		var a := sd + k * 1.05 + t * 0.06 * (1.0 + k % 3)
		var dp := Vector2(cos(a) * (62.0 + k * 6.0), sin(a) * (30.0 + k * 4.0))
		ci.draw_set_transform_matrix(xf * Transform2D(t * (0.4 + k * 0.25), dp))
		if k % 3 == 0:
			ci.draw_rect(Rect2(-2.5, -1.5, 5.0, 3.0), with_a(sh(Color(0.14, 0.26, 0.6), bright), fade))
		elif k % 3 == 1:
			ci.draw_rect(Rect2(-1.6, -0.8, 3.2, 1.6), with_a(sh(Color(0.86, 0.66, 0.26), bright), fade))
		else:
			ci.draw_circle(Vector2.ZERO, 0.9, with_a(sh(METAL_LIGHT, bright), fade))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


# =====================================================================
# Small UI icons
# =====================================================================
static func icon(ci: CanvasItem, name: String, c: Vector2, s: float, col: Color = Color.WHITE) -> void:
	ci.draw_set_transform_matrix(Transform2D(0.0, Vector2(s, s), 0.0, c))
	match name:
		"energy":
			var pts := PackedVector2Array([Vector2(2, -10), Vector2(-6, 2), Vector2(-0.5, 2), Vector2(-2, 10), Vector2(6, -2), Vector2(0.5, -2)])
			glow(ci, Vector2.ZERO, 5.0, Color(1.0, 0.8, 0.2, 0.25))
			ci.draw_colored_polygon(pts, Color(1.0, 0.84, 0.25))
			poly_outline(ci, pts, Color(0.7, 0.45, 0.0), 0.8)
		"food":
			ci.draw_circle(Vector2(0, 2), 7.0, Color(0.92, 0.25, 0.22))
			ci.draw_circle(Vector2(-2.5, -0.5), 2.2, Color(1, 0.7, 0.7, 0.6))
			ci.draw_line(Vector2(0, -4), Vector2(1, -9), Color(0.45, 0.3, 0.15), 1.4)
			ci.draw_colored_polygon(ellipse(Vector2(4, -7), 3.6, 1.8, 10), Color(0.35, 0.8, 0.3))
		"ore":
			var pts := PackedVector2Array([Vector2(-8, 2), Vector2(-5, -6), Vector2(2, -8), Vector2(8, -3), Vector2(7, 5), Vector2(0, 8), Vector2(-6, 7)])
			ci.draw_colored_polygon(pts, Color(0.55, 0.5, 0.46))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-5, -6), Vector2(2, -8), Vector2(8, -3), Vector2(1, -1)]), Color(0.72, 0.68, 0.62))
			ci.draw_circle(Vector2(2, 3), 1.6, Color(1.0, 0.85, 0.3))
			ci.draw_circle(Vector2(-3, 0), 1.2, Color(0.7, 0.9, 1.0))
		"parts":
			for k in 8:
				var a := k * TAU / 8.0
				ci.draw_line(Vector2(cos(a), sin(a)) * 5.0, Vector2(cos(a), sin(a)) * 9.0, Color(0.75, 0.78, 0.82), 3.0)
			ci.draw_circle(Vector2.ZERO, 6.5, Color(0.75, 0.78, 0.82))
			ci.draw_circle(Vector2.ZERO, 2.8, Color(0.2, 0.22, 0.26))
		"alien":
			ci.draw_circle(Vector2(0, 1), 7.5, Color(0.55, 0.9, 0.45))
			ci.draw_circle(Vector2(-2.6, 0), 2.2, Color.WHITE)
			ci.draw_circle(Vector2(2.6, 0), 2.2, Color.WHITE)
			ci.draw_circle(Vector2(-2.6, 0.3), 1.1, Color.BLACK)
			ci.draw_circle(Vector2(2.6, 0.3), 1.1, Color.BLACK)
			ci.draw_line(Vector2(-2, -6), Vector2(-4, -10), Color(0.4, 0.7, 0.35), 1.0)
			ci.draw_line(Vector2(2, -6), Vector2(4, -10), Color(0.4, 0.7, 0.35), 1.0)
			ci.draw_circle(Vector2(-4, -10), 1.4, Color(1, 1, 0.6))
			ci.draw_circle(Vector2(4, -10), 1.4, Color(1, 1, 0.6))
		"hull":
			ci.draw_circle(Vector2.ZERO, 8.0, Color(0.35, 0.65, 0.4))
			ci.draw_circle(Vector2(-2, -2), 4.0, Color(0.5, 0.8, 0.55))
			ci.draw_polyline(PackedVector2Array([Vector2(2, -8), Vector2(0, -3), Vector2(3, 1), Vector2(1, 6)]), Color(0.15, 0.1, 0.08), 1.2)
		"shield":
			var hexp := PackedVector2Array()
			for k in 6:
				var a := k * TAU / 6.0
				hexp.append(Vector2(cos(a), sin(a)) * 8.0)
			ci.draw_colored_polygon(hexp, Color(0.35, 0.85, 1.0, 0.5))
			poly_outline(ci, hexp, Color(0.6, 0.95, 1.0), 1.2)
		"up", "down":
			var dy := -1.0 if name == "up" else 1.0
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, 7.0 * dy), Vector2(-7, -4.0 * dy), Vector2(7, -4.0 * dy)]), col)
		"repair":
			ci.draw_line(Vector2(-7, 7), Vector2(4, -4), Color(0.75, 0.78, 0.82), 3.0)
			ci.draw_arc(Vector2(5, -5), 4.0, PI * 0.25, PI * 1.75, 10, Color(0.75, 0.78, 0.82), 2.4)
		"shop":
			ci.draw_rect(Rect2(-8, -4, 16, 11), col)
			ci.draw_arc(Vector2(0, -4), 5.0, PI, TAU, 10, col, 1.8)
			ci.draw_circle(Vector2(-3, 1), 1.2, Color(0, 0, 0, 0.6))
			ci.draw_circle(Vector2(3, 1), 1.2, Color(0, 0, 0, 0.6))
		"target":
			ci.draw_arc(Vector2.ZERO, 7.0, 0, TAU, 20, col, 1.6, true)
			ci.draw_line(Vector2(-10, 0), Vector2(-4, 0), col, 1.6)
			ci.draw_line(Vector2(4, 0), Vector2(10, 0), col, 1.6)
			ci.draw_line(Vector2(0, -10), Vector2(0, -4), col, 1.6)
			ci.draw_line(Vector2(0, 4), Vector2(0, 10), col, 1.6)
		"satellite":
			ci.draw_rect(Rect2(-3, -3, 6, 6), Color(0.85, 0.68, 0.28))
			ci.draw_rect(Rect2(-11, -2.5, 7, 5), Color(0.2, 0.35, 0.75))
			ci.draw_rect(Rect2(4, -2.5, 7, 5), Color(0.2, 0.35, 0.75))
		"blueprint":
			ci.draw_rect(Rect2(-8, -9, 16, 18), Color(0.15, 0.35, 0.75))
			for k in 4:
				ci.draw_line(Vector2(-6, -6 + k * 4), Vector2(6, -6 + k * 4), Color(0.7, 0.85, 1.0, 0.7), 0.6)
			ci.draw_arc(Vector2(1, 2), 3.5, 0, TAU, 12, Color(0.9, 0.95, 1.0), 0.8)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
