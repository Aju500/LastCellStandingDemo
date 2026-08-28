extends Node2D

## Screen-space autoscrolling field of big, faded purple amorphous shapes.

const COUNT := 7
const TINT := Color(0.60, 0.50, 0.80)

var _blobs: Array = []
var _drift := Vector2(-26.0, -16.0)  # shared autoscroll direction
var _size := Vector2(1280, 720)


func _ready() -> void:
	_size = get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(_on_resize)
	_drift = Vector2(randf_range(-30.0, 30.0), -randf_range(10.0, 28.0))
	for i in COUNT:
		_blobs.append(_make_blob(true))


func _on_resize() -> void:
	_size = get_viewport().get_visible_rect().size


func _make_blob(anywhere: bool) -> Dictionary:
	var r := randf_range(140.0, 340.0)
	var margin := r * 1.6
	var pos: Vector2
	if anywhere:
		pos = Vector2(randf_range(-margin, _size.x + margin), randf_range(-margin, _size.y + margin))
	else:
		# Enter from the edge the drift is coming from.
		pos = Vector2(randf_range(-margin, _size.x + margin), randf_range(-margin, _size.y + margin))
		if absf(_drift.x) > absf(_drift.y):
			pos.x = _size.x + margin if _drift.x < 0.0 else -margin
		else:
			pos.y = _size.y + margin if _drift.y < 0.0 else -margin
	return {
		"pos": pos,
		"radius": r,
		"alpha": randf_range(0.07, 0.16),
		"vel": _drift * randf_range(0.5, 1.5) + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)),
		"membrane": Membrane.new(randf() * 10.0, 22),
	}


func _process(delta: float) -> void:
	for b in _blobs:
		b.pos += b.vel * delta
		var m: Membrane = b.membrane
		m.wobble = 0.09
		m.update(delta * 0.35)  # very slow, dreamy morphing

	for i in _blobs.size():
		var b: Dictionary = _blobs[i]
		var margin: float = b.radius * 1.7
		if b.pos.x < -margin or b.pos.x > _size.x + margin \
				or b.pos.y < -margin or b.pos.y > _size.y + margin:
			_blobs[i] = _make_blob(false)

	queue_redraw()


func _draw() -> void:
	for b in _blobs:
		var m: Membrane = b.membrane
		var pts: PackedVector2Array = m.build(b.radius)
		var moved := PackedVector2Array()
		moved.resize(pts.size())
		for i in pts.size():
			moved[i] = pts[i] + b.pos
		var c := TINT
		c.a = b.alpha
		draw_colored_polygon(moved, c)
