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
## The file this world was loaded from or last saved to ("" if never saved).
var path := ""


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
## Order: hand edits ("overrides"), baked "rows", then the procedural terrain.
## Wrapped worlds (see WorldOptions.EDGES) wrap x (and y) around first.
static func tile_at(map: Dictionary, x: int, y: int) -> String:
	var wrap: String = map.get("wrap", "border")
	if wrap != "border":
		x = posmod(x, int(map["width"]))
		if wrap == "torus":
			y = posmod(y, int(map["height"]))
	if y < 0 or y >= int(map["height"]) or x < 0 or x >= int(map["width"]):
		return ""
	var ov: Dictionary = map.get("overrides", {})
	if not ov.is_empty():
		var key := "%d,%d" % [x, y]
		if ov.has(key):
			return ov[key]
	if map.has("rows"):
		return (map["rows"][y] as String)[x]
	return WorldSampler.for_map(map).tile(x, y)


## Changes one tile. Baked maps edit their rows; procedural maps record an override.
static func set_tile(map: Dictionary, x: int, y: int, c: String) -> void:
	var wrap: String = map.get("wrap", "border")
	if wrap != "border":
		x = posmod(x, int(map["width"]))
		if wrap == "torus":
			y = posmod(y, int(map["height"]))
	if map.has("rows"):
		var row: String = map["rows"][y]
		map["rows"][y] = row.substr(0, x) + c + row.substr(x + 1)
	else:
		if not map.has("overrides"):
			map["overrides"] = {}
		map["overrides"]["%d,%d" % [x, y]] = c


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
		for site: Dictionary in map.get("sites", []):
			site["x"] = int(site["x"])
			site["y"] = int(site["y"])
		if map.get("terrain") is Dictionary:
			fix_terrain_types(map["terrain"])
		for r: Dictionary in map.get("regions", []):
			for k in ["x", "y", "difficulty"]:
				r[k] = int(r[k])
			if r.has("stamp"):
				RegionStamp.fix_types(r["stamp"])
		var roads: Array = []
		for r: Array in map.get("roads", []):
			roads.append([int(r[0]), int(r[1]), int(r[2]), int(r[3])])
		if map.has("roads"):
			map["roads"] = roads
		if map.get("exit") is Dictionary:
			for k in ["x", "y"]:
				map["exit"][k] = int(map["exit"][k])
	var s: Dictionary = data["world"]["start"]
	s["x"] = int(s["x"])
	s["y"] = int(s["y"])
	if data.get("save") is Dictionary and data["save"].has("x"):
		data["save"]["x"] = int(data["save"]["x"])
		data["save"]["y"] = int(data["save"]["y"])
	var opts: Dictionary = data["meta"].get("options", {})
	for k: String in opts:
		if typeof(opts[k]) == TYPE_FLOAT:
			opts[k] = int(opts[k])
	for st: Dictionary in opts.get("keep_regions", []):
		RegionStamp.fix_types(st)


static func fix_terrain_types(terrain: Dictionary) -> void:
	for k in ["elev_seed", "moist_seed", "river_seed", "lake_seed", "v"]:
		if terrain.has(k):
			terrain[k] = int(terrain[k])
	var cont: Array = []
	for c: Array in terrain.get("continents", []):
		cont.append([int(c[0]), int(c[1])])
	if terrain.has("continents"):
		terrain["continents"] = cont


func save_to(p_path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(p_path.get_base_dir())
	var f := FileAccess.open(p_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	data["meta"]["saved_at"] = Time.get_datetime_string_from_system(false, true)
	f.store_string(to_json())
	f.close()
	path = p_path
	return OK


## Saves to this world's own file (picking one the first time).
func save() -> Error:
	if path == "" or path == last_save_path():
		path = default_save_path()
		var n := 2
		while FileAccess.file_exists(path):
			path = default_save_path().trim_suffix(".json") + "_%d.json" % n
			n += 1
	return save_to(path)


static func load_from(p_path: String) -> GameData:
	if not FileAccess.file_exists(p_path):
		return null
	var gd := from_json(FileAccess.get_file_as_string(p_path))
	if gd:
		gd.path = p_path
	return gd


func default_save_path() -> String:
	var safe := title().to_snake_case().validate_filename()
	if safe.is_empty():
		safe = "game"
	return "%s/%s_%d.json" % [SAVE_DIR, safe, get_seed()]


## Old saves used one shared "last.json"; still read for Continue.
static func last_save_path() -> String:
	return SAVE_DIR + "/last.json"
