extends RefCounted
## Score points for the leaderboard. The game and the lobby server both use this file, so they always
## count the same way. Only matches that started with at least one other real
## player count (ranked_stats in config.gd).

## [key in the records, what it is called, points for each one]
const PARTS := [["played", "Matches played", 10], ["wins", "Wins", 100], ["kills", "Planets destroyed", 25],
	["best_kills", "Most in one match", 20], ["sats", "Satellites looted", 5]]


static func points(stats: Dictionary) -> int:
	var sum := 0
	for p in PARTS:
		sum += int(stats.get(p[0], 0)) * int(p[2])
	return sum


## Stats that came over the internet: whole numbers that can really happen together.
static func clean(s) -> Dictionary:
	var out := {}
	for p in PARTS:
		var v = s.get(p[0], 0) if s is Dictionary else 0
		out[p[0]] = clampi(int(v), 0, 1000000) if (v is float or v is int) else 0
	out["wins"] = mini(out["wins"], out["played"])
	out["kills"] = mini(out["kills"], out["played"] * 7)          # at most 7 others in a match
	out["best_kills"] = mini(out["best_kills"], mini(7, out["kills"]))
	out["sats"] = mini(out["sats"], out["played"] * 60)
	return out
