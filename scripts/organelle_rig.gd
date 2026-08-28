class_name OrganelleRig
extends RefCounted

## Renders equipped organelles as actual anatomy rather than floating icons, and
## carries the little bit of simulation the external parts need:
##
##   mitochondria / chloroplast  bodies suspended in the cytoplasm, lagging
##                               behind the cell the way the DNA does
##   cilia                       short fibres outside the rim that bend
##                               downstream as water flows past
##   flagellum                   a whipping tail trailing the direction of travel
##   villi / cell wall           rigid structures built onto the rim
##
## Shared by the live PlayerCell and the menu's CellPreview so they can't drift
## out of sync.

const INTERNAL := ["mitochondria", "chloroplast"]

## The nucleus isn't one of the drifting bodies -- it's a big envelope that the
## DNA lives inside, so it gets its own slot and its own containment.
const NUCLEUS_SIZE := 0.46          # of the cell radius
const NUCLEUS_LAG := 0.35
const NUCLEUS_FILL := Color(0.52, 0.30, 0.72, 0.55)
const NUCLEUS_RIM := Color(0.40, 0.20, 0.60, 0.85)

const BODY_LAG := 0.55
const BODY_LIMIT := 0.56      # fraction of radius the bodies stay within
const NUCLEUS_CLEAR_LIMIT := 0.76   # roomier, since they're pushed off centre
const BODY_TILT := 0.7        # starting lean off horizontal, radians
const BODY_SWIRL := 0.005     # how much the cell's motion tumbles them
const OBSTACLE_SCALE := 0.75  # collision circle vs the drawn symbol size

const CILIA_COUNT := 6
const CILIA_COLOR := Color(0.36, 0.74, 0.68, 0.85)
const CILIA_STIFF := 55.0
const CILIA_DAMP := 9.0
const CILIA_FLOW := 1.15      # how hard the current lays them over

const TAIL_COLOR := Color(0.30, 0.58, 0.62, 0.80)
const WALL_COLOR := Color(0.42, 0.50, 0.68, 0.75)
const WALL_PLATES := 9
const VILLI_COLOR := Color(0.55, 0.22, 0.24, 0.95)
const VILLI_COUNT := 9

var equipped: Array = []
## For cells drawn in a rotated frame (the player, the menu preview) the tail
## belongs at the body's back, not wherever the cell happens to be drifting.
var lock_heading := false

var _bodies: Array = []
var _cilia: Array = []
var _nucleus := Vector2.ZERO
var _has_nucleus := false
var _heading := Vector2.RIGHT
var _t := 0.0
var _tail_phase := 0.0


func configure(ids: Array) -> void:
	equipped = ids.duplicate()
	_bodies.clear()
	_cilia.clear()
	_has_nucleus = equipped.has("nucleus")
	_nucleus = Vector2.ZERO

	var inner := []
	for id in equipped:
		if INTERNAL.has(id):
			inner.append(id)
	for i in inner.size():
		# Always off-centre, even when there's only one -- a body sitting dead
		# in the middle reads as a logo rather than an organelle.
		var a := TAU * float(i) / float(maxi(1, inner.size())) + randf_range(0.0, 0.9)
		var anchor := Vector2(cos(a), sin(a)) * randf_range(0.28, 0.44)
		_bodies.append({
			"id": inner[i],
			"anchor": anchor,
			"pos": anchor * 40.0,
			"phase": randf() * TAU,
			"rot": randf_range(-BODY_TILT, BODY_TILT),   # a light lean off horizontal
			"rot_vel": 0.0,
			"spin": randf_range(-0.45, 0.45),
		})

	if equipped.has("cilia"):
		for i in CILIA_COUNT:
			_cilia.append({
				"at": TAU * float(i) / float(CILIA_COUNT) + randf_range(-0.14, 0.14),
				"bend": 0.0,
				"vel": 0.0,
				"phase": randf() * TAU,
				"len": randf_range(0.24, 0.36),
			})


## motion is this frame's displacement; speed_frac is 0..1 of top speed.
func update(delta: float, radius: float, motion: Vector2, speed_frac: float) -> void:
	_t += delta
	_tail_phase += delta * 9.0
	if lock_heading:
		_heading = Vector2.RIGHT
	elif motion.length_squared() > 0.0001:
		_heading = motion.normalized()

	if _has_nucleus:
		_nucleus -= motion * NUCLEUS_LAG
		_nucleus = _nucleus.lerp(Vector2.ZERO, clampf(delta * 6.0, 0.0, 1.0))
		var drift := radius * 0.16
		if _nucleus.length() > drift:
			_nucleus = _nucleus.normalized() * drift

	for b in _bodies:
		b.pos -= motion * BODY_LAG
		var home: Vector2 = b.anchor * radius \
			+ Vector2(0.0, sin(_t * 1.1 + b.phase) * radius * 0.05)
		b.pos = b.pos.lerp(home, clampf(delta * 7.0, 0.0, 1.0))

		# With a nucleus in the way the bodies live in the cytoplasm around it,
		# not on top of it -- same idea as the strands routing around them.
		var limit := radius * (NUCLEUS_CLEAR_LIMIT if _has_nucleus else BODY_LIMIT)
		if _has_nucleus:
			var clear := nucleus_radius(radius) + _symbol_size(radius) * 0.72
			var off: Vector2 = b.pos - _nucleus
			var d := off.length()
			if d < clear:
				b.pos = _nucleus + (off / d if d > 0.01 else Vector2.RIGHT) * clear
		if b.pos.length() > limit:
			b.pos = b.pos.normalized() * limit

		# Free to tumble: a lazy idle spin, plus a shove whenever the cell
		# swings them sideways.
		var swirl: float = motion.cross(b.pos) * BODY_SWIRL
		b.rot_vel = lerpf(b.rot_vel, b.spin + swirl, clampf(delta * 2.5, 0.0, 1.0))
		b.rot += b.rot_vel * delta

	# Water flows past opposite the way we're swimming, laying the fibres over.
	var flow := -_heading if speed_frac > 0.01 else Vector2.ZERO
	for c in _cilia:
		var n := Vector2(cos(c.at), sin(c.at))
		var target: float = n.cross(flow) * CILIA_FLOW * clampf(speed_frac, 0.0, 1.0) \
			+ sin(_t * 3.2 + c.phase) * 0.22
		var acc: float = (target - c.bend) * CILIA_STIFF - c.vel * CILIA_DAMP
		c.vel += acc * delta
		c.bend = clampf(c.bend + c.vel * delta, -1.7, 1.7)


# ---------------------------------------------------------------- drawing

## Behind the cytoplasm: things that stick out into the water.
func draw_outside(ci: CanvasItem, membrane: Membrane, radius: float) -> void:
	if equipped.has("flagellum"):
		_draw_tail(ci, membrane, radius)
	for c in _cilia:
		_draw_cilium(ci, membrane, radius, c)


func _draw_tail(ci: CanvasItem, membrane: Membrane, radius: float) -> void:
	var back := -_heading
	var side := back.orthogonal()
	var base := membrane.at_angle(back.angle(), radius)
	var span := radius * 1.75
	var pts := PackedVector2Array()
	pts.resize(11)
	for i in 11:
		var t := float(i) / 10.0
		pts[i] = base + back * (span * t) \
			+ side * sin(_tail_phase + t * 6.5) * radius * 0.24 * t
	ci.draw_polyline(pts, TAIL_COLOR, maxf(1.8, radius * 0.075), true)


func _draw_cilium(ci: CanvasItem, membrane: Membrane, radius: float, c: Dictionary) -> void:
	var n := Vector2(cos(c.at), sin(c.at))
	var p := membrane.at_angle(c.at, radius, 0.97)
	var dir := n
	var seg: float = radius * c.len / 4.0
	var pts := PackedVector2Array()
	pts.resize(5)
	pts[0] = p
	for k in range(1, 5):
		dir = dir.rotated(c.bend * 0.30)
		p += dir * seg
		pts[k] = p
	ci.draw_polyline(pts, CILIA_COLOR, maxf(1.4, radius * 0.045), true)


func _symbol_size(radius: float) -> float:
	return radius * (0.30 if _bodies.size() <= 1 else 0.25)


func has_nucleus() -> bool:
	return _has_nucleus


func nucleus_center() -> Vector2:
	return _nucleus


func nucleus_radius(radius: float) -> float:
	return radius * NUCLEUS_SIZE if _has_nucleus else 0.0


## The envelope, drawn under the DNA so the strands read as being inside it.
func draw_nucleus(ci: CanvasItem, radius: float) -> void:
	if not _has_nucleus:
		return
	var r := nucleus_radius(radius)
	var pts := PackedVector2Array()
	pts.resize(22)
	for i in 22:
		var a := TAU * float(i) / 22.0
		# Gently lumpy, so it reads as a membrane rather than a drawn circle.
		var d := r * (1.0 + 0.05 * sin(a * 3.0 + _t * 0.9) + 0.035 * sin(a * 5.0 - _t * 0.6))
		pts[i] = _nucleus + Vector2(cos(a), sin(a)) * d
	ci.draw_colored_polygon(pts, NUCLEUS_FILL)
	var ring := pts.duplicate()
	ring.append(pts[0])
	ci.draw_polyline(ring, NUCLEUS_RIM, maxf(1.8, radius * 0.035), true)


## Circles the DNA strands have to route around. The bodies are drawn as
## rotating ellipses; a circle between the two semi-axes is close enough and
## stays honest whatever angle they've tumbled to.
func dna_obstacles(radius: float) -> Array:
	if _bodies.is_empty():
		return []
	var r := _symbol_size(radius) * OBSTACLE_SCALE
	var out := []
	for b in _bodies:
		out.append({"pos": b.pos, "r": r})
	return out


## Suspended in the cytoplasm, drawn over the DNA.
func draw_inside(ci: CanvasItem, radius: float) -> void:
	var sym := _symbol_size(radius)
	for b in _bodies:
		Organelles.draw_symbol(ci, b.id, b.pos, sym, b.rot)


## Rigid structures built onto the rim, drawn over the membrane outline.
func draw_rim(ci: CanvasItem, membrane: Membrane, radius: float) -> void:
	if equipped.has("cell_wall"):
		var ring := membrane.build_closed(radius, 0.96)
		var n := ring.size() - 1
		var per := maxi(2, int(float(n) / float(WALL_PLATES)))
		for plate in WALL_PLATES:
			var run := PackedVector2Array()
			for k in range(per - 1):
				run.append(ring[(plate * per + k) % n])
			if run.size() >= 2:
				ci.draw_polyline(run, WALL_COLOR, maxf(2.2, radius * 0.075), true)

	if equipped.has("villi"):
		var pts := membrane.build(radius)
		var count := pts.size()
		var step := maxi(2, count / VILLI_COUNT)
		for i in range(0, count, step):
			var p: Vector2 = pts[i]
			ci.draw_colored_polygon(PackedVector2Array([
				p.lerp(pts[(i - 1 + count) % count], 0.45),
				p * 1.16,
				p.lerp(pts[(i + 1) % count], 0.45),
			]), VILLI_COLOR)
