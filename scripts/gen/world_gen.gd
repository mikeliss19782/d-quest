class_name WorldGen
extends RefCounted
## Generates the overworld at any size, from 128x128 up to 4096x4096.
##
## Terrain comes from seeded noise and is worked out on demand by
## WorldSampler, so even giant worlds generate in seconds and save small.
## A castle, towns and caves are placed on land, then joined by roads (with
## bridges over water and passes through mountains) so every site can be
## walked to. Each site becomes a warp to a sub map built by TownGen/DungeonGen.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Worlds up to this size also store every tile as text rows for hand editing.
const BAKE_LIMIT := 256

const SIZES := {
	"Small": 128,
	"Medium": 512,
	"Large": 1024,
	"Huge": 2048,
	"Giant": 4096,
}


## How many towns and caves a world of this size gets (unless set in options).
static func site_counts(size: int) -> Vector2i:
	var k := size / 128.0
	return Vector2i(clampi(int(round(5 * k)), 5, 200), clampi(int(round(3 * k)), 3, 120))


static func generate(gd: GameData, rng: RandomNumberGenerator, opts: Dictionary) -> void:
	var w: int = opts.get("world_width", 128)
	var h: int = opts.get("world_height", 128)
	var counts := site_counts(maxi(w, h))
	var town_count: int = opts.get("towns", counts.x) if opts.get("towns", 0) > 0 else counts.x
	var cave_count: int = opts.get("caves", counts.y) if opts.get("caves", 0) > 0 else counts.y

	var terrain := {"elev_seed": rng.randi() & 0x7fffffff, "moist_seed": rng.randi() & 0x7fffffff}
	terrain["thresholds"] = _thresholds(terrain, w, h)
	var map := {
		"id": "overworld",
		"name": gd.data["lore"].get("world_name", "The World"),
		"type": "overworld",
		"width": w,
		"height": h,
		"terrain": terrain,
		"roads": [],
		"overrides": {},
		"warps": [],
		"npcs": [],
		"exit": null,
		"sites": [],
		"encounter_zones": [],
	}
	var sampler := WorldSampler.new()
	sampler._setup(map)

	# Castle: the land tile nearest the middle.
	var castle_pos := _land_near(sampler, Vector2i(w / 2, h / 2), maxi(w, h) / 2)
	var spots: Array = [{"kind": "castle", "pos": castle_pos}]
	var taken: Array = [castle_pos]
	var spacing := maxf(8.0, sqrt(float(w * h) / float(town_count + cave_count + 1)) * 0.55)
	var lore_names: Array = gd.data["lore"].get("named_places", [])
	var names := NameGen.new(rng)
	for n: String in lore_names:
		names.reserve(n)
	for i in town_count:
		var p := _land_spot(rng, sampler, taken, spacing, false)
		if p.x < 0:
			break
		taken.append(p)
		spots.append({"kind": "town", "pos": p, "name": lore_names[i] if i < lore_names.size() else names.place()})
	for i in cave_count:
		var p := _land_spot(rng, sampler, taken, spacing * 0.8, true)
		if p.x < 0:
			break
		taken.append(p)
		spots.append({"kind": "cave", "pos": p, "name": "%s %s" % [names.place(), SeedUtil.pick(rng, ["Cave", "Grotto", "Depths", "Hollow", "Mine"])]})

	map["roads"] = _road_network(spots)

	var capital: String = gd.data["lore"].get("capital", "Castle")
	var idx := 0
	for s: Dictionary in spots:
		var p: Vector2i = s["pos"]
		var map_id := "%s_%d" % [s["kind"], idx]
		var nm: String = ("Castle " + capital) if s["kind"] == "castle" else s["name"]
		map["sites"].append({"map": map_id, "kind": s["kind"], "name": nm, "x": p.x, "y": p.y})
		map["warps"].append({"x": p.x, "y": p.y, "target_map": map_id, "tx": -1, "ty": -1})
		idx += 1

	WorldSampler.clear_cache()
	if maxi(w, h) <= BAKE_LIMIT:
		var final := WorldSampler.for_map(map)
		var rows: Array = []
		for y in h:
			var row := ""
			for x in w:
				row += final.tile(x, y)
			rows.append(row)
		map["rows"] = rows

	gd.data["maps"]["overworld"] = map
	# Start on the first road tile next to the castle (or any walkable neighbor).
	var start := castle_pos + Vector2i(0, 1)
	for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var q: Vector2i = castle_pos + d
		if ContentDB.is_walkable_char(GameData.tile_at(map, q.x, q.y)):
			start = q
			break
	if not ContentDB.is_walkable_char(GameData.tile_at(map, start.x, start.y)):
		GameData.set_tile(map, start.x, start.y, ContentDB.char_of("grass"))
	gd.data["world"]["start"] = {"map": "overworld", "x": start.x, "y": start.y}


## Picks elevation/moisture cut-offs from a sample of the map, so every world
## has a similar mix of sea, coast, plains, hills and mountains.
static func _thresholds(terrain: Dictionary, w: int, h: int) -> Dictionary:
	var e := FastNoiseLite.new()
	var m := FastNoiseLite.new()
	WorldSampler.configure_noise(e, m, terrain, maxi(w, h))
	var es := PackedFloat32Array()
	var ms := PackedFloat32Array()
	var n := mini(160, mini(w, h))
	for j in n:
		for i in n:
			var r := WorldSampler.raw_with(e, m, int((i + 0.5) * w / n), int((j + 0.5) * h / n), w, h)
			es.append(r.x)
			ms.append(r.y)
	es.sort()
	ms.sort()
	var c := es.size()
	return {
		"deep": es[int(c * 0.36)], "water": es[int(c * 0.44)], "sand": es[int(c * 0.47)],
		"hills": es[int(c * 0.86)], "mountain": es[int(c * 0.93)],
		"dry": ms[int(c * 0.18)], "wet": ms[int(c * 0.62)], "swamp": ms[int(c * 0.85)],
	}


static func _is_land(sampler: WorldSampler, p: Vector2i) -> bool:
	var ch := sampler.natural(p.x, p.y)
	return ContentDB.is_walkable_char(ch)


## Nearest walkable land to a point, searching outward in rings.
static func _land_near(sampler: WorldSampler, c: Vector2i, max_r: int) -> Vector2i:
	if _is_land(sampler, c):
		return c
	for r in range(1, max_r, 2):
		for i in range(-r, r + 1, 2):
			for p: Vector2i in [c + Vector2i(i, -r), c + Vector2i(i, r), c + Vector2i(-r, i), c + Vector2i(r, i)]:
				if p.x > 1 and p.y > 1 and p.x < sampler.w - 2 and p.y < sampler.h - 2 and _is_land(sampler, p):
					return p
	return c


## A random land tile far enough from the others. Caves prefer hills.
static func _land_spot(rng: RandomNumberGenerator, sampler: WorldSampler, taken: Array, min_dist: float, cave: bool) -> Vector2i:
	var dist := min_dist
	var margin := 3
	while dist >= 3.0:
		for attempt in 300:
			var p := Vector2i(rng.randi_range(margin, sampler.w - 1 - margin), rng.randi_range(margin, sampler.h - 1 - margin))
			if not _is_land(sampler, p):
				continue
			if cave and attempt < 200 and not _near_highland(sampler, p):
				continue
			var ok := true
			for t: Vector2i in taken:
				if absi(p.x - t.x) < dist and absi(p.y - t.y) < dist and Vector2(p).distance_to(Vector2(t)) < dist:
					ok = false
					break
			if ok:
				return p
		dist *= 0.75
	return Vector2i(-1, -1)


static func _near_highland(sampler: WorldSampler, p: Vector2i) -> bool:
	var hi := [ContentDB.char_of("hills"), ContentDB.char_of("mountain")]
	for d: Vector2i in DIRS:
		if sampler.natural(p.x + d.x, p.y + d.y) in hi:
			return true
	return false


## Joins all sites with roads: each site links to the nearest site already on
## the network (a minimum spanning tree), so roads stay short and every site
## is reachable from the castle.
static func _road_network(spots: Array) -> Array:
	var roads: Array = []
	if spots.size() < 2:
		return roads
	var pts: Array = spots.map(func(s: Dictionary) -> Vector2i: return s["pos"])
	var n := pts.size()
	var in_tree := PackedByteArray()
	in_tree.resize(n)
	var best := PackedFloat32Array()
	best.resize(n)
	var link := PackedInt32Array()
	link.resize(n)
	for i in n:
		best[i] = INF
	in_tree[0] = 1
	for i in range(1, n):
		best[i] = Vector2(pts[i]).distance_squared_to(Vector2(pts[0]))
		link[i] = 0
	for _k in range(1, n):
		var pick := -1
		for i in n:
			if in_tree[i] == 0 and (pick < 0 or best[i] < best[pick]):
				pick = i
		in_tree[pick] = 1
		var a: Vector2i = pts[link[pick]]
		var b: Vector2i = pts[pick]
		roads.append([a.x, a.y, b.x, b.y])
		for i in n:
			if in_tree[i] == 0:
				var d := Vector2(pts[i]).distance_squared_to(Vector2(b))
				if d < best[i]:
					best[i] = d
					link[i] = pick
	return roads
