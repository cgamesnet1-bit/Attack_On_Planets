extends RefCounted
## How a planet can be customized (Account page): its surface, rings, moons and engine trails.
## A look is a list of whole numbers, so it is easy to save and to send to other players:
##   [surface, ring, ring color, trail, trail color, moon 1, size 1, moon 2, size 2, moon 3, size 3]
## Looks are only for show: nothing in a match may depend on them.

const Prim := preload("res://scripts/drawing/prim.gd")

enum {SURFACE, RING, RING_COL, TRAIL, TRAIL_COL, MOON}
const PLAIN := [0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 1]

## land and sea are the main colors ("Classic" makes them from the planet's own color).
## The rest are settings of planet.gdshader; what is left out stays the way Classic has it.
const SURFACES := [
	{"name": "Classic"},
	{"name": "Ocean", "land": Color("6fae5a"), "sea": Color("0b4f9c"), "set": {"sea_level": 0.6, "cap_amt": 0.6}},
	{"name": "Desert", "land": Color("d9a45b"), "sea": Color("7a4a24"), "set": {"sea_level": 0.36, "sand_col": Color("f0cf8e"), "rock_col": Color("9c5a34"),
		"snow_col": Color("f3dcae"), "shallow_col": Color("c98f55"), "cap_amt": 0.0, "cloud_amt": 0.28, "cloud_col": Color("f5dfb8")}},
	{"name": "Ice", "land": Color("d6ebf7"), "sea": Color("3f86b5"), "set": {"sea_level": 0.46, "sand_col": Color("b9dcf0"), "rock_col": Color("8fb3cc"),
		"shallow_col": Color("aef0ff"), "cloud_amt": 0.5}},
	{"name": "Lava", "land": Color("3a2925"), "sea": Color("ff4d12"), "set": {"sea_level": 0.45, "sea_glow": 1.0, "sand_col": Color("1d1210"), "rock_col": Color("241a19"),
		"snow_col": Color("5b4a45"), "shallow_col": Color("ffd23c"), "cap_amt": 0.0, "cloud_amt": 0.35, "cloud_col": Color("5a4640"), "city_amt": 0.0}},
	{"name": "Jungle", "land": Color("2f8f3a"), "sea": Color("0f6b5e"), "set": {"sea_level": 0.4, "sand_col": Color("8aa84a"), "rock_col": Color("3c5a34"),
		"snow_col": Color("9fd46a"), "cap_amt": 0.0}},
	{"name": "Gas giant", "land": Color("e8c08a"), "sea": Color("b06a3c"), "set": {"style": 1, "sand_col": Color("fff1d6"), "rock_col": Color("d1502e"),
		"cap_amt": 0.0, "cloud_amt": 0.0, "city_amt": 0.0}},
	{"name": "Storm giant", "land": Color("6fb7ff"), "sea": Color("223a9e"), "set": {"style": 1, "sand_col": Color("e6f6ff"), "rock_col": Color("0d1c5c"),
		"cap_amt": 0.0, "cloud_amt": 0.0, "city_amt": 0.0}},
	{"name": "Moon rock", "land": Color("a3a5aa"), "sea": Color("5c5f66"), "set": {"style": 2, "sea_level": 0.44, "sand_col": Color("8d9096"), "rock_col": Color("7b7d84"),
		"snow_col": Color("d8dade"), "shallow_col": Color("6c6f76"), "cap_amt": 0.0, "cloud_amt": 0.0}},
	{"name": "Toxic", "land": Color("6b4a86"), "sea": Color("86e01e"), "set": {"sea_level": 0.45, "sea_glow": 0.45, "sand_col": Color("a9b83a"), "rock_col": Color("3f2a55"),
		"snow_col": Color("c79bea"), "shallow_col": Color("e2ff6b"), "cap_amt": 0.0, "cloud_amt": 0.55, "cloud_col": Color("cfe88a")}},
	{"name": "Candy", "land": Color("ff8fc7"), "sea": Color("59c9e8"), "set": {"sand_col": Color("fff0b8"), "rock_col": Color("b06cf0"),
		"snow_col": Color("ffffff"), "shallow_col": Color("c8fbff"), "cloud_col": Color("ffe3f3")}},
	{"name": "Crystal", "land": Color("9b6bff"), "sea": Color("1c1450"), "set": {"style": 3, "sea_level": 0.42, "sand_col": Color("5ce1ff"), "rock_col": Color("d56bff"),
		"snow_col": Color("e8fbff"), "shallow_col": Color("5b3bd0"), "cap_amt": 0.0, "cloud_amt": 0.2}},
	{"name": "Solid gold", "land": Color("ffcf4a"), "sea": Color("b97812"), "set": {"style": 3, "sea_level": 0.36, "sand_col": Color("fff0a8"), "rock_col": Color("e39a1c"),
		"snow_col": Color("fff8d6"), "shallow_col": Color("ffe07a"), "cap_amt": 0.0, "cloud_amt": 0.0}},
	{"name": "Shadow", "land": Color("2b2b38"), "sea": Color("7a2bff"), "set": {"sea_level": 0.42, "sea_glow": 0.7, "sand_col": Color("15151f"), "rock_col": Color("1c1c28"),
		"snow_col": Color("4a4a60"), "shallow_col": Color("c79bff"), "cap_amt": 0.0, "cloud_amt": 0.25, "cloud_col": Color("3a3350"), "city_amt": 0.0}},
	{"name": "Cheese", "land": Color("ffd23f"), "sea": Color("e09a1a"), "set": {"style": 2, "sea_level": 0.3, "sand_col": Color("ffe27a"), "rock_col": Color("f5b92e"),
		"snow_col": Color("fff0a0"), "shallow_col": Color("f0ae2a"), "cap_amt": 0.0, "cloud_amt": 0.0, "city_amt": 0.0}},
	{"name": "Disco", "land": Color("ff3fa4"), "sea": Color("3ff0ff"), "set": {"style": 3, "sea_level": 0.42, "sea_glow": 0.8, "sand_col": Color("ffe93f"), "rock_col": Color("7a3fff"),
		"snow_col": Color("ffffff"), "shallow_col": Color("5bff8a"), "cap_amt": 0.0, "cloud_amt": 0.0}},
]
const RINGS := ["None", "Thin", "Wide", "Double", "Dust", "Ice", "Rocks"]
const RING_COLS := [["Sand", Color("e2cda2")], ["Ice blue", Color("a9dcff")], ["Silver", Color("cfd6e0")], ["Gold", Color("ffc94a")], ["Rose", Color("ff8fb8")],
	["Violet", Color("b48cff")], ["Green", Color("7fe08a")], ["Red", Color("ff6a50")], ["White", Color("ffffff")], ["Rainbow", Color("ffffff")],
	["Bronze", Color("c98448")], ["Mint", Color("7ff5d0")]]
## base and dark colors, glow (cracks), and the style in moon.gdshader
const MOONS := [
	{"name": "None"},
	{"name": "Grey", "base": Color("b4b7bd"), "dark": Color("6c6f77"), "style": 0},
	{"name": "Ice", "base": Color("dcf2ff"), "dark": Color("79b4d6"), "style": 1, "glow": Color("5fd0ff"), "glow_amt": 0.25},
	{"name": "Lava", "base": Color("4a3632"), "dark": Color("231816"), "style": 1, "glow": Color("ff6a1a"), "glow_amt": 1.0},
	{"name": "Rust", "base": Color("cf7a4c"), "dark": Color("7d3d25"), "style": 0},
	{"name": "Green", "base": Color("7fbf5e"), "dark": Color("2a6d8f"), "style": 2},
	{"name": "Gold", "base": Color("ffd75e"), "dark": Color("a8741a"), "style": 0},
	{"name": "Station", "base": Color("9aa3b0"), "dark": Color("565e6b"), "style": 3, "glow": Color("ffe08a"), "glow_amt": 0.9},
	{"name": "Cheese", "base": Color("ffd84a"), "dark": Color("c98a14"), "style": 0},
	{"name": "Pink", "base": Color("ff9fd0"), "dark": Color("c4508c"), "style": 0},
	{"name": "Shadow", "base": Color("3a3a4a"), "dark": Color("14141d"), "style": 1, "glow": Color("9a4dff"), "glow_amt": 1.0},
	{"name": "Emerald", "base": Color("3fd98a"), "dark": Color("0f6b45"), "style": 1, "glow": Color("a8ffd8"), "glow_amt": 0.5},
]
const MOON_SIZES := [["Small", 0.10], ["Medium", 0.16]]
const TRAILS := ["Flame", "Beam", "Sparks", "Rings", "Smoke", "Stars", "Lightning"]
const TRAIL_COLS := [["Classic", Color("ff8a2a")], ["Orange", Color("ff7a1a")], ["Red", Color("ff3b30")], ["Pink", Color("ff5fb0")], ["Purple", Color("a55cff")],
	["Blue", Color("3f8cff")], ["Cyan", Color("35e0ff")], ["Green", Color("4be36a")], ["Gold", Color("ffc933")], ["White", Color("e8f1ff")], ["Rainbow", Color("ffffff")], ["Black hole", Color("5a35c8")]]
const TRAIL_RAINBOW := 10
const RING_RAINBOW := 9

## The looks bots use, one for each planet name, so a match is not full of the same planet.
const BOT_LOOKS := [
	[1, 0, 0, 0, 6, 1, 1, 0, 1, 0, 1],    # Azure
	[2, 1, 0, 0, 0, 0, 1, 0, 1, 0, 1],    # Ember
	[5, 0, 0, 0, 7, 5, 0, 0, 1, 0, 1],    # Verdant
	[10, 0, 0, 5, 3, 0, 1, 0, 1, 0, 1],   # Orchid
	[6, 2, 0, 0, 8, 0, 1, 0, 1, 0, 1],    # Solara
	[4, 0, 0, 4, 2, 3, 1, 0, 1, 0, 1],    # Crimson
	[0, 4, 1, 1, 6, 0, 1, 0, 1, 0, 1],    # Lagoon
	[3, 0, 0, 0, 9, 2, 0, 1, 0, 0, 1],    # Frost
]


## A look that is safe to use, whatever came out of a file or over the internet.
static func clean(a) -> Array:
	var out: Array = PLAIN.duplicate()
	if not (a is Array):
		return out
	var most := [SURFACES.size(), RINGS.size(), RING_COLS.size(), TRAILS.size(), TRAIL_COLS.size()]
	for i in 3:
		most.append_array([MOONS.size(), MOON_SIZES.size()])
	for i in mini(out.size(), a.size()):
		if a[i] is int or a[i] is float:
			out[i] = clampi(int(a[i]), 0, int(most[i]) - 1)
	return out


static func v3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


## The land, sea and air colors for a planet color with a surface.
static func colors(pcol: Color, surface: int) -> Array:
	var s: Dictionary = SURFACES[surface]
	var land: Color = pcol.lerp(Color(0.35, 0.55, 0.3), 0.35).darkened(0.15)
	var sea: Color = Color(0.04, 0.14, 0.34).lerp(Color.from_hsv(pcol.h, 0.6, 0.33), 0.35)
	# the glow around the planet always keeps the owner's color, so you can still tell planets apart
	return [s.get("land", land), s.get("sea", sea), pcol.lightened(0.25).lerp(Color(0.6, 0.85, 1.0), 0.35)]


## Sets a planet shader material up for a planet color and a surface.
static func paint(m: ShaderMaterial, pcol: Color, surface: int) -> void:
	var c := colors(pcol, surface)
	m.set_shader_parameter("land_col", v3(c[0]))
	m.set_shader_parameter("ocean_col", v3(c[1]))
	m.set_shader_parameter("atmo_col", v3(c[2]))
	var mine: Dictionary = SURFACES[surface].get("set", {})
	for k in ["style", "sea_level", "sea_glow", "sand_col", "rock_col", "snow_col", "shallow_col", "cap_amt", "cloud_amt", "cloud_col", "city_amt"]:
		var v = mine.get(k)   # null puts the shader's own value back
		m.set_shader_parameter(k, v3(v) if v is Color else v)


static func hash1(n: float) -> float:
	return fposmod(sin(n * 127.1 + 11.7) * 43758.5453, 1.0)


## The color of piece k of a trail. usual is the engine's own color, for "Classic".
static func trail_color(idx: int, usual: Color, t: float, k: float) -> Color:
	if idx == 0:
		return usual
	if idx == TRAIL_RAINBOW:
		return Color.from_hsv(fposmod(t * 0.5 + k, 1.0), 0.75, 1.0)
	return TRAIL_COLS[idx][1]


## An engine blast with a trail that is not a flame. It starts at base and points along dir;
## w is half the width of the engine, ln how long it is, power 0..1 how hard it burns.
static func blast(ci: CanvasItem, base: Vector2, dir: Vector2, w: float, ln: float, t: float, trail: int, col_i: int, usual: Color, power := 1.0) -> void:
	var n := dir.orthogonal()
	var col := trail_color(col_i, usual, t, 0.0)
	match trail:
		1:   # a long steady beam with bright pulses running down it
			var f := 0.92 + 0.08 * sin(t * 45.0)
			var tip := base + dir * ln * f
			for k in 3:
				var kw: float = w * [1.25, 0.8, 0.35][k]
				Prim.fill(ci, PackedVector2Array([base + n * kw, base - n * kw, tip - n * kw * 0.3, tip + n * kw * 0.3]), Color(col.lightened([0.0, 0.25, 0.85][k]), [0.25, 0.5, 0.95][k] * power))
			for k in 3:
				var ph := fposmod(t * 2.4 + k / 3.0, 1.0)
				Prim.disc(ci, base + dir * ph * ln, w * (0.75 - 0.4 * ph), Color(trail_color(col_i, usual, t, ph).lightened(0.5), 0.8 * (1.0 - ph) * power))
		2:   # hot sparks spraying out
			for k in 14:
				var ph := fposmod(t * (1.6 + 0.8 * hash1(k)) + hash1(k + 40.0), 1.0)
				var side := (hash1(k + 80.0) - 0.5) * w * (1.2 + 3.4 * ph)
				var c := trail_color(col_i, usual, t, k / 14.0)
				var p := base + dir * ph * ln + n * side
				ci.draw_line(p, p - dir * w * 1.5 * (1.0 - ph * 0.4), Color(c.lightened(0.45 * (1.0 - ph)), (1.0 - ph) * power), maxf(0.8, w * 0.55 * (1.0 - ph * 0.5)))
			Prim.disc(ci, base, w * 0.9, Color(col.lightened(0.7), 0.85 * power))
		3:   # rings that float away and get wider
			for k in 5:
				var ph := fposmod(t * 1.5 + k / 5.0, 1.0)
				var c := base + dir * (0.05 + ph) * ln
				var pts := PackedVector2Array()
				for j in 17:
					var a := j * TAU / 16.0
					pts.append(c + n * cos(a) * w * (0.6 + 1.3 * ph) + dir * sin(a) * w * (0.25 + 0.4 * ph))
				ci.draw_polyline(pts, Color(trail_color(col_i, usual, t, ph).lightened(0.25), (1.0 - ph) * power), maxf(0.8, w * 0.4))
			Prim.disc(ci, base, w * 0.8, Color(col.lightened(0.7), 0.85 * power))
		4:   # thick colored smoke
			for k in 9:
				var ph := fposmod(t * 1.1 + k / 9.0, 1.0)
				var c := trail_color(col_i, usual, t, ph).lerp(Color(0.35, 0.35, 0.38), 0.25 + 0.4 * ph)
				Prim.disc(ci, base + dir * ph * ln + n * sin(ph * 7.0 + k * 2.1) * w * 0.7 * ph, w * (0.6 + 1.5 * ph), Color(c, 0.5 * (1.0 - ph) * power))
			Prim.disc(ci, base, w * 0.8, Color(col.lightened(0.6), 0.9 * power))
		5:   # little twinkling stars
			for k in 8:
				var ph := fposmod(t * 0.9 + k / 8.0 + 0.05 * hash1(k), 1.0)
				var c := base + dir * ph * ln + n * (hash1(k + 9.0) - 0.5) * w * (1.0 + 3.0 * ph)
				var r := w * (1.7 - 0.6 * ph) * (0.7 + 0.3 * sin(t * 14.0 + k * 2.0))
				var sc := Color(trail_color(col_i, usual, t, k / 8.0).lightened(0.3), minf(1.0, 1.6 * (1.0 - ph)) * power)
				for q in 2:
					var a := q * PI * 0.5 + t * 1.5 + k
					var d := Vector2.from_angle(a) * r
					var e := d.orthogonal() * 0.28
					Prim.fill(ci, PackedVector2Array([c + d, c + e, c - d, c - e]), sc)
			Prim.disc(ci, base, w * 0.5, Color(col.lightened(0.7), 0.85 * power))
		6:   # crackling lightning
			var beat := floorf(t * 18.0)
			for b in 2:
				var pts := PackedVector2Array([base])
				for j in range(1, 8):
					pts.append(base + dir * ln * (j / 7.0) + n * (hash1(beat * 3.1 + j * 7.0 + b * 31.0) - 0.5) * w * (1.2 + 0.35 * j))
				ci.draw_polyline(pts, Color(trail_color(col_i, usual, t, b * 0.3), 0.45 * power), maxf(1.0, w * 0.55))
				ci.draw_polyline(pts, Color(trail_color(col_i, usual, t, b * 0.3).lightened(0.75), 0.95 * power), maxf(0.5, w * 0.18))
			Prim.disc(ci, base, w, Color(col.lightened(0.6), 0.85 * power))
