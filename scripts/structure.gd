class_name Structure
extends Node2D

## Landmarks that sit in the water and change how the space around them plays.
## The director drives their effects; this holds their state and draws them.
##
##   VENT       red water. Belches sulfur, phosphorus and mercury. Elites gather.
##   SPAWNER    green water. Pumps out viruses. Can be beaten to death.
##   WHIRLPOOL  grey water. Drags cells in and grinds their membranes. Dash out.
##   CARCASS    anywhere. A burst giant leaking glucose, sulfur and phosphorus
##              while it rots away.

enum Kind { VENT, SPAWNER, WHIRLPOOL, CARCASS, CRYSTAL }

const BASE_RADIUS := {
	Kind.VENT: 105.0,
	Kind.SPAWNER: 74.0,
	Kind.WHIRLPOOL: 155.0,
	Kind.CARCASS: 128.0,
	Kind.CRYSTAL: 58.0,
}

## Seconds between emissions.
const EMIT_PERIOD := {
	Kind.VENT: 3.4,
	Kind.SPAWNER: 6.5,
	Kind.WHIRLPOOL: 0.0,
	Kind.CARCASS: 2.2,
	Kind.CRYSTAL: 0.0,
}

const CARCASS_LIFE := 46.0
const SPAWNER_MAX_HEALTH := 3.2
const CRYSTAL_MAX_HEALTH := 2.4
## Cracking one open cuts you -- a nick, not a wound. At the base break rate a
## crystal costs roughly a quarter of a full membrane.
const CRYSTAL_BITE := 0.10

var kind := Kind.VENT
var radius := 100.0
var health := SPAWNER_MAX_HEALTH
var life := -1.0            # < 0 means it doesn't rot
var dying := false

var _emit := 0.0
var _t := 0.0
var _hurt_flash := 0.0
var _seed := 0.0


func configure(structure_kind: int, world_radius: float) -> void:
	kind = structure_kind
	radius = world_radius
	_seed = randf() * TAU
	_emit = float(EMIT_PERIOD[kind]) * randf()
	if kind == Kind.CARCASS:
		life = CARCASS_LIFE
	elif kind == Kind.CRYSTAL:
		health = CRYSTAL_MAX_HEALTH


func _physics_process(delta: float) -> void:
	if dying:
		return
	_t += delta
	_hurt_flash = maxf(0.0, _hurt_flash - delta * 3.0)
	if life > 0.0:
		life -= delta
		if life <= 0.0:
			begin_death()
			return
		modulate.a = clampf(life / 6.0, 0.0, 1.0)
	if visible:
		queue_redraw()


## True once per emission period; the director decides what actually comes out.
func ready_to_emit(delta: float) -> bool:
	var period: float = EMIT_PERIOD[kind]
	if period <= 0.0 or dying:
		return false
	_emit -= delta
	if _emit > 0.0:
		return false
	_emit = period
	return true


func max_health() -> float:
	return CRYSTAL_MAX_HEALTH if kind == Kind.CRYSTAL else SPAWNER_MAX_HEALTH


func breakable() -> bool:
	return kind == Kind.SPAWNER or kind == Kind.CRYSTAL


func take_damage(amount: float) -> void:
	if dying or not breakable():
		return
	health -= amount
	_hurt_flash = 1.0
	if health <= 0.0:
		begin_death()


func begin_death() -> void:
	if dying:
		return
	dying = true
	set_physics_process(false)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(self, "modulate:a", 0.0, 0.45)
	t.tween_property(self, "scale", Vector2.ONE * 1.5, 0.45)
	t.finished.connect(queue_free)


# ---------------------------------------------------------------- drawing

func _blob(r: float, lumps: float, wobble: float, phase: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(26)
	for i in 26:
		var a := TAU * float(i) / 26.0
		var d := r * (1.0 + wobble * sin(a * lumps + phase + _seed))
		pts[i] = Vector2(cos(a), sin(a)) * d
	return pts


func _draw() -> void:
	match kind:
		Kind.VENT: _draw_vent()
		Kind.SPAWNER: _draw_spawner()
		Kind.WHIRLPOOL: _draw_whirlpool()
		Kind.CARCASS: _draw_carcass()
		Kind.CRYSTAL: _draw_crystal()


func _draw_vent() -> void:
	# Heat haze, then a jagged basalt chimney.
	for i in 3:
		var t := fmod(_t * 0.35 + float(i) / 3.0, 1.0)
		var plume := Color(0.95, 0.45, 0.25, 0.16 * (1.0 - t))
		draw_circle(Vector2(0.0, -radius * 1.6 * t), radius * (0.45 + 0.7 * t), plume)
	draw_colored_polygon(_blob(radius, 5.0, 0.22, 0.0), Color(0.22, 0.13, 0.13))
	draw_colored_polygon(_blob(radius * 0.62, 4.0, 0.18, 1.2), Color(0.36, 0.16, 0.14))
	var glow := 0.5 + 0.5 * sin(_t * 2.2 + _seed)
	draw_circle(Vector2.ZERO, radius * 0.3, Color(1.0, 0.55, 0.22, 0.55 + 0.35 * glow))


func _draw_spawner() -> void:
	var hurt: float = clampf(health / SPAWNER_MAX_HEALTH, 0.0, 1.0)
	var body := Color(0.26, 0.5, 0.24).lerp(Color(0.55, 0.22, 0.2), 1.0 - hurt)
	if _hurt_flash > 0.0:
		body = body.lerp(Color(1, 1, 1), _hurt_flash * 0.7)

	# Tail fibres, like a colony of phages packed into a pod.
	for i in 8:
		var a := TAU * float(i) / 8.0 + sin(_t * 0.8 + _seed) * 0.1
		var n := Vector2(cos(a), sin(a))
		draw_line(n * radius * 0.85, n * radius * 1.35,
			Color(0.30, 0.55, 0.28, 0.85), maxf(2.0, radius * 0.06))
	draw_colored_polygon(_blob(radius, 7.0, 0.16, _t * 0.3), body)
	draw_colored_polygon(_blob(radius * 0.55, 5.0, 0.2, -_t * 0.4),
		Color(0.16, 0.32, 0.16, 0.9))
	# Health pips around the rim.
	var pips := int(ceil(health))
	for i in pips:
		var a := -PI * 0.5 + TAU * float(i) / SPAWNER_MAX_HEALTH
		draw_circle(Vector2(cos(a), sin(a)) * radius * 1.5, maxf(2.5, radius * 0.075),
			Color(0.75, 0.95, 0.6, 0.9))


func _draw_whirlpool() -> void:
	var spin := _t * 1.1 + _seed
	draw_circle(Vector2.ZERO, radius, Color(0.42, 0.46, 0.52, 0.13))
	for arm in 4:
		var base := TAU * float(arm) / 4.0 + spin
		var pts := PackedVector2Array()
		pts.resize(16)
		for i in 16:
			var t := float(i) / 15.0
			var a := base + t * 3.0
			pts[i] = Vector2(cos(a), sin(a)) * radius * (0.14 + 0.86 * t)
		draw_polyline(pts, Color(0.55, 0.60, 0.68, 0.5), maxf(2.0, radius * 0.035), true)
	draw_circle(Vector2.ZERO, radius * 0.11, Color(0.30, 0.34, 0.40, 0.65))


## Angular, faceted, and green -- nothing else in the water has hard edges.
func _draw_crystal() -> void:
	var hurt: float = clampf(health / CRYSTAL_MAX_HEALTH, 0.0, 1.0)
	var glow := 0.5 + 0.5 * sin(_t * 1.8 + _seed)
	draw_circle(Vector2.ZERO, radius * 1.5, Color(0.30, 0.95, 0.50, 0.10 + 0.05 * glow))

	var shard := PackedVector2Array()
	shard.resize(7)
	for i in 7:
		var a := TAU * float(i) / 7.0 + _seed
		var d := radius * (0.72 + 0.42 * float((i * 3) % 4) / 3.0)
		shard[i] = Vector2(cos(a), sin(a)) * d
	var body := Color(0.18, 0.68, 0.36).lerp(Color(0.55, 0.30, 0.30), 1.0 - hurt)
	if _hurt_flash > 0.0:
		body = body.lerp(Color(1, 1, 1), _hurt_flash * 0.8)
	draw_colored_polygon(shard, body)

	var rim := shard.duplicate()
	rim.append(shard[0])
	draw_polyline(rim, Color(0.60, 1.0, 0.72, 0.9), maxf(2.0, radius * 0.06), false)
	# Facet lines from the middle out to each vertex.
	for i in 7:
		draw_line(Vector2.ZERO, shard[i] * 0.9, Color(0.70, 1.0, 0.80, 0.35),
			maxf(1.2, radius * 0.028))


func _draw_carcass() -> void:
	# A burst membrane: cytoplasm spilling out, wall broken into arcs.
	draw_colored_polygon(_blob(radius, 3.0, 0.14, 0.0), Color(0.78, 0.80, 0.72, 0.35))
	draw_colored_polygon(_blob(radius * 0.66, 4.0, 0.18, 2.0), Color(0.85, 0.86, 0.74, 0.3))
	var ring := _blob(radius, 3.0, 0.14, 0.0)
	var n := ring.size()
	for plate in 6:
		var run := PackedVector2Array()
		for k in 3:
			run.append(ring[(plate * 4 + k) % n])
		draw_polyline(run, Color(0.62, 0.63, 0.55, 0.75), maxf(2.5, radius * 0.05), true)
