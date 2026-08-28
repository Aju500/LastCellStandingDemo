class_name Cell
extends Node2D

## Base organism: deformable membrane + cytoplasm.
##
## Cells physically collide. A larger cell doesn't swallow a smaller one on
## contact -- it presses on the membrane, draining `integrity`, and only absorbs
## once the membrane ruptures. Integrity recovers if you break off the attack.
##
## Only "detailed" cells (the player) are translucent and carry visible DNA.
## Everyone else renders solid -- you can't see inside a stranger.

const INTEGRITY_REGEN := 0.38

var radius := 30.0
var max_radius := 9999.0
var velocity := Vector2.ZERO
var max_speed := 250.0
var accel := 1100.0
var hue := 0.47
var alive := true
var dying := false
var detailed := false
## One drop roll per corpse, whatever killed it.
var drop_rolled := false
## Boss parts stay put no matter how far you swim or how small they look.
var no_despawn := false
## Cells sharing a squad are one organism: they don't grind each other down.
var squad: Object = null
## Something else owns this cell's position and velocity, so it must not run its
## own integration -- steering would damp away whatever the owner just set.
var driven := false

## 1.0 = intact membrane, 0.0 = ruptured.
var integrity := 1.0
## Ceiling that integrity heals back to. Mercury scars this down permanently.
var max_integrity := 1.0
var breached_this_frame := false
## Upgrade / organelle hooks.
var integrity_regen_mult := 1.0
var breach_resist := 0.0
## Integrity per second this cell gouges out of anything pressed against it.
var villi_power := 0.0
## Integrity per second a dashing cell tears out of whatever it slams into.
var impact_power := 0.0
## Multiplier on the breach damage this cell deals.
var breach_bonus := 1.0
## While set, velocity is left alone and merely decays -- a dash coasting out
## rather than being dragged back to the steering direction.
var velocity_locked := false
var velocity_damping := 2.6

var membrane: Membrane
var dna: DNAClump

var _desired := Vector2.ZERO   # unit-ish steering direction
var _prev_vel := Vector2.ZERO
var _jitter_timer := 0.0


## budget_radius is the radius *as it will appear on screen* -- once everything
## scales with the player the camera zooms out to match, so apparent size is what
## should decide the point count, not raw world radius.
func setup(r: float, h: float, is_detailed := false, strands := 0,
		budget_radius := -1.0) -> void:
	radius = r
	hue = h
	detailed = is_detailed
	var s := randf() * 10.0
	membrane = Membrane.new(s, _point_budget(budget_radius if budget_radius > 0.0 else r, is_detailed))
	if is_detailed:
		dna = DNAClump.new(strands if strands > 0 else clampi(int(r / 9.0), 3, 7), s)
	_jitter_timer = randf() * 0.6


func _point_budget(r: float, is_detailed: bool) -> int:
	if is_detailed:
		return 36
	if r < 22.0:
		return 12
	if r < 70.0:
		return 18
	return 26


func _ready() -> void:
	if membrane == null:
		setup(radius, hue, detailed)


func _physics_process(delta: float) -> void:
	if not alive:
		return

	# Membranes only knit back together once nothing is pressing on them.
	if breached_this_frame:
		breached_this_frame = false
	else:
		integrity = minf(max_integrity,
			integrity + delta * INTEGRITY_REGEN * integrity_regen_mult)

	steer(delta)
	var prev := global_position
	if driven:
		pass    # the owner already placed us this frame
	elif velocity_locked:
		velocity = velocity.lerp(Vector2.ZERO, clampf(delta * velocity_damping, 0.0, 1.0))
		global_position += velocity * delta
	else:
		velocity = velocity.move_toward(_desired * max_speed, accel * delta)
		global_position += velocity * delta

	var motion := global_position - prev
	var dv := velocity - _prev_vel
	_prev_vel = velocity   # kept current even while hidden, so returning doesn't pop

	# Offscreen cells still swim and hunt, they just stop animating their skin.
	if not visible:
		return

	membrane.impulse_directional(to_local_dir(dv), dv.length() / maxf(max_speed, 1.0) * 0.9)

	_jitter_timer -= delta
	if _jitter_timer <= 0.0:
		_jitter_timer = randf_range(0.35, 0.9)
		membrane.jitter(0.35)

	membrane.update(delta)
	# Organelles settle first, then the DNA routes around where they ended up.
	# The other order pushes strands clear of last frame's positions, which the
	# bodies then move out from under -- visibly overlapping while swimming.
	update_extras(delta, motion)
	if dna != null:
		dna.update(delta, radius, motion, dna_obstacles())
	queue_redraw()


## Overridden by player / enemy to fill in _desired.
func steer(_delta: float) -> void:
	pass


## Drawn under the cytoplasm: parts that stick out into the water.
func draw_beneath() -> void:
	pass


## Drawn over the DNA but under the membrane outline: bodies in the cytoplasm.
func draw_organelles() -> void:
	pass


## Drawn over the membrane outline: villi, walls and the like.
func draw_extras() -> void:
	pass


## Called once per simulated frame with this frame's displacement.
func update_extras(_delta: float, _motion: Vector2) -> void:
	pass


## Drawn under the DNA: the nuclear envelope, if there is one.
func draw_nucleus() -> void:
	pass


## Bounced off something heavier mid-dash.
func on_recoil() -> void:
	pass


## Things inside the cell the DNA strands must route around.
func dna_obstacles() -> Array:
	return []


## The membrane is simulated in the cell's own frame, so any world-space
## direction handed to it has to be un-rotated first. Matters for the player,
## which turns to face the cursor; a no-op for everything else.
func to_local_dir(world_dir: Vector2) -> Vector2:
	return world_dir if is_zero_approx(rotation) else world_dir.rotated(-rotation)


func absorb(other: Cell) -> void:
	radius = minf(max_radius, sqrt(radius * radius + other.radius * other.radius * 0.85))
	membrane.pulse(0.55)
	on_grown(other.radius)


func on_grown(_eaten_radius: float) -> void:
	pass


## Fade out and free. `violent` is for virus bursts: bigger, faster, expanding.
func begin_death(violent := false) -> void:
	if dying:
		return
	alive = false
	dying = true
	if membrane != null:
		membrane.pulse(1.5 if violent else 0.45)
		membrane.update(0.016)
		queue_redraw()
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(self, "modulate:a", 0.0, 0.26)
	t.tween_property(self, "scale", Vector2.ONE * (1.7 if violent else 0.5), 0.26)
	t.finished.connect(queue_free)


func cytoplasm_color() -> Color:
	if detailed:
		return Color.from_hsv(hue, 0.34, 1.0, 0.40)
	return Color.from_hsv(hue, 0.30, 0.99)


func core_color() -> Color:
	if detailed:
		return Color.from_hsv(hue, 0.42, 0.99, 0.30)
	return Color.from_hsv(hue, 0.42, 0.93)


## Reddens as the membrane is breached, so you can see who is about to pop.
func membrane_color() -> Color:
	var c := Color.from_hsv(hue, 0.55, 0.82, 0.9)
	if integrity < 1.0:
		c = c.lerp(Color(0.94, 0.30, 0.32, 0.95), 1.0 - integrity)
	return c


func dna_color() -> Color:
	return Color(0.42, 0.18, 0.60, 0.85)


func _draw() -> void:
	if membrane == null:
		return
	var line_w := maxf(1.6, radius * 0.09)

	if not detailed:
		# Two flat polygons and one hairline -- cheap enough to run ~100 of these.
		draw_colored_polygon(membrane.build(radius), cytoplasm_color())
		draw_colored_polygon(membrane.build(radius, 0.74), core_color())
		draw_polyline(membrane.build_closed(radius), membrane_color(), line_w, false)
		draw_extras()
		return

	var halo := membrane_color()
	halo.a = 0.10
	draw_colored_polygon(membrane.build(radius, 1.14), halo)
	draw_beneath()
	draw_colored_polygon(membrane.build(radius), cytoplasm_color())
	draw_colored_polygon(membrane.build(radius, 0.80), core_color())
	draw_nucleus()
	dna.draw(self, dna_color(), radius)
	draw_organelles()
	draw_polyline(membrane.build_closed(radius), membrane_color(), line_w, true)
	draw_extras()
