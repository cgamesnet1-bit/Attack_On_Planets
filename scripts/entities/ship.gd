## A mining ship flown by a pilot, or a scout ship flown by an explorer.
extends RefCounted

var owner = null
var pilot = null
var state: String = "docked"   # docked, out, mine, explore (flying to a satellite), salvage (searching it), back
var pos: Vector2 = Vector2.ZERO
var face: float = 0.0
var target = null
var cargo: Array = []
var mats: Dictionary = {}
var cargo_col: Color = Color.WHITE
var haul: Dictionary = {}      # what an Explorer found: {"mats", "energy", "tech"}
var mode: int = 0              # how hard the satellite it is searching is (see EXPLORE_MODES)
var t: float = 0.0
var thrust: bool = false
