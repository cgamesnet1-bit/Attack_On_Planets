extends Node
## Low quality. The full shaders work out every spot of the planets, the sun and the sky again in every
## frame, which is far too much for an old computer. Here each of them is painted once into a picture,
## and simple shaders (shaders/*_low.gdshader) show that picture. Only looks: a match never depends on it.

const Looks := preload("res://scripts/drawing/looks.gd")
const PLANET := preload("res://shaders/planet.gdshader")
const PLANET_LOW := preload("res://shaders/planet_low.gdshader")
const SUN := preload("res://shaders/sun.gdshader")
const SUN_LOW := preload("res://shaders/sun_low.gdshader")
const SPACE := preload("res://shaders/space.gdshader")
const SPACE_LOW := preload("res://shaders/space_low.gdshader")
const PX := 384            # how sharp a planet's picture is
const SUN_PX := 1024
const MOST := 40           # pictures kept before starting over

var paints: Dictionary = {}   # key -> picture, or null while it is being painted
var jobs: Array = []          # [key, viewport, the frame it started]
var stars: ImageTexture = null
var works := DisplayServer.get_name() != "headless"


func _process(_delta: float) -> void:
	if jobs.is_empty() or Engine.get_process_frames() < int(jobs[0][2]) + 3:
		return
	var job: Array = jobs.pop_front()   # one a frame, so there is no hitch
	var vp: SubViewport = job[1]
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img != null and not img.is_empty():
		img.generate_mipmaps()
		paints[job[0]] = ImageTexture.create_from_image(img)


## A picture by its key, or null while it is being painted. build(viewport) puts in what to paint.
func picture(key: String, size: Vector2i, clear: bool, build: Callable) -> Texture2D:
	if not works:
		return null
	if not paints.has(key):
		if paints.size() >= MOST and jobs.is_empty():
			paints.clear()
		paints[key] = null
		var vp := SubViewport.new()
		vp.size = size
		vp.transparent_bg = clear
		vp.disable_3d = true
		build.call(vp)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		jobs.append([key, vp, Engine.get_process_frames()])
	return paints[key]


## A planet node made of two shapes: the glow around it, then its surface. Uses the simple shader when low.
func globe(n: Node2D, low: bool) -> void:
	var halo: ShaderMaterial = (n.get_child(0) as Polygon2D).material
	var surf: ShaderMaterial = (n.get_child(1) as Polygon2D).material
	if not low:
		if surf.shader != PLANET:
			surf.shader = PLANET
			halo.shader = PLANET
		return
	var key := "%s%s%s%s%s" % [surf.get_shader_parameter("land_col"), surf.get_shader_parameter("ocean_col"),
		surf.get_shader_parameter("seed"), surf.get_shader_parameter("style"), surf.get_shader_parameter("cloud_amt")]
	var was: String = surf.get_meta("paint", "")
	if was == key and surf.shader == PLANET_LOW:
		return
	surf.shader = PLANET   # until its picture is ready
	var tex := picture(key, Vector2i(PX * 2, PX), false, func(vp: SubViewport) -> void:
		for half in 2:
			var m: ShaderMaterial = surf.duplicate()
			for v in [["mode", 0], ["planet_r", 1.0], ["bake", half + 1], ["quality", 2], ["damage", 0.0], ["flash", 0.0], ["dead", 0.0], ["cloud_rot", 0.0], ["light_dir", Vector2(0.7, -0.7)]]:
				m.set_shader_parameter(v[0], v[1])
			var pl := Polygon2D.new()
			var h := 0.5 / 0.49
			pl.polygon = PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
			pl.material = m
			pl.position = Vector2(PX * (half + 0.5), PX * 0.5)
			pl.scale = Vector2.ONE * PX * 0.49
			vp.add_child(pl))
	if tex != null:
		surf.set_meta("paint", key)
		surf.set_shader_parameter("paint", tex)
		surf.shader = PLANET_LOW
		halo.shader = PLANET_LOW


func sun(m: ShaderMaterial, low: bool) -> void:
	if not low:
		if m.shader != SUN:
			m.shader = SUN
		return
	if m.shader == SUN_LOW:
		return
	var tex := picture("sun", Vector2i(SUN_PX, SUN_PX), true, func(vp: SubViewport) -> void:
		var r := ColorRect.new()
		r.size = Vector2(SUN_PX, SUN_PX)
		var sm := ShaderMaterial.new()
		sm.shader = SUN
		sm.set_shader_parameter("core", 0.3)
		r.material = sm
		vp.add_child(r))
	if tex != null:
		m.set_shader_parameter("paint", tex)
		m.shader = SUN_LOW


func space(m: ShaderMaterial, low: bool) -> void:
	var want: Shader = SPACE_LOW if low else SPACE
	if m.shader == want:
		return
	if low and stars == null:
		stars = make_stars()
	m.set_shader_parameter("stars", stars)
	m.shader = want


## 1024 x 1024 with small round stars that wrap around the edges.
func make_stars() -> ImageTexture:
	var img := Image.create_empty(1024, 1024, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in 150:
		var near := i >= 125
		var c := Vector2(r.randf(), r.randf()) * 1024.0
		var size := r.randf_range(2.4, 3.8) if near else r.randf_range(1.1, 2.0)
		var light := r.randf_range(0.5, 1.0)
		var warm := r.randf()
		for y in range(-5, 6):
			for x in range(-5, 6):
				var at := Vector2i(c) + Vector2i(x, y)
				var v := light * smoothstep(size, 0.0, c.distance_to(Vector2(at) + Vector2(0.5, 0.5)))
				if v > 0.0:
					at = Vector2i(posmod(at.x, 1024), posmod(at.y, 1024))
					var was := img.get_pixelv(at)
					img.set_pixelv(at, Color(was.r, maxf(was.g, v), warm) if near else Color(maxf(was.r, v), was.g, warm))
	return ImageTexture.create_from_image(img)
