class_name LoreGen
extends RefCounted
## Generates the world's lore: name, summary, history eras, factions,
## deities, the villain and a prophecy. Text comes from data/lore_templates.json.


static func generate(gd: GameData, rng: RandomNumberGenerator) -> void:
	var names := NameGen.new(rng)
	var tpl := ContentDB.lore_templates()
	var words: Dictionary = tpl["words"]

	var world_name := names.place()
	var capital := names.place()
	var villain := names.make("dark")
	var founder := names.person()
	var faction_names: Array = []
	var factions: Array = []
	for i in rng.randi_range(2, 4):
		var fname := "%s of the %s" % [SeedUtil.pick(rng, words["faction_kind"]), SeedUtil.pick(rng, words["faction_trait"])]
		if fname in faction_names:
			continue
		faction_names.append(fname)
		factions.append({
			"name": fname,
			"leader": names.person(),
			"stance": SeedUtil.pick(rng, ["ally", "neutral", "rival", "secretive"]),
		})
	var deities: Array = []
	for i in rng.randi_range(2, 3):
		deities.append({"name": names.make("holy"), "domain": SeedUtil.pick(rng, words["deity_domain"])})

	var calamity: String = SeedUtil.pick(rng, words["calamity"])
	var fill := {
		"world": world_name,
		"capital": capital,
		"villain": villain,
		"villain_title": SeedUtil.pick(rng, words["villain_title"]),
		"founder": founder,
		"artifact": SeedUtil.pick(rng, words["artifact"]),
		"artifact_adj": SeedUtil.pick(rng, words["artifact_adj"]),
		"calamity": calamity,
		"calamity_cap": calamity.capitalize(),
		"faction": factions[0]["name"] if not factions.is_empty() else "Old Guard",
		"town_a": names.place(),
		"town_b": names.place(),
		"hero_mark": SeedUtil.pick(rng, words["hero_mark"]),
	}

	var eras: Array = []
	for line: String in tpl["eras"]:
		var text := line.format(fill)
		var split := text.find(": ")
		eras.append({"name": text.substr(0, split), "text": text.substr(split + 2)})

	gd.data["lore"] = {
		"world_name": world_name,
		"capital": capital,
		"summary": (SeedUtil.pick(rng, tpl["summary"]) as String).format(fill),
		"eras": eras,
		"factions": factions,
		"deities": deities,
		"villain": {"name": villain, "title": fill["villain_title"]},
		"artifact": "%s %s" % [fill["artifact_adj"], fill["artifact"]],
		"hero_mark": fill["hero_mark"],
		"prophecy": (SeedUtil.pick(rng, tpl["prophecy"]) as String).format(fill),
		# Names the world generator should reuse for towns so lore and map agree.
		"named_places": [fill["town_a"], fill["town_b"]],
	}
	gd.data["meta"]["title"] = "The %s of %s" % [SeedUtil.pick(rng, ["Legend", "Saga", "Quest", "Chronicle", "Ballad"]), world_name]
