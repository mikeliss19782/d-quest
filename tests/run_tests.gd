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
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d: Vector2i in WorldGen.DIRS:
			var n: Vector2i = c + d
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
