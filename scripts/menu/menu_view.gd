extends Node2D
## A thin drawing node of the menu scene. It redraws when the game says the menu is due
## (see view_due in simulation.gd); in between it keeps its last picture.

@export_enum("menu", "menu_back", "moons", "moons_back", "how") var role: String = "menu"
@export var menu: CanvasLayer


func _process(_delta: float) -> void:
	if menu.game != null and menu.game.view_due(role, self):
		queue_redraw()


func _draw() -> void:
	if menu == null or menu.game == null:
		return
	match role:
		"menu_back": menu.draw_menu_back(self)
		"moons": menu.draw_menu_far_moons(self, true)
		"moons_back": menu.draw_menu_far_moons(self, false)
		"how": menu.draw_how_front(self)
		_: menu.draw_menu(self)
