class_name RegionStamp
extends RefCounted
## A kept region: the exact land of a region you locked (or saved to your
## library), carried into a newly generated world at the same spot or a new
## one. Nothing is stored tile by tile, so this works for regions thousands of
## tiles wide: a stamp keeps the recipe of the world it came from and the
## region's place in it, and works the tiles out again when needed.
##
## Stamp dictionary (also the region library file format):
##   name, theme, difficulty   - carried over to the new world
##   src      - recipe of the source world (size, wrap, terrain, region centers)
##   region   - which region of src this is
##   radius   - how far from its center the region may reach
##   sites    - towns and caves inside it: {kind, name, dx, dy} from the center
##   edits    - hand-painted tiles: {"dx,dy": letter}
##   keep_at  - "same" (same coordinates) or "move" (somewhere new)

const FORMAT := "dquest-region"

var data: Dictionary
var src: WorldSampler
var center := Vector2i.ZERO # in the source world
var dest := Vector2.ZERO # center in the world it is placed in
var radius := 0.0
var region := 0
var region_index := 0 # index in the destination world's regions
var edits: Dictionary = {} # Vector2i offset -> letter


static func runtime(stamp: Dictionary, p_dest: Vector2, p_region_index: int) -> RegionStamp:
	if not stamp.has("src"):
		return null
	var rs := RegionStamp.new()
	rs.data = stamp
	rs.src = WorldSampler.for_map(stamp["src"])
	rs.region = int(stamp["region"])
	var r: Dictionary = stamp["src"]["regions"][rs.region]
	rs.center = Vector2i(int(r["x"]), int(r["y"]))
	rs.dest = p_dest
	rs.radius = float(stamp["radius"])
	rs.region_index = p_region_index
	for k: String in stamp.get("edits", {}):
		var parts := k.split(",")
		rs.edits[Vector2i(int(parts[0]), int(parts[1]))] = stamp["edits"][k]
	return rs


## Offset from this region's center to a cell of the world it is placed in,
## or Vector2i.MAX when the cell is not part of the region.
func offset_of(world: WorldSampler, c: Vector2i) -> Vector2i:
	var d := world.delta(dest, Vector2(c))
	if d.length_squared() > radius * radius:
		return Vector2i.MAX
	var off := Vector2i(roundi(d.x), roundi(d.y))
	var q := src.wrap_cell(center + off)
	if not src.inside(q) or src.region_at(q.x, q.y) != region:
		return Vector2i.MAX
	return off


func contains(world: WorldSampler, c: Vector2i) -> bool:
	return offset_of(world, c) != Vector2i.MAX


## The kept tile at a cell of the destination world, or "" if not ours.
func tile_at(world: WorldSampler, c: Vector2i) -> String:
	var off := offset_of(world, c)
	if off == Vector2i.MAX:
		return ""
	if edits.has(off):
		return edits[off]
	var q := src.wrap_cell(center + off)
	return src.natural(q.x, q.y)


## Builds a stamp from region number i of a generated overworld map.
static func make(map: Dictionary, i: int) -> Dictionary:
	var r: Dictionary = map["regions"][i]
	var out: Dictionary
	if r.has("stamp"):
		# Already a kept region: reuse its recipe so stamps never nest deeper.
		out = (r["stamp"] as Dictionary).duplicate(true)
	else:
		var sampler := WorldSampler.for_map(map)
		var w := int(map["width"])
		var h := int(map["height"])
		var c := Vector2(float(r["x"]), float(r["y"]))
		var radius := sqrt(float(w) * h / maxf(1.0, map["regions"].size())) * 1.5
		var src_regions: Array = []
		for rr: Dictionary in map["regions"]:
			var e := {"x": int(rr["x"]), "y": int(rr["y"]), "theme": rr.get("theme", "plains")}
			if rr.has("stamp"):
				var reach := float(rr["stamp"].get("radius", 0)) + radius
				if sampler.delta(c, Vector2(float(rr["x"]), float(rr["y"]))).length() <= reach:
					e["stamp"] = rr["stamp"]
				else:
					e["far"] = true
			src_regions.append(e)
		var terrain: Dictionary = (map["terrain"] as Dictionary).duplicate(true)
		out = {
			"format": FORMAT,
			"src": {"width": w, "height": h, "wrap": map.get("wrap", "border"), "shape": map.get("shape", "continuous"),
				"terrain": terrain, "regions": src_regions, "roads": [], "sites": []},
			"region": i,
			"radius": int(radius),
			"sites": [],
			"edits": {},
		}
		var ci := Vector2i(int(r["x"]), int(r["y"]))
		for s: Dictionary in map.get("sites", []):
			if s["kind"] != "town" and s["kind"] != "cave":
				continue
			if sampler.region_at(int(s["x"]), int(s["y"])) == i:
				var d := sampler.delta(Vector2(ci), Vector2(int(s["x"]), int(s["y"])))
				out["sites"].append({"kind": s["kind"], "name": s["name"], "dx": int(d.x), "dy": int(d.y)})
		for k: String in map.get("overrides", {}):
			var parts := k.split(",")
			var p := Vector2i(int(parts[0]), int(parts[1]))
			if sampler.region_at(p.x, p.y) == i:
				var d := sampler.delta(Vector2(ci), Vector2(p))
				out["edits"]["%d,%d" % [int(d.x), int(d.y)]] = map["overrides"][k]
	out["name"] = r.get("name", "Region")
	out["theme"] = r.get("theme", "plains")
	out["difficulty"] = int(r.get("difficulty", 1))
	out["keep_at"] = r.get("keep_at", "same")
	out["x"] = int(r["x"])
	out["y"] = int(r["y"])
	return out


## JSON turns numbers into floats; turn the ones used as ints back.
static func fix_types(stamp: Dictionary) -> void:
	for k in ["region", "radius", "difficulty", "x", "y"]:
		if stamp.has(k):
			stamp[k] = int(stamp[k])
	for s: Dictionary in stamp.get("sites", []):
		s["dx"] = int(s["dx"])
		s["dy"] = int(s["dy"])
	var src: Dictionary = stamp.get("src", {})
	if src.is_empty():
		return
	src["width"] = int(src["width"])
	src["height"] = int(src["height"])
	GameData.fix_terrain_types(src["terrain"])
	for rr: Dictionary in src["regions"]:
		rr["x"] = int(rr["x"])
		rr["y"] = int(rr["y"])
		if rr.has("stamp"):
			fix_types(rr["stamp"])
