extends "res://scripts/drawing/draw_menu.gd"
## The online menu pages: the server list (what PLAY opens), the lobby of a game you host or join,
## your account, and the settings (sorted into tabs, with sound and the tutorial).
## The lobby server is server/lobby_server.gd, and scripts/net/lobby_client.gd talks to it.

const LobbyClient := preload("res://scripts/net/lobby_client.gd")
var lobby = LobbyClient.new()
var sound: Node = null            # scripts/audio/sound.gd, made in main.gd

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
	ci.draw_circle(Vector2(kx, sw.get_center().y + 2 * u), rad, Color(0, 0, 0, 0.35 * fade))
	ci.draw_circle(Vector2(kx, sw.get_center().y), rad, Color(0.92, 0.94, 0.97, fade))
	ci.draw_circle(Vector2(kx - 3 * u, sw.get_center().y - 3 * u), rad * 0.4, Color(1, 1, 1, fade))
	var lx := sw.position.x + 11 * u if on else sw.end.x - 33 * u
	text(ci, Vector2(lx, sw.get_center().y + 5 * u), "ON" if on else "OFF", int(11 * u), Color(1, 1, 1, 0.9 * fade))


## A volume slider. Click or drag along it.
func draw_slider(ci: CanvasItem, r: Rect2, key: String, v: float, acc: Color, u: float, fade: float) -> void:
	mn_slider_r[key] = r
	var hov := r.grow(8 * u).has_point(mouse) or mn_slider == key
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
		ci.draw_circle(kc, 15 * u, Color(acc, 0.25 * fade))
	ci.draw_circle(kc + Vector2(0, 2) * u, 10 * u, Color(0, 0, 0, 0.4 * fade))
	ci.draw_circle(kc, 10 * u, Color(0.93, 0.95, 0.98, fade))
	ci.draw_circle(kc, 4 * u, Color(acc, fade))
	ui_buttons.append({"r": r.grow_individual(10 * u, 12 * u, 10 * u, 12 * u), "id": "slider", "arg": key, "on": true})


## Moves a slider to where the mouse is.
func slide_to(key: String, mx: float) -> void:
	var r: Rect2 = mn_slider_r.get(key, Rect2())
	if r.size.x <= 0.0:
		return
	var v := clampf((mx - r.position.x) / r.size.x, 0.0, 1.0)
	v = snappedf(v, 0.01)
	match key:
		"master":
			vol_master = v
		"music":
			vol_music = v
		"sfx":
			vol_sfx = v
	apply_volumes()


func apply_volumes() -> void:
	if sound != null:
		sound.set_volumes(vol_master, vol_music, vol_sfx)


## A box you can type in. Click it, type, then press Enter (or click somewhere else).
func draw_field(ci: CanvasItem, r: Rect2, key: String, value: String, hint: String, u: float, fade: float) -> void:
	var editing := mn_edit == key
	var hov := r.has_point(mouse)
	ci.draw_rect(r, Color(0.02, 0.03, 0.07, 0.95 * fade))
	ci.draw_rect(r, Color(1.0, 0.8, 0.3, fade) if editing else Color(0.5, 0.65, 0.9, (0.6 if hov else 0.35) * fade), false, 1.5 * u if not editing else 2.0 * u)
	var s := mn_edit_buf if editing else value
	var fs := int(16 * u)
	var tx := r.position.x + 12 * u
	var ty := r.get_center().y + 6 * u
	if s == "" and not editing:
		text(ci, Vector2(tx, ty), hint, fs, Color(1, 1, 1, 0.3 * fade))
	else:
		# long text: show the end of it
		var shown := s
		while shown.length() > 1 and font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 50 * u:
			shown = shown.substr(1)
		text(ci, Vector2(tx, ty), shown, fs, Color(1, 1, 1, fade))
		if editing and fmod(t, 1.0) < 0.55:
			var cx := tx + font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2 * u
			ci.draw_line(Vector2(cx, r.position.y + 8 * u), Vector2(cx, r.end.y - 8 * u), Color(1.0, 0.85, 0.4, fade), 2.0 * u)
	if editing:
		text(ci, Vector2(r.end.x - 70 * u, ty - 1 * u), "Enter ↵", int(11 * u), Color(1.0, 0.85, 0.4, 0.8 * fade))
	else:
		# a little pencil
		var pc := Vector2(r.end.x - 20 * u, r.get_center().y)
		ci.draw_line(pc + Vector2(-6, 6) * u, pc + Vector2(5, -5) * u, Color(1, 1, 1, (0.7 if hov else 0.4) * fade), 3.0 * u)
		ci.draw_colored_polygon(PackedVector2Array([pc + Vector2(-6, 6) * u, pc + Vector2(-8, 8) * u, pc + Vector2(-4, 7) * u]), Color(1, 1, 1, 0.5 * fade))
	ui_buttons.append({"r": r, "id": "edit", "arg": key, "on": true})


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
			mn_edit_buf = acct_name
		"server":
			mn_edit_buf = server_url
		"room":
			mn_edit_buf = str(lobby.room.get("name", ""))


func edit_commit() -> void:
	var s := mn_edit_buf.strip_edges()
	match mn_edit:
		"name":
			if s != "":
				acct_name = s
				lobby.profile(acct_name, my_pick)
				save_settings()
		"server":
			if s != "" and s != server_url:
				server_url = s
				save_settings()
				lobby.connect_to(server_url)
		"room":
			if s != "" and lobby.is_host():
				lobby.set_room({"name": s})
	mn_edit = ""


## A small card that sits behind one setting.
func set_row(ci: CanvasItem, r: Rect2, title: String, desc: String, icon: String, acc: Color, u: float, fade: float, on := true) -> void:
	var hov := r.has_point(mouse)
	ci.draw_rect(r, Color(0.06, 0.08, 0.15, 0.85 * fade) if not hov else Color(0.09, 0.12, 0.22, 0.95 * fade))
	ci.draw_rect(Rect2(r.position, Vector2(4 * u, r.size.y)), Color(acc, (1.0 if on else 0.35) * fade))
	ci.draw_rect(r, Color(acc, (0.45 if hov else 0.12) * fade), false, 1.0)
	var tile := Rect2(r.position + Vector2(14 * u, r.size.y * 0.5 - 21 * u), Vector2(42 * u, 42 * u))
	ci.draw_rect(tile, Color(acc.darkened(0.72), 0.9 * fade))
	ci.draw_rect(tile, Color(acc, 0.55 * fade), false, 1.5 * u)
	set_icon(ci, icon, tile.get_center(), u * 0.8, Color(acc.lightened(0.3), fade), on)
	text(ci, r.position + Vector2(70 * u, r.size.y * 0.5 - 2 * u), title, int(18 * u), Color(1, 1, 1, fade))
	text(ci, r.position + Vector2(70 * u, r.size.y * 0.5 + 17 * u), desc, int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))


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
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-7, -5) * u, c + Vector2(1, -11) * u, c + Vector2(1, 11) * u, c + Vector2(-7, 5) * u]), col)
			if on:
				for k in 2:
					ci.draw_arc(c + Vector2(2, 0) * u, (6 + k * 5) * u, -0.8, 0.8, 8, col, 2.0 * u)
			else:
				ci.draw_line(c + Vector2(5, -5) * u, c + Vector2(13, 5) * u, Color(1.0, 0.4, 0.3, col.a), 2.5 * u)
				ci.draw_line(c + Vector2(13, -5) * u, c + Vector2(5, 5) * u, Color(1.0, 0.4, 0.3, col.a), 2.5 * u)
			if key == "music":
				ci.draw_circle(c + Vector2(9, 12) * u, 3 * u, col)
				ci.draw_line(c + Vector2(12, 12) * u, c + Vector2(12, 2) * u, col, 1.5 * u)
		"gameplay":
			ci.draw_rect(Rect2(c - Vector2(15, 8) * u, Vector2(30, 16) * u), col)
			ci.draw_circle(c + Vector2(-15, 0) * u, 8 * u, col)
			ci.draw_circle(c + Vector2(15, 0) * u, 8 * u, col)
			ci.draw_line(c + Vector2(-14, -4) * u, c + Vector2(-14, 4) * u, Color(0, 0, 0, 0.6), 2.0 * u)
			ci.draw_line(c + Vector2(-18, 0) * u, c + Vector2(-10, 0) * u, Color(0, 0, 0, 0.6), 2.0 * u)
			ci.draw_circle(c + Vector2(12, -2) * u, 2 * u, Color(0, 0, 0, 0.6))
			ci.draw_circle(c + Vector2(17, 2) * u, 2 * u, Color(0, 0, 0, 0.6))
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
			ci.draw_circle(c + Vector2(0, -3) * u, 9 * u, col)
			ci.draw_rect(Rect2(c + Vector2(-4, 6) * u, Vector2(8, 5) * u), col)
			ci.draw_circle(c + Vector2(-3, -6) * u, 3 * u, Color(1, 1, 1, 0.5 * col.a))
		"tips":
			ci.draw_rect(Rect2(c - Vector2(13, 9) * u, Vector2(26, 18) * u), col, false, 2.0 * u)
			ci.draw_line(c + Vector2(-8, -3) * u, c + Vector2(8, -3) * u, col, 2.0 * u)
			ci.draw_line(c + Vector2(-8, 3) * u, c + Vector2(3, 3) * u, col, 2.0 * u)
		_:
			ci.draw_circle(c, 8 * u, col)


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
		var hov := tr.has_point(mouse)
		var acc: Color = [Color("42a5f5"), Color("66bb6a"), Color("ffb300"), Color("ab47bc"), Color("26c6da"), Color("ef5350")][i]
		ci.draw_rect(tr, Color(acc.darkened(0.6), 0.9 * fade) if sel else (Color(0.1, 0.13, 0.22, 0.9 * fade) if hov else Color(0.05, 0.07, 0.13, 0.8 * fade)))
		if sel:
			ci.draw_rect(Rect2(tr.position, Vector2(5 * u, tr.size.y)), Color(acc, fade))
			ci.draw_colored_polygon(PackedVector2Array([Vector2(tr.end.x, tr.get_center().y - 9 * u), Vector2(tr.end.x + 9 * u, tr.get_center().y), Vector2(tr.end.x, tr.get_center().y + 9 * u)]), Color(acc, fade))
		set_icon(ci, SET_TABS[i][0], tr.position + Vector2(30 * u, 25 * u), u * 0.8, Color(acc.lightened(0.3) if sel or hov else Color(0.75, 0.8, 0.9), fade), true)
		text(ci, tr.position + Vector2(56 * u, 32 * u), SET_TABS[i][1], int(18 * u), Color(1, 1, 1, (1.0 if sel else 0.75) * fade))
		ui_buttons.append({"r": tr, "id": "set_tab", "arg": i, "on": true})
	# ---- the open tab ----
	var cr := Rect2(r.position.x + 250 * u, ty - 8 * u, r.end.x - 24 * u - (r.position.x + 250 * u), r.end.y - 60 * u - (ty - 8 * u))
	var head: String = ["GRAPHICS", "AUDIO", "GAMEPLAY", "CONTROLS", "ONLINE", "TUTORIAL"][set_tab]
	text(ci, cr.position + Vector2(0, 6 * u), head, int(13 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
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
	text(ci, Vector2(r.position.x + 52 * u, fy), "Settings are saved automatically.", int(13 * u), Color(1, 1, 1, 0.55 * fade))
	text(ci, Vector2(r.end.x - 70 * u, fy), GAME_VERSION, int(12 * u), Color(1, 1, 1, 0.35 * fade))


func set_switch_row(ci: CanvasItem, r: Rect2, title: String, desc: String, key: String, on: bool, acc: Color, u: float, fade: float) -> void:
	set_row(ci, r, title, desc, key, acc, u, fade, on)
	draw_switch(ci, Rect2(r.end.x - 92 * u, r.get_center().y - 15 * u, 76 * u, 30 * u), key, on, acc, u, fade)
	ui_buttons.append({"r": r, "id": key, "arg": null, "on": true})


func set_graphics(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var w := cr.size.x - 300 * u
	var y := cr.position.y + 22 * u
	var rh := 62.0 * u
	var qr := Rect2(cr.position.x, y, w, rh + 40 * u)
	var qc := Color("ab47bc")
	ci.draw_rect(Rect2(qr.position.x, qr.position.y + rh, w, 40 * u), Color(0.06, 0.08, 0.15, 0.85 * fade))
	ci.draw_rect(Rect2(qr.position.x, qr.position.y + rh, 4 * u, 40 * u), Color(qc, fade))
	set_row(ci, Rect2(qr.position, Vector2(w, rh)), "Quality", ["Simple graphics, for slower computers.", "Fewer small details.", "All the details."][opt_quality], "graphics", qc, u, fade)
	for i in QUALITIES.size():
		var qw := (w - 86 * u) / QUALITIES.size()
		button(ci, Rect2(qr.position.x + 70 * u + i * qw, qr.end.y - 36 * u, qw - 6 * u, 30 * u), QUALITIES[i], "o_quality", i, true, qc if i == opt_quality else Color("3949ab"), int(13 * u))
	y += qr.size.y + 8 * u
	set_switch_row(ci, Rect2(cr.position.x, y, w, rh), "Fullscreen", "Fill the whole screen.", "o_full", opt_fullscreen, Color("42a5f5"), u, fade)
	y += rh + 8 * u
	set_switch_row(ci, Rect2(cr.position.x, y, w, rh), "V-Sync", "Smooth frames, no tearing.", "o_vsync", opt_vsync, Color("66bb6a"), u, fade)
	y += rh + 8 * u
	# frame limit: only matters with V-Sync off
	var fr := Rect2(cr.position.x, y, w, rh + 40 * u)
	ci.draw_rect(Rect2(fr.position.x, fr.position.y + rh, w, 40 * u), Color(0.06, 0.08, 0.15, 0.85 * fade))
	ci.draw_rect(Rect2(fr.position.x, fr.position.y + rh, 4 * u, 40 * u), Color(Color("26c6da"), (0.35 if opt_vsync else 1.0) * fade))
	set_row(ci, Rect2(fr.position, Vector2(w, rh)), "Frame limit", "V-Sync sets it while V-Sync is on." if opt_vsync else "The most frames per second.", "o_cap", Color("26c6da"), u, fade, not opt_vsync)
	for i in FPS_CAPS.size():
		var lab := "No limit" if FPS_CAPS[i] == 0 else str(FPS_CAPS[i])
		var bw := (w - 86 * u) / FPS_CAPS.size()
		button(ci, Rect2(fr.position.x + 70 * u + i * bw, fr.end.y - 36 * u, bw - 6 * u, 30 * u), lab, "o_cap", i, not opt_vsync,
			Color("26c6da") if i == opt_fps_cap and not opt_vsync else Color("3949ab"), int(13 * u))
	y += fr.size.y + 8 * u
	set_switch_row(ci, Rect2(cr.position.x, y, w, rh), "Show FPS", "Frames per second in the corner.", "o_fps", opt_fps, Color("ffb300"), u, fade)
	# the little monitor that shows what these do
	var pv := Rect2(cr.end.x - 270 * u, cr.position.y + 40 * u, 262 * u, 180 * u)
	text(ci, pv.position + Vector2(0, -14 * u), "PREVIEW", int(12 * u), Color(0.7, 0.8, 1.0, 0.5 * fade))
	draw_settings_preview(ci, pv, u, fade)
	var stand_top := Vector2(pv.get_center().x, pv.end.y + 8 * u)
	ci.draw_colored_polygon(PackedVector2Array([stand_top + Vector2(-14, 0) * u, stand_top + Vector2(14, 0) * u, stand_top + Vector2(22, 26) * u, stand_top + Vector2(-22, 26) * u]), Color(0.25, 0.28, 0.34, fade))
	ci.draw_rect(Rect2(stand_top + Vector2(-60, 26) * u, Vector2(120, 8) * u), Color(0.32, 0.35, 0.42, fade))
	var cap := ["%s quality" % QUALITIES[opt_quality], "Windowed" if not opt_fullscreen else "Fullscreen",
		"V-Sync on" if opt_vsync else "V-Sync off, up to %s FPS" % ("any" if FPS_CAPS[opt_fps_cap] == 0 else str(FPS_CAPS[opt_fps_cap])),
		"FPS counter shown" if opt_fps else "FPS counter hidden"]
	var cy := pv.end.y + 62 * u
	for c in cap:
		ci.draw_circle(Vector2(pv.position.x + 6 * u, cy - 5 * u), 3 * u, Color(1.0, 0.8, 0.3, 0.8 * fade))
		text(ci, Vector2(pv.position.x + 16 * u, cy), c, int(13 * u), Color(0.85, 0.9, 1.0, 0.75 * fade))
		cy += 20 * u


func set_audio(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var y := cr.position.y + 22 * u
	var rh := 80.0 * u
	var rows := [["Master volume", "Everything you hear.", "master", vol_master, Color("66bb6a")],
		["Music", "The space music in the menu and in matches.", "music", vol_music, Color("42a5f5")],
		["Effects", "Button clicks and other sounds.", "sfx", vol_sfx, Color("ffb300")]]
	for row in rows:
		var rr := Rect2(cr.position.x, y, cr.size.x, rh)
		var v: float = row[3]
		set_row(ci, rr, row[0], row[1], row[2], row[4], u, fade, v > 0.0)
		var sr := Rect2(rr.end.x - 330 * u, rr.get_center().y - 12 * u, 250 * u, 24 * u)
		draw_slider(ci, sr, row[2], v, row[4], u, fade)
		text(ci, Vector2(rr.end.x - 64 * u, rr.get_center().y + 7 * u), "%d%%" % roundi(v * 100.0), int(18 * u), Color(1, 1, 1, fade))
		y += rh + 10 * u
	# what is playing, with a little moving equalizer
	var np := Rect2(cr.position.x, y + 10 * u, cr.size.x, 70 * u)
	ci.draw_rect(np, Color(0.03, 0.05, 0.1, 0.8 * fade))
	ci.draw_rect(np, Color(0.4, 0.6, 1.0, 0.2 * fade), false, 1.0)
	var playing: bool = sound != null and sound.is_music_playing() and vol_music > 0.0 and vol_master > 0.0
	for k in 14:
		var bh := (6.0 + 22.0 * absf(sin(t * (2.0 + k * 0.37) + k * 1.7))) * u if playing else 4.0 * u
		ci.draw_rect(Rect2(np.position.x + 18 * u + k * 9 * u, np.get_center().y + 14 * u - bh, 6 * u, bh), Color(0.4, 0.8, 1.0, 0.8 * fade))
	text(ci, np.position + Vector2(160 * u, 30 * u), "Now playing:  Drifting Light", int(16 * u), Color(1, 1, 1, fade))
	var state_txt := "Music is off." if not playing and sound != null and sound.is_music_playing() else ("Getting the music ready..." if not playing else "A slow space tune that loops while you play.")
	text(ci, np.position + Vector2(160 * u, 52 * u), state_txt, int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))


func set_gameplay(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var y := cr.position.y + 22 * u
	var rh := 72.0 * u
	set_switch_row(ci, Rect2(cr.position.x, y, cr.size.x, rh), "Screen shake", "The camera shakes when planets get hit.", "o_shake", opt_shake, Color("ef5350"), u, fade)
	y += rh + 10 * u
	set_switch_row(ci, Rect2(cr.position.x, y, cr.size.x, rh), "Starting hints", "The STEP 1, 2, 3 help at the top when a match starts.", "hints", opt_hints, Color("66bb6a"), u, fade)
	y += rh + 10 * u
	set_switch_row(ci, Rect2(cr.position.x, y, cr.size.x, rh), "Menu tips", "A new tip at the bottom of the main menu every few seconds.", "tips", opt_tips, Color("ffb300"), u, fade)
	y += rh + 24 * u
	text(ci, Vector2(cr.position.x, y), "Bot strength, match length and the number of players are picked", int(13 * u), Color(0.8, 0.86, 1.0, 0.55 * fade))
	text(ci, Vector2(cr.position.x, y + 20 * u), "when you start or host a match.", int(13 * u), Color(0.8, 0.86, 1.0, 0.55 * fade))


const CONTROL_GROUPS := [
	["Your planet", Color("42a5f5"), ["lane_out", "lane_in", "boost_left", "boost_right", "target", "fire", "repair"]],
	["Shop", Color("ffb300"), ["shop", "tab_prev", "tab_next", "buy1", "buy2", "buy3", "buy4", "buy5"]],
	["Camera", Color("26a69a"), ["zoom_in", "zoom_out", "center"]]]


func key_label(action: String) -> String:
	for a in KEY_ACTIONS:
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
		text(ci, box.position + Vector2(12 * u, 25 * u), g[0], int(15 * u), Color(1.0, 0.85, 0.4, fade))
		var ky := box.position.y + 36 * u
		for act in acts:
			var row := Rect2(box.position.x + 4 * u, ky, box.size.x - 8 * u, 30 * u)
			var waiting: bool = mn_bind == act
			var hov := row.has_point(mouse) and mn_bind == ""
			if waiting or hov:
				ci.draw_rect(row, Color(acc.darkened(0.55), (0.9 if waiting else 0.6) * fade))
			var lab := "Press a key..." if waiting else key_name(act)
			var kw := maxf(40 * u, font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u)).x + 18 * u)
			var kr := Rect2(row.position.x + 8 * u, ky + 3 * u, kw, 24 * u)
			ci.draw_rect(Rect2(kr.position + Vector2(0, 3 * u), kr.size), Color(0, 0, 0, 0.5 * fade))
			var kc := Color(1.0, 0.8, 0.3, (0.75 + 0.25 * sin(t * 8.0)) * fade) if waiting else Color(0.22, 0.25, 0.32, fade)
			ci.draw_rect(kr, kc)
			ci.draw_rect(Rect2(kr.position, Vector2(kr.size.x, 3 * u)), Color(1, 1, 1, 0.15 * fade))
			ctext(ci, kr.position + Vector2(kr.size.x * 0.5, 17 * u), lab, int(13 * u), Color(0.1, 0.08, 0.02, fade) if waiting else Color(1, 1, 1, fade))
			if not waiting:
				text(ci, Vector2(row.position.x + 8 * u + maxf(kw, 56 * u) + 10 * u, ky + 20 * u), key_label(act), int(13 * u), Color(0.85, 0.9, 1.0, 0.85 * fade))
			ui_buttons.append({"r": row, "id": "bind", "arg": act, "on": true})
			ky += 32 * u
	# ---- what always works, and how to change a key ----
	var y := bottom + 28 * u
	var how := "Press the new key now. Esc cancels." if mn_bind != "" else "Click a key above, then press the new key you want."
	text(ci, Vector2(cr.position.x, y), how, int(15 * u), Color(1.0, 0.85, 0.4, fade) if mn_bind != "" else Color(1, 1, 1, 0.9 * fade))
	if mn_bind_note_t > 0.0:
		text(ci, Vector2(cr.position.x, y + 22 * u), mn_bind_note, int(13 * u), Color(0.6, 1.0, 0.7, minf(1.0, mn_bind_note_t) * fade))
	y += 52 * u
	var always := ["Always work too: the arrow keys (change lanes, boost, shop tabs), Tab (shop), Esc (pause).",
		"Mouse: click rocks, mills, planets and satellites. Hold the middle button (the wheel) to move the camera."]
	for s in always:
		text(ci, Vector2(cr.position.x, y), s, int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
		y += 20 * u
	button(ci, Rect2(cr.end.x - 190 * u, cr.end.y - 40 * u, 190 * u, 36 * u), "Reset to default", "keys_reset", null, true, Color("ef5350"), int(14 * u))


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
	var before := keys.duplicate()
	set_key(act, k)
	mn_bind_note = "%s is now %s." % [key_label(act), key_name(act)]
	for a in KEY_ACTIONS:
		if a[0] != act and int(before[a[0]]) != int(keys[a[0]]):
			mn_bind_note += "  %s moved to %s." % [a[1], key_name(a[0])]
	mn_bind_note_t = 5.0
	save_settings()


func set_online(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var y := cr.position.y + 30 * u
	text(ci, Vector2(cr.position.x, y), "Game server address", int(17 * u), Color(1, 1, 1, fade))
	text(ci, Vector2(cr.position.x, y + 20 * u), "The lobby server lists the games people host. Ours runs on Render.", int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
	var fr := Rect2(cr.position.x, y + 34 * u, cr.size.x - 52 * u, 42 * u)
	draw_field(ci, fr, "server", server_url, "wss://...", u, fade)
	# reset button at the right end of the box: puts the normal server address back
	var rb := Rect2(fr.end.x + 10 * u, fr.position.y, 42 * u, 42 * u)
	var changed := server_url != DEFAULT_SERVER
	button(ci, rb, "", "net_default", null, changed, Color("26c6da"), int(14 * u))
	reset_icon(ci, rb.get_center(), 11 * u, Color(1, 1, 1, fade if changed else 0.35 * fade))
	if rb.has_point(mouse):
		var tip := "Reset to the normal server" if changed else "Already using the normal server"
		var tw := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u)).x + 16 * u
		var tr := Rect2(rb.end.x - tw, rb.position.y - 30 * u, tw, 24 * u)
		ci.draw_rect(tr, Color(0.05, 0.07, 0.11, fade))
		ci.draw_rect(tr, Color(0.4, 0.8, 1.0, 0.6 * fade), false, 1.0)
		text(ci, tr.position + Vector2(8, 17) * u, tip, int(12 * u), Color(1, 1, 1, fade))
	y += 96 * u
	button(ci, Rect2(cr.position.x, y, 250 * u, 36 * u), "Use this computer (testing)", "net_local", null, server_url != LOCAL_SERVER, Color("5c6bc0"), int(14 * u))
	button(ci, Rect2(cr.position.x + 262 * u, y, 140 * u, 36 * u), "Reconnect", "net_retry", null, true, Color("66bb6a"), int(14 * u))
	y += 70 * u
	var st := net_status_text()
	ci.draw_circle(Vector2(cr.position.x + 8 * u, y - 5 * u), 6 * u, Color(st[1], fade))
	text(ci, Vector2(cr.position.x + 22 * u, y), st[0], int(15 * u), Color(1, 1, 1, 0.9 * fade))
	y += 40 * u
	var notes := ["To test with friends on this computer, run the lobby server:",
		"    godot --headless --path . --script res://server/lobby_server.gd",
		"and pick \"Use this computer\". The README explains how to put it on Render."]
	for n in notes:
		text(ci, Vector2(cr.position.x, y), n, int(13 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
		y += 22 * u


func set_tutorial(ci: CanvasItem, cr: Rect2, u: float, fade: float) -> void:
	var card := Rect2(cr.position.x, cr.position.y + 22 * u, cr.size.x, 150 * u)
	ci.draw_rect(card, Color(0.08, 0.06, 0.14, 0.9 * fade))
	ci.draw_rect(card, Color(0.94, 0.33, 0.31, 0.5 * fade), false, 1.5 * u)
	menu_icon(ci, "m_how", card.position + Vector2(60 * u, 75 * u), u * 2.4, Color(1.0, 0.6, 0.55, fade), false)
	text(ci, card.position + Vector2(130 * u, 50 * u), "How to play", int(24 * u), Color(1, 1, 1, fade))
	text(ci, card.position + Vector2(130 * u, 76 * u), "Four short pages: getting started, workers and the shop,", int(14 * u), Color(0.85, 0.9, 1.0, 0.75 * fade))
	text(ci, card.position + Vector2(130 * u, 96 * u), "fighting and satellites. The keys are on the Controls tab.", int(14 * u), Color(0.85, 0.9, 1.0, 0.75 * fade))
	button(ci, Rect2(card.end.x - 200 * u, card.end.y - 56 * u, 180 * u, 40 * u), "OPEN TUTORIAL", "m_how", null, true, Color("ef5350"), int(15 * u))
	var y := card.end.y + 34 * u
	text(ci, Vector2(cr.position.x, y), "QUICK TIPS", int(13 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
	y += 26 * u
	for i in 5:
		var tip: String = TIPS[i].trim_prefix("Tip: ")
		tip = tip.substr(0, 1).to_upper() + tip.substr(1)
		ci.draw_circle(Vector2(cr.position.x + 6 * u, y - 5 * u), 3 * u, Color(1.0, 0.8, 0.3, 0.8 * fade))
		text(ci, Vector2(cr.position.x + 18 * u, y), tip, int(14 * u), Color(0.85, 0.9, 1.0, 0.8 * fade))
		y += 26 * u


# =====================================================================
# PLAY: the list of games on the server
# =====================================================================
## [text, color] for the connection.
func net_status_text() -> Array:
	match lobby.status:
		"online":
			return ["Connected to %s   ·   %s" % [server_host(), ("%d ms" % lobby.ping_ms) if lobby.ping_ms >= 0 else "..."], Color("66bb6a")]
		"connecting":
			return ["Connecting to %s..." % server_host(), Color("ffca28")]
		"waking":
			return ["Waking up the server... free servers sleep, so this can take up to a minute.", Color("ffca28")]
		"error":
			return ["Offline: %s" % lobby.error, Color("ef5350")]
	return ["Not connected", Color("78909c")]


func server_host() -> String:
	var h := server_url.trim_prefix("wss://").trim_prefix("ws://")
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
	if lobby.status in ["connecting", "waking"]:
		ci.draw_arc(dot, 7 * u, t * 6.0, t * 6.0 + 4.2, 12, Color(st[1], fade), 2.5 * u)
	else:
		ci.draw_circle(dot, 9 * u, Color(st[1], 0.25 * fade * (0.6 + 0.4 * sin(t * 3.0))))
		ci.draw_circle(dot, 5 * u, Color(st[1], fade))
	text(ci, Vector2(sb.position.x + 36 * u, sb.get_center().y + 5 * u), st[0], int(14 * u), Color(1, 1, 1, 0.85 * fade))
	button(ci, Rect2(sb.end.x - 128 * u, sb.position.y + 3 * u, 124 * u, 30 * u), "Retry" if lobby.status == "error" else "Refresh", "net_retry" if lobby.status == "error" else "net_refresh", null, lobby.status in ["online", "error", "off"], Color("5c6bc0"), int(13 * u))
	# the list
	var lr := Rect2(x, sb.end.y + 12 * u, w, 360 * u)
	ci.draw_rect(lr, Color(0.02, 0.03, 0.07, 0.55 * fade))
	ci.draw_rect(lr, Color(0.4, 0.6, 1.0, 0.18 * fade), false, 1.0)
	var cols := [["GAME", 0.0], ["HOST", 0.33], ["PLAYERS", 0.5], ["LENGTH", 0.66], ["BOTS", 0.76]]
	for c in cols:
		text(ci, Vector2(lr.position.x + 16 * u + (lr.size.x - 32 * u) * float(c[1]), lr.position.y + 22 * u), c[0], int(12 * u), Color(0.7, 0.8, 1.0, 0.55 * fade))
	ci.draw_line(Vector2(lr.position.x, lr.position.y + 32 * u), Vector2(lr.end.x, lr.position.y + 32 * u), Color(0.4, 0.6, 1.0, 0.2 * fade), 1.0)
	var list: Array = lobby.rooms if lobby.online() else []
	var rh := 54.0 * u
	var shown := int((lr.size.y - 40 * u) / rh)
	mn_scroll = clampi(mn_scroll, 0, maxi(0, list.size() - shown))
	if lobby.online() and list.is_empty():
		server_empty(ci, lr, u, fade, "No games yet", "Be the first: press HOST GAME, then tell your friends to look for it here.", "online")
	elif lobby.status == "error":
		server_empty(ci, lr, u, fade, "Can't reach the game server", lobby.error + "  You can still practice against bots.", "error")
	elif lobby.status in ["connecting", "waking", "off"]:
		server_empty(ci, lr, u, fade, "Looking for games...", "The first visit can take a moment while the server wakes up.", "wait")
	for i in range(mn_scroll, mini(list.size(), mn_scroll + shown)):
		var g: Dictionary = list[i]
		var row := Rect2(lr.position.x + 6 * u, lr.position.y + 38 * u + (i - mn_scroll) * rh, lr.size.x - 12 * u, rh - 6 * u)
		server_row(ci, row, g, u, fade)
	if list.size() > shown:
		text(ci, Vector2(lr.end.x - 190 * u, lr.end.y - 8 * u), "%d-%d of %d  (scroll)" % [mn_scroll + 1, mini(list.size(), mn_scroll + shown), list.size()], int(12 * u), Color(1, 1, 1, 0.45 * fade))
	# bottom: who you are, and the two big buttons
	var by := r.end.y - 84 * u
	draw_menu_ball(ci, Vector2(x + 24 * u, by + 30 * u), 18 * u, COLORS[my_pick], Vector2(0.7, -0.7))
	text(ci, Vector2(x + 54 * u, by + 26 * u), acct_name, int(18 * u), Color(1, 1, 1, fade))
	text(ci, Vector2(x + 54 * u, by + 46 * u), "playing %s  ·  change in Account" % NAMES[my_pick], int(12 * u), Color(0.8, 0.86, 1.0, 0.55 * fade))
	ui_buttons.append({"r": Rect2(x, by + 6 * u, 260 * u, 48 * u), "id": "m_account", "arg": null, "on": true})
	menu_button(ci, Rect2(r.end.x - 560 * u, by, 250 * u, 60 * u), "PRACTICE", "Offline, against bots", "m_offline", false, Color("5c6bc0"), u, fade)
	if lobby.online():
		menu_button(ci, Rect2(r.end.x - 296 * u, by, 270 * u, 60 * u), "HOST GAME", "Make a lobby", "net_host", false, Color("66bb6a"), u, fade)
	else:
		button(ci, Rect2(r.end.x - 296 * u, by + 6 * u, 270 * u, 48 * u), "HOST GAME (offline)", "net_host", null, false, Color("66bb6a"), int(16 * u))
	# messages: an error from the server, or why you left a game
	var note: String = mn_note if mn_note_t > 0.0 else (lobby.error if lobby.error_t < 4.0 and lobby.online() else "")
	if note != "":
		ctext(ci, Vector2(r.get_center().x, lr.end.y + 24 * u), note, int(15 * u), Color(1.0, 0.75, 0.4, fade))


func server_empty(ci: CanvasItem, lr: Rect2, u: float, fade: float, title: String, sub: String, kind: String) -> void:
	var c := lr.get_center() + Vector2(0, -20 * u)
	match kind:
		"wait":
			for k in 3:
				ci.draw_arc(c, (18 + k * 12) * u, t * (2.0 + k) + k, t * (2.0 + k) + k + 2.2, 16, Color(1.0, 0.8, 0.3, (0.8 - k * 0.2) * fade), 3.0 * u)
		"error":
			ci.draw_arc(c, 26 * u, 0, TAU, 32, Color(0.94, 0.33, 0.31, 0.8 * fade), 3.0 * u)
			ci.draw_line(c + Vector2(-12, -12) * u, c + Vector2(12, 12) * u, Color(0.94, 0.33, 0.31, fade), 3.0 * u)
		_:
			draw_menu_ball(ci, c, 22 * u, COLORS[my_pick], Vector2(0.7, -0.7))
			ci.draw_arc(c, 32 * u, t, t + 4.0, 24, Color(1.0, 0.8, 0.3, 0.6 * fade), 2.0 * u)
	ctext(ci, c + Vector2(0, 64 * u), title, int(20 * u), Color(1, 1, 1, fade))
	ctext(ci, c + Vector2(0, 88 * u), sub, int(13 * u), Color(0.8, 0.86, 1.0, 0.65 * fade))
	if kind == "error":
		button(ci, Rect2(c.x - 70 * u, c.y + 104 * u, 140 * u, 34 * u), "Try again", "net_retry", null, true, Color("66bb6a"), int(14 * u))


func server_row(ci: CanvasItem, row: Rect2, g: Dictionary, u: float, fade: float) -> void:
	var hov := row.has_point(mouse)
	var playing: bool = g.get("state", "") != "waiting"
	var count := int(g.get("count", 0))
	var mx := int(g.get("max", 6))
	var full := count >= mx
	ci.draw_rect(row, Color(0.08, 0.11, 0.2, 0.9 * fade) if hov else Color(0.05, 0.07, 0.13, 0.8 * fade))
	ci.draw_rect(Rect2(row.position, Vector2(4 * u, row.size.y)), Color("66bb6a") if not playing and not full else Color("78909c"))
	var cw := row.size.x - 20 * u
	var x0 := row.position.x + 10 * u
	var cy := row.get_center().y + 6 * u
	text(ci, Vector2(x0 + 6 * u, cy - 7 * u), str(g.get("name", "")), int(17 * u), Color(1, 1, 1, fade))
	text(ci, Vector2(x0 + 6 * u, cy + 11 * u), "In a match" if playing else ("Full" if full else "Waiting for players"), int(11 * u), Color(0.75, 0.85, 1.0, 0.55 * fade))
	text(ci, Vector2(x0 + cw * 0.33, cy), str(g.get("host_name", "")), int(15 * u), Color(0.9, 0.93, 1.0, 0.85 * fade))
	for k in mx:
		var dc := Vector2(x0 + cw * 0.5 + 6 * u + k * 13 * u, cy - 5 * u)
		ci.draw_circle(dc, 5 * u, Color(0.4, 0.9, 0.5, fade) if k < count else Color(1, 1, 1, 0.15 * fade))
	text(ci, Vector2(x0 + cw * 0.5 + mx * 13 * u + 6 * u, cy), "%d/%d" % [count, mx], int(13 * u), Color(1, 1, 1, 0.7 * fade))
	text(ci, Vector2(x0 + cw * 0.66, cy), "%d min" % MATCH_LENGTHS[clampi(int(g.get("len", 1)), 0, 2)], int(15 * u), Color(0.9, 0.93, 1.0, 0.85 * fade))
	var di := clampi(int(g.get("diff", 1)), 0, 2)
	text(ci, Vector2(x0 + cw * 0.76, cy), DIFFS[di] if g.get("bots", true) else "None", int(15 * u), ([Color("66bb6a"), Color("ffb300"), Color("ef5350")][di] if g.get("bots", true) else Color(1, 1, 1, 0.5)) * Color(1, 1, 1, fade))
	button(ci, Rect2(row.end.x - 104 * u, row.position.y + 7 * u, 94 * u, row.size.y - 14 * u), "JOIN" if not playing else "PLAYING", "net_join", str(g.get("id", "")), not playing and not full, Color("66bb6a"), int(14 * u))


# =====================================================================
# LOBBY: the game you host or joined
# =====================================================================
func draw_menu_lobby(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var room: Dictionary = lobby.room
	if room.is_empty():
		return
	var host: bool = lobby.is_host()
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
		text(ci, top.position + Vector2(16 * u, 36 * u), str(room.get("name", "")), int(22 * u), Color(1, 1, 1, fade))
	text(ci, Vector2(top.position.x + 410 * u, top.position.y + 34 * u), "Hosted by %s" % room.get("host_name", ""), int(14 * u), Color(0.8, 0.86, 1.0, 0.7 * fade))
	text(ci, Vector2(top.end.x - 260 * u, top.position.y + 34 * u), "Only the host can change these" if not host else "Click a setting to change it", int(12 * u), Color(1.0, 0.85, 0.4, 0.6 * fade))
	var mx := int(room.get("max", 6))
	var li := clampi(int(room.get("len", 1)), 0, 2)
	var di := clampi(int(room.get("diff", 1)), 0, 2)
	var bots: bool = room.get("bots", true)
	var chips := [["PLAYERS", "%d" % mx, "players", "lb_max", Color("42a5f5")],
		["MATCH LENGTH", "%d minutes" % MATCH_LENGTHS[li], "time", "lb_len", Color("ffb300")],
		["EMPTY SEATS", "Bots" if bots else "Stay empty", "bot", "lb_bots", Color("ab47bc")],
		["BOT STRENGTH", DIFFS[di], "bot", "lb_diff", [Color("66bb6a"), Color("ffb300"), Color("ef5350")][di]],
		["WIN BY", "Last one standing", "best", "", Color("ef5350")]]
	var cwid := (w - 28 * u) / chips.size()
	for i in chips.size():
		var ch: Array = chips[i]
		var cr := Rect2(top.position.x + 14 * u + i * cwid, top.position.y + 54 * u, cwid - 10 * u, 48 * u)
		var can: bool = host and ch[3] != "" and not (ch[3] == "lb_diff" and not bots)
		var hov := can and cr.has_point(mouse)
		ci.draw_rect(cr, Color(0.08, 0.1, 0.18, fade) if not hov else Color(0.14, 0.16, 0.26, fade))
		ci.draw_rect(Rect2(cr.position, Vector2(3 * u, cr.size.y)), Color(ch[4], fade))
		play_icon(ci, ch[2], cr.position + Vector2(20 * u, 24 * u), u * 0.75, Color(ch[4], fade))
		text(ci, cr.position + Vector2(38 * u, 19 * u), ch[0], int(11 * u), Color(0.75, 0.82, 1.0, 0.6 * fade))
		text(ci, cr.position + Vector2(38 * u, 39 * u), ch[1], int(16 * u), Color(1, 1, 1, (1.0 if ch[3] != "lb_diff" or bots else 0.4) * fade))
		if ch[3] == "lb_max" and host:
			button(ci, Rect2(cr.end.x - 62 * u, cr.position.y + 10 * u, 26 * u, 28 * u), "-", "lb_max", -1, mx > maxi(4, int(room.get("count", 1))), Color("5c6bc0"), int(16 * u))
			button(ci, Rect2(cr.end.x - 32 * u, cr.position.y + 10 * u, 26 * u, 28 * u), "+", "lb_max", 1, mx < 8, Color("5c6bc0"), int(16 * u))
		elif can:
			ci.draw_colored_polygon(PackedVector2Array([Vector2(cr.end.x - 16 * u, cr.get_center().y - 5 * u), Vector2(cr.end.x - 9 * u, cr.get_center().y), Vector2(cr.end.x - 16 * u, cr.get_center().y + 5 * u)]), Color(1, 1, 1, (0.8 if hov else 0.35) * fade))
			ui_buttons.append({"r": cr, "id": ch[3], "arg": null, "on": true})
	# ---- the seats ----
	var players: Array = room.get("players", [])
	var gy := top.end.y + 18 * u
	text(ci, Vector2(x, gy + 4 * u), "PLAYERS  %d / %d" % [players.size(), mx], int(13 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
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
				text(ci, sr.position + Vector2(64 * u, sh * 0.5 + 6 * u), "Bot (%s)  ·  until a player joins" % DIFFS[di], int(14 * u), Color(1, 1, 1, 0.45 * fade))
			else:
				var a := 0.3 + 0.2 * sin(t * 2.0 + i)
				ci.draw_arc(sr.position + Vector2(32 * u, sh * 0.5), 12 * u, t * 2.0, t * 2.0 + 4.0, 12, Color(1, 1, 1, a * fade), 2.0 * u)
				text(ci, sr.position + Vector2(64 * u, sh * 0.5 + 6 * u), "Open seat  ·  waiting for a player...", int(14 * u), Color(1, 1, 1, 0.4 * fade))
		else:
			ci.draw_rect(sr, Color(0.02, 0.02, 0.05, 0.4 * fade))
			text(ci, sr.position + Vector2(20 * u, sh * 0.5 + 5 * u), "Closed", int(13 * u), Color(1, 1, 1, 0.18 * fade))
	# ---- bottom: leave, status, ready / start ----
	var by := r.end.y - 74 * u
	button(ci, Rect2(x, by + 8 * u, 150 * u, 46 * u), "LEAVE", "net_leave", null, true, Color("ef5350"), int(17 * u))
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
	ctext(ci, Vector2(r.get_center().x - 30 * u, by + 36 * u), msg, int(15 * u), Color(1.0, 0.9, 0.6, 0.9 * fade))
	var note: String = lobby.error if lobby.error_t < 4.0 else ""
	if note != "":
		ctext(ci, Vector2(r.get_center().x - 30 * u, by + 58 * u), note, int(13 * u), Color(1.0, 0.6, 0.45, fade))
	if host:
		menu_button(ci, Rect2(r.end.x - 300 * u, by, 272 * u, 60 * u), "START MATCH", "Everyone must be ready", "net_start", false, Color("66bb6a") if not_ready == 0 else Color("78909c"), u, fade)
	else:
		var me_p: Dictionary = lobby.me_in_room()
		var rd: bool = me_p.get("ready", false)
		menu_button(ci, Rect2(r.end.x - 300 * u, by, 272 * u, 60 * u), "NOT READY" if rd else "READY", "Click when you're set" if not rd else "Click to wait", "net_ready", false, Color("78909c") if rd else Color("66bb6a"), u, fade)
	if lb_pick_open:
		lobby_planet_picker(ci, r, players, u, fade)


## A box over the lobby where you pick another planet. Planets other players have are taken.
func lobby_planet_picker(ci: CanvasItem, r: Rect2, players: Array, u: float, fade: float) -> void:
	ci.draw_rect(r, Color(0, 0, 0, 0.55 * fade))
	ui_buttons.append({"r": Rect2(Vector2.ZERO, Vector2(99999, 99999)), "id": "lb_pick_close", "arg": null, "on": true})
	var box := Rect2(r.get_center() - Vector2(320, 150) * u, Vector2(640, 300) * u)
	ci.draw_rect(Rect2(box.position + Vector2(0, 6 * u), box.size), Color(0, 0, 0, 0.5 * fade))
	ci.draw_rect(box, Color(0.04, 0.06, 0.13, 0.98 * fade))
	ci.draw_rect(box, Color(0.16, 0.71, 0.96, 0.6 * fade), false, 2.0 * u)
	menu_brackets(ci, box.grow(4 * u), u, Color(1.0, 0.75, 0.3, 0.8 * fade))
	ui_buttons.append({"r": box, "id": "lb_noop", "arg": null, "on": true})
	text(ci, box.position + Vector2(22 * u, 36 * u), "CHANGE YOUR PLANET", int(20 * u), Color(1.0, 0.85, 0.4, fade))
	text(ci, box.position + Vector2(22 * u, 56 * u), "Planets other players have are taken.", int(12 * u), Color(0.8, 0.86, 1.0, 0.6 * fade))
	button(ci, Rect2(box.end.x - 46 * u, box.position.y + 14 * u, 32 * u, 32 * u), "x", "lb_pick_close", null, true, Color("78909c"), int(15 * u))
	var mine: int = int(lobby.me_in_room().get("planet", my_pick))
	var owner := {}
	for p in players:
		if str(p["id"]) != lobby.my_id:
			owner[int(p["planet"])] = str(p.get("name", ""))
	var tw := (box.size.x - 44 * u) / 4.0
	for i in NAMES.size():
		var tr := Rect2(box.position.x + 22 * u + (i % 4) * tw, box.position.y + 74 * u + (i / 4) * 104 * u, tw - 10 * u, 96 * u)
		var taken := owner.has(i)
		var sel := i == mine
		var hov := not taken and tr.has_point(mouse)
		ci.draw_rect(tr, Color(COLORS[i].darkened(0.75), 0.9 * fade) if sel else (Color(0.1, 0.12, 0.2, 0.9 * fade) if hov else Color(0.05, 0.07, 0.13, 0.8 * fade)))
		ci.draw_rect(tr, Color(COLORS[i], (1.0 if sel else (0.6 if hov else 0.2)) * fade), false, 2.0 * u if sel else 1.0)
		var ball := tr.position + Vector2(tr.size.x * 0.5, 38 * u - (3 * u if hov else 0.0))
		draw_menu_ball(ci, ball, 24 * u, Color(COLORS[i], 0.35) if taken else COLORS[i], Vector2(0.7, -0.7))
		ctext(ci, tr.position + Vector2(tr.size.x * 0.5, 78 * u), NAMES[i], int(14 * u), Color(1, 1, 1, (0.35 if taken else (1.0 if sel else 0.75)) * fade))
		if taken:
			draw_padlock(ci, ball, 1.0 * u, Color(0.85, 0.88, 0.95, 0.85 * fade))
			ctext(ci, tr.position + Vector2(tr.size.x * 0.5, 92 * u), str(owner[i]), int(11 * u), Color(1.0, 0.7, 0.6, 0.8 * fade))
		elif sel:
			ctext(ci, tr.position + Vector2(tr.size.x * 0.5, 92 * u), "you", int(11 * u), Color(0.5, 1.0, 0.6, fade))
		ui_buttons.append({"r": tr, "id": "lb_planet", "arg": i, "on": not taken})


func lobby_seat(ci: CanvasItem, sr: Rect2, p: Dictionary, room: Dictionary, u: float, fade: float) -> void:
	var is_me: bool = str(p["id"]) == lobby.my_id
	var is_host: bool = str(p["id"]) == str(room.get("host", ""))
	var pl := clampi(int(p.get("planet", 0)), 0, NAMES.size() - 1)
	var pc: Color = COLORS[pl]
	ci.draw_rect(sr, Color(0.07, 0.09, 0.17, 0.95 * fade))
	ci.draw_rect(Rect2(sr.position, Vector2(4 * u, sr.size.y)), Color(pc, fade))
	if is_me:
		ci.draw_rect(sr, Color(1.0, 0.85, 0.4, 0.6 * fade), false, 1.5 * u)
	var bc := sr.position + Vector2(34 * u, sr.size.y * 0.5)
	Art.glow(ci, bc, 16 * u, Color(pc, 0.3 * fade))
	draw_menu_ball(ci, bc, 17 * u, pc, Vector2(0.7, -0.7))
	text(ci, sr.position + Vector2(64 * u, sr.size.y * 0.5 - 2 * u), str(p.get("name", "")) + ("  (you)" if is_me else ""), int(17 * u), Color(1, 1, 1, fade))
	text(ci, sr.position + Vector2(64 * u, sr.size.y * 0.5 + 16 * u), NAMES[pl], int(12 * u), Color(pc.lightened(0.3), 0.8 * fade))
	var tag_x := sr.end.x - 116 * u
	if is_host:
		# a little crown
		var cc := Vector2(tag_x + 12 * u, sr.get_center().y)
		ci.draw_colored_polygon(PackedVector2Array([cc + Vector2(-10, 6) * u, cc + Vector2(-10, -5) * u, cc + Vector2(-5, 0) * u, cc + Vector2(0, -8) * u, cc + Vector2(5, 0) * u, cc + Vector2(10, -5) * u, cc + Vector2(10, 6) * u]), Color(1.0, 0.8, 0.25, fade))
		text(ci, Vector2(tag_x + 28 * u, sr.get_center().y + 5 * u), "HOST", int(14 * u), Color(1.0, 0.85, 0.4, fade))
	elif p.get("ready", false):
		ci.draw_polyline(PackedVector2Array([Vector2(tag_x + 4 * u, sr.get_center().y), Vector2(tag_x + 10 * u, sr.get_center().y + 6 * u), Vector2(tag_x + 22 * u, sr.get_center().y - 7 * u)]), Color(0.4, 1.0, 0.5, fade), 3.0 * u)
		text(ci, Vector2(tag_x + 28 * u, sr.get_center().y + 5 * u), "READY", int(14 * u), Color(0.5, 1.0, 0.6, fade))
	else:
		text(ci, Vector2(tag_x + 6 * u, sr.get_center().y + 5 * u), "Not ready", int(14 * u), Color(1, 1, 1, 0.45 * fade))
	# you can change your planet without leaving
	if is_me:
		var cb := Rect2(sr.end.x - 250 * u, sr.get_center().y - 15 * u, 122 * u, 30 * u)
		button(ci, cb, "Change planet", "lb_pick", null, true, Color("29b6f6"), int(13 * u))
		ui_buttons.append({"r": Rect2(bc - Vector2(20, 20) * u, Vector2(40, 40) * u), "id": "lb_pick", "arg": null, "on": true})
	# the host can remove other players
	if lobby.is_host() and not is_me:
		button(ci, Rect2(sr.end.x - 34 * u, sr.position.y + 6 * u, 26 * u, 26 * u), "x", "net_kick", str(p["id"]), true, Color("ef5350"), int(13 * u))


# =====================================================================
# ACCOUNT
# =====================================================================
const CUSTOM_SLOTS := [["Surface", "Oceans, deserts, lava..."], ["Rings", "Dust and ice rings"], ["Moons", "Up to three moons"],
	["Flag", "Your banner on the planet"], ["Alien suits", "Colors for your crew"], ["Ship trails", "Colored engine trails"]]


func draw_menu_account(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	var r := menu_page_panel(ci, size, u, fade, "ACCOUNT", 1040.0, 620.0)
	var pc: Color = COLORS[my_pick]
	# ---- left: your planet, big, and who you are ----
	var lc := Rect2(r.position.x + 28 * u, r.position.y + 74 * u, 330 * u, r.size.y - 102 * u)
	ci.draw_rect(lc, Color(0.03, 0.04, 0.09, 0.8 * fade))
	ci.draw_rect(lc, Color(pc, 0.35 * fade), false, 1.5 * u)
	var gc := lc.position + Vector2(lc.size.x * 0.5, 130 * u)
	for k in 30:   # a few stars behind it
		var sp := lc.position + Vector2(fposmod(k * 97.3, lc.size.x), fposmod(k * 53.1, 240 * u))
		ci.draw_circle(sp, (0.8 + fposmod(k * 0.37, 1.2)) * u, Color(1, 1, 1, (0.2 + 0.3 * absf(sin(t + k))) * fade))
	Art.glow(ci, gc, 56 * u, Color(pc, 0.25 * fade))
	draw_menu_ball(ci, gc, 78 * u, pc, Vector2.from_angle(t * 0.2 - 2.4))
	ci.draw_arc(gc, 96 * u, t * 0.4, t * 0.4 + 4.6, 40, Color(1.0, 0.85, 0.4, 0.5 * fade), 2.0 * u, true)
	var moon := gc + Vector2(cos(t * 0.7) * 112, sin(t * 0.7) * 30) * u
	ci.draw_circle(moon, 8 * u, Color(0.75, 0.78, 0.82, fade))
	ctext(ci, Vector2(gc.x, gc.y + 126 * u), NAMES[my_pick], int(28 * u), Color(pc.lightened(0.25), fade))
	ctext(ci, Vector2(gc.x, gc.y + 148 * u), "your planet", int(12 * u), Color(1, 1, 1, 0.5 * fade))
	var fy := gc.y + 172 * u
	text(ci, Vector2(lc.position.x + 18 * u, fy), "Player name", int(13 * u), Color(0.7, 0.8, 1.0, 0.7 * fade))
	draw_field(ci, Rect2(lc.position.x + 18 * u, fy + 8 * u, lc.size.x - 36 * u, 40 * u), "name", acct_name, "Your name", u, fade)
	text(ci, Vector2(lc.position.x + 18 * u, fy + 74 * u), "Player ID  #%s" % acct_id, int(13 * u), Color(1, 1, 1, 0.55 * fade))
	text(ci, Vector2(lc.position.x + 18 * u, fy + 94 * u), "Playing since  %s" % acct_since, int(13 * u), Color(1, 1, 1, 0.55 * fade))
	# ---- right: pick a planet ----
	var rx := lc.end.x + 24 * u
	var rw := r.end.x - 28 * u - rx
	var y := r.position.y + 84 * u
	text(ci, Vector2(rx, y), "CHOOSE YOUR PLANET", int(13 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
	var tw := rw / 4.0
	for i in NAMES.size():
		var tr := Rect2(rx + (i % 4) * tw, y + 12 * u + (i / 4) * 92 * u, tw - 10 * u, 84 * u)
		var sel := i == my_pick
		var hov := tr.has_point(mouse)
		ci.draw_rect(tr, Color(COLORS[i].darkened(0.75), 0.9 * fade) if sel else (Color(0.1, 0.12, 0.2, 0.9 * fade) if hov else Color(0.05, 0.07, 0.13, 0.8 * fade)))
		ci.draw_rect(tr, Color(COLORS[i], (1.0 if sel else (0.6 if hov else 0.2)) * fade), false, 2.0 * u if sel else 1.0)
		draw_menu_ball(ci, tr.position + Vector2(tr.size.x * 0.5, 34 * u - (3 * u if hov else 0.0)), 22 * u, COLORS[i], Vector2(0.7, -0.7))
		ctext(ci, tr.position + Vector2(tr.size.x * 0.5, 74 * u), NAMES[i], int(14 * u), Color(1, 1, 1, (1.0 if sel else 0.7) * fade))
		if sel:
			ci.draw_polyline(PackedVector2Array([tr.position + Vector2(8, 12) * u, tr.position + Vector2(13, 17) * u, tr.position + Vector2(22, 7) * u]), Color(0.5, 1.0, 0.6, fade), 2.5 * u)
		ui_buttons.append({"r": tr, "id": "m_pick", "arg": i, "on": true})
	# ---- customizing: coming later ----
	y += 222 * u
	text(ci, Vector2(rx, y), "CUSTOMIZE YOUR PLANET", int(13 * u), Color(0.7, 0.8, 1.0, 0.6 * fade))
	text(ci, Vector2(rx + rw - 110 * u, y), "COMING SOON", int(12 * u), Color(1.0, 0.8, 0.3, (0.6 + 0.3 * sin(t * 3.0)) * fade))
	var cw := rw / 3.0
	for i in CUSTOM_SLOTS.size():
		var cr := Rect2(rx + (i % 3) * cw, y + 10 * u + (i / 3) * 66 * u, cw - 10 * u, 58 * u)
		ci.draw_rect(cr, Color(0.04, 0.05, 0.1, 0.8 * fade))
		ci.draw_rect(cr, Color(1, 1, 1, 0.1 * fade), false, 1.0)
		draw_padlock(ci, cr.position + Vector2(20 * u, 29 * u), 1.0 * u, Color(0.7, 0.75, 0.85, 0.7 * fade))
		text(ci, cr.position + Vector2(40 * u, 26 * u), CUSTOM_SLOTS[i][0], int(14 * u), Color(1, 1, 1, 0.75 * fade))
		text(ci, cr.position + Vector2(40 * u, 44 * u), CUSTOM_SLOTS[i][1], int(11 * u), Color(0.8, 0.86, 1.0, 0.45 * fade))
	text(ci, Vector2(rx, r.end.y - 22 * u), "Your account is saved on this computer. Online accounts come with multiplayer.", int(12 * u), Color(1, 1, 1, 0.45 * fade))


# =====================================================================
# Every frame: connect when needed, follow the lobby
# =====================================================================
func menu_net_update(delta: float) -> void:
	lobby.poll(delta)
	mn_note_t = maxf(0.0, mn_note_t - delta)
	mn_bind_note_t = maxf(0.0, mn_bind_note_t - delta)
	net_update()
	if mn_bind != "" and (state != "menu" or menu_page != "settings" or set_tab != 3):
		mn_bind = ""
	if state != "menu":
		return
	if menu_page in ["servers", "lobby"] and lobby.status == "off":
		net_connect()
	if menu_page == "lobby" and lobby.room.is_empty():
		menu_open("servers")
		if lobby.left_why != "":
			mn_note = lobby.left_why
			mn_note_t = 6.0
	if menu_page == "servers" and not lobby.room.is_empty():
		menu_open("lobby")   # you made or joined a game
	lobby.left_why = ""
	if not lobby.started.is_empty():
		start_from_lobby(lobby.started)
		lobby.started = {}
	# the volume slider follows the mouse while the button is held
	if mn_slider != "":
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			slide_to(mn_slider, mouse.x)
		else:
			mn_slider = ""
			save_settings()


## The host pressed START: everyone builds the same match from the room and the seed.
func start_from_lobby(room: Dictionary) -> void:
	var keep := [n_players, len_idx, difficulty, my_pick]
	net_start(room, lobby.started_seed, lobby.my_id)
	n_players = keep[0]
	len_idx = keep[1]
	difficulty = keep[2]
	my_pick = keep[3]
	if me != null:
		say(me, "The match has started! Click the floating rocks near your planet to mine ore.", Color("b9f6ca"))


## During an online match: pass the host's turns and the players' actions on, and notice who left.
func net_update() -> void:
	if not net_on and lobby.started.is_empty():
		lobby.take_game_msgs()
		return
	if not net_on:
		return
	for gm in lobby.take_game_msgs():
		net_receive(str(gm[0]), gm[1])
	if state != "playing":
		return
	var room: Dictionary = lobby.room
	if lobby.status != "online" or room.is_empty():
		net_go_offline("Lost the connection to the server. The other players' planets are bots now.")
		net_match = false
		return
	if str(room.get("host", "")) != net_host_id:
		net_go_offline("The host left the match. The other players' planets are bots now.")
		return
	if net_host:
		var here := {}
		for p in room.get("players", []):
			here[str(p["id"])] = true
		for lid in net_seat_ids.keys():
			if not here.has(lid) and lid != lobby.my_id:
				net_player_gone(lid)


func net_send(d: Dictionary) -> void:
	lobby.send_game(d)


func draw_menu_extra(ci: CanvasItem, size: Vector2, u: float, fade: float) -> void:
	match menu_page:
		"servers":
			draw_menu_servers(ci, size, u, fade)
		"lobby":
			draw_menu_lobby(ci, size, u, fade)
		"account":
			draw_menu_account(ci, size, u, fade)
		"settings":
			draw_menu_settings(ci, size, u, fade)
		_:
			draw_menu_main(ci, size, u, fade)


func net_connect() -> void:
	lobby.name = acct_name
	lobby.planet = my_pick
	lobby.connect_to(server_url)


func menu_open(page: String) -> void:
	if mn_edit != "":
		edit_commit()
	menu_page = page
	lb_pick_open = false
	menu_t = t


## A circular "redo" arrow: most of a circle with an arrow head at its end.
func reset_icon(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var a0 := -PI * 0.35
	var a1 := a0 + PI * 1.6
	ci.draw_arc(c, r, a0, a1, 24, col, maxf(2.0, r * 0.24), true)
	var tip := c + Vector2.from_angle(a1) * r
	var tang := Vector2.from_angle(a1 + PI * 0.5)
	var nrm := Vector2.from_angle(a1)
	ci.draw_colored_polygon(PackedVector2Array([tip + tang * r * 0.55, tip + nrm * r * 0.5 - tang * r * 0.15, tip - nrm * r * 0.5 - tang * r * 0.15]), col)
