class_name Organelles
extends RefCounted

## Permanent structures bought with evolution points between runs and slotted
## into the base cell. Each one also unlocks three in-run upgrades that can only
## be offered while it's equipped (see Upgrades.catalog).

enum Category { MOBILITY, COMBAT, ENERGY }

const CATEGORY_NAMES := {
	Category.MOBILITY: "MOBILITY",
	Category.COMBAT: "COMBAT",
	Category.ENERGY: "ENERGY",
}

const CATEGORY_COLORS := {
	Category.MOBILITY: Color(0.36, 0.78, 0.74),
	Category.COMBAT: Color(0.88, 0.40, 0.38),
	Category.ENERGY: Color(0.96, 0.79, 0.20),
}

const TINTS := {
	"flagellum": Color(0.44, 0.76, 0.86),
	"cilia": Color(0.40, 0.82, 0.70),
	"villi": Color(0.72, 0.30, 0.32),
	"cell_wall": Color(0.52, 0.60, 0.78),
	"mitochondria": Color(0.90, 0.55, 0.30),
	"chloroplast": Color(0.42, 0.76, 0.36),
	"nucleus": Color(0.56, 0.32, 0.78),
}


static func catalog() -> Array:
	return [
		{
			"id": "flagellum", "category": Category.MOBILITY, "cost": 180,
			"title": "Flagellum",
			"desc": "A driving tail. +34% speed, but only straight ahead.",
			"details": [
				"+34% top speed at full forward alignment",
				"Falls to +0% swimming sideways or backward",
			],
			"unlocks": ["Power Stroke", "Burst Stroke", "Hydrodynamic Glide"],
		},
		{
			"id": "cilia", "category": Category.MOBILITY, "cost": 220, "nitrogen": 1,
			"title": "Cilia",
			"desc": "A coat of beating hairs. +10% speed any direction, +45% acceleration, +12% sensing.",
			"details": [
				"+10% top speed in every direction",
				"+45% acceleration",
				"+12% vision radius",
			],
			"unlocks": ["Ciliary Sweep", "Ciliary Sensing", "Ciliary Agility"],
		},
		{
			"id": "villi", "category": Category.COMBAT, "cost": 300, "nitrogen": 2,
			"title": "Villi",
			"desc": "Rigid spines of your own. Gouge anything pressed against you.",
			"details": [
				"0.40 membrane damage per second to anything in contact",
				"Applies regardless of size -- even to cells bigger than you",
				"Also chews through virus spawners",
			],
			"unlocks": ["Barbed Villi", "Anchoring Villi", "Recoil Spines"],
		},
		{
			"id": "cell_wall", "category": Category.COMBAT, "cost": 380, "nitrogen": 3,
			"title": "Cell Wall",
			"desc": "A segmented rigid shell. +35% membrane integrity, 15% less breach damage.",
			"details": [
				"Membrane cap 100% -> 135%, and starts full",
				"-15% incoming breach damage",
			],
			"unlocks": ["Peptidoglycan Layer", "Self-Sealing Wall", "Walled Nucleoid"],
		},
		{
			"id": "mitochondria", "category": Category.ENERGY, "cost": 340, "nitrogen": 3,
			"title": "Mitochondria",
			"desc": "Aerobic respiration. +40% from cells and sulfur, and glucose finally pays.",
			"details": [
				"+40% energy from consuming cells",
				"+40% energy from sulfur motes",
				"Glucose 2 -> 12 energy",
			],
			"unlocks": ["Krebs Cycle", "Cristae Density", "ATP Reserve"],
		},
		{
			"id": "chloroplast", "category": Category.ENERGY, "cost": 460, "nitrogen": 4,
			"title": "Chloroplast",
			"desc": "Fixes carbon as you swim. Grows a glucose mote every 14 seconds.",
			"details": [
				"Buds one glucose mote every 14 seconds beside you",
				"Worth 2 energy alone -- 12 with mitochondria",
			],
			"unlocks": ["Thylakoid Stacking", "Carbon Fixation", "Photosynthate Surplus"],
		},
		{
			"id": "nucleus", "category": Category.COMBAT, "cost": 520, "nitrogen": 6,
			"title": "Nucleus",
			"desc": "An envelope around your DNA. Viruses have to get through it first.",
			"details": [
				"Viruses fail to tear a strand 30% of the time",
				"Stacks with Histone Wrap and Walled Nucleoid",
			],
			"unlocks": ["Nuclear Envelope", "Nucleolus", "Chromatin Bank"],
		},
	]


static func by_id(id: String) -> Dictionary:
	for o in catalog():
		if o.id == id:
			return o
	return {}


static func in_category(category: int) -> Array:
	var out := []
	for o in catalog():
		if o.category == category:
			out.append(o)
	return out


# ---------------------------------------------------------------- symbols

static func _ellipse(center: Vector2, rx: float, ry: float, steps := 20,
		rot := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(steps)
	for i in steps:
		var a := TAU * float(i) / float(steps)
		pts[i] = center + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot)
	return pts


## Draws the organelle at `c` with overall radius `r`, in the canvas's own space.
## Used by the shop cards, the equipped slots, and the live cell preview.
##
## Rotation is baked into the geometry rather than applied with
## draw_set_transform, because callers (the menu preview) may already have a
## transform set that we must not clobber.
static func draw_symbol(ci: CanvasItem, id: String, c: Vector2, r: float,
		rot := 0.0) -> void:
	var tint: Color = TINTS.get(id, Color(0.6, 0.6, 0.6))
	var dark := tint.darkened(0.4)

	match id:
		"flagellum":
			ci.draw_colored_polygon(_ellipse(c, r * 0.52, r * 0.42, 20, rot), tint)
			var tail := PackedVector2Array()
			tail.resize(10)
			for i in 10:
				var t := float(i) / 9.0
				tail[i] = c + Vector2(r * 0.45 + r * 1.05 * t,
					sin(t * 6.0) * r * 0.28 * t).rotated(rot)
			ci.draw_polyline(tail, dark, maxf(1.5, r * 0.11), true)

		"cilia":
			ci.draw_colored_polygon(_ellipse(c, r * 0.58, r * 0.5, 20, rot), tint)
			for i in 9:
				var a := PI + PI * float(i) / 8.0 + rot
				var base := c + Vector2(cos(a) * r * 0.56, sin(a) * r * 0.48)
				ci.draw_line(base, base + Vector2(cos(a), sin(a)) * r * 0.38,
					dark, maxf(1.2, r * 0.08))

		"villi":
			ci.draw_circle(c, r * 0.56, tint)
			for i in 7:
				var a := TAU * float(i) / 7.0 + rot
				var n := Vector2(cos(a), sin(a))
				var s := n.orthogonal() * r * 0.14
				ci.draw_colored_polygon(PackedVector2Array([
					c + n * r * 0.5 + s, c + n * r * 0.98, c + n * r * 0.5 - s]), dark)

		"cell_wall":
			ci.draw_circle(c, r * 0.42, tint.lightened(0.25))
			for i in 9:
				var mid := TAU * float(i) / 9.0 + rot
				ci.draw_arc(c, r * 0.78, mid - 0.24, mid + 0.24, 6, dark,
					maxf(2.0, r * 0.16), false)

		"mitochondria":
			ci.draw_colored_polygon(_ellipse(c, r * 0.92, r * 0.5, 20, rot), tint)
			var crista := PackedVector2Array()
			crista.resize(9)
			for i in 9:
				var t := float(i) / 8.0
				crista[i] = c + Vector2(-r * 0.66 + r * 1.32 * t,
					(-1.0 if i % 2 == 0 else 1.0) * r * 0.26).rotated(rot)
			ci.draw_polyline(crista, dark, maxf(1.4, r * 0.1), true)

		"chloroplast":
			ci.draw_colored_polygon(_ellipse(c, r * 0.88, r * 0.54, 20, rot), tint)
			for i in 3:
				var off := Vector2(-r * 0.36 + r * 0.36 * float(i), 0.0).rotated(rot)
				ci.draw_colored_polygon(
					_ellipse(c + off, r * 0.16, r * 0.3, 12, rot), dark)

		"nucleus":
			ci.draw_circle(c, r * 0.82, tint)
			ci.draw_arc(c, r * 0.82, 0.0, TAU, 22, dark, maxf(1.5, r * 0.09), true)
			# A coiled strand inside, so the icon reads as housing the DNA.
			var coil := PackedVector2Array()
			coil.resize(12)
			for i in 12:
				var t := float(i) / 11.0
				var a := rot + t * TAU * 1.2
				coil[i] = c + Vector2(cos(a), sin(a)) * r * (0.16 + 0.34 * t)
			ci.draw_polyline(coil, Color(0.30, 0.14, 0.46), maxf(1.4, r * 0.1), true)

		_:
			ci.draw_circle(c, r * 0.5, tint)
