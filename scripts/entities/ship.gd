## A mining ship flown by a pilot.
extends RefCounted

var owner = null
var pilot = null
var state: String = "docked"   # docked, out, mine, explore, salvage, back
var pos: Vector2 = Vector2.ZERO
var face: float = 0.0
var target = null
var cargo: Array = []
var mats: Dictionary = {}
var cargo_col: Color = Color.WHITE
var loot: String = ""
var t: float = 0.0
var thrust: bool = false
