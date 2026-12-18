# D-Quest Builder

An original retro (8-bit, NES / Genesis era) JRPG **and** a game builder, made in
[Godot 4](https://godotengine.org). The headline feature: press one button and get
a whole new game — world map, towns, caves, lore, heroes, monsters of every kind
and quests — all generated from a single seed number and all editable by hand.

![Title screen and a generated world's preview card](docs/screenshots/title.png)
![Overworld and a generated town](docs/screenshots/world.png)
![A generated monster and the bestiary](docs/screenshots/monsters.png)
![Overview of a generated Giant 4096x4096 world: red dots are towns, black dots are caves](docs/screenshots/giant_world_map.png)

> This is the **foundation mockup** (step 1). **All graphics are placeholders**: the tiles,
> people, monsters and windows will be redrawn and refined once the game itself is
> finished. Battles, the map painter and the lore editor come in the next steps.
> See [Roadmap](#roadmap).

## How to run it (no experience needed)

1. **Install Godot 4.4** (free): go to <https://godotengine.org/download>, pick your
   system, and download the standard version (not the .NET one). On Windows it's a
   zip with one `.exe` inside; unzip it anywhere and double-click it. No installer.
2. **Get this project onto your computer:** on the GitHub page of this repository,
   click the green **Code** button, then **Download ZIP**, and unzip it somewhere
   easy to find (like your Documents folder).
3. **Open it in Godot:** in the Godot window that appears (the Project Manager),
   click **Import**, browse to the unzipped folder, select the `project.godot` file,
   and click **Import & Edit**. The first time, Godot takes a few seconds to prepare
   the images and font.
4. **Play:** press **F5** (or the ▶ button at the top right of the editor).
5. **Stop and go back to editing:** press **F8** in Godot, close the game window, or pick
   **Quit Game** from the in-game menu (Esc or right-click opens it).

### Controls

| Key | Mouse | What it does |
| --- | --- | --- |
| Arrow keys or WASD | Click a spot on the map | Walk (clicking walks you there) |
| Z, Enter or Space | Left-click | Talk, confirm, pick a menu option, next line of text |
| X or Esc | Right-click | Back; on the map it opens the menu (Codex, Save, Title Screen, Quit Game) |
| C or Tab | MENU button, then Codex | Open the Codex (lore, history, characters, bestiary, quests) |

Click a person standing next to you (or across a shop counter) to talk to them.

### What you can do right now

- **World Size** on the title screen picks how big the next world is: Small (128×128),
  Medium (512), Large (1024, the default), Huge (2048) or Giant (4096×4096, about 1000
  times the area of Small). Bigger worlds get more towns, caves, monsters and quests
  (a Giant world has about 160 towns, 96 caves and 80 kinds of monster), all joined
  by roads and bridges so everything can be reached on foot.
- **New Random World** on the title screen builds a fresh game in seconds (about 2 seconds
  for Giant) and shows you its title, story hook, hero and villain. **Roll Again** until
  you like one, then **Begin Adventure**.
- **Enter a Seed** rebuilds a world you liked: the same seed always makes the same game.
  The seed is shown on the preview card and in the Codex.
- Walk the overworld, enter the castle, towns and caves, talk to people (shopkeepers
  across their counters), meet the sage, find cave guardians, and bump into random
  monsters (a preview of the enemy for now; the battle screen is step 3).
- **Save** from the field menu; **Continue** on the title screen picks up where you left off.

## Editing a game by hand

Every generated game is saved as a readable JSON file. On the title screen choose
**Open Save Folder** to see them (`last.json` is the most recent). Open one in any text
editor and change names, dialog, enemy stats or even map tiles: each map row is a line
of letters, one per tile (`.` grass, `f` forest, `~` sea, `T` town and so on; see
[`data/tiles.json`](data/tiles.json)). Worlds bigger than 256×256 don't list every tile
(that would be millions of letters); their terrain is rebuilt from the seed, and hand
changes go in the overworld's `"overrides"` list instead. Then use **Continue** to play your edited version.
The full file layout is described in [docs/DATA_FORMATS.md](docs/DATA_FORMATS.md).

You can also change what the generators produce without touching code:

| File | Controls |
| --- | --- |
| [`data/enemy_families.json`](data/enemy_families.json) | Monster families (human, beast, undead, ooze, dragonkin, vermin, elemental, demon, plant, construct, spirit, aquatic), their names, stats, abilities, habitats, elements and colors |
| [`data/name_parts.json`](data/name_parts.json) | Syllables for place, person, monster, dark and holy names |
| [`data/lore_templates.json`](data/lore_templates.json) | Story templates and word lists for summaries, history and prophecies |
| [`data/tiles.json`](data/tiles.json) | Tile types: letter, picture, walkable or not, encounter rate |

### Swapping in your own art

The placeholder art lives in `assets/`. Replace `assets/tiles/overworld.png` (16×16
tiles, 8 per row, in the order listed in `data/tiles.json`) or
`assets/sprites/people.png` (one character per row: down, down, left, left, right,
right, up, up). `tools/make_placeholder_art.py` is the script that drew the placeholders.
Monster sprites are generated from each enemy's `sprite` data, so every new world gets
new monsters.

## How it's built

```
project.godot          Godot project settings (320x240 retro screen, scaled up)
scenes/main.tscn       Entry scene
scripts/core/          GameData (the save format), WorldSampler (on-demand terrain), ContentDB, SeedUtil
scripts/gen/           The generators, one per part of the game
scripts/world/         The walking scene (maps, hero, NPCs, warps, encounters)
scripts/ui/            Title screen, menus, dialog box, Codex, retro theme
data/                  Hand-editable content used by the generators
assets/                Placeholder pixel art and the pixel font
tests/run_tests.gd     Automatic checks for the generators
tools/                 Art script and a map/monster preview renderer
```

`GameGenerator.generate(seed)` runs the sections in order: lore, world, enemies,
characters, towns, dungeons, quests, encounters. Each section has its own seed, so
`GameGenerator.reroll(game, "enemies")` re-rolls just the monsters (and what depends
on them) while keeping the world and lore the same. That is the hook the builder
screens will use for "re-roll this part" buttons.

### Running the checks

From the project folder, with Godot on your PATH:

```
godot --headless --import
godot --headless --script res://tests/run_tests.gd
godot --headless --script res://tools/render_preview.gd -- 12345 1024   # map/monster PNGs (seed, size)
```

## Roadmap

1. **Foundation** (this): data formats, seeded generators, placeholder art, walkable world.
2. **Playable mockup polish:** building interiors, treasure chests, inns and shops that work.
3. **Battle screen:** first-person view, command menu (Fight, Spell, Item, Run), turn logic.
4. **Builder mode:** in-game map painter, warp editor, lore/enemy/quest editors, per-section re-roll buttons.
5. **Bigger generators:** ships and airships, multi-floor dungeons, regional themes, richer quests.
6. **Art pass:** replace the placeholder graphics, add music and sound.

## Credits

- Font: [Press Start 2P](https://fonts.google.com/specimen/Press+Start+2P) by CodeMan38,
  SIL Open Font License (see `assets/fonts/OFL.txt`).
- All names, art and text are original or procedurally generated.
