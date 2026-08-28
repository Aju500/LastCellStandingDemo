class_name SaveGame
extends RefCounted

## Between-run progress, written to user:// as JSON after every run and every
## purchase. JSON turns every number into a float, so everything is re-typed on
## the way back in rather than trusted.

const PATH := "user://lastcell_save.json"
const VERSION := 1
const START_SLOTS := 4


static func blank() -> Dictionary:
	return {
		"version": VERSION,
		"points": 0.0,
		"nitrogen": 0,
		"owned": [],
		"equipped": [],
		"slots": START_SLOTS,
		"runs": 0,
		"best_size": 0,
		"quest_index": 0,
		"quest_progress": 0,
	}


static func load_data() -> Dictionary:
	var data := blank()
	if not FileAccess.file_exists(PATH):
		return data
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_warning("Could not open save at %s" % PATH)
		return data
	var raw := f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Save file was unreadable; starting fresh.")
		return data

	data.points = float(parsed.get("points", 0.0))
	data.nitrogen = maxi(0, int(parsed.get("nitrogen", 0)))
	data.slots = maxi(1, int(parsed.get("slots", START_SLOTS)))
	data.runs = int(parsed.get("runs", 0))
	data.best_size = int(parsed.get("best_size", 0))
	data.quest_index = maxi(0, int(parsed.get("quest_index", 0)))
	data.quest_progress = maxi(0, int(parsed.get("quest_progress", 0)))
	data.owned = _string_list(parsed.get("owned", []))
	data.equipped = _string_list(parsed.get("equipped", []))

	# Never trust the file to be self-consistent.
	var valid := []
	for o in Organelles.catalog():
		valid.append(o.id)
	data.owned = data.owned.filter(func(id): return valid.has(id))
	data.equipped = data.equipped.filter(func(id): return data.owned.has(id))
	if data.equipped.size() > data.slots:
		data.equipped = data.equipped.slice(0, data.slots)
	return data


static func _string_list(v: Variant) -> Array:
	var out := []
	if typeof(v) != TYPE_ARRAY:
		return out
	for item in v:
		if typeof(item) == TYPE_STRING and not out.has(item):
			out.append(item)
	return out


static func save_data(data: Dictionary) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Could not write save to %s" % PATH)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


## Overwrites with a fresh blank rather than deleting, so the next load can't
## race a half-removed file.
static func wipe() -> Dictionary:
	var data := blank()
	save_data(data)
	return data
