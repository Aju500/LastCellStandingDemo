class_name OrganelleIcon
extends Control

## Draws one organelle symbol, scaled to fill this control.

var organelle_id := "":
	set(value):
		organelle_id = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	if organelle_id.is_empty():
		return
	var r := minf(size.x, size.y) * 0.5
	if r > 2.0:
		Organelles.draw_symbol(self, organelle_id, size * 0.5, r * 0.92)
