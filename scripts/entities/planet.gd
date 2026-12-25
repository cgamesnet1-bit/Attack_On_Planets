## A player's planet: economy, buildings, workers, damage and looks.
extends RefCounted

var id: int = 0
var name: String = ""
var color: Color = Color.WHITE
var look: Array = [0, 0, 0, 0, 0, 0, 1, 0, 1, 0, 1]   # surface, rings, moons, trails (see drawing/looks.gd)
var control: String = "bot"      # "human" (you), "remote" (another player online) or "bot"
var player: String = ""          # the online player's name
var alive: bool = true
var lane: int = 0
var target_lane: int = 0
var boost_t: float = 0.0         # seconds left of a boost along the lane
var boost_dir: int = 0           # -1 left, 1 right
var orbit_r: float = 0.0
var theta: float = 0.0
var pos: Vector2 = Vector2.ZERO
var spin: float = 0.0
var energy: float = 0.0
var food: float = 0.0
var ore: Array = []
var spent: float = 0.0
var hp: float = 0.0
var max_hp: float = 0.0
var shield_hp: float = 0.0
var shield_flash: float = 0.0
var shield_hit_a: float = 0.0
var buildings: Array = []
var workers: Array = []
var bought: Dictionary = {}
var upgrades: Dictionary = {}
var tech: Array = []
var mats: Dictionary = {}       # materials: metal, copper, crystal, gold, alloy
var hand_cd: float = 0.0         # cooldown between hand-mining / grinding clicks
var bot_hand_t: float = 0.0
# looks and damage
var rough: PackedFloat32Array = PackedFloat32Array()
var dents: Array = []
var cracks: Array = []
var shape: PackedFloat32Array = PackedFloat32Array()
var poly: PackedVector2Array = PackedVector2Array()
var continents: Array = []
var land: Array = []
var craters: Array = []
var details: Array = []
var lights: PackedVector2Array = PackedVector2Array()
var clouds: Array = []
var ocean: Color = Color.BLACK
var land_col: Color = Color.WHITE
var shape_dirty: bool = true
# drawing caches (rebuilt when the shape changes or the sun moves on)
var look_mesh: ArrayMesh = null      # ocean, land, mountains, forests, lakes, craters
var night_mesh: ArrayMesh = null     # the night-side shadow
var night_ang: float = 0.0
var min_r: float = 0.0               # the lowest point of the surface
# combat
var target = null
var firing: bool = false
var bot_run: float = 0.0       # bots: seconds until it reacts to its ring breaking
var in_range: Array = []
var last_hit_by = null
var last_hit_t: float = -99.0
var kills: int = 0
var death_order: int = 0
var killed_by: String = ""
# feedback
var starving: float = 0.0
var food_rate: float = 0.0
var energy_rate: float = 0.0
var pending_e: float = 0.0
var pending_t: float = 0.0
var flash: float = 0.0
var weld: float = 0.0
var floaters: Array = []
# bots
var bot_t: float = 0.0
var aggression: float = 0.5

func hp_frac() -> float:
	return clampf(hp / max_hp, 0.0, 1.0)

func moving() -> bool:
	return lane != target_lane
