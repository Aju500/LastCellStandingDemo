class_name Membrane
extends RefCounted

## A soft, deformable ring of points used as a cell membrane.
## Offsets are stored as a *fraction of radius* so the same feel holds at any size.
##
## The silhouette is rebuilt once per update() into _shape (unit radius); drawing
## just scales it. Small cells use fewer points -- nobody can tell at 12px.

static var _dir_cache: Dictionary = {}

var stiffness := 130.0   # pull back to rest shape
var damping := 8.5       # kill oscillation
var coupling := 60.0     # neighbour smoothing -> waves travel around the rim
var wobble := 0.055      # idle amorphous breathing

var points := 24

## Sustained prolate deformation -- stretched along an axis and pinched across
## it. Used for the dash wind-up, where a transient impulse would just spring
## back before the player let go.
var stretch_dir := Vector2.RIGHT
var stretch := 0.0

var _dirs: PackedVector2Array
var _off := PackedFloat32Array()
var _vel := PackedFloat32Array()
var _scratch := PackedFloat32Array()
var _shape := PackedVector2Array()
var _seed := 0.0
var _t := 0.0


static func dirs_for(count: int) -> PackedVector2Array:
	if _dir_cache.has(count):
		return _dir_cache[count]
	var d := PackedVector2Array()
	d.resize(count)
	for i in count:
		var a := TAU * float(i) / float(count)
		d[i] = Vector2(cos(a), sin(a))
	_dir_cache[count] = d
	return d


func _init(seed_value := 0.0, point_count := 24) -> void:
	points = point_count
	_dirs = dirs_for(points)
	_seed = seed_value
	_t = seed_value * 3.3
	_off.resize(points)
	_vel.resize(points)
	_scratch.resize(points)
	_shape.resize(points)
	_refresh_shape()


func update(delta: float) -> void:
	_t += delta

	for i in points:
		_vel[i] += (-stiffness * _off[i] - damping * _vel[i]) * delta
		_scratch[i] = _off[i]

	# Neighbour coupling reads the snapshot so the wave stays symmetric.
	for i in points:
		var l := _scratch[points - 1] if i == 0 else _scratch[i - 1]
		var r := _scratch[0] if i == points - 1 else _scratch[i + 1]
		_vel[i] += ((l + r) * 0.5 - _scratch[i]) * coupling * delta

	for i in points:
		_off[i] = clampf(_off[i] + _vel[i] * delta, -0.42, 0.55)

	_refresh_shape()


## Idle silhouette: a few out-of-phase sines make it blobby instead of circular.
func _refresh_shape() -> void:
	var step := TAU / float(points)
	for i in points:
		var a := step * float(i)
		var rest := 1.0 \
			+ wobble * sin(a * 3.0 + _t * 1.15 + _seed) \
			+ wobble * 0.7 * sin(a * 5.0 - _t * 0.83 + _seed * 1.7) \
			+ wobble * 0.45 * sin(a * 2.0 + _t * 0.61 + _seed * 2.9)
		if not is_zero_approx(stretch):
			var along := _dirs[i].dot(stretch_dir)
			# d^2 - 1/3 keeps the area roughly honest: out along the axis,
			# in around the waist.
			rest += stretch * (along * along - 0.34)
		_shape[i] = _dirs[i] * (rest + _off[i])


## Squash along a direction: leading edge dents in, trailing edge bulges out.
func impulse_directional(dir: Vector2, amount: float) -> void:
	if dir.is_zero_approx() or is_zero_approx(amount):
		return
	var d := dir.normalized()
	for i in points:
		_vel[i] -= amount * _dirs[i].dot(d)


## Localised dent, used when two membranes press against each other.
func poke(dir: Vector2, amount: float) -> void:
	if dir.is_zero_approx():
		return
	var d := dir.normalized()
	for i in points:
		var w := maxf(0.0, _dirs[i].dot(d))
		_vel[i] -= amount * w * w * w * w


## Uniform swell, used on absorbing something.
func pulse(amount: float) -> void:
	for i in points:
		_vel[i] += amount


func jitter(amount: float) -> void:
	for i in points:
		_vel[i] += randf_range(-amount, amount)


func build(radius: float, mul := 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(points)
	var s := radius * mul
	for i in points:
		pts[i] = _shape[i] * s
	return pts


## The rim position at a given angle, for anchoring things onto the membrane.
func at_angle(angle: float, radius: float, mul := 1.0) -> Vector2:
	var i := int(round(angle / TAU * float(points))) % points
	if i < 0:
		i += points
	return _shape[i] * (radius * mul)


func build_closed(radius: float, mul := 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(points + 1)
	var s := radius * mul
	for i in points:
		pts[i] = _shape[i] * s
	pts[points] = _shape[0] * s
	return pts
