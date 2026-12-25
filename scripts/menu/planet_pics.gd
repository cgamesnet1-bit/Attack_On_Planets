extends Node
## Small pictures of planets and moons for the menu pages. Each one is painted once by the real planet
## shaders into its own little picture, and drawn as an image from then on.

const MOST := 140          # pictures kept before starting over
var pics: Dictionary = {}  # key -> {vp, at}


## The picture for a key, or null while it is still being painted. extent: how much fits in, in planet
## radii from the middle; r: how big the planet is on the screen; build(holder) adds what is in it, radius 1.
func pic(key: String, extent: float, r: float, build: Callable) -> Texture2D:
	var px := 32
	while px < r * extent * 2.0 and px < 512:
		px *= 2
	key += "|%d" % px
	var frame := Engine.get_process_frames()
	if not pics.has(key):
		if pics.size() >= MOST:
			for k in pics:
				pics[k]["vp"].queue_free()
			pics.clear()
		var vp := SubViewport.new()
		vp.size = Vector2i(px, px)
		vp.transparent_bg = true
		vp.disable_3d = true
		var holder := Node2D.new()
		holder.position = Vector2(px, px) * 0.5
		holder.scale = Vector2.ONE * (px * 0.5 / extent)
		vp.add_child(holder)
		build.call(holder)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		pics[key] = {"vp": vp, "at": frame}
	return pics[key]["vp"].get_texture() if frame > int(pics[key]["at"]) + 2 else null
