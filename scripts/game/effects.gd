extends "res://scripts/game/config.gd"
## Effects and messages: sparks, smoke, floating text and the news feed.

# =====================================================================
# Effects and messages
# =====================================================================
func say(p: Planet, text_s: String, col: Color) -> void:
	if p != null and p == me:
		toast_text = text_s
		toast_t = 3.2
		toast_col = col


func add_feed(text_s: String, col: Color) -> void:
	feed.append({"text": text_s, "col": col, "t": 9.0})
	while feed.size() > 5:
		feed.remove_at(0)


func add_floater(p: Planet, text_s: String, col: Color) -> void:
	if p.floaters.size() > 6:
		p.floaters.remove_at(0)
	p.floaters.append({"text": text_s, "t": 1.8, "col": col, "x": vrng.randf_range(-50, 50)})


## Fewer bits fly around on lower graphics quality.
func fx_count(n: int) -> int:
	return maxi(1, roundi(n * [0.3, 0.65, 1.0][opt_quality]))


func add_sparks(pos: Vector2, col: Color, n: int, speed: float) -> void:
	if pos.distance_to(view_c) > view_r + 600.0:
		return
	for i in fx_count(n):
		fx.append({"k": "spark", "pos": pos, "vel": Vector2.from_angle(vrng.randf() * TAU) * vrng.randf_range(speed * 0.3, speed),
			"life": vrng.randf_range(0.5, 1.0), "col": col})


func add_chunks(pos: Vector2, col: Color, n: int, speed: float) -> void:
	if pos.distance_to(view_c) > view_r + 400.0:
		return
	for i in fx_count(n):
		fx.append({"k": "chunk", "pos": pos, "vel": Vector2.from_angle(vrng.randf() * TAU) * vrng.randf_range(speed * 0.3, speed),
			"life": 1.0, "rot": vrng.randf() * TAU, "rs": vrng.randf_range(-5, 5), "col": col.darkened(0.1), "size": vrng.randf_range(3, 7)})


func add_smoke(pos: Vector2, col: Color, size: float) -> void:
	if pos.distance_to(view_c) > view_r + 400.0:
		return
	fx.append({"k": "smoke", "pos": pos, "vel": Vector2.from_angle(vrng.randf() * TAU) * vrng.randf_range(5, 25),
		"life": 1.0, "col": col, "size": size})


func update_fx(delta: float) -> void:
	for i in range(fx.size() - 1, -1, -1):
		var f: Dictionary = fx[i]
		var k: String = f["k"]
		if k == "spark":
			f["pos"] = f["pos"] + f["vel"] * delta
			f["vel"] = f["vel"] * exp(-2.5 * delta)
			f["life"] = float(f["life"]) - delta * 1.4
		elif k == "chunk":
			f["pos"] = f["pos"] + f["vel"] * delta
			f["vel"] = f["vel"] * exp(-1.2 * delta)
			f["rot"] = float(f["rot"]) + float(f["rs"]) * delta
			f["life"] = float(f["life"]) - delta * 0.6
		elif k == "smoke":
			f["pos"] = f["pos"] + f["vel"] * delta
			f["life"] = float(f["life"]) - delta * 0.45
		elif k == "flash":
			f["life"] = float(f["life"]) - delta * 4.0
		elif k == "ring":
			f["life"] = float(f["life"]) - delta * 0.7
		if float(f["life"]) <= 0.0:
			fx.remove_at(i)
	if fx.size() > 1500:
		fx = fx.slice(fx.size() - 1500)


