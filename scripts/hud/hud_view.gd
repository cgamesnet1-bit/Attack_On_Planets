extends Node2D
## One layer of the HUD. It redraws when the game says it is due (see view_due in simulation.gd).

@export_enum("labels", "panels", "front") var role: String = "labels"
@export var hud: CanvasLayer


func _process(_delta: float) -> void:
	if hud.game != null and hud.game.view_due(role, self):
		queue_redraw()


func _draw() -> void:
	if hud != null:
		hud.draw_layer(role, self)
