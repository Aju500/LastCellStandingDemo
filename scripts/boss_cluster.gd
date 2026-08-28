class_name BossCluster
extends Node2D

## The Cluster: the first multicellular thing in the water.
##
## A core cell inside a hexagonal shell of six flat, walled, spiked cells. The
## members are ordinary Cells living in the director's normal `cells` list, so
## collisions, breaching and consumption all work on them for free -- this node
## just holds the formation together and drives the whole thing.
##
## One shell cell is the tail: it carries the flagellum, has no villi and a much
## weaker wall. That's the way in. Kill the core early and the survivors simply
## stop taking orders and go feral.

signal defeated

enum Phase { APPROACH, WINDUP, LUNGE, STUNNED }

const SHELL_COUNT := 6
const CORE_SIZE := 1.35          # of the player's radius when it spawns
const SHELL_SIZE := 0.44         # of the core's radius
const SHELL_GAP := 1.02          # ring distance, in core radii

const SPEED := 0.85              # of the player's base speed: between a plain
                                 # cell and one with a flagellum
const LUNGE_RANGE := 520.0
const WINDUP_TIME := 0.85
const LUNGE_TIME := 0.38
const LUNGE_SPEED := 1.55        # multiplier on its cruise speed
const STUN_TIME := 1.9
const RECOVER_TIME := 2.4        # between attacks

const HEAL_RATE := 0.10          # the shell knits back together very slowly
const WALL_RESIST := 0.42
const TAIL_RESIST := 0.05        # the weak spot
const VILLI := 0.5
const LUNGE_IMPACT := 2.2

var director: Node = null
var core: EnemyCell = null
var shell: Array = []
var released := false

var _phase := Phase.APPROACH
var _timer := 0.0
var _spin := 0.0
var _heading := Vector2.RIGHT
var _lunge_dir := Vector2.RIGHT
var _peak_health := 1.0


func build(at: Vector2, player_radius: float, player_speed: float,
		scene: PackedScene, zoom: float) -> void:
	global_position = at
	var core_r := player_radius * CORE_SIZE

	core = _member(scene, core_r, 0.02, player_speed, zoom, false, false)
	core.breach_resist = 0.25
	core.global_position = at

	for i in SHELL_COUNT:
		var tail := i == 0
		var m := _member(scene, core_r * SHELL_SIZE, 0.58 if tail else 0.03,
			player_speed, zoom, not tail, tail)
		m.breach_resist = TAIL_RESIST if tail else WALL_RESIST
		m.villi_power = 0.0 if tail else VILLI
		m.global_position = at + _slot(i, core_r)
		shell.append(m)


func _member(scene: PackedScene, r: float, hue: float, player_speed: float,
		zoom: float, villi: bool, flagella: bool) -> EnemyCell:
	var c := scene.instantiate() as EnemyCell
	c.configure(r, EnemyCell.Role.PREDATOR, player_speed, zoom, villi, flagella)
	c.hue = hue
	c.has_wall = villi          # every shell cell but the tail is armoured
	c.commanded = true
	c.no_despawn = true
	c.driven = true             # this node owns their movement
	c.squad = self
	c.max_radius = r * 1.05          # it doesn't grow by eating you
	c.integrity_regen_mult = HEAL_RATE
	c.director = director
	# Multicellular bulk: each part is far tougher than a lone cell its size.
	c.max_integrity = 3.4 if not villi and not flagella else 2.2
	c.integrity = c.max_integrity
	return c


func _slot(index: int, core_r: float) -> Vector2:
	var a := TAU * float(index) / float(SHELL_COUNT) + _spin
	return Vector2(cos(a), sin(a)) * core_r * (1.0 + SHELL_SIZE * SHELL_GAP)


func members() -> Array:
	var out := []
	if is_instance_valid(core) and core.alive:
		out.append(core)
	for m in shell:
		if is_instance_valid(m) and m.alive:
			out.append(m)
	return out


## Total membrane left across the organism, 0..1 -- but a dead core is a dead
## Cluster however much shell is still floating around it.
func health() -> float:
	if not is_instance_valid(core) or not core.alive:
		return 0.0
	var total := 0.0
	total += clampf(core.integrity / maxf(core.max_integrity, 0.01), 0.0, 1.0) * 2.0
	for m in shell:
		if is_instance_valid(m) and m.alive:
			total += clampf(m.integrity / maxf(m.max_integrity, 0.01), 0.0, 1.0)
	return clampf(total / _peak_health, 0.0, 1.0)


func finished() -> bool:
	return released or not is_instance_valid(core) or not core.alive


## Core is gone: the survivors stop holding formation and fend for themselves.
func release() -> void:
	if released:
		return
	released = true
	for m in shell:
		if is_instance_valid(m):
			m.commanded = false
			m.no_despawn = false
			m.driven = false
			m.squad = null
			m.integrity_regen_mult = 1.0
			m.impact_power = 0.0
			m.membrane.stretch = 0.0
			m.director = director
	defeated.emit()


func _ready() -> void:
	_peak_health = 2.0 + float(SHELL_COUNT)


func _physics_process(delta: float) -> void:
	if released:
		return
	if not is_instance_valid(core) or not core.alive:
		release()
		return

	var prey: Node = director.player if director != null else null
	if prey == null or not is_instance_valid(prey) or not prey.alive:
		_phase = Phase.APPROACH
		_drive(delta, Vector2.ZERO, 0.0)
		return

	var away: Vector2 = prey.global_position - core.global_position
	var dist := away.length()
	var dir := away.normalized() if dist > 0.01 else Vector2.RIGHT
	_timer -= delta

	match _phase:
		Phase.APPROACH:
			_heading = dir
			_drive(delta, dir, SPEED)
			if dist < LUNGE_RANGE and _timer <= 0.0:
				_phase = Phase.WINDUP
				_timer = WINDUP_TIME
		Phase.WINDUP:
			# Coil up: the whole organism stretches toward you, same tell as
			# a dashing elite, just much bigger.
			_lunge_dir = dir
			var charge: float = clampf(1.0 - _timer / WINDUP_TIME, 0.0, 1.0)
			_stretch(dir, 0.30 * charge)
			_drive(delta, dir, SPEED * 0.15)
			if _timer <= 0.0:
				_phase = Phase.LUNGE
				_timer = LUNGE_TIME
				_stretch(dir, 0.0)
				_impact(LUNGE_IMPACT)
		Phase.LUNGE:
			_drive(delta, _lunge_dir, SPEED * LUNGE_SPEED)
			if _timer <= 0.0:
				_phase = Phase.STUNNED
				_timer = STUN_TIME
				_impact(0.0)
		Phase.STUNNED:
			# Wide open. This is the window.
			_drive(delta, Vector2.ZERO, 0.0)
			if _timer <= 0.0:
				_phase = Phase.APPROACH
				_timer = RECOVER_TIME

	_hold_formation(delta)


func _drive(delta: float, dir: Vector2, speed_scale: float) -> void:
	var speed := 0.0
	if director != null:
		speed = PlayerCell.BASE_SPEED * speed_scale
	core.velocity = core.velocity.move_toward(dir * speed, 900.0 * delta)
	core.global_position += core.velocity * delta
	global_position = core.global_position


## Snap the shell back onto its slots. The ring turns slowly, which keeps the
## tail moving around the organism instead of parking on one side.
func _hold_formation(delta: float) -> void:
	_spin += delta * 0.35
	var core_r: float = core.radius
	for i in shell.size():
		# Untyped on purpose: assigning a freed instance to a typed Cell local
		# errors before the validity check can run.
		var m = shell[i]
		if not is_instance_valid(m) or not m.alive:
			continue
		var want: Vector2 = core.global_position + _slot(i, core_r)
		m.global_position = m.global_position.lerp(want, clampf(delta * 12.0, 0.0, 1.0))
		m.velocity = core.velocity


func _stretch(dir: Vector2, amount: float) -> void:
	for m in members():
		m.membrane.stretch_dir = dir
		m.membrane.stretch = amount


func _impact(power: float) -> void:
	for m in members():
		m.impact_power = power
