class_name DnaIcon
extends Control

## The evolution-point symbol: a purple double helix on a pale disc.

const BACKING := Color(0.94, 0.90, 0.99)
const RIM := Color(0.36, 0.16, 0.52)
const STRAND := Color(0.52, 0.24, 0.74)


func _ready() -> void:
	resized.connect(queue_redraw)


static func draw_helix(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, RIM)
	ci.draw_circle(c, r - maxf(1.2, r * 0.13), BACKING)

	var w := maxf(1.2, r * 0.15)
	var span := r * 1.15
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	a.resize(11)
	b.resize(11)
	for i in 11:
		var t := float(i) / 10.0
		var y := -span * 0.5 + span * t
		var x := sin(t * TAU) * r * 0.42
		a[i] = c + Vector2(x, y)
		b[i] = c + Vector2(-x, y)
	ci.draw_polyline(a, STRAND, w, true)
	ci.draw_polyline(b, STRAND, w, true)
	# Rungs where the strands cross the middle.
	for i in [2, 5, 8]:
		ci.draw_line(a[i], b[i], STRAND, w * 0.7, true)


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	if r > 2.0:
		draw_helix(self, size * 0.5, r)
