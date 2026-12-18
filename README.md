# D-Quest Builder

An original retro (8-bit, NES / Genesis era) JRPG **and** a game builder, made in
[Godot 4](https://godotengine.org). The headline feature: press one button and get
a whole new game — world map, towns, caves, lore, heroes, monsters of every kind
and quests — all generated from a single seed number and all editable by hand.

![Title screen and a generated world's preview card](docs/screenshots/title.png)
![Overworld and a generated town](docs/screenshots/world.png)
![A generated monster and the bestiary](docs/screenshots/monsters.png)
![Overview of a generated Giant 4096x4096 world: red dots are towns, black dots are caves](docs/screenshots/giant_world_map.png)

> This is an early **mockup**. **All graphics are placeholders**: the tiles, people,
> monsters and windows will be redrawn and refined once the game itself is finished.
> The world builder's first screens (world size, shape and regions) are in; battles,
> the tile painter and the lore and enemy editors come in the next steps.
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

The title screen has:

- **Continue Last Game**: jumps straight back into the world you last played or saved.
- **Quick New World**: one click builds a whole new game and shows you its title, story
  hook, hero and villain. **Roll Again** until you like one, then **Begin Adventure**
  (or **Open in Builder** to tweak it first). **Size** picks one of the 8 sizes below;
  **Quick World from Seed** rebuilds a world from its seed number.
- **Saved Worlds**: every world you have saved, newest first (`*` marks your last game).
  Pick one to **Play** it, open it in the **Builder**, or **Delete** it (it asks twice).
- **World Builder**: see below.

While walking, the box in the corner shows where you are: coordinates, the ground,
and the name and danger rank of the region you are in. Bump into monsters at random
(a preview for now; the battle screen is the next step). **Save** from the field menu.

### World sizes

| Preset | Size | | Preset | Size |
| --- | --- | --- | --- | --- |
| Small | 128 × 128 | | Giant | 4096 × 4096 |
| Medium | 512 × 512 | | Vast | 16000 × 16000 |
| Large | 1024 × 1024 | | Colossal | 32000 × 32000 |
| Huge | 2048 × 2048 | | Titanic | 64000 × 64000 |

In the builder you can also type any custom width and height up to **128000 × 128000**
(about 16 billion tiles). Worlds that big are never stored tile by tile: the land is
worked out from the world's recipe as you walk, and only your hand edits are saved, so
even the largest world builds in about 3 seconds and saves in about 1.5 MB.

## The World Builder

![Builder: the whole world, then tinted by region](docs/screenshots/builder.png)
![World settings and a region's settings](docs/screenshots/builder_panels.png)

The map on the left shows the whole world. **Mouse wheel** zooms in (all the way down to
single tiles) and out, **drag** pans, and a **click** picks a spot. Keyboard: **Q / E** zoom,
**Shift + arrows** pan. Dots are sites: yellow castle, red towns, black caves, purple warp
shrines. White squares mark locked regions. The line at the bottom names the region under
the pointer, its danger rank (R) and whether it is locked (L).

| Command | What it does |
| --- | --- |
| **World** | Size (8 presets or custom), **Shape** (one world joined by land and bridges, or separate **Continents** linked by warp shrines, until ships arrive), **Edges** (wrap east-west like a globe, the default; wrap every edge; or hard edges with sea around them), and sliders for water, land size, coastline, **volatility** (how fast the terrain changes as you walk), mountains, hills, forest, desert, swamp, snow, heat, rivers, lakes, number of regions, start and top danger rank, towns, caves and enemy kinds. Then **Apply** with the same seed or a new one. Left/Right or clicking `<` / `>` steps a value; Z/Enter or clicking the number opens the **number picker**: type the number, or click through ranges (0-49, 50-99... then the exact number), so any value is a few clicks away. |
| **Regions** | Every named region (like "Crashell Swamp" or "The Ashen Wastes"). Pick one to rename it, change its theme (plains, forest, swamp, desert, tundra, highlands, wastes, lakelands; the land changes right away), set its **danger rank 1 to 50** (which monsters live there), **lock** it, choose whether a locked region stays at the **same spot** or **moves** when you reroll, **Save to Library**, or **Play Test here**. |
| **Library** | Regions you saved. Add one to this world at its old spot or a new one; the world is rebuilt around it. Saved regions keep their exact land, towns and caves, in any world of any size. |
| **Reroll** | A new world with a new seed, keeping your locked regions exactly as they are (their lore and the rest of the world change). Or reroll everything. |
| **Play Test** | Drops you into the world at the spot you clicked (or the castle). The field menu has **Back to Builder**. |
| **View** | Map tint: plain, by region theme, or by danger (green safe, red deadly). |
| **Undo** | Steps back, up to 10 times (also Ctrl+Z). |
| **Save** | Saves the world to Saved Worlds. |
| **More Tools** | What comes next: tile painting, placing towns/NPCs/chests/warps, town and dungeon editors, lore, races, enemies and items. |

![Number picker: type a number, or click a range and then the number](docs/screenshots/number_picker.png)

### Terrain

There are **60 terrain types**, each drawn 8 ways; the game picks one look per tile from
its position, so a big grassland never looks like one stamp repeated. They range from
meadows, heath, moor, savanna and flower fields to pine, birch, autumn, jungle, bamboo,
dead and mushroom forests, dunes, salt flats and badlands, rocky, dry and snowy hills,
peaks, mesas, crags and volcanoes, marsh, bog, mangrove and poison bog, tundra and
glaciers, reefs, pack ice and lava, and wastes of ash, obsidian, crystal and bone.
Warmth, wetness and region themes decide which appear where (a Wastes region gets ash
and dead forest, a hot coast gets palms and white sand). **Volatility** sets how big each
patch is: at 0 one kind of land runs for hundreds of tiles; at 100 it changes every few
dozen steps. It works the same on every world size, so huge worlds stay interesting.

![Volatility 20 and 80 on a 64000 world](docs/screenshots/terrain.png)
![All 60 terrain types, 8 looks each](docs/screenshots/terrain_atlas.png)

Region libraries are plain JSON files in the user data folder under `library/regions/`,
so you can copy them between computers or share them.

![Play testing a region, and walking across the east-west seam of a wrapped world](docs/screenshots/play_test.png)
![Saved worlds, and deleting one (it asks twice)](docs/screenshots/saved_worlds.png)

## Editing a game by hand

Every generated game is saved as a readable JSON file. On the title screen choose
**Open Save Folder** to see them. Open one in any text
editor and change names, dialog, enemy stats or even map tiles: each map row is a line
of letters, one per tile (`.` grass, `f` forest, `~` sea, `T` town and so on; see
[`data/tiles.json`](data/tiles.json)). Worlds bigger than 256×256 don't list every tile
(that would be millions of letters); their terrain is rebuilt from the seed, and hand
changes go in the overworld's `"overrides"` list instead. Then pick it in **Saved Worlds** and **Play** your edited version.
The full file layout is described in [docs/DATA_FORMATS.md](docs/DATA_FORMATS.md).

You can also change what the generators produce without touching code:

| File | Controls |
| --- | --- |
| [`data/enemy_families.json`](data/enemy_families.json) | Monster families (human, beast, undead, ooze, dragonkin, vermin, elemental, demon, plant, construct, spirit, aquatic), their names, stats, abilities, habitats, elements and colors |
| [`data/name_parts.json`](data/name_parts.json) | Syllables for place, person, monster, dark and holy names |
| [`data/lore_templates.json`](data/lore_templates.json) | Story templates and word lists for summaries, history and prophecies |
| [`data/tiles.json`](data/tiles.json) | Tile types: letter, pictures (8 looks for terrain), family, monster habitat, walkable or not, encounter rate. Generated with the art by `tools/make_placeholder_art.py` from the terrain list in `tools/terrain_art.py` |
| [`data/region_themes.json`](data/region_themes.json) | Region themes: how each one changes the land, the words used for region names, map tint |

### Swapping in your own art

The placeholder art lives in `assets/`. Replace `assets/tiles/overworld.png` (16×16
tiles, 32 per row; `data/tiles.json` says which cell each tile and each of its looks uses) or
`assets/sprites/people.png` (one character per row: down, down, left, left, right,
right, up, up). `tools/make_placeholder_art.py` is the script that drew the placeholders.
Monster sprites are generated from each enemy's `sprite` data, so every new world gets
new monsters.

## How it's built

```
project.godot          Godot project settings (320x240 retro screen, scaled up)
scenes/main.tscn       Entry scene
scripts/core/          GameData (the save format), WorldSampler (on-demand terrain), WorldOptions
                       (sizes and sliders), RegionStamp (kept regions), WorldBuilder, AssetLibrary,
                       WorldStore (saved worlds), MapPainter, PointIndex, ContentDB, SeedUtil
scripts/gen/           The generators, one per part of the game
scripts/world/         The walking scene (maps, hero, NPCs, warps, encounters, wrapped edges)
scripts/ui/            Title screen, saved worlds, menus, settings lists, dialog box, Codex, retro theme
scripts/ui/builder/    The World Builder screen and its zoomable map
data/                  Hand-editable content used by the generators
assets/                Placeholder pixel art and the pixel font
tests/run_tests.gd     Automatic checks for the generators
tools/                 Art script and a map/monster preview renderer
```

`GameGenerator.generate(seed)` runs the sections in order: lore, world, enemies,
characters, towns, dungeons, quests, encounters. Each section has its own seed, so
`GameGenerator.reroll(game, "enemies")` re-rolls just the monsters (and what depends
on them) while keeping the world and lore the same. `WorldBuilder.rebuild(game, seed)`
regenerates a world around its locked regions (see `RegionStamp`).

### Running the checks

From the project folder, with Godot on your PATH:

```
godot --headless --import
godot --headless --script res://tests/run_tests.gd
godot --headless --script res://tools/render_preview.gd -- 12345 1024   # map/monster PNGs (seed, size)
xvfb-run godot --rendering-driver opengl3 --script res://tests/shots.gd  # screenshots of every screen
```

## Roadmap

1. **Foundation** (done): data formats, seeded generators, placeholder art, walkable world.
2. **World builder, part 1** (this): saved worlds, Continue Last Game, builder shell, world
   sizes up to 128000, wrapping, continents, terrain sliders, named regions with danger
   ranks, lock and reroll, region library, Play Test.
3. **Builder, part 2:** tile painter with fill and 10-step undo, placing towns, caves, NPCs,
   chests, warps and story triggers by hand or with their own sliders, fog of exploration.
4. **Battle screen:** view to be picked from mockups, command menu, turn logic, day and night.
5. **Sub maps and people:** town, castle and multi-floor dungeon editors; shops, inns,
   temples, hospitals and more with working NPCs; races and classes.
6. **Lore and the library:** lore import from your notes, rumored legends, enemy, item and
   spell editors, all saved to the library.
7. **Art pass:** replace the placeholder graphics, add music and sound.

## Credits

- Font: [Press Start 2P](https://fonts.google.com/specimen/Press+Start+2P) by CodeMan38,
  SIL Open Font License (see `assets/fonts/OFL.txt`).
- All names, art and text are original or procedurally generated.
