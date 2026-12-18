class_name DungeonGen
extends RefCounted
## Builds a cave sub map for every cave on the overworld using a seeded
## "drunkard's walk". Stairs lead back out; the far end holds a guardian
## that quests can point at.

const W := 36
const H := 28


static func generate(gd: GameData, rng: RandomNumberGenerator, _opts: Dictionary) -> void:
	var ow: Dictionary = gd.get_map("overworld")
	var depth := 0
	for site: Dictionary in ow["sites"]:
		if site["kind"] != "cave":
			continue
		depth += 1
		var map := build(rng, gd, site, depth)
		gd.data["maps"][map["id"]] = map
		for wp: Dictionary in ow["warps"]:
			if wp["target_map"] == site["map"]:
				wp["tx"] = map["entry"]["x"]
				wp["ty"] = map["entry"]["y"]


static func build(rng: RandomNumberGenerator, gd: GameData, site: Dictionary, depth: int) -> Dictionary:
	var wall := ContentDB.char_of("cave_wall")
	var floor_c := ContentDB.char_of("cave_floor")
	var grid: Array = []
	for y in H:
		var row: Array = []
		for x in W:
			row.append(wall)
		grid.append(row)

	var start := Vector2i(rng.randi_range(4, W - 5), H - 3)
	var p := start
	var target := int(W * H * 0.38)
	var carved := 0
	var guard := 0
	while carved < target and guard < 100000:
		guard += 1
		if grid[p.y][p.x] == wall:
			grid[p.y][p.x] = floor_c
			carved += 1
		var d: Vector2i = SeedUtil.pick(rng, WorldGen.DIRS)
		if rng.randf() < 0.15:
			d = Vector2i(0, -1) # drift upward so caves feel like they go somewhere
		p = Vector2i(clampi(p.x + d.x, 1, W - 2), clampi(p.y + d.y, 1, H - 2))
	grid[start.y][start.x] = ContentDB.char_of("stairs_up")

	# The farthest reachable floor tile from the stairs holds the guardian.
	var far := _farthest(grid, start)
	var boss_pool: Array = gd.data["enemies"].filter(func(e: Dictionary) -> bool: return e["tier"] >= mini(depth + 1, EnemyGen.TIERS - 1))
	if boss_pool.is_empty():
		boss_pool = gd.data["enemies"]
	var boss: Dictionary = SeedUtil.pick(rng, boss_pool) if not boss_pool.is_empty() else {"id": "", "name": "Guardian"}

	var rows: Array = []
	for y in H:
		rows.append("".join(grid[y]))
	return {
		"id": site["map"],
		"name": site["name"],
		"type": "dungeon",
		"depth": depth,
		"width": W,
		"height": H,
		"rows": rows,
		"warps": [{"x": start.x, "y": start.y, "target_map": "overworld", "tx": site["x"], "ty": site["y"]}],
		"npcs": [{
			"id": "guardian", "name": boss["name"], "x": far.x, "y": far.y, "sprite": 7, "role": "boss",
			"enemy": boss["id"], "wander": false, "quest": "",
			"dialog": ["The %s guards this place. It attacks!" % boss["name"], "(Battles arrive in the next step of the build.)"],
		}],
		"entry": {"x": start.x, "y": start.y},
		"exit": null,
		"encounters": [],
	}


static func _farthest(grid: Array, from: Vector2i) -> Vector2i:
	var dist := {from: 0}
	var queue: Array = [from]
	var best := from
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		if dist[c] > dist[best]:
			best = c
		for d: Vector2i in WorldGen.DIRS:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H or dist.has(n):
				continue
			if ContentDB.is_walkable_char(grid[n.y][n.x]):
				dist[n] = dist[c] + 1
				queue.append(n)
	return best
