extends Node
## Settings, data tables, shared game state and small helpers.
## Every other game script builds on this one (see README: How the code is organized).

const VIEW_SCRIPT := preload("res://scripts/view.gd")
const Planet := preload("res://scripts/entities/planet.gd")
const Worker := preload("res://scripts/entities/worker.gd")
const Ship := preload("res://scripts/entities/ship.gd")
const Rock := preload("res://scripts/entities/rock.gd")
const Satellite := preload("res://scripts/entities/satellite.gd")
const Looks := preload("res://scripts/drawing/looks.gd")
const Score := preload("res://server/score.gd")

# ---------- Match ----------
const MATCH_LENGTHS := [20, 30, 45]   # minutes
const MIN_PLAYERS := 2
const MAX_PLAYERS := 8

# ---------- Space ----------
const SUN_R := 460.0
const LANE0 := 1700.0          # radius of the innermost orbit lane
const LANE_GAP := 760.0        # distance between lanes
const ORBIT_W0 := 0.026        # orbit speed (radians per second) on the innermost lane
const COLLAPSE_TIME := 5.0     # when time is up the rings break, outermost first: seconds to get off a breaking ring
const COLLAPSE_GAP := 25.0     # seconds between one ring being gone and the next one breaking
const FIELD_PAD := 1400.0      # rocks exist this far past the outermost lane
const ROCK_DENSITY := 1.0 / 300000.0
const START_ZOOM := 0.9        # how close the camera starts (scroll to zoom out)

# ---------- Planets ----------
const PLANET_R := 260.0
const BSCALE := 1.3            # size of buildings and aliens on the planet
const NSEG := 128              # points around a planet's outline (dents change these)
const NSLOT := 24              # building spots around a planet
const SPIN_SPEED := 0.016      # how fast planets turn (day and night)
const BASE_HP := 2000.0
const ARMOR_HP := 400.0
const LANE_MOVE_SPEED := 220.0
const LANE_MOVE_COST := 40.0
const BOOST_HOLD := 2.0         # seconds you hold A or D to charge a boost
const BOOST_TIME := 2.0         # how long a boost lasts
const BOOST_SPEED := 700.0      # its top speed along the lane (it speeds up and slows down smoothly)
const BOOST_COST := 50.0

# ---------- Economy ----------
const START_ENERGY := 30.0         # low on purpose: you start by mining rocks by hand
const START_FOOD := 60.0
const FOOD_EAT := 0.045        # food each worker eats per second
const FARM_RATE := 0.15        # food each farmer grows per second
const STARVE_TIME := 25.0      # seconds without food before a worker leaves
const GRIND_TIME := 3.0
const SHIP_SPEED := 250.0
const SHIP_RANGE := 1300.0
const MINE_TIME := 2.4
const SHIP_CARGO := 2
const EXPLORER_SPEED := 1.7     # scout ships are this many times faster than mining ships

# ---------- Combat ----------
const ATTACK_RANGE := 1900.0
const RANGE_STEP := 380.0      # Long-Range Barrels: this much farther per level
const SHOT_COST := 8.0
const CANNON_RELOAD := 2.8
const CANNON_DMG := 40.0
const BOLT_SPEED := 1500.0
const SHIELD_HP := 140.0
const SHIELD_REGEN := 4.0
const REPAIR_COST := 0.45      # energy per health point
const REPAIR_LOCK := 6.0       # no repairs for this many seconds after being hit
const KILL_BONUS := 150.0
const CORE_ENERGY := 0.4       # every planet's core makes a little energy on its own
const LOOT_SHARE := 0.5        # share of a destroyed planet's energy and food the killer gets

const COLORS := [Color("4fc3f7"), Color("ff8a50"), Color("9ccc65"), Color("e57cf0"),
	Color("ffd54f"), Color("ef5350"), Color("4db6ac"), Color("b0bec5")]
const NAMES := ["Azure", "Ember", "Verdant", "Orchid", "Solara", "Crimson", "Lagoon", "Frost"]

const ROLE_HOME := {"pilot": "hangar", "grinder": "mill", "farmer": "farm", "engineer": "workshop", "explorer": "pad"}
const ROOM := {"hangar": 2, "mill": 2, "farm": 3, "workshop": 2, "pad": 2}
const ROLE_SUIT := {"pilot": Color("eceff1"), "grinder": Color("8d6e63"), "farmer": Color("7cb342"), "engineer": Color("ff9800"), "explorer": Color("26a69a")}

const SHOP_TABS := ["Workers", "Buildings", "Defense", "Upgrades"]
const SHOP := [
	{"id": "pilot", "tab": 0, "kind": "worker", "name": "Pilot", "base": 45, "grow": 1.10, "max": 99,
		"desc": "Flies a mining ship to space rocks and brings ore home."},
	{"id": "grinder", "tab": 0, "kind": "worker", "name": "Grinder", "base": 40, "grow": 1.10, "max": 99,
		"desc": "Works a Grinder Mill and turns ore into energy."},
	{"id": "farmer", "tab": 0, "kind": "worker", "name": "Farmer", "base": 35, "grow": 1.08, "max": 99,
		"desc": "Grows food. Every worker eats, and hungry workers slow down."},
	{"id": "engineer", "mats": {"metal": 2}, "tab": 0, "kind": "worker", "name": "Engineer", "base": 80, "grow": 1.2, "max": 99,
		"desc": "Cannons reload faster and repairs cost less."},
	{"id": "explorer", "tab": 0, "kind": "worker", "name": "Explorer", "base": 70, "grow": 1.25, "max": 99,
		"desc": "Flies to any satellite, however far away, and brings back loot and rare tech."},
	{"id": "hangar", "mats": {"metal": 4}, "tab": 1, "kind": "building", "name": "Hangar", "base": 140, "grow": 1.35, "max": 5,
		"desc": "Room for 2 mining ships and their pilots."},
	{"id": "mill", "mats": {"metal": 4}, "tab": 1, "kind": "building", "name": "Grinder Mill", "base": 150, "grow": 1.35, "max": 5,
		"desc": "Room for 2 grinders."},
	{"id": "farm", "mats": {"metal": 2}, "tab": 1, "kind": "building", "name": "Farm", "base": 110, "grow": 1.3, "max": 5,
		"desc": "Room for 3 farmers."},
	{"id": "workshop", "mats": {"metal": 5, "copper": 2}, "tab": 1, "kind": "building", "name": "Workshop", "base": 200, "grow": 1.5, "max": 2,
		"desc": "Room for 2 engineers."},
	{"id": "pad", "mats": {"metal": 4, "copper": 2}, "tab": 1, "kind": "building", "name": "Scout Pad", "base": 150, "grow": 1.4, "max": 4,
		"desc": "Room for 2 explorers and their scout ships."},
	{"id": "cannon", "mats": {"metal": 4, "copper": 3}, "tab": 2, "kind": "building", "name": "Laser Cannon", "base": 220, "grow": 1.4, "max": 6,
		"desc": "Fires at the planet you target. Each shot costs 8 energy."},
	{"id": "shield", "mats": {"copper": 3, "crystal": 3}, "tab": 2, "kind": "building", "name": "Shield Generator", "base": 260, "grow": 1.5, "max": 3,
		"desc": "Soaks up hits before they reach your planet, then recharges."},
	{"id": "range", "mats": {"metal": 5, "crystal": 2}, "tab": 2, "kind": "upgrade", "name": "Long-Range Barrels", "base": 240, "grow": 1.5, "max": 5,
		"desc": "Your cannons shoot farther, so you can hit planets on more lanes."},
	{"id": "engines", "mats": {"copper": 3, "crystal": 2}, "tab": 3, "kind": "upgrade", "name": "Ship Engines", "base": 180, "grow": 1.6, "max": 3,
		"desc": "Ships fly faster and reach farther rocks."},
	{"id": "armor", "mats": {"metal": 8, "gold": 2}, "tab": 3, "kind": "upgrade", "name": "Crust Armor", "base": 260, "grow": 1.6, "max": 3,
		"desc": "+400 max planet health."},
	{"id": "laser", "mats": {"crystal": 3, "gold": 2}, "tab": 3, "kind": "upgrade", "name": "Laser Power", "base": 300, "grow": 1.6, "max": 4,
		"desc": "Every cannon hits 20% harder."},
	{"id": "reach", "mats": {"copper": 2}, "tab": 3, "kind": "upgrade", "name": "Rock Grabber", "base": 80, "grow": 1.6, "max": 4,
		"desc": "Click rocks that are farther from your planet."},
]

const TECH := {
	"plasma": {"name": "Plasma Core", "desc": "Cannons hit 30% harder"},
	"drill": {"name": "Quantum Drill", "desc": "Ships mine twice as fast"},
	"ion": {"name": "Ion Thrusters", "desc": "Ships fly 30% faster and farther"},
	"hydro": {"name": "Hydroponics Kit", "desc": "Farmers grow 50% more food"},
	"hull": {"name": "Nano Hull", "desc": "+500 max health"},
	"capacitor": {"name": "Shield Capacitor", "desc": "Shields hold 50% more and recharge faster"},
	"autogrind": {"name": "Auto-Grinder", "desc": "Grinders work 40% faster"},
	"targeting": {"name": "Targeting AI", "desc": "Cannons reload faster and shoot farther"},
}

# ---------- Exploring satellites (every satellite is one of these, picked at random when it appears) ----------
# chance: how often it appears. time: seconds of searching. mats: least and most of each. tech: chance to find a rare tech.
const EXPLORE_MODES := [
	{"name": "Easy", "chance": 0.45, "time": 15.0, "col": Color("66bb6a"), "energy": [30, 60], "tech": 0.0,
		"mats": {"metal": [2, 4], "copper": [1, 2]}},
	{"name": "Medium", "chance": 0.35, "time": 40.0, "col": Color("ffb300"), "energy": [90, 150], "tech": 0.3,
		"mats": {"metal": [4, 7], "copper": [3, 5], "crystal": [2, 4], "gold": [0, 2]}},
	{"name": "Hard", "chance": 0.2, "time": 80.0, "col": Color("ef5350"), "energy": [220, 350], "tech": 0.8,
		"mats": {"metal": [7, 11], "copper": [5, 8], "crystal": [5, 8], "gold": [3, 6], "alloy": [1, 3]}},
]

# ---------- Materials (from rocks, satellites and destroyed planets) ----------
const MAT_ORDER := ["metal", "copper", "crystal", "gold", "alloy"]
const MATS := {
	"metal": {"name": "Metal", "color": Color("b0bec5")},
	"copper": {"name": "Copper", "color": Color("ff8a50")},
	"crystal": {"name": "Crystal", "color": Color("80deea")},
	"gold": {"name": "Gold", "color": Color("ffd54f")},
	"alloy": {"name": "Alien Alloy", "color": Color("ce93d8")},
}
# ---------- Mining by hand (click rocks, then click your planet) ----------
const HAND_RANGE := 1150.0     # how far from your planet you can click rocks (before upgrades, see hand_range)
const REACH_STEP := 250.0      # Rock Grabber: this much farther per level
const HAND_HITS := 3           # clicks to knock a chunk off a rock
const HAND_GRIND := 4          # clicks on your planet to grind one ore

const ROCK_KINDS := [
	{"name": "stone", "color": Color("8d8478"), "value": 6.0, "weight": 60, "drops": {"metal": 0.15}},
	{"name": "iron", "color": Color("a1665e"), "value": 9.0, "weight": 20, "drops": {"metal": 0.4, "copper": 0.18}},
	{"name": "ice", "color": Color("9ad7ee"), "value": 12.0, "weight": 14, "drops": {"crystal": 0.3, "metal": 0.05}},
	{"name": "gold", "color": Color("ffd54f"), "value": 26.0, "weight": 6, "drops": {"gold": 0.35, "copper": 0.15, "crystal": 0.08}},
]

var state: String = "menu"   # menu, playing, over
var paused: bool = false
var demo: bool = false
var n_players: int = 6
var len_idx: int = 1
var n_lanes: int = 6
var planets: Array = []
var rocks: Array = []
var sats: Array = []
var ships: Array = []
var bolts: Array = []
var fx: Array = []
var pieces: Array = []
var feed: Array = []
var match_t: float = 0.0
var collapsing: bool = false   # time is up: the solar system is breaking apart
var collapse_t: float = 0.0    # seconds until the next step (a ring starts breaking, or is gone)
var collapse_on: float = 0.0   # seconds since the collapse began
var lanes_left: int = 6        # rings that are not gone yet (counts the breaking one)
var breaking: int = -1         # the ring that is breaking right now (-1: none)
var broken: Array = []         # rings drifting apart, for drawing: {lane, t}
var match_len: float = 1800.0
# the ending (hud/ending.gd): seconds since the match was decided, who won, and who went last
const END_PARTY := 3.0         # the title and the fireworks start
const END_SHOW := 8.0          # the results come in
var end_t: float = 0.0
var end_winner: Planet = null
var end_loser: Planet = null
var score_gain: int = 0        # score points this match gave you
var ranked_match: bool = false # started with at least one other real player: only these give score points
var clock: float = 0.0
var t: float = 0.0
var deaths: int = 0
var sat_timer: float = 0.0
var rng := RandomNumberGenerator.new()
var vrng := RandomNumberGenerator.new()   # for looks only (sparks, smoke, camera shake), never the match itself
# online matches (see netplay.gd): every computer runs the same match from the same seed
var net_on: bool = false
var net_match: bool = false     # this match came from an online lobby (stays true when the host leaves)
var net_host: bool = false
var net_seats: Array = []       # set before start_match for an online match: [planet look index, control, player name]
var uid_next: int = 1           # every rock and satellite gets a number, so actions can name them
var font: Font
var stars: Array = []
var nebulae: Array = []
var sun_cells: Array = []
var me: Planet = null          # the local player's planet
var watch: Planet = null       # the planet the camera follows
var cam: Camera2D
var zoom_goal: float = 0.75
var shake: float = 0.0
var view_c: Vector2 = Vector2.ZERO
var cam_off: Vector2 = Vector2.ZERO   # how far you moved the camera away from your planet (turns with the camera)
var cam_drag: bool = false              # the middle mouse button is held down
var boost_hold: float = 0.0             # seconds you have held a boost key: below 0 is left, above 0 is right
var view_r: float = 1000.0
var cur_dark: float = 0.0
var shop_open: bool = false
var shop_tab: int = 0
var shop_anim: float = 0.0     # 0 = closed, 1 = fully slid in
var shop_flash: Dictionary = {} # item id -> when it was bought (green flash)
var shop_shake: Dictionary = {} # item id -> when buying it failed (shake)
var ui_buttons: Array = []
var mouse: Vector2 = Vector2.ZERO
var toast_text: String = ""
var toast_t: float = 0.0
var toast_col: Color = Color.WHITE
var dead_seen: bool = false
var report: bool = false       # `-- --report` prints a summary every game minute (for testing balance)
var report_t: float = 0.0
var shot_file: String = ""
var carried: Array = []        # ore chunks flying home after hand-mining
var sat_sel: int = 0            # uid of the satellite whose explore window is open (0 = closed)
var bench: bool = false        # `-- --bench` measures frame times (see bench_step in main.gd)
var bench_t: float = 0.0
var bench_frames: Array = []
var bench_last_us: int = 0
var bench_draw_us: Dictionary = {}

# =====================================================================
# Helpers
# =====================================================================
func lane_r(i: int) -> float:
	return LANE0 + i * LANE_GAP


## How many rings you can still stay on (without the one that is breaking).
func safe_lanes() -> int:
	return breaking if breaking >= 0 else lanes_left


## True while p has to get off its ring or go down with it.
func in_danger(p: Planet) -> bool:
	return p != null and p.alive and breaking >= 0 and p.target_lane >= breaking


func field_r() -> float:
	return lane_r(n_lanes - 1) + FIELD_PAD


func orbit_w(r: float) -> float:
	return ORBIT_W0 * pow(LANE0 / r, 1.2)


func has_tech(p: Planet, id: String) -> bool:
	return id in p.tech


func upg(p: Planet, id: String) -> int:
	return int(p.upgrades.get(id, 0))


func ship_speed(p: Planet) -> float:
	return SHIP_SPEED * (1.0 + 0.25 * upg(p, "engines")) * (1.3 if has_tech(p, "ion") else 1.0)


func ship_range(p: Planet) -> float:
	return (SHIP_RANGE + 300.0 * upg(p, "engines")) * (1.3 if has_tech(p, "ion") else 1.0)


func explorer_speed(p: Planet) -> float:
	return ship_speed(p) * EXPLORER_SPEED


## About how long a trip takes: fly there, search, fly back.
func explore_time(p: Planet, s: Satellite) -> float:
	return maxf(0.0, p.pos.distance_to(s.pos) - PLANET_R) * 2.0 / explorer_speed(p) + float(EXPLORE_MODES[s.mode]["time"])


func attack_range(p: Planet) -> float:
	return (ATTACK_RANGE + RANGE_STEP * upg(p, "range")) * (1.15 if has_tech(p, "targeting") else 1.0)


func hand_range(p: Planet) -> float:
	return HAND_RANGE + REACH_STEP * upg(p, "reach")


func shield_max(p: Planet) -> float:
	return count_b(p, "shield") * SHIELD_HP * (1.5 if has_tech(p, "capacitor") else 1.0)


func cannon_dmg(p: Planet) -> float:
	var level: float = float(BOTS[bot_level]["dmg"]) if p.control == "bot" else 1.0   # easier bots hit softer
	return level * CANNON_DMG * (1.0 + 0.2 * upg(p, "laser")) * (1.3 if has_tech(p, "plasma") else 1.0)


func can_repair_now(p: Planet) -> bool:
	return clock - p.last_hit_t >= REPAIR_LOCK


func reload_mult(p: Planet) -> float:
	return 1.0 + 0.2 * staffed(p, "engineer") + (0.25 if has_tech(p, "targeting") else 0.0)


func farm_mult(p: Planet) -> float:
	return 1.5 if has_tech(p, "hydro") else 1.0


func repair_discount(p: Planet) -> float:
	return minf(0.4, 0.1 * staffed(p, "engineer"))


func repair_cost(p: Planet) -> int:
	return int(ceil((p.max_hp - p.hp) * REPAIR_COST * (1.0 - repair_discount(p))))


func count_b(p: Planet, kind: String) -> int:
	var n := 0
	for b in p.buildings:
		if b["kind"] == kind:
			n += 1
	return n


func count_w(p: Planet, role: String) -> int:
	var n := 0
	for w in p.workers:
		if w.role == role:
			n += 1
	return n


func staffed(p: Planet, role: String) -> int:
	var n := 0
	for w in p.workers:
		if w.role == role and w.job != null:
			n += 1
	return n


func capacity(p: Planet, role: String) -> int:
	var kind: String = ROLE_HOME[role]
	return count_b(p, kind) * int(ROOM[kind])


func shop_item(id: String) -> Dictionary:
	for it in SHOP:
		if it["id"] == id:
			return it
	return {}


## The items in one tab, in order.
func shop_items(tab: int) -> Array:
	var out: Array = []
	for it in SHOP:
		if int(it["tab"]) == tab:
			out.append(it)
	return out


func surface_r(p: Planet, a: float) -> float:
	if p.shape.size() < NSEG:
		return PLANET_R
	var f := fposmod(a, TAU) / TAU * NSEG
	var i0 := int(f) % NSEG
	var i1 := (i0 + 1) % NSEG
	return lerpf(p.shape[i0], p.shape[i1], f - floorf(f))


## A point on a building, in world space. local.y negative is "up", away from the planet.
func bpoint(p: Planet, b: Dictionary, local: Vector2) -> Vector2:
	var a: float = b["a"]
	var wa := a + p.spin
	var base := p.pos + Vector2.from_angle(wa) * (surface_r(p, a) - 3.0)
	return base + (local * BSCALE).rotated(wa + PI / 2.0)


func alive_planets() -> Array:
	var out: Array = []
	for p in planets:
		if p.alive:
			out.append(p)
	return out


func power(p: Planet) -> int:
	return int(p.energy + p.spent + p.kills * 500 + p.tech.size() * 150 + mat_total(p) * 4)




func can_control() -> bool:
	return state == "playing" and me != null and me.alive
# =====================================================================
# Benchmark (`-- --demo --bench --zoom=0.08`): after a 3 s warm-up, measures 10 s of frames
# and prints average / p95 / worst frame time, draw calls and the time spent drawing parts of the world.
# =====================================================================
func bench_step() -> void:
	var now := Time.get_ticks_usec()
	if bench_last_us > 0 and t > 3.0:
		bench_frames.append(float(now - bench_last_us) / 1000.0)
		bench_draw_us["calls"] = int(bench_draw_us.get("calls", 0)) + int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	bench_last_us = now
	if t > 13.0:
		var f: Array = bench_frames.duplicate()
		f.sort()
		var n := f.size()
		var sum := 0.0
		for x in f:
			sum += x
		var line := "BENCH frames %d  avg %.2f ms  p95 %.2f  worst %.2f  draw calls %d  rocks %d" % [
			n, sum / n, f[int(n * 0.95)], f[n - 1], int(bench_draw_us["calls"]) / n, rocks.size()]
		for k in bench_draw_us:
			if k != "calls":
				line += "  %s %.2f ms" % [k, float(bench_draw_us[k]) / 1000.0 / n]
		print(line)
		get_tree().quit()


## Adds the time since `since` (microseconds) to a benchmark bucket and returns the current time.
func bench_mark(key: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	if bench and t > 3.0:
		bench_draw_us[key] = int(bench_draw_us.get(key, 0)) + (now - since)
	return now


# =====================================================================
# Materials and hand-mining helpers
# =====================================================================
## Materials an item costs (grows with how many you bought). Rebuilding your only hangar/mill/farm is free.
func mat_cost(p: Planet, id: String) -> Dictionary:
	var base: Dictionary = shop_item(id).get("mats", {})
	if base.is_empty() or (id in ["hangar", "mill", "farm"] and count_b(p, id) == 0):
		return {}
	var n := int(p.bought.get(id, 0))
	var out := {}
	for m in base:
		out[m] = int(ceil(float(base[m]) * (1.0 + 0.5 * n)))
	return out


func add_mats(p: Planet, d: Dictionary) -> void:
	for m in d:
		p.mats[m] = int(p.mats.get(m, 0)) + int(d[m])


func mat_total(p: Planet) -> int:
	var s := 0
	for m in p.mats:
		s += int(p.mats[m])
	return s


## Materials found in one chunk of a rock.
func roll_drops(rk: Rock) -> Dictionary:
	var out := {}
	for m in rk.drops:
		if rng.randf() < float(rk.drops[m]):
			out[m] = 1 + (1 if rng.randf() < 0.2 else 0)
	return out


## The rock under a world position (or null).
func pick_rock(wp: Vector2):
	var best = null
	var best_d := INF
	var extra := 14.0 / maxf(cam.zoom.x, 0.05)
	for rk in rocks:
		if rk.dead:
			continue
		var d: float = rk.pos.distance_to(wp)
		if d < rk.size() + extra and d < best_d:
			best_d = d
			best = rk
	return best


## The Grinder Mill that hand grinding uses: the one you already started on, or else the first one (null if there is none).
func hand_mill(p: Planet):
	var best = null
	for b in p.buildings:
		if b["kind"] == "mill" and float(b["built"]) >= 1.0:
			if best == null or float(b.get("hand", 0.0)) > float(best.get("hand", 0.0)):
				best = b
	return best


## The satellite within a distance of a world position (or null).
func pick_sat(wp: Vector2, reach: float):
	var best = null
	for s in sats:
		var d: float = s.pos.distance_to(wp)
		if d < reach and not s.explored:
			reach = d
			best = s
	return best


## The planet whose edge is within a distance of a world position (or null).
func pick_planet(wp: Vector2, extra: float):
	var best = null
	var best_d := PLANET_R + extra
	for p in planets:
		var d: float = p.pos.distance_to(wp)
		if p.alive and d < best_d:
			best_d = d
			best = p
	return best


## What a click at a world position does: ["grind" (your planet), null], ["mine", rock], ["sat", satellite],
## ["target", planet] or ["", null]. Satellites go before rocks: zoomed out, a rock is easy to hit by accident.
func pick_at(wp: Vector2) -> Array:
	var z := maxf(cam.zoom.x, 0.05)
	var o = pick_planet(wp, 0.0)
	var sat = null if o != null else pick_sat(wp, maxf(90.0, 30.0 / z))
	var rk = null if o != null or sat != null else pick_rock(wp)
	if sat == null and rk == null:   # nothing right under the mouse: what is close by?
		if o == null and wp.distance_to(me.pos) < PLANET_R + 90.0:   # the buildings on your planet
			o = me
		if o == null:
			sat = pick_sat(wp, 90.0 / maxf(z, 0.3))
		if o == null and sat == null:
			o = pick_planet(wp, 60.0 / maxf(z, 0.1))
	if sat != null:
		return ["sat", sat]
	if rk != null:
		return ["mine", rk]
	if o == me:
		return ["grind", null]
	return ["target", o] if o != null else ["", null]


# =====================================================================
# Main menu, settings and records (saved in the user folder)
# =====================================================================
const DIFFS := ["Easy", "Normal", "Hard"]
## How good the bots are on Easy, Normal and Hard.
## think: how slowly they decide. income: energy their grinders make. dmg: how hard their cannons hit.
## loot: how much of the normal loot they get for destroying a planet. crew, cannons, shields, upgrades: the most
## they will buy (upgrades: levels of each). peace: seconds before they attack first. bold: how often they start a fight.
## repair_at: they repair below this health, repair: how often they think of it. explorers: how many they hire.
## sat_mode: the hardest satellites they search (0 easy, 1 medium, 2 hard).
const BOTS := [
	{"think": 3.0, "income": 0.5, "dmg": 0.5, "loot": 0.3, "crew": 9, "cannons": 1, "shields": 0, "upgrades": 0,
		"peace": 540.0, "bold": 0.3, "repair_at": 0.4, "repair": 0.25, "explorers": 1, "sat_mode": 0},
	{"think": 1.4, "income": 0.8, "dmg": 0.8, "loot": 0.6, "crew": 18, "cannons": 3, "shields": 1, "upgrades": 1,
		"peace": 300.0, "bold": 0.7, "repair_at": 0.55, "repair": 0.6, "explorers": 1, "sat_mode": 1},
	{"think": 0.7, "income": 1.25, "dmg": 1.0, "loot": 1.0, "crew": 999, "cannons": 6, "shields": 3, "upgrades": 9,
		"peace": 150.0, "bold": 1.0, "repair_at": 0.7, "repair": 1.0, "explorers": 2, "sat_mode": 2},
]
const BOT_SAT_WAIT := [5.0, 8.0]       # seconds bots leave a new satellite alone (least and most)
const SETTINGS_FILE := "user://settings.cfg"
const RECORDS_FILE := "user://records.cfg"
var difficulty: int = 1        # what you picked for practice matches and new lobbies
var bot_level: int = 1         # the bots in the match being played (online: what the lobby says)
var my_pick: int = 0           # which planet (name and color) you play as
var tut_done: bool = true       # false until a new player has gone through every how-to-play page
var opt_fullscreen: bool = false
var opt_vsync: bool = true
var opt_fps: bool = false
var opt_shake: bool = true
var opt_hints: bool = true     # the STEP 1/2/3 hints at the start of a match
var opt_tips: bool = true      # tips at the bottom of the main menu
var opt_fps_cap: int = 3       # index into FPS_CAPS, used when V-Sync is off
var opt_quality: int = 2        # index into QUALITIES: how detailed everything is drawn
const QUALITIES := ["Low", "Medium", "High"]
const FPS_CAPS := [30, 60, 120, 144, 0]
var vol_master: float = 0.8
var vol_music: float = 0.6
var vol_sfx: float = 0.8
# your account (saved on this computer for now)
var acct_name: String = ""
var acct_id: String = ""
var acct_since: String = ""
var acct_key: String = ""         # a secret only this computer knows: it keeps other people off your leaderboard score
var my_look: Array = Looks.PLAIN.duplicate()   # your planet's surface, rings, moons and trails (see looks.gd)
# online
const DEFAULT_SERVER := "wss://attack-on-planets-lobby.onrender.com"
const LOCAL_SERVER := "ws://127.0.0.1:8910"
var server_url: String = DEFAULT_SERVER
var records: Dictionary = {"played": 0, "wins": 0, "kills": 0, "best_kills": 0, "sats": 0, "last": [],
	"r_played": 0, "r_wins": 0, "r_kills": 0, "r_best_kills": 0, "r_sats": 0}   # r_: only matches with another real player, for the leaderboard
var awards = null            # your achievements (achievements.gd), made by main.gd
var my_sats: int = 0           # satellites your explorers searched this match



# ---- key bindings (Settings > Controls); every keyboard action can be changed ----
# [action, what it does, default key]
const KEY_ACTIONS := [
	["lane_out", "Move one lane out", KEY_W], ["lane_in", "Move one lane in", KEY_S],
	["boost_left", "Hold: boost left", KEY_A], ["boost_right", "Hold: boost right", KEY_D],
	["target", "Next target in range", KEY_T], ["fire", "Start / stop firing", KEY_F],
	["repair", "Repair", KEY_R], ["zoom_in", "Zoom in", KEY_EQUAL], ["zoom_out", "Zoom out", KEY_MINUS], ["center", "Back to your planet", KEY_SPACE],
	["shop", "Open / close the shop", KEY_B], ["tab_prev", "Previous shop tab", KEY_Q],
	["tab_next", "Next shop tab", KEY_E], ["buy1", "Buy item 1", KEY_1], ["buy2", "Buy item 2", KEY_2],
	["buy3", "Buy item 3", KEY_3], ["buy4", "Buy item 4", KEY_4], ["buy5", "Buy item 5", KEY_5]]
# the default keys changed once: a settings file from before that gets the new ones, unless you had picked your own
const KEYS_VERSION := 2
const OLD_KEYS := {"tab_prev": KEY_A, "tab_next": KEY_D, "buy1": KEY_Z, "buy2": KEY_X, "buy3": KEY_C, "buy4": KEY_V, "buy5": KEY_N}
var keys: Dictionary = {}       # action -> physical keycode


func default_keys() -> void:
	for a in KEY_ACTIONS:
		keys[a[0]] = a[2]


## Is this key the one set for that action?
func key_is(k: int, action: String) -> bool:
	return k != KEY_NONE and int(keys.get(action, KEY_NONE)) == k


## The key's name for showing on screen, like "W" or "Space".
func key_name(action: String) -> String:
	var k: int = int(keys.get(action, KEY_NONE))
	if k == KEY_NONE:
		return "-"
	match k:
		KEY_EQUAL: return "="
		KEY_MINUS: return "-"
	return OS.get_keycode_string(k)


## Give an action a new key. Another action that used that key gets this one's old key.
func set_key(action: String, k: int) -> void:
	var old: int = int(keys.get(action, KEY_NONE))
	for a in KEY_ACTIONS:
		if a[0] != action and int(keys.get(a[0], KEY_NONE)) == k:
			keys[a[0]] = old
	keys[action] = k


func load_settings() -> void:
	default_keys()
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_FILE) == OK:
		opt_fullscreen = cf.get_value("video", "fullscreen", false)
		opt_vsync = cf.get_value("video", "vsync", true)
		opt_fps = cf.get_value("video", "fps", false)
		opt_shake = cf.get_value("game", "shake", true)
		opt_hints = cf.get_value("game", "hints", true)
		opt_tips = cf.get_value("game", "tips", true)
		tut_done = cf.get_value("game", "tutorial_done", true)   # files from before this was saved: not a new player
		opt_fps_cap = clampi(cf.get_value("video", "fps_cap", 3), 0, FPS_CAPS.size() - 1)
		opt_quality = clampi(cf.get_value("video", "quality", 2), 0, QUALITIES.size() - 1)
		vol_master = clampf(cf.get_value("audio", "master", 0.8), 0.0, 1.0)
		vol_music = clampf(cf.get_value("audio", "music", 0.6), 0.0, 1.0)
		vol_sfx = clampf(cf.get_value("audio", "sfx", 0.8), 0.0, 1.0)
		acct_name = cf.get_value("account", "name", "")
		acct_id = cf.get_value("account", "id", "")
		acct_since = cf.get_value("account", "since", "")
		acct_key = str(cf.get_value("account", "key", ""))
		my_look = Looks.clean(cf.get_value("account", "look", []))
		server_url = cf.get_value("online", "server", DEFAULT_SERVER)
		n_players = clampi(cf.get_value("match", "players", n_players), MIN_PLAYERS, MAX_PLAYERS)
		len_idx = clampi(cf.get_value("match", "length", len_idx), 0, MATCH_LENGTHS.size() - 1)
		difficulty = clampi(cf.get_value("match", "difficulty", difficulty), 0, DIFFS.size() - 1)
		my_pick = clampi(cf.get_value("match", "planet", my_pick), 0, NAMES.size() - 1)
		var old_file: bool = int(cf.get_value("keys", "version", 1)) < KEYS_VERSION
		var saved := {}   # the keys you had in the settings file
		for a in KEY_ACTIONS:
			if cf.has_section_key("keys", a[0]):
				var k := int(cf.get_value("keys", a[0]))
				if not (old_file and OLD_KEYS.get(a[0], KEY_NONE) == k):
					saved[a[0]] = k
		# an action with a new default key you already gave to something else starts without a key
		for a in KEY_ACTIONS:
			keys[a[0]] = saved.get(a[0], KEY_NONE if a[2] in saved.values() else a[2])
	var rf := ConfigFile.new()
	if rf.load(RECORDS_FILE) == OK:
		for k in records.keys():
			records[k] = rf.get_value("records", k, records[k])
	# a new player gets a name and a player id the first time the game starts
	if acct_id == "":
		tut_done = int(records["played"]) > 0
		var r := RandomNumberGenerator.new()
		r.randomize()
		acct_id = "%06X" % r.randi_range(0, 0xFFFFFF)
		acct_name = "Pilot" + str(r.randi_range(100, 999))
		acct_since = Time.get_date_string_from_system()
		save_settings()
	if acct_key.length() < 16:
		acct_key = Crypto.new().generate_random_bytes(16).hex_encode()
		save_settings()


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("video", "fullscreen", opt_fullscreen)
	cf.set_value("video", "vsync", opt_vsync)
	cf.set_value("video", "fps", opt_fps)
	cf.set_value("game", "shake", opt_shake)
	cf.set_value("game", "hints", opt_hints)
	cf.set_value("game", "tips", opt_tips)
	cf.set_value("game", "tutorial_done", tut_done)
	cf.set_value("video", "fps_cap", opt_fps_cap)
	cf.set_value("video", "quality", opt_quality)
	cf.set_value("audio", "master", vol_master)
	cf.set_value("audio", "music", vol_music)
	cf.set_value("audio", "sfx", vol_sfx)
	cf.set_value("account", "name", acct_name)
	cf.set_value("account", "id", acct_id)
	cf.set_value("account", "since", acct_since)
	cf.set_value("account", "key", acct_key)
	cf.set_value("account", "look", my_look)
	cf.set_value("online", "server", server_url)
	cf.set_value("match", "players", n_players)
	cf.set_value("match", "length", len_idx)
	cf.set_value("match", "difficulty", difficulty)
	cf.set_value("match", "planet", my_pick)
	cf.set_value("keys", "version", KEYS_VERSION)
	for a in KEY_ACTIONS:
		cf.set_value("keys", a[0], keys[a[0]])
	cf.save(SETTINGS_FILE)


func save_records() -> void:
	var rf := ConfigFile.new()
	for k in records.keys():
		rf.set_value("records", k, records[k])
	rf.save(RECORDS_FILE)


## On Low the game is drawn at 720p and stretched over the window: a big screen has more than twice as many
## dots to fill, which is what an old graphics card is slowest at. Called again when the window changes size.
func apply_quality() -> void:
	if not is_inside_tree():   # main.gd calls this again when the game is ready
		return
	var w := get_window()
	if not w.size_changed.is_connected(apply_quality):
		w.size_changed.connect(apply_quality)
	var want := Window.CONTENT_SCALE_MODE_VIEWPORT if opt_quality == 0 and w.size.y > 800 else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if w.content_scale_mode != want:
		w.content_scale_mode = want


func apply_video() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if opt_fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if opt_vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0 if opt_vsync else FPS_CAPS[opt_fps_cap]
	apply_quality()


## Called once when a match you played in ends.
## The last one standing (or the last to go, if the collapse took everybody who was left).
func i_won() -> bool:
	return me != null and (me.alive or (alive_planets().is_empty() and me.death_order == deaths))


## Your stats from matches with at least one other real player. Score points and the leaderboard use these.
func ranked_stats() -> Dictionary:
	var out := {}
	for p in Score.PARTS:
		out[p[0]] = int(records["r_" + str(p[0])])
	return out


func record_match() -> void:
	if me == null:
		return
	var won := i_won()
	var before: int = Score.points(ranked_stats())
	var mins := clock / 60.0
	records["played"] = int(records["played"]) + 1
	records["wins"] = int(records["wins"]) + (1 if won else 0)
	records["kills"] = int(records["kills"]) + me.kills
	records["best_kills"] = maxi(int(records["best_kills"]), me.kills)
	records["sats"] = int(records["sats"]) + my_sats
	if ranked_match:
		records["r_played"] = int(records["r_played"]) + 1
		records["r_wins"] = int(records["r_wins"]) + (1 if won else 0)
		records["r_kills"] = int(records["r_kills"]) + me.kills
		records["r_best_kills"] = maxi(int(records["r_best_kills"]), me.kills)
		records["r_sats"] = int(records["r_sats"]) + my_sats
	score_gain = Score.points(ranked_stats()) - before
	var last: Array = records["last"]
	last.push_front({"won": won, "alive": me.alive, "kills": me.kills, "min": mins, "players": planets.size(),
		"diff": bot_level, "name": me.name, "date": Time.get_date_string_from_system()})
	while last.size() > 6:
		last.pop_back()
	records["last"] = last
	save_records()
	if awards != null:
		awards.match_over(won)


## Seconds as "1:05".
func mmss(sec: float) -> String:
	var s := int(ceil(maxf(0.0, sec)))
	return "%d:%02d" % [s / 60, s % 60]


## The satellite whose explore window is open (null when it is closed).
func sel_sat() -> Satellite:
	if sat_sel != 0:
		for s in sats:
			if s.uid == sat_sel and not s.explored:
				return s
	return null


## How many satellites drift around: more when there are more planets to share them.
func sat_count() -> int:
	return 4 + int(planets.size() * 1.5)


var sound: Node = null            # scripts/audio/sound.gd, made in main.gd

func apply_volumes() -> void:
	if sound != null:
		sound.set_volumes(vol_master, vol_music, vol_sfx)
