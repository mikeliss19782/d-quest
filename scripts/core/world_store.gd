class_name WorldStore
extends RefCounted
## The saved worlds list on the title screen, and "Continue Last Game".
## Every world is one JSON file in user://games/. A small index file keeps
## each world's title and size so the list opens fast even with big worlds.

const INDEX := "user://games/index.json"
const LAST := "user://games/last_played.txt"


## Saved worlds, most recently saved first:
## [{path, title, seed, width, height, saved_at, has_save}]
static func list() -> Array:
	var index: Dictionary = {}
	if FileAccess.file_exists(INDEX):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
		if parsed is Dictionary:
			index = parsed
	DirAccess.make_dir_recursive_absolute(GameData.SAVE_DIR)
	var out: Array = []
	var fresh := {}
	var changed := false
	for f: String in DirAccess.get_files_at(GameData.SAVE_DIR):
		if not f.ends_with(".json") or f == "index.json" or f == "last.json":
			continue
		var path := "%s/%s" % [GameData.SAVE_DIR, f]
		var mtime := FileAccess.get_modified_time(path)
		var entry: Dictionary = index.get(path, {})
		if entry.is_empty() or int(entry.get("mtime", -1)) != mtime:
			entry = _read_entry(path)
			if entry.is_empty():
				continue
			entry["mtime"] = mtime
			changed = true
		entry["path"] = path
		fresh[path] = entry
		out.append(entry)
	if changed or fresh.size() != index.size():
		var fi := FileAccess.open(INDEX, FileAccess.WRITE)
		if fi:
			fi.store_string(JSON.stringify(fresh))
			fi.close()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("saved_at", "")) > str(b.get("saved_at", "")))
	return out


static func _read_entry(path: String) -> Dictionary:
	var gd := GameData.load_from(path)
	if gd == null:
		return {}
	var ow := gd.get_map("overworld")
	return {
		"title": gd.title(), "seed": gd.get_seed(),
		"width": int(ow.get("width", 0)), "height": int(ow.get("height", 0)),
		"saved_at": str(gd.data["meta"].get("saved_at", "")),
		"has_save": gd.data.has("save"),
	}


## The world to open with "Continue Last Game", or "" if there is none.
static func last_played() -> String:
	if FileAccess.file_exists(LAST):
		var p := FileAccess.get_file_as_string(LAST).strip_edges()
		if p != "" and FileAccess.file_exists(p):
			return p
	if FileAccess.file_exists(GameData.last_save_path()):
		return GameData.last_save_path()
	return ""


static func set_last_played(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(GameData.SAVE_DIR)
	var f := FileAccess.open(LAST, FileAccess.WRITE)
	if f:
		f.store_string(path)
		f.close()


static func delete(path: String) -> void:
	DirAccess.remove_absolute(path)
	if last_played() == path:
		DirAccess.remove_absolute(LAST)
