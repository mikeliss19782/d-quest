class_name QuestGen
extends RefCounted
## Generates the main quest chain plus side quests, hooked into real towns,
## NPCs, caves and enemies of this game. Quest givers get matching dialog.


static func generate(gd: GameData, rng: RandomNumberGenerator, _opts: Dictionary) -> void:
	var names := NameGen.new(rng)
	var lore: Dictionary = gd.data["lore"]
	var ow: Dictionary = gd.get_map("overworld")
	var towns: Array = ow["sites"].filter(func(s: Dictionary) -> bool: return s["kind"] == "town")
	var caves: Array = ow["sites"].filter(func(s: Dictionary) -> bool: return s["kind"] == "cave")
	var castle: Dictionary = ow["sites"].filter(func(s: Dictionary) -> bool: return s["kind"] == "castle")[0]
	var quests: Array = []
	var items: Array = []
	_undo_previous(gd)

	# --- Main quest: king -> sage in a town -> artifact in the deepest cave -> villain.
	var sage_town: Dictionary = SeedUtil.pick(rng, towns) if not towns.is_empty() else castle
	var final_cave: Dictionary = caves.back() if not caves.is_empty() else castle
	var sage: Dictionary = gd.get_character("sage")
	var artifact: String = lore.get("artifact", "Relic")
	items.append({"id": "artifact", "name": artifact, "kind": "key", "description": "The relic of the prophecy."})
	_place_sage(gd, rng, sage_town, sage, artifact, final_cave)
	quests.append({
		"id": "main", "name": "The %s" % artifact, "type": "main", "giver": "king",
		"steps": [
			{"kind": "talk", "map": castle["map"], "npc": "king", "text": "Hear the king's plea in %s." % castle["name"]},
			{"kind": "talk", "map": sage_town["map"], "npc": "sage", "text": "Find %s in %s." % [sage.get("name", "the sage"), sage_town["name"]]},
			{"kind": "defeat", "map": final_cave["map"], "npc": "guardian", "text": "Defeat the guardian of %s." % final_cave["name"]},
			{"kind": "obtain", "item": "artifact", "text": "Claim the %s." % artifact},
			{"kind": "defeat", "npc": "villain", "text": "Confront %s, %s." % [lore["villain"]["name"], lore["villain"]["title"]]},
		],
		"reward": {"gold": 0, "text": "Peace returns to %s." % lore.get("world_name", "the land")},
	})
	var king_map: Dictionary = gd.get_map(castle["map"])
	for n: Dictionary in king_map.get("npcs", []):
		if n["id"] == "king":
			n["quest"] = "main"
			n["base_dialog"] = n["dialog"].duplicate()
			n["dialog"].append("Seek out %s in %s. Only they remember where the %s rests." % [sage.get("name", "the sage"), sage_town["name"], artifact])

	# --- Side quests: one per town, from a few templates.
	var qi := 0
	for town: Dictionary in towns:
		var map: Dictionary = gd.get_map(town["map"])
		var villagers: Array = map.get("npcs", []).filter(func(n: Dictionary) -> bool: return n["role"] == "villager" and n["quest"] == "")
		if villagers.is_empty():
			continue
		var giver: Dictionary = SeedUtil.pick(rng, villagers)
		var q := _side_quest(rng, names, gd, town, towns, caves, items, qi)
		giver["quest"] = q["id"]
		giver["base_dialog"] = giver["dialog"].duplicate()
		giver["dialog"] = [q["hook"]]
		q["giver"] = giver["id"]
		q["giver_map"] = town["map"]
		q.erase("hook")
		quests.append(q)
		qi += 1
	gd.data["quests"] = quests
	gd.data["items"] = items


## Removes what an earlier quest roll added to NPCs, so quests can be re-rolled alone.
static func _undo_previous(gd: GameData) -> void:
	for map: Dictionary in gd.data["maps"].values():
		var npcs: Array = map.get("npcs", [])
		map["npcs"] = npcs.filter(func(n: Dictionary) -> bool: return n["id"] != "sage")
		for n: Dictionary in map["npcs"]:
			if n.has("base_dialog"):
				n["dialog"] = n["base_dialog"]
				n.erase("base_dialog")
			if n["role"] != "boss":
				n["quest"] = ""


static func _place_sage(gd: GameData, rng: RandomNumberGenerator, town: Dictionary, sage: Dictionary, artifact: String, cave: Dictionary) -> void:
	var map: Dictionary = gd.get_map(town["map"])
	if map.is_empty():
		return
	# Put the sage on a free floor or grass tile.
	var taken := {}
	for n: Dictionary in map["npcs"]:
		taken[Vector2i(n["x"], n["y"])] = true
	for _try in 200:
		var p := Vector2i(rng.randi_range(2, map["width"] - 3), rng.randi_range(2, map["height"] - 3))
		var ch := GameData.tile_at(map, p.x, p.y)
		if (ch == ContentDB.char_of("grass") or ch == ContentDB.char_of("floor")) and not taken.has(p):
			map["npcs"].append({
				"id": "sage", "name": sage.get("name", "Sage"), "x": p.x, "y": p.y, "sprite": 3, "role": "sage",
				"wander": false, "quest": "main",
				"dialog": [
					"So the prophecy chose you.",
					"The %s sleeps in %s, watched by a terrible guardian." % [artifact, cave["name"]],
				],
			})
			return


static func _side_quest(rng: RandomNumberGenerator, names: NameGen, gd: GameData, town: Dictionary, towns: Array, caves: Array, items: Array, qi: int) -> Dictionary:
	var kind: String = SeedUtil.pick(rng, ["hunt", "fetch", "deliver"])
	if kind == "fetch" and caves.is_empty():
		kind = "hunt"
	if kind == "deliver" and towns.size() < 2:
		kind = "hunt"
	var id := "side_%d" % qi
	match kind:
		"hunt":
			var e: Dictionary = SeedUtil.pick(rng, gd.data["enemies"].filter(func(x: Dictionary) -> bool: return x["tier"] <= 2))
			var n := rng.randi_range(3, 6)
			return {"id": id, "name": "%s Trouble" % e["name"], "type": "side",
				"steps": [{"kind": "hunt", "enemy": e["id"], "count": n, "text": "Defeat %d %s." % [n, e["name"]]}],
				"reward": {"gold": 20 * n, "text": "%d gold" % (20 * n)},
				"hook": "The %s keep raiding our fields. Could you drive off %d of them?" % [e["name"], n]}
		"fetch":
			var cave: Dictionary = SeedUtil.pick(rng, caves)
			var item_name := "%s's %s" % [names.person(), SeedUtil.pick(rng, ["Locket", "Ring", "Journal", "Pendant", "Compass", "Flute"])]
			var item_id := "item_%d" % items.size()
			items.append({"id": item_id, "name": item_name, "kind": "quest", "description": "Lost in %s." % cave["name"]})
			return {"id": id, "name": "The Lost %s" % item_name.split(" ")[-1], "type": "side",
				"steps": [{"kind": "obtain", "item": item_id, "map": cave["map"], "text": "Recover %s from %s." % [item_name, cave["name"]]}],
				"reward": {"gold": 80, "text": "80 gold"},
				"hook": "I dropped %s while fleeing %s. Please, bring it back!" % [item_name, cave["name"]]}
		_:
			var others: Array = towns.filter(func(t: Dictionary) -> bool: return t["map"] != town["map"])
			var dest: Dictionary = SeedUtil.pick(rng, others)
			var who := names.person()
			return {"id": id, "name": "A Letter for %s" % who, "type": "side",
				"steps": [{"kind": "deliver", "map": dest["map"], "text": "Deliver a letter to %s in %s." % [who, dest["name"]]}],
				"reward": {"gold": 40, "text": "40 gold"},
				"hook": "Would you carry this letter to %s in %s? The roads are too dangerous for me." % [who, dest["name"]]}
