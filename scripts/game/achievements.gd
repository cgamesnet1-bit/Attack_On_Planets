extends RefCounted
## Achievements. Each one unlocks one part of how your planet can look (see drawing/looks.gd).
## It only watches the match and never changes it, so it can't put online matches out of step.
## Saved in achievements.cfg in the user folder.

const Game := preload("res://scripts/game/config.gd")
const Looks := preload("res://scripts/drawing/looks.gd")
const FILE := "user://achievements.cfg"
const S := Looks.SURFACE
const R := Looks.RING
const RC := Looks.RING_COL
const T := Looks.TRAIL
const TC := Looks.TRAIL_COL
const M := Looks.MOON
const GROUPS := ["Battles", "Space work", "Secret", "Easter eggs"]
const FIRST_HIDDEN := 2   # groups from here on stay "???" until you find them

## [id, group, name, how to get it, what it unlocks: part and number, how many, what is counted]
## What is counted is one of your records, or one of our own counts (see add()). "" = something that just happens.
const LIST := [
	["first", 0, "Lift-off", "Finish a match", T, 1, 1, "played"],
	["regular", 0, "Regular", "Finish 5 matches", R, 1, 5, "played"],
	["veteran", 0, "Veteran", "Finish 25 matches", RC, 2, 25, "played"],
	["legend", 0, "Space legend", "Finish 100 matches", S, 7, 100, "played"],
	["win", 0, "Last one standing", "Win a match", S, 1, 1, "wins"],
	["win5", 0, "Champion", "Win 5 matches", R, 2, 5, "wins"],
	["win25", 0, "Ruler of the sun", "Win 25 matches", S, 11, 25, "wins"],
	["win50", 0, "Unstoppable", "Win 50 matches", RC, 9, 50, "wins"],
	["kill", 0, "First blast", "Destroy a planet", S, 8, 1, "kills"],
	["kill10", 0, "Demolition crew", "Destroy 10 planets", M, 3, 10, "kills"],
	["kill50", 0, "Planet breaker", "Destroy 50 planets", S, 4, 50, "kills"],
	["triple", 0, "Triple trouble", "Destroy 3 planets in one match", T, 6, 3, "best_kills"],
	["eater", 0, "Planet eater", "Destroy 5 planets in one match", TC, 2, 5, "best_kills"],
	["online", 0, "Better together", "Finish a match with another player", T, 3, 1, "r_played"],
	["online_win", 0, "Friendly fire", "Win a match with another player in it", S, 5, 1, "r_wins"],
	["online10", 0, "Crew mates", "Finish 10 matches with other players", RC, 1, 10, "r_played"],
	["hard", 0, "No mercy", "Win a match against Hard bots", S, 9, 1, ""],
	["crowd", 0, "Crowded sky", "Win a match with 8 planets", R, 3, 1, ""],
	["last_ring", 0, "Last ring", "Win after the solar system falls apart", S, 3, 1, ""],
	["cannons", 0, "Armed to the teeth", "Have 6 Laser Cannons at once", TC, 1, 1, ""],
	["shields", 0, "Can't touch this", "Have 3 Shield Generators at once", TC, 5, 1, ""],

	["sat", 1, "Scavenger", "Loot a satellite", M, 1, 1, "sats"],
	["sat25", 1, "Space janitor", "Loot 25 satellites", M, 7, 25, "sats"],
	["sat100", 1, "Satellite hunter", "Loot 100 satellites", R, 5, 100, "sats"],
	["deep", 1, "Deep search", "Loot a Hard satellite", T, 2, 1, "hard_sats"],
	["tech", 1, "Alien tech", "Find a rare tech", TC, 6, 1, ""],
	["tech3", 1, "Mad scientist", "Have 3 rare techs in one match", M, 2, 1, ""],
	["mine", 1, "Rock puncher", "Break 25 chunks off rocks by hand", R, 6, 25, "mined"],
	["mine250", 1, "Who needs ships?", "Break 250 chunks off rocks by hand", M, 4, 250, "mined"],
	["grind", 1, "Elbow grease", "Grind 50 ores by hand", T, 4, 50, "ground"],
	["gold", 1, "Gold rush", "Hold 10 Gold at once", RC, 3, 1, ""],
	["alloy", 1, "Not from here", "Hold 5 Alien Alloy at once", RC, 5, 1, ""],
	["crew", 1, "Full house", "Have 20 workers at once", M, 5, 1, ""],
	["city", 1, "City planet", "Have 15 buildings at once", R, 4, 1, ""],
	["energy", 1, "Power hungry", "Hold 3000 energy at once", TC, 8, 1, ""],
	["repair", 1, "Good as new", "Repair 300 health in one go", TC, 7, 1, ""],
	["boost", 1, "Need for speed", "Boost 50 times", T, 5, 50, "boosts"],
	["lanes", 1, "Tourist", "Visit every ring in a match (4 or more)", S, 2, 1, ""],
	["collector", 1, "One of each", "Buy everything in the shop in one match", S, 6, 1, ""],
	["fashion", 1, "Fashion planet", "Wear a new surface, ring, moon and trail", M, 6, 1, ""],
	["all", 1, "Master of planets", "Get every other achievement", TC, 11, 59, "others"],

	["thread", 2, "By a thread", "Win with less than 10% health left", RC, 7, 1, ""],
	["peace", 2, "Peace and love", "Win without destroying anyone", RC, 8, 1, ""],
	["hungry", 2, "Forgot the snacks", "Lose a worker because there was no food", TC, 4, 1, ""],
	["out_first", 2, "That was quick", "Be the first planet to go (4 or more)", RC, 4, 1, ""],
	["escape", 2, "Too close!", "Leave a breaking ring in its last second", S, 12, 1, ""],
	["broke", 2, "Completely broke", "Run out of energy", RC, 6, 1, ""],
	["speedy", 2, "In a hurry", "Win in under 10 minutes (4 or more planets)", TC, 9, 1, ""],
	["night", 2, "Night owl", "Finish a match between midnight and 4", S, 13, 1, ""],

	["sun", 3, "Don't poke the sun", "Click the sun in the main menu 20 times", TC, 10, 1, ""],
	["title", 3, "It says Attack On Planets", "Click the game's title 10 times", TC, 3, 1, ""],
	["konami", 3, "Up up down down", "Use a very old code in the main menu", S, 15, 1, ""],
	["idle", 3, "Nice view", "Do nothing in the main menu for 3 minutes", M, 8, 1, ""],
	["flip", 3, "On. Off. On. Off.", "Flip the same setting 20 times in a row", M, 9, 1, ""],
	["picky", 3, "Can't decide", "Change your planet 30 times", S, 10, 1, ""],
	["cheese", 3, "Say cheese", "Put \"cheese\" in your player name", S, 14, 1, ""],
	["edge", 3, "Nothing out there", "Try to leave the solar system 10 times", M, 10, 1, ""],
	["tickle", 3, "That tickles", "Click your planet 25 times with no ore", M, 11, 1, ""],
	["reread", 3, "Extra homework", "Read the whole tutorial again", RC, 10, 1, ""],
	["pause", 3, "Hold on. Okay. Wait.", "Pause 10 times in one match", RC, 11, 1, ""],
]
const CODE := [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT, KEY_B, KEY_A]
const SHOW := 5.0         # seconds a pop-up stays

var game: Game
var file := FILE
var have := {}            # achievement id -> the day you got it
var counts := {"mined": 0, "ground": 0, "boosts": 0, "hard_sats": 0}
var unlocks := {}         # "part:number" -> the achievement that unlocks it
var by_id := {}
var toasts: Array = []    # pop-ups waiting to be shown: [name, line, part, number]
var toast_t := 0.0
var tries := {}           # small counts that are not saved, for this match or this visit to the menu
var lanes_seen := {}
var pages_seen := {}
var idle_t := 0.0
var look_t := 0.0
var last_flip := ""
var code_at := 0
var unsaved := false


func _init(the_game: Game) -> void:
	game = the_game
	for a in LIST:
		by_id[a[0]] = a
		unlocks["%d:%d" % [a[4], a[5]]] = a[0]


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(file) == OK:
		var got = cf.get_value("achievements", "have", {})
		if got is Dictionary:
			for id in got:
				if by_id.has(id):
					have[id] = str(got[id])
		for k in counts:
			counts[k] = int(cf.get_value("achievements", k, 0))
	check(true)   # what your records already earned


func save_file() -> void:
	unsaved = false
	var cf := ConfigFile.new()
	cf.set_value("achievements", "have", have)
	for k in counts:
		cf.set_value("achievements", k, counts[k])
	cf.save(file)


# =====================================================================
# Getting achievements
# =====================================================================
func value(stat: String) -> int:
	if stat == "others":
		return have.size() - (1 if have.has("all") else 0)
	return int(counts[stat]) if counts.has(stat) else int(game.records.get(stat, 0))


## Gives every achievement whose count is high enough. quiet: one pop-up for all of them together.
func check(quiet := false) -> void:
	var fresh: Array = []
	for a in LIST:
		if a[7] != "" and not have.has(a[0]) and value(a[7]) >= int(a[6]):
			if quiet:
				have[a[0]] = Time.get_date_string_from_system()
				fresh.append(a)
			else:
				give(a[0])
	if fresh.size() > 0:
		var a: Array = fresh[0]
		if fresh.size() == 1:
			toasts.append([a[2], reward_name(a), a[4], a[5]])
		else:
			toasts.append(["%d achievements" % fresh.size(), "Your records already earned these", a[4], a[5]])
		save_file()


func give(id: String) -> void:
	if have.has(id):
		return
	have[id] = Time.get_date_string_from_system()
	var a: Array = by_id[id]
	toasts.append([a[2], reward_name(a), a[4], a[5]])
	save_file()
	check()


## Counts something that is saved, like chunks mined by hand.
func add(stat: String) -> void:
	counts[stat] += 1
	unsaved = true
	check()


## Counts something small that is not saved. Gives the achievement at `goal`.
func tick_up(id: String, goal: int) -> void:
	tries[id] = int(tries.get(id, 0)) + 1
	if tries[id] >= goal:
		give(id)


func match_start() -> void:
	lanes_seen.clear()
	tries.clear()


## Every frame. Looks at your planet a few times a second.
func update(delta: float) -> void:
	if not toasts.is_empty():
		if toast_t == 0.0 and game.sound != null:
			game.sound.award()
		toast_t += delta
		if toast_t > SHOW:
			toasts.pop_front()
			toast_t = 0.0
	look_t += delta
	if look_t < 0.25:
		return
	var step := look_t
	look_t = 0.0
	if game.state == "menu":
		idle_t += step
		if idle_t >= 180.0:
			give("idle")
		if unsaved:
			save_file()
		return
	idle_t = 0.0
	var p = game.me
	if game.state != "playing" or p == null or not p.alive:
		return
	if game.count_b(p, "cannon") >= 6: give("cannons")
	if game.count_b(p, "shield") >= 3: give("shields")
	if p.tech.size() >= 1: give("tech")
	if p.tech.size() >= 3: give("tech3")
	if int(p.mats.get("gold", 0)) >= 10: give("gold")
	if int(p.mats.get("alloy", 0)) >= 5: give("alloy")
	if p.workers.size() >= 20: give("crew")
	if p.buildings.size() >= 15: give("city")
	if p.energy >= 3000.0: give("energy")
	if p.energy < 1.0: give("broke")
	lanes_seen[p.lane] = true
	if game.n_lanes >= 4 and lanes_seen.size() >= game.n_lanes: give("lanes")
	if not have.has("collector") and game.SHOP.all(func(it): return int(p.bought.get(it["id"], 0)) > 0): give("collector")


## The match you played in is over, and your records are up to date.
func match_over(won: bool) -> void:
	check()
	var p = game.me
	var many: bool = game.planets.size() >= 4
	if int(Time.get_time_dict_from_system()["hour"]) < 4:
		give("night")
	if many and p.death_order == 1:
		give("out_first")
	if not won:
		return
	if game.bot_level == 2 and game.planets.any(func(o): return o.control == "bot"): give("hard")
	if game.planets.size() == 8: give("crowd")
	if game.collapsing: give("last_ring")
	if p.alive and p.hp < p.max_hp * 0.1: give("thread")
	if p.kills == 0: give("peace")
	if many and game.clock < 600.0: give("speedy")


# =====================================================================
# Things you do in the menu
# =====================================================================
func flipped(which: String) -> void:
	if which != last_flip:
		tries["flip"] = 0
	last_flip = which
	tick_up("flip", 20)


func menu_key(k: int) -> void:
	code_at = code_at + 1 if k == CODE[code_at] else (2 if k == KEY_UP and code_at == 2 else (1 if k == KEY_UP else 0))
	if code_at == CODE.size():
		code_at = 0
		give("konami")


func tutorial_page(page: int) -> void:
	pages_seen[page] = true
	if pages_seen.size() >= 4:
		give("reread")


func check_look() -> void:
	var l: Array = game.my_look
	if int(l[S]) > 0 and int(l[R]) > 0 and int(l[T]) > 0 and (int(l[M]) > 0 or int(l[M + 2]) > 0 or int(l[M + 4]) > 0):
		give("fashion")


# =====================================================================
# What is unlocked
# =====================================================================
## The achievement you still need for this part of a look, or "" when you can use it.
## which: a place in the look list (all three moons share their unlocks, and moon sizes are always free).
func locked_by(which: int, n: int) -> String:
	if which > M:
		if (which - M) % 2 == 1:
			return ""
		which = M
	var id: String = unlocks.get("%d:%d" % [which, n], "")
	return "" if have.has(id) else id


## A look with only the things you have unlocked. The rest goes back to how everyone starts.
func only_mine(look: Array) -> Array:
	var out := look.duplicate()
	for i in out.size():
		if locked_by(i, int(out[i])) != "":
			out[i] = Looks.PLAIN[i]
	return out


func hidden(a: Array) -> bool:
	return int(a[1]) >= FIRST_HIDDEN and not have.has(a[0])


func reward_name(a: Array) -> String:
	var n: int = a[5]
	match int(a[4]):
		S: return "%s surface" % Looks.SURFACES[n]["name"]
		R: return "%s rings" % Looks.RINGS[n]
		RC: return "%s ring color" % Looks.RING_COLS[n][0]
		T: return "%s trail" % Looks.TRAILS[n]
		TC: return "%s trail color" % Looks.TRAIL_COLS[n][0]
	return "%s moon" % Looks.MOONS[n]["name"]


## What the lock on a part of a look says.
func lock_text(id: String) -> Array:
	var a: Array = by_id[id]
	if int(a[1]) == 2:
		return ["Locked", "A secret achievement unlocks this"]
	if int(a[1]) == 3:
		return ["Locked", "An easter egg unlocks this"]
	return ["Locked: " + a[2], a[3]]
