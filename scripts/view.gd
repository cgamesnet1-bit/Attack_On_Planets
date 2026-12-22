extends Node2D
## A thin drawing node. The game script (main.gd) does all the real drawing,
## this just tells it what to draw, and only when that is due (see view_due in simulation.gd):
## a view that is not redrawn keeps its last picture, which costs almost nothing.

var game = null
var role: String = "world"   # "lanes", "range", "world", "hud", "panels", "menu" or "menu_back"


func _process(_delta: float) -> void:
	if game.view_due(role, self):
		queue_redraw()


func _draw() -> void:
	if game == null:
		return
	match role:
		"lanes": game.draw_lanes(self)
		"range": game.draw_range(self)
		"world": game.draw_world(self)
		"hud": game.draw_hud(self)
		"panels": game.draw_panels(self)
		"menu_back": game.draw_menu_back(self)
		"how": game.draw_how_front(self)
		_: game.draw_menu(self)
