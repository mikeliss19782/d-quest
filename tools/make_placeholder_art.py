"""Generates the placeholder pixel art in assets/.

Run:  python3 tools/make_placeholder_art.py
Needs Pillow (pip install pillow). Replace the PNGs with your own art any time:
keep the same grid (16x16 cells) and the same cell order, and the game picks them up.
"""
import os
import random
import sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import terrain_art  # noqa: E402  (the 60 overworld terrain types, 8 looks each)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = 16

# A small NES-like palette.
P = {
    "black": (0, 0, 0), "white": (252, 252, 252), "grey": (124, 124, 124), "lgrey": (188, 188, 188),
    "dgrey": (80, 80, 80), "navy": (0, 0, 168), "blue": (0, 88, 248), "lblue": (60, 188, 252),
    "sky": (164, 228, 252), "sand": (252, 216, 168), "dsand": (228, 160, 96), "green": (0, 168, 0),
    "lgreen": (88, 216, 84), "dgreen": (0, 104, 0), "brown": (136, 72, 0), "dbrown": (80, 48, 0),
    "red": (216, 40, 0), "dred": (136, 20, 0), "orange": (248, 120, 88), "yellow": (248, 184, 0),
    "purple": (104, 68, 252), "swamp": (88, 112, 56), "dswamp": (56, 72, 32), "skin": (252, 188, 148),
}

def new_tile(fill):
    img = Image.new("RGBA", (T, T), P[fill] if fill else (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)

def speckle(d, color, n, rng, margin=1):
    for _ in range(n):
        d.point((rng.randint(margin, T - 1 - margin), rng.randint(margin, T - 1 - margin)), fill=P[color])

def tiles():
    rng = random.Random(7)
    out = []
    # 0 deep water
    img, d = new_tile("navy")
    for y in (3, 10):
        d.line((2, y, 6, y), fill=P["blue"]); d.line((9, y + 3, 13, y + 3), fill=P["blue"])
    out.append(img)
    # 1 shallow water
    img, d = new_tile("blue")
    for y in (4, 11):
        d.line((1, y, 5, y), fill=P["lblue"]); d.line((8, y + 2, 12, y + 2), fill=P["lblue"])
    out.append(img)
    # 2 sand
    img, d = new_tile("sand"); speckle(d, "dsand", 8, rng); out.append(img)
    # 3 grass
    img, d = new_tile("lgreen")
    for _ in range(6):
        x, y = rng.randint(1, 13), rng.randint(2, 14)
        d.point((x, y), fill=P["green"]); d.point((x + 1, y - 1), fill=P["green"])
    out.append(img)
    # 4 forest
    img, d = new_tile("lgreen")
    for cx, cy in ((4, 5), (11, 5), (7, 11)):
        d.ellipse((cx - 4, cy - 4, cx + 3, cy + 2), fill=P["dgreen"])
        d.ellipse((cx - 3, cy - 3, cx + 1, cy), fill=P["green"])
        d.line((cx, cy + 2, cx, cy + 4), fill=P["brown"])
    out.append(img)
    # 5 hills
    img, d = new_tile("lgreen")
    d.pieslice((1, 6, 14, 20), 180, 360, fill=P["green"], outline=P["dgreen"])
    out.append(img)
    # 6 mountain
    img, d = new_tile("lgreen")
    d.polygon([(1, 15), (8, 1), (15, 15)], fill=P["brown"], outline=P["dbrown"])
    d.polygon([(6, 5), (8, 1), (10, 5)], fill=P["white"])
    out.append(img)
    # 7 swamp
    img, d = new_tile("swamp"); speckle(d, "dswamp", 14, rng)
    d.line((3, 12, 3, 8), fill=P["dgreen"]); d.line((11, 6, 11, 2), fill=P["dgreen"])
    out.append(img)
    # 8 snow
    img, d = new_tile("white"); speckle(d, "sky", 8, rng); out.append(img)
    # 9 town
    img, d = new_tile("lgreen")
    for x0 in (1, 9):
        d.polygon([(x0, 7), (x0 + 3, 3), (x0 + 6, 7)], fill=P["red"])
        d.rectangle((x0 + 1, 7, x0 + 5, 12), fill=P["sand"], outline=P["dbrown"])
        d.point((x0 + 3, 11), fill=P["dbrown"]); d.point((x0 + 3, 10), fill=P["dbrown"])
    out.append(img)
    # 10 castle
    img, d = new_tile("lgreen")
    d.rectangle((2, 5, 13, 15), fill=P["lgrey"], outline=P["dgrey"])
    for x in (2, 6, 10):
        d.rectangle((x, 2, x + 3, 5), fill=P["lgrey"], outline=P["dgrey"])
    d.rectangle((6, 10, 9, 15), fill=P["dgrey"]); d.point((7, 1), fill=P["red"]); d.point((8, 1), fill=P["red"])
    out.append(img)
    # 11 cave entrance
    img, d = new_tile("lgreen")
    d.polygon([(0, 15), (8, 2), (15, 15)], fill=P["grey"], outline=P["dgrey"])
    d.pieslice((4, 8, 11, 20), 180, 360, fill=P["black"])
    out.append(img)
    # 12 bridge
    img, d = new_tile("blue")
    d.rectangle((0, 3, 15, 12), fill=P["brown"])
    for x in range(0, 16, 4):
        d.line((x, 3, x, 12), fill=P["dbrown"])
    d.line((0, 3, 15, 3), fill=P["dbrown"]); d.line((0, 12, 15, 12), fill=P["dbrown"])
    out.append(img)
    # 13 dirt path
    img, d = new_tile("dsand"); speckle(d, "brown", 6, rng); out.append(img)
    # 14 stone wall
    img, d = new_tile("grey")
    for y in range(0, 16, 4):
        d.line((0, y, 15, y), fill=P["dgrey"])
        off = 0 if (y // 4) % 2 == 0 else 4
        for x in range(off, 16, 8):
            d.line((x, y, x, y + 3), fill=P["dgrey"])
    out.append(img)
    # 15 wood floor
    img, d = new_tile("dsand")
    for y in range(0, 16, 4):
        d.line((0, y, 15, y), fill=P["brown"])
    out.append(img)
    # 16 roof
    img, d = new_tile("red")
    for y in range(1, 16, 3):
        d.line((0, y, 15, y), fill=P["dred"])
    out.append(img)
    # 17 door
    img, d = new_tile("grey")
    d.rectangle((3, 2, 12, 15), fill=P["brown"], outline=P["dbrown"]); d.point((10, 9), fill=P["yellow"])
    out.append(img)
    # 18 cave floor
    img, d = new_tile("dgrey"); speckle(d, "grey", 8, rng); out.append(img)
    # 19 cave wall
    img, d = new_tile("dbrown"); speckle(d, "brown", 20, rng, 0); out.append(img)
    # 20 stairs up
    img, d = new_tile("dgrey")
    for i, y in enumerate(range(2, 15, 3)):
        d.rectangle((2 + i, y, 13 - i, y + 2), fill=P["lgrey"], outline=P["grey"])
    out.append(img)
    # 21 counter
    img, d = new_tile("dsand")
    d.rectangle((0, 3, 15, 12), fill=P["brown"], outline=P["dbrown"])
    out.append(img)
    # 22 flowers
    img, d = new_tile("lgreen")
    for _ in range(5):
        x, y = rng.randint(2, 13), rng.randint(2, 13)
        d.point((x, y), fill=P["red"]); d.point((x + 1, y), fill=P["yellow"])
    out.append(img)
    # 23 town tree
    img, d = new_tile("lgreen")
    d.ellipse((2, 1, 13, 11), fill=P["dgreen"]); d.ellipse((4, 2, 10, 7), fill=P["green"])
    d.rectangle((7, 11, 8, 14), fill=P["brown"])
    out.append(img)
    # 24 warp shrine (links continents; ships come later)
    img, d = new_tile("lgreen")
    d.rectangle((2, 11, 13, 14), fill=P["lgrey"], outline=P["grey"])
    d.rectangle((4, 3, 5, 11), fill=P["lgrey"]); d.rectangle((10, 3, 11, 11), fill=P["lgrey"])
    d.rectangle((3, 2, 12, 3), fill=P["grey"])
    d.ellipse((6, 5, 9, 9), fill=P["lblue"], outline=P["purple"])
    out.append(img)

    # Cells 0-24 above are the original tiles (town, castle and cave tiles still use
    # them); the overworld terrain types and their variants come after.
    out = terrain_art.build(out, ROOT)
    cols = 32
    rows = (len(out) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * T, rows * T))
    for i, t in enumerate(out):
        sheet.paste(t, ((i % cols) * T, (i // cols) * T))
    sheet.save(os.path.join(ROOT, "assets/tiles/overworld.png"))

def person(body, hair, facing, frame):
    """One 16x16 chibi person. facing: 0 down, 1 left, 2 right, 3 up."""
    img = Image.new("RGBA", (T, T), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((4, 1, 11, 7), fill=P[hair])                     # hair/head back
    if facing != 3:
        d.rectangle((5, 3, 10, 7), fill=P["skin"])               # face
        if facing == 0:
            d.point((6, 5), fill=P["black"]); d.point((9, 5), fill=P["black"])
        elif facing == 1:
            d.rectangle((9, 3, 10, 7), fill=P[hair]); d.point((6, 5), fill=P["black"])
        else:
            d.rectangle((5, 3, 6, 7), fill=P[hair]); d.point((9, 5), fill=P["black"])
    d.rectangle((4, 8, 11, 12), fill=P[body], outline=P["black"])  # body
    if frame == 0:
        d.rectangle((5, 13, 6, 15), fill=P["dbrown"]); d.rectangle((9, 13, 10, 15), fill=P["dbrown"])
    else:
        d.rectangle((4, 13, 5, 14), fill=P["dbrown"]); d.rectangle((10, 13, 11, 15), fill=P["dbrown"])
    return img

def sprites():
    # Rows: hero, then NPC variants. Columns: down0 down1 left0 left1 right0 right1 up0 up1
    variants = [("blue", "brown"), ("red", "yellow"), ("green", "dbrown"), ("purple", "grey"),
                ("orange", "black"), ("lgrey", "white"), ("dgreen", "orange"), ("navy", "dred")]
    sheet = Image.new("RGBA", (8 * T, len(variants) * T))
    for r, (body, hair) in enumerate(variants):
        for facing in range(4):
            for frame in range(2):
                sheet.paste(person(body, hair, facing, frame), ((facing * 2 + frame) * T, r * T))
    sheet.save(os.path.join(ROOT, "assets/sprites/people.png"))

if __name__ == "__main__":
    tiles()
    sprites()
    print("placeholder art written")
