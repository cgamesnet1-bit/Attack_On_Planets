extends Node2D
## The shop (scenes/hud/shop.tscn): the SHOP and zoom buttons, and the panel that slides in on the right side.
## What things cost and when they can be bought is in game/actions.gd and game/config.gd.

const Game := preload("res://scripts/drawing/draw_world.gd")
const Art := preload("res://scripts/drawing/art.gd")
const Prim := preload("res://scripts/drawing/prim.gd")
const Planet := preload("res://scripts/entities/planet.gd")
const Ship := preload("res://scripts/entities/ship.gd")

var game: Game = null     # the running game, given by setup()
var hud: CanvasLayer = null
# A tiny off-screen picture of your own planet's surface, painted by the same planet shader as the
# game, so every worker and building in the shop stands on your real world.
var portrait: SubViewport = null
var portrait_mats: Array = []
var portrait_for: Color = Color.BLACK
const PORTRAIT := Vector2i(180, 110)
const PORTRAIT_R := 330.0      # planet radius inside the picture, in its pixels


func setup(the_game: Game, the_hud: CanvasLayer) -> void:
	game = the_game
	hud = the_hud


func _process(_delta: float) -> void:
	if game != null and game.view_due("shop", self):
		queue_redraw()


func _draw() -> void:
	if hud != null:
		hud.draw_layer("shop", self)


## Called by the HUD when it is the shop's turn.
func draw_all(ci: CanvasItem) -> void:
	if not game.can_control() or game.paused:
		return
	var size := ci.get_viewport_rect().size
	var u := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.7, 1.6)
	update_portrait()
	draw_shop_button(ci, size, u)
	if game.shop_open:
		draw_shop(ci, size, u)


# =====================================================================
# What the shop's buttons and keys do
# =====================================================================
func open_or_close() -> void:
	game.shop_open = not game.shop_open
	game.sat_sel = 0


## Opens the tab an item is in and flashes the item.
func show_item(id: String) -> void:
	game.shop_tab = int(game.shop_item(id)["tab"])
	game.shop_flash[id] = game.t


## The shop shows right away whether it worked; the buying itself goes through act().
func buy(id: String) -> void:
	if game.buy_block(game.me, id) == "":
		game.shop_flash[id] = game.t
	else:
		game.shop_shake[id] = game.t
	game.act(["buy", id])


## A click on one of the shop's buttons. Returns false if it is not the shop's.
func press(id: String, arg) -> bool:
	match id:
		"shop":
			open_or_close()
		"tab":
			game.shop_tab = int(arg)
		"buy":
			buy(str(arg))
		"shop_go":
			show_item(str(arg))
		_:
			return false
	return true


## A key while playing. Returns false if the shop does not use it.
func key(k: int) -> bool:
	if game.shop_open:   # the arrow keys and Tab always work too
		var items := game.shop_items(game.shop_tab)
		for i in items.size():
			if game.key_is(k, "buy%d" % (i + 1)):
				buy(items[i]["id"])
				return true
		var step := 0
		if game.key_is(k, "tab_prev") or k == KEY_LEFT:
			step = -1
		elif game.key_is(k, "tab_next") or k == KEY_RIGHT:
			step = 1
		if step != 0:
			game.shop_tab = posmod(game.shop_tab + step, game.SHOP_TABS.size())
			return true
	if game.key_is(k, "shop") or k == KEY_TAB:
		open_or_close()
		return true
	return false


# =====================================================================
# Drawing
# =====================================================================

const SHOP_W := 440.0
const SHOP_H := 578.0
const SHOP_ROW := 94.0
const SHOP_TAB_COL := [Color("4fc3f7"), Color("ffb74d"), Color("ef5350"), Color("ba68c8")]
const SHOP_GREEN := Color("66bb6a")


## How many rows of the tab are used by something else: your defense numbers, or the rare tech list.
const SHOP_INFO_ROWS := [0, 0, 2, 1]


## Tabs with more than four rows draw them a bit smaller, so they all fit.
func shop_scale(tab: int) -> float:
	return minf(1.0, 4.0 / (game.shop_items(tab).size() + SHOP_INFO_ROWS[tab]) + 0.005)


func shop_rect(size: Vector2, u: float) -> Rect2:
	var y := maxf(10.0 * u, size.y - (SHOP_H + 128.0) * u)
	return Rect2(size.x - (SHOP_W + 14.0) * u, y, SHOP_W * u, SHOP_H * u)


## The item that would help you most right now ("" if nothing stands out).
func shop_tip() -> String:
	var want := ""
	if game.count_w(game.me, "pilot") == 0:
		want = "pilot"
	elif game.count_w(game.me, "grinder") == 0:
		want = "grinder"
	elif game.me.food_rate < 0.0 or game.me.food <= 0.0:
		want = "farmer"
	elif game.me.ore.size() > 6:
		want = "grinder"
	elif game.count_b(game.me, "cannon") == 0:
		return "cannon"
	elif game.count_w(game.me, "pilot") < 4:
		want = "pilot"
	elif game.count_w(game.me, "explorer") == 0:
		want = "explorer"
	elif game.count_b(game.me, "shield") == 0:
		return "shield"
	else:
		return ""
	# no room for that worker? Then the building comes first
	if game.count_w(game.me, want) >= game.capacity(game.me, want):
		want = game.ROLE_HOME[want]
		if game.owned(game.me, want) >= int(game.shop_item(want)["max"]):
			return ""
	return want


## One short line: what buying this changes.
func shop_effect(id: String) -> String:
	match id:
		"pilot":
			return "Mines rocks, brings ore home"
		"grinder":
			return "Turns ore into energy"
		"farmer":
			return "Grows food for your workers"
		"engineer":
			return "Faster cannons, cheap repairs"
		"explorer":
			return "Searches satellites anywhere"
		"pad":
			return "Explorer room  %d > %d" % [game.capacity(game.me, "explorer"), game.capacity(game.me, "explorer") + int(game.ROOM[id])]
		"hangar":
			return "Pilot room  %d > %d" % [game.capacity(game.me, "pilot"), game.capacity(game.me, "pilot") + int(game.ROOM[id])]
		"mill":
			return "Grinder room  %d > %d" % [game.capacity(game.me, "grinder"), game.capacity(game.me, "grinder") + int(game.ROOM[id])]
		"farm":
			return "Farmer room  %d > %d" % [game.capacity(game.me, "farmer"), game.capacity(game.me, "farmer") + int(game.ROOM[id])]
		"workshop":
			return "Engineer room  %d > %d" % [game.capacity(game.me, "engineer"), game.capacity(game.me, "engineer") + int(game.ROOM[id])]
		"cannon":
			return "Cannons  %d > %d" % [game.count_b(game.me, "cannon"), game.count_b(game.me, "cannon") + 1]
		"shield":
			var one := game.SHIELD_HP * (1.5 if game.has_tech(game.me, "capacitor") else 1.0)
			return "Shield  %d > %d" % [int(game.shield_max(game.me)), int(game.shield_max(game.me) + one)]
		"engines":
			var sp := 1.3 if game.has_tech(game.me, "ion") else 1.0
			return "Ship speed  %d > %d" % [int(game.ship_speed(game.me)), int(game.ship_speed(game.me) + game.SHIP_SPEED * 0.25 * sp)]
		"armor":
			return "Max health  %d > %d" % [int(game.me.max_hp), int(game.me.max_hp + game.ARMOR_HP)]
		"range":
			var rm := 1.15 if game.has_tech(game.me, "targeting") else 1.0
			return "Shoot  %.1fk > %.1fk" % [game.attack_range(game.me) / 1000.0, (game.attack_range(game.me) + game.RANGE_STEP * rm) / 1000.0]
		"reach":
			return "Reach rocks  %.2fk > %.2fk" % [game.hand_range(game.me) / 1000.0, (game.hand_range(game.me) + game.REACH_STEP) / 1000.0]
		"laser":
			var pl := 1.3 if game.has_tech(game.me, "plasma") else 1.0
			return "Damage  %d > %d" % [int(round(game.cannon_dmg(game.me))), int(round(game.cannon_dmg(game.me) + game.CANNON_DMG * 0.2 * pl))]
	return ""


func draw_shop_button(ci: CanvasItem, size: Vector2, u: float) -> void:
	var sb := Rect2(size.x - 172 * u, size.y - 78 * u, 158 * u, 64 * u)
	var affordable := 0
	for it in game.SHOP:
		if game.buy_block(game.me, it["id"]) == "":
			affordable += 1
	if affordable > 0 and not game.shop_open:
		ci.draw_rect(sb.grow(4 * u + 2 * u * sin(game.t * 4.0)), Color(1.0, 0.75, 0.2, 0.25))
	game.button(ci, sb, "", "shop", null, true, Color("ffb300"))
	var c := sb.position + Vector2(30, 30) * u
	ci.draw_line(c + Vector2(-14, -10) * u, c + Vector2(-9, -10) * u, Color.WHITE, 2.5 * u)
	game.poly(ci, [c + Vector2(-9, -8) * u, c + Vector2(13, -8) * u, c + Vector2(10, 4) * u, c + Vector2(-6, 4) * u], Color.WHITE)
	Prim.disc(ci, c + Vector2(-4, 10) * u, 3 * u, Color.WHITE)
	Prim.disc(ci, c + Vector2(8, 10) * u, 3 * u, Color.WHITE)
	game.text(ci, sb.position + Vector2(54, 30) * u, "CLOSE" if game.shop_open else "SHOP", int(22 * u), Color.WHITE)
	var sub := "(%s)  %d to buy" % [game.key_name("shop"), affordable] if affordable > 0 else "(%s)" % game.key_name("shop")
	game.text(ci, sb.position + Vector2(54, 50) * u, sub, int(12 * u), Color(1, 1, 1, 0.7))
	game.button(ci, Rect2(size.x - 172 * u, size.y - 120 * u, 40 * u, 36 * u), "+", "zoom+", null, true, Color("78909c"), int(22 * u))
	game.button(ci, Rect2(size.x - 126 * u, size.y - 120 * u, 40 * u, 36 * u), "-", "zoom-", null, true, Color("78909c"), int(22 * u))
	game.text(ci, Vector2(size.x - 80 * u, size.y - 96 * u), "zoom", int(12 * u), Color(1, 1, 1, 0.5))


func draw_shop(ci: CanvasItem, size: Vector2, u: float) -> void:
	var r := shop_rect(size, u)
	# slides in from the right when it opens
	r.position.x += pow(1.0 - game.shop_anim, 3.0) * (r.size.x + 20 * u)
	var accent: Color = SHOP_TAB_COL[game.shop_tab]
	game.panel(ci, r, 0.96)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 3 * u)), accent)
	var x := r.position.x + 12 * u
	var w := r.size.x - 24 * u
	var y := r.position.y

	# which item is the mouse on? (its price lights up in the wallet)
	var items := game.shop_items(game.shop_tab)
	var k := shop_scale(game.shop_tab)
	var hover := ""
	for i in items.size():
		if Rect2(x, y + (134 + i * (SHOP_ROW + 6) * k) * u, w, SHOP_ROW * k * u).has_point(game.mouse):
			hover = items[i]["id"]

	# ---- title ----
	game.text(ci, Vector2(x + 2 * u, y + 33 * u), "SHOP", int(24 * u), Color("ffca28"))
	game.text(ci, Vector2(x + 82 * u, y + 32 * u), game.SHOP_TABS[game.shop_tab], int(15 * u), accent.lightened(0.3))
	game.button(ci, Rect2(r.end.x - 42 * u, y + 11 * u, 30 * u, 28 * u), "X", "shop", null, true, Color("ef5350"), int(15 * u))
	draw_shop_wallet(ci, Rect2(x, y + 46 * u, w, 36 * u), u, hover)

	# ---- tabs ----
	var tip := shop_tip()
	var tw := w / game.SHOP_TABS.size()
	for i in game.SHOP_TABS.size():
		var tr := Rect2(x + i * tw, y + 90 * u, tw - 4 * u, 34 * u)
		var sel := i == game.shop_tab
		var tc: Color = SHOP_TAB_COL[i]
		var hov := tr.has_point(game.mouse)
		ci.draw_rect(tr, Color(tc.darkened(0.55), 0.95) if sel else Color(0.09, 0.11, 0.2, 0.95 if not hov else 0.6))
		ci.draw_rect(Rect2(tr.position.x, tr.end.y - 3 * u, tr.size.x, 3 * u), tc if sel or hov else Color(tc, 0.35))
		game.ctext(ci, Vector2(tr.get_center().x, tr.position.y + 22 * u), game.SHOP_TABS[i], int(14 * u), Color.WHITE if sel else Color(1, 1, 1, 0.7))
		game.ui_buttons.append({"r": tr, "id": "tab", "arg": i, "on": true})
		if game.shop_items(i).all(func(it): return game.shop_locked(game.me, it["id"])):
			game.draw_padlock(ci, Vector2(tr.end.x - 9 * u, tr.position.y + 7 * u), 0.65 * u, Color("cfd8dc"))
		# how many things in this tab you can buy right now
		var n := 0
		for it in game.shop_items(i):
			if game.buy_block(game.me, it["id"]) == "":
				n += 1
		if n > 0:
			var bc := Vector2(tr.end.x - 7 * u, tr.position.y + 3 * u)
			Prim.disc(ci, bc, 9 * u, Color("1b5e20"))
			Prim.disc(ci, bc, 7.5 * u, SHOP_GREEN)
			game.ctext(ci, bc + Vector2(0, 4 * u), str(n), int(11 * u), Color.WHITE)

	# ---- items ----
	for i in items.size():
		draw_shop_row(ci, Rect2(x, y + (134 + i * (SHOP_ROW + 6) * k) * u, w, SHOP_ROW * k * u), u * k, items[i], i, accent, tip)
	var rest_y := (134 + items.size() * (SHOP_ROW + 6) * k) * u
	var rest := Rect2(x, y + rest_y, w, (134 + 4 * (SHOP_ROW + 6) - 4) * u - rest_y)
	if game.shop_tab == 2:
		draw_shop_defense_info(ci, rest, u)
	elif game.shop_tab == 3:
		draw_shop_tech(ci, rest, u)

	# ---- what the item under the mouse does, or the keys ----
	var fy := y + 540 * u
	if hover != "" and game.shop_locked(game.me, hover) or hover == "" and not game.shop_unlocked(game.me):
		game.text(ci, Vector2(x + 2 * u, fy + 10 * u), "Start with a Pilot (brings ore) and a Grinder (makes energy).", int(13 * u), Color("fff59d"))
		game.text(ci, Vector2(x + 2 * u, fy + 28 * u), "Buy one of each to unlock everything else!", int(13 * u), Color("fff59d"))
	elif hover != "":
		ci.draw_multiline_string(game.font, Vector2(x + 2 * u, fy + 10 * u), game.shop_item(hover)["desc"], HORIZONTAL_ALIGNMENT_LEFT, w - 4 * u, int(13 * u), 2, Color(0.85, 0.91, 1.0))
	else:
		game.text(ci, Vector2(x + 2 * u, fy + 10 * u), "Click an item to buy it, or press %s  %s  %s  %s  %s." % [game.key_name("buy1"), game.key_name("buy2"), game.key_name("buy3"), game.key_name("buy4"), game.key_name("buy5")], int(12 * u), Color(1, 1, 1, 0.55))
		game.text(ci, Vector2(x + 2 * u, fy + 27 * u), "Tabs: %s and %s.     Close: %s or Esc." % [game.key_name("tab_prev"), game.key_name("tab_next"), game.key_name("shop")], int(12 * u), Color(1, 1, 1, 0.55))


## Everything you can spend. While the mouse is on an item, its price shows here too.
func draw_shop_wallet(ci: CanvasItem, r: Rect2, u: float, hover: String) -> void:
	ci.draw_rect(r, Color(0.01, 0.015, 0.04, 0.8))
	ci.draw_rect(r, Color(1, 1, 1, 0.08), false, 1.0)
	var by := r.position.y + 24 * u
	var mc := {}
	var cost := 0
	if hover != "" and game.owned(game.me, hover) < int(game.shop_item(hover)["max"]):
		cost = game.item_cost(game.me, hover)
		mc = game.mat_cost(game.me, hover)
	var x := r.position.x + 14 * u
	game.bolt(ci, Vector2(x, by - 6 * u), 1.1 * u, Color("ffd54f"))
	var s := str(int(game.me.energy))
	game.text(ci, Vector2(x + 12 * u, by), s, int(18 * u), Color("ffe082"))
	if cost > 0:
		var ew := game.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * u)).x
		game.text(ci, Vector2(x + 17 * u + ew, by), "-%d" % cost, int(13 * u), Color("a5d6a7") if game.me.energy >= cost else Color("ff8a80"))
	var mx := r.position.x + 134 * u
	for m in game.MAT_ORDER:
		var have := int(game.me.mats.get(m, 0))
		var uses := mc.has(m)
		var col: Color = (game.MATS[m]["color"] as Color).lightened(0.3)
		if uses:
			ci.draw_rect(Rect2(mx - 10 * u, r.position.y + 3 * u, 54 * u, r.size.y - 6 * u), Color(0.3, 0.8, 0.4, 0.22) if have >= int(mc[m]) else Color(1.0, 0.3, 0.25, 0.25))
		game.mat_icon(ci, Vector2(mx, by - 5 * u), u, m)
		game.text(ci, Vector2(mx + 12 * u, by), str(have), int(14 * u), Color(col, 1.0 if have > 0 or uses else 0.45))
		mx += 57 * u


func draw_shop_row(ci: CanvasItem, r: Rect2, u: float, it: Dictionary, i: int, accent: Color, tip: String) -> void:
	var id: String = it["id"]
	var why := game.buy_block(game.me, id)
	var on := why == ""
	var cost := game.item_cost(game.me, id)
	var mc := game.mat_cost(game.me, id)
	var n := game.owned(game.me, id)
	var top := int(it["max"])
	var maxed := n >= top
	var worker: bool = it["kind"] == "worker"
	var home: String = game.ROLE_HOME[id] if worker else ""
	var locked := game.shop_locked(game.me, id)
	var full := worker and not locked and n >= game.capacity(game.me, id)
	# a worker with no room sends you to the building it needs
	game.ui_buttons.append({"r": r, "id": "shop_go" if full else "buy", "arg": home if full else id, "on": true})

	# a quick sideways shake when you can't buy it
	var sh := game.t - float(game.shop_shake.get(id, -9.0))
	if sh < 0.3:
		r.position.x += sin(sh * 60.0) * 5.0 * u * (1.0 - sh / 0.3)
	var hov := r.has_point(game.mouse)
	ci.draw_rect(r, Color(0.13, 0.16, 0.3, 0.98) if hov else Color(0.07, 0.09, 0.17, 0.96))
	ci.draw_rect(Rect2(r.position, Vector2(4 * u, r.size.y)), accent if on else Color(accent, 0.3))
	ci.draw_rect(r, Color(accent, 0.9) if hov else Color(1, 1, 1, 0.09), false, 1.5)
	# green flash after buying, and when the arrow button brought you here
	var fl := game.t - float(game.shop_flash.get(id, -9.0))
	if fl < 0.6:
		ci.draw_rect(r, Color(0.5, 1.0, 0.6, 0.4 * (1.0 - fl / 0.6)))

	# ---- picture ----
	var ib := Rect2(r.position + Vector2(9, 6) * u, Vector2(78, 82) * u)
	var ground := draw_portrait(ci, ib, u)
	draw_item_on_planet(ci, id, it, Vector2(ib.get_center().x, ground), ib, u)
	if locked:
		ci.draw_rect(ib, Color(0.03, 0.04, 0.09, 0.65))
		game.draw_padlock(ci, ib.get_center(), 1.7 * u, Color("cfd8dc"))
	elif not on and not maxed:
		ci.draw_rect(ib, Color(0.03, 0.04, 0.09, 0.4))

	# ---- name, what it does, how many you have ----
	var x := r.position.x + 98 * u
	var y := r.position.y
	game.text(ci, Vector2(x, y + 21 * u), it["name"], int(16 * u), Color.WHITE)
	game.text(ci, Vector2(x, y + 39 * u), shop_effect(id) if not maxed else "Fully upgraded" if it["kind"] == "upgrade" else "You have them all", int(12 * u), Color(0.72, 0.86, 1.0))
	var slots := game.capacity(game.me, id) if worker else top
	var px := x
	if slots == 0:
		game.text(ci, Vector2(x, y + 58 * u), "No %s yet" % game.shop_item(home)["name"], int(12 * u), Color("ffb74d"))
	else:
		var pw := minf(14.0, 150.0 / slots) * u
		for k in slots:
			var pr := Rect2(px, y + 48 * u, pw - 3 * u, 9 * u)
			ci.draw_rect(pr, accent if k < n else Color(1, 1, 1, 0.1))
			px += pw
		game.text(ci, Vector2(px + 5 * u, y + 57 * u), "%d/%d" % [n, slots], int(12 * u), Color(1, 1, 1, 0.65))

	# ---- price ----
	if not maxed:
		var cy := y + 80 * u
		var cx := x + 6 * u
		var ok := game.me.energy >= cost
		game.bolt(ci, Vector2(cx, cy - 5 * u), 0.9 * u, Color("ffd54f"))
		game.text(ci, Vector2(cx + 10 * u, cy), str(cost), int(16 * u), Color("ffe082") if ok else Color("ff8a80"))
		cx += 22 * u + game.font.get_string_size(str(cost), HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * u)).x
		for m in game.MAT_ORDER:
			if mc.has(m):
				game.mat_icon(ci, Vector2(cx + 6 * u, cy - 5 * u), 0.9 * u, m)
				game.text(ci, Vector2(cx + 17 * u, cy), str(int(mc[m])), int(15 * u), Color(0.9, 0.95, 1.0) if int(game.me.mats.get(m, 0)) >= int(mc[m]) else Color("ff8a80"))
				cx += 42 * u

	# ---- the button on the right ----
	var br := Rect2(r.end.x - 116 * u, y + 28 * u, 106 * u, 52 * u)
	if id == tip:
		game.ctext(ci, Vector2(br.get_center().x, y + 19 * u), "GOOD NEXT BUY", int(11 * u), Color(0.65, 1.0, 0.7, 0.85 + 0.15 * sin(game.t * 4.0)))
		ci.draw_rect(r, Color(0.5, 1.0, 0.6, 0.35 + 0.2 * sin(game.t * 4.0)), false, 2.0)
	var big := "BUY"
	var small: String = "key  " + game.key_name("buy%d" % (i + 1))
	var bc := SHOP_GREEN
	var fill := 1.0
	if maxed:
		big = "MAX"
		small = ""
		bc = Color("78909c")
	elif locked:
		big = "LOCKED"
		small = "Pilot + Grinder first"
		bc = Color("78909c")
		fill = 0.0
	elif full:
		big = "NO ROOM"
		small = "get %s >" % game.shop_item(home)["name"]
		bc = Color("ffa726")
	elif not on:
		bc = Color("5c6bc0")
		big = "NOT YET"
		if game.me.energy < cost:
			small = "%d more energy" % int(ceil(cost - game.me.energy))
			fill = game.me.energy / cost
		elif why.begins_with("Need"):
			for m in game.MAT_ORDER:
				var lack := int(mc.get(m, 0)) - int(game.me.mats.get(m, 0))
				if lack > 0:
					small = "%d more %s" % [lack, game.MATS[m]["name"]]
					fill = float(game.me.mats.get(m, 0)) / float(mc[m])
					break
		else:
			big = "FULL"
			small = "no building spot"
			fill = 0.0
	ci.draw_rect(br, Color(bc.darkened(0.78), 0.98))
	ci.draw_rect(Rect2(br.position, Vector2(br.size.x * clampf(fill, 0.0, 1.0), br.size.y)), Color(bc.darkened(0.25 if on and hov else 0.5), 0.95))
	if on:
		ci.draw_rect(Rect2(br.position, Vector2(br.size.x, br.size.y * 0.45)), Color(1, 1, 1, 0.08))
	ci.draw_rect(br, Color(bc, 1.0 if on or full else 0.45), false, 2.0)
	var mid := br.get_center().x
	game.ctext(ci, Vector2(mid, br.position.y + (25 if small != "" else 33) * u), big, int((20 if on or maxed else 15) * u), Color.WHITE if on or full else Color(1, 1, 1, 0.7))
	if small != "":
		game.ctext(ci, Vector2(mid, br.position.y + 43 * u), small, int(11 * u), Color(1, 1, 1, 0.8))


## Under the Defense items: how strong you are right now.
func draw_shop_defense_info(ci: CanvasItem, r: Rect2, u: float) -> void:
	ci.draw_rect(r, Color(0.04, 0.05, 0.1, 0.8))
	game.text(ci, r.position + Vector2(14, 24) * u, "YOUR DEFENSE NOW", int(13 * u), Color("ff8a80"))
	var lines := [["Cannons", str(game.count_b(game.me, "cannon"))],
		["Damage per hit", str(int(round(game.cannon_dmg(game.me))))],
		["Shooting range", "%.1fk" % (game.attack_range(game.me) / 1000.0)],
		["Energy per shot", str(int(game.SHOT_COST))],
		["Shield", "%d / %d" % [int(game.me.shield_hp), int(game.shield_max(game.me))]],
		["Planet health", "%d / %d" % [int(game.me.hp), int(game.me.max_hp)]]]
	var y := r.position.y + 43 * u
	for ln in lines:
		game.text(ci, Vector2(r.position.x + 14 * u, y), ln[0], int(14 * u), Color(1, 1, 1, 0.65))
		game.text(ci, Vector2(r.position.x + 160 * u, y), ln[1], int(14 * u), Color.WHITE)
		y += 19 * u


## Under the Upgrades items: rare tech you can only find in satellites.
func draw_shop_tech(ci: CanvasItem, r: Rect2, u: float) -> void:
	ci.draw_rect(r, Color(0.04, 0.05, 0.1, 0.8))
	game.text(ci, r.position + Vector2(14, 15) * u, "SATELLITE TECH  (can't be bought, only found)", int(12 * u), Color("80d8ff"))
	var i := 0
	for id in game.TECH:
		var got := game.has_tech(game.me, id)
		var p := r.position + Vector2(20 + (i % 2) * 200, 31 + int(i / 2.0) * 14) * u
		Prim.disc(ci, p + Vector2(0, -4) * u, 4 * u, Color("80d8ff") if got else Color(1, 1, 1, 0.12))
		game.text(ci, p + Vector2(11, 0) * u, game.TECH[id]["name"], int(11 * u), Color.WHITE if got else Color(1, 1, 1, 0.4))
		i += 1


## Makes (once) and updates the little planet picture. It only renders while the shop is open.
func update_portrait() -> void:
	if portrait == null:
		portrait = SubViewport.new()
		portrait.size = PORTRAIT
		portrait.transparent_bg = true
		portrait.disable_3d = true
		add_child(portrait)
		var holder := Node2D.new()
		holder.position = Vector2(PORTRAIT.x * 0.5, 52.0 + PORTRAIT_R)
		holder.scale = Vector2.ONE * (PORTRAIT_R / game.PLANET_R)
		portrait.add_child(holder)
		var circle := PackedVector2Array()
		for k in 96:
			circle.append(Vector2.from_angle(k * TAU / 96.0) * game.PLANET_R)
		for mode in [1, 0]:
			var poly2 := Polygon2D.new()
			var m := ShaderMaterial.new()
			m.shader = game.PLANET_SHADER
			m.set_shader_parameter("mode", mode)
			m.set_shader_parameter("planet_r", game.PLANET_R)
			m.set_shader_parameter("halo_r", 1.12)
			poly2.material = m
			if mode == 1:
				var hr := game.PLANET_R * 1.12
				poly2.polygon = PackedVector2Array([Vector2(-hr, -hr), Vector2(hr, -hr), Vector2(hr, hr), Vector2(-hr, hr)])
			else:
				poly2.polygon = circle
				poly2.antialiased = true
			holder.add_child(poly2)
			portrait_mats.append(m)
	var show := game.shop_open and game.can_control()
	portrait.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED
	if not show or game.me == null:
		return
	var p: Planet = game.me
	for m in portrait_mats:
		var mm: ShaderMaterial = m
		if portrait_for != p.color:
			var land: Color = p.color.lerp(Color(0.35, 0.55, 0.3), 0.35).darkened(0.15)
			var ocean: Color = Color(0.04, 0.14, 0.34).lerp(p.ocean, 0.35)
			var atmo: Color = p.color.lightened(0.25).lerp(Color(0.6, 0.85, 1.0), 0.35)
			mm.set_shader_parameter("land_col", Vector3(land.r, land.g, land.b))
			mm.set_shader_parameter("ocean_col", Vector3(ocean.r, ocean.g, ocean.b))
			mm.set_shader_parameter("atmo_col", Vector3(atmo.r, atmo.g, atmo.b))
			mm.set_shader_parameter("seed", 13.7 + p.id * 21.3)
		mm.set_shader_parameter("light_dir", Vector2(-0.55, -0.83))
		mm.set_shader_parameter("cloud_rot", game.t * 0.01)
		mm.set_shader_parameter("quality", game.opt_quality)
	portrait_for = p.color


## The picture behind an item: a starry sky with the sun's glow, and the curve of your planet,
## so the worker or building stands on your world. Returns where the ground is (the horizon).
func draw_portrait(ci: CanvasItem, ib: Rect2, u: float) -> float:
	ci.draw_rect(ib, Color(0.015, 0.02, 0.05))
	# sun glow in the top left corner
	ci.draw_primitive(PackedVector2Array([ib.position, ib.position + Vector2(ib.size.x * 0.8, 0), ib.position + Vector2(0, ib.size.y * 0.7), ib.position + Vector2(0, ib.size.y * 0.7)]),
		PackedColorArray([Color(1.0, 0.7, 0.35, 0.35), Color(1.0, 0.6, 0.3, 0.0), Color(1.0, 0.6, 0.3, 0.0), Color(1.0, 0.6, 0.3, 0.0)]), PackedVector2Array())
	for k in 9:   # a few stars
		var sp := ib.position + Vector2(fposmod(k * 37.3, 1.0) * 0.0 + fposmod(k * 0.618, 1.0) * ib.size.x, fposmod(k * 0.377 + 0.1, 0.55) * ib.size.y)
		var tw := 0.4 + 0.6 * absf(sin(game.t * 1.3 + k * 2.1))
		ci.draw_rect(Rect2(sp, Vector2(1.2, 1.2) * u), Color(0.85, 0.9, 1.0, 0.7 * tw))
	var h := ib.size.x * float(PORTRAIT.y) / float(PORTRAIT.x)
	var pr := Rect2(ib.position.x, ib.end.y - h, ib.size.x, h)
	if portrait != null:
		ci.draw_texture_rect(portrait.get_texture(), pr, false)
	ci.draw_rect(ib, Color(1, 1, 1, 0.12), false, 1.0)
	return pr.position.y + 52.0 * h / float(PORTRAIT.y)


## A worker standing on your planet in front of the building they work in, or a building standing
## on the ground, lit by the same sun as the planet behind them.
func draw_item_on_planet(ci: CanvasItem, id: String, it: Dictionary, base: Vector2, ib: Rect2, u: float) -> void:
	var col: Color = game.me.color if game.me != null else game.COLORS[0]
	game.cur_dark = 0.0
	game.bld_light = game.BLD_LIGHT_DEFAULT
	var dummy := {"anim": game.t, "busy": 0.3, "door": 0.5 + 0.5 * sin(game.t), "aim": sin(game.t) * 0.5, "recoil": 0.0, "cd": 0.0, "grow": 0.85, "slot": 0, "home": 1}
	if it["kind"] == "worker":
		var home: String = game.ROLE_HOME.get(id, "")
		if home != "":
			# their building, smaller and behind, a little to the side
			ci.draw_set_transform(base + Vector2(18, 1) * u, 0.0, Vector2(0.55, 0.55) * u)
			game.draw_building_shape(ci, home, dummy, col)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			ci.draw_rect(Rect2(ib.position.x, ib.position.y, ib.size.x, base.y - ib.position.y + 2.0 * u), Color(0.02, 0.03, 0.06, 0.25))
		# a soft shadow under their feet, then the worker, standing on the ground
		var sh := PackedVector2Array()
		for k in 12:
			sh.append(base + Vector2(-10 * u, 0.5 * u) + Vector2(cos(k * TAU / 12.0) * 11.0, sin(k * TAU / 12.0) * 2.5) * u)
		Prim.fill(ci, sh, Color(0, 0, 0, 0.45))
		Art.draw_alien(ci, Transform2D(0.0, Vector2(2.75, 2.75) * u, 0.0, base + Vector2(-10, 1) * u), id, col.lerp(Color("aed581"), 0.4), game.t, false, fmod(game.t, 3.0) < 0.12, sin(game.t * 0.7), false, 1.0)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif it["kind"] == "building":
		ci.draw_set_transform(base + Vector2(0, 1) * u, 0.0, Vector2(0.8, 0.8) * u)
		game.draw_building_shape(ci, id, dummy, col)
		game.building_extras(ci, id, dummy, col)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_icon(ci, id, Vector2(ib.get_center().x, ib.position.y + ib.size.y * 0.42), 0.6 * u)


func draw_icon(ci: CanvasItem, id: String, c: Vector2, u: float) -> void:
	game.cur_dark = 0.0
	var it := game.shop_item(id)
	var col: Color = game.me.color if game.me != null else game.COLORS[0]
	var dummy := {"anim": game.t, "busy": 0.3, "door": 0.5 + 0.5 * sin(game.t), "aim": sin(game.t) * 0.5, "recoil": 0.0, "cd": 0.0, "grow": 0.85, "slot": 0}
	if it["kind"] == "worker":
		Art.draw_alien(ci, Transform2D(0.0, Vector2(4.6, 4.6) * u, 0.0, c + Vector2(0, 34) * u), id, col.lerp(Color("aed581"), 0.4), game.t, false, fmod(game.t, 3.0) < 0.12, sin(game.t * 0.7), false, 1.0)
	elif it["kind"] == "building":
		ci.draw_set_transform(c + Vector2(0, 30) * u, 0.0, Vector2(1.2, 1.2) * u)
		game.draw_building_shape(ci, id, dummy, col)
		game.building_extras(ci, id, dummy, col)
	elif id == "engines":
		Art.draw_ship(ci, Transform2D(-0.9, Vector2(1.6, 1.6) * u, 0.0, c), "miner", col, game.t, 1.0, 0, col.lerp(Color("aed581"), 0.4), true, 1.0, Color.GRAY)
	elif id == "armor":
		# a planet wrapped in riveted armour plates
		ci.draw_set_transform(c, 0.0, Vector2(u, u))
		Prim.disc(ci, Vector2.ZERO, 30.0, Color.from_hsv(col.h, 0.55, 0.3))
		Prim.disc(ci, Vector2(-5, -5), 24.0, Color.from_hsv(col.h, 0.5, 0.5))
		for i in 7:
			var a := i * TAU / 7.0 + game.t * 0.15
			var p0 := Vector2.from_angle(a - 0.38) * 31.0
			var p1 := Vector2.from_angle(a + 0.38) * 31.0
			var p2 := Vector2.from_angle(a + 0.32) * 22.0
			var p3 := Vector2.from_angle(a - 0.32) * 22.0
			var lit := clampf(0.55 + 0.45 * Vector2.from_angle(a).dot(Vector2(-0.7, -0.7)), 0.2, 1.0)
			Prim.fill(ci, PackedVector2Array([p0, p1, p2, p3]), Color(0.78, 0.82, 0.88).darkened((1.0 - lit) * 0.7))
			ci.draw_line(p0, p1, Color(1, 1, 1, 0.35 * lit), 1.5)
			Prim.disc(ci, Vector2.from_angle(a) * 27.0, 1.6, Color(0.85, 0.88, 0.92))
		Prim.disc(ci, Vector2(-10, -10), 6.0, Color(1, 1, 1, 0.25))
	elif id == "laser":
		# a glowing crystal in a metal ring, firing a beam
		ci.draw_set_transform(c, -0.6, Vector2(u, u))
		var pu := 0.6 + 0.4 * sin(game.t * 5.0)
		ci.draw_rect(Rect2(8, -7, 40, 14), Color(col, 0.2 * pu))
		ci.draw_rect(Rect2(8, -2.5, 40, 5), Color(1, 1, 1, 0.65 + 0.35 * pu))
		ci.draw_rect(Rect2(-42, -13, 26, 26), Color("455a64"))
		ci.draw_rect(Rect2(-42, -13, 26, 7), Color("78909c"))
		ci.draw_arc(Vector2.ZERO, 22.0, 0.0, TAU, 28, Color("90a4ae"), 7.0, true)
		game.poly(ci, [Vector2(-15, 0), Vector2(0, -13), Vector2(15, 0), Vector2(0, 13)], col.lerp(Color.WHITE, 0.25 * pu))
		game.poly(ci, [Vector2(-15, 0), Vector2(0, -13), Vector2(0, 0)], col.lightened(0.5))
	elif id == "range":
		# a long cannon barrel, and its shot reaching a far away target ring
		ci.draw_set_transform(c, -0.5, Vector2(u, u))
		Prim.disc(ci, Vector2(-26, 3), 13.0, Color("546e7a"))
		Prim.disc(ci, Vector2(-26, 3), 7.0, col)
		ci.draw_rect(Rect2(-24, -4, 42, 9), Color("90a4ae"))
		ci.draw_rect(Rect2(-24, -4, 42, 3), Color("cfd8dc"))
		ci.draw_rect(Rect2(14, -6, 6, 13), Color("455a64"))
		var go := fposmod(game.t * 0.9, 1.0)
		ci.draw_rect(Rect2(20 + go * 14, -1.5, 9, 4), Color(1.0, 0.45, 0.4, 1.0 - go * 0.5))
		ci.draw_arc(Vector2(36, 0.5), 9.0, 0.0, TAU, 20, Color("ff8a80"), 2.0, true)
		Prim.disc(ci, Vector2(36, 0.5), 2.5, Color("ff8a80"))
	elif id == "reach":
		# a rock inside a dashed circle that keeps growing, with the mouse pointer on it
		ci.draw_set_transform(c, 0.0, Vector2(u, u))
		var gr := 22.0 + 12.0 * fposmod(game.t * 0.5, 1.0)
		for i in 12:
			var a := i * TAU / 12.0 + game.t * 0.2
			ci.draw_arc(Vector2.ZERO, gr, a, a + 0.3, 4, Color(0.6, 1.0, 0.7, 0.9 - (gr - 22.0) / 16.0), 2.5)
		game.poly(ci, [Vector2(-14, -4), Vector2(-5, -14), Vector2(9, -12), Vector2(15, 0), Vector2(7, 12), Vector2(-9, 11)], Color("8d7f74"))
		game.poly(ci, [Vector2(-14, -4), Vector2(-5, -14), Vector2(9, -12), Vector2(0, -2)], Color("b0a196"))
		game.poly(ci, [Vector2(4, 2), Vector2(4, 22), Vector2(9, 17), Vector2(17, 17)], Color.WHITE)
	else:
		ci.draw_set_transform(c, 0.0, Vector2(u, u))
		Prim.disc(ci, Vector2.ZERO, 30.0, Color.from_hsv(col.h, 0.6, 0.35))
		for i in 6:
			var a := i * TAU / 6.0 + game.t * 0.2
			ci.draw_arc(Vector2.ZERO, 30.0, a, a + 0.9, 8, Color("b0bec5"), 7.0)
			Prim.disc(ci, Vector2.from_angle(a + 0.45) * 30.0, 2.0, Color("546e7a"))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
