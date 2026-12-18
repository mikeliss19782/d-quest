class_name WorldSampler
extends RefCounted
## Works out overworld tiles on demand from the world's recipe, so a world can
## be enormous (up to 128000 x 128000, about 16 billion tiles) without storing
## them: only the recipe, the roads and sites, and your hand edits are saved.
##
## The recipe ("terrain" plus "regions", "wrap" and "shape" on the map) says
## which noise seeds and slider values to use. On top of the noise:
## - named regions nudge their own terrain (a swamp region is wetter, etc.);
## - continents (when shape is "continents") are split apart by sea channels;
## - kept regions ("stamps") paste the exact land of a region you locked or
##   took from your library, at the same spot or a new one;
## - roads and sites are laid on top.
## GameData.tile_at reads hand edits first, then baked rows, then this.

static var _cache: Dictionary = {} # recipe key -> WorldSampler

const ROAD_BUCKET := 128
const DEEP := "~"

var w := 0
var h := 0
var wrap_x := false
var wrap_y := false
var legacy := false # worlds made before regions existed
var elev := FastNoiseLite.new()
var moist := FastNoiseLite.new()
var river := FastNoiseLite.new()
var lake := FastNoiseLite.new()
var warp := FastNoiseLite.new() # wobbles region borders so they aren't straight
# Volatility (worlds of version 3+): local noise so the land keeps changing as
# you walk, whatever the world size, and picks among the 60 terrain types.
var flavor := FastNoiseLite.new()
var flavor2 := FastNoiseLite.new()
var detail_e := FastNoiseLite.new()
var detail_m := FastNoiseLite.new()
var _v := 2
var _vol := 0.5
var _patch := 100.0
var _themes: Array = [] # per free region: theme id
var _theme := ""
var _water_chars: Dictionary = {}
var _warp_amp := 0.0
var t: Dictionary = {}
var p: Dictionary = {} # slider values used while sampling
var sites: Dictionary = {} # Vector2i -> char

var regions: Array = [] # the map's region dictionaries
var _free_index: PointIndex # regions that are not stamps
var _free_ids := PackedInt32Array() # free index -> region index
var _bias: Array = [] # per free region: Dictionary
var _band := 1.0
var _stamps: Array = [] # RegionStamp
var _cont: PointIndex
var _cont_spacing := 1.0
var _cont_gap := 4.0
var _blend_x := 1.0
var _blend_y := 1.0
var _river_w := 0.0
var _lake_t := 2.0
var _snow_t := 0.87
var _heat_lim := 0.4

var _roads: Array = [] # [Vector2i a, Vector2i b] (b may be past the edge on wrapped maps)
var _road_buckets: Dictionary = {} # Vector2i bucket -> PackedInt32Array of road indexes
var _road_cells: Dictionary = {} # Vector2i bucket -> Dictionary of cells
var _c: Dictionary = {} # tile chars by id

# Output of _climate (kept as fields to avoid allocations per tile).
var _e := 0.0
var _m := 0.0
var _cold := 0.0
var _heat := 0.0
var _lakes := 0.0


static func for_map(map: Dictionary) -> WorldSampler:
	var key := recipe_key(map)
	if _cache.has(key):
		return _cache[key]
	var s := WorldSampler.new()
	s.setup(map)
	if _cache.size() > 8:
		_cache.clear()
	_cache[key] = s
	return s


static func recipe_key(map: Dictionary) -> String:
	var terrain: Dictionary = map["terrain"]
	var rk := 0
	for r: Dictionary in map.get("regions", []):
		rk = hash([rk, r.get("x", 0), r.get("y", 0), r.get("theme", ""), r.has("stamp")])
	return "%d:%d:%d:%d:%d:%d:%s:%d:%d" % [int(terrain["elev_seed"]), int(terrain["moist_seed"]), int(map["width"]), int(map["height"]),
		map.get("roads", []).size(), map.get("sites", []).size(), map.get("wrap", "border"), rk, hash(terrain.get("thresholds", {}))]


## Forget cached samplers (call after changing a map's recipe, roads or sites).
static func clear_cache() -> void:
	_cache.clear()


func setup(map: Dictionary) -> void:
	for td: Dictionary in ContentDB.tiles()["tiles"]:
		_c[td["id"]] = td["char"]
		if td.get("family", "") in ["water", "deep"]:
			_water_chars[td["char"]] = true
	var terrain: Dictionary = map["terrain"]
	w = int(map["width"])
	h = int(map["height"])
	var wrap: String = map.get("wrap", "border")
	wrap_x = wrap == "globe" or wrap == "torus"
	wrap_y = wrap == "torus"
	legacy = not terrain.has("v")
	_v = int(terrain.get("v", 1))
	p = terrain.get("params", {})
	configure_noise(self, terrain)
	t = terrain.get("thresholds", {})
	_blend_x = maxf(8.0, minf(w * 0.25, 4096.0))
	_blend_y = maxf(8.0, minf(h * 0.25, 4096.0))
	_snow_t = 1.02 - float(p.get("snow", 30)) / 100.0 * 0.5
	_heat_lim = float(p.get("heat", 50)) / 100.0 * 0.8
	_lake_t = 1.0 - float(p.get("lakes", 0)) / 100.0 * 0.5 if float(p.get("lakes", 0)) > 0 else 9.0
	# A river is where the river noise crosses zero; this keeps them about 1-2 tiles wide.
	_river_w = river.frequency * 2.6 if float(p.get("rivers", 0)) > 0 else 0.0

	# Continents: each is the land closest to its center; sea channels between.
	var cont: Array = terrain.get("continents", [])
	if map.get("shape", "continuous") == "continents" and cont.size() > 1:
		var pts := PackedVector2Array()
		for c: Array in cont:
			pts.append(Vector2(c[0], c[1]))
		_cont = PointIndex.make(pts, w, h, wrap_x, wrap_y)
		_cont_spacing = sqrt(float(w) * h / cont.size())
		_cont_gap = maxf(3.0, _cont_spacing * 0.035)

	set_regions(map.get("regions", []))

	for r: Array in map.get("roads", []):
		_roads.append([Vector2i(int(r[0]), int(r[1])), Vector2i(int(r[2]), int(r[3]))])
	_index_roads()
	for s: Dictionary in map.get("sites", []):
		sites[Vector2i(int(s["x"]), int(s["y"]))] = ContentDB.char_of(s["kind"])


## (Re)builds the region lookups. Regions with a "stamp" are kept regions.
func set_regions(p_regions: Array) -> void:
	regions = p_regions
	_stamps.clear()
	_bias.clear()
	_free_ids = PackedInt32Array()
	_themes.clear()
	var pts := PackedVector2Array()
	var themes := {}
	for th: Dictionary in ContentDB.region_themes():
		themes[th["id"]] = th
	for i in regions.size():
		var r: Dictionary = regions[i]
		if r.get("far", false):
			continue
		if r.has("stamp"):
			var st := RegionStamp.runtime(r["stamp"], Vector2(float(r["x"]), float(r["y"])), i)
			if st:
				_stamps.append(st)
			continue
		_free_ids.append(i)
		pts.append(Vector2(float(r["x"]), float(r["y"])))
		_bias.append(themes.get(r.get("theme", "plains"), {}).get("bias", {}))
		_themes.append(r.get("theme", "plains"))
	_free_index = PointIndex.make(pts, w, h, wrap_x, wrap_y) if not pts.is_empty() else null
	var spacing := sqrt(float(w) * h / maxf(1.0, regions.size()))
	_band = maxf(4.0, spacing * 0.35)
	warp.frequency = 1.0 / maxf(8.0, spacing * 0.45)
	warp.fractal_octaves = 2
	_warp_amp = 0.0 if legacy else spacing * 0.18


## A cell moved a little by the border-wobble noise (for region lookups).
func _warped(x: float, y: float) -> Vector2:
	if _warp_amp <= 0.0:
		return Vector2(x, y)
	return Vector2(x + _n(warp, x, y) * _warp_amp, y + _n(warp, x + 5000.0, y - 5000.0) * _warp_amp)


static func configure_noise(s: WorldSampler, terrain: Dictionary) -> void:
	var prm: Dictionary = terrain.get("params", {})
	# Bigger worlds get bigger continents (lower frequency), but not linearly,
	# so a giant world has many continents and islands to explore.
	var size := float(maxi(s.w, s.h))
	var scale := sqrt(128.0 / minf(size, 4096.0))
	if size > 4096.0 and not s.legacy:
		scale *= pow(4096.0 / size, 0.9) # keep continents big on the largest worlds
	var land := float(prm.get("land_scale", 100)) / 100.0
	var coast := float(prm.get("coast", 50)) / 100.0
	s.elev.seed = int(terrain["elev_seed"])
	s.elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	s.elev.frequency = 0.022 * scale / land
	s.elev.fractal_octaves = 5 if s.legacy else 3 + int(round(coast * 4))
	if s._v >= 3 and size > 4096.0:
		# Huge worlds get extra octaves, so hills, coasts and valleys still
		# show up every few screens instead of every few thousand tiles.
		s.elev.fractal_octaves = mini(s.elev.fractal_octaves + int(round(log(size / 4096.0) / log(2.0))), 10)
	s.elev.fractal_gain = 0.5 if s.legacy else 0.35 + coast * 0.3
	s.moist.seed = int(terrain["moist_seed"])
	s.moist.frequency = 0.03 * scale
	var rivers := float(prm.get("rivers", 0)) / 100.0
	s.river.seed = int(terrain.get("river_seed", 1))
	s.river.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	s.river.frequency = s.elev.frequency * (0.8 + rivers * 2.2)
	s.river.fractal_octaves = 2
	s.lake.seed = int(terrain.get("lake_seed", 2))
	s.lake.frequency = s.elev.frequency * 4.0
	s.lake.fractal_octaves = 2
	s.warp.seed = int(terrain["elev_seed"]) ^ 0x3a3a
	# Volatility 0..100: how many tiles one patch of terrain spans
	# (about 400 at 0, 100 at 50, 25 at 100), on every world size.
	s._vol = float(prm.get("volatility", 50)) / 100.0
	var patch := 400.0 * pow(25.0 / 400.0, s._vol)
	var base := int(terrain["moist_seed"])
	s._patch = patch
	# Flavor = a random value per patch (cellular noise), so terrain comes in
	# distinct patches rather than stripes. Patch edges are wobbled below.
	for fl: FastNoiseLite in [s.flavor, s.flavor2]:
		fl.noise_type = FastNoiseLite.TYPE_CELLULAR
		fl.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
		fl.cellular_jitter = 1.0
		fl.fractal_type = FastNoiseLite.FRACTAL_NONE
	s.flavor.seed = base ^ 0x51
	s.flavor.frequency = 1.0 / patch
	s.flavor2.seed = base ^ 0x52
	s.flavor2.frequency = 1.6 / patch
	s.detail_e.seed = base ^ 0x53
	s.detail_e.frequency = 1.0 / (patch * 1.3)
	s.detail_m.seed = base ^ 0x54
	s.detail_m.frequency = 1.0 / (patch * 1.6)


# --- wrapping helpers -----------------------------------------------------------

## Wraps a cell into the map on wrapped axes. Cells off a hard edge stay off.
func wrap_cell(c: Vector2i) -> Vector2i:
	if wrap_x:
		c.x = posmod(c.x, w)
	if wrap_y:
		c.y = posmod(c.y, h)
	return c


func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h


## Shortest offset from a to b (crossing wrapped edges when shorter).
func delta(a: Vector2, b: Vector2) -> Vector2:
	var dx := b.x - a.x
	var dy := b.y - a.y
	if wrap_x:
		dx = fposmod(dx + w * 0.5, w) - w * 0.5
	if wrap_y:
		dy = fposmod(dy + h * 0.5, h) - h * 0.5
	return Vector2(dx, dy)


## Noise that joins up seamlessly across wrapped edges: near the seam it fades
## into the noise from the other side of the map.
func _n(n: FastNoiseLite, x: float, y: float) -> float:
	var a := n.get_noise_2d(x, y)
	var tx := 0.0
	var ty := 0.0
	if wrap_x and x > w - _blend_x:
		tx = smoothstep(0.0, 1.0, (x - (w - _blend_x)) / _blend_x)
		a = lerpf(a, n.get_noise_2d(x - w, y), tx)
	if wrap_y and y > h - _blend_y:
		ty = smoothstep(0.0, 1.0, (y - (h - _blend_y)) / _blend_y)
		var b := n.get_noise_2d(x, y - h)
		if tx > 0.0:
			b = lerpf(b, n.get_noise_2d(x - w, y - h), tx)
		a = lerpf(a, b, ty)
	return a


# --- terrain ------------------------------------------------------------------

## Fills _e (elevation), _m (moisture), _cold, _heat and _lakes for a cell.
func _climate(x: int, y: int) -> void:
	var ev := (_n(elev, x, y) + 1.0) * 0.5
	if legacy:
		var nx := (x / float(w)) * 2.0 - 1.0
		var ny := (y / float(h)) * 2.0 - 1.0
		_e = ev - pow(maxf(absf(nx), absf(ny)), 3.0) * 0.5
		_m = (moist.get_noise_2d(x, y) + 1.0) * 0.5
		_cold = 1.0 - y / float(h)
		_heat = 0.0
		_lakes = 0.0
		return
	# Hard edges sink into the sea; wrapped edges don't.
	var edge := 0.0
	if not wrap_x:
		edge = absf((x / float(w)) * 2.0 - 1.0)
	if not wrap_y:
		edge = maxf(edge, absf((y / float(h)) * 2.0 - 1.0))
	_e = ev - pow(edge, 3.0) * 0.5
	_m = (_n(moist, x, y) + 1.0) * 0.5
	_cold = absf(y / float(h) - 0.5) * 2.0 # 0 at the equator, 1 at the poles
	_heat = 0.0
	_lakes = 0.0
	_theme = ""
	if _v >= 3:
		_e += _n(detail_e, x, y) * 0.05 * _vol
		_m += _n(detail_m, x, y) * 0.30 * _vol
	if _cont:
		var r := _cont.nearest2(x, y)
		var border := r.z - r.y
		_e += 0.25 * clampf(border / (_cont_spacing * 0.5), 0.0, 1.0) - 0.12
		if border < _cont_gap:
			_e -= 1.0
	if _free_index:
		var q := _warped(x, y)
		var r := _free_index.nearest2(q.x, q.y)
		var k := clampf((r.z - r.y) / _band, 0.0, 1.0)
		if k > 0.0:
			var b: Dictionary = _bias[int(r.x)]
			_e += float(b.get("elev", 0.0)) * k
			_m += float(b.get("moist", 0.0)) * k
			_cold += float(b.get("cold", 0.0)) * k
			_heat = float(b.get("heat", 0.0)) * k
			_lakes = float(b.get("lakes", 0.0)) * k
			if k > 0.25:
				_theme = _themes[int(r.x)]


## Elevation and moisture after region and continent effects (for thresholds).
func raw(x: int, y: int) -> Vector2:
	_climate(x, y)
	return Vector2(_e, _m)


## Terrain from the noise alone (no kept regions, roads or sites).
func free_natural(x: int, y: int) -> String:
	_climate(x, y)
	if legacy:
		return biome(_e, _m, _cold, t)
	var fam := _family(x, y)
	if _v < 3:
		return _c[{"deep": "deep_water", "lake": "water", "river": "water", "beach": "sand", "desert": "sand"}.get(fam, fam)]
	return _c[_refine(fam, x, y)]


## Which kind of land a cell is: deep, water, lake, river, beach, desert,
## grass, forest, hills, mountain, swamp or snow.
func _family(x: int, y: int) -> String:
	if _e < t["deep"]:
		return "deep"
	if _e < t["water"]:
		return "water"
	if _e < t["sand"]:
		return "beach"
	if _e > t["mountain"]:
		return "mountain"
	var out: String
	if _e > t["hills"]:
		out = "hills"
	elif _cold + (_m - 0.5) * 0.12 > _snow_t: # wobbly snow line, not a ruler-straight one
		out = "snow"
	elif _m > t["swamp"] and _e < t["hills"] - 0.05:
		out = "swamp"
	elif _m > t["wet"]:
		out = "forest"
	elif _m < t["dry"] and _cold < _heat_lim + _heat:
		out = "desert"
	else:
		out = "grass"
	# Lakes and rivers cut through the land (not hill tops or beaches).
	if _lake_t - _lakes < 1.0 and _n(lake, x, y) > _lake_t - _lakes:
		return "lake"
	if _river_w > 0.0 and _e < t["hills"] + 0.02 and absf(_n(river, x, y)) < _river_w:
		return "river"
	return out


## Picks one of the 60 terrain types (see tools/terrain_art.py) inside a
## family, from warmth, wetness, the region's theme and two "flavor" noises
## whose patch size is set by the Volatility slider.
func _refine(fam: String, x: int, y: int) -> String:
	var temp := 1.0 - _cold + _heat
	var wob := _patch * 0.3
	var wx := x + _n(detail_m, x, y) * wob
	var wy := y + _n(detail_e, x, y) * wob
	var f := clampf(0.5 + _n(flavor, wx, wy) * 0.5, 0.0, 1.0)
	var g := clampf(0.5 + _n(flavor2, wy, wx) * 0.5, 0.0, 1.0)
	var waste := _theme == "wastes"
	match fam:
		"deep":
			return "pack_ice" if temp < 0.06 else "deep_water"
		"water":
			if temp < 0.12:
				return "pack_ice"
			return "reef" if temp > 0.7 and f > 0.72 else "water"
		"lake":
			if _theme == "swamp" or _m > float(t["swamp"]):
				return "murky_water"
			if waste and g > 0.6:
				return "lava"
			return "pack_ice" if temp < 0.1 else "lake"
		"river":
			return "pack_ice" if temp < 0.08 else "river"
		"beach":
			return "white_sand" if temp > 0.65 and f > 0.55 else "sand"
		"desert":
			if waste:
				if g > 0.94:
					return "lava"
				return ["scorched_earth", "cracked_earth", "ash_waste", "badlands"][mini(int(f * 4.0), 3)]
			if f < 0.4:
				return "red_desert" if temp > 0.85 and g > 0.5 else "dunes"
			if f < 0.55:
				return "red_desert" if g > 0.4 else "dunes"
			if f < 0.68:
				return "cracked_earth"
			if f < 0.8:
				return "badlands"
			return "gravel" if f < 0.9 else "salt_flats"
		"grass":
			if waste:
				return ["blight", "ash_waste", "scorched_earth", "bone_field", "obsidian_field", "crystal_field"][mini(int(f * 4.0) + (2 if g > 0.75 else 0), 5)]
			if g > 0.95:
				return "crystal_field" if f > 0.5 else "bone_field"
			if temp < 0.3:
				return "steppe" if f < 0.4 else ("moor" if f < 0.7 else "heath")
			if temp > 0.75:
				return "savanna" if f < 0.45 else ("scrubland" if f < 0.7 else ("tall_grass" if f < 0.85 else "grass"))
			if f < 0.35:
				return "grass"
			if f < 0.55:
				return "meadow"
			if f < 0.72:
				return "tall_grass"
			if f < 0.84:
				return "flower_field"
			return "heath" if g > 0.7 else "grass"
		"forest":
			if waste:
				return "dead_forest"
			if _theme == "swamp" and f > 0.6:
				return "mushroom_forest"
			if temp < 0.22:
				return "snowy_pines"
			if temp < 0.42:
				return "pine_forest" if f < 0.6 else "birch_wood"
			if temp > 0.78:
				if f < 0.25:
					return "bamboo"
				return "palm_grove" if f > 0.8 else "jungle"
			if f < 0.4:
				return "forest"
			if f < 0.6:
				return "autumn_wood"
			if f < 0.78:
				return "birch_wood"
			if f < 0.9:
				return "pine_forest"
			if g < 0.3:
				return "dead_forest"
			return "mushroom_forest" if g > 0.8 else "forest"
		"hills":
			if temp < 0.25:
				return "snowy_hills"
			if waste or f > 0.72:
				return "rocky_hills"
			if _m < 0.4 or (f > 0.55 and g < 0.4):
				return "dry_hills"
			return "highland" if f < 0.25 or g > 0.75 else "hills"
		"mountain":
			if temp < 0.3:
				return "snow_peak"
			if (waste and g > 0.6) or g > 0.97:
				return "volcano"
			if f > 0.72:
				return "crags"
			if temp > 0.7 and _m < 0.4 and g < 0.65:
				return "red_mesa"
			return "mountain"
		"swamp":
			if waste or g > 0.9:
				return "poison_bog"
			if temp > 0.78:
				return "mangrove"
			return "swamp" if f < 0.4 else ("marsh" if f < 0.7 else "bog")
		"snow":
			if f < 0.45:
				return "snow"
			if f < 0.7:
				return "tundra"
			return "snow_drifts" if f < 0.88 else "glacier"
	return "grass"


## The natural terrain letter, including kept regions, ignoring roads and sites.
func natural(x: int, y: int) -> String:
	var c := wrap_cell(Vector2i(x, y))
	for st: RegionStamp in _stamps:
		var ch := st.tile_at(self, c)
		if ch != "":
			return ch
	return free_natural(c.x, c.y)


func tile(x: int, y: int) -> String:
	var c := wrap_cell(Vector2i(x, y))
	if not inside(c):
		return ""
	if sites.has(c):
		return sites[c]
	if is_road(c):
		var n := natural(c.x, c.y)
		if _water_chars.has(n):
			return _c["bridge"]
		return _c["path"]
	return natural(c.x, c.y)


## Which region (index into the map's "regions") a cell belongs to, or -1.
func region_at(x: int, y: int) -> int:
	var c := wrap_cell(Vector2i(x, y))
	for st: RegionStamp in _stamps:
		if st.contains(self, c):
			return st.region_index
	if _free_index == null:
		return -1
	var q := _warped(c.x, c.y)
	var i := _free_index.nearest(q.x, q.y)
	return _free_ids[i] if i >= 0 else -1


## Index of the kept region covering a cell, or -1.
func stamp_at(c: Vector2i) -> int:
	for st: RegionStamp in _stamps:
		if st.contains(self, wrap_cell(c)):
			return st.region_index
	return -1


func continent_at(x: int, y: int) -> int:
	return _cont.nearest(x, y) if _cont else 0


func stamps() -> Array:
	return _stamps


## Legacy (pre-builder) biome rules, kept so old saves look the same.
static func biome(e: float, m: float, cold: float, th: Dictionary) -> String:
	if e < th["deep"]:
		return ContentDB.char_of("deep_water")
	if e < th["water"]:
		return ContentDB.char_of("water")
	if e < th["sand"]:
		return ContentDB.char_of("sand")
	if e > th["mountain"]:
		return ContentDB.char_of("mountain")
	if e > th["hills"]:
		return ContentDB.char_of("hills")
	if cold + (m - 0.5) * 0.12 > 0.86:
		return ContentDB.char_of("snow")
	if m > th["swamp"] and e < th["hills"] - 0.05:
		return ContentDB.char_of("swamp")
	if m > th["wet"]:
		return ContentDB.char_of("forest")
	if m < th["dry"] and cold < 0.4:
		return ContentDB.char_of("sand")
	return ContentDB.char_of("grass")


# --- roads ----------------------------------------------------------------------

## Roads are looked up through coarse buckets so even very long roads on
## huge maps cost nothing until you walk near them.
func _index_roads() -> void:
	for i in _roads.size():
		var a: Vector2i = _roads[i][0]
		var b: Vector2i = _roads[i][1]
		var len := maxf(1.0, Vector2(b - a).length())
		var n := int(len / (ROAD_BUCKET * 0.5)) + 1
		for k in n + 1:
			var q := Vector2(a).lerp(Vector2(b), float(k) / n)
			var bk := Vector2i(floori(q.x / ROAD_BUCKET), floori(q.y / ROAD_BUCKET))
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var key := _wrap_bucket(bk + Vector2i(dx, dy))
					var arr: PackedInt32Array = _road_buckets.get(key, PackedInt32Array())
					if arr.is_empty() or arr[arr.size() - 1] != i:
						arr.append(i)
					_road_buckets[key] = arr


func _wrap_bucket(bk: Vector2i) -> Vector2i:
	var nbx := ceili(float(w) / ROAD_BUCKET)
	var nby := ceili(float(h) / ROAD_BUCKET)
	if wrap_x:
		bk.x = posmod(bk.x, nbx)
	if wrap_y:
		bk.y = posmod(bk.y, nby)
	return bk


func is_road(c: Vector2i) -> bool:
	if _roads.is_empty():
		return false
	var bk := Vector2i(c.x / ROAD_BUCKET, c.y / ROAD_BUCKET)
	if not _road_cells.has(bk):
		if _road_cells.size() > 256:
			_road_cells.clear()
		var cells := {}
		var box := Rect2i(bk * ROAD_BUCKET, Vector2i(ROAD_BUCKET, ROAD_BUCKET))
		for i: int in _road_buckets.get(bk, PackedInt32Array()):
			var a: Vector2i = _roads[i][0]
			var b: Vector2i = _roads[i][1]
			var steps := absi(b.x - a.x) + absi(b.y - a.y)
			for k in steps + 1:
				var q := wrap_cell(road_cell(a, b, k))
				if box.has_point(q):
					cells[q] = true
		_road_cells[bk] = cells
	return (_road_cells[bk] as Dictionary).has(c)


## Cell number k of a road from a to b: a staircase where every step is a
## 4-way neighbor of the last (so you can walk it without diagonals).
static func road_cell(a: Vector2i, b: Vector2i, k: int) -> Vector2i:
	var dx := b.x - a.x
	var dy := b.y - a.y
	var steps := absi(dx) + absi(dy)
	if steps == 0:
		return a
	var kx := int(round(float(k) * absi(dx) / steps))
	return Vector2i(a.x + signi(dx) * kx, a.y + signi(dy) * (k - kx))


static func road_cells(a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	for k in absi(b.x - a.x) + absi(b.y - a.y) + 1:
		out.append(road_cell(a, b, k))
	return out
