class_name GameGenerator
extends RefCounted
## The one-click "make me a whole new game" button lives here.
##
## generate(seed) runs every section generator in order. Each section gets
## its own seed (stored in meta.section_seeds), so you can re-roll just one
## part, e.g. reroll(gd, "enemies"), and everything that depends on it is
## rebuilt while the rest of the game stays exactly as it was.

const GENERATOR_VERSION := 1

## Section order matters: later sections read what earlier ones made.
const SECTIONS := ["lore", "world", "enemies", "characters", "towns", "dungeons", "quests", "encounters"]

## What must be rebuilt when a section changes.
const DEPENDENTS := {
	"lore": ["world", "characters", "towns", "quests"],
	"world": ["towns", "dungeons", "quests", "encounters"],
	"enemies": ["towns", "dungeons", "quests", "encounters"],
	"characters": ["towns", "quests"],
	"towns": ["quests"],
	"dungeons": ["quests", "encounters"],
	"quests": [],
	"encounters": [],
}

## Options not given fall back to WorldOptions.defaults(), except the size:
## a plain generate(seed) makes a Small 128x128 world.
## towns/caves/enemies/regions 0 = pick automatically from the world size.
## options.keep_regions = kept regions (see RegionStamp) to build around.
const DEFAULT_OPTIONS := {
	"size_preset": "Small",
	"world_width": 128,
	"world_height": 128,
}


static func generate(game_seed: int, opts: Dictionary = {}) -> GameData:
	var base := DEFAULT_OPTIONS.duplicate()
	base.merge(opts, true)
	var o := WorldOptions.complete(base)
	var gd := GameData.empty(game_seed)
	gd.data["meta"]["generator_version"] = GENERATOR_VERSION
	gd.data["meta"]["options"] = o
	for section: String in SECTIONS:
		gd.data["meta"]["section_seeds"][section] = SeedUtil.derive(game_seed, section)
	for section: String in SECTIONS:
		run_section(gd, section)
	return gd


## Re-rolls one section with a new seed (random if none is given), then
## rebuilds the sections that depend on it.
static func reroll(gd: GameData, section: String, new_seed: int = -1) -> void:
	if new_seed < 0:
		new_seed = SeedUtil.random_seed()
	gd.data["meta"]["section_seeds"][section] = new_seed
	var todo := {section: true}
	for dep: String in DEPENDENTS.get(section, []):
		todo[dep] = true
	for s: String in SECTIONS:
		if todo.has(s):
			run_section(gd, s)


static func run_section(gd: GameData, section: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(gd.data["meta"]["section_seeds"][section])
	var o: Dictionary = WorldOptions.complete(gd.data["meta"].get("options", DEFAULT_OPTIONS))
	match section:
		"lore": LoreGen.generate(gd, rng)
		"world":
			_clear_maps(gd)
			WorldGen.generate(gd, rng, o)
		"enemies": EnemyGen.generate(gd, rng, o)
		"characters": CharacterGen.generate(gd, rng, o)
		"towns": TownGen.generate(gd, rng, o)
		"dungeons": DungeonGen.generate(gd, rng, o)
		"quests": QuestGen.generate(gd, rng, o)
		"encounters": EncounterGen.generate(gd, rng, o)
		_: push_error("Unknown section: " + section)


static func _clear_maps(gd: GameData) -> void:
	gd.data["maps"] = {}
