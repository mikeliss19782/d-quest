class_name AssetLibrary
extends RefCounted
## Your collection of things you liked, to drop into any world: for now named
## regions (their exact land, towns and caves). Enemies, towns, items and
## lore pieces will join it in later steps. Each asset is one JSON file in
## the user data folder under library/<kind>/, so libraries are easy to copy
## and share.

const DIR := "user://library"


static func kind_dir(kind: String) -> String:
	return "%s/%s" % [DIR, kind]


## Saves a kept region (see RegionStamp). Returns the file path.
static func save_region(stamp: Dictionary) -> String:
	var dir := kind_dir("regions")
	DirAccess.make_dir_recursive_absolute(dir)
	var base := str(stamp.get("name", "region")).to_snake_case().validate_filename()
	var path := "%s/%s.json" % [dir, base]
	var n := 2
	while FileAccess.file_exists(path):
		path = "%s/%s_%d.json" % [dir, base, n]
		n += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(stamp, "  ", false))
	f.close()
	return path


## Library entries: [{path, name, theme, difficulty}], sorted by name.
static func list(kind: String = "regions") -> Array:
	var out: Array = []
	var dir := kind_dir(kind)
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var d := load_asset("%s/%s" % [dir, f])
		if d.is_empty():
			continue
		out.append({"path": "%s/%s" % [dir, f], "name": d.get("name", f), "theme": d.get("theme", ""), "difficulty": int(d.get("difficulty", 1))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]) < str(b["name"]))
	return out


static func load_asset(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	if parsed.get("format", "") == RegionStamp.FORMAT:
		RegionStamp.fix_types(parsed)
	return parsed


static func delete(path: String) -> void:
	DirAccess.remove_absolute(path)
