class_name ContentDB
extends RefCounted
## Loads the hand-editable content files in res://data/ (tiles, enemy
## families, name syllables, lore templates). Generators read from here, so
## changing a JSON file changes what gets generated without touching code.

static var _cache: Dictionary = {}


static func load_json(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("ContentDB: could not parse %s" % path)
		return {}
	_cache[path] = parsed
	return parsed


static func tiles() -> Dictionary:
	return load_json("res://data/tiles.json")


static func enemy_families() -> Dictionary:
	return load_json("res://data/enemy_families.json")


static func name_parts() -> Dictionary:
	return load_json("res://data/name_parts.json")


static func lore_templates() -> Dictionary:
	return load_json("res://data/lore_templates.json")


## Spells, battle items and enemy ability effects (data/battle.json).
static func battle() -> Dictionary:
	return load_json("res://data/battle.json")


static func item_def(id: String) -> Dictionary:
	for it: Dictionary in battle().get("items", []):
		if it["id"] == id:
			return it
	return {}


## Tile lookup tables built once from tiles.json.
static var _by_char: Dictionary = {}
static var _by_id: Dictionary = {}


static func _index_tiles() -> void:
	if not _by_char.is_empty():
		return
	for t: Dictionary in tiles().get("tiles", []):
		_by_char[t["char"]] = t
		_by_id[t["id"]] = t


static func tile_by_char(c: String) -> Dictionary:
	_index_tiles()
	return _by_char.get(c, {})


static func tile_by_id(id: String) -> Dictionary:
	_index_tiles()
	return _by_id.get(id, {})


static func char_of(id: String) -> String:
	return tile_by_id(id).get("char", "?")


static func is_walkable_char(c: String) -> bool:
	return tile_by_char(c).get("walkable", false)


static func region_themes() -> Array:
	return load_json("res://data/region_themes.json").get("themes", [])


static func region_theme(id: String) -> Dictionary:
	for t: Dictionary in region_themes():
		if t["id"] == id:
			return t
	return {}
