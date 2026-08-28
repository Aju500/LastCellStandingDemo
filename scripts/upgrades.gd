class_name Upgrades
extends RefCounted

## Mid-run upgrade catalogue. Each entry is offered once per run; PlayerCell
## interprets the id in apply_upgrade().

enum Category { DNA, MEMBRANE, ENERGY, RESOURCE, MOTILITY }

const COLORS := {
	Category.DNA: Color(0.66, 0.36, 0.90),
	Category.MEMBRANE: Color(0.32, 0.60, 0.94),
	Category.ENERGY: Color(0.96, 0.79, 0.20),
	Category.RESOURCE: Color(0.64, 0.66, 0.70),
	Category.MOTILITY: Color(0.36, 0.80, 0.74),
}

const LABELS := {
	Category.DNA: "DNA",
	Category.MEMBRANE: "MEMBRANE",
	Category.ENERGY: "ENERGY",
	Category.RESOURCE: "UPTAKE",
	Category.MOTILITY: "MOTILITY",
}


static func catalog() -> Array:
	return [
		# ---- DNA (purple): protecting and restoring the strands -------------
		{
			"id": "histone_wrap", "category": Category.DNA, "title": "Histone Wrap",
			"desc": "Coiled protein shielding. Viruses fail to tear a strand 35% of the time.",
		},
		{
			"id": "repair_enzymes", "category": Category.DNA, "title": "Repair Enzymes",
			"desc": "Mending a strand costs 3 phosphorus instead of 5.",
		},
		{
			"id": "extra_chromatin", "category": Category.DNA, "title": "Extra Chromatin",
			"desc": "Carry one more strand than you were born with. Grows it now.",
		},

		# ---- MEMBRANE (blue): staying intact --------------------------------
		{
			"id": "lipid_reinforcement", "category": Category.MEMBRANE,
			"title": "Lipid Reinforcement",
			"desc": "The membrane knits back together 80% faster.",
		},
		{
			"id": "thick_bilayer", "category": Category.MEMBRANE, "title": "Thickened Bilayer",
			"desc": "Take 30% less damage from anything pressing on you.",
		},
		{
			"id": "heat_resistant_bonds", "category": Category.MEMBRANE,
			"title": "Heat-Resistant Bonds",
			"desc": "Lipids that hold at temperature. Thermal vents scald you 60% slower.",
		},

		# ---- ENERGY (yellow): burning less, gaining more ---------------------
		{
			"id": "mobile_efficiency", "category": Category.ENERGY, "title": "Mobile Efficiency",
			"desc": "Swimming burns 25% less energy at any size.",
		},
		{
			"id": "sulfur_oxidase", "category": Category.ENERGY, "title": "Sulfur Oxidase",
			"desc": "Sulfur motes yield 60% more energy.",
		},
		{
			"id": "metabolic_reserve", "category": Category.ENERGY, "title": "Metabolic Reserve",
			"desc": "+40 energy now, and running dry only halves your speed instead of quartering it.",
		},

		# ---- RESOURCE (grey): sensing and gathering --------------------------
		{
			"id": "extra_sensory", "category": Category.RESOURCE, "title": "Extra-Sensory",
			"desc": "Feel further through the murk. Vision range +35%.",
		},
		{
			"id": "chemoreception", "category": Category.RESOURCE, "title": "Chemoreception",
			"desc": "Taste the water. Nearby motes drift toward you on their own.",
		},
		{
			"id": "selective_uptake", "category": Category.RESOURCE, "title": "Selective Uptake",
			"desc": "Filter the worst of it. Mercury does 60% less damage.",
		},
		{
			"id": "elastic_recoil", "category": Category.MOTILITY, "title": "Elastic Recoil",
			"desc": "The membrane stores the wind-up instead of burning it. Dashing costs 45% less.",
		},

		# ---- FLAGELLUM ------------------------------------------------------
		{
			"id": "flag_power", "requires": "flagellum", "category": Category.MOTILITY,
			"title": "Power Stroke", "desc": "A heavier beat. +15% top speed.",
		},
		{
			"id": "flag_burst", "requires": "flagellum", "category": Category.MOTILITY,
			"title": "Burst Stroke", "desc": "Snap to speed. +80% acceleration.",
		},
		{
			"id": "flag_glide", "requires": "flagellum", "category": Category.ENERGY,
			"title": "Hydrodynamic Glide", "desc": "Slip through the water. Swimming costs 20% less.",
		},

		# ---- CILIA ----------------------------------------------------------
		{
			"id": "cilia_sweep", "requires": "cilia", "category": Category.RESOURCE,
			"title": "Ciliary Sweep", "desc": "Beat motes toward you from much further out.",
		},
		{
			"id": "cilia_sense", "requires": "cilia", "category": Category.RESOURCE,
			"title": "Ciliary Sensing", "desc": "Read the currents. Vision range +25%.",
		},
		{
			"id": "cilia_agility", "requires": "cilia", "category": Category.MOTILITY,
			"title": "Ciliary Agility", "desc": "Turn on a pinhead. +50% acceleration.",
		},

		# ---- VILLI ----------------------------------------------------------
		{
			"id": "villi_barbs", "requires": "villi", "category": Category.MEMBRANE,
			"title": "Barbed Villi", "desc": "Your spines gouge 80% harder.",
		},
		{
			"id": "villi_grip", "requires": "villi", "category": Category.MEMBRANE,
			"title": "Anchoring Villi", "desc": "Grip while you work. You breach 25% faster.",
		},
		{
			"id": "villi_recoil", "requires": "villi", "category": Category.MEMBRANE,
			"title": "Recoil Spines", "desc": "Attackers breach you 25% slower.",
		},

		# ---- CELL WALL ------------------------------------------------------
		{
			"id": "wall_thick", "requires": "cell_wall", "category": Category.MEMBRANE,
			"title": "Peptidoglycan Layer", "desc": "Another course of wall. +20% integrity.",
		},
		{
			"id": "wall_seal", "requires": "cell_wall", "category": Category.MEMBRANE,
			"title": "Self-Sealing Wall", "desc": "Breaches knit twice as fast.",
		},
		{
			"id": "wall_nucleoid", "requires": "cell_wall", "category": Category.DNA,
			"title": "Walled Nucleoid", "desc": "Viruses fail to reach your DNA 30% more often.",
		},

		# ---- MITOCHONDRIA ---------------------------------------------------
		{
			"id": "mito_krebs", "requires": "mitochondria", "category": Category.ENERGY,
			"title": "Krebs Cycle", "desc": "Wring more from a meal. +50% energy from cells.",
		},
		{
			"id": "mito_cristae", "requires": "mitochondria", "category": Category.ENERGY,
			"title": "Cristae Density", "desc": "+50% energy from sulfur and glucose.",
		},
		{
			"id": "mito_reserve", "requires": "mitochondria", "category": Category.ENERGY,
			"title": "ATP Reserve",
			"desc": "+60 energy now, and running dry only slows you to 60%.",
		},

		# ---- CHLOROPLAST ----------------------------------------------------
		{
			"id": "chloro_stacking", "requires": "chloroplast", "category": Category.ENERGY,
			"title": "Thylakoid Stacking", "desc": "Grow glucose 40% more often.",
		},
		{
			"id": "chloro_fixation", "requires": "chloroplast", "category": Category.ENERGY,
			"title": "Carbon Fixation", "desc": "The glucose you grow comes out 80% larger.",
		},
		{
			"id": "chloro_surplus", "requires": "chloroplast", "category": Category.DNA,
			"title": "Photosynthate Surplus", "desc": "Every glucose also yields one phosphorus.",
		},

		# ---- NUCLEUS -------------------------------------------------------
		{
			"id": "nuclear_envelope", "requires": "nucleus", "category": Category.DNA,
			"title": "Nuclear Envelope",
			"desc": "A second lipid layer around the nucleoplasm. Viruses fail 40% more often.",
		},
		{
			"id": "nucleolus", "requires": "nucleus", "category": Category.DNA,
			"title": "Nucleolus",
			"desc": "Transcription on site. Mending a strand needs 2 fewer phosphorus.",
		},
		{
			"id": "chromatin_bank", "requires": "nucleus", "category": Category.DNA,
			"title": "Chromatin Bank",
			"desc": "Spare copies coiled in reserve. +2 maximum strands, grown now.",
		},
	]


## Three distinct cards, biased to cover different categories when it can.
## Organelle-gated entries only enter the pool while that organelle is equipped.
static func draw_offer(taken: Dictionary, equipped: Array = [], count := 3) -> Array:
	var pool := []
	for u in catalog():
		if taken.has(u.id):
			continue
		if u.has("requires") and not equipped.has(u.requires):
			continue
		pool.append(u)
	pool.shuffle()

	var offer := []
	var used_categories := {}
	for u in pool:
		if offer.size() >= count:
			break
		if used_categories.has(u.category):
			continue
		used_categories[u.category] = true
		offer.append(u)
	# Backfill if we ran out of distinct categories.
	for u in pool:
		if offer.size() >= count:
			break
		if not offer.has(u):
			offer.append(u)
	return offer
