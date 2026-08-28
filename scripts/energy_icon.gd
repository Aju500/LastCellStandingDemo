class_name EnergyIcon
extends Control

## Yellow lightning bolt on a white disc with a black rim.

const BOLT: Array = [
	Vector2(0.60, 0.04),
	Vector2(0.24, 0.55),
	Vector2(0.44, 0.55),
	Vector2(0.38, 0.96),
	Vector2(0.76, 0.42),
	Vector2(0.55, 0.42),
]

const RIM := Color(0.06, 0.06, 0.07)
const FACE := Color(1.0, 1.0, 1.0)
const BOLT_FILL := Color(1.0, 0.82, 0.12)
const BOLT_EDGE := Color(0.48, 0.33, 0.02, 0.85)


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	if r <= 2.0:
		return

	draw_circle(c, r, RIM)
	draw_circle(c, r - maxf(1.5, r * 0.12), FACE)

	var span := r * 1.6
	var pts := PackedVector2Array()
	pts.resize(BOLT.size())
	for i in BOLT.size():
		pts[i] = c + (BOLT[i] - Vector2(0.5, 0.5)) * span
	draw_colored_polygon(pts, BOLT_FILL)

	var edge := pts.duplicate()
	edge.append(pts[0])
	draw_polyline(edge, BOLT_EDGE, maxf(1.0, r * 0.07), true)
