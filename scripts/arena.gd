class_name Arena
extends Node2D

## A rolling region centred on the player rather than a fixed box. It defines
## where things spawn and how far out they get despawned, so the world is
## effectively endless. half_extents is a floor -- the director widens it when
## the camera zooms out so there's always off-screen room to spawn into.

## Floor only -- the director sizes the live region from the player's sensory
## range each frame. Raising this just wastes simulation on fogged-out water.
@export var half_extents := Vector2(760.0, 620.0)
@export var show_bounds := false
@export var line_color := Color(1.0, 1.0, 1.0, 0.14)
@export var line_width := 5.0

var bounds_half := half_extents


func set_region(center: Vector2, half: Vector2) -> void:
	global_position = center
	bounds_half = half
	if show_bounds:
		queue_redraw()


func bounds() -> Rect2:
	return Rect2(global_position - bounds_half, bounds_half * 2.0)


func _draw() -> void:
	if not show_bounds:
		return
	draw_rect(Rect2(-bounds_half, bounds_half * 2.0), line_color, false, line_width)
