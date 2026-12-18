class_name WorldGen
extends RefCounted
## Generates the overworld at any size, from 64x64 up to 128000x128000.
##
## Terrain comes from seeded noise and is worked out on demand by
## WorldSampler, so even the largest worlds generate in seconds and save
## small. In order, this:
##   1. picks the noise seeds and slider values (meta.options, see WorldOptions),
##   2. places continent centers (when the shape is "continents"),
##   3. places kept regions (locked ones, or ones from your library),
##   4. scatters the other named regions, gives each a theme and a danger rank,
##   5. places the castle, towns and caves (kept regions bring their own),
##   6. joins them with roads (bridges over water, passes through mountains),
##   7. links continents with warp shrines (ships come later).
## Each site becomes a warp to a sub map built by TownGen/DungeonGen.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Worlds up to this size also store every tile as text rows for hand editing.
const BAKE_LIMIT := 256


## How many towns and caves a world of this size gets (unless set in options).
static func site_counts(size: int) -> Vector2i:
	var k := size / 128.0
	return Vector2i(clampi(int(round(5 * k)), 5, 200), clampi(int(round(3 * k)), 3, 120))


static func generate(gd: GameData, rng: RandomNumberGenerator, opts: Dictionary) -> void:
	var o := WorldOptions.complete(opts)
	var w: int = o["world_width"]
	var h: int = o["world_height"]
	var counts := site_counts(maxi(w, h))
	var town_count: int = int(o["towns"]) if int(o["towns"]) > 0 else counts.x
	var cave_count: int = int(o["caves"]) if int(o["caves"]) > 0 else counts.y

	var terrain := {
		"v": 3, # 3 = 60 terrain types and volatility
		"elev_seed": rng.randi() & 0x7fffffff, "moist_seed": rng.randi() & 0x7fffffff,
		"river_seed": rng.randi() & 0x7fffffff, "lake_seed": rng.randi() & 0x7fffffff,
		"params": {},
	}
	for k in ["land_scale", "coast", "snow", "heat", "rivers", "lakes", "volatility"]:
		terrain["params"][k] = int(o[k])
	var map := {
		"id": "overworld",
		"name": gd.data["lore"].get("world_name", "The World"),
		"type": "overworld",
		"width": w,
		"height": h,
		"wrap": o["edges"],
		"shape": o["shape"],
		"terrain": terrain,
		"regions": [],
		"roads": [],
		"overrides": {},
		"warps": [],
		"npcs": [],
		"exit": null,
		"sites": [],
		"encounter_zones": [],
	}
	var probe := WorldSampler.new()
	probe.w = w
	probe.h = h
	probe.wrap_x = o["edges"] != "border"
	probe.wrap_y = o["edges"] == "torus"
	if o["shape"] == "continents":
		terrain["continents"] = _spread_points(rng, probe, int(o["continents"]), [])

	# Kept regions go in first, so everything else is generated around them.
	var names := NameGen.new(rng)
	for n: String in gd.data["lore"].get("named_places", []):
		names.reserve(n)
	map["regions"] = _place_kept(rng, probe, o.get("keep_regions", []))
	for r: Dictionary in map["regions"]:
		names.reserve(r["name"])

	# Pass 1: thresholds without region themes, to find land for region centers.
	terrain["thresholds"] = _thresholds(map, o)
	var sampler := _sampler(map)
	var free_count := maxi(1, WorldOptions.region_count(o) - map["regions"].size())
	_add_regions(rng, sampler, map, free_count, names)
	# Pass 2: thresholds again now that regions nudge the terrain.
	terrain["thresholds"] = _thresholds(map, o)
	sampler = _sampler(map)

	# Castle: the land tile nearest the middle.
	var castle_pos := _land_near(rng, sampler, Vector2i(w / 2, h / 2))
	_assign_difficulty(rng, sampler, map, castle_pos, o)

	var spots: Array = [{"kind": "castle", "pos": castle_pos}]
	var taken: Array = [castle_pos]
	# Towns and caves inside kept regions come along with them.
	for r: Dictionary in map["regions"]:
		if not r.has("stamp"):
			continue
		for s: Dictionary in r["stamp"].get("sites", []):
			var p := sampler.wrap_cell(Vector2i(int(r["x"]) + int(s["dx"]), int(r["y"]) + int(s["dy"])))
			if sampler.inside(p) and not taken.has(p):
				taken.append(p)
				names.reserve(s["name"])
				spots.append({"kind": s["kind"], "pos": p, "name": s["name"]})
	var spacing := maxf(8.0, sqrt(float(w) * h / float(town_count + cave_count + 1)) * 0.55)
	var lore_names: Array = gd.data["lore"].get("named_places", [])
	var made_towns := 0
	# Continents: make sure every continent gets at least one town.
	var conts: Array = terrain.get("continents", [])
	for ci in conts.size():
		var c := Vector2i(conts[ci][0], conts[ci][1])
		var p := _land_spot(rng, sampler, taken, spacing * 0.5, false, ci, c, int(sqrt(float(w) * h / conts.size()) * 0.4))
		if p.x >= 0:
			taken.append(p)
			spots.append({"kind": "town", "pos": p, "name": lore_names[made_towns] if made_towns < lore_names.size() else names.place()})
			made_towns += 1
	while made_towns < town_count:
		var p := _land_spot(rng, sampler, taken, spacing, false)
		if p.x < 0:
			break
		taken.append(p)
		spots.append({"kind": "town", "pos": p, "name": lore_names[made_towns] if made_towns < lore_names.size() else names.place()})
		made_towns += 1
	for i in cave_count:
		var p := _land_spot(rng, sampler, taken, spacing * 0.8, true)
		if p.x < 0:
			break
		taken.append(p)
		spots.append({"kind": "cave", "pos": p, "name": "%s %s" % [names.place(), SeedUtil.pick(rng, ["Cave", "Grotto", "Depths", "Hollow", "Mine"])]})

	# Group sites by continent; each continent gets its own road network and,
	# when there are several, a warp shrine linking it to the next.
	var groups := {}
	for s: Dictionary in spots:
		var ci := sampler.continent_at(s["pos"].x, s["pos"].y)
		if not groups.has(ci):
			groups[ci] = []
		groups[ci].append(s)
	var group_keys: Array = groups.keys()
	group_keys.sort()
	var shrines: Array = []
	if group_keys.size() > 1:
		for ci: int in group_keys:
			var first: Vector2i = groups[ci][0]["pos"]
			var p := _land_spot(rng, sampler, taken, 3.0, false, ci, first, 24)
			if p.x < 0:
				p = _land_spot(rng, sampler, taken, 3.0, false, ci, first, 200)
			if p.x < 0:
				continue
			taken.append(p)
			var shrine := {"kind": "shrine", "pos": p, "name": "Warp Shrine"}
			groups[ci].append(shrine)
			shrines.append(shrine)
	for ci: int in group_keys:
		map["roads"].append_array(_road_network(groups[ci], sampler))

	var capital: String = gd.data["lore"].get("capital", "Castle")
	var idx := 0
	for s: Dictionary in spots + shrines:
		var p: Vector2i = s["pos"]
		if s["kind"] == "shrine":
			map["sites"].append({"map": "", "kind": "shrine", "name": s["name"], "x": p.x, "y": p.y})
			continue
		var map_id := "%s_%d" % [s["kind"], idx]
		var nm: String = ("Castle " + capital) if s["kind"] == "castle" else s["name"]
		map["sites"].append({"map": map_id, "kind": s["kind"], "name": nm, "x": p.x, "y": p.y})
		map["warps"].append({"x": p.x, "y": p.y, "target_map": map_id, "tx": -1, "ty": -1})
		idx += 1

	WorldSampler.clear_cache()
	var final := WorldSampler.for_map(map)
	# Shrine k sends you next to shrine k+1 (the last one back to the first).
	for i in shrines.size():
		var a: Vector2i = shrines[i]["pos"]
		var b: Vector2i = shrines[(i + 1) % shrines.size()]["pos"]
		var land := _walkable_neighbor(final, b)
		map["warps"].append({"x": a.x, "y": a.y, "target_map": "overworld", "tx": land.x, "ty": land.y})
		for s: Dictionary in map["sites"]:
			if s["kind"] == "shrine" and int(s["x"]) == a.x and int(s["y"]) == a.y:
				s["name"] = "Warp Shrine (to continent %d)" % ((i + 1) % shrines.size() + 1)

	if maxi(w, h) <= BAKE_LIMIT:
		var rows: Array = []
		for y in h:
			var row := ""
			for x in w:
				row += final.tile(x, y)
			rows.append(row)
		map["rows"] = rows

	gd.data["maps"]["overworld"] = map
	# Start on a walkable tile next to the castle.
	var start := _walkable_neighbor(final, castle_pos)
	if not ContentDB.is_walkable_char(GameData.tile_at(map, start.x, start.y)):
		GameData.set_tile(map, start.x, start.y, ContentDB.char_of("grass"))
	gd.data["world"]["start"] = {"map": "overworld", "x": start.x, "y": start.y}


static func _sampler(map: Dictionary) -> WorldSampler:
	var s := WorldSampler.new()
	s.setup(map)
	return s


static func _walkable_neighbor(sampler: WorldSampler, c: Vector2i) -> Vector2i:
	for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var q := sampler.wrap_cell(c + d)
		if sampler.inside(q) and ContentDB.is_walkable_char(sampler.tile(q.x, q.y)):
			return q
	return sampler.wrap_cell(c + Vector2i(0, 1))


## Picks elevation/moisture cut-offs from a sample of the map so the sliders
## mean shares of the world (Water 44 = about 44% sea, and so on).
static func _thresholds(map: Dictionary, o: Dictionary) -> Dictionary:
	var s := WorldSampler.new()
	map["terrain"]["thresholds"] = {"deep": 0, "water": 0, "sand": 0, "hills": 1, "mountain": 1, "dry": 0, "wet": 1, "swamp": 1}
	s.setup(map)
	var w := s.w
	var h := s.h
	var es := PackedFloat32Array()
	var ms := PackedFloat32Array()
	var n := mini(128, mini(w, h))
	for j in n:
		for i in n:
			var r := s.raw(int((i + 0.5) * w / n), int((j + 0.5) * h / n))
			es.append(r.x)
			ms.append(r.y)
	es.sort()
	ms.sort()
	var c := es.size()
	var pct := func(arr: PackedFloat32Array, f: float) -> float: return arr[clampi(int(c * f), 0, c - 1)]
	var water := float(o["water"]) / 100.0
	var mtn := float(o["mountains"]) / 100.0
	var hills := float(o["hills"]) / 100.0
	var swamp := 1.0 - float(o["swamp"]) / 100.0
	var wet := swamp - float(o["forest"]) / 100.0
	return {
		"deep": pct.call(es, water * 0.82), "water": pct.call(es, water), "sand": pct.call(es, minf(water + 0.03, 0.97)),
		"hills": pct.call(es, clampf(1.0 - mtn - hills, water + 0.04, 0.999)), "mountain": pct.call(es, clampf(1.0 - mtn, water + 0.05, 1.0)) + (1.0 if mtn <= 0.0 else 0.0),
		"dry": pct.call(ms, float(o["desert"]) / 100.0), "wet": pct.call(ms, clampf(wet, 0.0, 1.0)) + (1.0 if wet >= 1.0 else 0.0),
		"swamp": pct.call(ms, clampf(swamp, 0.0, 1.0)) + (1.0 if swamp >= 1.0 else 0.0),
	}


## n points spread out over the map (used for continents and regions).
static func _spread_points(rng: RandomNumberGenerator, s: WorldSampler, n: int, avoid: Array, land_check: Callable = Callable()) -> Array:
	var out: Array = []
	var spacing := sqrt(float(s.w) * s.h / maxf(1.0, n)) * 0.7
	var margin_x := 0 if s.wrap_x else int(s.w * 0.08)
	var margin_y := 0 if s.wrap_y else int(s.h * 0.08)
	for i in n:
		var best := Vector2i(-1, -1)
		var dist := spacing
		for attempt in 60:
			var p := Vector2i(rng.randi_range(margin_x, s.w - 1 - margin_x), rng.randi_range(margin_y, s.h - 1 - margin_y))
			if land_check.is_valid() and attempt < 40 and not land_check.call(p):
				continue
			var ok := true
			for q: Array in out:
				if s.delta(Vector2(p), Vector2(q[0], q[1])).length() < dist:
					ok = false
					break
			for a: Array in avoid: # [x, y, radius]
				if s.delta(Vector2(p), Vector2(a[0], a[1])).length() < float(a[2]):
					ok = false
					break
			if ok:
				best = p
				break
			if attempt % 15 == 14:
				dist *= 0.8
		if best.x < 0:
			best = Vector2i(rng.randi_range(0, s.w - 1), rng.randi_range(0, s.h - 1))
		out.append([best.x, best.y])
	return out


## Turns kept-region stamps into region entries placed in this world.
static func _place_kept(rng: RandomNumberGenerator, s: WorldSampler, stamps: Array) -> Array:
	var out: Array = []
	var placed: Array = [] # [x, y, radius]
	for st: Dictionary in stamps:
		var stamp := st.duplicate(true)
		var radius := float(stamp.get("radius", 100))
		var p := Vector2i(int(stamp.get("x", s.w / 2)), int(stamp.get("y", s.h / 2)))
		var move: bool = stamp.get("keep_at", "same") == "move" or p.x >= s.w or p.y >= s.h
		if move:
			var avoid: Array = []
			for a: Array in placed:
				avoid.append([a[0], a[1], a[2] + radius * 0.9])
			var pt: Array = _spread_points(rng, s, 1, avoid)[0]
			p = Vector2i(pt[0], pt[1])
		placed.append([p.x, p.y, radius])
		stamp["x"] = p.x
		stamp["y"] = p.y
		out.append({
			"id": "region_%d" % out.size(), "name": stamp.get("name", "Kept Region"), "theme": stamp.get("theme", "plains"),
			"x": p.x, "y": p.y, "difficulty": int(stamp.get("difficulty", 1)),
			"locked": true, "keep_at": stamp.get("keep_at", "same"), "stamp": stamp,
		})
	return out


## Adds n new named regions with themes that suit the land they sit on.
static func _add_regions(rng: RandomNumberGenerator, s: WorldSampler, map: Dictionary, n: int, names: NameGen) -> void:
	var avoid: Array = []
	for r: Dictionary in map["regions"]:
		avoid.append([r["x"], r["y"], float(r["stamp"].get("radius", 100)) * 0.8])
	var land := func(p: Vector2i) -> bool: return ContentDB.is_walkable_char(s.natural(p.x, p.y))
	var pts := _spread_points(rng, s, n, avoid, land)
	var themes := ContentDB.region_themes()
	for pt: Array in pts:
		s.raw(pt[0], pt[1])
		var weights := {}
		for th: Dictionary in themes:
			weights[th["id"]] = 1.0
		weights["plains"] += 2.0
		weights["forest"] += 1.0 + s._m * 3.0
		if s._m > 0.55:
			weights["swamp"] += 2.5
		if s._m < 0.45 and s._cold < 0.6:
			weights["desert"] += 2.5
			weights["wastes"] += 1.0
		if s._cold > 0.7:
			weights["tundra"] += 6.0
		if s._e > float(s.t["hills"]) - 0.06:
			weights["highlands"] += 3.0
		var total := 0.0
		for v: float in weights.values():
			total += v
		var roll := rng.randf() * total
		var theme_id := "plains"
		for k: String in weights:
			roll -= weights[k]
			if roll <= 0.0:
				theme_id = k
				break
		var th := ContentDB.region_theme(theme_id)
		var nm := ""
		for _try in 10:
			if rng.randf() < 0.55:
				nm = "%s %s" % [names.place(), SeedUtil.pick(rng, th["nouns"])]
			else:
				nm = "The %s %s" % [SeedUtil.pick(rng, th["adjectives"]), SeedUtil.pick(rng, th["nouns"])]
			if not names._used.has(nm):
				break
		names.reserve(nm)
		map["regions"].append({
			"id": "region_%d" % map["regions"].size(), "name": nm, "theme": theme_id,
			"x": pt[0], "y": pt[1], "difficulty": 1, "locked": false, "keep_at": "same",
		})


## Danger rank 1-50 per region: the castle's region gets the start rank, the
## rest rise with distance from it, with some regions tougher or gentler
## than their neighbors. Kept regions keep their own rank.
static func _assign_difficulty(rng: RandomNumberGenerator, s: WorldSampler, map: Dictionary, castle: Vector2i, o: Dictionary) -> void:
	var lo: int = clampi(int(o["start_difficulty"]), 1, 50)
	var hi: int = WorldOptions.max_difficulty(o)
	var home := s.region_at(castle.x, castle.y)
	var far := 1.0
	for r: Dictionary in map["regions"]:
		far = maxf(far, s.delta(Vector2(castle), Vector2(float(r["x"]), float(r["y"]))).length())
	for i in map["regions"].size():
		var r: Dictionary = map["regions"][i]
		if r.has("stamp"):
			continue
		if i == home:
			r["difficulty"] = lo
			continue
		var d := s.delta(Vector2(castle), Vector2(float(r["x"]), float(r["y"]))).length() / far
		var jitter := rng.randi_range(-3, 3) if hi - lo > 6 else 0
		r["difficulty"] = clampi(int(round(lo + (hi - lo) * d)) + jitter, lo, hi)


static func _is_land(sampler: WorldSampler, p: Vector2i) -> bool:
	return ContentDB.is_walkable_char(sampler.natural(p.x, p.y))


## Nearest walkable land to a point, searching outward in rings, then anywhere.
static func _land_near(rng: RandomNumberGenerator, sampler: WorldSampler, c: Vector2i) -> Vector2i:
	if _is_land(sampler, c):
		return c
	var max_r := mini(maxi(sampler.w, sampler.h) / 2, 400)
	for r in range(1, max_r, 2):
		for i in range(-r, r + 1, 2):
			for p: Vector2i in [c + Vector2i(i, -r), c + Vector2i(i, r), c + Vector2i(-r, i), c + Vector2i(r, i)]:
				if p.x > 1 and p.y > 1 and p.x < sampler.w - 2 and p.y < sampler.h - 2 and _is_land(sampler, p):
					return p
	var any := _land_spot(rng, sampler, [], 0.0, false)
	return any if any.x >= 0 else c


## A random land tile far enough from the others. Caves prefer hills.
## Optionally limited to one continent and to a square around a point.
static func _land_spot(rng: RandomNumberGenerator, sampler: WorldSampler, taken: Array, min_dist: float, cave: bool,
		continent: int = -1, near: Vector2i = Vector2i(-1, -1), near_r: int = 0) -> Vector2i:
	var dist := min_dist
	var margin := 3
	while true:
		for attempt in 300:
			var p: Vector2i
			if near.x >= 0:
				p = sampler.wrap_cell(near + Vector2i(rng.randi_range(-near_r, near_r), rng.randi_range(-near_r, near_r)))
				if p.x < margin or p.y < margin or p.x >= sampler.w - margin or p.y >= sampler.h - margin:
					continue
			else:
				p = Vector2i(rng.randi_range(margin, sampler.w - 1 - margin), rng.randi_range(margin, sampler.h - 1 - margin))
			if not _is_land(sampler, p) or sampler.stamp_at(p) >= 0:
				continue
			if continent >= 0 and sampler.continent_at(p.x, p.y) != continent:
				continue
			if cave and attempt < 200 and not _near_highland(sampler, p):
				continue
			var ok := true
			for t: Vector2i in taken:
				if sampler.delta(Vector2(p), Vector2(t)).length() < dist:
					ok = false
					break
			if ok:
				return p
		if dist < 3.0:
			break
		dist *= 0.75
	return Vector2i(-1, -1)


static func _near_highland(sampler: WorldSampler, p: Vector2i) -> bool:
	for d: Vector2i in DIRS:
		var fam: String = ContentDB.tile_by_char(sampler.natural(p.x + d.x, p.y + d.y)).get("family", "")
		if fam == "hills" or fam == "mountain":
			return true
	return false


## Joins sites with roads: each site links to the nearest site already on
## the network (a minimum spanning tree), so roads stay short and every site
## is reachable. On wrapped worlds a road may run across the edge; its end
## point is then stored past the edge (e.g. x = width + 5).
static func _road_network(spots: Array, sampler: WorldSampler) -> Array:
	var roads: Array = []
	if spots.size() < 2:
		return roads
	var pts: Array = spots.map(func(s: Dictionary) -> Vector2: return Vector2(s["pos"]))
	var n := pts.size()
	var in_tree := PackedByteArray()
	in_tree.resize(n)
	var best := PackedFloat32Array()
	best.resize(n)
	var link := PackedInt32Array()
	link.resize(n)
	in_tree[0] = 1
	for i in range(1, n):
		best[i] = sampler.delta(pts[0], pts[i]).length_squared()
		link[i] = 0
	for _k in range(1, n):
		var pick := -1
		for i in n:
			if in_tree[i] == 0 and (pick < 0 or best[i] < best[pick]):
				pick = i
		in_tree[pick] = 1
		var a: Vector2 = pts[link[pick]]
		var b: Vector2 = a + sampler.delta(a, pts[pick])
		roads.append([int(a.x), int(a.y), int(b.x), int(b.y)])
		for i in n:
			if in_tree[i] == 0:
				var d := sampler.delta(pts[pick], pts[i]).length_squared()
				if d < best[i]:
					best[i] = d
					link[i] = pick
	return roads
