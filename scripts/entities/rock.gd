## A space rock that ships mine for ore.
extends RefCounted

var uid: int = 0
var pos: Vector2 = Vector2.ZERO
var vel: Vector2 = Vector2.ZERO
var r: float = 30.0
var chunks: int = 3
var max_chunks: int = 3
var claims: int = 0
var value: float = 6.0
var kind: String = "stone"
var color: Color = Color.GRAY
var rot: float = 0.0
var rspin: float = 0.0
var pts: PackedVector2Array = PackedVector2Array()
var craters: Array = []
var veins: Array = []
var specks: Array = []          # mineral spots, frost or rust (made when first drawn close up)
var dead: bool = false
var hits: int = 0               # hand-mining clicks on the current chunk
var hit_flash: float = 0.0
var drops: Dictionary = {}       # material -> chance per chunk
# cached for fast drawing when far away: the outline as a triangle list, and its three colors
var tri: PackedVector2Array = PackedVector2Array()
var tri_cols: Array = []

func size() -> float:
	return r * (0.5 + 0.5 * float(chunks) / float(max_chunks))
# close-up look, built once the first time the rock is drawn big (see draw_world.gd build_rock_look)
var detail: ArrayMesh = null
var shade_pts: PackedVector2Array = PackedVector2Array()
var shade_idx: PackedInt32Array = PackedInt32Array()
var shade_cols: PackedColorArray = PackedColorArray()
var rim_pts: PackedVector2Array = PackedVector2Array()
var rim_cols: PackedColorArray = PackedColorArray()
var glints: PackedVector2Array = PackedVector2Array()
