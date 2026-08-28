class_name Virus
extends Node2D

## Crude bacteriophage: purple octagon head, red triangular face pointing the way
## it swims, a few tail fibres trailing. Roughly player speed, hunts the biggest
## cell it can find, and dies on impact.
##
## Against an AI cell it bursts them outright. Against the player it only tears
## off one strand of free-floating DNA -- but run out of strands and that's the run.

enum Variant { PHAGE, CLINGER }

## A clinger doesn't spend itself on impact -- it latches onto the membrane and
## keeps chewing. Boil it off in a thermal vent, or crush it against another cell.
const CLINGER_SHARE := 0.22
const CLINGER_DRAIN := 0.10      # host integrity per second
const CLINGER_HEAT := 2.4        # seconds in a vent before it cooks off
const CLINGER_COLOR := Color(0.58, 0.75, 0.22)

const RADIUS := 13.0
const SEEK_RANGE := 950.0
const MIN_TARGET_RADIUS := 16.0   # not interested in plankton
## A phage that never finds a host runs out of capsid and falls apart, rather
## than trailing you forever.
const LIFESPAN := 16.0

const HEAD_COLOR := Color(0.45, 0.20, 0.60)
const FACE_COLOR := Color(0.84, 0.19, 0.24)
const RIM_COLOR := Color(0.78, 0.16, 0.22)

var variant := Variant.PHAGE
var velocity := Vector2.ZERO
var max_speed := 340.0
var accel := 1000.0
var director: Node = null
var dying := false

## Set while latched onto a host.
var host: Cell = null
var host_angle := 0.0
var heat := 0.0

var _target: Cell = null
var _scan_timer := 0.0
var _wander := Vector2.RIGHT
var _life := LIFESPAN


func configure(player_speed: float) -> void:
	max_speed = player_speed * randf_range(0.94, 1.04)
	accel = max_speed * 3.0
	_wander = Vector2.RIGHT.rotated(randf() * TAU)
	_scan_timer = randf() * 0.6
	rotation = _wander.angle()


## Latch onto a membrane instead of bursting the cell.
func attach(to: Cell, at_world: Vector2) -> void:
	host = to
	var away := (at_world - to.global_position)
	host_angle = away.angle() - to.rotation if away.length() > 0.01 else 0.0
	velocity = Vector2.ZERO


func _ride_host(delta: float) -> void:
	if not is_instance_valid(host) or not host.alive:
		begin_death()
		return
	var a := host_angle + host.rotation
	global_position = host.global_position + Vector2(cos(a), sin(a)) * host.radius
	rotation = a
	host.integrity -= CLINGER_DRAIN * delta
	host.breached_this_frame = true
	if heat >= CLINGER_HEAT:
		begin_death()


func _physics_process(delta: float) -> void:
	if dying:
		return
	if host != null:
		_ride_host(delta)
		return

	_life -= delta
	if _life <= 0.0:
		begin_death()
		return

	# Fade as it breaks down, so its dissolving reads as decay not a despawn.
	modulate.a = clampf(_life / 3.0, 0.0, 1.0)

	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = randf_range(0.5, 0.9)
		_retarget()

	var goal := _wander
	if is_instance_valid(_target) and _target.alive:
		goal = (_target.global_position - global_position).normalized()
	else:
		_wander = _wander.rotated(randf_range(-0.6, 0.6) * delta * 4.0)
		goal = _wander

	velocity = velocity.move_toward(goal.normalized() * max_speed, accel * delta)
	global_position += velocity * delta

	if velocity.length_squared() > 1.0:
		rotation = lerp_angle(rotation, velocity.angle(), clampf(delta * 9.0, 0.0, 1.0))


## Score favours big and near, so viruses gravitate to whatever is overgrown.
func _retarget() -> void:
	_target = null
	if director == null:
		return
	var best := -INF
	for c: Cell in director.cells:
		if not c.alive or c.radius < MIN_TARGET_RADIUS:
			continue
		var d := global_position.distance_to(c.global_position)
		if d > SEEK_RANGE:
			continue
		var score := c.radius * 3.0 - d * 0.5
		if score > best:
			best = score
			_target = c


func begin_death() -> void:
	if dying:
		return
	dying = true
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(self, "modulate:a", 0.0, 0.22)
	t.tween_property(self, "scale", Vector2.ONE * 1.9, 0.22)
	t.finished.connect(queue_free)


## Static in local space -- the node rotates, so this only ever draws once.
func _draw() -> void:
	var r := RADIUS
	if variant == Variant.CLINGER:
		# Squat, gripping, and green so it reads as a different threat.
		var head := PackedVector2Array()
		head.resize(8)
		for i in 8:
			head[i] = Vector2(r * 0.85, 0.0).rotated(TAU * float(i) / 8.0 + PI / 8.0)
		for k in 5:
			var a := PI * (0.55 + 0.225 * float(k))
			draw_line(Vector2.ZERO, Vector2(r * 1.5, 0.0).rotated(a),
				CLINGER_COLOR.darkened(0.35), 2.2)
		draw_colored_polygon(head, CLINGER_COLOR)
		draw_circle(Vector2(r * 0.2, 0.0), r * 0.36, CLINGER_COLOR.darkened(0.45))
		return


	var hip := Vector2(-r * 0.7, 0.0)
	for k in 3:
		var a := PI + (float(k) - 1.0) * 0.5
		draw_line(hip, hip + Vector2(r * 1.45, 0.0).rotated(a), RIM_COLOR, 1.8)

	var head := PackedVector2Array()
	head.resize(8)
	for i in 8:
		head[i] = Vector2(r, 0.0).rotated(TAU * float(i) / 8.0 + PI / 8.0)
	draw_colored_polygon(head, HEAD_COLOR)

	var rim := head.duplicate()
	rim.append(head[0])
	draw_polyline(rim, RIM_COLOR, 2.0, false)

	# Long and narrow, so it reads as a heading rather than a wedge on a blob.
	draw_colored_polygon(PackedVector2Array([
		Vector2(r * 2.35, 0.0),
		Vector2(r * 0.30, -r * 0.60),
		Vector2(r * 0.30, r * 0.60),
	]), FACE_COLOR)
