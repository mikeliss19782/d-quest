class_name WorldGen
extends RefCounted
## Generates the overworld: terrain from seeded noise, then a castle, towns
## and caves placed on the biggest landmass so every site can be walked to.
## Each site becomes a warp to a sub map (built later by TownGen / DungeonGen).

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func generate(gd: GameData, rng: RandomNumberGenerator, opts: Dictionary) -> void:
	var w: int = opts.get("world_width", 128)
	var h: int = opts.get("world_height", 128)
	var town_count: int = opts.get("towns", 5)
	var cave_count: int = opts.get("caves", 3)

	var grid := _terrain(rng, w, h)
	var land := _largest_region(grid, w, h)
	if land.size() < 200:
		# Rare: a map that is nearly all sea. Carve an island so the game is playable.
		_force_island(grid, w, h)
		land = _largest_region(grid, w, h)

	var sites: Array = []
	var center := Vector2(w / 2.0, h / 2.0)
	# Castle: the land tile closest to the middle of the map.
	var castle_pos: Vector2i = land[0]
	for p: Vector2i in land:
		if Vector2(p).distance_to(center) < Vector2(castle_pos).distance_to(center):
			castle_pos = p
	sites.append({"kind": "castle", "pos": castle_pos})

	var lore_names: Array = gd.data["lore"].get("named_places", [])
	var names := NameGen.new(rng)
	for n: String in lore_names:
		names.reserve(n)
	var taken: Array = [castle_pos]
	for i in town_count:
		var p := _far_spot(rng, land, taken, 14)
		if p.x < 0:
			break
		taken.append(p)
		sites.append({"kind": "town", "pos": p, "name": lore_names[i] if i < lore_names.size() else names.place()})
	for i in cave_count:
		var p := _far_spot(rng, land, taken, 10, grid, w)
		if p.x < 0:
			break
		taken.append(p)
		sites.append({"kind": "cave", "pos": p, "name": "%s %s" % [names.place(), SeedUtil.pick(rng, ["Cave", "Grotto", "Depths", "Hollow", "Mine"])]})

	# Stamp site tiles and record warps.
	var warps: Array = []
	var site_list: Array = []
	var capital: String = gd.data["lore"].get("capital", "Castle")
	var idx := 0
	for s: Dictionary in sites:
		var p: Vector2i = s["pos"]
		var map_id := "%s_%d" % [s["kind"], idx]
		var tile_id: String = {"castle": "castle", "town": "town", "cave": "cave"}[s["kind"]]
		grid[p.y][p.x] = ContentDB.char_of(tile_id)
		var nm: String = ("Castle " + capital) if s["kind"] == "castle" else s["name"]
		site_list.append({"map": map_id, "kind": s["kind"], "name": nm, "x": p.x, "y": p.y})
		warps.append({"x": p.x, "y": p.y, "target_map": map_id, "tx": -1, "ty": -1})
		idx += 1

	var rows: Array = []
	for y in h:
		rows.append("".join(grid[y]))

	# Start just below the castle on a walkable tile.
	var start := castle_pos
	for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var q: Vector2i = castle_pos + d
		if q in land:
			start = q
			break

	gd.data["maps"]["overworld"] = {
		"id": "overworld",
		"name": gd.data["lore"].get("world_name", "The World"),
		"type": "overworld",
		"width": w,
		"height": h,
		"rows": rows,
		"warps": warps,
		"npcs": [],
		"exit": null,
		"sites": site_list,
		"encounter_zones": [],
	}
	gd.data["world"]["start"] = {"map": "overworld", "x": start.x, "y": start.y}


static func _terrain(rng: RandomNumberGenerator, w: int, h: int) -> Array:
	var elev := FastNoiseLite.new()
	elev.seed = rng.randi()
	elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	elev.frequency = 0.022
	elev.fractal_octaves = 4
	var moist := FastNoiseLite.new()
	moist.seed = rng.randi()
	moist.frequency = 0.03
	var e_map := PackedFloat32Array()
	var m_map := PackedFloat32Array()
	e_map.resize(w * h)
	m_map.resize(w * h)
	for y in h:
		for x in w:
			# Edge falloff keeps the map surrounded by ocean.
			var nx := (x / float(w)) * 2.0 - 1.0
			var ny := (y / float(h)) * 2.0 - 1.0
			var edge := maxf(absf(nx), absf(ny))
			var e := (elev.get_noise_2d(x, y) + 1.0) * 0.5 - pow(edge, 3.0) * 0.5
			e_map[y * w + x] = e
			m_map[y * w + x] = (moist.get_noise_2d(x, y) + 1.0) * 0.5
	# Thresholds by share of the map, so every world gets a similar mix of
	# sea, coast, plains, hills and mountains whatever the noise did.
	var sorted_e := e_map.duplicate()
	sorted_e.sort()
	var sorted_m := m_map.duplicate()
	sorted_m.sort()
	var n := sorted_e.size()
	var t := {
		"deep": sorted_e[int(n * 0.36)], "water": sorted_e[int(n * 0.44)], "sand": sorted_e[int(n * 0.47)],
		"hills": sorted_e[int(n * 0.86)], "mountain": sorted_e[int(n * 0.93)],
		"dry": sorted_m[int(n * 0.18)], "wet": sorted_m[int(n * 0.62)], "swamp": sorted_m[int(n * 0.85)],
	}
	var grid: Array = []
	for y in h:
		var row: Array = []
		var cold := 1.0 - y / float(h) # north is colder
		for x in w:
			row.append(_biome(e_map[y * w + x], m_map[y * w + x], cold, t))
		grid.append(row)
	return grid


static func _biome(e: float, m: float, cold: float, t: Dictionary) -> String:
	if e < t["deep"]:
		return ContentDB.char_of("deep_water")
	if e < t["water"]:
		return ContentDB.char_of("water")
	if e < t["sand"]:
		return ContentDB.char_of("sand")
	if e > t["mountain"]:
		return ContentDB.char_of("mountain")
	if e > t["hills"]:
		return ContentDB.char_of("hills")
	if cold > 0.86:
		return ContentDB.char_of("snow")
	if m > t["swamp"] and e < t["hills"] - 0.05:
		return ContentDB.char_of("swamp")
	if m > t["wet"]:
		return ContentDB.char_of("forest")
	if m < t["dry"] and cold < 0.4:
		return ContentDB.char_of("sand")
	return ContentDB.char_of("grass")


## Biggest 4-connected walkable area, as an Array of Vector2i.
static func _largest_region(grid: Array, w: int, h: int) -> Array:
	var seen := {}
	var best: Array = []
	for y in h:
		for x in w:
			var p := Vector2i(x, y)
			if seen.has(p) or not ContentDB.is_walkable_char(grid[y][x]):
				continue
			var region: Array = []
			var stack: Array = [p]
			seen[p] = true
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				region.append(c)
				for d: Vector2i in DIRS:
					var n: Vector2i = c + d
					if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h or seen.has(n):
						continue
					if ContentDB.is_walkable_char(grid[n.y][n.x]):
						seen[n] = true
						stack.append(n)
			if region.size() > best.size():
				best = region
	return best


## A random land tile at least min_dist away from every taken spot.
## If grid is given, prefer spots next to hills or mountains (for caves).
static func _far_spot(rng: RandomNumberGenerator, land: Array, taken: Array, min_dist: float, grid: Array = [], w: int = 0) -> Vector2i:
	var dist := min_dist
	while dist >= 3.0:
		for _try in 400:
			var p: Vector2i = SeedUtil.pick(rng, land)
			var ok := true
			for t: Vector2i in taken:
				if Vector2(p).distance_to(Vector2(t)) < dist:
					ok = false
					break
			if not ok:
				continue
			if not grid.is_empty() and _try < 300 and not _near_highland(grid, p, w):
				continue
			return p
		dist *= 0.75
	return Vector2i(-1, -1)


static func _near_highland(grid: Array, p: Vector2i, w: int) -> bool:
	var hi := [ContentDB.char_of("hills"), ContentDB.char_of("mountain")]
	for d: Vector2i in DIRS:
		var n := p + d
		if n.x >= 0 and n.y >= 0 and n.x < w and n.y < grid.size() and grid[n.y][n.x] in hi:
			return true
	return false


static func _force_island(grid: Array, w: int, h: int) -> void:
	var c := Vector2(w / 2.0, h / 2.0)
	var r := minf(w, h) * 0.3
	for y in h:
		for x in w:
			var d := Vector2(x, y).distance_to(c)
			if d < r:
				grid[y][x] = ContentDB.char_of("grass")
			elif d < r + 1.5:
				grid[y][x] = ContentDB.char_of("sand")
