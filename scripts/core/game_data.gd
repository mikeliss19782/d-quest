class_name GameData
extends RefCounted
## One whole game: lore, characters, enemies, maps, quests.
##
## It is a plain Dictionary so it saves to readable JSON that you can edit by
## hand (and that the builder screens will edit later). See docs/DATA_FORMATS.md.

const FORMAT := "dquest-game"
const VERSION := 1
const SAVE_DIR := "user://games"

var data: Dictionary = {}


static func empty(game_seed: int) -> GameData:
	var gd := GameData.new()
	gd.data = {
		"format": FORMAT,
		"version": VERSION,
		"meta": {"title": "", "seed": game_seed, "section_seeds": {}},
		"world": {"start": {"map": "", "x": 0, "y": 0}},
		"lore": {},
		"characters": [],
		"enemies": [],
		"items": [],
		"maps": {},
		"quests": [],
	}
	return gd


# --- convenience accessors -------------------------------------------------

func get_seed() -> int:
	return int(data["meta"]["seed"])


func title() -> String:
	return str(data["meta"].get("title", ""))


func get_map(id: String) -> Dictionary:
	return data["maps"].get(id, {})


func get_enemy(id: String) -> Dictionary:
	for e: Dictionary in data["enemies"]:
		if e["id"] == id:
			return e
	return {}


func get_character(id: String) -> Dictionary:
	for c: Dictionary in data["characters"]:
		if c["id"] == id:
			return c
	return {}


## Character code of the tile at (x, y) on a map, or "" if outside.
static func tile_at(map: Dictionary, x: int, y: int) -> String:
	if y < 0 or y >= int(map["height"]) or x < 0 or x >= int(map["width"]):
		return ""
	return (map["rows"][y] as String)[x]


static func set_tile(map: Dictionary, x: int, y: int, c: String) -> void:
	var row: String = map["rows"][y]
	map["rows"][y] = row.substr(0, x) + c + row.substr(x + 1)


# --- saving / loading -------------------------------------------------------

func to_json() -> String:
	return JSON.stringify(data, "  ", false)


static func from_json(text: String) -> GameData:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or parsed.get("format", "") != FORMAT:
		push_error("Not a d-quest game file")
		return null
	var gd := GameData.new()
	gd.data = parsed
	gd._fix_number_types()
	return gd


## JSON turns every number into a float. Turn the ones we use as ints back.
func _fix_number_types() -> void:
	data["meta"]["seed"] = int(data["meta"]["seed"])
	for map: Dictionary in data["maps"].values():
		for k in ["width", "height"]:
			map[k] = int(map[k])
		for w: Dictionary in map.get("warps", []):
			for k in ["x", "y", "tx", "ty"]:
				w[k] = int(w[k])
		for n: Dictionary in map.get("npcs", []):
			for k in ["x", "y", "sprite"]:
				n[k] = int(n[k])
		if map.get("exit") is Dictionary:
			for k in ["x", "y"]:
				map["exit"][k] = int(map["exit"][k])
	var s: Dictionary = data["world"]["start"]
	s["x"] = int(s["x"])
	s["y"] = int(s["y"])


func save_to(path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json())
	f.close()
	return OK


static func load_from(path: String) -> GameData:
	if not FileAccess.file_exists(path):
		return null
	return from_json(FileAccess.get_file_as_string(path))


func default_save_path() -> String:
	var safe := title().to_snake_case().validate_filename()
	if safe.is_empty():
		safe = "game"
	return "%s/%s_%d.json" % [SAVE_DIR, safe, get_seed()]


static func last_save_path() -> String:
	return SAVE_DIR + "/last.json"
