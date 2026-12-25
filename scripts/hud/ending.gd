extends RefCounted
## The end of a match, drawn over the world by the HUD. First a short film: the last blast in slow motion, then
## the camera flies to the winner for the title, fireworks and a victory lap of ships. After that the results.
## The camera and the clock (end_t) are in simulation.gd. Everything here is only for looks.

const Game := preload("res://scripts/drawing/draw_world.gd")
const Art := preload("res://scripts/drawing/art.gd")
const Prim := preload("res://scripts/drawing/prim.gd")
const Planet := preload("res://scripts/entities/planet.gd")

const GOLD := Color("ffd54f")
const SHELL_GAP := 0.42      # seconds between fireworks
const SHELL_LIFE := 1.9

var game: Game


func draw(ci: CanvasItem, size: Vector2, u: float) -> void:
	game.batch_begin(ci)
	var T := game.end_t
	var w: Planet = game.end_winner
	var won := game.i_won()
	var res := ease_out((T - game.END_SHOW) / 0.7)      # 0 during the film, 1 once the results are in
	var party := T - game.END_PARTY
	var at: Vector2 = ci.get_viewport().get_canvas_transform() * w.pos
	var r: float = game.PLANET_R * game.cam.zoom.x

	if T < 0.5:   # the last blast lights up the whole screen
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.95, 0.85, 0.7 * (1.0 - T / 0.5)))
	if game.end_loser != null and T < 3.2:
		draw_blast(ci, ci.get_viewport().get_canvas_transform() * game.end_loser.pos, r, T)
	if w.alive and party > 0.0:
		draw_glow(ci, at, r, w.color.lerp(GOLD, 0.5), party)
		draw_fireworks(ci, at, r, u, party, w.color, 1 if won else 2)
		draw_lap(ci, at, r, u, party, w)
	# film bars, gone when the results come in
	var bar := size.y * 0.09 * ease_out(T / 0.5) * (1.0 - res)
	if bar > 0.5:
		ci.draw_rect(Rect2(0, 0, size.x, bar), Color.BLACK)
		ci.draw_rect(Rect2(0, size.y - bar, size.x, bar), Color.BLACK)
	if T > 1.2 and res <= 0.0:
		game.ctext(ci, Vector2(size.x * 0.5, size.y - 20 * u), "Click to skip", int(14 * u), Color(1, 1, 1, 0.45))
	if won and party > 0.0:
		draw_confetti(ci, size, u, party)
	if party > 0.0:
		draw_title(ci, size, u, party, res, won, w)
	if res > 0.0:
		draw_results(ci, size, u, res, won)


static func ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


## The last planet goes up in fire: a hot core that cools down, with streaks of burning rock.
func draw_blast(ci: CanvasItem, at: Vector2, r: float, T: float) -> void:
	var x := T / 3.2
	var out := ease_out(x)
	var cool := pow(1.0 - x, 1.2)
	for i in 6:
		var k := i / 5.0
		game.batch_dot(at, r * (0.5 + 1.9 * out) * (1.0 - k * 0.8), Color(Color(1.0, 0.3, 0.08).lerp(Color(1.0, 0.95, 0.75), k), (0.1 + 0.2 * k) * cool), 48)
	for i in game.fx_count(70):
		var a := TAU * Art.hash1(i * 3.3)
		var d := Vector2.from_angle(a)
		var far := r * lerpf(1.2, 5.0, Art.hash1(i * 5.9 + 2.0)) * out
		var long := r * lerpf(0.25, 0.7, Art.hash1(i * 1.9)) * (1.0 - x)
		var side := d.orthogonal() * r * 0.02 * (1.5 - x)
		var tip := at + d * far
		game.batch_quad(tip - d * long, tip + side, tip + d * r * 0.03, tip - side, Color(Color(1.0, 0.85, 0.5).lerp(Color(1.0, 0.35, 0.1), Art.hash1(i * 7.1)), 0.9 * (1.0 - x)))
	game.batch_flush(ci)


## Golden rays that turn slowly behind the planet's rim.
func draw_glow(ci: CanvasItem, at: Vector2, r: float, col: Color, party: float) -> void:
	var k := ease_out(party / 0.8)
	for i in 18:
		var a := TAU * i / 18.0 + game.t * 0.08
		var far := r * (1.9 + 0.5 * sin(i * 2.3 + game.t * 0.9)) * (0.6 + 0.4 * k)
		var d := Vector2.from_angle(a)
		var side := d.orthogonal() * r
		var near := r * 1.03
		for s in 7:   # in steps, so the end of a ray fades out
			var a0 := lerpf(near, far, s / 7.0)
			var a1 := lerpf(near, far, (s + 1) / 7.0)
			var w0 := lerpf(0.05, 0.16, s / 7.0)
			var w1 := lerpf(0.05, 0.16, (s + 1) / 7.0)
			game.batch_quad(at + d * a0 - side * w0, at + d * a1 - side * w1, at + d * a1 + side * w1, at + d * a0 + side * w0, Color(col, 0.15 * k * pow(1.0 - s / 7.0, 1.6)))
	game.batch_flush(ci)
	if party < 1.1:   # a shockwave as the title lands
		var x := party / 1.1
		ci.draw_arc(at, r * (1.0 + 4.0 * ease_out(x)), 0, TAU, 96, Color(col, 1.0 - x), r * 0.12 * (1.0 - x) + 1.0, true)


## Every firework is worked out from its number, so nothing has to be remembered between frames.
func draw_fireworks(ci: CanvasItem, at: Vector2, r: float, u: float, party: float, mine: Color, step: int) -> void:
	var cols := [mine.lightened(0.15), GOLD, Color("ff6e9c"), Color("4dd0ff"), Color("9cff8a"), Color("c79bff"), Color.WHITE]
	var last := int(party / SHELL_GAP)
	for i in range(maxi(0, last - int(SHELL_LIFE / SHELL_GAP) - 1), last + 1):
		if i % step != 0:
			continue
		var age := party - i * SHELL_GAP
		var ang := TAU * Art.hash1(i * 1.7 + 0.3)
		var spot := at + Vector2.from_angle(ang) * r * lerpf(1.7, 2.7, Art.hash1(i * 3.1 + 5.0))
		var c1: Color = cols[i % cols.size()]
		var c2: Color = cols[(i * 3 + 1) % cols.size()]
		if age < 0.45:   # climbing away from the planet
			var from := at + Vector2.from_angle(ang) * r * 1.05
			var p := from.lerp(spot, ease_out(age / 0.45))
			var back := (from - p).limit_length(26.0 * u)
			var s := back.orthogonal().normalized() * 1.4 * u
			game.batch_quad(p - s, p + s, p + back, p + back, Color(1.0, 0.85, 0.5, 0.8))
			continue
		var x := (age - 0.45) / (SHELL_LIFE - 0.45)
		if x >= 1.0:
			continue
		if x < 0.12:
			game.batch_dot(spot, (34.0 - 200.0 * x) * u, Color(c1.lightened(0.6), 0.45 * (1.0 - x / 0.12)), 20)
		var kind := i % 3
		var n: int = game.fx_count(54)
		var big := lerpf(85.0, 140.0, Art.hash1(i * 5.3)) * u
		var fade := pow(1.0 - x, 0.8)
		for j in n:
			var a := TAU * j / n + i
			var reach := big
			if kind == 0:      # a full ball
				reach *= sqrt(Art.hash1(j * 2.9 + i))
			elif kind == 2:    # a ring with a second one inside
				reach *= 1.0 if j % 3 != 0 else 0.5
			else:              # long falling arms
				a = TAU * floorf(j / 5.0) / ceilf(n / 5.0) + i
				reach *= 0.45 + 0.14 * (j % 5)
			var dir := Vector2.from_angle(a)
			var drop := Vector2(0, (26.0 if kind != 1 else 44.0) * u * x * x)
			var p := spot + dir * reach * (1.0 - exp(-4.0 * x)) + drop
			var q := spot + dir * reach * (1.0 - exp(-4.0 * maxf(0.0, x - 0.07))) + drop * 0.85
			var col := c1 if j % 3 != 0 else c2
			if x > 0.45 and Art.hash1(j + floorf(game.t * 14.0)) > 0.6:   # crackle at the end
				col = Color.WHITE
			var s := dir.orthogonal() * 2.4 * u * (1.0 - x * 0.5)
			game.batch_quad(q, p + s, p + dir * 1.5 * u, p - s, Color(col, fade))
	game.batch_flush(ci)


## The winner's ships fly around the planet, with the winner's own trails.
func draw_lap(ci: CanvasItem, at: Vector2, r: float, u: float, party: float, w: Planet) -> void:
	var k := ease_out((party - 0.3) / 1.4)
	if k <= 0.0:
		return
	for i in 5:
		var a := game.t * 0.75 + i * 0.36
		var rr := r * (1.72 + 0.07 * sin(game.t * 1.6 + i * 2.0)) + (1.0 - k) * r * 3.0
		var xf := Transform2D(a + PI / 2.0, Vector2.ONE * u * (1.15 if i == 4 else 0.9), 0.0, at + Vector2.from_angle(a) * rr)
		Art.draw_ship(ci, xf, "scout" if i == 4 else "miner", w.color, game.t + i, 1.0, 4, Color("8bc34a"), true, 1.0, GOLD, [w.look[3], w.look[4]])


func draw_confetti(ci: CanvasItem, size: Vector2, u: float, party: float) -> void:
	var cols := [GOLD, Color("ff6e9c"), Color("4dd0ff"), Color("9cff8a"), game.me.color, Color("c79bff")]
	for i in game.fx_count(110):
		var h := Art.hash1(i * 7.7)
		var speed := lerpf(80.0, 170.0, Art.hash1(i * 2.3)) * u
		var y := party * speed - h * size.y * 1.2
		if y < 0.0:
			continue
		y = fposmod(y, size.y + 40.0 * u) - 20.0 * u
		var c := Vector2(Art.hash1(i * 4.1 + 1.0) * size.x + sin(game.t * 1.5 + i) * 18.0 * u, y)
		var d := Vector2.from_angle(game.t * lerpf(-3.0, 3.0, h) + i) * 5.0 * u
		var s := d.orthogonal() * 0.6 * sin(game.t * 5.0 + i * 1.3)   # flat paper turning over
		game.batch_quad(c - d - s, c + d - s, c + d + s, c - d + s, Color(cols[i % cols.size()], 0.85))
	game.batch_flush(ci)


## Big letters that land one after the other. They move up and to the side when the results come in.
func draw_title(ci: CanvasItem, size: Vector2, u: float, party: float, res: float, won: bool, w: Planet) -> void:
	var head := "VICTORY!" if won else "%s WINS!" % w.name.to_upper()
	var fs := int(104 * u)
	var wide := game.font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (head.length() - 1) * 5.0 * u
	var room := lerpf(size.x * 0.9, left_side(size, u) - 40.0 * u, res)
	var sc := minf(1.0, room / wide)
	var mid := Vector2(lerpf(size.x * 0.5, left_side(size, u) * 0.5, res), lerpf(size.y * 0.18, 104 * u, res))
	var x := mid.x - wide * sc * 0.5
	var col := GOLD if won else w.color.lightened(0.25)
	var shine := fposmod(game.t * 0.45, 1.6) * wide - wide * 0.2
	var gone := 0.0
	for i in head.length():
		var ch := head[i]
		var cw := game.font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var k := clampf((party - i * 0.07) / 0.28, 0.0, 1.0)
		if k > 0.0:
			var land := lerpf(2.6, 1.0, k * k) + 0.12 * sin(clampf((party - i * 0.07 - 0.28) / 0.25, 0.0, 1.0) * PI)
			var c := Vector2(x + (gone + cw * 0.5) * sc, mid.y + sin(game.t * 2.0 + i * 0.5) * 3.0 * u)
			ci.draw_set_transform(c, 0.0, Vector2.ONE * sc * land)
			var p := Vector2(-cw * 0.5, fs * 0.36)
			ci.draw_string_outline(game.font, p + Vector2(0, 7 * u), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(16 * u), Color(0, 0, 0, 0.55 * k))
			ci.draw_string_outline(game.font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(12 * u), Color(col.darkened(0.75), k))
			ci.draw_string(game.font, p + Vector2(0, 3 * u), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.darkened(0.35), k))
			var hit := 1.0 - clampf(absf(gone + cw * 0.5 - shine) / (60.0 * u), 0.0, 1.0)
			ci.draw_string(game.font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.lerp(Color.WHITE, hit * 0.8), k))
		gone += cw + 5.0 * u
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var sub := ease_out((party - 0.9) / 0.5)
	if sub > 0.0:
		var y := mid.y + 72 * u * lerpf(1.0, 0.86, res) + (1.0 - sub) * 14 * u
		var parts := story(won, w)
		game.ctext(ci, Vector2(mid.x, y), parts[0], int(20 * u), Color(1, 1, 1, 0.95 * sub))
		game.ctext(ci, Vector2(mid.x, y + 25 * u), parts[1], int(17 * u), Color(col.lightened(0.3), 0.9 * sub))


func story(won: bool, w: Planet) -> Array:
	var l: Planet = game.end_loser
	if not w.alive:
		return ["The collapse took everyone", "%s held on the longest" % ("Your planet" if won else w.name)]
	if won:
		if l != null and l.killed_by == w.name:
			return ["You destroyed %s" % l.name, "You are the last planet standing"]
		return ["Every rival is gone", "You are the last planet standing"]
	var who := "%s is the last planet standing" % (w.player if w.player != "" else w.name)
	if game.me == null:
		return [who, "A match of %s" % game.mmss(game.clock)]
	return [who, "You came %s of %d" % [nth(ranking().find(game.me) + 1), game.planets.size()]]


static func nth(n: int) -> String:
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n, "th")]


## The winner first, then the others: who held on longest comes first.
func ranking() -> Array:
	var ranked := game.planets.duplicate()
	ranked.sort_custom(func(a, b):
		if a.alive != b.alive:
			return a.alive
		return a.death_order > b.death_order)
	return ranked


## How much of the screen is left of the results.
func left_side(size: Vector2, u: float) -> float:
	return maxf(size.x - 640 * u, 0.0)


func draw_results(ci: CanvasItem, size: Vector2, u: float, res: float, won: bool) -> void:
	var ranked := ranking()
	var tiles: Array = []
	if game.me != null:
		tiles = [["Destroyed", game.me.kills, "", "planet", Color("ef9a9a")], ["Satellites", game.my_sats, "", "sat", Color("80deea")],
			["Match time", game.clock, "time", "clock", Color("b0bec5")], ["Score points", game.score_gain, "+", "star", GOLD]]
	var top := 60.0 if tiles.is_empty() else 164.0
	var h := (top + ranked.size() * 42.0 + 92.0) * u
	var slide := (1.0 - res) * 680 * u
	var r := Rect2(left_side(size, u) + slide, maxf(10 * u, (size.y - h) * 0.5), 616 * u, h)
	var T := game.end_t - game.END_SHOW
	game.panel(ci, r, 0.9)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 4 * u)), GOLD if won else ranked[0].color)
	game.text(ci, r.position + Vector2(26, 38) * u, "MATCH RESULTS", int(20 * u), GOLD)
	if game.me != null and not game.ranked_match:
		game.text(ci, r.position + Vector2(232, 37) * u, "Score points need another real player in the match", int(14 * u), Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, 360 * u)
	for i in tiles.size():
		var tl: Array = tiles[i]
		var b := Rect2(r.position + Vector2(24 + i * 143, 56) * u, Vector2(135, 84) * u)
		var k := ease_out((T - 0.35 - i * 0.18) / 0.9)
		ci.draw_rect(b, Color(0.03, 0.05, 0.1, 0.9))
		ci.draw_rect(Rect2(b.position, Vector2(b.size.x * k, 3 * u)), tl[4])
		game.text(ci, b.position + Vector2(12, 26) * u, tl[0], int(14 * u), Color(1, 1, 1, 0.7))
		var val := game.mmss(tl[1] * k) if tl[2] == "time" else "%s%d" % [tl[2], int(round(tl[1] * k))]
		game.text(ci, b.position + Vector2(12, 64) * u, val, int(30 * u), (tl[4] as Color).lightened(0.15))
	for i in ranked.size():
		var p: Planet = ranked[i]
		var k := ease_out((T - 0.5 - i * 0.09) / 0.45)
		if k <= 0.0:
			continue
		var row := Rect2(r.position + Vector2(24 + (1.0 - k) * 60.0, top + i * 42.0) * u, Vector2(568, 38) * u)
		var you := p == game.me
		var medal: Color = [GOLD, Color("cfd8dc"), Color("d9945b")][i] if i < 3 else Color(1, 1, 1, 0.25)
		ci.draw_rect(row, Color(Color(0.45, 0.36, 0.12) if you else Color(0.12, 0.16, 0.26), (0.55 if you else 0.6) * k))
		ci.draw_rect(Rect2(row.position, Vector2(4 * u, row.size.y)), Color(medal, medal.a * k))
		game.text(ci, row.position + Vector2(16, 26) * u, str(i + 1), int(18 * u), Color(medal if i < 3 else Color(1, 1, 1, 0.6), k))
		game.menu_ball(ci, row.position + Vector2(60, 19) * u, 13 * u, Color(p.color, k), p.look)
		var who: String = p.name + (" (you)" if you else (" · " + p.player if p.player != "" else ""))
		game.text(ci, row.position + Vector2(90, 26) * u, who, int(18 * u), Color(1, 1, 1, k))
		var info := "Destroyed by %s" % p.killed_by
		if p.alive:
			info = "Survived"
		elif p.killed_by == "the collapse":
			info = "Lost in the collapse"
		game.text(ci, row.position + Vector2(300, 25) * u, info, int(14 * u), Color(Color("a5d6a7") if p.alive else Color(1, 0.72, 0.72), 0.85 * k))
		game.text(ci, row.position + Vector2(470, 25) * u, "%d destroyed" % p.kills, int(14 * u), Color(1, 1, 1, (0.8 if p.kills > 0 else 0.35) * k), HORIZONTAL_ALIGNMENT_RIGHT, 88 * u)
	var y := r.end.y - 70 * u
	var again := ["Back to lobby", "to_lobby"] if game.net_match else ["Play again", "play"]
	game.button(ci, Rect2(r.position.x + 24 * u, y, 278 * u, 50 * u), again[0], again[1], null, true, Color("66bb6a"), int(18 * u))
	game.button(ci, Rect2(r.position.x + 314 * u, y, 278 * u, 50 * u), "Main menu", "menu", null, true, Color("5c6bc0"), int(18 * u))
