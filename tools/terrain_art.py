"""Overworld terrain: 60 terrain types, 8 hand-varied looks each.

Used by make_placeholder_art.py. This file is the one list of terrain types:
it draws their placeholder tiles AND writes data/tiles.json, so the atlas
cells and the tile list always match. Each terrain type has:

  id, char      the name used in code and the one-letter code in map files
  family        which part of the generator places it (grass, forest, hills...)
  habitat       which monsters live on it (matches enemy_families.json)
  walk, enc     walkable?  random-encounter chance per step
  style, colors how its 8 placeholder variants are drawn

The game picks one of the 8 variants per tile from its position, so a big
grassland never looks like one stamp repeated.
"""
import json
import os
import random
from PIL import Image, ImageDraw

T = 16
VARIANTS = 8

C = {
    "navy": (0, 24, 120), "deep2": (24, 56, 168), "sea": (0, 88, 248), "sea2": (60, 150, 252),
    "foam": (164, 228, 252), "lake": (24, 120, 220), "lake2": (100, 180, 252), "murk": (60, 90, 70),
    "murk2": (90, 120, 80), "lava": (160, 24, 0), "lava2": (248, 88, 0), "lava3": (252, 216, 60),
    "coral": (248, 120, 160), "coral2": (252, 200, 80), "ice": (200, 236, 252), "ice2": (150, 200, 240),
    "white": (252, 252, 252), "sand": (252, 216, 168), "sand2": (228, 176, 112), "wsand": (252, 244, 220),
    "wsand2": (232, 220, 190), "dune": (240, 192, 112), "dune2": (208, 148, 72), "red": (216, 104, 56),
    "red2": (168, 64, 32), "salt": (236, 236, 228), "salt2": (200, 200, 196), "dirt": (180, 140, 90),
    "dirt2": (130, 96, 56), "bad": (200, 120, 80), "bad2": (150, 80, 48), "gravel": (160, 156, 148),
    "gravel2": (110, 106, 100), "grass": (88, 200, 84), "grass2": (40, 150, 40), "meadow": (120, 216, 96),
    "meadow2": (70, 170, 60), "tall": (70, 176, 60), "tall2": (30, 120, 30), "sav": (196, 196, 96),
    "sav2": (150, 150, 60), "steppe": (168, 184, 112), "steppe2": (120, 140, 80), "scrub": (176, 168, 100),
    "scrub2": (100, 120, 60), "heath": (140, 120, 140), "heath2": (110, 150, 80), "moor": (110, 130, 90),
    "moor2": (80, 96, 70), "green": (0, 168, 0), "dgreen": (0, 100, 0), "pine": (0, 96, 64),
    "dpine": (0, 60, 40), "jungle": (20, 140, 40), "djungle": (0, 80, 20), "birch": (120, 200, 80),
    "autumn": (230, 120, 30), "autumn2": (200, 60, 20), "yellow": (248, 200, 0), "brown": (136, 72, 0),
    "dbrown": (80, 48, 0), "grey": (124, 124, 124), "lgrey": (188, 188, 188), "dgrey": (72, 72, 72),
    "mush": (210, 40, 40), "bamboo": (150, 200, 60), "bamboo2": (90, 150, 40), "palm": (40, 170, 70),
    "hill": (60, 170, 50), "hill2": (20, 110, 30), "rock": (150, 140, 120), "rock2": (100, 92, 80),
    "dryhill": (190, 170, 100), "dryhill2": (140, 120, 60), "mtn": (136, 80, 30), "mtn2": (90, 50, 10),
    "mesa": (200, 96, 48), "mesa2": (140, 60, 30), "swamp": (88, 112, 56), "swamp2": (56, 72, 32),
    "marsh": (100, 140, 80), "marsh2": (70, 110, 120), "bog": (90, 80, 50), "bog2": (60, 52, 30),
    "poison": (110, 80, 120), "poison2": (150, 220, 60), "snow": (240, 248, 255), "snow2": (180, 210, 235),
    "tundra": (180, 190, 170), "tundra2": (130, 150, 120), "ash": (110, 104, 100), "ash2": (70, 64, 60),
    "ember": (220, 80, 20), "scorch": (90, 60, 40), "scorch2": (50, 32, 20), "obsid": (30, 24, 40),
    "obsid2": (110, 70, 160), "blight": (110, 100, 70), "blight2": (80, 110, 40), "cryst": (120, 230, 252),
    "cryst2": (200, 120, 252), "bone": (236, 228, 200), "path": (228, 160, 96),
}

# id, char, family, habitat, walkable, encounter, style, colors
TERRAINS = [
    ("deep_water", "~", "deep", "sand", False, 0.0, "water", ("navy", "deep2")),
    ("water", "w", "water", "sand", False, 0.0, "water", ("sea", "sea2")),
    ("reef", "r", "water", "sand", False, 0.0, "reef", ("sea", "coral", "coral2")),
    ("pack_ice", "I", "water", "snow", True, 0.05, "ice", ("ice", "ice2", "white")),
    ("lake", "l", "water", "sand", False, 0.0, "water", ("lake", "lake2")),
    ("river", "v", "water", "sand", False, 0.0, "river", ("lake", "lake2", "foam")),
    ("murky_water", "m", "water", "swamp", False, 0.0, "water", ("murk", "murk2")),
    ("lava", "L", "water", "hills", False, 0.0, "lava", ("lava", "lava2", "lava3")),
    ("sand", ":", "beach", "sand", True, 0.03, "speckle", ("sand", "sand2")),
    ("white_sand", "b", "beach", "sand", True, 0.03, "speckle", ("wsand", "wsand2")),
    ("dunes", "d", "desert", "sand", True, 0.06, "dunes", ("dune", "dune2")),
    ("red_desert", "e", "desert", "sand", True, 0.06, "dunes", ("red", "red2")),
    ("salt_flats", "z", "desert", "sand", True, 0.05, "cracked", ("salt", "salt2")),
    ("cracked_earth", "k", "desert", "sand", True, 0.06, "cracked", ("dirt", "dirt2")),
    ("badlands", "B", "desert", "hills", True, 0.08, "ridges", ("bad", "bad2")),
    ("gravel", "g", "desert", "sand", True, 0.05, "speckle", ("gravel", "gravel2")),
    ("grass", ".", "grass", "grass", True, 0.04, "grass", ("grass", "grass2")),
    ("meadow", "a", "grass", "grass", True, 0.04, "grass", ("meadow", "meadow2")),
    ("tall_grass", "G", "grass", "grass", True, 0.06, "tallgrass", ("tall", "tall2")),
    ("savanna", "S", "grass", "grass", True, 0.05, "tallgrass", ("sav", "sav2")),
    ("flower_field", "F", "grass", "grass", True, 0.04, "flowers", ("meadow", "meadow2", "yellow", "coral", "white")),
    ("steppe", "E", "grass", "grass", True, 0.04, "grass", ("steppe", "steppe2")),
    ("scrubland", "U", "grass", "grass", True, 0.05, "shrubs", ("scrub", "scrub2")),
    ("heath", "H", "grass", "grass", True, 0.05, "flowers", ("heath2", "moor2", "heath", "heath", "poison")),
    ("moor", "O", "grass", "grass", True, 0.06, "shrubs", ("moor", "moor2")),
    ("forest", "f", "forest", "forest", True, 0.08, "trees_round", ("grass", "dgreen", "green", "brown")),
    ("pine_forest", "P", "forest", "forest", True, 0.08, "trees_pine", ("grass2", "dpine", "pine", "dbrown")),
    ("jungle", "J", "forest", "forest", True, 0.10, "trees_jungle", ("jungle", "djungle", "green", "brown")),
    ("birch_wood", "W", "forest", "forest", True, 0.07, "trees_birch", ("meadow", "green", "birch", "white")),
    ("autumn_wood", "A", "forest", "forest", True, 0.08, "trees_round", ("sav", "autumn2", "autumn", "brown")),
    ("dead_forest", "K", "forest", "forest", True, 0.10, "trees_dead", ("dirt", "dbrown", "brown", "dbrown")),
    ("mushroom_forest", "N", "forest", "forest", True, 0.10, "trees_mushroom", ("swamp", "mush", "white", "lgrey")),
    ("bamboo", "Q", "forest", "forest", True, 0.08, "bamboo", ("meadow", "bamboo", "bamboo2", "dgreen")),
    ("snowy_pines", "Y", "forest", "snow", True, 0.08, "trees_pine", ("snow", "dpine", "pine", "white")),
    ("palm_grove", "j", "forest", "forest", True, 0.06, "trees_palm", ("sand", "palm", "dgreen", "brown")),
    ("hills", "h", "hills", "hills", True, 0.10, "hills", ("grass", "hill", "hill2")),
    ("rocky_hills", "q", "hills", "hills", True, 0.10, "hills", ("gravel", "rock", "rock2")),
    ("dry_hills", "u", "hills", "hills", True, 0.10, "hills", ("sav", "dryhill", "dryhill2")),
    ("snowy_hills", "y", "hills", "snow", True, 0.10, "hills", ("snow", "white", "snow2")),
    ("highland", "i", "hills", "hills", True, 0.09, "ridges", ("moor", "moor2")),
    ("mountain", "M", "mountain", "hills", False, 0.0, "mountain", ("grass", "mtn", "mtn2", "white")),
    ("snow_peak", "Z", "mountain", "snow", False, 0.0, "peak", ("snow2", "grey", "dgrey", "white")),
    ("volcano", "^", "mountain", "hills", False, 0.0, "volcano", ("ash", "dgrey", "obsid", "lava2")),
    ("red_mesa", "n", "mountain", "sand", False, 0.0, "mesa", ("red", "mesa", "mesa2")),
    ("crags", "x", "mountain", "hills", False, 0.0, "crags", ("gravel", "rock", "rock2")),
    ("swamp", "s", "swamp", "swamp", True, 0.12, "swamp", ("swamp", "swamp2", "dgreen")),
    ("marsh", "1", "swamp", "swamp", True, 0.11, "swamp", ("marsh", "marsh2", "green")),
    ("bog", "2", "swamp", "swamp", True, 0.12, "swamp", ("bog", "bog2", "dbrown")),
    ("mangrove", "3", "swamp", "swamp", True, 0.12, "mangrove", ("murk2", "brown", "jungle")),
    ("poison_bog", "4", "swamp", "swamp", True, 0.14, "swamp", ("poison", "poison2", "obsid2")),
    ("snow", "*", "snow", "snow", True, 0.08, "speckle", ("snow", "snow2")),
    ("tundra", "5", "snow", "snow", True, 0.07, "shrubs", ("tundra", "tundra2")),
    ("glacier", "6", "snow", "snow", True, 0.06, "ice", ("ice", "ice2", "white")),
    ("snow_drifts", "7", "snow", "snow", True, 0.09, "dunes", ("snow", "snow2")),
    ("ash_waste", "8", "waste", "hills", True, 0.10, "speckle", ("ash", "ash2", "ember")),
    ("scorched_earth", "9", "waste", "sand", True, 0.10, "cracked", ("scorch", "scorch2", "ember")),
    ("obsidian_field", "0", "waste", "hills", True, 0.10, "crystals", ("obsid", "obsid2", "dgrey")),
    ("blight", "!", "waste", "swamp", True, 0.12, "shrubs", ("blight", "blight2")),
    ("crystal_field", "$", "waste", "hills", True, 0.09, "crystals", ("tundra2", "cryst", "cryst2")),
    ("bone_field", "%", "waste", "sand", True, 0.11, "bones", ("dirt", "bone", "dirt2")),
]

# Town, castle and cave tiles: one look each, art from make_placeholder_art.py.
# (id, char, legacy atlas cell, walkable, encounter)
STRUCTURES = [
    ("town", "T", 9, True, 0.0), ("castle", "C", 10, True, 0.0), ("cave", "V", 11, True, 0.0),
    ("bridge", "=", 12, True, 0.02), ("path", "_", 13, True, 0.0), ("wall", "#", 14, False, 0.0),
    ("floor", ",", 15, True, 0.0), ("roof", "R", 16, False, 0.0), ("door", "D", 17, True, 0.0),
    ("cave_floor", "o", 18, True, 0.10), ("cave_wall", "X", 19, False, 0.0), ("stairs_up", "<", 20, True, 0.0),
    ("counter", "c", 21, False, 0.0), ("flowers", "'", 22, True, 0.0), ("tree", "t", 23, False, 0.0),
    ("shrine", "&", 24, True, 0.0),
]


def col(name):
    return C[name]


def new(fill):
    img = Image.new("RGBA", (T, T), col(fill))
    return img, ImageDraw.Draw(img)


def pts(rng, n, margin=1):
    return [(rng.randint(margin, T - 1 - margin), rng.randint(margin, T - 1 - margin)) for _ in range(n)]


# --- styles: each draws one variant -------------------------------------------

def s_water(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(2, 4)):
        x, y = rng.randint(0, 11), rng.randint(1, 14)
        d.line((x, y, x + rng.randint(2, 4), y), fill=col(c[1]))
    return img


def s_river(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(2, 3)):
        x, y = rng.randint(0, 10), rng.randint(1, 14)
        d.line((x, y, x + 3, y), fill=col(c[1]))
    if rng.random() < 0.5:
        x, y = rng.randint(2, 12), rng.randint(2, 13)
        d.point((x, y), fill=col(c[2]))
    return img


def s_reef(rng, c):
    img = s_water(rng, ("sea", "sea2"))
    d = ImageDraw.Draw(img)
    for x, y in pts(rng, rng.randint(3, 6), 2):
        d.rectangle((x, y, x + 1, y + 1), fill=col(rng.choice(c[1:])))
    return img


def s_ice(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(1, 3)):
        x, y = rng.randint(1, 14), rng.randint(1, 14)
        x2, y2 = x + rng.randint(-5, 5), y + rng.randint(-5, 5)
        d.line((x, y, x2, y2), fill=col(c[1]))
    for x, y in pts(rng, rng.randint(1, 3)):
        d.point((x, y), fill=col(c[2]))
    return img


def s_lava(rng, c):
    img, d = new(c[0])
    for x, y in pts(rng, rng.randint(3, 5), 2):
        r = rng.randint(1, 3)
        d.ellipse((x - r, y - r, x + r, y + r), fill=col(c[1]))
        d.point((x, y), fill=col(c[2]))
    return img


def s_speckle(rng, c):
    img, d = new(c[0])
    for x, y in pts(rng, rng.randint(6, 11), 0):
        d.point((x, y), fill=col(c[1]))
    if len(c) > 2:
        for x, y in pts(rng, rng.randint(0, 2), 1):
            d.point((x, y), fill=col(c[2]))
    return img


def s_dunes(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(2, 3)):
        x, y = rng.randint(-2, 8), rng.randint(2, 13)
        w = rng.randint(6, 10)
        d.arc((x, y, x + w, y + 5), 200, 340, fill=col(c[1]))
    return img


def s_cracked(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(2, 4)):
        x, y = rng.randint(0, 15), rng.randint(0, 15)
        for _ in range(rng.randint(2, 3)):
            x2, y2 = x + rng.randint(-4, 4), y + rng.randint(-4, 4)
            d.line((x, y, x2, y2), fill=col(c[1]))
            x, y = x2, y2
    if len(c) > 2 and rng.random() < 0.4:
        x, y = rng.randint(2, 13), rng.randint(2, 13)
        d.point((x, y), fill=col(c[2]))
    return img


def s_ridges(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(2, 3)):
        y = rng.randint(2, 13)
        x = rng.randint(0, 6)
        d.line((x, y, x + rng.randint(5, 9), y - rng.randint(0, 2)), fill=col(c[1]))
    return img


def s_grass(rng, c):
    img, d = new(c[0])
    for x, y in pts(rng, rng.randint(4, 7), 1):
        d.point((x, y), fill=col(c[1]))
        d.point((x + 1, y - 1), fill=col(c[1]))
    return img


def s_tallgrass(rng, c):
    img, d = new(c[0])
    for x, y in pts(rng, rng.randint(6, 10), 1):
        d.line((x, y, x, y - 2), fill=col(c[1]))
    return img


def s_flowers(rng, c):
    img = s_grass(rng, c[:2])
    d = ImageDraw.Draw(img)
    for x, y in pts(rng, rng.randint(3, 7), 2):
        d.point((x, y), fill=col(rng.choice(c[2:])))
    return img


def s_shrubs(rng, c):
    img, d = new(c[0])
    for x, y in pts(rng, rng.randint(2, 4), 2):
        d.ellipse((x - 1, y - 1, x + 1, y + 1), fill=col(c[1]))
    for x, y in pts(rng, 3, 1):
        d.point((x, y), fill=col(c[1]))
    return img


def _spots(rng, n_lo, n_hi):
    spots = []
    for _ in range(rng.randint(n_lo, n_hi)):
        spots.append((rng.randint(3, 12), rng.randint(4, 12)))
    return spots


def s_trees_round(rng, c):
    img, d = new(c[0])
    for cx, cy in sorted(_spots(rng, 2, 3), key=lambda p: p[1]):
        d.ellipse((cx - 3, cy - 4, cx + 3, cy + 1), fill=col(c[1]))
        d.ellipse((cx - 2, cy - 3, cx + 1, cy - 1), fill=col(c[2]))
        d.line((cx, cy + 2, cx, cy + 3), fill=col(c[3]))
    return img


def s_trees_pine(rng, c):
    img, d = new(c[0])
    for cx, cy in sorted(_spots(rng, 2, 3), key=lambda p: p[1]):
        d.polygon([(cx - 3, cy + 1), (cx, cy - 5), (cx + 3, cy + 1)], fill=col(c[1]))
        d.line((cx, cy - 4, cx, cy), fill=col(c[2]))
        d.point((cx, cy - 5), fill=col(c[3]) if c[3] == "white" else col(c[1]))
        d.line((cx, cy + 2, cx, cy + 3), fill=col("dbrown"))
    return img


def s_trees_jungle(rng, c):
    img, d = new(c[0])
    for cx, cy in _spots(rng, 3, 4):
        d.ellipse((cx - 3, cy - 3, cx + 3, cy + 2), fill=col(c[1]))
        d.point((cx - 1, cy - 1), fill=col(c[2]))
        d.point((cx + 1, cy), fill=col(c[2]))
    return img


def s_trees_birch(rng, c):
    img, d = new(c[0])
    for cx, cy in sorted(_spots(rng, 2, 3), key=lambda p: p[1]):
        d.ellipse((cx - 2, cy - 4, cx + 2, cy), fill=col(c[1]))
        d.point((cx - 1, cy - 3), fill=col(c[2]))
        d.line((cx, cy + 1, cx, cy + 3), fill=col(c[3]))
    return img


def s_trees_dead(rng, c):
    img, d = new(c[0])
    for cx, cy in _spots(rng, 2, 3):
        d.line((cx, cy + 3, cx, cy - 4), fill=col(c[1]))
        d.line((cx, cy - 1, cx - 2, cy - 3), fill=col(c[2]))
        d.line((cx, cy - 2, cx + 2, cy - 4), fill=col(c[2]))
    return img


def s_trees_mushroom(rng, c):
    img, d = new(c[0])
    for cx, cy in _spots(rng, 2, 3):
        d.line((cx, cy, cx, cy + 3), fill=col(c[3]))
        d.pieslice((cx - 3, cy - 3, cx + 3, cy + 2), 180, 360, fill=col(c[1]))
        d.point((cx - 1, cy - 2), fill=col(c[2]))
        d.point((cx + 1, cy - 1), fill=col(c[2]))
    return img


def s_trees_palm(rng, c):
    img, d = new(c[0])
    for cx, cy in _spots(rng, 1, 2):
        d.line((cx, cy + 3, cx + 1, cy - 2), fill=col(c[3]))
        for dx, dy in ((-3, -1), (3, -1), (-2, -4), (2, -4)):
            d.line((cx + 1, cy - 3, cx + 1 + dx, cy - 3 + dy), fill=col(c[1]))
        d.point((cx + 1, cy - 3), fill=col(c[2]))
    return img


def s_bamboo(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(4, 6)):
        x = rng.randint(1, 14)
        top = rng.randint(0, 5)
        d.line((x, top, x, 15), fill=col(c[1]))
        for y in range(top + 2, 15, 4):
            d.point((x, y), fill=col(c[2]))
        d.point((x + 1, top + 1), fill=col(c[3]))
    return img


def s_hills(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(1, 2)):
        x = rng.randint(-2, 6)
        y = rng.randint(5, 9)
        w = rng.randint(9, 13)
        d.pieslice((x, y, x + w, y + 12), 180, 360, fill=col(c[1]), outline=col(c[2]))
    return img


def s_mountain(rng, c):
    img, d = new(c[0])
    x = rng.randint(-2, 2)
    h = rng.randint(0, 3)
    d.polygon([(1 + x, 15), (8 + x, 1 + h), (15 + x, 15)], fill=col(c[1]), outline=col(c[2]))
    d.polygon([(6 + x, 5 + h), (8 + x, 1 + h), (10 + x, 5 + h)], fill=col(c[3]))
    if rng.random() < 0.5:
        d.line((8 + x, 6 + h, 6 + x, 12), fill=col(c[2]))
    return img


def s_peak(rng, c):
    img, d = new(c[0])
    x = rng.randint(-2, 2)
    d.polygon([(0 + x, 15), (8 + x, 0), (16 + x, 15)], fill=col(c[1]), outline=col(c[2]))
    d.polygon([(4 + x, 7), (8 + x, 0), (12 + x, 7), (9 + x, 6), (7 + x, 8)], fill=col(c[3]))
    return img


def s_volcano(rng, c):
    img, d = new(c[0])
    x = rng.randint(-1, 1)
    d.polygon([(1 + x, 15), (6 + x, 3), (10 + x, 3), (15 + x, 15)], fill=col(c[1]), outline=col(c[2]))
    d.line((6 + x, 3, 10 + x, 3), fill=col(c[3]))
    for _ in range(rng.randint(1, 2)):
        lx = rng.randint(7, 9) + x
        d.line((lx, 4, lx + rng.randint(-2, 2), rng.randint(7, 11)), fill=col(c[3]))
    return img


def s_mesa(rng, c):
    img, d = new(c[0])
    x = rng.randint(-2, 2)
    top = rng.randint(3, 6)
    d.polygon([(1 + x, 14), (4 + x, top), (12 + x, top), (15 + x, 14)], fill=col(c[1]), outline=col(c[2]))
    for y in range(top + 3, 14, 3):
        d.line((4 + x, y, 12 + x, y), fill=col(c[2]))
    return img


def s_crags(rng, c):
    img, d = new(c[0])
    for _ in range(rng.randint(3, 4)):
        x = rng.randint(1, 13)
        top = rng.randint(1, 6)
        d.polygon([(x - 2, 15), (x, top), (x + 2, 15)], fill=col(c[1]), outline=col(c[2]))
    return img


def s_swamp(rng, c):
    img, d = new(c[0])
    for x, y in pts(rng, rng.randint(1, 3), 3):
        d.ellipse((x - 2, y - 1, x + 2, y + 1), fill=col(c[1]))
    for _ in range(rng.randint(2, 3)):
        x, y = rng.randint(1, 14), rng.randint(4, 14)
        d.line((x, y, x, y - 3), fill=col(c[2]))
    return img


def s_mangrove(rng, c):
    img, d = new(c[0])
    for cx, cy in _spots(rng, 1, 2):
        d.line((cx - 2, cy + 3, cx, cy), fill=col(c[1]))
        d.line((cx + 2, cy + 3, cx, cy), fill=col(c[1]))
        d.ellipse((cx - 3, cy - 4, cx + 3, cy), fill=col(c[2]))
    return img


def s_crystals(rng, c):
    img, d = new(c[0])
    for x, y in pts(rng, rng.randint(2, 4), 3):
        h = rng.randint(3, 5)
        d.polygon([(x - 1, y), (x, y - h), (x + 1, y)], fill=col(c[1]))
        d.point((x, y - h + 1), fill=col(c[2]))
    return img


def s_bones(rng, c):
    img, d = new(c[0])
    for x, y in pts(rng, rng.randint(1, 3), 3):
        d.line((x - 2, y, x + 2, y), fill=col(c[1]))
        d.point((x - 2, y - 1), fill=col(c[1]))
        d.point((x + 2, y + 1), fill=col(c[1]))
    for x, y in pts(rng, 4, 1):
        d.point((x, y), fill=col(c[2]))
    return img


STYLES = {name[2:]: fn for name, fn in globals().items() if name.startswith("s_")}


def build(cells, root):
    """Appends 8 variants per terrain type to cells (legacy cells come first)
    and writes data/tiles.json. Returns the new cell list."""
    tiles = []
    for tid, ch, fam, hab, walk, enc, style, colors in TERRAINS:
        idxs = []
        for v in range(VARIANTS):
            rng = random.Random(f"{tid}:{v}")
            cells.append(STYLES[style](rng, colors).convert("RGBA"))
            idxs.append(len(cells) - 1)
        tiles.append({"id": tid, "char": ch, "atlas": idxs[0], "variants": idxs, "family": fam,
                      "habitat": hab, "walkable": walk, "encounter": enc})
    for tid, ch, cell, walk, enc in STRUCTURES:
        tiles.append({"id": tid, "char": ch, "atlas": cell, "walkable": walk, "encounter": enc})
    chars = [t["char"] for t in tiles]
    assert len(chars) == len(set(chars)), "duplicate tile letters"
    doc = {
        "_doc": "Generated by tools/make_placeholder_art.py (terrain list in tools/terrain_art.py). "
                "'char' is the letter used in map rows. 'atlas' is the main cell in the atlas image "
                "(left-to-right, top-to-bottom); 'variants' are alternative looks picked per tile by "
                "position. 'family' is which part of the world generator places it, 'habitat' which "
                "monsters live there, 'encounter' the chance per step of a random battle (0-1).",
        "tile_size": T,
        "atlas": "res://assets/tiles/overworld.png",
        "atlas_columns": 32,
        "tiles": tiles,
    }
    lines = ",\n    ".join(json.dumps(t) for t in tiles)
    text = json.dumps({k: v for k, v in doc.items() if k != "tiles"}, indent=2)[:-2] + ',\n  "tiles": [\n    ' + lines + "\n  ]\n}\n"
    json.loads(text)
    with open(os.path.join(root, "data/tiles.json"), "w") as f:
        f.write(text)
    return cells
