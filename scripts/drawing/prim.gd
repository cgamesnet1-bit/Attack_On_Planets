extends RefCounted
## Filled circles and polygons that look the same as draw_circle and draw_colored_polygon but are much
## cheaper when redrawn every frame: those two make a new graphics buffer each time, these do not.

static var _disc: ArrayMesh = null


## The engine draws circles with 64 sides, so this does too: one shared mesh, moved, scaled and colored.
static func disc(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r <= 0.0:
		return
	if _disc == null:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for k in 64:
			pts.append_array(PackedVector2Array([Vector2.ZERO, Vector2.from_angle(TAU * k / 64.0), Vector2.from_angle(TAU * (k + 1) / 64.0)]))
		cols.resize(pts.size())
		cols.fill(Color.WHITE)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pts
		arrays[Mesh.ARRAY_COLOR] = cols
		_disc = ArrayMesh.new()
		_disc.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ci.draw_mesh(_disc, null, Transform2D(0.0, Vector2(r, r), 0.0, c), col)


## A filled polygon as triangles that the engine can group together. (Four points each, the last one
## twice: groups break when the number of points changes.)
static func fill(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	var cols := PackedColorArray([col, col, col, col])
	var none := PackedVector2Array()
	var idx := Geometry2D.triangulate_polygon(pts)
	for i in range(0, idx.size(), 3):
		var c := pts[idx[i + 2]]
		ci.draw_primitive(PackedVector2Array([pts[idx[i]], pts[idx[i + 1]], c, c]), cols, none)
