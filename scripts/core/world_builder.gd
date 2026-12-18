class_name WorldBuilder
extends RefCounted
## The builder's actions that change a whole world, kept apart from the
## screens so they can be tested: rebuild with new settings, reroll while
## keeping locked regions, and drop in regions from the library.


## Builds the world again from its options with the given seed. Locked
## regions (and any extra kept regions) are carried over exactly; everything
## else is generated fresh around them.
static func rebuild(gd: GameData, new_seed: int, keep_locked: bool = true, extra: Array = []) -> GameData:
	var o: Dictionary = (gd.data["meta"].get("options", {}) as Dictionary).duplicate(true)
	var stamps: Array = []
	var ow := gd.get_map("overworld")
	if keep_locked and not ow.is_empty():
		for i in ow.get("regions", []).size():
			if ow["regions"][i].get("locked", false):
				stamps.append(RegionStamp.make(ow, i))
	stamps.append_array(extra)
	o["keep_regions"] = stamps
	var out := GameGenerator.generate(new_seed, o)
	out.path = gd.path
	return out


## Same seed, new settings (sliders changed in the World panel).
static func apply_options(gd: GameData, opts: Dictionary) -> GameData:
	var copy := GameData.new()
	copy.data = gd.data.duplicate(true)
	copy.data["meta"]["options"] = opts.duplicate(true)
	copy.path = gd.path
	return rebuild(copy, gd.get_seed())


## Adds a region from the library ("same" spot or "move" to a new one) and
## rebuilds the world around it, keeping the seed and the locked regions.
static func add_kept_region(gd: GameData, stamp: Dictionary, keep_at: String) -> GameData:
	var st := stamp.duplicate(true)
	st["keep_at"] = keep_at
	return rebuild(gd, gd.get_seed(), true, [st])


static func count_locked(gd: GameData) -> int:
	var n := 0
	for r: Dictionary in gd.get_map("overworld").get("regions", []):
		n += 1 if r.get("locked", false) else 0
	return n
