class_name EncounterGen
extends RefCounted
## Decides which enemies appear where. The overworld is split into rings
## around the castle (harder further out); caves use tougher enemies the
## deeper they are in the list.


static func generate(gd: GameData, _rng: RandomNumberGenerator, _opts: Dictionary) -> void:
	var ow: Dictionary = gd.get_map("overworld")
	var start: Dictionary = gd.data["world"]["start"]
	var max_d := 0.0
	for s: Dictionary in ow["sites"]:
		max_d = maxf(max_d, Vector2(s["x"] - start["x"], s["y"] - start["y"]).length())
	max_d = maxf(max_d, 20.0)
	var zones: Array = []
	for tier in EnemyGen.TIERS:
		var ids: Array = []
		for e: Dictionary in gd.data["enemies"]:
			if e["tier"] == tier:
				ids.append(e["id"])
		zones.append({"max_dist": int(max_d * (tier + 1) / EnemyGen.TIERS) if tier < EnemyGen.TIERS - 1 else 99999, "tier": tier, "enemies": ids})
	ow["encounter_zones"] = zones

	for map: Dictionary in gd.data["maps"].values():
		if map["type"] != "dungeon":
			continue
		var tier := mini(int(map.get("depth", 1)), EnemyGen.TIERS - 1)
		map["encounters"] = gd.data["enemies"].filter(
			func(e: Dictionary) -> bool: return e["tier"] == tier or e["tier"] == tier - 1
		).map(func(e: Dictionary) -> String: return e["id"])


## Picks an enemy for a step on (x, y). Used by the world scene.
static func pick_enemy(gd: GameData, map: Dictionary, x: int, y: int, rng: RandomNumberGenerator) -> Dictionary:
	var pool: Array = []
	if map["type"] == "overworld":
		var start: Dictionary = gd.data["world"]["start"]
		var d := Vector2(x - start["x"], y - start["y"]).length()
		var tile_id: String = ContentDB.tile_by_char(GameData.tile_at(map, x, y)).get("id", "")
		for z: Dictionary in map.get("encounter_zones", []):
			if d <= float(z["max_dist"]):
				for id: String in z["enemies"]:
					var e := gd.get_enemy(id)
					if tile_id in e.get("habitats", []):
						pool.append(e)
				if pool.is_empty():
					pool = z["enemies"].map(func(id: String) -> Dictionary: return gd.get_enemy(id))
				break
	else:
		pool = map.get("encounters", []).map(func(id: String) -> Dictionary: return gd.get_enemy(id))
	pool = pool.filter(func(e: Dictionary) -> bool: return not e.is_empty())
	if pool.is_empty():
		return {}
	return SeedUtil.pick(rng, pool)
