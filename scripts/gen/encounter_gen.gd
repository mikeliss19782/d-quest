class_name EncounterGen
extends RefCounted
## Decides which enemies appear where. On the overworld each named region has
## a danger rank from 1 to 50 (set automatically or by hand in the builder)
## and its enemies come from the matching level tier. Caves use tougher
## enemies the deeper they are in the list.


static func generate(gd: GameData, _rng: RandomNumberGenerator, _opts: Dictionary) -> void:
	var ow: Dictionary = gd.get_map("overworld")
	var zones: Array = []
	for tier in EnemyGen.TIERS:
		var ids: Array = []
		for e: Dictionary in gd.data["enemies"]:
			if e["tier"] == tier:
				ids.append(e["id"])
		zones.append({"tier": tier, "enemies": ids})
	# Worlds without regions fall back to rings around the start.
	if ow.get("regions", []).is_empty():
		var start: Dictionary = gd.data["world"]["start"]
		var max_d := 20.0
		for s: Dictionary in ow["sites"]:
			max_d = maxf(max_d, Vector2(s["x"] - start["x"], s["y"] - start["y"]).length())
		for z: Dictionary in zones:
			var tier: int = z["tier"]
			z["max_dist"] = int(max_d * (tier + 1) / EnemyGen.TIERS) if tier < EnemyGen.TIERS - 1 else 99999
	ow["encounter_zones"] = zones

	for map: Dictionary in gd.data["maps"].values():
		if map["type"] != "dungeon":
			continue
		var tier := mini(int(map.get("depth", 1)), EnemyGen.TIERS - 1)
		map["encounters"] = gd.data["enemies"].filter(
			func(e: Dictionary) -> bool: return e["tier"] == tier or e["tier"] == tier - 1
		).map(func(e: Dictionary) -> String: return e["id"])


## Danger rank 1..50 to an enemy tier.
static func tier_for_rank(rank: int) -> int:
	return clampi(int((rank - 1) * EnemyGen.TIERS / 50.0), 0, EnemyGen.TIERS - 1)


## Danger rank at a spot of the overworld (1 if the world has no regions).
static func rank_at(map: Dictionary, x: int, y: int) -> int:
	var regions: Array = map.get("regions", [])
	if regions.is_empty():
		return 1
	var i := WorldSampler.for_map(map).region_at(x, y)
	return int(regions[i].get("difficulty", 1)) if i >= 0 else 1


## Picks an enemy for a step on (x, y). Used by the world scene.
static func pick_enemy(gd: GameData, map: Dictionary, x: int, y: int, rng: RandomNumberGenerator) -> Dictionary:
	var pool: Array = []
	if map["type"] == "overworld":
		var zones: Array = map.get("encounter_zones", [])
		var zone: Dictionary = {}
		if not map.get("regions", []).is_empty():
			var tier := tier_for_rank(rank_at(map, x, y))
			for z: Dictionary in zones:
				if int(z["tier"]) == tier:
					zone = z
		else:
			var start: Dictionary = gd.data["world"]["start"]
			var d := Vector2(x - start["x"], y - start["y"]).length()
			for z: Dictionary in zones:
				if d <= float(z.get("max_dist", 99999)):
					zone = z
					break
		if zone.is_empty():
			return {}
		var td := ContentDB.tile_by_char(GameData.tile_at(map, x, y))
		var tile_id: String = td.get("habitat", td.get("id", ""))
		for id: String in zone["enemies"]:
			var e := gd.get_enemy(id)
			if tile_id in e.get("habitats", []):
				pool.append(e)
		if pool.is_empty():
			pool = zone["enemies"].map(func(id: String) -> Dictionary: return gd.get_enemy(id))
	else:
		pool = map.get("encounters", []).map(func(id: String) -> Dictionary: return gd.get_enemy(id))
	pool = pool.filter(func(e: Dictionary) -> bool: return not e.is_empty())
	if pool.is_empty():
		return {}
	return SeedUtil.pick(rng, pool)
