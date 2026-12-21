extends "res://scripts/game/simulation.gd"
## Exploring a broken satellite yourself. When you click a satellite, your alien flies inside:
##   - WASD (or the arrow keys) moves you. Walls, boxes and lockers are solid.
##   - left click shoots toward the mouse (hold to keep shooting)
##   - wooden boxes break when you shoot them, and most have loot inside
##   - right click and drag moves metal boxes. Some of them cover the doorways.
##   - E opens the locker or vault next to you, and leaves when you are at the airlock
##   - scrap-mites and drones crawl in through vents and the airlock
## Everything in your bag comes home with you through the airlock.
## Bots still explore satellites the simple way, by sending a pilot (see update_ship).
##
## All of the satellite lives in the `salv` dictionary (empty when you are outside).
## Positions are in "map units": the map is 3 x 2 cells of SV_CELL, drawn scaled to the screen.

const SV_CELL := Vector2(520, 440)
const SV_MAP := Vector2(1560, 880)
const SV_WALL := 40.0
const SV_REACH := 170.0        # how close you must be to grab or open something
const SV_SPEED := 290.0
const SV_ACCEL := 2200.0       # how quickly you get up to speed (lower = more floaty)
const SV_DOOR_W := 120.0
const SV_AIR := 150.0          # seconds of air in your suit
const SV_HP := 100.0
const SV_SHOT_CD := 0.22
const SV_SHOT_RANGE := 950.0
const SV_YOU := Vector2(20, 34)   # half the size of your hitbox (a bit smaller than you look)
const SV_WOOD_HP := 3          # shots to break a wooden box
const SV_DRAG_SPEED := 260.0   # metal boxes are heavy
const SV_NAV := 20.0           # size of one square in the enemies' path-finding grid


# ---------------------------------------------------------------------
# Hooks into the rest of the game
# ---------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	super(delta)
	if inside_active():
		if state != "playing" or salv["p"] == null or not (salv["p"] as Planet).alive:
			sv_abort()
		elif not paused:
			sv_update(delta)


## Players go inside the satellite themselves; bots send a pilot (the old way).
func do_explore(p: Planet, s: Satellite) -> bool:
	if p == null or not (p.control in ["human", "remote"]) or s == null or not p.alive:
		return super(p, s)
	if s.explored or s.claimed != null:
		say(p, "Someone is already exploring that satellite", Color(1, 1, 1, 0.8))
		return false
	var d := p.pos.distance_to(s.pos)
	if d > explore_range(p):
		say(p, "Too far away (%.1fk). You can reach %.1fk." % [d / 1000.0, explore_range(p) / 1000.0], Color("ff8a80"))
		return false
	if p.control == "remote":   # another player online: they explore it on their own computer
		s.claimed = p
		return true
	if p != me:
		return false
	sv_enter(p, s)
	return true


# ---------------------------------------------------------------------
# Building the inside of a satellite
# ---------------------------------------------------------------------
func sv_enter(p: Planet, s: Satellite) -> void:
	s.claimed = p
	shop_open = false
	salv = {"p": p, "sat": s, "t": 0.0, "air": SV_AIR, "hp": SV_HP, "fade": 0.0,
		"rooms": [], "cells": [], "doors": [], "walls": [], "objs": [], "boxes": [], "vents": [],
		"pickups": [], "enemies": [], "shots": [], "sfx": [], "texts": [],
		"bag": {}, "bag_tech": [], "drag": {}, "spawn_t": 8.0, "shot_cd": 0.0, "fire": false, "fire_once": false,
		"nav": null, "nav_dirty": true,
		"kills": 0, "leaving": false, "msg": "", "msg_t": 0.0, "end": ""}
	sv_build(s)
	var a: Vector2 = salv["airlock"]
	salv["you"] = {"pos": a + Vector2(70, 0), "vel": Vector2.ZERO, "moving": false, "walk": 0.0, "hurt": 0.0, "aim": 0.0}
	sv_msg("%s%s%s%s: move     Left click: shoot     Right click: drag metal boxes     %s: open / leave" % [key_name("sv_up"), key_name("sv_left"), key_name("sv_down"), key_name("sv_right"), key_name("use")], 10.0)


func sv_build(s: Satellite) -> void:
	var n_rooms: int = [4, 5, 3][s.style % 3]
	var cells: Array = [Vector2i(0, vrng.randi_range(0, 1))]
	var links: Array = []
	while cells.size() < n_rooms:
		# grow from the newest room most of the time, sometimes branch from an older one
		var from: Vector2i = cells[cells.size() - 1] if vrng.randf() < 0.7 else cells[vrng.randi() % cells.size()]
		var free: Array = []
		for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c: Vector2i = from + dv
			if c.x >= 0 and c.x < 3 and c.y >= 0 and c.y < 2 and not cells.has(c):
				free.append(c)
		if free.is_empty():
			continue
		var nc: Vector2i = free[vrng.randi() % free.size()]
		links.append([cells.find(from), cells.size()])
		cells.append(nc)
	# sometimes an extra door makes a loop
	for i in cells.size():
		for j in range(i + 1, cells.size()):
			var dd: Vector2i = (cells[i] as Vector2i) - (cells[j] as Vector2i)
			if absi(dd.x) + absi(dd.y) == 1 and not (links.has([i, j]) or links.has([j, i])) and vrng.randf() < 0.35:
				links.append([i, j])
	var rooms: Array = []
	for c in cells:
		rooms.append(Rect2(Vector2(c) * SV_CELL + Vector2.ONE * SV_WALL * 0.5, SV_CELL - Vector2.ONE * SV_WALL))
	salv["cells"] = cells
	var bounds := Rect2(Vector2(cells[0]) * SV_CELL, SV_CELL)
	for c in cells:
		bounds = bounds.merge(Rect2(Vector2(c) * SV_CELL, SV_CELL))
	salv["bounds"] = bounds.grow(24.0)
	salv["rooms"] = rooms

	# doors
	var doors: Array = []
	for l in links:
		var ca: Vector2i = cells[l[0]]
		var cb: Vector2i = cells[l[1]]
		var d := {"a": int(l[0]), "b": int(l[1]), "blocked": vrng.randf() < 0.65}
		if ca.y == cb.y:   # side by side: the wall between them is vertical
			d["vert"] = true
			d["c"] = Vector2(maxi(ca.x, cb.x) * SV_CELL.x, ca.y * SV_CELL.y + vrng.randf_range(110.0, SV_CELL.y - 110.0))
		else:
			d["vert"] = false
			d["c"] = Vector2(ca.x * SV_CELL.x + vrng.randf_range(120.0, SV_CELL.x - 120.0), maxi(ca.y, cb.y) * SV_CELL.y)
		doors.append(d)
	# always at least one covered doorway
	if not doors.is_empty() and not doors.any(func(x): return x["blocked"]):
		doors[vrng.randi() % doors.size()]["blocked"] = true
	salv["doors"] = doors
	sv_build_walls()

	# the airlock is in the outer wall of the first room
	var r0: Rect2 = rooms[0]
	salv["airlock"] = Vector2(r0.position.x + 8.0, r0.get_center().y)

	# metal boxes covering doorways
	var objs: Array = salv["objs"]
	for d in doors:
		if d["blocked"]:
			var sz := Vector2(64, SV_DOOR_W - 8.0) if d["vert"] else Vector2(SV_DOOR_W - 8.0, 64)
			objs.append({"k": "metal", "pos": d["c"], "home": d["c"], "size": sz, "hide": {}, "hp": 0, "hurt": 0.0})
	# lockers, loose boxes and vents in every room
	var boxes: Array = salv["boxes"]
	var vents: Array = salv["vents"]
	var last := rooms.size() - 1
	for i in rooms.size():
		var room: Rect2 = rooms[i]
		if i == last and rooms.size() > 1:
			boxes.append(sv_make_box("vault", sv_wall_spot(room, 54.0), s))
		else:
			for k in (2 if vrng.randf() < 0.4 else 1):
				boxes.append(sv_make_box("locker", sv_wall_spot(room, 38.0), s))
		for k in vrng.randi_range(4, 6):
			var metal := vrng.randf() < 0.3
			var pos := sv_free_spot(room, 64.0)
			if pos == Vector2.INF:
				continue
			var sz := Vector2.ONE * (vrng.randf_range(78.0, 90.0) if metal else vrng.randf_range(54.0, 68.0))
			# wooden boxes have it inside, metal ones sometimes stand on top of it
			var hide := sv_loot_item(pos) if vrng.randf() < (0.35 if metal else 0.7) else {}
			objs.append({"k": "metal" if metal else "wood", "pos": pos, "home": pos, "size": sz, "hide": hide,
				"hp": 0 if metal else SV_WOOD_HP, "hurt": 0.0})
		if i > 0 and vrng.randf() < 0.6:
			vents.append({"pos": sv_wall_spot(room, 26.0), "t": 0.0})
	if vents.is_empty() and rooms.size() > 1:
		vents.append({"pos": sv_wall_spot(rooms[last], 26.0), "t": 0.0})


## Solid strips around every room, with gaps where the doorways are.
func sv_build_walls() -> void:
	var walls: Array = salv["walls"]
	var w := SV_WALL * 0.5
	var rooms: Array = salv["rooms"]
	for i in rooms.size():
		var r: Rect2 = rooms[i]
		var o := r.grow(w)
		for side in 4:
			var upright := side < 2   # left, right, top, bottom
			var strip: Rect2 = [Rect2(o.position, Vector2(w, o.size.y)), Rect2(r.end.x, o.position.y, w, o.size.y),
				Rect2(o.position, Vector2(o.size.x, w)), Rect2(o.position.x, r.end.y, o.size.x, w)][side]
			var gap := INF
			for d in salv["doors"]:
				if d["vert"] == upright and (int(d["a"]) == i or int(d["b"]) == i) and strip.grow(2.0).has_point(d["c"]):
					gap = d["c"].y if upright else d["c"].x
			if gap == INF:
				walls.append(strip)
			elif upright:
				walls.append(Rect2(strip.position, Vector2(w, gap - SV_DOOR_W * 0.5 - strip.position.y)))
				walls.append(Rect2(strip.position.x, gap + SV_DOOR_W * 0.5, w, strip.end.y - gap - SV_DOOR_W * 0.5))
			else:
				walls.append(Rect2(strip.position, Vector2(gap - SV_DOOR_W * 0.5 - strip.position.x, w)))
				walls.append(Rect2(gap + SV_DOOR_W * 0.5, strip.position.y, strip.end.x - gap - SV_DOOR_W * 0.5, w))


## Is this spot clear of doorways, the airlock, boxes and lockers?
func sv_spot_ok(pos: Vector2, gap: float, deep := 226.0) -> bool:
	if pos.distance_to(salv["airlock"]) < 180.0:
		return false
	for d in salv["doors"]:
		# leave the floor clear on both sides of a doorway, so its box can always be pushed out of the way
		var off: Vector2 = (pos - (d["c"] as Vector2)).abs()
		if (off.x if d["vert"] else off.y) < deep and (off.y if d["vert"] else off.x) < 112.0:
			return false
	for o in salv["objs"] + salv["boxes"] + salv["vents"]:
		if pos.distance_to(o["pos"]) < gap:
			return false
	return true


## A random free spot in a room, or Vector2.INF if the room is full.
func sv_free_spot(room: Rect2, margin: float) -> Vector2:
	for attempt in 40:
		var pos := Vector2(vrng.randf_range(room.position.x + margin, room.end.x - margin), vrng.randf_range(room.position.y + margin, room.end.y - margin))
		if sv_spot_ok(pos, 105.0):
			return pos
	return Vector2.INF


## A random free spot along a room's wall (for lockers and vents).
func sv_wall_spot(room: Rect2, inset: float) -> Vector2:
	var pos := room.get_center()
	for attempt in 120:
		var f := vrng.randf_range(0.15, 0.85)
		match vrng.randi() % 4:
			0: pos = Vector2(lerpf(room.position.x, room.end.x, f), room.position.y + inset)
			1: pos = Vector2(lerpf(room.position.x, room.end.x, f), room.end.y - inset)
			2: pos = Vector2(room.position.x + inset, lerpf(room.position.y, room.end.y, f))
			_: pos = Vector2(room.end.x - inset, lerpf(room.position.y, room.end.y, f))
		if sv_spot_ok(pos, 110.0, 226.0 if attempt < 90 else 110.0):
			return pos
	return pos


func sv_make_box(kind: String, pos: Vector2, s: Satellite) -> Dictionary:
	var loot: Array = []
	if kind == "vault":
		if s.loot.begins_with("tech:"):
			loot.append({"m": s.loot, "n": 1})
		elif s.loot.begins_with("mats:"):
			for kv in s.loot.substr(5).split(","):
				var pair := kv.split("=")
				if int(pair[1]) > 0:
					loot.append({"m": pair[0], "n": int(pair[1])})
		else:
			loot.append({"m": "energy", "n": 150})
		loot.append({"m": "alloy", "n": vrng.randi_range(1, 2)})
		loot.append({"m": "gold", "n": vrng.randi_range(1, 3)})
		loot.append({"m": "crystal", "n": vrng.randi_range(1, 3)})
	else:
		for k in vrng.randi_range(2, 3):
			loot.append(sv_roll_loot())
	return {"k": kind, "pos": pos, "open": 0.0, "opening": false, "done": false, "loot": loot,
		"time": 2.0 if kind == "vault" else 0.8}


## One random thing found in a box or under a crate.
func sv_roll_loot() -> Dictionary:
	var r := vrng.randf()
	if r < 0.38:
		return {"m": "metal", "n": vrng.randi_range(2, 4)}
	elif r < 0.6:
		return {"m": "copper", "n": vrng.randi_range(1, 3)}
	elif r < 0.75:
		return {"m": "crystal", "n": vrng.randi_range(1, 2)}
	elif r < 0.85:
		return {"m": "gold", "n": vrng.randi_range(1, 2)}
	elif r < 0.9:
		return {"m": "alloy", "n": 1}
	elif r < 0.97:
		return {"m": "energy", "n": vrng.randi_range(40, 90)}
	return {"m": "food", "n": vrng.randi_range(20, 40)}


func sv_loot_item(pos: Vector2) -> Dictionary:
	var it := sv_roll_loot()
	it["pos"] = pos
	it["vel"] = Vector2.ZERO
	it["t"] = 0.0
	return it


# ---------------------------------------------------------------------
# Hitboxes: everything solid is a rectangle
# ---------------------------------------------------------------------
func sv_rect(c: Vector2, half: Vector2) -> Rect2:
	return Rect2(c - half, half * 2.0)


func sv_obj_rect(o: Dictionary) -> Rect2:
	return sv_rect(o["pos"], (o["size"] as Vector2) * 0.5)


func sv_box_rect(b: Dictionary) -> Rect2:
	return sv_rect(b["pos"], Vector2(48, 35) if b["k"] == "vault" else Vector2(32, 22))


## Everything you can bump into: walls, boxes, lockers. `skip` leaves out one box (the one you drag).
func sv_solids(skip := {}) -> Array:
	var out: Array = salv["walls"].duplicate()
	for o in salv["objs"]:
		if not is_same(o, skip):
			out.append(sv_obj_rect(o))
	for b in salv["boxes"]:
		out.append(sv_box_rect(b))
	return out


## Moves a hitbox by `mv`, sliding along anything solid. Returns where it ends up.
func sv_move(pos: Vector2, half: Vector2, mv: Vector2, solids: Array) -> Vector2:
	var n := maxi(1, int(ceil(mv.length() / 8.0)))   # small steps, so nothing is jumped over
	var st := mv / n
	var skin := Vector2(0.01, 0.01)
	for k in n:
		for axis in 2:
			if st[axis] == 0.0:
				continue
			var old := sv_rect(pos, half - skin)
			pos[axis] += st[axis]
			for s in solids:
				var r: Rect2 = s
				# (something already overlapping never traps you)
				if r.intersects(sv_rect(pos, half - skin)) and not r.intersects(old):
					pos[axis] = r.position[axis] - half[axis] if st[axis] > 0.0 else r.end[axis] + half[axis]
	return pos


## How far along a line (0..1) it hits a rectangle, or INF if it misses.
func sv_ray_rect(a: Vector2, v: Vector2, r: Rect2) -> float:
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		if absf(v[axis]) < 0.0001:
			if a[axis] < r.position[axis] or a[axis] > r.end[axis]:
				return INF
			continue
		var n := (r.position[axis] - a[axis]) / v[axis]
		var f := (r.end[axis] - a[axis]) / v[axis]
		t0 = maxf(t0, minf(n, f))
		t1 = minf(t1, maxf(n, f))
		if t0 > t1:
			return INF
	return t0


## Nothing solid between two points?
func sv_clear(a: Vector2, b: Vector2, rects: Array) -> bool:
	for r in rects:
		if sv_ray_rect(a, b - a, r) != INF:
			return false
	return true


## Distance from a point to the edge of a rectangle (0 inside it).
func sv_dist(p: Vector2, r: Rect2) -> float:
	return p.distance_to(p.clamp(r.position, r.end))


func sv_room_at(pos: Vector2) -> int:
	var rooms: Array = salv["rooms"]
	for i in rooms.size():
		if (rooms[i] as Rect2).has_point(pos):
			return i
	for i in rooms.size():
		if (rooms[i] as Rect2).grow(SV_WALL * 0.5 + 4.0).has_point(pos):
			return i
	return -1


func sv_clamp_in(r: int, pos: Vector2, margin: float) -> Vector2:
	var room: Rect2 = (salv["rooms"][r] as Rect2).grow(-margin)
	return Vector2(clampf(pos.x, room.position.x, room.end.x), clampf(pos.y, room.position.y, room.end.y))


## A box standing in a doorway blocks it.
func sv_door_blocked(d: Dictionary) -> bool:
	var dr := sv_door_rect(d)
	for o in salv["objs"]:
		if sv_obj_rect(o).intersects(dr):
			return true
	return false


## The doorway: a gap in the wall.
func sv_door_rect(d: Dictionary) -> Rect2:
	var c: Vector2 = d["c"]
	return sv_rect(c, Vector2(SV_WALL, SV_DOOR_W) * 0.5 if d["vert"] else Vector2(SV_DOOR_W, SV_WALL) * 0.5)


## A grid of where something of this size can be. Enemies use it to find a way around boxes.
func sv_make_nav(half: Vector2) -> AStarGrid2D:
	var g := AStarGrid2D.new()
	g.region = Rect2i(Vector2i.ZERO, Vector2i(SV_MAP / SV_NAV))
	g.cell_size = Vector2.ONE * SV_NAV
	g.offset = g.cell_size * 0.5
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	g.fill_solid_region(g.region, true)
	for r in salv["rooms"]:
		sv_nav_fill(g, sv_grow(r, -half), false)
	for d in salv["doors"]:
		var across := Vector2(half.x * 2.0 + SV_NAV, -half.y) if d["vert"] else Vector2(-half.x, half.y * 2.0 + SV_NAV)
		sv_nav_fill(g, sv_grow(sv_door_rect(d), across), false)
	for o in salv["objs"]:
		sv_nav_fill(g, sv_grow(sv_obj_rect(o), half), true)
	for b in salv["boxes"]:
		sv_nav_fill(g, sv_grow(sv_box_rect(b), half), true)
	return g


func sv_grow(r: Rect2, by: Vector2) -> Rect2:
	return r.grow_individual(by.x, by.y, by.x, by.y)


func sv_nav_fill(g: AStarGrid2D, r: Rect2, solid: bool) -> void:
	var a := Vector2i((r.position / SV_NAV - Vector2(0.5, 0.5)).ceil()).max(Vector2i.ZERO)
	var b := Vector2i((r.end / SV_NAV - Vector2(0.5, 0.5)).floor()).min(g.region.size - Vector2i.ONE)
	if b.x >= a.x and b.y >= a.y:
		g.fill_solid_region(Rect2i(a, b - a + Vector2i.ONE), solid)


## The nearest open square (when you are pressed against something, your own square counts as solid).
func sv_nav_free(g: AStarGrid2D, a: Vector2i, pos: Vector2) -> Vector2i:
	if not g.is_point_solid(a):
		return a
	var best := a
	var best_d := INF
	for x in range(-3, 4):
		for y in range(-3, 4):
			var c := a + Vector2i(x, y)
			if g.region.has_point(c) and not g.is_point_solid(c):
				var d := pos.distance_to(g.get_point_position(c))
				if d < best_d:
					best_d = d
					best = c
	return best


## Points to fly through to get as close to `to` as possible.
func sv_path(g: AStarGrid2D, from: Vector2, to: Vector2) -> Array:
	var top := g.region.size - Vector2i.ONE
	var a := Vector2i(from / SV_NAV).clamp(Vector2i.ZERO, top)
	var b := Vector2i(to / SV_NAV).clamp(Vector2i.ZERO, top)
	a = sv_nav_free(g, a, from)
	var pts := Array(g.get_point_path(a, b, true))
	if pts.size() > 1 and from.distance_to(pts[0]) < SV_NAV:
		pts.pop_front()   # the square you are already in
	return pts


func sv_msg(s: String, dur := 4.0) -> void:
	salv["msg"] = s
	salv["msg_t"] = dur


# ---------------------------------------------------------------------
# Controls (called from main.gd; mp is the mouse in map positions)
# ---------------------------------------------------------------------
func sv_screen_xf(size: Vector2) -> Transform2D:
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	var top := 70.0 * u
	var avail := Vector2(size.x - 32.0 * u, size.y - top - 16.0 * u)
	var b: Rect2 = salv.get("bounds", Rect2(Vector2.ZERO, SV_MAP))
	var k := minf(avail.x / b.size.x, avail.y / b.size.y)
	var center := Vector2(size.x * 0.5, top + avail.y * 0.5)
	return Transform2D(0.0, Vector2(k, k), 0.0, center - b.get_center() * k)


func sv_to_map(screen_pos: Vector2) -> Vector2:
	return sv_screen_xf(get_viewport().get_visible_rect().size).affine_inverse() * screen_pos


## Which way the movement keys point.
func sv_move_dir() -> Vector2:
	if sv_auto:
		return sv_auto_dir
	var d := Vector2.ZERO
	for k in [[keys["sv_left"], KEY_LEFT, Vector2.LEFT], [keys["sv_right"], KEY_RIGHT, Vector2.RIGHT], [keys["sv_up"], KEY_UP, Vector2.UP], [keys["sv_down"], KEY_DOWN, Vector2.DOWN]]:
		if Input.is_physical_key_pressed(k[0]) or Input.is_physical_key_pressed(k[1]):
			d += k[2]
	return d.normalized()


## Left mouse button: shoot while it is held down.
func sv_trigger(down: bool) -> void:
	if not inside_active():
		return
	salv["fire"] = down
	if down:
		salv["fire_once"] = true   # a very quick click still shoots


## Right mouse button: grab a metal box, or open a locker.
func sv_grab(mp: Vector2) -> void:
	if not inside_active() or salv["end"] != "":
		return
	var yp: Vector2 = salv["you"]["pos"]
	for o in salv["objs"]:
		var r := sv_obj_rect(o)
		if not r.grow(6.0).has_point(mp):
			continue
		if o["k"] == "wood":
			sv_msg("That box is wood: shoot it with left click to break it!")
		elif sv_dist(yp, r) > SV_REACH or not sv_clear(yp, o["pos"], salv["walls"]):
			sv_msg("Too far away. Move closer to that box.")
		else:
			salv["drag"] = {"obj": o, "off": (o["pos"] as Vector2) - mp}
		return
	for b in salv["boxes"]:
		if sv_box_rect(b).grow(8.0).has_point(mp):
			sv_open(b)
			return


func sv_release() -> void:
	if inside_active():
		salv["drag"] = {}


func sv_open(b: Dictionary) -> void:
	var yp: Vector2 = salv["you"]["pos"]
	if b["done"]:
		sv_msg("Already empty.")
	elif sv_dist(yp, sv_box_rect(b)) > SV_REACH or not sv_clear(yp, b["pos"], salv["walls"]):
		sv_msg("Too far away. Move closer to open it.")
	else:
		b["opening"] = true


## What E would use right now: a locker, {"airlock": true}, or {} for nothing.
func sv_usable() -> Dictionary:
	var yp: Vector2 = salv["you"]["pos"]
	var best := {}
	var best_d := 90.0
	for b in salv["boxes"]:
		var d := sv_dist(yp, sv_box_rect(b))
		if not b["done"] and not b["opening"] and d < best_d and sv_clear(yp, b["pos"], salv["walls"]):
			best_d = d
			best = b
	if yp.distance_to(salv["airlock"]) < minf(130.0, best_d + 40.0):
		return {"airlock": true}
	return best


## The E key.
func sv_use() -> void:
	if not inside_active() or salv["end"] != "":
		return
	var b := sv_usable()
	if b.has("airlock"):
		sv_leave("ok")
	elif not b.is_empty():
		sv_open(b)
	else:
		sv_msg("Nothing to use here. E opens lockers, and leaves at the airlock.", 2.5)


## Shoots toward the mouse. The shot stops at the first thing in the way.
func sv_fire() -> void:
	var you: Dictionary = salv["you"]
	var yp: Vector2 = you["pos"]
	var v := Vector2.from_angle(float(you["aim"])) * SV_SHOT_RANGE
	salv["shot_cd"] = SV_SHOT_CD
	var f := 1.0
	var hit := {}
	for r in salv["walls"]:
		f = minf(f, sv_ray_rect(yp, v, r))
	for b in salv["boxes"]:
		f = minf(f, sv_ray_rect(yp, v, sv_box_rect(b)))
	for o in salv["objs"]:
		var k := sv_ray_rect(yp, v, sv_obj_rect(o))
		if k < f:
			f = k
			hit = o
	for e in salv["enemies"]:
		var rad := float(e["r"]) + 5.0
		var k := 0.0 if yp.distance_to(e["pos"]) < rad else Geometry2D.segment_intersects_circle(yp, yp + v, e["pos"], rad)
		if k >= 0.0 and k < f:
			f = k
			hit = e
	var at := yp + v * f
	salv["shots"].append({"a": yp + v.normalized() * minf(40.0, f * SV_SHOT_RANGE), "b": at, "t": 0.14})
	if hit.has("spd"):
		sv_hit_enemy(hit, v.normalized())
	elif hit.get("k", "") == "wood":
		sv_hit_wood(hit, at)
	else:
		sv_sparks(at, Color("80d8ff") if hit.is_empty() else Color("ffe082"), 4)


func sv_hit_enemy(e: Dictionary, dir: Vector2) -> void:
	var ep: Vector2 = e["pos"]
	e["hp"] = float(e["hp"]) - 1.0
	e["hurt"] = 0.18
	e["pos"] = sv_move(ep, Vector2.ONE * float(e["r"]) * 0.9, dir * 14.0, sv_solids())
	sv_sparks(ep, Color("80d8ff"), 6)
	if float(e["hp"]) <= 0.0:
		salv["enemies"].erase(e)
		salv["kills"] = int(salv["kills"]) + 1
		sv_sparks(ep, Color("ffab40"), 18)
		if vrng.randf() < 0.35:
			salv["pickups"].append({"m": "metal" if vrng.randf() < 0.6 else "copper", "n": 1, "pos": ep, "vel": Vector2.from_angle(vrng.randf() * TAU) * 120.0, "t": 0.0})


func sv_hit_wood(o: Dictionary, at: Vector2) -> void:
	o["hp"] = int(o["hp"]) - 1
	o["hurt"] = 0.15
	sv_sparks(at, Color("d7a86e"), 7)
	if int(o["hp"]) > 0:
		return
	var pos: Vector2 = o["pos"]
	for i in salv["objs"].size():
		if is_same(salv["objs"][i], o):
			salv["objs"].remove_at(i)
			break
	salv["nav_dirty"] = true
	sv_sparks(pos, Color("8d6e63"), 22)
	sv_sparks(pos, Color("d7a86e"), 14)
	var hide: Dictionary = o["hide"]
	if not hide.is_empty():
		hide["pos"] = pos
		salv["pickups"].append(hide)


func sv_collect(it: Dictionary) -> void:
	salv["pickups"].erase(it)
	var m: String = it["m"]
	var n: int = int(it["n"])
	var bag: Dictionary = salv["bag"]
	var label := ""
	var col := Color.WHITE
	if m.begins_with("tech:"):
		var id := m.substr(5)
		salv["bag_tech"].append(id)
		label = TECH[id]["name"] + "!"
		col = Color("80d8ff")
	else:
		bag[m] = int(bag.get(m, 0)) + n
		if MATS.has(m):
			label = "+%d %s" % [n, MATS[m]["name"]]
			col = MATS[m]["color"]
		elif m == "energy":
			label = "+%d energy" % n
			col = Color("ffe082")
		else:
			label = "+%d food" % n
			col = Color("c5e1a5")
	salv["texts"].append({"pos": it["pos"], "s": label, "col": col, "t": 1.4})
	sv_sparks(it["pos"], col, 8)


## The LEAVE button: go home if you are at the airlock, or light it up so you can find it.
func sv_request_leave() -> void:
	if (salv["you"]["pos"] as Vector2).distance_to(salv["airlock"]) < 130.0:
		sv_leave("ok")
	else:
		salv["leaving"] = not salv["leaving"]
		sv_msg("Fly back to the glowing airlock to go home." if salv["leaving"] else "Staying a bit longer.")


func sv_sparks(pos: Vector2, col: Color, n: int) -> void:
	for i in n:
		salv["sfx"].append({"pos": pos, "vel": Vector2.from_angle(vrng.randf() * TAU) * vrng.randf_range(60.0, 260.0), "life": vrng.randf_range(0.3, 0.7), "col": col})


# ---------------------------------------------------------------------
# Every frame inside
# ---------------------------------------------------------------------
func sv_update(delta: float) -> void:
	salv["t"] = float(salv["t"]) + delta
	salv["fade"] = minf(1.0, float(salv["fade"]) + delta * 2.5)
	salv["msg_t"] = maxf(0.0, float(salv["msg_t"]) - delta)
	salv["shot_cd"] = maxf(0.0, float(salv["shot_cd"]) - delta)
	if salv["end"] != "":
		salv["end_t"] = float(salv["end_t"]) - delta
		if float(salv["end_t"]) <= 0.0:
			sv_finish()
		return
	if sv_auto:
		sv_autoplay(delta)
	salv["air"] = float(salv["air"]) - delta
	if float(salv["air"]) <= 0.0:
		sv_leave("air")
		return
	var you: Dictionary = salv["you"]
	var yp: Vector2 = you["pos"]
	you["hurt"] = maxf(0.0, float(you["hurt"]) - delta)

	# flying around
	var mp := sv_to_map(mouse)
	var want := sv_move_dir()
	var vel: Vector2 = (you["vel"] as Vector2).move_toward(want * SV_SPEED, SV_ACCEL * delta)
	if delta > 0.0 and vel != Vector2.ZERO:
		var np := sv_move(yp, SV_YOU, vel * delta, sv_solids())
		vel = (np - yp) / delta   # bumping into something stops you
		yp = np
	you["vel"] = vel
	you["pos"] = yp
	you["moving"] = want != Vector2.ZERO
	if mp.distance_to(yp) > 4.0:
		you["aim"] = (mp - yp).angle()
	if salv["leaving"] and yp.distance_to(salv["airlock"]) < 100.0:
		sv_leave("ok")
		return

	# shooting (not while you are holding a box)
	if (salv["fire"] or salv["fire_once"]) and float(salv["shot_cd"]) <= 0.0 and (salv["drag"] as Dictionary).is_empty():
		sv_fire()
		salv["fire_once"] = false

	# dragging a metal box: it bumps into walls, other boxes and you
	for o in salv["objs"]:
		o["hurt"] = maxf(0.0, float(o["hurt"]) - delta)
	var dr: Dictionary = salv["drag"]
	if dr.has("obj"):
		var o: Dictionary = dr["obj"]
		var op: Vector2 = o["pos"]
		if sv_dist(yp, sv_obj_rect(o)) > SV_REACH + 40.0:
			salv["drag"] = {}
			sv_msg("You let go: too far from the box.", 2.0)
		else:
			var solids := sv_solids(o)
			solids.append(sv_rect(yp, SV_YOU))
			var mv := (mp + (dr["off"] as Vector2) - op).limit_length(SV_DRAG_SPEED * delta)
			o["pos"] = sv_move(op, (o["size"] as Vector2) * 0.5, mv, solids)
			if op.distance_to(o["pos"]) > 0.3:
				salv["nav_dirty"] = true
				if vrng.randf() < delta * 12.0:
					sv_sparks(op + Vector2(vrng.randf_range(-20, 20), vrng.randf_range(-20, 20)), Color(0.7, 0.7, 0.75), 1)
		# a box moved off its spot shows what was hidden underneath
		var hide: Dictionary = o["hide"]
		if not hide.is_empty() and (o["pos"] as Vector2).distance_to(o["home"]) > (o["size"] as Vector2).x * 0.75:
			hide["pos"] = o["home"]
			salv["pickups"].append(hide)
			o["hide"] = {}
			sv_msg("Something was hidden under that box!")
			sv_sparks(o["home"], Color("fff59d"), 10)

	# opening boxes
	for b in salv["boxes"]:
		if b["opening"] and not b["done"]:
			if sv_dist(yp, sv_box_rect(b)) > SV_REACH + 40.0:
				b["opening"] = false
				continue
			b["open"] = float(b["open"]) + delta / float(b["time"])
			if float(b["open"]) >= 1.0:
				b["open"] = 1.0
				b["done"] = true
				b["opening"] = false
				var bp: Vector2 = b["pos"]
				var room := sv_room_at(bp)
				var out: Vector2 = ((salv["rooms"][room] as Rect2).get_center() - bp).normalized() if room >= 0 else Vector2.DOWN
				for it in b["loot"]:
					var item: Dictionary = (it as Dictionary).duplicate()
					item["pos"] = bp
					item["vel"] = out.rotated(vrng.randf_range(-0.9, 0.9)) * vrng.randf_range(140.0, 260.0)
					item["t"] = 0.0
					salv["pickups"].append(item)
				sv_sparks(bp, Color("fff59d"), 16)
				if b["k"] == "vault":
					sv_msg("The vault is open! Grab the loot and get out!")

	# loot slides to a stop, and you pick up what you walk over
	for i in range(salv["pickups"].size() - 1, -1, -1):
		var it: Dictionary = salv["pickups"][i]
		it["t"] = float(it["t"]) + delta
		var ip: Vector2 = it["pos"]
		var v: Vector2 = it["vel"]
		# loot close to you drifts into your hands
		var near_d := ip.distance_to(yp)
		if float(it["t"]) > 0.5 and near_d < 120.0 and near_d > 1.0 and sv_clear(ip, yp, salv["walls"]):
			ip += (yp - ip) / near_d * minf(near_d, 260.0 * delta)
		ip += v * delta
		it["vel"] = v * exp(-5.0 * delta)
		var r := sv_room_at(ip)
		if r >= 0:
			ip = sv_clamp_in(r, ip, 16.0)
		it["pos"] = ip
		if float(it["t"]) > 0.5 and sv_dist(ip, sv_rect(yp, SV_YOU)) < 40.0:
			sv_collect(it)

	sv_update_enemies(delta, yp)

	# little effects
	for i in range(salv["sfx"].size() - 1, -1, -1):
		var f: Dictionary = salv["sfx"][i]
		f["life"] = float(f["life"]) - delta
		f["pos"] = (f["pos"] as Vector2) + (f["vel"] as Vector2) * delta
		f["vel"] = (f["vel"] as Vector2) * exp(-4.0 * delta)
		if float(f["life"]) <= 0.0:
			salv["sfx"].remove_at(i)
	for i in range(salv["shots"].size() - 1, -1, -1):
		var s: Dictionary = salv["shots"][i]
		s["t"] = float(s["t"]) - delta
		if float(s["t"]) <= 0.0:
			salv["shots"].remove_at(i)
	for i in range(salv["texts"].size() - 1, -1, -1):
		var tx: Dictionary = salv["texts"][i]
		tx["t"] = float(tx["t"]) - delta
		tx["pos"] = (tx["pos"] as Vector2) + Vector2(0, -40) * delta
		if float(tx["t"]) <= 0.0:
			salv["texts"].remove_at(i)

	if float(salv["hp"]) <= 0.0:
		sv_leave("hurt")




func sv_update_enemies(delta: float, yp: Vector2) -> void:
	var enemies: Array = salv["enemies"]
	# new scrap-mites crawl in through vents (and sometimes the airlock), more and more often
	salv["spawn_t"] = float(salv["spawn_t"]) - delta
	var t_in := float(salv["t"])
	if float(salv["spawn_t"]) <= 0.0:
		salv["spawn_t"] = maxf(3.0, 9.0 - t_in * 0.05) * vrng.randf_range(0.8, 1.2)
		if enemies.size() < 4 + int(t_in / 35.0):
			var at: Vector2 = salv["airlock"] + Vector2(40, 0)
			var vents: Array = salv["vents"]
			if not vents.is_empty() and vrng.randf() < 0.75:
				var v: Dictionary = vents[vrng.randi() % vents.size()]
				at = v["pos"]
				v["t"] = 1.0
			var drone := vrng.randf() < 0.25 + minf(0.25, t_in / 400.0)
			enemies.append({"k": "drone" if drone else "mite", "pos": at, "hp": 4.0 if drone else 2.0,
				"r": 22.0 if drone else 16.0, "spd": 95.0 if drone else 150.0, "dmg": 16.0 if drone else 10.0,
				"path": [], "repath": 0.0, "hurt": 0.0, "anim": vrng.randf() * 10.0, "born": 0.6, "face": 0.0})
	for v in salv["vents"]:
		v["t"] = maxf(0.0, float(v["t"]) - delta)

	if enemies.is_empty():
		return
	var you: Dictionary = salv["you"]
	var me_r := sv_rect(yp, SV_YOU)
	var solids := sv_solids()
	for e in enemies:
		e["anim"] = float(e["anim"]) + delta * 12.0
		e["hurt"] = maxf(0.0, float(e["hurt"]) - delta)
		if float(e["born"]) > 0.0:
			e["born"] = float(e["born"]) - delta
			continue
		var ep: Vector2 = e["pos"]
		var rad := float(e["r"])
		var half := Vector2.ONE * rad * 0.9
		var sees := sv_clear(ep, yp, solids)
		if sees and sv_dist(ep, me_r) < rad + 6.0:
			# biting you
			salv["hp"] = float(salv["hp"]) - float(e["dmg"]) * delta
			you["hurt"] = 0.25
			e["face"] = (yp - ep).angle()
			continue
		# fly straight at you when it sees you, otherwise find a way around (or wait at the boxes)
		var goal := yp
		if not sees:
			e["repath"] = float(e["repath"]) - delta
			if float(e["repath"]) <= 0.0:
				e["repath"] = 0.4
				if salv["nav"] == null or salv["nav_dirty"]:
					salv["nav"] = sv_make_nav(Vector2.ONE * 21.0)
					salv["nav_dirty"] = false
				e["path"] = sv_path(salv["nav"], ep, yp)
			var pth: Array = e["path"]
			while not pth.is_empty() and ep.distance_to(pth[0]) < 8.0:
				pth.pop_front()
			goal = pth[0] if not pth.is_empty() else ep
		else:
			e["repath"] = 0.0
		var mv := (goal - ep).limit_length(float(e["spd"]) * delta)
		if mv.length() > 0.01:
			e["face"] = mv.angle()
		# keep apart from each other
		for o in enemies:
			if not is_same(o, e):
				var off: Vector2 = ep - (o["pos"] as Vector2)
				var md := rad + float(o["r"])
				if off.length() < md and off.length() > 0.01:
					mv += off.normalized() * (md - off.length()) * minf(0.5, delta * 8.0)
		e["pos"] = sv_move(ep, half, mv, solids)


# ---------------------------------------------------------------------
# Leaving
# ---------------------------------------------------------------------
## Starts the short "flying home" screen. why: "ok" (through the airlock), "hurt" or "air".
func sv_leave(why: String) -> void:
	salv["end"] = why
	salv["end_t"] = 2.2
	salv["drag"] = {}
	if why != "ok":
		# knocked out or out of air: your crew pulls you out, but half the bag is lost
		var bag: Dictionary = salv["bag"]
		for m in bag:
			bag[m] = int(bag[m]) / 2


func sv_finish() -> void:
	var s: Satellite = salv["sat"]
	var bag: Dictionary = salv["bag"]
	var got := {}
	for m in MAT_ORDER:
		if int(bag.get(m, 0)) > 0:
			got[m] = int(bag[m])
	var why: String = salv["end"]
	if sv_auto:
		print("SAT finished: ", why, "  bag ", bag, "  tech ", salv["bag_tech"], "  kills ", salv["kills"], "  time %.0fs" % float(salv["t"]))
	var techs: Array = (salv["bag_tech"] as Array).duplicate()
	if salv["p"] == me:
		my_sats += 1
	salv = {}
	# what you found is added through act(), so online every computer adds it at the same moment
	act(["sv_done", s.uid if s != null else 0, got, int(bag.get("energy", 0)), int(bag.get("food", 0)), techs, why])


## Add what a player brought home from a satellite (from act(["sv_done", ...])).
func sv_apply(p: Planet, s: Satellite, got: Dictionary, energy: int, food: int, techs: Array, why: String) -> void:
	if p == null:
		return
	var gain := {}
	var parts: Array = []
	for m in MAT_ORDER:
		if int(got.get(m, 0)) > 0:
			gain[m] = int(got[m])
			parts.append("+%d %s" % [int(got[m]), MATS[m]["name"]])
	if p.alive:
		add_mats(p, gain)
		if energy > 0:
			p.energy += energy
			parts.append("+%d energy" % energy)
		if food > 0:
			p.food += food
			parts.append("+%d food" % food)
	if s != null:
		s.explored = true
		s.claimed = null
	if p.alive:
		for id in techs:
			apply_loot(p, "tech:" + str(id))
	if why == "ok":
		say(p, "Back home! " + (", ".join(PackedStringArray(parts)) if not parts.is_empty() else "The satellite was empty."), Color("b9f6ca"))
	else:
		say(p, "Your crew pulled you out and half the loot was lost. " + ", ".join(PackedStringArray(parts)), Color("ffab91"))


## Throw everything away (your planet was destroyed, or the match ended).
func sv_abort() -> void:
	var s: Satellite = salv["sat"]
	salv = {}
	if s != null:
		act(["sv_abort", s.uid])


# ---------------------------------------------------------------------
# Test helper (`-- --play --sat --satauto`): plays the satellite by itself with the same
# controls you have (move, aim, shoot, drag, use), and prints what happens.
# ---------------------------------------------------------------------
var sv_auto: bool = false
var sv_auto_dir: Vector2 = Vector2.ZERO


func sv_auto_aim(mp: Vector2) -> void:
	mouse = sv_screen_xf(get_viewport().get_visible_rect().size) * mp


## Steers along a path. Returns true when it can't get any closer.
func sv_auto_go(to: Vector2) -> bool:
	var yp: Vector2 = salv["you"]["pos"]
	var pth := sv_path(sv_make_nav(SV_YOU + Vector2(2, 2)), yp, to)
	while not pth.is_empty() and yp.distance_to(pth[0]) < 6.0:
		pth.pop_front()
	if pth.is_empty():
		return true
	sv_auto_dir = yp.direction_to(pth[0])
	return false


func sv_autoplay(delta: float) -> void:
	var a: Dictionary = salv.get("auto", {"skip": []})
	salv["auto"] = a
	sv_auto_dir = Vector2.ZERO
	salv["fire"] = false
	var yp: Vector2 = salv["you"]["pos"]
	var solids := sv_solids()
	for s in solids:
		if (s as Rect2).intersects(sv_rect(yp, SV_YOU - Vector2(0.5, 0.5))):
			print("SAT BUG: inside something solid at ", yp, " ", s)
	for e in salv["enemies"]:
		if float(e["born"]) <= 0.0 and yp.distance_to(e["pos"]) < 500.0 and sv_clear(yp, e["pos"], solids):
			sv_release()
			sv_auto_aim(e["pos"])
			salv["fire"] = true
			return
	# one job at a time; give up on it after a while
	a["time"] = float(a.get("time", 0.0)) + delta
	var job: Dictionary = a.get("job", {})
	if float(a["time"]) > 12.0 and not job.is_empty():
		print("SAT gave up on ", job["do"], " at ", job["pos"])
		a["skip"].append(job["pos"])
		job = {}
		sv_release()
	if job.is_empty():
		job = sv_auto_pick(a["skip"])
		a["job"] = job
		a["time"] = 0.0
	if job.is_empty():
		salv["leaving"] = true
		sv_auto_go(salv["airlock"] + Vector2(60, 0))
		return
	var o: Dictionary = job["o"]
	var done := false
	match job["do"]:
		"loot":
			done = not salv["pickups"].any(func(x): return is_same(x, o))
			if not done:
				sv_auto_go(o["pos"])
		"open":
			done = o["done"]
			if not done and not o["opening"]:
				if sv_usable().has("time") and is_same(sv_usable(), o):
					sv_use()
				else:
					sv_auto_go(o["pos"])
		"break":
			done = not salv["objs"].any(func(x): return is_same(x, o))
			if not done:
				if yp.distance_to(o["pos"]) < 400.0 and sv_clear(yp, o["pos"], sv_solids(o)):
					sv_auto_aim(o["pos"])
					salv["fire"] = true
				else:
					sv_auto_go(o["pos"])
		"drag":
			# out of the doorway: pushed well past it, or slid aside along the wall
			var dd: Dictionary = job["door"]
			var away: Vector2 = ((o["pos"] as Vector2) - (dd["c"] as Vector2)).abs()
			done = (away.x if dd["vert"] else away.y) > 142.0 or (away.y if dd["vert"] else away.x) > 125.0
			if done:
				sv_release()
				print("SAT doorway cleared")
			elif (salv["drag"] as Dictionary).is_empty():
				if sv_dist(yp, sv_obj_rect(o)) < 110.0 and sv_clear(yp, o["pos"], salv["walls"]):
					sv_grab(o["pos"])
					# push it on into the next room
					var c: Vector2 = job["door"]["c"]
					job["to"] = c + (Vector2(signf(c.x - yp.x) * 150.0, 0) if job["door"]["vert"] else Vector2(0, signf(c.y - yp.y) * 150.0))
				else:
					sv_auto_go(o["pos"])
			else:
				var to: Vector2 = job["to"]
				job["held"] = float(job.get("held", 0.0)) + delta
				if float(job["held"]) > 2.0:   # something behind it: try sliding it to one side, then the other
					var s := 190.0 if fmod(float(job["held"]), 4.0) > 2.0 else -190.0
					to = (o["pos"] as Vector2) + (Vector2(0, s) if dd["vert"] else Vector2(s, 0))
				sv_auto_aim(to)
				if sv_dist(yp, sv_obj_rect(o)) > 100.0:
					sv_auto_dir = yp.direction_to(o["pos"])
	if done:
		a["job"] = {}


## The next thing to do that can be reached from here.
func sv_auto_pick(skip: Array) -> Dictionary:
	var yp: Vector2 = salv["you"]["pos"]
	var g := sv_make_nav(SV_YOU + Vector2(2, 2))
	var jobs: Array = []
	for it in salv["pickups"]:
		jobs.append({"do": "loot", "o": it, "pos": it["pos"], "r": 75.0})
	for o in salv["objs"]:
		if o["k"] == "wood":
			jobs.append({"do": "break", "o": o, "pos": o["pos"], "r": 130.0})
	for b in salv["boxes"]:
		if not b["done"]:
			jobs.append({"do": "open", "o": b, "pos": b["pos"], "r": 110.0})
	for d in salv["doors"]:
		for o in salv["objs"]:
			if o["k"] == "metal" and sv_obj_rect(o).intersects(sv_door_rect(d)):
				jobs.append({"do": "drag", "o": o, "pos": o["pos"], "door": d, "r": 130.0})
	for j in jobs:
		if skip.has(j["pos"]):
			continue
		var pth := sv_path(g, yp, j["pos"])
		var end: Vector2 = pth[pth.size() - 1] if not pth.is_empty() else yp
		if end.distance_to(j["pos"]) < float(j["r"]) and sv_clear(end, j["pos"], salv["walls"]):
			return j
	return {}
