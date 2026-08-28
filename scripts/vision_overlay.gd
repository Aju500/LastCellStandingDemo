class_name VisionOverlay
extends CanvasLayer

## Fogs everything beyond the cell's sensory range. Sits above the world but
## below the HUD, so the readouts stay legible.

@onready var _rect: ColorRect = $Rect


func set_vision(focus_uv: Vector2, inner_px: float, outer_px: float, fog: Color) -> void:
	var mat := _rect.material as ShaderMaterial
	if mat == null:
		return
	var h := maxf(_rect.size.y, 1.0)
	mat.set_shader_parameter("focus", focus_uv)
	mat.set_shader_parameter("inner", inner_px / h)
	mat.set_shader_parameter("outer", outer_px / h)
	mat.set_shader_parameter("aspect", _rect.size.x / h)
	mat.set_shader_parameter("fog", fog)
