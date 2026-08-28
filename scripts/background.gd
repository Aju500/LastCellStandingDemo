class_name Background
extends CanvasLayer

## Sky plus the drifting purple shapes. The sky *becomes* the colour of whatever
## biome the player is in -- not a tint over the base, a full swap -- so a vent
## is unmistakable before it starts burning through the membrane.

const BASE_SKY := Color(0.72, 0.85, 0.93)
const BLEND_SPEED := 1.6
## How much darker the murk beyond vision is than the water you're in.
const FOG_DARKEN := 0.35

@onready var _sky: ColorRect = $Sky

var _target := BASE_SKY


func set_water(water: Color) -> void:
	_target = water


func clear_tint() -> void:
	_target = BASE_SKY


## What the water actually looks like right now.
func current_sky() -> Color:
	return _sky.color if _sky != null else BASE_SKY


## The murk beyond the sensory rim: the same water, darker, so the edge reads.
func fog_color() -> Color:
	return current_sky().darkened(FOG_DARKEN)


func _process(delta: float) -> void:
	if _sky != null:
		_sky.color = _sky.color.lerp(_target, clampf(delta * BLEND_SPEED, 0.0, 1.0))
