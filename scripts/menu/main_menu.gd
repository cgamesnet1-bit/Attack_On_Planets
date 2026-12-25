extends "res://scripts/menu/menu_pages.gd"
## The main menu scene: what its buttons and keys do. main.gd owns one of these (the MainMenu node),
## gives it the game once with setup(), and passes clicks and keys on to it.


## Called once by main.gd, when the game is ready to be shown.
func setup(the_game: Game) -> void:
	game = the_game
	pics = preload("res://scripts/menu/planet_pics.gd").new()
	add_child(pics)
	mn_sun = $Sun
	mn_you = make_menu_globe_node($Worlds, game.COLORS[0], 3.0, 0.0)
	mn_extras = Extras.new(mn_you)
	mn_rival = make_menu_globe_node($Worlds, Color("ef5350"), 41.0, 0.55)
	for w in MN_WORLDS:
		var n := make_menu_globe_node($Worlds, Color.WHITE, float(w["seed"]), 0.0)
		for ch in n.get_children():
			var m: ShaderMaterial = (ch as Polygon2D).material
			for part in [["land_col", "land"], ["ocean_col", "sea"], ["atmo_col", "air"]]:
				var c: Color = w[part[1]]
				m.set_shader_parameter(part[0], Vector3(c.r, c.g, c.b))
		mn_worlds.append(n)
	how_clip = $TutorialClip
	how_space = $TutorialClip/Space
	for i in 3:
		how_globes.append(make_menu_globe_node(how_space, game.COLORS[0], 3.0 + i * 19.0, 0.0))


## Every frame: connect when needed, and follow the lobby.
func update(delta: float) -> void:
	mn_note_t = maxf(0.0, mn_note_t - delta)
	mn_bind_note_t = maxf(0.0, mn_bind_note_t - delta)
	if mn_bind != "" and (game.state != "menu" or menu_page != "settings" or set_tab != 3):
		mn_bind = ""
	if acct_view != null and (game.state != "menu" or menu_page != "account"):
		acct_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if game.state != "menu":
		return
	if menu_page != "main":
		game.awards.idle_t = 0.0
	if menu_page != "how":
		game.awards.pages_seen.clear()
	elif game.tut_done:
		game.awards.tutorial_page(how_page)
	var lobby = game.lobby
	if lobby.online():   # keep your leaderboard score up to date
		lobby.tell_score(game.acct_id, game.acct_key, game.ranked_stats())
		if menu_page == "leaders":
			lobby.ask_leaders(game.acct_id)
	if menu_page in ["servers", "lobby", "leaders"] and lobby.status == "off":
		game.net_connect()
	if menu_page == "lobby" and lobby.room.is_empty():
		open_page("servers")
		if lobby.left_why != "":
			mn_note = lobby.left_why
			mn_note_t = 6.0
	if menu_page == "servers" and not lobby.room.is_empty():
		open_page("lobby")   # you made or joined a game
	lobby.left_why = ""
	if not lobby.started.is_empty():
		game.start_from_lobby(lobby.started)
		lobby.started = {}
	# the volume slider follows the mouse while the button is held
	if mn_slider != "":
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			slide_to(mn_slider, game.mouse.x)
		else:
			mn_slider = ""
			game.save_settings()


# =====================================================================
# Keys and clicks (only while the menu is open)
# =====================================================================
## Keys the menu wants before anything else: a new key for the controls, or typing. True if used.
func grab_key(ev: InputEventKey) -> bool:
	if mn_bind != "" and ev.pressed and not ev.echo:
		bind_key(ev.physical_keycode)
		return true
	if mn_edit != "" and ev.pressed:
		edit_key(ev)
		return true
	return false


## The mouse wheel: 1 is down, -1 is up.
func wheel(dir: int) -> void:
	if menu_page == "servers":
		mn_scroll += dir


## Clicks that hit no button. The sun and the title notice when you keep poking them.
func click_scenery(pos: Vector2) -> void:
	if menu_page != "main":
		return
	var size := get_viewport().get_visible_rect().size
	if pos.distance_to(menu_sun_pos(size)) < size.y * 0.3:
		game.awards.tick_up("sun", 20)
	elif absf(pos.x - size.x * 0.5) < size.x * 0.28 and absf(pos.y - size.y * 0.14) < size.y * 0.06:
		game.awards.tick_up("title", 10)


## A click anywhere closes the text box, unless it was on that box.
func click_away(pos: Vector2) -> void:
	if mn_edit == "":
		return
	for b in game.ui_buttons:
		if b["id"] == "edit" and b["arg"] == mn_edit and (b["r"] as Rect2).has_point(pos):
			return
	edit_commit()


func key(k: int) -> void:
	var up := k == KEY_UP or k == KEY_W
	var down := k == KEY_DOWN or k == KEY_S
	var left := k == KEY_LEFT or k == KEY_A
	var right := k == KEY_RIGHT or k == KEY_D
	var enter := k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE
	if k == KEY_ESCAPE or k == KEY_BACKSPACE:
		go_back()
		return
	match menu_page:
		"main":
			game.awards.menu_key(k)
			if up or down:
				menu_sel = posmod(menu_sel + (1 if down else -1), MAIN_ITEMS.size())
			elif enter:
				game.press(MAIN_ITEMS[menu_sel][2], null)
		"play":
			if left or right:
				game.n_players = clampi(game.n_players + (1 if right else -1), game.MIN_PLAYERS, game.MAX_PLAYERS)
			elif enter:
				game.save_settings()
				game.start_match()
		"settings":
			if up or down:
				set_tab = posmod(set_tab + (1 if down else -1), SET_TABS.size())
		"how":
			if left:
				game.press("m_howprev", null)
			elif right or (enter and not game.tut_done):
				game.press("m_hownext", null)


## BACK (or Esc) on a menu page.
func go_back() -> void:
	match menu_page:
		"how":
			if not game.tut_done:
				return
			open_page(how_from)
		"lobby":
			if lb_pick_open:
				lb_pick_open = false
				return
			game.lobby.leave()
			open_page("servers")
		"play":
			open_page("servers")
		"leaders", "awards":   # opened from the Account page
			open_page("account")
		_:
			open_page("main")


## Does what a menu button does. Returns false if the button is not one of the menu's.
func press(id: String, arg) -> bool:
	if id != "bind":
		mn_bind = ""
	if id in ["o_full", "o_vsync", "o_fps", "o_shake", "hints", "tips"]:
		game.awards.flipped(id)
	elif id in ["m_pick", "lb_planet"] and int(arg) != game.my_pick:
		game.awards.tick_up("picky", 30)
	var lobby = game.lobby
	match id:
		"m_awards":
			open_page("awards")
		"aw_tab":
			award_tab = int(arg)
		"m_offline":
			open_page("play")
		"m_account":
			open_page("account")
		"set_tab":
			set_tab = int(arg)
		"o_quality":
			game.opt_quality = int(arg)
			game.apply_quality()
			game.save_settings()
		"o_cap":
			game.opt_fps_cap = int(arg)
			game.apply_video()
			game.save_settings()
		"hints":
			game.opt_hints = not game.opt_hints
			game.save_settings()
		"tips":
			game.opt_tips = not game.opt_tips
			game.save_settings()
		"slider":
			mn_slider = str(arg)
			slide_to(mn_slider, game.mouse.x)
		"bind":
			mn_bind = "" if mn_bind == str(arg) else str(arg)
		"keys_reset":
			game.default_keys()
			mn_bind = ""
			mn_bind_note = "Every key is back to how it started."
			mn_bind_note_t = 4.0
			game.save_settings()
		"edit":
			edit_start(str(arg))
		"net_retry":
			game.net_connect()
		"net_refresh":
			lobby.refresh()
		"net_default", "net_local":
			game.server_url = game.DEFAULT_SERVER if id == "net_default" else game.LOCAL_SERVER
			game.save_settings()
			game.net_connect()
		"net_host":
			lobby.host({"name": game.acct_name + "'s game", "max": game.n_players, "len": game.len_idx, "diff": game.difficulty, "bots": true})
		"net_join":
			lobby.join(str(arg))
		"net_leave":
			lobby.leave()
			open_page("servers")
		"net_ready":
			lobby.set_ready(not lobby.me_in_room().get("ready", false))
		"net_start":
			lobby.start()
		"net_kick":
			lobby.kick(str(arg))
		"lb_max":
			lobby.set_room({"max": clampi(int(lobby.room.get("max", 6)) + int(arg), game.MIN_PLAYERS, game.MAX_PLAYERS)})
		"lb_len":
			lobby.set_room({"len": (int(lobby.room.get("len", 1)) + 1) % game.MATCH_LENGTHS.size()})
		"lb_diff":
			lobby.set_room({"diff": (int(lobby.room.get("diff", 1)) + 1) % game.DIFFS.size()})
		"lb_bots":
			lobby.set_room({"bots": not lobby.room.get("bots", true)})
		"players-":
			game.n_players = maxi(game.MIN_PLAYERS, game.n_players - 1)
		"players+":
			game.n_players = mini(game.MAX_PLAYERS, game.n_players + 1)
		"len":
			game.len_idx = int(arg)
		"m_play":
			open_page("servers")
		"m_how":
			how_from = "settings" if menu_page == "settings" else "main"
			open_page("how")
		"m_settings":
			open_page("settings")
		"m_records":
			open_page("records")
		"m_back":
			go_back()
		"m_quit":
			game.save_settings()
			get_tree().quit()
		"lb_pick":
			lb_pick_open = true
		"lb_pick_close":
			lb_pick_open = false
		"lb_noop":
			pass
		"lb_planet":
			lb_pick_open = false
			game.my_pick = int(arg)
			game.save_settings()
			lobby.profile(game.acct_name, game.my_pick, game.my_look)
		"m_pick":
			game.my_pick = int(arg)
			game.save_settings()
			lobby.profile(game.acct_name, game.my_pick, game.my_look)
		"m_leaders":
			lobby.leaders_t = 99.0
			open_page("leaders")
		"ac_tab":
			acct_tab = int(arg)
		"ac_moon":
			acct_moon = int(arg)
		"ac_set":   # [which part of the look, its new value]
			if game.awards.locked_by(int(arg[0]), int(arg[1])) != "":
				return true
			game.my_look[int(arg[0])] = int(arg[1])
			game.my_look = game.Looks.clean(game.my_look)
			game.awards.check_look()
			game.save_settings()
			lobby.profile(game.acct_name, game.my_pick, game.my_look)
		"m_diff":
			game.difficulty = int(arg)
		"m_howtab":
			how_page = int(arg)
		"m_howprev":
			how_page = maxi(0, how_page - 1)
		"m_hownext":
			if how_page == 3 and not game.tut_done:   # a new player finished the tutorial
				game.tut_done = true
				game.save_settings()
				open_page("main")
			else:
				how_page = mini(3, how_page + 1)
				how_seen = maxi(how_seen, how_page)
		"o_full":
			game.opt_fullscreen = not game.opt_fullscreen
			game.apply_video()
			game.save_settings()
		"o_vsync":
			game.opt_vsync = not game.opt_vsync
			game.apply_video()
			game.save_settings()
		"o_fps":
			game.opt_fps = not game.opt_fps
			game.save_settings()
		"o_shake":
			game.opt_shake = not game.opt_shake
			game.save_settings()
		"play":
			game.save_settings()
			game.net_stop()
			game.start_match()
		_:
			return false
	return true
