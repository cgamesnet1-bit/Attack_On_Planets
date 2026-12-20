extends Node2D
## A thin drawing node. The game script (main.gd) does all the real drawing,
## this just tells it what to draw: the star background, the world, the HUD, or the menu.

var game = null
var role: String = "world"   # "bg", "world", "hud" or "menu"


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	if role == "bg":
		game.draw_bg(self)
	elif role == "world":
		game.draw_world(self)
	elif role == "hud":
		game.draw_hud(self)
	else:
		game.draw_menu(self)
