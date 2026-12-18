class_name WorldSampler
extends RefCounted
## Works out overworld tiles on demand from the world's seed, so a world can
## be enormous (4096x4096 = 16 million tiles) without storing every tile.
##
## A procedural map stores only its recipe ("terrain": seeds and thresholds),
## its roads, and any hand edits ("overrides"). Small worlds also keep baked
## "rows" so they stay easy to edit in a text editor; GameData.tile_at reads
## rows first, then overrides, then asks the sampler.

static var _cache: Dictionary = {} # map recipe key -> WorldSampler

var w := 0
var h := 0
var elev := FastNoiseLite.new()
var moist := FastNoiseLite.new()
var t: Dictionary = {}
var roads: Dictionary = {} # Vector2i -> char
var sites: Dictionary = {} # Vector2i -> char


static func for_map(map: Dictionary) -> WorldSampler:
	var terrain: Dictionary = map["terrain"]
	var key := "%d:%d:%d:%d:%d" % [int(terrain["elev_seed"]), int(terrain["moist_seed"]), int(map["width"]), int(map["height"]), map.get("roads", []).size()]
	if _cache.has(key):
		return _cache[key]
	var s := WorldSampler.new()
	s._setup(map)
	if _cache.size() > 8:
		_cache.clear()
	_cache[key] = s
	return s


## Forget cached samplers (call after changing a map's terrain or roads by hand).
static func clear_cache() -> void:
	_cache.clear()


func _setup(map: Dictionary) -> void:
	var terrain: Dictionary = map["terrain"]
	w = int(map["width"])
	h = int(map["height"])
	configure_noise(elev, moist, terrain, w)
	t = terrain["thresholds"]
	for r: Array in map.get("roads", []):
		for p: Vector2i in road_cells(Vector2i(r[0], r[1]), Vector2i(r[2], r[3])):
			roads[p] = true
	for s: Dictionary in map.get("sites", []):
		sites[Vector2i(int(s["x"]), int(s["y"]))] = ContentDB.char_of(s["kind"])


static func configure_noise(e: FastNoiseLite, m: FastNoiseLite, terrain: Dictionary, size: int) -> void:
	# Bigger worlds get bigger continents (lower frequency), but not linearly,
	# so a giant world has many continents and islands to explore.
	var scale := sqrt(128.0 / float(size))
	e.seed = int(terrain["elev_seed"])
	e.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	e.frequency = 0.022 * scale
	e.fractal_octaves = 5
	m.seed = int(terrain["moist_seed"])
	m.frequency = 0.03 * scale


## Elevation and moisture before thresholds (0..1-ish).
func raw(x: int, y: int) -> Vector2:
	return raw_with(elev, moist, x, y, w, h)


static func raw_with(e: FastNoiseLite, m: FastNoiseLite, x: int, y: int, w: int, h: int) -> Vector2:
	var nx := (x / float(w)) * 2.0 - 1.0
	var ny := (y / float(h)) * 2.0 - 1.0
	var edge := maxf(absf(nx), absf(ny))
	var ev := (e.get_noise_2d(x, y) + 1.0) * 0.5 - pow(edge, 3.0) * 0.5
	return Vector2(ev, (m.get_noise_2d(x, y) + 1.0) * 0.5)


## The natural terrain letter, ignoring roads and sites.
func natural(x: int, y: int) -> String:
	var r := raw(x, y)
	return biome(r.x, r.y, 1.0 - y / float(h), t)


func tile(x: int, y: int) -> String:
	var p := Vector2i(x, y)
	if sites.has(p):
		return sites[p]
	if roads.has(p):
		var n := natural(x, y)
		if n == ContentDB.char_of("deep_water") or n == ContentDB.char_of("water"):
			return ContentDB.char_of("bridge")
		return ContentDB.char_of("path")
	return natural(x, y)


static func biome(e: float, m: float, cold: float, t: Dictionary) -> String:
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
	if cold + (m - 0.5) * 0.12 > 0.86: # wobbly snow line, not a ruler-straight one
		return ContentDB.char_of("snow")
	if m > t["swamp"] and e < t["hills"] - 0.05:
		return ContentDB.char_of("swamp")
	if m > t["wet"]:
		return ContentDB.char_of("forest")
	if m < t["dry"] and cold < 0.4:
		return ContentDB.char_of("sand")
	return ContentDB.char_of("grass")


## Cells of a road between two points: an L-ish staircase so every step is
## a 4-way neighbor of the last (you can walk it without diagonals).
static func road_cells(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = [a]
	var p := a
	var d := b - a
	var steps := absi(d.x) + absi(d.y)
	for i in steps:
		# Move in whichever axis is further behind the straight line.
		var want := Vector2(a) + Vector2(d) * float(i + 1) / float(steps)
		var ex := absf(want.x - p.x)
		var ey := absf(want.y - p.y)
		if ex >= ey and p.x != b.x:
			p.x += signi(d.x)
		elif p.y != b.y:
			p.y += signi(d.y)
		else:
			p.x += signi(d.x)
		out.append(p)
	return out
