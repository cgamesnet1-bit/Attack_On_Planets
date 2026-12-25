extends "res://scripts/drawing/draw_world.gd"
## ATTACK ON PLANETS
## Every player owns a planet that orbits the sun on one of the orbit lanes (one lane per player).
## Pilots fly mining ships out to space rocks and bring the ore home, grinders turn ore into energy,
## farmers grow the food every worker eats, and engineers speed up cannons and repairs.
## Broken satellites drift through space: send an Explorer to search one for rare tech.
## When another planet comes in range you can attack it. Every hit dents and cracks the planet,
## destroying a planet gives you part of its loot, and repairing your own planet costs energy.
##
## Multiplayer note: every planet has a `control` ("human" or "bot"). Every action goes through
## the do_* functions (do_buy, do_lane, do_target, do_attack, do_repair, do_explore), so online
## players can later be added as another kind of control that calls the same functions.
##
##
## The code is split into layers that build on each other:
##   game/config -> effects -> setup -> actions -> combat -> bots -> simulation -> netplay
##   -> drawing/draw_helpers -> draw_world
##   -> main (this file). The menu, the HUD and the shop are their own scenes, inside scenes/main.tscn:
##   scenes/menu/main_menu.tscn, scenes/hud/hud.tscn and scenes/hud/shop.tscn.
##   Also: net/lobby_client.gd (talks to server/lobby_server.gd) and audio/sound.gd.
## Tuning numbers are in scripts/game/config.gd.

const MainMenu := preload("res://scripts/menu/main_menu.gd")
const Hud := preload("res://scripts/hud/hud.gd")
const Achievements := preload("res://scripts/game/achievements.gd")
@onready var menu: MainMenu = $MainMenu
@onready var hud: Hud = $Hud


func _ready() -> void:
	rng.randomize()
	if "--bench" in OS.get_cmdline_user_args():
		rng.seed = 12345
	font = ThemeDB.fallback_font
	load_settings()
	awards = Achievements.new(self)
	awards.load_file()
	my_look = awards.only_mine(my_look)
	sound = preload("res://scripts/audio/sound.gd").new()
	add_child(sound)
	apply_volumes()
	for i in 320:
		stars.append(Vector3(rng.randf(), rng.randf(), rng.randf()))
	for i in 7:
		nebulae.append({"x": rng.randf(), "y": rng.randf(), "r": rng.randf_range(0.25, 0.6),
			"col": [Color("5c3d99"), Color("1f5f8b"), Color("8b2f5c"), Color("2f7a6b")][i % 4]})
	for i in 90:
		sun_cells.append(Vector3(rng.randf() * TAU, sqrt(rng.randf()) * 0.92, rng.randf()))

	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	setup_fancy(bg_layer)
	make_view("lanes", self)
	make_view("range", self)
	make_view("world", self)
	cam = Camera2D.new()
	cam.ignore_rotation = false
	add_child(cam)
	cam.make_current()
	hud.setup(self)
	menu.setup(self)

	# Run with `-- --demo` to watch bots play, `-- --fast` to speed time up (for testing)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--players="):
			n_players = clampi(int(a.substr(10)), MIN_PLAYERS, MAX_PLAYERS)
	if "--fast" in args:
		Engine.time_scale = 12.0
		Engine.max_physics_steps_per_frame = 24
	report = "--report" in args
	if "--demo" in args:
		demo = true
		start_match()
	# testing helpers: --play (skip the menu), --shop, --hits=N (damage your planet), --zoom=Z, --shot=FILE
	if "--play" in args:
		start_match()
	for a in args:
		if a.begins_with("--hits=") and not planets.is_empty():
			var p: Planet = planets[0]
			var o: Planet = planets[1]
			for i in int(a.substr(7)):
				var ang := rng.randf_range(-1.2, 1.2) - PI / 2.0 + p.theta + PI / 2.0
				apply_hit(p, o, CANNON_DMG, p.pos + Vector2.from_angle(ang) * PLANET_R)
			p.last_hit_t = -99.0
		elif a.begins_with("--zoom="):
			zoom_goal = float(a.substr(7))
			cam.zoom = Vector2(zoom_goal, zoom_goal)
		elif a.begins_with("--shot="):
			shot_file = a.substr(7)
	shop_open = shop_open or "--shop" in args
	for a in args:
		if a.begins_with("--quality="):
			opt_quality = clampi(int(a.substr(10)), 0, QUALITIES.size() - 1)
	for a in args:
		if a.begins_with("--menu="):
			var parts := a.substr(7).split(",")
			menu.open_page(parts[0])
			if parts.size() > 1:
				menu.how_page = clampi(int(parts[1]), 0, 3)
	# the first time you play, How to play opens and stays open until you have seen every page
	if not tut_done and state == "menu" and menu.menu_page == "main" and shot_file == "":
		menu.how_page = 0
		menu.open_page("how")
	if "--sat" in args and me != null and not sats.is_empty():
		sat_sel = sats[0].uid
	if shot_file == "" and not bench_flag(args):
		apply_video()
	if "--bench" in args:
		bench = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func _process(delta: float) -> void:
	super(delta)
	lobby.poll(delta)
	net_update()
	menu.update(delta)
	awards.update(delta)


## A small picture of a planet with its own look, for the HUD.
func menu_ball(ci: CanvasItem, c: Vector2, r: float, col: Color, look: Array) -> void:
	menu.draw_menu_ball(ci, c, r, col, Vector2(1, -1).normalized(), look)


func make_view(role: String, parent: Node) -> Node2D:
	var v: Node2D = VIEW_SCRIPT.new()
	v.game = self
	v.role = role
	parent.add_child(v)
	return v


# =====================================================================
# Input
# =====================================================================
func _input(event: InputEvent) -> void:
	awards.idle_t = 0.0
	if state == "menu" and event is InputEventKey and menu.grab_key(event):
		return
	# hold the middle mouse button to move the camera
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		cam_drag = event.pressed and state == "playing" and not over_shop(event.position)
		return
	if event is InputEventMouseMotion:
		if cam_drag:
			cam_off -= (event as InputEventMouseMotion).relative / cam.zoom.x
		return
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			click(mb.position)
		elif state == "menu":
			if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				menu.wheel(-1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and not over_shop(mb.position):
			zoom_goal = clampf(zoom_goal * 1.12, 0.08, 2.4)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and not over_shop(mb.position):
			zoom_goal = clampf(zoom_goal / 1.12, 0.08, 2.4)
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = (event as InputEventKey).physical_keycode
	if state == "menu":
		menu.key(k)
		return
	if state == "over":
		if k == KEY_ESCAPE or k == KEY_ENTER or k == KEY_SPACE:
			if end_t < END_SHOW:
				skip_ending()
			else:
				go_to_menu()
		return
	# playing
	if k == KEY_ESCAPE:
		if sat_sel != 0:
			sat_sel = 0
		elif shop_open:
			shop_open = false
		else:
			paused = not paused
			if paused:
				awards.tick_up("pause", 10)
		return
	if key_is(k, "zoom_in") or k == KEY_KP_ADD:
		zoom_goal = clampf(zoom_goal * 1.2, 0.08, 2.4)
	elif key_is(k, "zoom_out") or k == KEY_KP_SUBTRACT:
		zoom_goal = clampf(zoom_goal / 1.2, 0.08, 2.4)
	elif key_is(k, "center"):
		cam_off = Vector2.ZERO
	if paused or not can_control():
		return
	if hud.shop.key(k):
		return
	# the arrow keys always work too
	if key_is(k, "lane_out") or k == KEY_UP:
		act(["lane", 1])
	elif key_is(k, "lane_in") or k == KEY_DOWN:
		act(["lane", -1])
	elif key_is(k, "fire"):
		act(["fire", not me.firing])
	elif key_is(k, "repair"):
		act(["repair"])
	elif key_is(k, "target"):
		cycle_target()


func over_shop(pos: Vector2) -> bool:
	for b in ui_buttons:
		if b["id"] == "block" and (b["r"] as Rect2).has_point(pos):
			return true
	return false


func click(pos: Vector2) -> void:
	menu.click_away(pos)
	for i in range(ui_buttons.size() - 1, -1, -1):
		var b: Dictionary = ui_buttons[i]
		if (b["r"] as Rect2).has_point(pos):
			if b["on"]:
				press(b["id"], b["arg"])
			return
	if state == "over":
		skip_ending()
	elif state == "menu":
		menu.click_scenery(pos)
	if state != "playing" or paused or not can_control():
		return
	var wp: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * pos
	var hit := pick_at(wp)
	match hit[0]:
		"grind":   # hand work: click your planet to grind ore, click a rock to mine it
			var mill = hand_mill(me)
			if mill != null:
				act(["grind", me.buildings.find(mill)])
			else:
				say(me, "You need a Grinder Mill to grind ore. Buy one in the shop!", Color("ffcc80"))
		"mine":
			act(["mine", hit[1].uid])
		"sat":
			open_sat(hit[1].uid)
		"target":
			act(["target", hit[1].id])


## Open the explore window for a satellite.
func open_sat(uid: int) -> void:
	sat_sel = uid
	shop_open = false


## The arrows in the explore window: 1 and -1 go to the next and previous one (by distance).
func step_sat(dir: int) -> void:
	var list: Array = sats.filter(func(s): return not s.explored and (s.claimed == null or s.uid == sat_sel))
	if list.is_empty():
		say(me, "No free satellites right now", Color(1, 1, 1, 0.8))
		return
	list.sort_custom(func(a, b): return a.pos.distance_squared_to(me.pos) < b.pos.distance_squared_to(me.pos))
	var at := 0
	for i in list.size():
		if list[i].uid == sat_sel:
			at = i
	open_sat(list[posmod(at + dir, list.size())].uid)


func press(id: String, arg) -> void:
	if sound != null and id != "slider":
		sound.click()
	if menu.press(id, arg) or hud.shop.press(id, arg):
		return
	match id:
		"to_lobby":
			go_to_menu(not lobby.room.is_empty())
		"menu":
			go_to_menu()
		"resume":
			paused = false
		"watch":
			dead_seen = true
		"lane_out":
			act(["lane", 1])
		"lane_in":
			act(["lane", -1])
		"attack":
			act(["fire", not me.firing])
		"repair":
			act(["repair"])
		"target":
			for p in planets:
				if p.id == int(arg):
					act(["target", p.id])
		"center":
			cam_off = Vector2.ZERO
		"sat":
			open_sat(int(arg))
		"sat_close":
			sat_sel = 0
		"sat_step":
			step_sat(int(arg))
		"send":
			act(["explore", sat_sel])
			sat_sel = 0
		"sat_shop":
			sat_sel = 0
			shop_open = true
			hud.shop.show_item(str(arg))
		"zoom+":
			zoom_goal = clampf(zoom_goal * 1.25, 0.08, 2.4)
		"zoom-":
			zoom_goal = clampf(zoom_goal / 1.25, 0.08, 2.4)


func cycle_target() -> void:
	var opts: Array = []
	for o in planets:
		if o != me and o.alive and me.pos.distance_to(o.pos) <= attack_range(me):
			opts.append(o)
	if opts.is_empty():
		say(me, "No planets in range", Color(1, 1, 1, 0.8))
		return
	var i := opts.find(me.target)
	act(["target", opts[(i + 1) % opts.size()].id])



## keep_room: stay in the online lobby you are in (after a match).
func go_to_menu(keep_room := false) -> void:
	if keep_room:
		net_stop()
		lobby.again()
	elif net_on or not lobby.room.is_empty():   # leaving an online match: leave its room too
		net_stop()
		lobby.leave()
	state = "menu"
	menu.open_page("lobby" if keep_room else "main")
	paused = false
	shop_open = false
	planets.clear()
	rocks.clear()
	sats.clear()
	ships.clear()
	bolts.clear()
	fx.clear()
	pieces.clear()
	feed.clear()
	me = null
	watch = null
	demo = false




func bench_flag(args: PackedStringArray) -> bool:
	return "--bench" in args or "--report" in args
