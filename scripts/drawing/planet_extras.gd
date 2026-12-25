extends RefCounted
## The rings and moons around one planet globe. The far half goes on a node just under the globe,
## the near half on a node just over it, so rings and moons really pass behind and in front.

const Looks := preload("res://scripts/drawing/looks.gd")
const RING_SHADER := preload("res://shaders/ring.gdshader")
const MOON_SHADER := preload("res://shaders/moon.gdshader")
const TILT := -0.3        # how much the rings lean
const SQUASH := 0.3       # how flat their circle looks
const REACH := 3.0        # nothing is farther out than this many planet radii

var back: Node2D
var front: Node2D
var look: Array = []
var rings: Array = []     # the materials of the two ring halves
var moons: Array = []     # {far, near (the two pictures), mat, dist, speed, start, lean, size}


## globe: the planet's node; the extras go right under and over it, in the same parent.
func _init(globe: Node) -> void:
	var layer := globe.get_parent()
	back = Node2D.new()
	front = Node2D.new()
	layer.add_child(back)
	layer.move_child(back, globe.get_index())
	layer.add_child(front)
	layer.move_child(front, globe.get_index() + 1)


func free_nodes() -> void:
	back.queue_free()
	front.queue_free()


static func square(half: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])


func add_shape(to: Node2D, mat: ShaderMaterial, pts: PackedVector2Array) -> Polygon2D:
	var pl := Polygon2D.new()
	pl.polygon = pts
	pl.material = mat
	to.add_child(pl)
	return pl


static func moon_material(kind: int, seed_v: float) -> ShaderMaterial:
	var d: Dictionary = Looks.MOONS[kind]
	var m := ShaderMaterial.new()
	m.shader = MOON_SHADER
	m.set_shader_parameter("base_col", Looks.v3(d["base"]))
	m.set_shader_parameter("dark_col", Looks.v3(d["dark"]))
	m.set_shader_parameter("glow_col", Looks.v3(d.get("glow", Color.BLACK)))
	m.set_shader_parameter("glow_amt", d.get("glow_amt", 0.0))
	m.set_shader_parameter("style", d["style"])
	m.set_shader_parameter("seed", seed_v)
	return m


## Builds the rings and moons of a look (only when it changed).
func set_look(to: Array) -> void:
	if to == look:
		return
	look = to.duplicate()
	for n in [back, front]:
		for c in n.get_children():
			c.free()
	rings.clear()
	moons.clear()
	if int(look[Looks.RING]) > 0:
		for half in 2:
			var m := ShaderMaterial.new()
			m.shader = RING_SHADER
			m.set_shader_parameter("squash", SQUASH)
			m.set_shader_parameter("front", half)
			m.set_shader_parameter("style", look[Looks.RING])
			m.set_shader_parameter("col", Looks.v3(Looks.RING_COLS[look[Looks.RING_COL]][1]))
			m.set_shader_parameter("rainbow", 1.0 if int(look[Looks.RING_COL]) == Looks.RING_RAINBOW else 0.0)
			var h := 2.3 * (SQUASH if half == 1 else -SQUASH)
			add_shape(front if half == 1 else back, m, PackedVector2Array([Vector2(-2.3, 0), Vector2(2.3, 0), Vector2(2.3, h), Vector2(-2.3, h)]))
			rings.append(m)
	for i in 3:
		var kind := int(look[Looks.MOON + i * 2])
		if kind == 0:
			continue
		var m := moon_material(kind, 1.0 + i * 2.3)
		moons.append({"mat": m, "far": add_shape(back, m, square(1.0)), "near": add_shape(front, m, square(1.0)),
			"dist": [1.75, 2.2, 2.6][i], "speed": [0.42, 0.29, 0.21][i], "start": [0.6, 2.9, 4.7][i], "lean": [0.0, 0.35, -0.3][i],
			"size": float(Looks.MOON_SIZES[look[Looks.MOON + i * 2 + 1]][1])})


## Every frame: put them around a planet at c with radius r. turn is the camera's rotation, sun points to the light.
func place(c: Vector2, r: float, turn: float, sun: Vector2, t: float) -> void:
	back.visible = true
	front.visible = true
	for n in [back, front]:
		n.position = c
		n.rotation = turn + TILT
		n.scale = Vector2(r, r)
	var l := sun.rotated(-turn - TILT)
	for m in rings:
		m.set_shader_parameter("light_dir", l)
	for mo in moons:
		var a: float = mo["start"] + t * float(mo["speed"])
		var p := (Vector2(cos(a), sin(a) * SQUASH) * float(mo["dist"])).rotated(mo["lean"])
		var near := sin(a) >= 0.0
		mo["near"].visible = near
		mo["far"].visible = not near
		var sc: float = float(mo["size"]) * (1.0 + 0.12 * sin(a))
		for part in ["near", "far"]:
			mo[part].position = p
			mo[part].scale = Vector2(sc, sc)
		mo["mat"].set_shader_parameter("light_dir", l)
		mo["mat"].set_shader_parameter("turn", t * 0.1)


func hide() -> void:
	back.visible = false
	front.visible = false
