class_name DNAClump
extends RefCounted

## Free-floating DNA: purple squiggly strands that clump near the nucleus-less
## centre of the cell and lag behind when the cell accelerates.

const CONTAIN := 0.70  # strands stay inside this fraction of the radius

## When a nucleus is equipped the strands are packed inside its envelope instead
## of drifting loose through the cytoplasm.
var nucleus_center := Vector2.ZERO
var nucleus_radius := 0.0

var _strands: Array = []
var _t := 0.0


func _init(strand_count: int, seed_value: float = 0.0) -> void:
	_t = seed_value * 2.1
	for s in strand_count:
		_strands.append(_make_strand())


func _make_strand() -> Dictionary:
	var node_count := randi_range(6, 9)
	var anchor := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).limit_length(1.0) * 0.2
	var strand := {
		"anchor": anchor,
		"base_ang": randf() * TAU,
		"phase": randf() * TAU,
		"w": randf_range(1.4, 2.6),       # squiggle speed
		"amp": randf_range(0.55, 1.05),   # squiggle amplitude
		"curl": randf_range(-0.35, 0.35), # constant bend -> coiled look
		"seg": randf_range(0.13, 0.20),   # segment length as fraction of radius
		"points": [],
	}
	var p := anchor * 30.0
	for i in node_count:
		strand.points.append(p)
		p += Vector2(4.0, 0.0).rotated(strand.base_ang)
	return strand


func strand_count() -> int:
	return _strands.size()


## A virus tore one loose. Returns how many are left.
func break_strand() -> int:
	if not _strands.is_empty():
		_strands.remove_at(randi() % _strands.size())
	return _strands.size()


## Phosphorus mended one. Returns how many there are now.
func add_strand() -> int:
	_strands.append(_make_strand())
	return _strands.size()


## motion is how far the cell moved this frame, in world units. `obstacles` is
## a list of {pos, r} the strands can't pass through -- the organelle bodies
## suspended in the same cytoplasm.
func update(delta: float, radius: float, motion: Vector2, obstacles := []) -> void:
	_t += delta
	var lag := motion * 0.6
	var housed := nucleus_radius > 0.0
	var limit := nucleus_radius if housed else radius * CONTAIN
	var home := nucleus_center if housed else Vector2.ZERO
	var k_anchor := clampf(delta * 9.0, 0.0, 1.0)
	var k_chain := clampf(delta * 12.0, 0.0, 1.0)

	for strand in _strands:
		var pts: Array = strand.points
		var count := pts.size()
		var seg: float = radius * strand.seg

		# Trailing: outer nodes lag more than the ones near the anchor.
		for i in count:
			pts[i] -= lag * (0.35 + 0.65 * float(i) / float(count))

		pts[0] = pts[0].lerp(home + strand.anchor * limit * 1.1, k_anchor)

		var ang: float = strand.base_ang
		for i in range(1, count):
			ang += strand.curl + sin(_t * strand.w + float(i) * 0.8 + strand.phase) * strand.amp * 0.55
			var target: Vector2 = pts[i - 1] + Vector2(seg, 0.0).rotated(ang)
			pts[i] = pts[i].lerp(target, k_chain)

		for i in count:
			var off: Vector2 = pts[i] - home
			if off.length() > limit:
				pts[i] = home + off.normalized() * limit

		# Shove strands clear of the organelles last, so nothing is left
		# overlapping even if containment wanted the point back.
		for ob in obstacles:
			var centre: Vector2 = ob.pos
			var reach: float = ob.r
			for i in count:
				var away: Vector2 = pts[i] - centre
				var d := away.length()
				if d >= reach:
					continue
				if d > 0.001:
					pts[i] = centre + away / d * reach
				else:
					pts[i] = centre + Vector2(reach, 0.0)


func draw(canvas: CanvasItem, color: Color, radius: float) -> void:
	var w := maxf(1.4, radius * 0.055)
	var halo := color
	halo.a *= 0.35
	for strand in _strands:
		var pts := PackedVector2Array(strand.points)
		if pts.size() < 2:
			continue
		canvas.draw_polyline(pts, halo, w * 2.1, true)
		canvas.draw_polyline(pts, color, w, true)
