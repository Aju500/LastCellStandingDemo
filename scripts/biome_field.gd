class_name BiomeField
extends RefCounted

## Drifting patches of water that recolour the rules locally. Anywhere not
## inside a patch is NORMAL. Patches slide slowly and are recycled once they
## fall far behind the player, so the map keeps shifting under you.

enum Kind { NORMAL, VENT, TOXIC, DEAD }
enum Category { CELL, CHEM, VIRUS }

## Large enough that crossing one is a commitment, not a blip -- with vision
## reduced you're usually deep inside a biome without seeing its edges.
const PATCH_COUNT := 9
const PATCH_MIN_RADIUS := 1000.0
const PATCH_MAX_RADIUS := 2200.0
const KEEP_RADIUS := 6200.0
const SPAWN_MIN := 2700.0
const SPAWN_MAX := 5400.0

## The water itself, not a tint -- crossing into a biome swaps the background
## outright so there's no mistaking which one you're standing in.
const WATER := {
	Kind.NORMAL: Color(0.72, 0.85, 0.93),
	Kind.VENT: Color(0.88, 0.58, 0.52),
	Kind.TOXIC: Color(0.66, 0.85, 0.55),
	Kind.DEAD: Color(0.68, 0.70, 0.73),
}

## Highest weight any biome/category pair can reach -- rejection sampling
## divides by this, so it must not be exceeded by the tables below.
const MAX_WEIGHT := 2.0

var patches: Array = []


func reset(center: Vector2) -> void:
	patches.clear()
	for i in PATCH_COUNT:
		var p := {}
		_respawn(p, center)
		# Spread the first batch through the region instead of ringing it.
		p.pos = center + Vector2(randf_range(0.0, SPAWN_MAX), 0.0).rotated(randf() * TAU)
		patches.append(p)


func _respawn(p: Dictionary, center: Vector2) -> void:
	var roll := randf()
	var kind := Kind.DEAD
	if roll < 0.34:
		kind = Kind.VENT
	elif roll < 0.68:
		kind = Kind.TOXIC
	p.kind = kind
	p.radius = randf_range(PATCH_MIN_RADIUS, PATCH_MAX_RADIUS)
	p.pos = center + Vector2(randf_range(SPAWN_MIN, SPAWN_MAX), 0.0).rotated(randf() * TAU)
	p.drift = Vector2(randf_range(14.0, 34.0), 0.0).rotated(randf() * TAU)


func update(delta: float, center: Vector2) -> void:
	for p in patches:
		p.pos += p.drift * delta
		if p.pos.distance_squared_to(center) > KEEP_RADIUS * KEEP_RADIUS:
			_respawn(p, center)


func kind_at(point: Vector2) -> int:
	var best := Kind.NORMAL
	var best_d2 := INF
	for p in patches:
		var d2: float = point.distance_squared_to(p.pos)
		if d2 < p.radius * p.radius and d2 < best_d2:
			best_d2 = d2
			best = p.kind
	return best


# ---------------------------------------------------------------- rule tables

## How densely this biome populates a given category. 1.0 is the normal rate.
func spawn_weight(kind: int, category: int) -> float:
	match category:
		Category.CELL:
			match kind:
				Kind.VENT: return 1.30
				Kind.TOXIC: return 1.05
				Kind.DEAD: return 0.40
		Category.CHEM:
			match kind:
				Kind.VENT: return 2.00
				Kind.TOXIC: return 1.25
				Kind.DEAD: return 0.35
		Category.VIRUS:
			match kind:
				Kind.VENT: return 1.05
				Kind.TOXIC: return 0.60
				Kind.DEAD: return 0.40
	return 1.0


## Multiplier on the radius of cells born here.
func size_bias(kind: int) -> float:
	match kind:
		Kind.VENT: return 1.45
		Kind.TOXIC: return 0.65
		Kind.DEAD: return 0.90
	return 1.0


## Share of chemical spawns that come up mercury.
func mercury_share(kind: int) -> float:
	match kind:
		Kind.VENT: return 0.30
		Kind.TOXIC: return 0.55
		Kind.DEAD: return 0.25
	return 0.22
