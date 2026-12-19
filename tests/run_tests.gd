extends SceneTree
## Headless checks for the generators. Run from the project folder:
##   godot --headless --script res://tests/run_tests.gd
## Exits with code 0 when everything passes.

var failures := 0


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	_test_determinism()
	_test_reachability()
	_test_references()
	_test_save_load()
	_test_reroll()
	_test_sprites()
	_test_big_worlds()
	_test_wrapping()
	_test_continents()
	_test_regions()
	_test_kept_regions()
	_test_huge_world()
	_test_terrain_variety()
	_test_number_picker()
	_test_battles()
	_test_battle_views()
	print("Done in %d ms, %d failure(s)." % [Time.get_ticks_msec() - t0, failures])
	quit(1 if failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func _test_determinism() -> void:
	print("Same seed gives the same game")
	var a := GameGenerator.generate(12345).to_json()
	var b := GameGenerator.generate(12345).to_json()
	var c := GameGenerator.generate(54321).to_json()
	check(a == b, "seed 12345 twice is identical")
	check(a != c, "a different seed gives a different game")


func _test_reachability() -> void:
	print("Every site and NPC can be reached")
	for s in [1, 2, 3, 777, 99999]:
		var gd := GameGenerator.generate(s)
		var ow := gd.get_map("overworld")
		var start: Dictionary = gd.data["world"]["start"]
		var reach := _flood(ow, Vector2i(start["x"], start["y"]))
		var all_ok := true
		for site: Dictionary in ow["sites"]:
			if not reach.has(Vector2i(site["x"], site["y"])):
				all_ok = false
		check(all_ok and ow["sites"].size() >= 4, "seed %d: %d overworld sites reachable" % [s, ow["sites"].size()])
		for map: Dictionary in gd.data["maps"].values():
			if map["type"] == "overworld":
				continue
			var entry: Dictionary = map["entry"]
			var r := _flood(map, Vector2i(entry["x"], entry["y"]))
			var bad: Array = []
			for n: Dictionary in map["npcs"]:
				var p := Vector2i(n["x"], n["y"])
				var near := false
				# NPCs stand still on a tile; you talk from a neighbor (or across a counter).
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(0, 2), Vector2i(0, -2)]:
					if r.has(p + d):
						near = true
				if not near:
					bad.append(n["id"])
			if not bad.is_empty():
				check(false, "seed %d %s: unreachable NPCs %s" % [s, map["id"], bad])
	check(true, "NPC reachability scan finished")


func _flood(map: Dictionary, from: Vector2i) -> Dictionary:
	var seen := {from: true}
	var stack: Array = [from]
	var wrap: String = map.get("wrap", "border")
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d: Vector2i in WorldGen.DIRS:
			var n: Vector2i = c + d
			if wrap != "border":
				n.x = posmod(n.x, int(map["width"]))
				if wrap == "torus":
					n.y = posmod(n.y, int(map["height"]))
			if seen.has(n):
				continue
			var ch := GameData.tile_at(map, n.x, n.y)
			if ch != "" and ContentDB.is_walkable_char(ch):
				seen[n] = true
				stack.append(n)
	return seen


func _test_references() -> void:
	print("Cross references point at real things")
	var gd := GameGenerator.generate(42)
	var ok := true
	for map: Dictionary in gd.data["maps"].values():
		for w: Dictionary in map["warps"]:
			if gd.get_map(w["target_map"]).is_empty() or w["tx"] < 0:
				ok = false
				print("    bad warp ", w)
	check(ok, "all warps lead to existing maps")
	var fams := {}
	for e: Dictionary in gd.data["enemies"]:
		fams[e["family"]] = true
	check(fams.size() >= 10, "enemies cover %d families" % fams.size())
	check(gd.data["quests"].size() >= 2 and gd.data["quests"][0]["type"] == "main", "main quest plus side quests")
	var sage_found := false
	for map: Dictionary in gd.data["maps"].values():
		for n: Dictionary in map["npcs"]:
			if n["id"] == "sage":
				sage_found = true
	check(sage_found, "the sage was placed in a town")


func _test_save_load() -> void:
	print("Save and load round trip")
	var gd := GameGenerator.generate(2024)
	var path := "user://test_roundtrip.json"
	check(gd.save_to(path) == OK, "saved")
	var back := GameData.load_from(path)
	check(back != null and back.to_json() == GameData.from_json(gd.to_json()).to_json(), "loaded copy matches")
	check(back != null and typeof(back.data["maps"]["overworld"]["width"]) == TYPE_INT, "numbers come back as ints")
	DirAccess.remove_absolute(path)


func _test_reroll() -> void:
	print("Re-rolling one section keeps the rest")
	var gd := GameGenerator.generate(7)
	var lore_before := JSON.stringify(gd.data["lore"])
	var world_before: Array = gd.get_map("overworld")["rows"].duplicate()
	var enemies_before := JSON.stringify(gd.data["enemies"])
	GameGenerator.reroll(gd, "enemies", 1111)
	check(JSON.stringify(gd.data["lore"]) == lore_before, "lore unchanged")
	check(gd.get_map("overworld")["rows"] == world_before, "world map unchanged")
	check(JSON.stringify(gd.data["enemies"]) != enemies_before, "enemies changed")
	GameGenerator.reroll(gd, "quests", 2222)
	var sages := 0
	for map: Dictionary in gd.data["maps"].values():
		for n: Dictionary in map["npcs"]:
			if n["id"] == "sage":
				sages += 1
	check(sages == 1, "quest re-roll leaves exactly one sage")


func _test_sprites() -> void:
	print("Enemy sprites")
	var gd := GameGenerator.generate(5)
	var e: Dictionary = gd.data["enemies"][0]
	var a := EnemySpriteGen.make_image(e["sprite"])
	var b := EnemySpriteGen.make_image(e["sprite"])
	check(a.get_data() == b.get_data(), "same sprite data gives same image")
	check(a.get_width() == 32, "32x32")


func _test_big_worlds() -> void:
	print("Big worlds")
	var gd := GameGenerator.generate(31337, {"world_width": 512, "world_height": 512})
	var ow := gd.get_map("overworld")
	check(not ow.has("rows"), "512 world is procedural (no baked rows)")
	var start: Dictionary = gd.data["world"]["start"]
	var reach := _flood(ow, Vector2i(start["x"], start["y"]))
	var missing := 0
	for site: Dictionary in ow["sites"]:
		if not reach.has(Vector2i(site["x"], site["y"])):
			missing += 1
	check(missing == 0 and ow["sites"].size() > 20, "512 world: all %d sites reachable by walking" % ow["sites"].size())
	var back := GameData.from_json(gd.to_json())
	var same := true
	for i in 200:
		var x := (i * 37) % 512
		var y := (i * 91) % 512
		if GameData.tile_at(back.get_map("overworld"), x, y) != GameData.tile_at(ow, x, y):
			same = false
	check(same, "procedural tiles survive save and load")

	var t0 := Time.get_ticks_msec()
	var giant := GameGenerator.generate(99, {"world_width": 4096, "world_height": 4096})
	var ms := Time.get_ticks_msec() - t0
	var gow := giant.get_map("overworld")
	check(ms < 15000, "4096x4096 world generated in %d ms" % ms)
	check(gow["sites"].size() > 200, "giant world has %d sites" % gow["sites"].size())
	var roads_ok := true
	for r: Array in gow["roads"]:
		for p: Vector2i in WorldSampler.road_cells(Vector2i(r[0], r[1]), Vector2i(r[2], r[3])):
			if not ContentDB.is_walkable_char(GameData.tile_at(gow, p.x, p.y)):
				roads_ok = false
	check(roads_ok, "every road tile on the giant world is walkable")
	check(gow["roads"].size() == gow["sites"].size() - 1, "roads join all sites into one network")


func _test_wrapping() -> void:
	print("Edge wrapping")
	for mode in ["globe", "torus", "border"]:
		var gd := GameGenerator.generate(808, {"edges": mode})
		var ow := gd.get_map("overworld")
		var w: int = ow["width"]
		var h: int = ow["height"]
		var x_wraps := GameData.tile_at(ow, -1, 10) == GameData.tile_at(ow, w - 1, 10)
		var y_wraps := GameData.tile_at(ow, 10, -1) == GameData.tile_at(ow, 10, h - 1) and GameData.tile_at(ow, 10, -1) != ""
		match mode:
			"globe": check(x_wraps and GameData.tile_at(ow, 10, -1) == "", "globe: east and west join, north and south are edges")
			"torus": check(x_wraps and y_wraps, "torus: every edge joins")
			"border": check(GameData.tile_at(ow, -1, 10) == "", "border: edges are hard")
		var reach := _flood(ow, Vector2i(gd.data["world"]["start"]["x"], gd.data["world"]["start"]["y"]))
		var all_ok := true
		for site: Dictionary in ow["sites"]:
			all_ok = all_ok and reach.has(Vector2i(site["x"], site["y"]))
		check(all_ok, "%s: all sites reachable" % mode)
	# Terrain is seamless across the wrap: neighbors across the seam match about as often as inside.
	var gd2 := GameGenerator.generate(909, {"world_width": 512, "world_height": 512, "edges": "torus", "rivers": 0, "lakes": 0})
	var ow2 := gd2.get_map("overworld")
	var same_seam := 0
	var same_mid := 0
	for y in 512:
		same_seam += 1 if GameData.tile_at(ow2, 511, y) == GameData.tile_at(ow2, 0, y) else 0
		same_mid += 1 if GameData.tile_at(ow2, 255, y) == GameData.tile_at(ow2, 256, y) else 0
	check(same_seam > same_mid * 0.7, "seam looks continuous (%d vs %d matching neighbors)" % [same_seam, same_mid])


## Flood fill that also follows warps that stay on the overworld (shrines).
func _flood_warps(map: Dictionary, from: Vector2i) -> Dictionary:
	var seen := _flood(map, from)
	var done := {}
	var grew := true
	while grew:
		grew = false
		for wp: Dictionary in map["warps"]:
			var key := Vector2i(wp["x"], wp["y"])
			if wp["target_map"] == map["id"] and seen.has(key) and not done.has(key):
				done[key] = true
				var t := Vector2i(wp["tx"], wp["ty"])
				if not seen.has(t):
					seen.merge(_flood(map, t))
					grew = true
	return seen


func _test_continents() -> void:
	print("Continents")
	var gd := GameGenerator.generate(2468, {"world_width": 512, "world_height": 512, "shape": "continents", "continents": 4})
	var ow := gd.get_map("overworld")
	var shrines: Array = ow["sites"].filter(func(s: Dictionary) -> bool: return s["kind"] == "shrine")
	check(shrines.size() >= 2, "%d warp shrines link the continents" % shrines.size())
	var start: Dictionary = gd.data["world"]["start"]
	var plain := _flood(ow, Vector2i(start["x"], start["y"]))
	var full := _flood_warps(ow, Vector2i(start["x"], start["y"]))
	var walk_only := 0
	var with_warps := 0
	for s: Dictionary in ow["sites"]:
		walk_only += 1 if plain.has(Vector2i(s["x"], s["y"])) else 0
		with_warps += 1 if full.has(Vector2i(s["x"], s["y"])) else 0
	check(walk_only < ow["sites"].size(), "the sea really separates continents (%d of %d sites on foot)" % [walk_only, ow["sites"].size()])
	check(with_warps == ow["sites"].size(), "every site reachable using the shrines")


func _test_regions() -> void:
	print("Regions and danger ranks")
	var gd := GameGenerator.generate(1357, {"world_width": 1024, "world_height": 1024, "regions": 12, "start_difficulty": 3, "max_difficulty": 40})
	var ow := gd.get_map("overworld")
	check(ow["regions"].size() == 12, "12 named regions")
	var names := {}
	var ok := true
	for r: Dictionary in ow["regions"]:
		names[r["name"]] = true
		ok = ok and int(r["difficulty"]) >= 3 and int(r["difficulty"]) <= 40
	check(names.size() == 12 and ok, "unique names, ranks within 3-40")
	var start: Dictionary = gd.data["world"]["start"]
	check(EncounterGen.rank_at(ow, start["x"], start["y"]) == 3, "start region has the start rank")
	var hard := 0
	for r: Dictionary in ow["regions"]:
		if int(r["difficulty"]) >= 30:
			hard += 1
	check(hard >= 1, "some regions are dangerous")


func _region_cells(map: Dictionary, i: int) -> Dictionary:
	var s := WorldSampler.for_map(map)
	var out := {}
	var r: Dictionary = map["regions"][i]
	var rad := 141
	for dy in range(-rad, rad, 3):
		for dx in range(-rad, rad, 3):
			var c := s.wrap_cell(Vector2i(int(r["x"]) + dx, int(r["y"]) + dy))
			if s.inside(c) and s.region_at(c.x, c.y) == i:
				out[Vector2i(dx, dy)] = s.natural(c.x, c.y)
	return out


func _find_region(map: Dictionary, nm: String) -> int:
	for i in map["regions"].size():
		if map["regions"][i]["name"] == nm:
			return i
	return -1


func _same_land(a: Dictionary, map: Dictionary, i: int) -> float:
	var b := _region_cells(map, i)
	var same := 0
	for k: Vector2i in a:
		same += 1 if b.get(k, "") == a[k] else 0
	return float(same) / maxf(1.0, a.size())


func _test_kept_regions() -> void:
	print("Lock a region and reroll the rest")
	var gd := GameGenerator.generate(4242, {"world_width": 512, "world_height": 512})
	var ow := gd.get_map("overworld")
	var i := 1
	var nm: String = ow["regions"][i]["name"]
	var before := _region_cells(ow, i)
	ow["regions"][i]["locked"] = true
	GameData.set_tile(ow, int(ow["regions"][i]["x"]), int(ow["regions"][i]["y"]), "T") # a hand edit inside it
	before[Vector2i.ZERO] = "T"
	var gd2 := WorldBuilder.rebuild(gd, 999)
	var ow2 := gd2.get_map("overworld")
	var j := _find_region(ow2, nm)
	check(j >= 0 and ow2["regions"][j]["locked"] and ow2["regions"][j]["x"] == ow["regions"][i]["x"], "kept region is in the new world at the same spot")
	check(before.size() > 50 and _same_land(before, ow2, j) == 1.0, "its %d sampled tiles are identical (hand edit included)" % before.size())
	check(gd2.title() != gd.title() or gd2.data["lore"]["summary"] != gd.data["lore"]["summary"], "the rest of the world is new")
	var start: Dictionary = gd2.data["world"]["start"]
	var reach := _flood(ow2, Vector2i(start["x"], start["y"]))
	var all_ok := true
	for site: Dictionary in ow2["sites"]:
		all_ok = all_ok and reach.has(Vector2i(site["x"], site["y"]))
	check(all_ok, "all sites still reachable")
	var back := GameData.from_json(gd2.to_json())
	check(_same_land(before, back.get_map("overworld"), j) == 1.0, "kept region survives save and load")

	# Move it somewhere new on another reroll.
	ow2["regions"][j]["keep_at"] = "move"
	var gd3 := WorldBuilder.rebuild(gd2, 31415)
	var ow3 := gd3.get_map("overworld")
	var k := _find_region(ow3, nm)
	var moved: bool = k >= 0 and (ow3["regions"][k]["x"] != ow["regions"][i]["x"] or ow3["regions"][k]["y"] != ow["regions"][i]["y"])
	check(moved and _same_land(before, ow3, k) == 1.0, "moved region keeps its land at a new spot")

	# Library: save it, then drop it into a bigger, different world.
	var path := AssetLibrary.save_region(RegionStamp.make(ow3, k))
	check(path != "" and AssetLibrary.list().any(func(e: Dictionary) -> bool: return e["path"] == path), "saved to the region library")
	var other := GameGenerator.generate(5, {"world_width": 1024, "world_height": 1024, "edges": "border"})
	var gd4 := WorldBuilder.add_kept_region(other, AssetLibrary.load_asset(path), "move")
	var ow4 := gd4.get_map("overworld")
	var m := _find_region(ow4, nm)
	check(m >= 0 and _same_land(before, ow4, m) == 1.0, "library region placed into another world intact")
	AssetLibrary.delete(path)


func _test_huge_world() -> void:
	print("Huge worlds are generated on the fly")
	var t0 := Time.get_ticks_msec()
	var gd := GameGenerator.generate(64, {"world_width": 128000, "world_height": 128000})
	var ms := Time.get_ticks_msec() - t0
	var ow := gd.get_map("overworld")
	check(ms < 20000, "128000x128000 world generated in %d ms" % ms)
	var json_kb := gd.to_json().length() / 1024
	check(json_kb < 8000, "and saves in %d KB" % json_kb)
	var start: Dictionary = gd.data["world"]["start"]
	var t1 := Time.get_ticks_msec()
	for y in 32:
		for x in 32:
			GameData.tile_at(ow, start["x"] + x, start["y"] + y)
	check(Time.get_ticks_msec() - t1 < 1500, "a 32x32 chunk near the start draws in %d ms" % (Time.get_ticks_msec() - t1))
	var first_road: Array = ow["roads"][0]
	var ok := true
	for p: Vector2i in WorldSampler.road_cells(Vector2i(first_road[0], first_road[1]), Vector2i(first_road[2], first_road[3])):
		ok = ok and ContentDB.is_walkable_char(GameData.tile_at(ow, p.x, p.y))
	check(ok, "a %d-tile road across it is walkable" % WorldSampler.road_cells(Vector2i(first_road[0], first_road[1]), Vector2i(first_road[2], first_road[3])).size())


func _test_terrain_variety() -> void:
	print("Terrain types and volatility")
	var natural: Array = ContentDB.tiles()["tiles"].filter(func(t: Dictionary) -> bool: return t.has("family"))
	check(natural.size() >= 50, "%d terrain types" % natural.size())
	check(natural.all(func(t: Dictionary) -> bool: return t["variants"].size() == 8), "each has 8 looks")
	var seen := {}
	for seed_n in [1, 2, 3]:
		var gd := GameGenerator.generate(seed_n, {"world_width": 2048, "world_height": 2048})
		var ow := gd.get_map("overworld")
		for y in range(0, 2048, 8):
			for x in range(0, 2048, 8):
				seen[GameData.tile_at(ow, x, y)] = true
	var used: int = natural.filter(func(t: Dictionary) -> bool: return seen.has(t["char"])).size()
	check(used >= 40, "%d of them appear in three 2048 worlds" % used)
	# Walk 3000 tiles across a 64000 world: higher volatility = more changes of terrain.
	var changes := {}
	for vol in [10, 90]:
		var gd := GameGenerator.generate(77, {"world_width": 64000, "world_height": 64000, "volatility": vol})
		var ow := gd.get_map("overworld")
		var st: Dictionary = gd.data["world"]["start"]
		var last := ""
		var n := 0
		var kinds := {}
		for i in 3000:
			var c := GameData.tile_at(ow, int(st["x"]) + i, int(st["y"]))
			if c != last:
				n += 1
			last = c
			kinds[c] = true
		changes[vol] = [n, kinds.size()]
	check(changes[90][0] > changes[10][0] * 2, "volatility 90 changes terrain more often than 10 (%d vs %d changes)" % [changes[90][0], changes[10][0]])
	check(changes[90][1] >= 10, "a 3000-tile walk at volatility 90 crosses %d kinds of terrain" % changes[90][1])


func _test_number_picker() -> void:
	print("Number picker")
	var p := NumberPicker.new("Width", 64, 128000, 1024)
	var depth := 0
	while p._cells.any(func(c: Dictionary) -> bool: return c["from"] != c["to"] and c["from"] >= 0) and depth < 8:
		var cell := 1 if p._levels.size() > 1 else 0
		p._choose(cell + 3)
		depth += 1
	check(depth <= 4 and p._cells.size() <= 61, "any of 128000 numbers is %d clicks away" % (depth + 1))
	var got := [-1]
	p.picked.connect(func(v: int) -> void: got[0] = v)
	p._edit.text = "99999999"
	p._submit_typed()
	check(got[0] == 128000, "typed numbers are kept within range")
	p.free()


func _battle_world(s: int) -> GameData:
	var gd := GameGenerator.generate(s)
	PartyState.ensure(gd)
	return gd


func _fight(gd: GameData, group: Array, seed_v: int, boss := false, cmd := {"act": "attack", "target": 0}) -> BattleEngine:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var eng := BattleEngine.new(gd, group, rng, boss)
	for r in 80:
		if eng.outcome != "":
			break
		var cmds: Array = []
		for h: Dictionary in eng.heroes:
			cmds.append(cmd.duplicate())
		eng.run_round(cmds)
	return eng


func _test_battles() -> void:
	print("Battles: turns, rewards, magic, items, running, death penalty")
	var gd := _battle_world(4242)
	var weak: Dictionary = gd.data["enemies"][0]
	var log_a := JSON.stringify(_fight(_battle_world(4242), [weak, weak], 9).heroes)
	var log_b := JSON.stringify(_fight(_battle_world(4242), [weak, weak], 9).heroes)
	check(log_a == log_b, "same seed, same battle")

	var eng := _fight(gd, [weak, weak], 3)
	check(eng.outcome in ["win", "lose"], "a fight against two %ss ends (%s, %d rounds)" % [weak["name"], eng.outcome, eng.round_no])

	# Strong party: always wins, gets the rewards, and levels up.
	gd = _battle_world(4242)
	for c: Dictionary in gd.data["characters"]:
		if c.has("stats"):
			c["stats"]["atk"] = 500
			c["stats"]["agi"] = 500
	var gold0 := int(gd.data["party"]["gold"])
	var big := weak.duplicate(true)
	big["xp"] = 400
	eng = _fight(gd, [big, big, big], 5)
	check(eng.outcome == "win", "strong party wins")
	var r := eng.claim_rewards()
	check(int(gd.data["party"]["gold"]) == gold0 + int(r["gold"]) and int(r["gold"]) > 0, "gold added (%d)" % r["gold"])
	check(int(gd.get_character("hero")["level"]) > 1, "hero leveled up to %d" % gd.get_character("hero")["level"])
	check(int(gd.data["party"]["members"][0]["xp"]) == int(r["xp"]), "XP recorded")

	# XP rate 0 gives no XP.
	gd = _battle_world(4242)
	gd.data["battle_rules"] = {"xp_rate": 0}
	for c: Dictionary in gd.data["characters"]:
		if c.has("stats"):
			c["stats"]["atk"] = 500
	eng = _fight(gd, [weak], 5)
	check(eng.claim_rewards()["xp"] == 0, "XP gain 0% gives no XP")

	# Magic and items.
	gd = _battle_world(4242)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	eng = BattleEngine.new(gd, [weak], rng)
	var hero: Dictionary = eng.heroes[0]
	hero["hp"] = 1
	hero["spells"] = ["Heal"]
	hero["mp"] = 10
	var mp0 := int(hero["mp"])
	eng.foes[0]["atk"] = 0
	eng.run_round([{"act": "spell", "spell": "Heal", "target": 0}, {}, {}, {}])
	check(int(hero["hp"]) > 1 and int(hero["mp"]) == mp0 - 3, "Heal restores HP and costs 3 MP")
	var fallen: Dictionary = eng.heroes[1]
	fallen["hp"] = 0
	var plumes := 1
	PartyState.add_item(gd, "ashen_plume", plumes)
	eng.run_round([{"act": "item", "item": "ashen_plume", "target": 1}, {}, {}, {}])
	check(int(fallen["hp"]) > 0 and not gd.data["party"]["inventory"].has("ashen_plume"), "Ashen Plume revives and is used up")
	var leaves := int(gd.data["party"]["inventory"].get("bitterleaf", 0))
	eng.run_round([{"act": "item", "item": "bitterleaf", "target": 0}, {}, {}, {}])
	check(int(gd.data["party"]["inventory"].get("bitterleaf", 0)) == leaves - 1, "Bitterleaf is used up")

	# Running: easy with 100%, never from a boss.
	var fled := 0
	for i in 10:
		gd = _battle_world(4242)
		gd.data["battle_rules"] = {"run_chance": 100}
		if _fight(gd, [weak], 100 + i, false, {"act": "run"}).outcome == "fled":
			fled += 1
	check(fled >= 7, "Run at 100%% works most of the time (%d/10)" % fled)
	gd = _battle_world(4242)
	gd.data["battle_rules"] = {"run_chance": 100}
	eng = _fight(gd, [gd.data["enemies"].back()], 7, true, {"act": "run"})
	check(eng.outcome != "fled", "can't run from a boss (%s)" % eng.outcome)
	check(int(eng.foes[0]["max_hp"]) > int(gd.data["enemies"].back()["stats"]["hp"]), "bosses are tougher than the same monster")

	# Losing: default rules take half the gold and restore the party.
	gd = _battle_world(4242)
	gd.data["party"]["gold"] = 101
	var strong: Dictionary = gd.data["enemies"].back()
	eng = _fight(gd, [strong, strong, strong], 11, false, {"act": "defend"})
	check(eng.outcome == "lose", "a weak party loses to three %ss" % strong["name"])
	eng.write_back()
	var lines := PartyState.apply_death_penalty(gd, BattleRules.of(gd), rng)
	check(int(gd.data["party"]["gold"]) == 51, "default death penalty: half the gold (101 -> 51)")
	var m0: Dictionary = gd.data["party"]["members"][0]
	check(int(m0["hp"]) == int(gd.get_character("hero")["stats"]["hp"]), "party restored after waking")
	gd.data["party"]["gold"] = 100
	gd.data["party"]["inventory"] = {"bitterleaf": 10}
	PartyState.apply_death_penalty(gd, {"death_gold": 0, "death_items": 100, "death_xp": 0}, rng)
	check(int(gd.data["party"]["gold"]) == 100 and gd.data["party"]["inventory"].is_empty(), "custom penalty: keep gold, lose all items")
	check(not lines.is_empty(), "penalty explains what was lost")

	# Encounter groups respect Max foes.
	gd = _battle_world(4242)
	var ow := gd.get_map("overworld")
	var grng := RandomNumberGenerator.new()
	var biggest := 0
	var start: Dictionary = gd.data["world"]["start"]
	for i in 200:
		var g := EncounterGen.pick_group(gd, ow, int(start["x"]), int(start["y"]), grng, 3)
		biggest = maxi(biggest, g.size())
	check(biggest >= 2 and biggest <= 3, "groups of up to Max foes (largest %d of 3)" % biggest)


func _test_battle_views() -> void:
	print("Battle views follow the builder's shares")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var counts := {"first_person": 0, "side": 0, "back": 0}
	var rules := BattleRules.defaults()
	for i in 2000:
		counts[BattleViews.pick(rules, rng)] += 1
	check(absi(counts["first_person"] - 1000) < 120 and absi(counts["side"] - 600) < 100 and absi(counts["back"] - 400) < 100,
		"50/30/20 shares: %s" % str(counts))
	rules["view_back"] = 0
	var any_back := false
	for i in 500:
		any_back = any_back or BattleViews.pick(rules, rng) == "back"
	check(not any_back, "a view at 0% never shows up")
	check(BattleViews.pick({"view_first_person": 0, "view_side": 0, "view_back": 0}, rng) == "first_person", "all at 0 falls back to first person")
	var rot: Array = []
	for i in 4:
		rot.append(BattleViews.pick({"view_first_person": 10, "view_side": 0, "view_back": 90, "view_order": "rotate"}, rng, i))
	check(rot == ["first_person", "back", "first_person", "back"], "rotate takes turns, skipping 0%%: %s" % str(rot))
	for v: Dictionary in BattleViews.VIEWS:
		var view := BattleViews.make(v["id"])
		check(view is BattleView and v["rule"] in BattleRules.defaults(), "view %s exists with a share setting" % v["id"])
		view.free()
