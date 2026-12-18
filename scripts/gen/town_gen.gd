class_name TownGen
extends RefCounted
## Builds a sub map for every town and the castle listed on the overworld:
## tree border with a gate, paths, buildings with walls/floors/doors, shops
## with counters, decorations, and NPCs with dialog.

const W := 26
const H := 20

const SHOPS := [
	{"kind": "inn", "label": "Inn", "line": "Welcome, traveler! A bed for the night is %d gold."},
	{"kind": "items", "label": "Item Shop", "line": "Herbs, antidotes, wings of return. What'll it be?"},
	{"kind": "weapons", "label": "Smithy", "line": "Swords and shields, forged right here in %s."},
	{"kind": "church", "label": "Chapel", "line": "May %s watch over you, child."},
]


static func generate(gd: GameData, rng: RandomNumberGenerator, _opts: Dictionary) -> void:
	var ow: Dictionary = gd.get_map("overworld")
	var names := NameGen.new(rng)
	for site: Dictionary in ow["sites"]:
		if site["kind"] == "town" or site["kind"] == "castle":
			var map := build(rng, names, gd, site)
			gd.data["maps"][map["id"]] = map
			_link_warp(ow, site, map)


## Points the overworld warp at this map's entry tile.
static func _link_warp(ow: Dictionary, site: Dictionary, map: Dictionary) -> void:
	for wp: Dictionary in ow["warps"]:
		if wp["target_map"] == site["map"]:
			wp["tx"] = map["entry"]["x"]
			wp["ty"] = map["entry"]["y"]


static func build(rng: RandomNumberGenerator, names: NameGen, gd: GameData, site: Dictionary) -> Dictionary:
	var is_castle: bool = site["kind"] == "castle"
	var c := func(id: String) -> String: return ContentDB.char_of(id)
	var grid: Array = []
	for y in H:
		var row: Array = []
		for x in W:
			row.append(c.call("grass"))
		grid.append(row)

	# Border of trees (castle: stone walls) with a 3 wide gate at the bottom.
	var border: String = c.call("wall") if is_castle else c.call("tree")
	var gate_x := W / 2
	for x in W:
		grid[0][x] = border
		grid[H - 1][x] = border
	for y in H:
		grid[y][0] = border
		grid[y][W - 1] = border
	for x in range(gate_x - 1, gate_x + 2):
		grid[H - 1][x] = c.call("path")

	# Main paths: gate up to the middle row, and a cross street.
	var mid_y := H / 2
	for y in range(mid_y, H - 1):
		grid[y][gate_x] = c.call("path")
	for x in range(2, W - 2):
		grid[mid_y][x] = c.call("path")

	var npcs: Array = []
	var buildings: Array = []
	var shops: Array = SeedUtil.shuffle(rng, SHOPS)
	var lore: Dictionary = gd.data["lore"]
	var deity: String = lore["deities"][0]["name"] if not lore.get("deities", []).is_empty() else "the light"

	if is_castle:
		# Throne hall spanning the top half.
		var rect := Rect2i(4, 2, W - 8, mid_y - 3)
		_stamp_building(grid, rect, true)
		buildings.append(rect)
		var king: Dictionary = gd.get_character("king")
		npcs.append(_npc("king", king.get("name", "The King"), Vector2i(W / 2, 3), 5, "king", [
			"Welcome, %s. I have waited for you." % gd.get_character("hero").get("name", "hero"),
			lore.get("summary", ""),
		], false))
		npcs.append(_npc("guard_l", "Guard", Vector2i(W / 2 - 2, rect.end.y - 2), 2, "guard", ["The king is just ahead."], false))
		npcs.append(_npc("guard_r", "Guard", Vector2i(W / 2 + 2, rect.end.y - 2), 2, "guard", ["Stay sharp out there."], false))
		shops = shops.slice(0, 2)
	else:
		shops = shops.slice(0, rng.randi_range(2, 4))

	# Shops and houses in the free space above and below the cross street.
	var plans: Array = shops.duplicate()
	for i in rng.randi_range(1, 2):
		plans.append({"kind": "house", "label": "House"})
	for plan: Dictionary in plans:
		var rect := _find_spot(rng, buildings, mid_y, 4 if plan["kind"] == "house" else 5)
		if rect.size == Vector2i.ZERO:
			continue
		var door := _stamp_building(grid, rect, false, mid_y)
		buildings.append(rect)
		if plan["kind"] == "house":
			var inside := Vector2i(rect.position.x + 1 + rng.randi_range(0, rect.size.x - 3), rect.position.y + 1)
			npcs.append(_npc("npc_%d" % npcs.size(), names.person(), inside, rng.randi_range(1, 7), "villager", [_rumor(rng, gd, site)], true))
			continue
		# Shop: a counter across the middle row, the keeper on the far side
		# from the door. You talk to them across the counter.
		var counter_y := rect.position.y + 2
		var keeper_y := rect.position.y + 1 if door.y > rect.position.y else rect.position.y + 3
		for x in range(rect.position.x + 1, rect.end.x - 1):
			grid[counter_y][x] = c.call("counter")
		var line: String = plan["line"]
		if "%d" in line:
			line = line % (rng.randi_range(2, 12) * 2)
		elif "%s" in line:
			line = line % (deity if plan["kind"] == "church" else site["name"])
		var kx := clampi(door.x, rect.position.x + 1, rect.end.x - 2)
		npcs.append(_npc("shop_%s" % plan["kind"], plan["label"], Vector2i(kx, keeper_y), 4 if plan["kind"] != "church" else 3, "shop:" + plan["kind"], [line], false))

	_decorate(rng, grid, gate_x)

	# Wandering villagers on open ground.
	var open: Array = _open_tiles(grid)
	for i in rng.randi_range(3, 5):
		if open.is_empty():
			break
		var p: Vector2i = open.pop_at(rng.randi_range(0, open.size() - 1))
		npcs.append(_npc("npc_%d" % npcs.size(), names.person(), p, rng.randi_range(1, 7), "villager", [_rumor(rng, gd, site)], true))

	var rows: Array = []
	for y in H:
		rows.append("".join(grid[y]))
	return {
		"id": site["map"],
		"name": site["name"],
		"type": site["kind"],
		"width": W,
		"height": H,
		"rows": rows,
		"warps": [],
		"npcs": npcs,
		"entry": {"x": gate_x, "y": H - 2},
		"exit": {"map": "overworld", "x": site["x"], "y": site["y"]},
	}


static func _npc(id: String, name: String, p: Vector2i, sprite: int, role: String, dialog: Array, wander: bool) -> Dictionary:
	return {"id": id, "name": name, "x": p.x, "y": p.y, "sprite": sprite, "role": role, "dialog": dialog, "wander": wander, "quest": ""}


## Finds a free rectangle for a building above or below the cross street.
static func _find_spot(rng: RandomNumberGenerator, taken: Array, mid_y: int, bh: int) -> Rect2i:
	for _try in 60:
		var bw := rng.randi_range(5, 8)
		var above := rng.randf() < 0.5
		var y := (mid_y - 1 - bh) if above else (mid_y + 2)
		if y < 2 or y + bh > H - 2:
			continue
		var x := rng.randi_range(2, W - 2 - bw)
		var r := Rect2i(x, y, bw, bh)
		var grown := r.grow(1)
		var ok := true
		for t: Rect2i in taken:
			if grown.intersects(t):
				ok = false
				break
		# Keep the gate road clear.
		if ok and r.position.x <= W / 2 and r.end.x > W / 2 and not above:
			ok = false
		if ok:
			return r
	return Rect2i()


## Draws walls, floor and a door. Returns the door position.
static func _stamp_building(grid: Array, r: Rect2i, castle: bool, mid_y: int = -1) -> Vector2i:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var edge := x == r.position.x or x == r.end.x - 1 or y == r.position.y or y == r.end.y - 1
			grid[y][x] = ContentDB.char_of("wall") if edge else ContentDB.char_of("floor")
	var door_x := r.position.x + r.size.x / 2
	# Door faces the street: bottom wall if the building is above it.
	var door_y := r.end.y - 1 if (castle or r.position.y < mid_y) else r.position.y
	grid[door_y][door_x] = ContentDB.char_of("door")
	# Connect the door to the street with a short path.
	var step := 1 if door_y == r.end.y - 1 else -1
	var y := door_y + step
	while y > 0 and y < H - 1 and grid[y][door_x] == ContentDB.char_of("grass"):
		grid[y][door_x] = ContentDB.char_of("path")
		y += step
	return Vector2i(door_x, door_y)


static func _decorate(rng: RandomNumberGenerator, grid: Array, gate_x: int) -> void:
	var gate := Vector2i(gate_x, H - 2)
	var reachable := _reach_count(grid, gate)
	for y in range(1, H - 1):
		for x in range(1, W - 1):
			if grid[y][x] != ContentDB.char_of("grass"):
				continue
			var roll := rng.randf()
			if roll < 0.06:
				grid[y][x] = ContentDB.char_of("flowers")
			elif roll < 0.11 and absi(x - gate_x) > 2:
				# Only keep a tree if it doesn't cut off any part of town.
				grid[y][x] = ContentDB.char_of("tree")
				var now := _reach_count(grid, gate)
				if now < reachable - 1:
					grid[y][x] = ContentDB.char_of("grass")
				else:
					reachable = now


static func _reach_count(grid: Array, from: Vector2i) -> int:
	var seen := {from: true}
	var stack: Array = [from]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d: Vector2i in WorldGen.DIRS:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H or seen.has(n):
				continue
			if ContentDB.is_walkable_char(grid[n.y][n.x]):
				seen[n] = true
				stack.append(n)
	return seen.size()


static func _open_tiles(grid: Array) -> Array:
	var out: Array = []
	for y in range(1, H - 1):
		for x in range(1, W - 1):
			var ch: String = grid[y][x]
			if ch == ContentDB.char_of("grass") or ch == ContentDB.char_of("path"):
				out.append(Vector2i(x, y))
	return out


## A line of town gossip built from the lore, the map and the bestiary.
static func _rumor(rng: RandomNumberGenerator, gd: GameData, site: Dictionary) -> String:
	var lore: Dictionary = gd.data["lore"]
	var ow: Dictionary = gd.get_map("overworld")
	var other: Dictionary = SeedUtil.pick(rng, ow["sites"])
	var dir := _direction(Vector2i(site["x"], site["y"]), Vector2i(other["x"], other["y"]))
	var enemy: Dictionary = SeedUtil.pick(rng, gd.data["enemies"]) if not gd.data["enemies"].is_empty() else {"name": "monsters"}
	var options: Array = [
		"%s lies to the %s." % [other["name"], dir] if other["name"] != site["name"] else "Welcome to %s!" % site["name"],
		"Watch out for the %s on the roads." % enemy["name"],
		"They say %s, %s, is gathering an army." % [lore["villain"]["name"], lore["villain"]["title"]],
		"My grandmother told me: %s" % lore.get("prophecy", ""),
		"Have you heard of the %s? Some say it was never lost." % lore.get("artifact", "relic"),
	]
	if not lore.get("factions", []).is_empty():
		var f: Dictionary = SeedUtil.pick(rng, lore["factions"])
		options.append("The %s is led by %s these days." % [f["name"], f["leader"]])
	return SeedUtil.pick(rng, options)


static func _direction(from: Vector2i, to: Vector2i) -> String:
	var d := to - from
	var ns := "north" if d.y < 0 else "south"
	var ew := "west" if d.x < 0 else "east"
	if absi(d.x) > absi(d.y) * 2:
		return ew
	if absi(d.y) > absi(d.x) * 2:
		return ns
	return ns + ew
