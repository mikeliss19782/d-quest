class_name MapPainter
extends RefCounted
## Draws a bird's-eye picture of an overworld: one pixel per tile when zoomed
## in, one pixel per many tiles when zoomed out (only the sampled tiles are
## worked out, so even a 128000-wide world draws quickly). Used by the
## builder's map and by tools/render_preview.gd.

## Tint modes for the builder map.
const PLAIN := 0
const REGIONS := 1
const DANGER := 2

static var _colors: Dictionary = {}


## Map color of a tile: the average color of its picture in the atlas.
static func color_of(ch: String) -> Color:
	if _colors.is_empty():
		var info := ContentDB.tiles()
		var img: Image = (load(info["atlas"]) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		var cols: int = info["atlas_columns"]
		var ts: int = info["tile_size"]
		for t: Dictionary in info["tiles"]:
			var a := int(t["atlas"])
			var sum := Color(0, 0, 0, 0)
			for y in ts:
				for x in ts:
					sum += img.get_pixel((a % cols) * ts + x, (a / cols) * ts + y)
			_colors[t["char"]] = Color(sum.r / (ts * ts), sum.g / (ts * ts), sum.b / (ts * ts))
		# Sites stand out on the map.
		_colors[ContentDB.char_of("town")] = Color8(230, 30, 30)
		_colors[ContentDB.char_of("castle")] = Color8(248, 184, 0)
		_colors[ContentDB.char_of("cave")] = Color8(30, 30, 30)
		_colors[ContentDB.char_of("shrine")] = Color8(180, 120, 255)
	return _colors.get(ch, Color8(255, 0, 255))


## Danger rank 1..50 as a color from green (safe) to red (deadly).
static func danger_color(rank: int) -> Color:
	var k := clampf((rank - 1) / 49.0, 0.0, 1.0)
	return Color(0.2, 0.9, 0.2).lerp(Color(1.0, 0.85, 0.1), minf(1.0, k * 2.0)).lerp(Color(0.95, 0.1, 0.1), maxf(0.0, k * 2.0 - 1.0))


## Paints rows y0..y1 of img. origin = world tile at the image's top-left
## corner; scale = tiles per pixel. Region borders are drawn darker.
static func paint_rows(img: Image, map: Dictionary, origin: Vector2, scale: float, y0: int, y1: int, mode: int = PLAIN) -> void:
	var sampler := WorldSampler.for_map(map)
	var regions: Array = map.get("regions", [])
	var detailed := scale <= 2.0
	var themes := {}
	for th: Dictionary in ContentDB.region_themes():
		themes[th["id"]] = Color(th.get("color", "#ffffff"))
	var iw := img.get_width()
	var prev_row := PackedInt32Array()
	prev_row.resize(iw)
	for py in range(y0, y1):
		var wy := int(floor(origin.y + (py + 0.5) * scale))
		var left := -2
		for px in iw:
			var wx := int(floor(origin.x + (px + 0.5) * scale))
			var cell := sampler.wrap_cell(Vector2i(wx, wy))
			if not sampler.inside(cell):
				img.set_pixel(px, py, Color.BLACK)
				prev_row[px] = -2
				left = -2
				continue
			var ch := GameData.tile_at(map, cell.x, cell.y) if detailed else sampler.natural(cell.x, cell.y)
			var col := color_of(ch)
			var ri := -1
			if not regions.is_empty():
				ri = sampler.region_at(cell.x, cell.y)
			if ri >= 0 and mode != PLAIN:
				var r: Dictionary = regions[ri]
				var tint: Color = themes.get(r.get("theme", ""), Color.WHITE) if mode == REGIONS else danger_color(int(r.get("difficulty", 1)))
				col = col.lerp(tint, 0.45)
			if ri >= 0 and ((left != -2 and left != ri) or (py > y0 and prev_row[px] != -2 and prev_row[px] != ri)):
				col = col.darkened(0.55)
			img.set_pixel(px, py, col)
			prev_row[px] = ri
			left = ri


static func render(map: Dictionary, size: Vector2i, mode: int = PLAIN) -> Image:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var scale := maxf(float(map["width"]) / size.x, float(map["height"]) / size.y)
	paint_rows(img, map, Vector2.ZERO, scale, 0, size.y, mode)
	return img
