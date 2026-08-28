class_name CellPreview
extends Control

## The live cell at the centre of the evolution menu. Reuses the in-game
## Membrane, DNAClump and OrganelleRig so what you see here is exactly what you
## take into a run. A slow synthetic current keeps the cilia and tail moving.

const HUE := 0.47
const DRIFT_SPEED := 26.0
## How fast the cell swings round to face the cursor.
const TURN_RATE := 4.0
## Ignore the cursor while it's basically on top of the cell.
const DEAD_ZONE := 12.0

var equipped: Array = []:
	set(value):
		equipped = value.duplicate()
		_rig.configure(equipped)
		queue_redraw()

var _membrane: Membrane
var _dna: DNAClump
var _rig := OrganelleRig.new()
var _t := 0.0
## Which way the whole cell is turned. Everything is simulated in the cell's own
## frame swimming along local +X, and the draw transform spins that frame to
## face the cursor -- so the membrane, DNA, organelles and fibres all turn
## together instead of only the tail swinging around a static body.
var _angle := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_membrane = Membrane.new(randf() * 10.0, 40)
	_dna = DNAClump.new(4, randf() * 10.0)
	_rig.lock_heading = true
	_rig.configure(equipped)
	resized.connect(queue_redraw)


func _process(delta: float) -> void:
	_t += delta
	_membrane.update(delta)

	# Turn the body toward the cursor.
	var toward := get_local_mouse_position() - size * 0.5
	if toward.length() > DEAD_ZONE:
		_angle = lerp_angle(_angle, toward.angle(), clampf(delta * TURN_RATE, 0.0, 1.0))

	# Simulated in the cell's own frame, always swimming along local +X, so the
	# tail and fibres settle instead of chasing a direction that keeps moving.
	var r := _radius()
	var motion := Vector2.RIGHT * DRIFT_SPEED * delta
	_rig.update(delta, r, motion, 0.55)
	_dna.nucleus_center = _rig.nucleus_center()
	_dna.nucleus_radius = _rig.nucleus_radius(r) * 0.80
	_dna.update(delta, r, motion, _rig.dna_obstacles(r))
	queue_redraw()


func _radius() -> float:
	return minf(size.x, size.y) * 0.40


func _draw() -> void:
	var r := _radius()
	if r < 8.0:
		return

	# Everything below draws around the origin in the cell's own frame; this one
	# transform both centres it and turns the whole organism to face the cursor.
	draw_set_transform(size * 0.5, _angle, Vector2.ONE)

	var halo := Color.from_hsv(HUE, 0.55, 0.82, 0.12)
	draw_colored_polygon(_membrane.build(r, 1.13), halo)

	_rig.draw_outside(self, _membrane, r)

	draw_colored_polygon(_membrane.build(r), Color.from_hsv(HUE, 0.34, 1.0, 0.45))
	draw_colored_polygon(_membrane.build(r, 0.8), Color.from_hsv(HUE, 0.42, 0.99, 0.3))
	_rig.draw_nucleus(self, r)
	_dna.draw(self, Color(0.42, 0.18, 0.60, 0.85), r)
	_rig.draw_inside(self, r)

	draw_polyline(_membrane.build_closed(r), Color.from_hsv(HUE, 0.55, 0.82, 0.9),
		maxf(2.0, r * 0.055), true)
	_rig.draw_rim(self, _membrane, r)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
