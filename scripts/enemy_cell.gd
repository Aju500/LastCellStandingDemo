class_name EnemyCell
extends Cell

## Everyone flees anything meaningfully bigger and (unless they're plankton)
## chases anything meaningfully smaller. The player is just another cell in the
## scan, so small cells scatter from big AI cells exactly like they do from you.

enum Role { DRIFTER, PREY, PREDATOR }

const MAX_GROWN_RADIUS := 230.0

## Elite traits. Villi and flagella stack freely; bursters are their own thing.
const VILLI_DPS := 0.55          # integrity per second gouged out on contact
const FLAGELLA_SPEED := 1.55     # multiplier on this cell's normal speed
const VILLI_COLOR := Color(0.30, 0.16, 0.20, 0.95)
const VILLI_COUNT := 8       # roughly how many spines around the rim
const VILLI_LENGTH := 1.17   # tip distance as a multiple of the membrane
const VILLI_BASE := 0.45     # how far the base pinches toward its neighbours
const FLAGELLA_COLOR := Color(0.36, 0.30, 0.42, 0.75)
const BURSTER_HUE := 0.86

## Villi elite that winds up and lunges. Uses the same stretch tell as the
## player's dash, so the wind-up is readable and dodgeable.
const DASH_RANGE := 540.0
const DASH_CHARGE_TIME := 0.55
const DASH_SPEED := 900.0
const DASH_DURATION := 0.28
const DASH_COOLDOWN := 3.2
const DASH_IMPACT := 1.8
const DASH_STRETCH := 0.32

var has_villi := false
var has_flagella := false
var is_burster := false
var is_dasher := false
var burst_spent := false

## Set while a boss is driving this cell; its own AI stands down.
var commanded := false
var has_wall := false

var _dash_charge := 0.0
var _dash_time := 0.0
var _dash_cd := 0.0
var _lunge := Vector2.RIGHT

## Aggression toward the player scales with how badly this cell outweighs them.
## They're still slower than you -- the pressure comes from range, focus and
## commitment, not speed.
const PLAYER_REACH_BONUS := 0.55   # extra detect range per unit of size edge
const PLAYER_FOCUS := 1.8          # how strongly the player outranks equidistant prey
const MAX_EDGE := 3.0

var role := Role.DRIFTER
var director: Node = null   # the run director, for the shared cell list

var detect_range := 320.0
var lose_range := 620.0

var _threat: Cell = null
var _quarry: Cell = null
var _scan_timer := 0.0
var _wander_dir := Vector2.RIGHT
var _wander_timer := 0.0
var _tail_phase := 0.0


## `zoom` is the camera's current zoom -- radius * zoom is the on-screen size,
## which is what should pick the membrane point count.
func configure(r: float, cell_role: Role, player_speed: float,
		zoom := 1.0, villi := false, flagella := false, burster := false,
		dasher := false) -> void:
	role = cell_role
	has_villi = villi or dasher    # a dasher is always spiked
	has_flagella = flagella
	is_burster = burster
	is_dasher = dasher

	var h := 0.28
	if burster:
		h = BURSTER_HUE
	else:
		match role:
			Role.PREY:
				h = randf_range(0.11, 0.18)
			Role.PREDATOR:
				h = randf_range(0.94, 1.04)
				if h > 1.0:
					h -= 1.0
			_:
				h = randf_range(0.24, 0.34)
	setup(r, h, false, 0, r * clampf(zoom, 0.05, 4.0))
	max_radius = MAX_GROWN_RADIUS
	villi_power = VILLI_DPS if has_villi else 0.0

	# Ordinary cells are slower than the player; mass slows you down further.
	# A flagellum is the one thing that lets a cell keep up with you.
	var size_penalty := clampf(1.0 - (r - 20.0) / 260.0, 0.55, 1.0)
	max_speed = player_speed * randf_range(0.52, 0.86) * size_penalty
	if has_flagella:
		max_speed = minf(max_speed * FLAGELLA_SPEED, player_speed * 1.06)
	accel = max_speed * 3.2

	detect_range = r * 5.0 + 180.0
	lose_range = detect_range * 2.0
	_wander_dir = Vector2.RIGHT.rotated(randf() * TAU)
	_wander_timer = randf_range(0.5, 2.5)
	_scan_timer = randf() * 0.3


func draw_extras() -> void:
	if has_flagella:
		_draw_flagellum()
	if has_wall:
		_draw_wall()
	if has_villi:
		_draw_villi()
	if is_burster:
		_draw_virions()


## Segmented rigid plates, same read as the player's cell wall organelle.
func _draw_wall() -> void:
	var ring := membrane.build_closed(radius, 0.95)
	var n := ring.size() - 1
	var per := maxi(2, int(float(n) / 8.0))
	for plate in 8:
		var run := PackedVector2Array()
		for k in range(per - 1):
			run.append(ring[(plate * per + k) % n])
		if run.size() >= 2:
			draw_polyline(run, Color(0.40, 0.44, 0.52, 0.85),
				maxf(2.0, radius * 0.11), true)


## Short, sparse, sharp -- cactus spines rather than a coat of fur.
func _draw_villi() -> void:
	var pts := membrane.build(radius)
	var count := pts.size()
	var step := maxi(3, count / VILLI_COUNT)
	for i in range(0, count, step):
		var p: Vector2 = pts[i]
		var prev: Vector2 = pts[(i - 1 + count) % count]
		var next: Vector2 = pts[(i + 1) % count]
		# Pinch the base in toward the point so the spine stays needle-thin.
		draw_colored_polygon(PackedVector2Array([
			p.lerp(prev, VILLI_BASE),
			p * VILLI_LENGTH,
			p.lerp(next, VILLI_BASE),
		]), VILLI_COLOR)


## A whipping tail trailing opposite the direction of travel.
func _draw_flagellum() -> void:
	var back := -velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.LEFT
	var side := back.orthogonal()
	var span := radius * 2.1
	var tail := PackedVector2Array()
	tail.resize(9)
	for i in 9:
		var t := float(i) / 8.0
		tail[i] = back * (radius * 0.85 + span * t) \
			+ side * sin(_tail_phase + t * 7.0) * radius * 0.28 * t
	draw_polyline(tail, FLAGELLA_COLOR, maxf(1.5, radius * 0.09), false)


## Packed virions, so you can tell one of these apart before it pops.
func _draw_virions() -> void:
	for i in 3:
		var a := TAU * float(i) / 3.0 + _tail_phase * 0.4
		draw_circle(Vector2(radius * 0.34, 0.0).rotated(a), radius * 0.20,
			Color(0.55, 0.16, 0.52, 0.95))


func steer(delta: float) -> void:
	_tail_phase += delta * 9.0
	if commanded:
		_desired = Vector2.ZERO      # the cluster moves this cell itself
		return
	if is_dasher and _tick_lunge(delta):
		return
	_wander_timer -= delta
	if _wander_timer <= 0.0:
		_wander_timer = randf_range(1.5, 4.0)
		_wander_dir = _wander_dir.rotated(randf_range(-1.6, 1.6))

	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = randf_range(0.18, 0.32)   # staggered so scans spread across frames
		_scan()

	var goal := _wander_dir * 0.55
	if is_instance_valid(_threat) and _threat.alive:
		goal = (global_position - _threat.global_position).normalized()
	elif role != Role.DRIFTER and is_instance_valid(_quarry) and _quarry.alive:
		var aim := _quarry.global_position
		if _quarry is PlayerCell:
			# Cut them off rather than trailing them -- the only way something
			# slower than you can ever land a hit.
			var lead := clampf(global_position.distance_to(aim) / maxf(max_speed, 1.0), 0.0, 0.8)
			aim += _quarry.velocity * lead
		goal = (aim - global_position).normalized()

	_desired = goal.limit_length(1.0)


## Returns true while the lunge owns this cell's movement.
func _tick_lunge(delta: float) -> bool:
	if _dash_time > 0.0:
		_dash_time -= delta
		if _dash_time <= 0.0:
			velocity_locked = false
			impact_power = 0.0
		return true

	_dash_cd = maxf(0.0, _dash_cd - delta)

	var prey: Cell = null
	if director != null and is_instance_valid(director.player):
		prey = director.player
	if prey == null or not prey.alive:
		_dash_charge = 0.0
		membrane.stretch = 0.0
		return false

	var away := prey.global_position - global_position
	if _dash_charge <= 0.0 and (_dash_cd > 0.0 or away.length() > DASH_RANGE):
		return false

	# Wind up: hold still, stretch toward the target, then let go.
	_lunge = away.normalized()
	_dash_charge += delta / DASH_CHARGE_TIME
	membrane.stretch_dir = _lunge
	membrane.stretch = DASH_STRETCH * minf(1.0, _dash_charge)
	_desired = Vector2.ZERO
	if _dash_charge < 1.0:
		return true

	_dash_charge = 0.0
	membrane.stretch = 0.0
	_dash_cd = DASH_COOLDOWN
	_dash_time = DASH_DURATION
	velocity_locked = true
	impact_power = DASH_IMPACT
	velocity = _lunge * DASH_SPEED
	membrane.impulse_directional(_lunge, -0.5)
	return true


func _scan() -> void:
	if director == null:
		_threat = null
		_quarry = null
		return

	# Keep chasing the current quarry until it gets away -- that's the "loses
	# interest as you move farther off" behaviour. The leash is longer for the
	# player the bigger this cell is.
	var keep_quarry := is_instance_valid(_quarry) and _quarry.alive \
		and radius > _quarry.radius * 1.12 \
		and global_position.distance_squared_to(_quarry.global_position) < _lose_squared(_quarry)
	if not keep_quarry:
		_quarry = null

	_threat = null
	var nearest_threat := detect_range * detect_range
	var best_quarry := INF
	var hunts: bool = role != Role.DRIFTER

	for c: Cell in director.cells:
		if c == self or not c.alive:
			continue
		var d2 := global_position.distance_squared_to(c.global_position)
		if c.radius > radius * 1.12:
			if d2 < nearest_threat:
				nearest_threat = d2
				_threat = c
		elif hunts and not keep_quarry and radius > c.radius * 1.12:
			var reach := _reach_for(c)
			if d2 > reach * reach:
				continue
			# Discounting the player's distance makes it outrank equidistant
			# AI prey -- more so the bigger this cell is.
			var score := d2 / _focus_on(c)
			if score < best_quarry:
				best_quarry = score
				_quarry = c


## 1.0 for AI prey; climbs toward MAX_EDGE as this cell outweighs the player.
func _size_edge(c: Cell) -> float:
	if c is PlayerCell:
		return clampf(radius / maxf(c.radius, 1.0), 1.0, MAX_EDGE)
	return 1.0


func _reach_for(c: Cell) -> float:
	return detect_range * (1.0 + PLAYER_REACH_BONUS * (_size_edge(c) - 1.0))


func _focus_on(c: Cell) -> float:
	return 1.0 + PLAYER_FOCUS * (_size_edge(c) - 1.0)


func _lose_squared(c: Cell) -> float:
	var r := _reach_for(c) * 2.0
	return r * r
