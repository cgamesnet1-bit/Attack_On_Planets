## An alien worker living on a planet (pilot, grinder, farmer, engineer or explorer).
extends RefCounted

var owner = null
var role: String = ""
var job = null           # the building this worker works at
var visit = null         # engineers walk between buildings
var ang: float = 0.0     # where on the planet (local angle)
var goal: float = 0.0
var t: float = 0.0
var v: float = 0.0
var wt: float = 0.0
var anim: float = 0.0
var walking: bool = false
var working: bool = false
var facing: float = 1.0
var hidden: bool = false
var ship = null
