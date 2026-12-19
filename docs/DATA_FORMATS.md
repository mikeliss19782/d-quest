# Data formats

A whole game is one JSON object (`GameData.data`). Saved games live in the user data
folder under `games/` (title screen → **Open Save Folder**).

```jsonc
{
  "format": "dquest-game",
  "version": 1,
  "meta": {
    "title": "The Chronicle of Dunburg",
    "seed": 12345,                    // the one number that rebuilds everything
    "section_seeds": {"lore": 123, "world": 456, ...},  // one per generator section
    "generator_version": 1,
    "options": {"size_preset": "Large", "world_width": 1024, "world_height": 1024, "shape": "continuous",
                "edges": "globe", "water": 44, "regions": 0, "towns": 0, "caves": 0, "enemies": 0, ...,
                "keep_regions": [ /* kept regions, see "Kept regions" below */ ]},
                // every key is listed in scripts/core/world_options.gd; 0 = automatic from size
    "saved_at": "2026-12-18T21:56:00"
  },
  "world": {"start": {"map": "overworld", "x": 64, "y": 65}},
  "save":  {"map": "town_2", "x": 13, "y": 10},   // only after saving in-game
  "lore": { ... },
  "characters": [ ... ],
  "enemies": [ ... ],
  "items": [ ... ],
  "maps": { "overworld": { ... }, "town_1": { ... }, ... },
  "quests": [ ... ]
}
```

## Maps

```jsonc
{
  "id": "town_1",
  "name": "Fenreach",
  "type": "overworld" | "town" | "castle" | "dungeon",
  "width": 26, "height": 20,
  "rows": ["tttttt...", "t......t", ...],   // one string per row, one letter per tile
                                           // (overworlds over 256x256 have no rows, see below)
  "warps": [{"x": 10, "y": 4, "target_map": "cave_6", "tx": 12, "ty": 25}],
  "npcs": [ ... ],
  "entry": {"x": 13, "y": 18},             // where you arrive from the overworld
  "exit": {"map": "overworld", "x": 40, "y": 22} | null,  // walking off the edge goes here
  // overworld only
  "wrap": "globe" | "torus" | "border",    // globe = east/west edges join; torus = all edges join
  "shape": "continuous" | "continents",
  "terrain": {"v": 2, "elev_seed": 123, "moist_seed": 456, "river_seed": 7, "lake_seed": 8,
              "params": {"land_scale": 100, "coast": 50, "snow": 30, "heat": 50, "rivers": 35, "lakes": 25},
              "continents": [[x, y], ...],  // continent centers (shape "continents")
              "thresholds": {"deep": 0.41, ...}},
  "regions": [{"id": "region_0", "name": "Crashell Swamp", "theme": "swamp", "x": 400, "y": 120,
               "difficulty": 12, "locked": false, "keep_at": "same" | "move",
               "stamp": { ... }}],         // stamp only on kept regions
                                           // a tile belongs to the region whose center is nearest
  "roads": [[x1, y1, x2, y2], ...],        // straight-ish roads between sites (on wrapped maps
                                           // the end may be past the edge, e.g. x2 = width + 5)
  "overrides": {"120,45": "T"},            // hand edits, "x,y": tile letter
  "sites": [{"map": "town_1", "kind": "town", "name": "Fenreach", "x": 40, "y": 22}],
                                           // kind "shrine" = warp shrine between continents (no sub map)
  "encounter_zones": [{"tier": 0, "enemies": ["enemy_0", ...]}],  // tier from the region's danger rank
  // dungeon only
  "depth": 1,
  "encounters": ["enemy_7", ...]
}
```

Tile letters come from `data/tiles.json`:

| Letter | Tile | | Letter | Tile |
| --- | --- | --- | --- | --- |
| `~` | deep water | | `_` | dirt path |
| `w` | water | | `#` | stone wall |
| `:` | sand | | `,` | wood floor |
| `.` | grass | | `R` | roof |
| `f` | forest | | `D` | door |
| `h` | hills | | `o` | cave floor |
| `M` | mountain | | `X` | cave wall |
| `s` | swamp | | `<` | stairs up |
| `*` | snow | | `c` | shop counter |
| `T` | town | | `'` | flowers |
| `C` | castle | | `t` | tree |
| `V` | cave | | `=` | bridge |

### Big overworlds

A tile is looked up in this order: `overrides`, then `rows` (if the map has them), then the
terrain recipe. The recipe is seeded noise (`terrain`), plus `roads` drawn on top (path on
land, bridge over water), plus the `sites`. This is how a 4096×4096 world fits in about
1 MB. In-game, big maps are drawn in 32×32 tile chunks around the hero.

Warps fire when you step onto their tile. Arriving on a warp tile does not fire it,
so you can step off and back on.

## NPCs

```jsonc
{
  "id": "npc_3", "name": "Belra", "x": 5, "y": 7,
  "sprite": 2,                  // row in assets/sprites/people.png
  "role": "villager" | "king" | "guard" | "sage" | "boss" | "shop:inn" | "shop:items" | ...,
  "dialog": ["First page.", "Second page."],   // BBCode like [color=#f8b800]..[/color] works
  "wander": true,
  "quest": "side_0",            // quest this NPC gives, or ""
  "enemy": "enemy_12"           // bosses only: which enemy they are
}
```

## Enemies

```jsonc
{
  "id": "enemy_4", "name": "Frost Ghoul",
  "family": "undead", "level": 9, "tier": 1,
  "element": "ice", "weakness": "fire",
  "stats": {"hp": 70, "mp": 16, "atk": 17, "def": 14, "agi": 9},
  "abilities": ["Drain Life", "Ice Strike"],
  "xp": 67, "gold": 25,
  "habitats": ["swamp", "cave_floor", "snow"],     // tile ids where it appears
  "sprite": {"shape": "humanoid", "seed": 99887, "palette": ["#0058f8", "#3cbcfc", "#a4e4fc"]},
  "description": "..."
}
```

`sprite.shape` is one of `humanoid, beast, ooze, dragon, insect, elemental, plant,
construct, spirit`. Change `sprite.seed` to get a different look; change `palette`
(dark, mid, light) to recolor.

## Characters

```jsonc
{"id": "hero", "name": "Zeldais", "role": "hero" | "party" | "king" | "sage" | "villain",
 "class": "Hero", "level": 1, "stats": {...}, "spells": ["Heal"], "sprite": 0, "bio": "..."}
```

## Quests

```jsonc
{
  "id": "main", "name": "The Sunlit Harp", "type": "main" | "side",
  "giver": "king", "giver_map": "town_2",
  "steps": [
    {"kind": "talk",    "map": "castle_0", "npc": "king", "text": "..."},
    {"kind": "defeat",  "map": "cave_8", "npc": "guardian", "text": "..."},
    {"kind": "obtain",  "item": "artifact", "text": "..."},
    {"kind": "hunt",    "enemy": "enemy_3", "count": 4, "text": "..."},
    {"kind": "deliver", "map": "town_4", "text": "..."}
  ],
  "reward": {"gold": 80, "text": "80 gold"}
}
```

## Lore

```jsonc
{
  "world_name": "Dunburg", "capital": "Siliwick",
  "summary": "...", "prophecy": "...", "hero_mark": "...",
  "eras": [{"name": "The Age of ...", "text": "..."}],
  "factions": [{"name": "Order of the Raven", "leader": "...", "stance": "ally"}],
  "deities": [{"name": "Solara", "domain": "the sun"}],
  "villain": {"name": "Xermor", "title": "the Iron Prophet"},
  "artifact": "Sunlit Harp",
  "named_places": ["...", "..."]   // town names the lore mentions; the world uses them
}
```


## Kept regions (and the region library)

A locked region, or one saved to the library (`library/regions/*.json` in the user data
folder), is a "stamp": the recipe of the world it came from plus which region it was, so its
exact land can be rebuilt anywhere without storing tiles.

```jsonc
{
  "format": "dquest-region",
  "name": "Crashell Swamp", "theme": "swamp", "difficulty": 12,
  "src": {"width": 1024, "height": 1024, "wrap": "globe", "shape": "continuous",
          "terrain": { ... }, "regions": [{"x": 400, "y": 120, "theme": "swamp"}, ...]},
  "region": 3,                 // which of src.regions this is
  "radius": 380,               // how far from its center it can reach
  "sites": [{"kind": "town", "name": "Mirefall", "dx": 12, "dy": -40}],  // offsets from the center
  "edits": {"0,5": "T"},       // hand-painted tiles, as offsets from the center
  "keep_at": "same" | "move",
  "x": 400, "y": 120           // where its center goes in the new world
}
```

## Battle rules and the party

Battle settings (builder → **Battle**) are stored under `battle_rules`; missing keys use the
defaults in `scripts/battle/battle_rules.gd`. Spells, battle items and enemy ability effects
are in `data/battle.json`.

```jsonc
"battle_rules": {
  "view_first_person": 50, "view_side": 30, "view_back": 20,  // shares of battles per camera view
  "view_order": "random" | "rotate",
  "encounter_rate": 100, "max_foes": 4, "xp_rate": 100, "gold_rate": 100, "run_chance": 50,
  "death_gold": 50, "death_xp": 0, "death_items": 0,          // % lost when the whole party falls
  "death_return": "church" | "inn" | "castle"
},
"party": {                                   // created on the first step into the world
  "members": [{"id": "hero", "hp": 22, "mp": 7, "xp": 0, "status": {"poison": true}}],
  "gold": 60, "inventory": {"bitterleaf": 4},
  "last_town": "town_2", "defeated": ["cave_3:guardian"], "battles": 12
}
```

Enemies may also carry `"drops": [{"item": "blue_draught", "chance": 0.1}]`; without it, a
win has a 1 in 8 chance of a random item.
