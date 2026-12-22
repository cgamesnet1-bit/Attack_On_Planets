## A broken satellite that Explorers can search for materials and rare tech.
extends RefCounted

var uid: int = 0
var pos: Vector2 = Vector2.ZERO
var vel: Vector2 = Vector2.ZERO
var rot: float = 0.0
var rspin: float = 0.0
var style: int = 0
var mode: int = 0               # how hard it is to search: 0 easy, 1 medium, 2 hard (see EXPLORE_MODES)
var bots_from: float = 0.0       # match time from which bots may send an Explorer, so players get a chance first
var explored: bool = false
var claimed = null           # the ship that is on its way to it or searching it
var fade: float = 1.0
var seed: float = 0.0
var size: float = 0.0           # drawing scale (set when first drawn)
var broken_side: int = 1        # which solar wing snapped off
