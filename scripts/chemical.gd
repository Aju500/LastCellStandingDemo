class_name Chemical
extends Node2D

## Drifting chemical mote. Four flavours:
##   SULFUR     yellow -- energy, worth more the bigger it is
##   PHOSPHORUS purple -- five of them mend one broken DNA strand
##   MERCURY    red    -- burns the membrane on contact
##   GLUCOSE    white  -- rare, dense energy; chloroplasts grow their own
##   MEMBRANE   blue   -- rarest. Scraps of loose lipid; patches a damaged
##                        membrane, or adds a little bulk if you're already whole
##   NITROGEN   green  -- never spawns loose. Cracked out of nitro-crystals, or
##                        paid out by bosses and objectives. Banked between runs.
##
## They scale with the player so they stay findable once you're huge, but on a
## damped curve so they never grow into cell-sized blobs.

enum Kind { SULFUR, PHOSPHORUS, MERCURY, GLUCOSE, MEMBRANE, NITROGEN }

const BASE_RADIUS := 7.0
## <1 so motes grow slower than the player, but high enough to outpace the
## camera zooming out -- otherwise they'd shrink on screen as you grow.
const SIZE_EXPONENT := 0.80

const TINTS := {
	Kind.SULFUR: [Color(0.98, 0.83, 0.22), Color(1.0, 0.96, 0.62), Color(1.0, 0.88, 0.35)],
	Kind.PHOSPHORUS: [Color(0.62, 0.34, 0.86), Color(0.86, 0.72, 1.0), Color(0.66, 0.40, 0.92)],
	Kind.MERCURY: [Color(0.86, 0.20, 0.20), Color(1.0, 0.60, 0.55), Color(0.90, 0.28, 0.24)],
	Kind.GLUCOSE: [Color(0.99, 0.99, 1.0), Color(1.0, 1.0, 1.0), Color(0.85, 0.92, 1.0)],
	Kind.MEMBRANE: [Color(0.36, 0.60, 0.96), Color(0.72, 0.86, 1.0), Color(0.42, 0.66, 1.0)],
	Kind.NITROGEN: [Color(0.22, 0.86, 0.42), Color(0.70, 1.0, 0.78), Color(0.30, 0.95, 0.50)],
}

var kind := Kind.SULFUR
var radius := BASE_RADIUS
var taken := false
## Per-mote scale, so a chloroplast's home-grown glucose keeps its extra bulk
## through the director's per-frame resize.
var size_mult := 1.0
## AI cells get one roll per mote to notice it. Without latching the result they
## would re-roll every frame and hoover up everything they brushed past.
var ai_rolled := false
var ai_takes := false

var _drift := Vector2.ZERO
var _t := 0.0


## Damped growth: eight times the player's size only makes the mote ~5x bigger.
static func radius_for(player_radius: float, player_base: float) -> float:
	return BASE_RADIUS * pow(maxf(player_radius, 1.0) / player_base, SIZE_EXPONENT)


func _ready() -> void:
	_drift = Vector2.RIGHT.rotated(randf() * TAU) * randf_range(8.0, 24.0)
	_t = randf() * TAU


func set_world_radius(r: float) -> void:
	radius = r * size_mult


func _physics_process(delta: float) -> void:
	if taken:
		return
	_t += delta
	global_position += _drift * delta
	if visible:
		queue_redraw()


func collect() -> void:
	if taken:
		return
	taken = true
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(self, "modulate:a", 0.0, 0.2)
	t.tween_property(self, "scale", Vector2.ONE * 2.2, 0.2)
	t.finished.connect(queue_free)


func _draw() -> void:
	var tint: Array = TINTS[kind]
	var r := radius * (1.0 + 0.1 * sin(_t * 2.2))
	var glow: Color = tint[2]
	glow.a = 0.16
	draw_circle(Vector2.ZERO, r * 1.9, glow)
	draw_circle(Vector2.ZERO, r, tint[0])
	draw_circle(Vector2.ZERO, r * 0.55, tint[1])
