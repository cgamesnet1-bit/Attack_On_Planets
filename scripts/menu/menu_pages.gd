extends "res://scripts/menu/menu_scene.gd"
## The online menu pages: the server list (what PLAY opens), the lobby of a game you host or join,
## your account, and the settings (sorted into tabs, with sound and the tutorial).
## The lobby server is server/lobby_server.gd, and scripts/net/lobby_client.gd talks to it.

var set_tab: int = 0              # which settings tab is open
const SET_TABS := [["graphics", "Graphics"], ["audio", "Audio"], ["gameplay", "Gameplay"], ["controls", "Controls"], ["online", "Online"], ["tutorial", "Tutorial"]]
var how_from: String = "main"     # where BACK goes from the how-to-play pages
var mn_slider: String = ""        # the volume slider being dragged
var mn_slider_r: Dictionary = {}
var mn_edit: String = ""          # the text box being typed in ("name", "server" or "room")
var mn_edit_buf: String = ""
var mn_scroll: int = 0            # first row shown in the server list
var mn_note: String = ""          # a message at the bottom of the server list
var mn_note_t: float = 0.0
var mn_bind: String = ""          # the action waiting for a new key in Settings > Controls
var mn_bind_note: String = ""     # what the last key change did
var mn_bind_note_t: float = 0.0
var lb_pick_open: bool = false    # the planet picker in the lobby is open
const EDIT_MAX := {"name": 16, "server": 80, "room": 24}


# =====================================================================
# Small pieces used on several pages
# =====================================================================
## An on/off switch that slides.
func draw_switch(ci: CanvasItem, sw: Rect2, key: String, on: bool, acc: Color, u: float, fade: float) -> void:
	var dt := clampf(get_process_delta_time(), 0.0, 0.1)
	var k: float = mn_knob.get(key, 1.0 if on else 0.0)
	k = move_toward(k, 1.0 if on else 0.0, dt * 6.0)
	mn_knob[key] = k
	if on:
		pill(ci, sw.grow(3 * u), Color(acc, 0.18 * fade))
	pill(ci, sw, Color(0.18, 0.2, 0.26, fade).lerp(Color(acc.darkened(0.15), fade), k))
	pill(ci, Rect2(sw.position + Vector2(2, 2) * u, Vector2(sw.size.x - 4 * u, sw.size.y * 0.45)), Color(1, 1, 1, 0.08 * fade))
	var rad := sw.size.y * 0.5 - 3 * u
	var kx := lerpf(sw.position.x + rad + 3 * u, sw.end.x - rad - 3 * u, ease(k, -2.0))
	Prim.disc(ci, Vector2(kx, sw.get_center().y + 2 * u), rad, Color(0, 0, 0, 0.35 * fade))
	Prim.disc(ci, Vector2(kx, sw.get_center().y), rad, Color(0.92, 0.94, 0.97, fade))
	Prim.disc(ci, Vector2(kx - 3 * u, sw.get_center().y - 3 * u), rad * 0.4, Color(1, 1, 1, fade))
	var lx := sw.position.x + 11 * u if on else sw.end.x - 33 * u
	game.text(ci, Vector2(lx, sw.get_center().y + 5 * u), "ON" if on else "OFF", int(11 * u), Color(1, 1, 1, 0.9 * fade))


## A volume slider. Click or drag along it.
func draw_slider(ci: CanvasItem, r: Rect2, key: String, v: float, acc: Color, u: float, fade: float) -> void:
	mn_slider_r[key] = r
	var hov := r.grow(8 * u).has_point(game.mouse) or mn_slider == key
	var track := Rect2(r.position.x, r.get_center().y - 5 * u, r.size.x, 10 * u)
	pill(ci, track, Color(0.16, 0.18, 0.24, fade))
	if v > 0.0:
		pill(ci, Rect2(track.position, Vector2(maxf(track.size.y, track.size.x * v), track.size.y)), Color(acc, fade))
		pill(ci, Rect2(track.position + Vector2(2, 1) * u, Vector2(maxf(track.size.y, track.size.x * v) - 4 * u, 3 * u)), Color(1, 1, 1, 0.18 * fade))
	for k in 11:   # tick marks every 10%
		var tx := track.position.x + track.size.x * k / 10.0
		ci.draw_line(Vector2(tx, track.end.y + 4 * u), Vector2(tx, track.end.y + (8 if k % 5 == 0 else 6) * u), Color(1, 1, 1, 0.25 * fade), 1.0)
	var kc := Vector2(track.position.x + track.size.x * v, track.get_center().y)
	if hov:
		Prim.disc(ci, kc, 15 * u, Color(acc, 0.25 * fade))
	Prim.disc(ci, kc + Vector2(0, 2) * u, 10 * u, Color(0, 0, 0, 0.4 * fade))
	Prim.disc(ci, kc, 10 * u, Color(0.93, 0.95, 0.98, fade))
	Prim.disc(ci, kc, 4 * u, Color(acc, fade))
	game.ui_buttons.append({"r": r.grow_individual(10 * u, 12 * u, 10 * u, 12 * u), "id": "slider", "arg": key, "on": true})


## Moves a slider to where the mouse is.
func slide_to(key: String, mx: float) -> void:
	var r: Rect2 = mn_slider_r.get(key, Rect2())
	if r.size.x <= 0.0:
		return
	var v := clampf((mx - r.position.x) / r.size.x, 0.0, 1.0)
	v = snappedf(v, 0.01)
	match key:
		"master":
			game.vol_master = v
		"music":
			game.vol_music = v
		"sfx":
			game.vol_sfx = v
	game.apply_volumes()


## A box you can type in. Click it, type, then press Enter (or click somewhere else).
func draw_field(ci: CanvasItem, r: Rect2, key: String, value: String, hint: String, u: float, fade: float) -> void:
	var editing := mn_edit == key
	var hov := r.has_point(game.mouse)
	ci.draw_rect(r, Color(0.02, 0.03, 0.07, 0.95 * fade))
	ci.draw_rect(r, Color(1.0, 0.8, 0.3, fade) if editing else Color(0.5, 0.65, 0.9, (0.6 if hov else 0.35) * fade), false, 1.5 * u if not editing else 2.0 * u)
	var s := mn_edit_buf if editing else value
	var fs := int(16 * u)
	var tx := r.position.x + 12 * u
	var ty := r.get_center().y + 6 * u
	if s == "" and not editing:
		game.text(ci, Vector2(tx, ty), hint, fs, Color(1, 1, 1, 0.3 * fade))
	else:
		# long text: show the end of it
		var shown := s
		while shown.length() > 1 and game.font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 50 * u:
			shown = shown.substr(1)
		game.text(ci, Vector2(tx, ty), shown, fs, Color(1, 1, 1, fade))
		if editing and fmod(game.t, 1.0) < 0.55:
			var cx := tx + game.font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2 * u
			ci.draw_line(Vector2(cx, r.position.y + 8 * u), Vector2(cx, r.end.y - 8 * u), Color(1.0, 0.85, 0.4, fade), 2.0 * u)
	if editing:
		game.text(ci, Vector2(r.end.x - 70 * u, ty - 1 * u), "Enter ↵", int(11 * u), Color(1.0, 0.85, 0.4, 0.8 * fade))
	else:
		# a little pencil
		var pc := Vector2(r.end.x - 20 * u, r.get_center().y)
		ci.draw_line(pc + Vector2(-6, 6) * u, pc + Vector2(5, -5) * u, Color(1, 1, 1, (0.7 if hov else 0.4) * fade), 3.0 * u)
		Prim.fill(ci, PackedVector2Array([pc + Vector2(-6, 6) * u, pc + Vector2(-8, 8) * u, pc + Vector2(-4, 7) * u]), Color(1, 1, 1, 0.5 * fade))
	game.ui_buttons.append({"r": r, "id": "edit", "arg": key, "on": true})


## Typing into the open text box. Returns true if the key was used.
func edit_key(ev: InputEventKey) -> bool:
	if mn_edit == "":
		return false
	var k := ev.keycode
	if k == KEY_ENTER or k == KEY_KP_ENTER:
		edit_commit()
	elif k == KEY_ESCAPE:
		mn_edit = ""
	elif k == KEY_BACKSPACE:
		mn_edit_buf = mn_edit_buf.substr(0, maxi(0, mn_edit_buf.length() - 1))
	elif ev.unicode >= 32 and ev.unicode != 127 and mn_edit_buf.length() < int(EDIT_MAX.get(mn_edit, 16)):
		mn_edit_buf += char(ev.unicode)
	return true


func edit_start(key: String) -> void:
	if mn_edit != "" and mn_edit != key:
		edit_commit()
	mn_edit = key
	match key:
		"name":
			mn_edit_buf = game.acct_name
		"server":
			mn_edit_buf = game.server_url
		"room":
			mn_edit_buf = str(game.lobby.room.get("name", ""))


func edit_commit() -> void:
	var s := mn_edit_buf.strip_edges()
	match mn_edit:
		"name":
			if s != "":
				game.acct_name = s
				if "cheese" in s.to_lower():
					game.awards.give("cheese")
				game.lobby.profile(game.acct_name, game.my_pick, game.my_look)
				game.save_settings()
		"server":
			if s != "" and s != game.server_url:
				game.server_url = s
				game.save_settings()
				game.lobby.connect_to(game.server_url)
		"room":
			if s != "" and game.lobby.is_host():
				game.lobby.set_room({"name": s})
	mn_edit = ""


## A small card that sits behind one setting.
func set_row(ci: CanvasItem, r: Rect2, title: String, desc: String, icon: String, acc: Color, u: float, fade: float, on := true) -> void:
	var hov := r.has_point(game.mouse)
	ci.draw_rect(r, Color(0.06, 0.08, 0.15, 0.85 * fade) if not hov else Color(0.09, 0.12, 0.22, 0.95 * fade))
	ci.draw_rect(Rect2(r.position, Vector2(4 * u, r.size.y)), Color(acc, (1.0 if on else 0.35) * fade))
	ci.draw_rect(r, Color(acc, (0.45 if hov else 0.12) * fade), false, 1.0)
	var tile := Rect2(r.position + Vector2(14 * u, r.size.y * 0.5 - 21 * u), Vector2(42 * u, 42 * u))
	ci.draw_rect(tile, Color(acc.darkened(0.72), 0.9 * fade))
	ci.draw_rect(tile, Color(acc, 0.55 * fade), false, 1.5 * u)
	set_icon(ci, icon, tile.get_center(), u * 0.8, Color(acc.lightened(0.3), fade), on)
	game.text(ci, r.position + Vector2(70 * u, r.size.y * 0.5 - 2 * u), title, int(18 * u), Color(1, 1, 1, fade))
	game.text(ci, r.position + Vector2(70 * u, r.size.y * 0.5 + 17 * u), desc, int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))


## Icons for settings rows and tabs.
func set_icon(ci: CanvasItem, key: String, c: Vector2, u: float, col: Color, on: bool) -> void:
	match key:
		"o_full", "o_vsync", "o_fps", "o_shake":
			menu_opt_icon(ci, key, c, u, col, on)
		"graphics", "o_cap":
			ci.draw_rect(Rect2(c - Vector2(15, 11) * u, Vector2(30, 20) * u), col, false, 2.0 * u)
			ci.draw_rect(Rect2(c - Vector2(12, 8) * u, Vector2(24, 14) * u), Color(col, 0.25))
			ci.draw_line(c + Vector2(0, 9) * u, c + Vector2(0, 13) * u, col, 2.0 * u)
			ci.draw_line(c + Vector2(-7, 14) * u, c + Vector2(7, 14) * u, col, 2.0 * u)
			if key == "o_cap":
				ci.draw_line(c + Vector2(-8, 2) * u, c + Vector2(-2, -4) * u, col, 2.0 * u)
				ci.draw_line(c + Vector2(-2, -4) * u, c + Vector2(3, 0) * u, col, 2.0 * u)
				ci.draw_line(c + Vector2(3, 0) * u, c + Vector2(9, -5) * u, col, 2.0 * u)
		"audio", "master", "music", "sfx":
			ci.draw_rect(Rect2(c + Vector2(-13, -5) * u, Vector2(7, 10) * u), col)
			Prim.fill(ci, PackedVector2Array([c + Vector2(-7, -5) * u, c + Vector2(1, -11) * u, c + Vector2(1, 11) * u, c + Vector2(-7, 5) * u]), col)
			if on:
				for k in 2:
					ci.draw_arc(c + Vector2(2, 0) * u, (6 + k * 5) * u, -0.8, 0.8, 8, col, 2.0 * u)
			else:
				ci.draw_line(c + Vector2(5, -5) * u, c + Vector2(13, 5) * u, Color(1.0, 0.4, 0.3, col.a), 2.5 * u)
				ci.draw_line(c + Vector2(13, -5) * u, c + Vector2(5, 5) * u, Color(1.0, 0.4, 0.3, col.a), 2.5 * u)
			if key == "music":
				Prim.disc(ci, c + Vector2(9, 12) * u, 3 * u, col)
				ci.draw_line(c + Vector2(12, 12) * u, c + Vector2(12, 2) * u, col, 1.5 * u)
		"gameplay":
			ci.draw_rect(Rect2(c - Vector2(15, 8) * u, Vector2(30, 16) * u), col)
			Prim.disc(ci, c + Vector2(-15, 0) * u, 8 * u, col)
			Prim.disc(ci, c + Vector2(15, 0) * u, 8 * u, col)
			ci.draw_line(c + Vector2(-14, -4) * u, c + Vector2(-14, 4) * u, Color(0, 0, 0, 0.6), 2.0 * u)
			ci.draw_line(c + Vector2(-18, 0) * u, c + Vector2(-10, 0) * u, Color(0, 0, 0, 0.6), 2.0 * u)
			Prim.disc(ci, c + Vector2(12, -2) * u, 2 * u, Color(0, 0, 0, 0.6))
			Prim.disc(ci, c + Vector2(17, 2) * u, 2 * u, Color(0, 0, 0, 0.6))
		"controls":
			for k in 3:
				var kp := c + Vector2(-12 + k * 12, 3) * u
				ci.draw_rect(Rect2(kp - Vector2(5, 5) * u, Vector2(10, 10) * u), col, false, 1.5 * u)
			ci.draw_rect(Rect2(c + Vector2(-5, -14) * u, Vector2(10, 10) * u), col, false, 1.5 * u)
		"online":
			ci.draw_arc(c, 12 * u, 0, TAU, 24, col, 2.0 * u)
			ci.draw_line(c + Vector2(-12, 0) * u, c + Vector2(12, 0) * u, col, 1.5 * u)
			ci.draw_arc(c, 12 * u, -PI * 0.5, PI * 0.5, 12, col, 1.5 * u)
			for sx in [-1.0, 1.0]:
				var pts := PackedVector2Array()
				for k in 9:
					var a := -PI * 0.5 + k * PI / 8.0
					pts.append(c + Vector2(cos(a) * 5.0 * sx, sin(a) * 12.0) * u)
				ci.draw_polyline(pts, col, 1.5 * u)
		"tutorial":
			menu_icon(ci, "m_how", c, u, col, false)
		"hints":
			Prim.disc(ci, c + Vector2(0, -3) * u, 9 * u, col)
			ci.draw_rect(Rect2(c + Vector2(-4, 6) * u, Vector2(8, 5) * u), col)
			Prim.disc(ci, c + Vector2(-3, -6) * u, 3 * u, Color(1, 1, 1, 0.5 * col.a))
		"tips":
			ci.draw_rect(Rect2(c - Vector2(13, 9) * u, Vector2(26, 18) * u), col, false, 2.0 * u)
			ci.draw_line(c + Vector2(-8, -3) * u, c + Vector2(8, -3) * u, col, 2.0 * u)
			ci.draw_line(c + Vector2(-8, 3) * u, c + Vector2(3, 3) * u, col, 2.0 * u)
		_:
			Prim.disc(ci, c, 8 * u, col)


# =====================================================================
# SETTINGS: tabs on the left, the settings of that tab on the right
# =====================================================================
func draw_menu_settings(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "SETTINGS", 1000.0, 600.0)
	# ---- tabs ----
	var tx := r.position.x + 24 * u
	var ty := r.position.y + 84 * u
	var tw := 196.0 * u
	ci.draw_rect(Rect2(tx - 6 * u, ty - 8 * u, tw + 12 * u, SET_TABS.size() * 58 * u + 12 * u), Color(0.02, 0.03, 0.07, 0.6 * fade))
	for i in SET_TABS.size():
		var tr := Rect2(tx, ty + i * 58 * u, tw, 50 * u)
		var sel := i == set_tab
		var hov := tr.has_point(game.mouse)
		var acc: Color = [Color("42a5f5"), Color("66bb6a"), Color("ffb300"), Color("ab47bc"), Color("26c6da"), Color("ef5350")][i]
		ci.draw_rect(tr, Color(acc.darkened(0.6), 0.9 * fade) if sel else (Color(0.1, 0.13, 0.22, 0.9 * fade) if hov else Color(0.05, 0.07, 0.13, 0.8 * fade)))
		if sel:
			ci.draw_rect(Rect2(tr.position, Vector2(5 * u, tr.size.y)), Color(acc, fade))
			Prim.fill(ci, PackedVector2Array([Vector2(tr.end.x, tr.get_center().y - 9 * u), Vector2(tr.end.x + 9 * u, tr.get_center().y), Vector2(tr.end.x, tr.get_center().y + 9 * u)]), Color(acc, fade))
		set_icon(ci, SET_TABS[i][0], tr.position + Vector2(30 * u, 25 * u), u * 0.8, Color(acc.lightened(0.3) if sel or hov else Color(0.75, 0.8, 0.9), fade), true)
		game.text(ci, tr.position + Vector2(56 * u, 32 * u), SET_TABS[i][1], int(18 * u), Color(1, 1, 1, (1.0 if sel else 0.75) * fade))
		game.ui_buttons.append({"r": tr, "id": "set_tab", "arg": i, "on": true})
	# ---- the open tab ----
	var cr := Rect2(r.position.x + 250 * u, ty - 8 * u, r.end.x - 24 * u - (r.position.x + 250 * u), r.end.y - 60 * u - (ty - 8 * u))
	var head: String = ["GRAPHICS", "AUDIO", "GAMEPLAY", "CONTROLS", "ONLINE", "TUTORIAL"][set_tab]
	game.text(ci, cr.position + Vector2(0, 6 * u), head, int(13 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
	match set_tab:
		0:
			set_graphics(ci, cr, u, fade)
		1:
			set_audio(ci, cr, u, fade)
		2:
			set_gameplay(ci, cr, u, fade)
		3:
			set_controls(ci, cr, u, fade)
		4:
			set_online(ci, cr, u, fade)
		_:
			set_tutorial(ci, cr, u, fade)
	# footer: saved automatically
	var fy := r.end.y - 24 * u
	var disk := Vector2(r.position.x + 34 * u, fy - 6 * u)
	ci.draw_rect(Rect2(disk - Vector2(9, 9) * u, Vector2(18, 18) * u), Color(0.35, 0.45, 0.65, fade))
	ci.draw_rect(Rect2(disk + Vector2(-5, -9) * u, Vector2(10, 7) * u), Color(0.85, 0.88, 0.92, fade))
	ci.draw_rect(Rect2(disk + Vector2(-6, 2) * u, Vector2(12, 6) * u), Color(0.2, 0.25, 0.35, fade))
	game.text(ci, Vector2(r.position.x + 52 * u, fy), "Settings are saved automatically.", int(13 * u), Color(1, 1, 1, 0.55 * fade))
	game.text(ci, Vector2(r.end.x - 70 * u, fy), GAME_VERSION, int(12 * u), Color(1, 1, 1, 0.35 * fade))


func set_switch_row(ci: CanvasItem, r: Rect2, title: String, desc: String, key: String, on: bool, acc: Color, u: float, fade: float) -> void:
	set_row(ci, r, title, desc, key, acc, u, fade, on)
	draw_switch(ci, Rect2(r.end.x - 92 * u, r.get_center().y - 15 * u, 76 * u, 30 * u), key, on, acc, u, fade)
	game.ui_buttons.append({"r": r, "id": key, "arg": null, "on": true})


func set_graphics(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var w := cr.size.x - 300 * u
	var y := cr.position.y + 22 * u
	var rh := 62.0 * u
	var qr := Rect2(cr.position.x, y, w, rh + 40 * u)
	var qc := Color("ab47bc")
	ci.draw_rect(Rect2(qr.position.x, qr.position.y + rh, w, 40 * u), Color(0.06, 0.08, 0.15, 0.85 * fade))
	ci.draw_rect(Rect2(qr.position.x, qr.position.y + rh, 4 * u, 40 * u), Color(qc, fade))
	set_row(ci, Rect2(qr.position, Vector2(w, rh)), "Quality", ["Fastest. Simple graphics for old computers.", "Fewer small details.", "All the details."][game.opt_quality], "graphics", qc, u, fade)
	for i in game.QUALITIES.size():
		var qw := (w - 86 * u) / game.QUALITIES.size()
		game.button(ci, Rect2(qr.position.x + 70 * u + i * qw, qr.end.y - 36 * u, qw - 6 * u, 30 * u), game.QUALITIES[i], "o_quality", i, true, qc if i == game.opt_quality else Color("3949ab"), int(13 * u))
	y += qr.size.y + 8 * u
	set_switch_row(ci, Rect2(cr.position.x, y, w, rh), "Fullscreen", "Fill the whole screen.", "o_full", game.opt_fullscreen, Color("42a5f5"), u, fade)
	y += rh + 8 * u
	set_switch_row(ci, Rect2(cr.position.x, y, w, rh), "V-Sync", "Smooth frames, no tearing.", "o_vsync", game.opt_vsync, Color("66bb6a"), u, fade)
	y += rh + 8 * u
	# frame limit: only matters with V-Sync off
	var fr := Rect2(cr.position.x, y, w, rh + 40 * u)
	ci.draw_rect(Rect2(fr.position.x, fr.position.y + rh, w, 40 * u), Color(0.06, 0.08, 0.15, 0.85 * fade))
	ci.draw_rect(Rect2(fr.position.x, fr.position.y + rh, 4 * u, 40 * u), Color(Color("26c6da"), (0.35 if game.opt_vsync else 1.0) * fade))
	set_row(ci, Rect2(fr.position, Vector2(w, rh)), "Frame limit", "V-Sync sets it while V-Sync is on." if game.opt_vsync else "The most frames per second.", "o_cap", Color("26c6da"), u, fade, not game.opt_vsync)
	for i in game.FPS_CAPS.size():
		var lab := "No limit" if game.FPS_CAPS[i] == 0 else str(game.FPS_CAPS[i])
		var bw := (w - 86 * u) / game.FPS_CAPS.size()
		game.button(ci, Rect2(fr.position.x + 70 * u + i * bw, fr.end.y - 36 * u, bw - 6 * u, 30 * u), lab, "o_cap", i, not game.opt_vsync,
			Color("26c6da") if i == game.opt_fps_cap and not game.opt_vsync else Color("3949ab"), int(13 * u))
	y += fr.size.y + 8 * u
	set_switch_row(ci, Rect2(cr.position.x, y, w, rh), "Show FPS", "Frames per second in the corner.", "o_fps", game.opt_fps, Color("ffb300"), u, fade)
	# the little monitor that shows what these do
	var pv := Rect2(cr.end.x - 270 * u, cr.position.y + 40 * u, 262 * u, 180 * u)
	game.text(ci, pv.position + Vector2(0, -14 * u), "PREVIEW", int(12 * u), Color(0.7, 0.8, 1.0, 0.5 * fade))
	draw_settings_preview(ci, pv, u, fade)
	var stand_top := Vector2(pv.get_center().x, pv.end.y + 8 * u)
	Prim.fill(ci, PackedVector2Array([stand_top + Vector2(-14, 0) * u, stand_top + Vector2(14, 0) * u, stand_top + Vector2(22, 26) * u, stand_top + Vector2(-22, 26) * u]), Color(0.25, 0.28, 0.34, fade))
	ci.draw_rect(Rect2(stand_top + Vector2(-60, 26) * u, Vector2(120, 8) * u), Color(0.32, 0.35, 0.42, fade))
	var cap := ["%s quality" % game.QUALITIES[game.opt_quality], "Windowed" if not game.opt_fullscreen else "Fullscreen",
		"V-Sync on" if game.opt_vsync else "V-Sync off, up to %s FPS" % ("any" if game.FPS_CAPS[game.opt_fps_cap] == 0 else str(game.FPS_CAPS[game.opt_fps_cap])),
		"FPS counter shown" if game.opt_fps else "FPS counter hidden"]
	var cy := pv.end.y + 62 * u
	for c in cap:
		Prim.disc(ci, Vector2(pv.position.x + 6 * u, cy - 5 * u), 3 * u, Color(1.0, 0.8, 0.3, 0.8 * fade))
		game.text(ci, Vector2(pv.position.x + 16 * u, cy), c, int(13 * u), Color(0.85, 0.9, 1.0, 0.75 * fade))
		cy += 20 * u


func set_audio(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var y := cr.position.y + 22 * u
	var rh := 80.0 * u
	var rows := [["Master volume", "Everything you hear.", "master", game.vol_master, Color("66bb6a")],
		["Music", "The space music in the menu and in matches.", "music", game.vol_music, Color("42a5f5")],
		["Effects", "Button clicks and other sounds.", "sfx", game.vol_sfx, Color("ffb300")]]
	for row in rows:
		var rr := Rect2(cr.position.x, y, cr.size.x, rh)
		var v: float = row[3]
		set_row(ci, rr, row[0], row[1], row[2], row[4], u, fade, v > 0.0)
		var sr := Rect2(rr.end.x - 330 * u, rr.get_center().y - 12 * u, 250 * u, 24 * u)
		draw_slider(ci, sr, row[2], v, row[4], u, fade)
		game.text(ci, Vector2(rr.end.x - 64 * u, rr.get_center().y + 7 * u), "%d%%" % roundi(v * 100.0), int(18 * u), Color(1, 1, 1, fade))
		y += rh + 10 * u
	# what is playing, with a little moving equalizer
	var np := Rect2(cr.position.x, y + 10 * u, cr.size.x, 70 * u)
	ci.draw_rect(np, Color(0.03, 0.05, 0.1, 0.8 * fade))
	ci.draw_rect(np, Color(0.4, 0.6, 1.0, 0.2 * fade), false, 1.0)
	var playing: bool = game.sound != null and game.sound.is_music_playing() and game.vol_music > 0.0 and game.vol_master > 0.0
	for k in 14:
		var bh := (6.0 + 22.0 * absf(sin(game.t * (2.0 + k * 0.37) + k * 1.7))) * u if playing else 4.0 * u
		ci.draw_rect(Rect2(np.position.x + 18 * u + k * 9 * u, np.get_center().y + 14 * u - bh, 6 * u, bh), Color(0.4, 0.8, 1.0, 0.8 * fade))
	game.text(ci, np.position + Vector2(160 * u, 30 * u), "Now playing:  Drifting Light", int(16 * u), Color(1, 1, 1, fade))
	var state_txt := "Music is off." if not playing and game.sound != null and game.sound.is_music_playing() else ("Getting the music ready..." if not playing else "A slow space tune that loops while you play.")
	game.text(ci, np.position + Vector2(160 * u, 52 * u), state_txt, int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))


func set_gameplay(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var y := cr.position.y + 22 * u
	var rh := 72.0 * u
	set_switch_row(ci, Rect2(cr.position.x, y, cr.size.x, rh), "Screen shake", "The camera shakes when planets get hit.", "o_shake", game.opt_shake, Color("ef5350"), u, fade)
	y += rh + 10 * u
	set_switch_row(ci, Rect2(cr.position.x, y, cr.size.x, rh), "Starting hints", "The STEP 1, 2, 3 help at the top when a match starts.", "hints", game.opt_hints, Color("66bb6a"), u, fade)
	y += rh + 10 * u
	set_switch_row(ci, Rect2(cr.position.x, y, cr.size.x, rh), "Menu tips", "A new tip at the bottom of the main menu every few seconds.", "tips", game.opt_tips, Color("ffb300"), u, fade)
	y += rh + 24 * u
	game.text(ci, Vector2(cr.position.x, y), "Bot strength, match length and the number of players are picked", int(13 * u), Color(0.8, 0.86, 1.0, 0.55 * fade))
	game.text(ci, Vector2(cr.position.x, y + 20 * u), "when you start or host a match.", int(13 * u), Color(0.8, 0.86, 1.0, 0.55 * fade))


const CONTROL_GROUPS := [
	["Your planet", Color("42a5f5"), ["lane_out", "lane_in", "boost_left", "boost_right", "target", "fire", "repair"]],
	["Shop", Color("ffb300"), ["shop", "tab_prev", "tab_next", "buy1", "buy2", "buy3", "buy4", "buy5"]],
	["Camera", Color("26a69a"), ["zoom_in", "zoom_out", "center"]]]


func key_label(action: String) -> String:
	for a in game.KEY_ACTIONS:
		if a[0] == action:
			return a[1]
	return action


## Settings > Controls: click a key, then press the new one.
func set_controls(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var gap := 12 * u
	var colw := (cr.size.x - gap * 2) / 3.0
	var top := cr.position.y + 22 * u
	var bottom := top
	for gi in CONTROL_GROUPS.size():
		var g: Array = CONTROL_GROUPS[gi]
		var acc: Color = g[1]
		var acts: Array = g[2]
		var box := Rect2(cr.position.x + gi * (colw + gap), top, colw, 42 * u + acts.size() * 32 * u)
		bottom = maxf(bottom, box.end.y)
		ci.draw_rect(box, Color(0.05, 0.07, 0.13, 0.8 * fade))
		ci.draw_rect(Rect2(box.position, Vector2(box.size.x, 3 * u)), Color(acc, 0.85 * fade))
		game.text(ci, box.position + Vector2(12 * u, 25 * u), g[0], int(15 * u), Color(1.0, 0.85, 0.4, fade))
		var ky := box.position.y + 36 * u
		for act in acts:
			var row := Rect2(box.position.x + 4 * u, ky, box.size.x - 8 * u, 30 * u)
			var waiting: bool = mn_bind == act
			var hov := row.has_point(game.mouse) and mn_bind == ""
			if waiting or hov:
				ci.draw_rect(row, Color(acc.darkened(0.55), (0.9 if waiting else 0.6) * fade))
			var lab := "Press a key..." if waiting else game.key_name(act)
			var kw := maxf(40 * u, game.font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u)).x + 18 * u)
			var kr := Rect2(row.position.x + 8 * u, ky + 3 * u, kw, 24 * u)
			ci.draw_rect(Rect2(kr.position + Vector2(0, 3 * u), kr.size), Color(0, 0, 0, 0.5 * fade))
			var kc := Color(1.0, 0.8, 0.3, (0.75 + 0.25 * sin(game.t * 8.0)) * fade) if waiting else Color(0.22, 0.25, 0.32, fade)
			ci.draw_rect(kr, kc)
			ci.draw_rect(Rect2(kr.position, Vector2(kr.size.x, 3 * u)), Color(1, 1, 1, 0.15 * fade))
			game.ctext(ci, kr.position + Vector2(kr.size.x * 0.5, 17 * u), lab, int(13 * u), Color(0.1, 0.08, 0.02, fade) if waiting else Color(1, 1, 1, fade))
			if not waiting:
				game.text(ci, Vector2(row.position.x + 8 * u + maxf(kw, 56 * u) + 10 * u, ky + 20 * u), key_label(act), int(13 * u), Color(0.85, 0.9, 1.0, 0.85 * fade))
			game.ui_buttons.append({"r": row, "id": "bind", "arg": act, "on": true})
			ky += 32 * u
	# ---- what always works, and how to change a key ----
	var y := bottom + 28 * u
	var how := "Press the new key now. Esc cancels." if mn_bind != "" else "Click a key above, then press the new key you want."
	game.text(ci, Vector2(cr.position.x, y), how, int(15 * u), Color(1.0, 0.85, 0.4, fade) if mn_bind != "" else Color(1, 1, 1, 0.9 * fade))
	if mn_bind_note_t > 0.0:
		game.text(ci, Vector2(cr.position.x, y + 22 * u), mn_bind_note, int(13 * u), Color(0.6, 1.0, 0.7, minf(1.0, mn_bind_note_t) * fade))
	y += 52 * u
	var always := ["Always work too: the arrow keys (change lanes, boost, shop tabs), Tab (shop), Esc (pause).",
		"Mouse: click rocks, satellites, your planet and other planets. Hold the middle button (the wheel) to move the camera."]
	for s in always:
		game.text(ci, Vector2(cr.position.x, y), s, int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
		y += 20 * u
	game.button(ci, Rect2(cr.end.x - 190 * u, cr.end.y - 40 * u, 190 * u, 36 * u), "Reset to default", "keys_reset", null, true, Color("ef5350"), int(14 * u))


## A key was pressed while an action waits for one.
func bind_key(k: int) -> void:
	var act := mn_bind
	mn_bind = ""
	if k == KEY_ESCAPE or k == KEY_NONE:
		return
	if k in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_TAB, KEY_KP_ADD, KEY_KP_SUBTRACT]:
		mn_bind_note = "%s always works already, so pick another key." % OS.get_keycode_string(k)
		mn_bind_note_t = 4.0
		return
	var before := game.keys.duplicate()
	game.set_key(act, k)
	mn_bind_note = "%s is now %s." % [key_label(act), game.key_name(act)]
	for a in game.KEY_ACTIONS:
		if a[0] != act and int(before[a[0]]) != int(game.keys[a[0]]):
			mn_bind_note += "  %s moved to %s." % [a[1], game.key_name(a[0])]
	mn_bind_note_t = 5.0
	game.save_settings()


func set_online(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var y := cr.position.y + 30 * u
	game.text(ci, Vector2(cr.position.x, y), "Game server address", int(17 * u), Color(1, 1, 1, fade))
	game.text(ci, Vector2(cr.position.x, y + 20 * u), "The lobby server lists the games people host. Ours runs on Render.", int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
	var fr := Rect2(cr.position.x, y + 34 * u, cr.size.x - 52 * u, 42 * u)
	draw_field(ci, fr, "server", game.server_url, "wss://...", u, fade)
	# reset button at the right end of the box: puts the normal server address back
	var rb := Rect2(fr.end.x + 10 * u, fr.position.y, 42 * u, 42 * u)
	var changed := game.server_url != game.DEFAULT_SERVER
	game.button(ci, rb, "", "net_default", null, changed, Color("26c6da"), int(14 * u))
	reset_icon(ci, rb.get_center(), 11 * u, Color(1, 1, 1, fade if changed else 0.35 * fade))
	if rb.has_point(game.mouse):
		var tip := "Reset to the normal server" if changed else "Already using the normal server"
		var tw := game.font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u)).x + 16 * u
		var tr := Rect2(rb.end.x - tw, rb.position.y - 30 * u, tw, 24 * u)
		ci.draw_rect(tr, Color(0.05, 0.07, 0.11, fade))
		ci.draw_rect(tr, Color(0.4, 0.8, 1.0, 0.6 * fade), false, 1.0)
		game.text(ci, tr.position + Vector2(8, 17) * u, tip, int(12 * u), Color(1, 1, 1, fade))
	y += 96 * u
	game.button(ci, Rect2(cr.position.x, y, 250 * u, 36 * u), "Use this computer (testing)", "net_local", null, game.server_url != game.LOCAL_SERVER, Color("5c6bc0"), int(14 * u))
	game.button(ci, Rect2(cr.position.x + 262 * u, y, 140 * u, 36 * u), "Reconnect", "net_retry", null, true, Color("66bb6a"), int(14 * u))
	y += 70 * u
	var st := net_status_text()
	Prim.disc(ci, Vector2(cr.position.x + 8 * u, y - 5 * u), 6 * u, Color(st[1], fade))
	game.text(ci, Vector2(cr.position.x + 22 * u, y), st[0], int(15 * u), Color(1, 1, 1, 0.9 * fade))
	y += 40 * u
	var notes := ["To test with friends on this computer, run the lobby server:",
		"    godot --headless --path . --script res://server/lobby_server.gd",
		"and pick \"Use this computer\". The README explains how to put it on Render."]
	for n in notes:
		game.text(ci, Vector2(cr.position.x, y), n, int(13 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
		y += 22 * u


func set_tutorial(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var card := Rect2(cr.position.x, cr.position.y + 22 * u, cr.size.x, 150 * u)
	ci.draw_rect(card, Color(0.08, 0.06, 0.14, 0.9 * fade))
	ci.draw_rect(card, Color(0.94, 0.33, 0.31, 0.5 * fade), false, 1.5 * u)
	menu_icon(ci, "m_how", card.position + Vector2(60 * u, 75 * u), u * 2.4, Color(1.0, 0.6, 0.55, fade), false)
	game.text(ci, card.position + Vector2(130 * u, 50 * u), "How to play", int(24 * u), Color(1, 1, 1, fade))
	game.text(ci, card.position + Vector2(130 * u, 76 * u), "Four short pages: getting started, workers and the shop,", int(14 * u), Color(0.85, 0.9, 1.0, 0.75 * fade))
	game.text(ci, card.position + Vector2(130 * u, 96 * u), "fighting and satellites. The keys are on the Controls tab.", int(14 * u), Color(0.85, 0.9, 1.0, 0.75 * fade))
	game.button(ci, Rect2(card.end.x - 200 * u, card.end.y - 56 * u, 180 * u, 40 * u), "OPEN TUTORIAL", "m_how", null, true, Color("ef5350"), int(15 * u))
	var y := card.end.y + 34 * u
	game.text(ci, Vector2(cr.position.x, y), "QUICK TIPS", int(13 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
	y += 26 * u
	for i in 5:
		var tip: String = TIPS[i].trim_prefix("Tip: ")
		tip = tip.substr(0, 1).to_upper() + tip.substr(1)
		Prim.disc(ci, Vector2(cr.position.x + 6 * u, y - 5 * u), 3 * u, Color(1.0, 0.8, 0.3, 0.8 * fade))
		game.text(ci, Vector2(cr.position.x + 18 * u, y), tip, int(14 * u), Color(0.85, 0.9, 1.0, 0.8 * fade))
		y += 26 * u


# =====================================================================
# PLAY: the list of games on the server
# =====================================================================
## [text, color] for the connection.
func net_status_text() -> Array:
	match game.lobby.status:
		"online":
			return ["Connected to %s   ·   %s" % [server_host(), ("%d ms" % game.lobby.ping_ms) if game.lobby.ping_ms >= 0 else "..."], Color("66bb6a")]
		"connecting":
			return ["Connecting to %s..." % server_host(), Color("ffca28")]
		"waking":
			return ["Waking up the server... free servers sleep, so this can take up to a minute.", Color("ffca28")]
		"error":
			return ["Offline: %s" % game.lobby.error, Color("ef5350")]
	return ["Not connected", Color("78909c")]


func server_host() -> String:
	var h := game.server_url.trim_prefix("wss://").trim_prefix("ws://")
	return h.split("/")[0]


func draw_menu_servers(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "PLAY ONLINE", 1040.0, 620.0)
	var x := r.position.x + 28 * u
	var w := r.size.x - 56 * u
	# connection bar
	var st := net_status_text()
	var sb := Rect2(x, r.position.y + 74 * u, w, 36 * u)
	ci.draw_rect(sb, Color(0.02, 0.03, 0.07, 0.7 * fade))
	var dot := Vector2(sb.position.x + 18 * u, sb.get_center().y)
	if game.lobby.status in ["connecting", "waking"]:
		ci.draw_arc(dot, 7 * u, game.t * 6.0, game.t * 6.0 + 4.2, 12, Color(st[1], fade), 2.5 * u)
	else:
		Prim.disc(ci, dot, 9 * u, Color(st[1], 0.25 * fade * (0.6 + 0.4 * sin(game.t * 3.0))))
		Prim.disc(ci, dot, 5 * u, Color(st[1], fade))
	game.text(ci, Vector2(sb.position.x + 36 * u, sb.get_center().y + 5 * u), st[0], int(14 * u), Color(1, 1, 1, 0.85 * fade))
	game.button(ci, Rect2(sb.end.x - 128 * u, sb.position.y + 3 * u, 124 * u, 30 * u), "Retry" if game.lobby.status == "error" else "Refresh", "net_retry" if game.lobby.status == "error" else "net_refresh", null, game.lobby.status in ["online", "error", "off"], Color("5c6bc0"), int(13 * u))
	# the list
	var lr := Rect2(x, sb.end.y + 12 * u, w, 360 * u)
	ci.draw_rect(lr, Color(0.02, 0.03, 0.07, 0.55 * fade))
	ci.draw_rect(lr, Color(0.4, 0.6, 1.0, 0.18 * fade), false, 1.0)
	var cols := [["GAME", 0.0], ["HOST", 0.33], ["PLAYERS", 0.5], ["LENGTH", 0.66], ["BOTS", 0.76]]
	for c in cols:
		game.text(ci, Vector2(lr.position.x + 16 * u + (lr.size.x - 32 * u) * float(c[1]), lr.position.y + 22 * u), c[0], int(12 * u), Color(0.7, 0.8, 1.0, 0.55 * fade))
	ci.draw_line(Vector2(lr.position.x, lr.position.y + 32 * u), Vector2(lr.end.x, lr.position.y + 32 * u), Color(0.4, 0.6, 1.0, 0.2 * fade), 1.0)
	var list: Array = game.lobby.rooms if game.lobby.online() else []
	var rh := 54.0 * u
	var shown := int((lr.size.y - 40 * u) / rh)
	mn_scroll = clampi(mn_scroll, 0, maxi(0, list.size() - shown))
	if game.lobby.online() and list.is_empty():
		server_empty(ci, lr, u, fade, "No games yet", "Be the first: press HOST GAME, then tell your friends to look for it here.", "online")
	elif game.lobby.status == "error":
		server_empty(ci, lr, u, fade, "Can't reach the game server", game.lobby.error + "  You can still practice against bots.", "error")
	elif game.lobby.status in ["connecting", "waking", "off"]:
		server_empty(ci, lr, u, fade, "Looking for games...", "The first visit can take a moment while the server wakes up.", "wait")
	for i in range(mn_scroll, mini(list.size(), mn_scroll + shown)):
		var g: Dictionary = list[i]
		var row := Rect2(lr.position.x + 6 * u, lr.position.y + 38 * u + (i - mn_scroll) * rh, lr.size.x - 12 * u, rh - 6 * u)
		server_row(ci, row, g, u, fade)
	if list.size() > shown:
		game.text(ci, Vector2(lr.end.x - 190 * u, lr.end.y - 8 * u), "%d-%d of %d  (scroll)" % [mn_scroll + 1, mini(list.size(), mn_scroll + shown), list.size()], int(12 * u), Color(1, 1, 1, 0.45 * fade))
	# bottom: who you are, and the two big buttons
	var by := r.end.y - 84 * u
	draw_menu_ball(ci, Vector2(x + 24 * u, by + 30 * u), 18 * u, game.COLORS[game.my_pick], Vector2(0.7, -0.7), game.my_look.slice(0, 3))
	game.text(ci, Vector2(x + 54 * u, by + 26 * u), game.acct_name, int(18 * u), Color(1, 1, 1, fade))
	game.text(ci, Vector2(x + 54 * u, by + 46 * u), "playing %s  ·  change in Account" % game.NAMES[game.my_pick], int(12 * u), Color(0.8, 0.86, 1.0, 0.55 * fade))
	game.ui_buttons.append({"r": Rect2(x, by + 6 * u, 260 * u, 48 * u), "id": "m_account", "arg": null, "on": true})
	menu_button(ci, Rect2(r.end.x - 560 * u, by, 250 * u, 60 * u), "PRACTICE", "Offline, against bots", "m_offline", false, Color("5c6bc0"), u, fade)
	if game.lobby.online():
		menu_button(ci, Rect2(r.end.x - 296 * u, by, 270 * u, 60 * u), "HOST GAME", "Make a lobby", "net_host", false, Color("66bb6a"), u, fade)
	else:
		game.button(ci, Rect2(r.end.x - 296 * u, by + 6 * u, 270 * u, 48 * u), "HOST GAME (offline)", "net_host", null, false, Color("66bb6a"), int(16 * u))
	# messages: an error from the server, or why you left a game
	var note: String = mn_note if mn_note_t > 0.0 else (game.lobby.error if game.lobby.error_t < 4.0 and game.lobby.online() else "")
	if note != "":
		game.ctext(ci, Vector2(r.get_center().x, lr.end.y + 24 * u), note, int(15 * u), Color(1.0, 0.75, 0.4, fade))


func server_empty(ci: CanvasItem, lr: Rect2, u: float, fade: float, title: String, sub: String, kind: String) -> void:
	var c := lr.get_center() + Vector2(0, -20 * u)
	match kind:
		"wait":
			for k in 3:
				ci.draw_arc(c, (18 + k * 12) * u, game.t * (2.0 + k) + k, game.t * (2.0 + k) + k + 2.2, 16, Color(1.0, 0.8, 0.3, (0.8 - k * 0.2) * fade), 3.0 * u)
		"error":
			ci.draw_arc(c, 26 * u, 0, TAU, 32, Color(0.94, 0.33, 0.31, 0.8 * fade), 3.0 * u)
			ci.draw_line(c + Vector2(-12, -12) * u, c + Vector2(12, 12) * u, Color(0.94, 0.33, 0.31, fade), 3.0 * u)
		_:
			draw_menu_ball(ci, c, 22 * u, game.COLORS[game.my_pick], Vector2(0.7, -0.7), game.my_look.slice(0, 3))
			ci.draw_arc(c, 32 * u, game.t, game.t + 4.0, 24, Color(1.0, 0.8, 0.3, 0.6 * fade), 2.0 * u)
	game.ctext(ci, c + Vector2(0, 64 * u), title, int(20 * u), Color(1, 1, 1, fade))
	game.ctext(ci, c + Vector2(0, 88 * u), sub, int(13 * u), Color(0.8, 0.86, 1.0, 0.65 * fade))
	if kind == "error":
		game.button(ci, Rect2(c.x - 70 * u, c.y + 104 * u, 140 * u, 34 * u), "Try again", "net_retry", null, true, Color("66bb6a"), int(14 * u))


func server_row(ci: CanvasItem, row: Rect2, g: Dictionary, u: float, fade: float) -> void:
	var hov := row.has_point(game.mouse)
	var playing: bool = g.get("state", "") != "waiting"
	var count := int(g.get("count", 0))
	var mx := int(g.get("max", 6))
	var full := count >= mx
	ci.draw_rect(row, Color(0.08, 0.11, 0.2, 0.9 * fade) if hov else Color(0.05, 0.07, 0.13, 0.8 * fade))
	ci.draw_rect(Rect2(row.position, Vector2(4 * u, row.size.y)), Color("66bb6a") if not playing and not full else Color("78909c"))
	var cw := row.size.x - 20 * u
	var x0 := row.position.x + 10 * u
	var cy := row.get_center().y + 6 * u
	game.text(ci, Vector2(x0 + 6 * u, cy - 7 * u), str(g.get("name", "")), int(17 * u), Color(1, 1, 1, fade))
	game.text(ci, Vector2(x0 + 6 * u, cy + 11 * u), "In a match" if playing else ("Full" if full else "Waiting for players"), int(11 * u), Color(0.75, 0.85, 1.0, 0.55 * fade))
	game.text(ci, Vector2(x0 + cw * 0.33, cy), str(g.get("host_name", "")), int(15 * u), Color(0.9, 0.93, 1.0, 0.85 * fade))
	for k in mx:
		var dc := Vector2(x0 + cw * 0.5 + 6 * u + k * 13 * u, cy - 5 * u)
		Prim.disc(ci, dc, 5 * u, Color(0.4, 0.9, 0.5, fade) if k < count else Color(1, 1, 1, 0.15 * fade))
	game.text(ci, Vector2(x0 + cw * 0.5 + mx * 13 * u + 6 * u, cy), "%d/%d" % [count, mx], int(13 * u), Color(1, 1, 1, 0.7 * fade))
	game.text(ci, Vector2(x0 + cw * 0.66, cy), "%d min" % game.MATCH_LENGTHS[clampi(int(g.get("len", 1)), 0, 2)], int(15 * u), Color(0.9, 0.93, 1.0, 0.85 * fade))
	var di := clampi(int(g.get("diff", 1)), 0, 2)
	game.text(ci, Vector2(x0 + cw * 0.76, cy), game.DIFFS[di] if g.get("bots", true) else "None", int(15 * u), ([Color("66bb6a"), Color("ffb300"), Color("ef5350")][di] if g.get("bots", true) else Color(1, 1, 1, 0.5)) * Color(1, 1, 1, fade))
	game.button(ci, Rect2(row.end.x - 104 * u, row.position.y + 7 * u, 94 * u, row.size.y - 14 * u), "JOIN" if not playing else "PLAYING", "net_join", str(g.get("id", "")), not playing and not full, Color("66bb6a"), int(14 * u))


# =====================================================================
# LOBBY: the game you host or joined
# =====================================================================
func draw_menu_lobby(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var room: Dictionary = game.lobby.room
	if room.is_empty():
		return
	var host: bool = game.lobby.is_host()
	var r := menu_page_panel(ci, size, u, fade, "LOBBY", 1040.0, 600.0)
	var x := r.position.x + 28 * u
	var w := r.size.x - 56 * u
	# ---- game name and settings at the top ----
	var top := Rect2(x, r.position.y + 72 * u, w, 112 * u)
	ci.draw_rect(top, Color(0.03, 0.05, 0.11, 0.85 * fade))
	ci.draw_rect(top, Color(1.0, 0.75, 0.3, 0.35 * fade), false, 1.5 * u)
	if host:
		draw_field(ci, Rect2(top.position.x + 14 * u, top.position.y + 10 * u, 380 * u, 36 * u), "room", str(room.get("name", "")), "Game name", u, fade)
	else:
		game.text(ci, top.position + Vector2(16 * u, 36 * u), str(room.get("name", "")), int(22 * u), Color(1, 1, 1, fade))
	game.text(ci, Vector2(top.position.x + 410 * u, top.position.y + 34 * u), "Hosted by %s" % room.get("host_name", ""), int(14 * u), Color(0.8, 0.86, 1.0, 0.7 * fade))
	game.text(ci, Vector2(top.end.x - 260 * u, top.position.y + 34 * u), "Only the host can change these" if not host else "Click a setting to change it", int(12 * u), Color(1.0, 0.85, 0.4, 0.6 * fade))
	var mx := int(room.get("max", 6))
	var li := clampi(int(room.get("len", 1)), 0, 2)
	var di := clampi(int(room.get("diff", 1)), 0, 2)
	var bots: bool = room.get("bots", true)
	var chips := [["PLAYERS", "%d" % mx, "players", "lb_max", Color("42a5f5")],
		["MATCH LENGTH", "%d minutes" % game.MATCH_LENGTHS[li], "time", "lb_len", Color("ffb300")],
		["EMPTY SEATS", "Bots" if bots else "Stay empty", "bot", "lb_bots", Color("ab47bc")],
		["BOT STRENGTH", game.DIFFS[di], "bot", "lb_diff", [Color("66bb6a"), Color("ffb300"), Color("ef5350")][di]],
		["WIN BY", "Last one standing", "best", "", Color("ef5350")]]
	var cwid := (w - 28 * u) / chips.size()
	for i in chips.size():
		var ch: Array = chips[i]
		var cr := Rect2(top.position.x + 14 * u + i * cwid, top.position.y + 54 * u, cwid - 10 * u, 48 * u)
		var can: bool = host and ch[3] != "" and not (ch[3] == "lb_diff" and not bots)
		var hov := can and cr.has_point(game.mouse)
		ci.draw_rect(cr, Color(0.08, 0.1, 0.18, fade) if not hov else Color(0.14, 0.16, 0.26, fade))
		ci.draw_rect(Rect2(cr.position, Vector2(3 * u, cr.size.y)), Color(ch[4], fade))
		play_icon(ci, ch[2], cr.position + Vector2(20 * u, 24 * u), u * 0.75, Color(ch[4], fade))
		game.text(ci, cr.position + Vector2(38 * u, 19 * u), ch[0], int(11 * u), Color(0.75, 0.82, 1.0, 0.6 * fade))
		game.text(ci, cr.position + Vector2(38 * u, 39 * u), ch[1], int(16 * u), Color(1, 1, 1, (1.0 if ch[3] != "lb_diff" or bots else 0.4) * fade))
		if ch[3] == "lb_max" and host:
			game.button(ci, Rect2(cr.end.x - 62 * u, cr.position.y + 10 * u, 26 * u, 28 * u), "-", "lb_max", -1, mx > maxi(4, int(room.get("count", 1))), Color("5c6bc0"), int(16 * u))
			game.button(ci, Rect2(cr.end.x - 32 * u, cr.position.y + 10 * u, 26 * u, 28 * u), "+", "lb_max", 1, mx < 8, Color("5c6bc0"), int(16 * u))
		elif can:
			Prim.fill(ci, PackedVector2Array([Vector2(cr.end.x - 16 * u, cr.get_center().y - 5 * u), Vector2(cr.end.x - 9 * u, cr.get_center().y), Vector2(cr.end.x - 16 * u, cr.get_center().y + 5 * u)]), Color(1, 1, 1, (0.8 if hov else 0.35) * fade))
			game.ui_buttons.append({"r": cr, "id": ch[3], "arg": null, "on": true})
	# ---- the seats ----
	var players: Array = room.get("players", [])
	var gy := top.end.y + 18 * u
	game.text(ci, Vector2(x, gy + 4 * u), "PLAYERS  %d / %d" % [players.size(), mx], int(13 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
	var sw := (w - 12 * u) * 0.5
	var sh := 58.0 * u
	for i in 8:
		var col := i % 2
		var rowi := i / 2
		var sr := Rect2(x + col * (sw + 12 * u), gy + 14 * u + rowi * (sh + 8 * u), sw, sh)
		if i < players.size():
			lobby_seat(ci, sr, players[i], room, u, fade)
		elif i < mx:
			ci.draw_rect(sr, Color(0.04, 0.05, 0.1, 0.7 * fade))
			for k in int(sr.size.x / (12 * u)):   # dashed outline
				if k % 2 == 0:
					ci.draw_line(Vector2(sr.position.x + k * 12 * u, sr.position.y), Vector2(sr.position.x + k * 12 * u + 12 * u, sr.position.y), Color(1, 1, 1, 0.15 * fade), 1.0)
					ci.draw_line(Vector2(sr.position.x + k * 12 * u, sr.end.y), Vector2(sr.position.x + k * 12 * u + 12 * u, sr.end.y), Color(1, 1, 1, 0.15 * fade), 1.0)
			if bots:
				play_icon(ci, "bot", sr.position + Vector2(32 * u, sh * 0.5), u * 0.9, Color(0.7, 0.75, 0.85, 0.6 * fade))
				game.text(ci, sr.position + Vector2(64 * u, sh * 0.5 + 6 * u), "Bot (%s)  ·  until a player joins" % game.DIFFS[di], int(14 * u), Color(1, 1, 1, 0.45 * fade))
			else:
				var a := 0.3 + 0.2 * sin(game.t * 2.0 + i)
				ci.draw_arc(sr.position + Vector2(32 * u, sh * 0.5), 12 * u, game.t * 2.0, game.t * 2.0 + 4.0, 12, Color(1, 1, 1, a * fade), 2.0 * u)
				game.text(ci, sr.position + Vector2(64 * u, sh * 0.5 + 6 * u), "Open seat  ·  waiting for a player...", int(14 * u), Color(1, 1, 1, 0.4 * fade))
		else:
			ci.draw_rect(sr, Color(0.02, 0.02, 0.05, 0.4 * fade))
			game.text(ci, sr.position + Vector2(20 * u, sh * 0.5 + 5 * u), "Closed", int(13 * u), Color(1, 1, 1, 0.18 * fade))
	# ---- bottom: leave, status, ready / start ----
	var by := r.end.y - 74 * u
	game.button(ci, Rect2(x, by + 8 * u, 150 * u, 46 * u), "LEAVE", "net_leave", null, true, Color("ef5350"), int(17 * u))
	var not_ready := 0
	for p in players:
		if str(p["id"]) != str(room.get("host", "")) and not p["ready"]:
			not_ready += 1
	var msg := ""
	if players.size() == 1:
		msg = "Waiting for players to join. They will see \"%s\" in their game list." % room.get("name", "")
	elif not_ready > 0:
		msg = "Waiting for %d player%s to get ready" % [not_ready, "" if not_ready == 1 else "s"]
	else:
		msg = "Everyone is ready!" + (" Start when you like." if host else " Waiting for the host to start.")
	game.ctext(ci, Vector2(r.get_center().x - 30 * u, by + 36 * u), msg, int(15 * u), Color(1.0, 0.9, 0.6, 0.9 * fade))
	var note: String = game.lobby.error if game.lobby.error_t < 4.0 else ""
	if note != "":
		game.ctext(ci, Vector2(r.get_center().x - 30 * u, by + 58 * u), note, int(13 * u), Color(1.0, 0.6, 0.45, fade))
	if host:
		menu_button(ci, Rect2(r.end.x - 300 * u, by, 272 * u, 60 * u), "START MATCH", "Everyone must be ready", "net_start", false, Color("66bb6a") if not_ready == 0 else Color("78909c"), u, fade)
	else:
		var me_p: Dictionary = game.lobby.me_in_room()
		var rd: bool = me_p.get("ready", false)
		menu_button(ci, Rect2(r.end.x - 300 * u, by, 272 * u, 60 * u), "NOT READY" if rd else "READY", "Click when you're set" if not rd else "Click to wait", "net_ready", false, Color("78909c") if rd else Color("66bb6a"), u, fade)
	if lb_pick_open:
		lobby_planet_picker(ci, r, players, u, fade)


## A box over the lobby where you pick another planet. Planets other players have are taken.
func lobby_planet_picker(ci: CanvasItem, r: Rect2, players: Array, u: float, fade: float) -> void:
	ci.draw_rect(r, Color(0, 0, 0, 0.55 * fade))
	game.ui_buttons.append({"r": Rect2(Vector2.ZERO, Vector2(99999, 99999)), "id": "lb_pick_close", "arg": null, "on": true})
	var box := Rect2(r.get_center() - Vector2(320, 150) * u, Vector2(640, 300) * u)
	ci.draw_rect(Rect2(box.position + Vector2(0, 6 * u), box.size), Color(0, 0, 0, 0.5 * fade))
	ci.draw_rect(box, Color(0.04, 0.06, 0.13, 0.98 * fade))
	ci.draw_rect(box, Color(0.16, 0.71, 0.96, 0.6 * fade), false, 2.0 * u)
	menu_brackets(ci, box.grow(4 * u), u, Color(1.0, 0.75, 0.3, 0.8 * fade))
	game.ui_buttons.append({"r": box, "id": "lb_noop", "arg": null, "on": true})
	game.text(ci, box.position + Vector2(22 * u, 36 * u), "CHANGE YOUR PLANET", int(20 * u), Color(1.0, 0.85, 0.4, fade))
	game.text(ci, box.position + Vector2(22 * u, 56 * u), "Planets other players have are taken.", int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
	game.button(ci, Rect2(box.end.x - 46 * u, box.position.y + 14 * u, 32 * u, 32 * u), "x", "lb_pick_close", null, true, Color("78909c"), int(15 * u))
	var mine: int = int(game.lobby.me_in_room().get("planet", game.my_pick))
	var owner := {}
	for p in players:
		if str(p["id"]) != game.lobby.my_id:
			owner[int(p["planet"])] = str(p.get("name", ""))
	var tw := (box.size.x - 44 * u) / 4.0
	for i in game.NAMES.size():
		var tr := Rect2(box.position.x + 22 * u + (i % 4) * tw, box.position.y + 74 * u + (i / 4) * 104 * u, tw - 10 * u, 96 * u)
		var taken := owner.has(i)
		var sel := i == mine
		var hov := not taken and tr.has_point(game.mouse)
		ci.draw_rect(tr, Color(game.COLORS[i].darkened(0.75), 0.9 * fade) if sel else (Color(0.1, 0.12, 0.2, 0.9 * fade) if hov else Color(0.05, 0.07, 0.13, 0.8 * fade)))
		ci.draw_rect(tr, Color(game.COLORS[i], (1.0 if sel else (0.6 if hov else 0.2)) * fade), false, 2.0 * u if sel else 1.0)
		var ball := tr.position + Vector2(tr.size.x * 0.5, 38 * u - (3 * u if hov else 0.0))
		draw_menu_ball(ci, ball, 24 * u, Color(game.COLORS[i], 0.35) if taken else game.COLORS[i], Vector2(0.7, -0.7))
		game.ctext(ci, tr.position + Vector2(tr.size.x * 0.5, 78 * u), game.NAMES[i], int(14 * u), Color(1, 1, 1, (0.35 if taken else (1.0 if sel else 0.75)) * fade))
		if taken:
			game.draw_padlock(ci, ball, 1.0 * u, Color(0.85, 0.88, 0.95, 0.85 * fade))
			game.ctext(ci, tr.position + Vector2(tr.size.x * 0.5, 92 * u), str(owner[i]), int(11 * u), Color(1.0, 0.7, 0.6, 0.8 * fade))
		elif sel:
			game.ctext(ci, tr.position + Vector2(tr.size.x * 0.5, 92 * u), "you", int(11 * u), Color(0.5, 1.0, 0.6, fade))
		game.ui_buttons.append({"r": tr, "id": "lb_planet", "arg": i, "on": not taken})


func lobby_seat(ci: CanvasItem, sr: Rect2, p: Dictionary, room: Dictionary, u: float, fade: float) -> void:
	var is_me: bool = str(p["id"]) == game.lobby.my_id
	var is_host: bool = str(p["id"]) == str(room.get("host", ""))
	var pl := clampi(int(p.get("planet", 0)), 0, game.NAMES.size() - 1)
	var pc: Color = game.COLORS[pl]
	ci.draw_rect(sr, Color(0.07, 0.09, 0.17, 0.95 * fade))
	ci.draw_rect(Rect2(sr.position, Vector2(4 * u, sr.size.y)), Color(pc, fade))
	if is_me:
		ci.draw_rect(sr, Color(1.0, 0.85, 0.4, 0.6 * fade), false, 1.5 * u)
	var bc := sr.position + Vector2(34 * u, sr.size.y * 0.5)
	Art.glow(ci, bc, 16 * u, Color(pc, 0.3 * fade))
	draw_menu_ball(ci, bc, 17 * u, pc, Vector2(0.7, -0.7), Looks.clean(p.get("look", [])).slice(0, 3))
	game.text(ci, sr.position + Vector2(64 * u, sr.size.y * 0.5 - 2 * u), str(p.get("name", "")) + ("  (you)" if is_me else ""), int(17 * u), Color(1, 1, 1, fade))
	game.text(ci, sr.position + Vector2(64 * u, sr.size.y * 0.5 + 16 * u), game.NAMES[pl], int(12 * u), Color(pc.lightened(0.3), 0.8 * fade))
	var tag_x := sr.end.x - 116 * u
	if is_host:
		# a little crown
		var cc := Vector2(tag_x + 12 * u, sr.get_center().y)
		Prim.fill(ci, PackedVector2Array([cc + Vector2(-10, 6) * u, cc + Vector2(-10, -5) * u, cc + Vector2(-5, 0) * u, cc + Vector2(0, -8) * u, cc + Vector2(5, 0) * u, cc + Vector2(10, -5) * u, cc + Vector2(10, 6) * u]), Color(1.0, 0.8, 0.25, fade))
		game.text(ci, Vector2(tag_x + 28 * u, sr.get_center().y + 5 * u), "HOST", int(14 * u), Color(1.0, 0.85, 0.4, fade))
	elif p.get("ready", false):
		ci.draw_polyline(PackedVector2Array([Vector2(tag_x + 4 * u, sr.get_center().y), Vector2(tag_x + 10 * u, sr.get_center().y + 6 * u), Vector2(tag_x + 22 * u, sr.get_center().y - 7 * u)]), Color(0.4, 1.0, 0.5, fade), 3.0 * u)
		game.text(ci, Vector2(tag_x + 28 * u, sr.get_center().y + 5 * u), "READY", int(14 * u), Color(0.5, 1.0, 0.6, fade))
	else:
		game.text(ci, Vector2(tag_x + 6 * u, sr.get_center().y + 5 * u), "Not ready", int(14 * u), Color(1, 1, 1, 0.45 * fade))
	# you can change your planet without leaving
	if is_me:
		var cb := Rect2(sr.end.x - 250 * u, sr.get_center().y - 15 * u, 122 * u, 30 * u)
		game.button(ci, cb, "Change planet", "lb_pick", null, true, Color("29b6f6"), int(13 * u))
		game.ui_buttons.append({"r": Rect2(bc - Vector2(20, 20) * u, Vector2(40, 40) * u), "id": "lb_pick", "arg": null, "on": true})
	# the host can remove other players
	if game.lobby.is_host() and not is_me:
		game.button(ci, Rect2(sr.end.x - 34 * u, sr.position.y + 6 * u, 26 * u, 26 * u), "x", "net_kick", str(p["id"]), true, Color("ef5350"), int(13 * u))


# =====================================================================
# ACCOUNT: who you are, and what your planet looks like
# =====================================================================
const Looks := preload("res://scripts/drawing/looks.gd")
const ACCT_TABS := ["Planet", "Surface", "Rings", "Moons", "Trails"]
var acct_tab: int = 0
var acct_moon: int = 0            # the moon being changed: 0, 1 or 2
var acct_view: SubViewport = null # your planet, live, with everything around it
var acct_globe: Node2D = null
var acct_extras: Extras = null
var acct_seen: float = -9.0       # when the account page was last drawn


## The live picture of your planet. It only paints while the account page is open.
func acct_picture(px: Vector2, r: float, c: Vector2) -> Texture2D:
	if acct_view == null:
		acct_view = SubViewport.new()
		acct_view.transparent_bg = true
		acct_view.disable_3d = true
		add_child(acct_view)
		acct_globe = make_menu_globe_node(acct_view, Color.WHITE, 3.0, 0.0)
		acct_extras = Extras.new(acct_globe)
	acct_view.size = Vector2i(px).max(Vector2i(8, 8))
	acct_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	acct_seen = game.t
	my_globe_look(acct_globe, acct_extras)
	var sun := Vector2(0.75, -0.66)
	place_menu_globe(acct_globe, c, r, sun, 0.0)
	acct_globe.rotation = game.t * 0.05
	for ch in acct_globe.get_children():
		((ch as Polygon2D).material as ShaderMaterial).set_shader_parameter("light_dir", sun.rotated(-acct_globe.rotation))
	acct_extras.place(c, r, 0.0, sun, game.t)
	return acct_view.get_texture()


func draw_menu_account(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "ACCOUNT", 1120.0, 640.0)
	var pc: Color = game.COLORS[game.my_pick]
	var look: Array = game.my_look
	# ---- left: your planet, live, and who you are ----
	var lc := Rect2(r.position.x + 28 * u, r.position.y + 74 * u, 370 * u, r.size.y - 98 * u)
	ci.draw_rect(lc, Color(0.03, 0.04, 0.09, 0.8 * fade))
	var pv := Rect2(lc.position, Vector2(lc.size.x, 330 * u))
	ci.draw_rect(pv, Color(0.008, 0.012, 0.03, fade))
	for k in 60:   # stars behind it
		var sp := pv.position + Vector2(Looks.hash1(k) * pv.size.x, Looks.hash1(k + 70.0) * pv.size.y)
		var big := Looks.hash1(k + 140.0)
		game.batch_dot(sp, (0.4 + big * big * 1.3) * u, Color(0.85, 0.9, 1.0, (0.25 + 0.55 * absf(sin(game.t * (0.4 + big) + k))) * fade), 6)
	game.batch_flush(ci)
	ci.draw_texture_rect(acct_picture(pv.size, 78 * u, pv.size * Vector2(0.5, 0.47)), pv, false, Color(1, 1, 1, fade))
	# your ship flies past below it, with your trail
	var fx := pv.position + Vector2(pv.size.x * (0.62 + 0.12 * sin(game.t * 0.7)), pv.size.y - 34 * u + sin(game.t * 1.7) * 5 * u)
	Art.draw_ship(ci, Transform2D(-0.04 + 0.05 * cos(game.t * 1.7), Vector2(1.5, 1.5) * u, 0.0, fx), "miner", pc, game.t, 1.0, 2, pc.lerp(Color("aed581"), 0.4), true, 1.0, Color("ffd54f"), [look[Looks.TRAIL], look[Looks.TRAIL_COL]])
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	ci.draw_rect(pv, Color(pc, 0.4 * fade), false, 1.5 * u)
	menu_brackets(ci, pv, u, Color(pc.lightened(0.2), 0.8 * fade))
	game.text(ci, pv.position + Vector2(14 * u, 30 * u), game.NAMES[game.my_pick], int(22 * u), Color(pc.lightened(0.3), fade))
	game.text(ci, pv.position + Vector2(14 * u, 47 * u), Looks.SURFACES[look[Looks.SURFACE]]["name"] + " surface", int(12 * u), Color(1, 1, 1, 0.55 * fade))
	var fy := pv.end.y + 26 * u
	var lx := lc.position.x + 18 * u
	game.text(ci, Vector2(lx, fy), "Player name", int(13 * u), Color(0.7, 0.8, 1.0, 0.7 * fade))
	draw_field(ci, Rect2(lx, fy + 8 * u, lc.size.x - 36 * u, 40 * u), "name", game.acct_name, "Your name", u, fade)
	var stats: Dictionary = game.ranked_stats()
	account_link(ci, Rect2(lx, fy + 56 * u, lc.size.x - 36 * u, 46 * u), "m_leaders", "Leaderboard", "%d score points" % game.Score.points(stats), Color("ff8a65"), u, fade)
	account_link(ci, Rect2(lx, fy + 108 * u, lc.size.x - 36 * u, 46 * u), "m_awards", "Achievements", "%d of %d" % [game.awards.have.size(), game.awards.LIST.size()], Color("ffd54f"), u, fade)
	game.text(ci, Vector2(lx, fy + 172 * u), "Player ID  #%s   ·   playing since %s" % [game.acct_id, game.acct_since], int(12 * u), Color(1, 1, 1, 0.5 * fade))
	# ---- right: tabs with everything you can change ----
	var rx := lc.end.x + 24 * u
	var rw := r.end.x - 28 * u - rx
	var y := lc.position.y
	var tw := rw / ACCT_TABS.size()
	for i in ACCT_TABS.size():
		var tr := Rect2(rx + i * tw, y, tw - 6 * u, 36 * u)
		var on := i == acct_tab
		var th := tr.has_point(game.mouse)
		ci.draw_rect(tr, Color(pc.darkened(0.55), 0.95 * fade) if on else Color(0.1, 0.13, 0.22, (0.95 if th else 0.75) * fade))
		ci.draw_rect(Rect2(tr.position.x, tr.end.y - 3 * u, tr.size.x, 3 * u), Color(pc.lightened(0.2), (1.0 if on else 0.25) * fade))
		game.ctext(ci, tr.get_center() + Vector2(0, 5 * u), ACCT_TABS[i], int(15 * u), Color(1, 1, 1, (1.0 if on else 0.65) * fade))
		game.ui_buttons.append({"r": tr, "id": "ac_tab", "arg": i, "on": true})
	var area := Rect2(rx, y + 50 * u, rw, lc.end.y - y - 50 * u)
	mn_locks.clear()
	match ACCT_TABS[acct_tab]:
		"Planet":
			acct_planets(ci, area, u, fade)
		"Surface":
			acct_surfaces(ci, area, u, fade)
		"Rings":
			acct_rings(ci, area, u, fade)
		"Moons":
			acct_moons(ci, area, u, fade)
		"Trails":
			acct_trails(ci, area, u, fade)
	draw_locks(ci, size, u, fade)


## A button on the Account page that opens another page.
func account_link(ci: CanvasItem, r: Rect2, id: String, label: String, sub: String, col: Color, u: float, fade: float) -> void:
	var hov := r.has_point(game.mouse)
	ci.draw_rect(r, Color(col.darkened(0.72), 0.95 * fade) if hov else Color(col.darkened(0.85), 0.9 * fade))
	ci.draw_rect(r, Color(col, (0.95 if hov else 0.5) * fade), false, 1.5 * u)
	menu_icon(ci, id, Vector2(r.position.x + 28 * u, r.get_center().y), u, Color(col.lightened(0.2), fade), hov)
	game.text(ci, Vector2(r.position.x + 54 * u, r.get_center().y + 6 * u), label, int(17 * u), Color(1, 1, 1, fade))
	game.text(ci, Vector2(r.end.x - 160 * u, r.get_center().y + 5 * u), sub, int(13 * u), Color(col.lightened(0.3), 0.9 * fade), HORIZONTAL_ALIGNMENT_RIGHT, 130 * u)
	game.text(ci, Vector2(r.end.x - 20 * u, r.get_center().y + 5 * u), ">", int(14 * u), Color(1, 1, 1, (1.0 if hov else 0.6) * fade))
	game.ui_buttons.append({"r": r, "id": id, "arg": null, "on": true})


## [box, the achievement it needs, is it a big tile] of everything on the open Account tab that is still locked
var mn_locks: Array = []


## Padlocks over what you have not unlocked, and how to get it when you point at one.
func draw_locks(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var over := ""
	for l in mn_locks:
		var r: Rect2 = l[0]
		if l[2]:
			ci.draw_rect(r, Color(0.01, 0.015, 0.04, 0.62 * fade))
			padlock(ci, Vector2(r.end.x - 17 * u, r.position.y + 18 * u), u, Color(1.0, 0.85, 0.45, 0.9 * fade))
		else:
			Prim.disc(ci, r.get_center(), 18 * u, Color(0.01, 0.015, 0.04, 0.6 * fade))
			padlock(ci, r.get_center(), 0.8 * u, Color(1.0, 0.85, 0.45, 0.9 * fade))
		if r.has_point(game.mouse):
			over = l[1]
	if over == "":
		return
	var t: Array = game.awards.lock_text(over)
	var w := 24 * u + maxf(game.font.get_string_size(t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x, game.font.get_string_size(t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u)).x)
	var b := Rect2(game.mouse + Vector2(16, 14) * u, Vector2(w, 54 * u))
	b.position = b.position.min(size - b.size - Vector2(8, 8))
	ci.draw_rect(b, Color(0.03, 0.045, 0.1, 0.98))
	ci.draw_rect(b, Color(1.0, 0.8, 0.35, 0.9), false, 1.5 * u)
	game.text(ci, b.position + Vector2(12, 22) * u, t[0], int(15 * u), Color(1.0, 0.86, 0.45))
	game.text(ci, b.position + Vector2(12, 42) * u, t[1], int(13 * u), Color(1, 1, 1, 0.9))


func padlock(ci: CanvasItem, c: Vector2, u: float, col: Color) -> void:
	ci.draw_arc(c + Vector2(0, -3) * u, 5.0 * u, PI, TAU, 12, col, 2.4 * u, true)
	ci.draw_rect(Rect2(c + Vector2(-7.5, -3) * u, Vector2(15, 11) * u), col)
	ci.draw_rect(Rect2(c + Vector2(-1, 0) * u, Vector2(2, 5) * u), Color(0.1, 0.08, 0.02, col.a))


## A picture of something an achievement unlocks (see Looks for the parts).
func reward_pic(ci: CanvasItem, c: Vector2, r: float, part: int, n: int, fade: float) -> void:
	var pc: Color = game.COLORS[game.my_pick]
	match part:
		Looks.SURFACE:
			draw_menu_ball(ci, c, r, pc, Vector2(0.7, -0.7), [n, 0, 0])
		Looks.RING:
			draw_menu_ball(ci, c, r * 0.6, pc, Vector2(0.7, -0.7), [0, n, 0])
		Looks.RING_COL:
			draw_menu_ball(ci, c, r * 0.6, pc, Vector2(0.7, -0.7), [0, 2, n])
		Looks.MOON:
			moon_ball(ci, c, r * 0.85, n, fade)
		_:
			var trail := [n, 0] if part == Looks.TRAIL else [0, n]
			Art.draw_ship(ci, Transform2D(0.0, Vector2(r, r) / 42.0, 0.0, c + Vector2(r * 0.75, 0)), "scout", pc, game.t, 1.0, 0, pc.lerp(Color("aed581"), 0.4), true, 1.0, Color.GRAY, trail)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# =====================================================================
# ACHIEVEMENTS
# =====================================================================
var award_tab: int = 0


func draw_menu_awards(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "ACHIEVEMENTS", 1120.0, 660.0)
	var aw = game.awards
	var gold := Color(1.0, 0.82, 0.38)
	var total: int = aw.LIST.size()
	var bar := Rect2(r.position.x + 330 * u, r.position.y + 32 * u, 330 * u, 12 * u)
	ci.draw_rect(bar, Color(1, 1, 1, 0.1 * fade))
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * aw.have.size() / total, bar.size.y)), Color(gold, fade))
	game.text(ci, Vector2(bar.end.x + 14 * u, bar.end.y + 1 * u), "%d of %d" % [aw.have.size(), total], int(16 * u), Color(gold, fade))
	var x := r.position.x + 28 * u
	var w := r.size.x - 56 * u
	var tw: float = w / aw.GROUPS.size()
	for i in aw.GROUPS.size():
		var tr := Rect2(x + i * tw, r.position.y + 72 * u, tw - 6 * u, 34 * u)
		var on: bool = i == award_tab
		var got: int = aw.LIST.filter(func(a): return a[1] == i and aw.have.has(a[0])).size()
		var all: int = aw.LIST.filter(func(a): return a[1] == i).size()
		ci.draw_rect(tr, Color(0.2, 0.15, 0.04, 0.95 * fade) if on else Color(0.1, 0.13, 0.22, (0.95 if tr.has_point(game.mouse) else 0.75) * fade))
		ci.draw_rect(Rect2(tr.position.x, tr.end.y - 3 * u, tr.size.x, 3 * u), Color(gold, (1.0 if on else 0.25) * fade))
		game.ctext(ci, tr.get_center() + Vector2(0, 5 * u), "%s   %d/%d" % [aw.GROUPS[i], got, all], int(15 * u), Color(1, 1, 1, (1.0 if on else 0.65) * fade))
		game.ui_buttons.append({"r": tr, "id": "aw_tab", "arg": i, "on": true})
	var list: Array = aw.LIST.filter(func(a): return a[1] == award_tab)
	for i in list.size():
		award_card(ci, Rect2(x + (i % 3) * w / 3.0, r.position.y + (116 + (i / 3) * 74) * u, w / 3.0 - 8 * u, 67 * u), list[i], u, fade)
	if award_tab >= aw.FIRST_HIDDEN:
		game.text(ci, Vector2(x, r.end.y - 24 * u), ["These happen when you play in unusual ways.", "These are for things nobody does for any reason at all."][award_tab - aw.FIRST_HIDDEN], int(14 * u), Color(0.8, 0.86, 1.0, 0.7 * fade))


func award_card(ci: CanvasItem, c: Rect2, a: Array, u: float, fade: float) -> void:
	var aw = game.awards
	var got: bool = aw.have.has(a[0])
	var gold := Color(1.0, 0.82, 0.38)
	ci.draw_rect(c, Color(0.13, 0.1, 0.03, 0.95 * fade) if got else Color(0.03, 0.04, 0.085, 0.92 * fade))
	ci.draw_rect(c, Color(gold, 0.75 * fade) if got else Color(0.5, 0.6, 0.9, 0.2 * fade), false, 1.0)
	var pc := c.position + Vector2(34 * u, c.size.y * 0.5)
	if aw.hidden(a):
		game.ctext(ci, pc + Vector2(0, 11 * u), "?", int(32 * u), Color(1, 1, 1, 0.35 * fade))
		game.text(ci, c.position + Vector2(68, 28) * u, "???", int(16 * u), Color(1, 1, 1, 0.6 * fade))
		game.text(ci, c.position + Vector2(68, 48) * u, "Find out how to get this one", int(12 * u), Color(1, 1, 1, 0.4 * fade))
		return
	reward_pic(ci, pc, 23 * u, a[4], a[5], fade)
	if not got:
		ci.draw_rect(Rect2(c.position + Vector2(1, 1), Vector2(66 * u, c.size.y - 2)), Color(0.02, 0.03, 0.07, 0.55 * fade))
		padlock(ci, c.position + Vector2(56, 54) * u, 0.8 * u, Color(1, 1, 1, 0.6 * fade))
	var tx := c.position.x + 72 * u
	game.text(ci, Vector2(tx, c.position.y + 19 * u), a[2], int(15 * u), Color(gold, fade) if got else Color(1, 1, 1, 0.9 * fade))
	game.text(ci, Vector2(tx, c.position.y + 36 * u), a[3], int(12 * u), Color(1, 1, 1, 0.75 * fade))
	game.text(ci, Vector2(tx, c.position.y + 55 * u), aw.reward_name(a), int(12 * u), Color(0.6, 1.0, 0.7, (1.0 if got else 0.7) * fade))
	if got:
		ci.draw_polyline(PackedVector2Array([c.end - Vector2(24, 17) * u, c.end - Vector2(18, 11) * u, c.end - Vector2(9, 22) * u]), Color(0.5, 1.0, 0.6, fade), 2.5 * u)
	elif int(a[6]) > 1:
		var now := mini(aw.value(a[7]), a[6])
		var b := Rect2(c.end.x - 104 * u, c.end.y - 18 * u, 48 * u, 6 * u)
		ci.draw_rect(b, Color(1, 1, 1, 0.12 * fade))
		ci.draw_rect(Rect2(b.position, Vector2(b.size.x * now / float(a[6]), b.size.y)), Color(gold, 0.9 * fade))
		game.text(ci, Vector2(b.end.x + 6 * u, b.end.y + 2 * u), "%d/%d" % [now, a[6]], int(11 * u), Color(1, 1, 1, 0.7 * fade))


func pages_toast(ci: CanvasItem, size: Vector2, u: float) -> void:
	draw_award_toast(ci, size.x - 196 * u, size.y - 84 * u, u)


## The pop-up when you get an achievement, in the menu and in a match. mid: where its middle is.
func draw_award_toast(ci: CanvasItem, mid: float, top: float, u: float) -> void:
	var aw = game.awards
	if aw.toasts.is_empty():
		return
	var t: Array = aw.toasts[0]
	var k := smoothstep(0.0, 0.35, aw.toast_t) * (1.0 - smoothstep(aw.SHOW - 0.4, aw.SHOW, aw.toast_t))
	var r := Rect2(mid - 180 * u, top - (1.0 - k) * 20 * u, 360 * u, 68 * u)
	ci.draw_rect(Rect2(r.position + Vector2(3, 5) * u, r.size), Color(0, 0, 0, 0.5 * k))
	ci.draw_rect(r, Color(0.1, 0.075, 0.02, 0.97 * k))
	ci.draw_rect(r, Color(1.0, 0.82, 0.38, k), false, 2.0 * u)
	if k > 0.5:
		reward_pic(ci, r.position + Vector2(38, 34) * u, 23 * u, t[2], t[3], k)
	game.text(ci, r.position + Vector2(80, 19) * u, "ACHIEVEMENT UNLOCKED", int(11 * u), Color(1.0, 0.82, 0.38, k))
	game.text(ci, r.position + Vector2(80, 40) * u, t[0], int(18 * u), Color(1, 1, 1, k))
	game.text(ci, r.position + Vector2(80, 58) * u, t[1], int(13 * u), Color(0.6, 1.0, 0.7, k))


## A box in a grid that you can pick. Returns where its picture goes (the middle of the free space).
func look_tile(ci: CanvasItem, area: Rect2, i: int, cols: int, th: float, label: String, sel: bool, acc: Color, id: String, arg, u: float, fade: float) -> Vector2:
	var tw := area.size.x / cols
	var tr := Rect2(area.position.x + (i % cols) * tw, area.position.y + (i / cols) * th, tw - 10 * u, th - 10 * u)
	var hov := tr.has_point(game.mouse)
	ci.draw_rect(Rect2(tr.position + Vector2(2, 3) * u, tr.size), Color(0, 0, 0, 0.35 * fade))
	ci.draw_rect(tr, Color(acc.darkened(0.78), 0.95 * fade) if sel else (Color(0.08, 0.1, 0.18, 0.95 * fade) if hov else Color(0.025, 0.035, 0.075, 0.9 * fade)))
	ci.draw_rect(tr, Color(acc, (1.0 if sel else (0.65 if hov else 0.2)) * fade), false, 2.0 * u if sel else 1.0)
	game.ctext(ci, Vector2(tr.get_center().x, tr.end.y - 9 * u), label, int(13 * u), Color(1, 1, 1, (1.0 if sel or hov else 0.7) * fade))
	if sel:
		ci.draw_polyline(PackedVector2Array([tr.position + Vector2(8, 13) * u, tr.position + Vector2(13, 18) * u, tr.position + Vector2(22, 8) * u]), Color(0.5, 1.0, 0.6, fade), 2.5 * u)
	var lock: String = game.awards.locked_by(int(arg[0]), int(arg[1])) if id == "ac_set" else ""
	if lock != "":
		mn_locks.append([tr, lock, true])
	game.ui_buttons.append({"r": tr, "id": id, "arg": arg, "on": lock == ""})
	return Vector2(tr.get_center().x, tr.position.y + (tr.size.y - 24 * u) * 0.5 + 3 * u)


## A row of round color buttons.
func color_row(ci: CanvasItem, area: Rect2, y: float, title: String, list: Array, which: int, u: float, fade: float) -> void:
	var cur := int(game.my_look[which])
	game.text(ci, Vector2(area.position.x, y), title, int(13 * u), Color(0.7, 0.8, 1.0, 0.7 * fade))
	game.text(ci, Vector2(area.position.x + 90 * u, y), list[cur][0], int(13 * u), Color(1, 1, 1, 0.9 * fade))
	var gap := area.size.x / list.size()
	for i in list.size():
		var c := Vector2(area.position.x + (i + 0.5) * gap, y + 32 * u)
		var hit := Rect2(c - Vector2(gap * 0.5, 22 * u), Vector2(gap, 44 * u))
		var rad := (17.0 if hit.has_point(game.mouse) or i == cur else 14.5) * u
		if list[i][0] == "Rainbow":
			for k in 24:
				Prim.fill(ci, PackedVector2Array([c, c + Vector2.from_angle(k * TAU / 24.0) * rad, c + Vector2.from_angle((k + 1) * TAU / 24.0) * rad]), Color.from_hsv(k / 24.0, 0.75, 1.0, fade))
		elif list[i][0] == "Classic":   # the usual orange and blue
			Prim.disc(ci, c, rad, Color("ff8a2a") * Color(1, 1, 1, fade))
			Prim.fill(ci, PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad * 0.7, -rad * 0.7), c + Vector2(rad, 0), c + Vector2(rad * 0.7, rad * 0.7), c + Vector2(0, rad)]), Color(0.25, 0.65, 1.0, fade))
		else:
			Prim.disc(ci, c, rad, Color(list[i][1], fade))
		Prim.disc(ci, c + Vector2(-0.3, -0.35) * rad, rad * 0.28, Color(1, 1, 1, 0.35 * fade))
		if i == cur:
			ci.draw_arc(c, rad + 4 * u, 0, TAU, 32, Color(1, 1, 1, 0.95 * fade), 2.0 * u, true)
		var lock: String = game.awards.locked_by(which, i)
		if lock != "":
			mn_locks.append([hit, lock, false])
		game.ui_buttons.append({"r": hit, "id": "ac_set", "arg": [which, i], "on": lock == ""})


func acct_planets(ci: CanvasItem, area: Rect2, u: float, fade: float) -> void:
	game.text(ci, area.position + Vector2(0, 12 * u), "Your planet gives you your name and color in a match.", int(13 * u), Color(0.8, 0.86, 1.0, 0.7 * fade))
	var g := Rect2(area.position + Vector2(0, 26 * u), area.size - Vector2(0, 26 * u))
	for i in game.NAMES.size():
		var c := look_tile(ci, g, i, 4, 200 * u, game.NAMES[i], i == game.my_pick, game.COLORS[i], "m_pick", i, u, fade)
		draw_menu_ball(ci, c, 52 * u, game.COLORS[i], Vector2(0.7, -0.7))


func acct_surfaces(ci: CanvasItem, area: Rect2, u: float, fade: float) -> void:
	game.text(ci, area.position + Vector2(0, 12 * u), "The glow around your planet always keeps your color, so friends can still spot you.", int(13 * u), Color(0.8, 0.86, 1.0, 0.7 * fade))
	var g := Rect2(area.position + Vector2(0, 26 * u), area.size - Vector2(0, 26 * u))
	var pc: Color = game.COLORS[game.my_pick]
	for i in Looks.SURFACES.size():
		var c := look_tile(ci, g, i, 4, 116 * u, Looks.SURFACES[i]["name"], i == int(game.my_look[Looks.SURFACE]), pc, "ac_set", [Looks.SURFACE, i], u, fade)
		draw_menu_ball(ci, c, 32 * u, pc, Vector2(0.7, -0.7), [i, 0, 0])


func acct_rings(ci: CanvasItem, area: Rect2, u: float, fade: float) -> void:
	var look: Array = game.my_look
	var pc: Color = game.COLORS[game.my_pick]
	for i in Looks.RINGS.size():
		var c := look_tile(ci, area, i, 4, 190 * u, Looks.RINGS[i], i == int(look[Looks.RING]), pc, "ac_set", [Looks.RING, i], u, fade)
		draw_menu_ball(ci, c, 30 * u, pc, Vector2(0.7, -0.7), [look[Looks.SURFACE], i, look[Looks.RING_COL]])
	color_row(ci, area, area.position.y + 412 * u, "Ring color", Looks.RING_COLS, Looks.RING_COL, u, fade)


func acct_moons(ci: CanvasItem, area: Rect2, u: float, fade: float) -> void:
	var look: Array = game.my_look
	var pc: Color = game.COLORS[game.my_pick]
	# which of the three moons you are changing
	for i in 3:
		var kind := int(look[Looks.MOON + i * 2])
		var c := look_tile(ci, area, i, 3, 118 * u, "Moon %d:  %s" % [i + 1, Looks.MOONS[kind]["name"]], i == acct_moon, Color(1.0, 0.8, 0.3), "ac_moon", i, u, fade)
		moon_ball(ci, c, 26 * u, kind, fade)
	var g := Rect2(area.position + Vector2(0, 148 * u), area.size - Vector2(0, 148 * u))
	game.text(ci, g.position + Vector2(0, -10 * u), "What moon %d looks like" % (acct_moon + 1), int(13 * u), Color(0.7, 0.8, 1.0, 0.7 * fade))
	var at := Looks.MOON + acct_moon * 2
	for i in Looks.MOONS.size():
		var c := look_tile(ci, g, i, 6, 122 * u, Looks.MOONS[i]["name"], i == int(look[at]), pc, "ac_set", [at, i], u, fade)
		moon_ball(ci, c, 30 * u, i, fade)
	var y := g.position.y + 256 * u
	game.text(ci, Vector2(area.position.x, y + 25 * u), "Size", int(13 * u), Color(0.7, 0.8, 1.0, 0.7 * fade))
	for i in Looks.MOON_SIZES.size():
		var on := i == int(look[at + 1])
		game.button(ci, Rect2(area.position.x + (90 + i * 130) * u, y + 2 * u, 120 * u, 36 * u), Looks.MOON_SIZES[i][0], "ac_set", [at + 1, i], int(look[at]) > 0, pc if on else Color("37474f"), int(14 * u))


func acct_trails(ci: CanvasItem, area: Rect2, u: float, fade: float) -> void:
	var look: Array = game.my_look
	var pc: Color = game.COLORS[game.my_pick]
	game.text(ci, area.position + Vector2(0, 12 * u), "For your ships, and for the engines that move and boost your planet.", int(13 * u), Color(0.8, 0.86, 1.0, 0.7 * fade))
	var g := Rect2(area.position + Vector2(0, 26 * u), area.size - Vector2(0, 26 * u))
	for i in Looks.TRAILS.size():
		var c := look_tile(ci, g, i, 3, 124 * u, Looks.TRAILS[i], i == int(look[Looks.TRAIL]), pc, "ac_set", [Looks.TRAIL, i], u, fade)
		var ship := c + Vector2(48, sin(game.t * 2.0 + i) * 3.0) * u
		Art.draw_ship(ci, Transform2D(0.0, Vector2(1.5, 1.5) * u, 0.0, ship), "miner" if i % 2 == 0 else "scout", pc, game.t + i, 1.0, 0, pc.lerp(Color("aed581"), 0.4), true, 1.0, Color.GRAY, [i, look[Looks.TRAIL_COL]])
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	color_row(ci, area, area.position.y + 420 * u, "Trail color", Looks.TRAIL_COLS, Looks.TRAIL_COL, u, fade)


## A picture of one kind of moon (kind 0 is no moon).
func moon_ball(ci: CanvasItem, c: Vector2, r: float, kind: int, fade: float) -> void:
	if kind == 0:
		ci.draw_arc(c, r * 0.8, 0, TAU, 32, Color(1, 1, 1, 0.3 * fade), 2.0, true)
		ci.draw_line(c + Vector2(-0.56, 0.56) * r, c + Vector2(0.56, -0.56) * r, Color(1, 1, 1, 0.3 * fade), 2.0, true)
		return
	var tex: Texture2D = pics.pic("moon%d" % kind, 1.05, r, func(holder: Node2D) -> void:
		var pl := Polygon2D.new()
		pl.polygon = Extras.square(1.0)
		pl.material = Extras.moon_material(kind, 1.0)
		(pl.material as ShaderMaterial).set_shader_parameter("light_dir", Vector2(0.7, -0.7))
		holder.add_child(pl))
	if tex != null:
		ci.draw_texture_rect(tex, Rect2(c - Vector2(r, r) * 1.05, Vector2(r, r) * 2.1), false, Color(1, 1, 1, fade))


# =====================================================================
# LEADERBOARD: the ten players with the most score points
# =====================================================================
const LEADER_COLS := [["#", 0.0], ["PLAYER", 0.07], ["SCORE", 0.42], ["WINS", 0.56], ["MATCHES", 0.65], ["PLANETS", 0.77], ["SATELLITES", 0.88]]


func draw_menu_leaders(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "LEADERBOARD", 1040.0, 640.0)
	var x := r.position.x + 28 * u
	var w := r.size.x - 56 * u
	var lr := Rect2(x, r.position.y + 74 * u, w, 446 * u)
	ci.draw_rect(lr, Color(0.02, 0.03, 0.07, 0.6 * fade))
	ci.draw_rect(lr, Color(1.0, 0.8, 0.3, 0.2 * fade), false, 1.0)
	for c in LEADER_COLS:
		game.text(ci, Vector2(x + 16 * u + (w - 32 * u) * float(c[1]), lr.position.y + 21 * u), c[0], int(12 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
	var lobby = game.lobby
	if lobby.leaders.is_empty():
		if lobby.status == "error":
			server_empty(ci, lr, u, fade, "Can't reach the game server", lobby.error, "error")
		elif lobby.online() and lobby.leaders_in:
			server_empty(ci, lr, u, fade, "Nobody is on the board yet", "Finish an online match with another player and you are the first!", "online")
		else:
			server_empty(ci, lr, u, fade, "Loading the leaderboard...", "The first visit can take a moment while the server wakes up.", "wait")
	for i in mini(10, lobby.leaders.size()):
		leader_row(ci, Rect2(x + 6 * u, lr.position.y + 30 * u + i * 41 * u, w - 12 * u, 38 * u), lobby.leaders[i], i, u, fade)
	# you, and how the points are counted
	var yb := Rect2(x, lr.end.y + 8 * u, 330 * u, 74 * u)
	ci.draw_rect(yb, Color(0.1, 0.08, 0.03, 0.9 * fade))
	ci.draw_rect(yb, Color(1.0, 0.8, 0.3, 0.5 * fade), false, 1.5 * u)
	draw_menu_ball(ci, yb.position + Vector2(40 * u, 37 * u), 19 * u, game.COLORS[game.my_pick], Vector2(0.7, -0.7), game.my_look.slice(0, 3))
	game.text(ci, yb.position + Vector2(82 * u, 32 * u), game.acct_name, int(17 * u), Color(1, 1, 1, fade))
	var place := "Place %d of %d" % [lobby.my_rank, lobby.leaders_total] if lobby.my_rank > 0 else ("Not on the board yet" if int(game.records["r_played"]) == 0 else "")
	game.text(ci, yb.position + Vector2(82 * u, 54 * u), "%d points%s" % [game.Score.points(game.ranked_stats()), ("   ·   " + place) if place != "" else ""], int(13 * u), Color(1.0, 0.88, 0.45, fade))
	var hx := yb.end.x + 20 * u
	game.text(ci, Vector2(hx, yb.position.y + 18 * u), "HOW SCORE POINTS WORK", int(12 * u), Color(0.7, 0.8, 1.0, 0.7 * fade))
	game.text(ci, Vector2(hx + 190 * u, yb.position.y + 18 * u), "Only online matches with at least one other player count, not just bots.", int(12 * u), Color(1.0, 0.85, 0.45, 0.9 * fade))
	for i in game.Score.PARTS.size():
		var p: Array = game.Score.PARTS[i]
		var px := hx + (i % 3) * 212 * u
		var py := yb.position.y + (40 + (i / 3) * 22) * u
		var worth := "+%d" % int(p[2])
		game.text(ci, Vector2(px, py), worth, int(13 * u), Color(0.6, 1.0, 0.7, fade))
		game.text(ci, Vector2(px + 42 * u, py), str(p[1]), int(13 * u), Color(1, 1, 1, 0.75 * fade))


func leader_row(ci: CanvasItem, row: Rect2, e: Dictionary, i: int, u: float, fade: float) -> void:
	var medal: Color = [Color("ffd54f"), Color("cfd8dc"), Color("d99a5b")][i] if i < 3 else Color(0.5, 0.6, 0.8)
	var mine: bool = bool(e.get("you", false))
	ci.draw_rect(row, Color(1.0, 0.8, 0.3, 0.16 * fade) if mine else Color(medal, (0.1 if i < 3 else 0.05) * fade))
	ci.draw_rect(Rect2(row.position, Vector2(3 * u, row.size.y)), Color(medal, (1.0 if i < 3 else 0.4) * fade))
	var x := row.position.x + 10 * u
	var w := row.size.x - 20 * u
	var cy := row.get_center().y
	if i < 3:
		Prim.disc(ci, Vector2(x + 12 * u, cy), 13 * u, Color(medal.darkened(0.35), fade))
		Prim.disc(ci, Vector2(x + 12 * u, cy), 10.5 * u, Color(medal, fade))
		game.ctext(ci, Vector2(x + 12 * u, cy + 5 * u), str(i + 1), int(14 * u), Color(1, 1, 1, fade))
	else:
		game.ctext(ci, Vector2(x + 12 * u, cy + 5 * u), str(i + 1), int(15 * u), Color(1, 1, 1, 0.7 * fade))
	var pl := clampi(int(e.get("planet", 0)), 0, game.NAMES.size() - 1)
	draw_menu_ball(ci, Vector2(x + w * 0.07 + 16 * u, cy), 11.5 * u, game.COLORS[pl], Vector2(0.7, -0.7), Looks.clean(e.get("look", [])).slice(0, 3))
	game.text(ci, Vector2(x + w * 0.07 + 48 * u, cy + 6 * u), str(e.get("name", "")) + ("  (you)" if mine else ""), int(16 * u), Color(1, 1, 1, fade))
	game.text(ci, Vector2(x + w * 0.42, cy + 7 * u), str(int(e.get("score", 0))), int(19 * u), Color(1.0, 0.88, 0.45, fade))
	var vals := [["wins", 0.56], ["played", 0.65], ["kills", 0.77], ["sats", 0.88]]
	for v in vals:
		game.text(ci, Vector2(x + w * float(v[1]), cy + 5 * u), str(int(e.get(v[0], 0))), int(14 * u), Color(1, 1, 1, 0.8 * fade))


# =====================================================================
# Every frame: connect when needed, follow the lobby
# =====================================================================


func draw_menu_extra(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	match menu_page:
		"servers":
			draw_menu_servers(ci, size, u, fade)
		"lobby":
			draw_menu_lobby(ci, size, u, fade)
		"account":
			draw_menu_account(ci, size, u, fade)
		"leaders":
			draw_menu_leaders(ci, size, u, fade)
		"awards":
			draw_menu_awards(ci, size, u, fade)
		"settings":
			draw_menu_settings(ci, size, u, fade)
		_:
			draw_menu_main(ci, size, u, fade)


func open_page(page: String) -> void:
	if mn_edit != "":
		edit_commit()
	menu_page = page
	lb_pick_open = false
	menu_t = game.t


## A circular "redo" arrow: most of a circle with an arrow head at its end.
func reset_icon(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var a0 := -PI * 0.35
	var a1 := a0 + PI * 1.6
	ci.draw_arc(c, r, a0, a1, 24, col, maxf(2.0, r * 0.24), true)
	var tip := c + Vector2.from_angle(a1) * r
	var tang := Vector2.from_angle(a1 + PI * 0.5)
	var nrm := Vector2.from_angle(a1)
	Prim.fill(ci, PackedVector2Array([tip + tang * r * 0.55, tip + nrm * r * 0.5 - tang * r * 0.15, tip - nrm * r * 0.5 - tang * r * 0.15]), col)
