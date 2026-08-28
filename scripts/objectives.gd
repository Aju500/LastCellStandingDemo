class_name Objectives
extends RefCounted

## An endless stream of goals, one active at a time, generated deterministically
## from its index so the save only has to store the index and the progress.
## Completing one pays nitrogen and evolution points and rolls the next.

enum Kind { CONSUME_CELLS, CONSUME_PREDATORS, CONSUME_ELITES,
	COLLECT_CHEM, BREAK_STRUCTURES, KILL_BOSS }

const CHEM_NAMES := {
	Chemical.Kind.SULFUR: "sulfur",
	Chemical.Kind.PHOSPHORUS: "phosphorus",
	Chemical.Kind.GLUCOSE: "glucose",
	Chemical.Kind.MEMBRANE: "membrane scraps",
	Chemical.Kind.NITROGEN: "nitrogen",
}


## Deterministic for a given index, so nothing about the quest itself is saved.
static func make(index: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("lastcell-objective-%d" % index)
	var tier := 1.0 + float(index) * 0.28

	# Every fifth objective is the boss, once there's been time to meet it.
	var kind: int = Kind.CONSUME_CELLS
	if index > 0 and index % 5 == 0:
		kind = Kind.KILL_BOSS
	else:
		var roll := rng.randi_range(0, 4)
		kind = [Kind.CONSUME_CELLS, Kind.CONSUME_PREDATORS, Kind.CONSUME_ELITES,
			Kind.COLLECT_CHEM, Kind.BREAK_STRUCTURES][roll]

	var quest := {
		"index": index,
		"kind": kind,
		"target": 1,
		"chem": Chemical.Kind.SULFUR,
		"nitrogen": 1 + int(index / 3),
		"points": int(60.0 * tier),
		"text": "",
	}

	match kind:
		Kind.CONSUME_CELLS:
			quest.target = int(round(12.0 * tier))
			quest.text = "Consume %d cells" % quest.target
		Kind.CONSUME_PREDATORS:
			quest.target = maxi(2, int(round(3.0 * tier)))
			quest.text = "Consume %d cells larger than you" % quest.target
		Kind.CONSUME_ELITES:
			quest.target = maxi(2, int(round(2.5 * tier)))
			quest.text = "Consume %d elite cells" % quest.target
		Kind.COLLECT_CHEM:
			var pool := [Chemical.Kind.SULFUR, Chemical.Kind.PHOSPHORUS,
				Chemical.Kind.GLUCOSE, Chemical.Kind.MEMBRANE]
			quest.chem = pool[rng.randi_range(0, pool.size() - 1)]
			var scale := 10.0 if quest.chem == Chemical.Kind.SULFUR else 3.0
			quest.target = maxi(2, int(round(scale * tier)))
			quest.text = "Collect %d %s" % [quest.target, CHEM_NAMES[quest.chem]]
		Kind.BREAK_STRUCTURES:
			quest.target = maxi(1, int(round(1.5 * tier)))
			quest.text = "Destroy %d spawners or nitro-crystals" % quest.target
		Kind.KILL_BOSS:
			quest.target = 1
			quest.nitrogen += 3
			quest.points += 150
			quest.text = "Defeat the Cluster"

	return quest


## Does `event` (a Kind plus optional detail) advance this quest?
static func counts(quest: Dictionary, event: int, chem := -1) -> bool:
	if quest.kind != event:
		return false
	if event == Kind.COLLECT_CHEM:
		return chem == quest.chem
	return true
