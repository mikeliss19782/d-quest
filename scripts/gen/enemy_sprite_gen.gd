class_name EnemySpriteGen
extends RefCounted
## Draws a 32x32 retro monster sprite from an enemy's "sprite" data
## (shape + seed + palette). Same data always gives the same picture.
## Body plans are a few ellipses/boxes per shape, jittered by the seed,
## mirrored left-right, shaded with the element palette and outlined.

const SIZE := 32

## [kind, cx, cy, rx, ry]; kind "e" = ellipse, "r" = box. Left half is mirrored.
const SHAPES := {
	"humanoid": {"parts": [["e", 16, 7, 4, 4], ["e", 16, 17, 5, 6], ["e", 10, 17, 2, 6], ["e", 13, 26, 2, 5]], "eyes": [14, 7]},
	"beast": {"parts": [["e", 16, 20, 11, 6], ["e", 16, 11, 6, 5], ["e", 11, 5, 2, 3], ["e", 10, 27, 2, 4]], "eyes": [13, 11]},
	"ooze": {"parts": [["e", 16, 22, 12, 9], ["e", 16, 13, 4, 4]], "eyes": [12, 19], "clip_bottom": 29},
	"dragon": {"parts": [["e", 16, 18, 7, 8], ["e", 16, 7, 4, 4], ["e", 7, 12, 6, 8], ["e", 11, 27, 3, 3]], "eyes": [14, 7]},
	"insect": {"parts": [["e", 16, 8, 4, 3], ["e", 16, 15, 5, 4], ["e", 16, 24, 6, 6], ["e", 8, 14, 6, 1], ["e", 8, 20, 6, 1]], "eyes": [14, 8]},
	"elemental": {"parts": [["e", 16, 16, 8, 10], ["e", 9, 10, 3, 3], ["e", 16, 4, 2, 4]], "eyes": [13, 14], "noise": 0.35},
	"plant": {"parts": [["e", 16, 10, 8, 7], ["r", 16, 22, 1, 8], ["e", 10, 22, 5, 2], ["e", 16, 29, 6, 2]], "eyes": [13, 10]},
	"construct": {"parts": [["r", 16, 7, 4, 4], ["r", 16, 17, 8, 6], ["r", 7, 17, 2, 5], ["r", 12, 27, 2, 4]], "eyes": [14, 7]},
	"spirit": {"parts": [["e", 16, 12, 8, 9], ["e", 16, 23, 4, 6], ["e", 16, 29, 2, 3], ["e", 8, 15, 3, 2]], "eyes": [13, 11]},
}


static func make_texture(sprite: Dictionary) -> ImageTexture:
	return ImageTexture.create_from_image(make_image(sprite))


static func make_image(sprite: Dictionary) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(sprite.get("seed", 1))
	var shape: Dictionary = SHAPES.get(sprite.get("shape", "humanoid"), SHAPES["humanoid"])
	var pal: Array = sprite.get("palette", ["#7c7c7c", "#bcbcbc", "#fcfcfc"])
	var dark := Color(pal[0])
	var mid := Color(pal[1])
	var light := Color(pal[2])
	var noise_amt: float = shape.get("noise", 0.15)

	# Jitter the body parts.
	var parts: Array = []
	for p: Array in shape["parts"]:
		parts.append([p[0], p[1] + rng.randi_range(-1, 1), p[2] + rng.randi_range(-1, 1),
			maxi(1, p[3] + rng.randi_range(-1, 2)), maxi(1, p[4] + rng.randi_range(-1, 2))])

	# Fill mask (left half, mirrored).
	var mask: Array = []
	for y in SIZE:
		var row: Array = []
		row.resize(SIZE)
		row.fill(false)
		mask.append(row)
	for y in SIZE:
		if shape.has("clip_bottom") and y > int(shape["clip_bottom"]):
			continue
		for x in SIZE / 2:
			var inside := false
			for p: Array in parts:
				var dx: float = (x + 0.5 - float(p[1])) / float(p[3])
				var dy: float = (y + 0.5 - float(p[2])) / float(p[4])
				var d: float = dx * dx + dy * dy if p[0] == "e" else maxf(absf(dx), absf(dy))
				if d < 1.0 - noise_amt or (d < 1.0 + noise_amt and rng.randf() < 0.5):
					inside = true
					break
			if inside:
				mask[y][x] = true
				mask[y][SIZE - 1 - x] = true

	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var spots := {}
	for i in rng.randi_range(2, 6):
		spots[Vector2i(rng.randi_range(2, 15), rng.randi_range(2, 29))] = true
	for y in SIZE:
		for x in SIZE:
			if not mask[y][x]:
				continue
			var up: bool = y > 0 and mask[y - 1][x]
			var down: bool = y < SIZE - 1 and mask[y + 1][x]
			var col := mid
			if not up:
				col = light
			elif not down or y > SIZE * 0.7:
				col = dark
			var mx := x if x < SIZE / 2 else SIZE - 1 - x
			if spots.has(Vector2i(mx, y)):
				col = dark
			img.set_pixel(x, y, col)

	# Black outline around the body.
	var outline := img.duplicate() as Image
	for y in SIZE:
		for x in SIZE:
			if mask[y][x]:
				continue
			for d: Vector2i in WorldGen.DIRS:
				var nx := x + d.x
				var ny := y + d.y
				if nx >= 0 and ny >= 0 and nx < SIZE and ny < SIZE and mask[ny][nx]:
					outline.set_pixel(x, y, Color.BLACK)
					break
	img = outline

	# Eyes.
	var eye: Array = shape["eyes"]
	var ex: int = eye[0] + parts[0][1] - shape["parts"][0][1]
	var ey: int = eye[1] + parts[0][2] - shape["parts"][0][2]
	for sx: int in [ex, SIZE - 1 - ex]:
		if sx >= 0 and sx < SIZE and ey >= 0 and ey < SIZE - 1:
			img.set_pixel(sx, ey, Color.WHITE)
			img.set_pixel(sx, ey + 1, Color(0.85, 0.1, 0.0) if sprite.get("palette", [])[0] != "#881400" else Color.BLACK)
	return img
