class_name FadeOverlay
extends Control

## Full-screen wash used between the menu and a run. Both calls are awaitable.

@onready var _rect: ColorRect = $Rect


func _ready() -> void:
	_rect.modulate.a = 0.0


## Wash in until the screen is fully covered.
func cover(duration := 0.35) -> void:
	var t := create_tween()
	t.tween_property(_rect, "modulate:a", 1.0, duration)
	await t.finished


## Wash back out to reveal whatever is behind.
func reveal(duration := 0.45) -> void:
	var t := create_tween()
	t.tween_property(_rect, "modulate:a", 0.0, duration)
	await t.finished
