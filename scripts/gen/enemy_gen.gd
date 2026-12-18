class_name EnemyGen
extends RefCounted
## Generates the bestiary: enemies from every family in
## data/enemy_families.json (humans, beasts, undead, oozes, dragons, ...),
## spread over level tiers so the world gets harder further from the castle.
## Each enemy also gets a sprite seed; EnemySpriteGen draws it from that.

const TIERS := 5


static func generate(gd: GameData, rng: RandomNumberGenerator, opts: Dictionary) -> void:
	# 0 = automatic: bigger worlds get a bigger bestiary (30 for small, 80 for giant).
	var count: int = opts.get("enemies", 0)
	if count <= 0:
		var k := maxf(1.0, float(opts.get("world_width", 128)) / 128.0)
		count = 30 + int(round(10.0 * log(k) / log(2.0)))
	var fam_data := ContentDB.enemy_families()
	var families: Array = fam_data["families"]
	var elements: Array = fam_data["elements"]
	var names := NameGen.new(rng)
	var enemies: Array = []
	var used_names := {}

	# Make sure every family shows up at least once, then fill randomly.
	var family_order: Array = SeedUtil.shuffle(rng, families)
	for i in count:
		var fam: Dictionary = family_order[i] if i < family_order.size() else SeedUtil.pick(rng, families)
		var tier := clampi(int(float(i) / count * TIERS), 0, TIERS - 1)
		var e := make_enemy(rng, names, fam, elements, tier, used_names)
		e["id"] = "enemy_%d" % i
		enemies.append(e)
	enemies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["level"] < b["level"])
	gd.data["enemies"] = enemies


## Builds one enemy. Public so the builder can roll a single new enemy.
static func make_enemy(rng: RandomNumberGenerator, names: NameGen, fam: Dictionary, elements: Array, tier: int, used_names: Dictionary = {}) -> Dictionary:
	var element: Dictionary = elements[0] if rng.randf() < 0.35 else SeedUtil.pick(rng, elements)
	var level := tier * 6 + rng.randi_range(1, 6)
	var name := ""
	for _try in 12:
		if rng.randf() < 0.15:
			name = names.make("monster") # a fully made-up creature name
		else:
			name = "%s %s" % [SeedUtil.pick(rng, element["adjectives"]), SeedUtil.pick(rng, fam["nouns"])]
		if not used_names.has(name):
			break
	used_names[name] = true

	var m: Dictionary = fam["stats"]
	var curve := 1.0 + level * 0.35
	var stats := {
		"hp": int(round((8 + level * 6) * float(m["hp"]) * rng.randf_range(0.85, 1.15))),
		"mp": int(round((level * 2) * float(m["mp"]) * rng.randf_range(0.8, 1.2))),
		"atk": int(round(4 * curve * float(m["atk"]) * rng.randf_range(0.9, 1.1))),
		"def": int(round(3 * curve * float(m["def"]) * rng.randf_range(0.9, 1.1))),
		"agi": int(round(3 * curve * float(m["agi"]) * rng.randf_range(0.9, 1.1))),
	}
	# Plain (no element) enemies get a natural color scheme instead of grey.
	var palette: Array = element["palette"]
	if element["id"] == "none":
		palette = SeedUtil.pick(rng, ContentDB.enemy_families().get("natural_palettes", [palette]))
	var abilities: Array = SeedUtil.shuffle(rng, fam["abilities"]).slice(0, rng.randi_range(1, 2))
	if element["id"] != "none":
		abilities.append("%s Strike" % (element["id"] as String).capitalize())
	return {
		"id": "",
		"name": name,
		"family": fam["id"],
		"level": level,
		"tier": tier,
		"element": element["id"],
		"weakness": element.get("weak", SeedUtil.pick(rng, ["fire", "ice", "thunder", "light"])),
		"stats": stats,
		"abilities": abilities,
		"xp": int(level * level * 0.8 + 3),
		"gold": int(level * rng.randf_range(1.5, 3.5) + 2),
		"habitats": fam["habitats"],
		"sprite": {"shape": fam["shape"], "seed": rng.randi(), "palette": palette},
		"description": "A %s %s of level %d." % [str(element["id"]) if element["id"] != "none" else "common", (fam["label"] as String).to_lower(), level],
	}
