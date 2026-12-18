extends SceneTree
## Renders a generated game to PNG files so you can eyeball the generators
## without playing. Usage (from the project folder):
##   godot --headless --script res://tools/render_preview.gd -- 12345 [world size]
## Writes preview_overworld.png, preview_<map>.png and preview_enemies.png
## into the user data folder (path printed at the end).


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var s := int(args[0]) if args.size() > 0 else 12345
	var size := int(args[1]) if args.size() > 1 else 128
	var gd := GameGenerator.generate(s, {"world_width": size, "world_height": size})
	var out := ProjectSettings.globalize_path("user://preview")
	DirAccess.make_dir_recursive_absolute(out)
	var atlas := Image.load_from_file(ProjectSettings.globalize_path("res://assets/tiles/overworld.png"))
	var people := Image.load_from_file(ProjectSettings.globalize_path("res://assets/sprites/people.png"))
	for map: Dictionary in gd.data["maps"].values():
		if map["type"] == "overworld" and int(map["width"]) > 128:
			_overview(map, atlas).save_png("%s/preview_overworld.png" % out)
			continue
		if size > 128 and map["type"] != "overworld" and not map["id"].ends_with("_1") and not map["id"].ends_with("_0"):
			continue # big worlds: only preview a couple of sub maps
		var scale := 4 if map["type"] == "overworld" else 16
		var img := _render(map, atlas, people, scale)
		img.save_png("%s/preview_%s.png" % [out, map["id"]])
	var sheet := Image.create(32 * 6, 32 * ceili(gd.data["enemies"].size() / 6.0), false, Image.FORMAT_RGBA8)
	sheet.fill(Color.BLACK)
	var i := 0
	for e: Dictionary in gd.data["enemies"]:
		sheet.blit_rect(EnemySpriteGen.make_image(e["sprite"]), Rect2i(0, 0, 32, 32), Vector2i((i % 6) * 32, (i / 6) * 32))
		i += 1
	sheet.resize(sheet.get_width() * 3, sheet.get_height() * 3, Image.INTERPOLATE_NEAREST)
	sheet.save_png(out + "/preview_enemies.png")
	print(gd.title(), " | seed ", s)
	print(gd.data["lore"]["summary"])
	print("Wrote previews to ", out)
	quit()


## A one-color-per-tile overview for big worlds, at most 1024 px across.
func _overview(map: Dictionary, atlas: Image) -> Image:
	var cols: int = ContentDB.tiles()["atlas_columns"]
	var colors := {}
	for t: Dictionary in ContentDB.tiles()["tiles"]:
		var a: int = t["atlas"]
		var cell := atlas.get_region(Rect2i((a % cols) * 16, (a / cols) * 16, 16, 16))
		cell.resize(1, 1, Image.INTERPOLATE_BILINEAR)
		colors[t["char"]] = cell.get_pixel(0, 0)
	colors["T"] = Color.RED
	colors["C"] = Color.WHITE
	colors["V"] = Color.BLACK
	colors["_"] = Color(0.6, 0.4, 0.1)
	colors["="] = Color(0.6, 0.4, 0.1)
	var w: int = map["width"]
	var step := maxi(1, w / 1024)
	var n := w / step
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			img.set_pixel(x, y, colors.get(GameData.tile_at(map, x * step, y * step), Color.MAGENTA))
	# Draw sites bigger so they're visible.
	for s: Dictionary in map["sites"]:
		var c: Color = colors[ContentDB.char_of(s["kind"])]
		img.fill_rect(Rect2i(int(s["x"]) / step - 2, int(s["y"]) / step - 2, 5, 5), c)
	return img


## Draws a map with its tiles (scale = pixels per tile; 16 is full size).
func _render(map: Dictionary, atlas: Image, people: Image, scale: int) -> Image:
	var cols: int = ContentDB.tiles()["atlas_columns"]
	var img := Image.create(map["width"] * 16, map["height"] * 16, false, Image.FORMAT_RGBA8)
	for y in map["height"]:
		var row: String = map["rows"][y]
		for x in map["width"]:
			var a: int = ContentDB.tile_by_char(row[x]).get("atlas", 0)
			img.blit_rect(atlas, Rect2i((a % cols) * 16, (a / cols) * 16, 16, 16), Vector2i(x * 16, y * 16))
	for n: Dictionary in map.get("npcs", []):
		img.blend_rect(people, Rect2i(0, int(n["sprite"]) * 16, 16, 16), Vector2i(int(n["x"]) * 16, int(n["y"]) * 16))
	if scale != 16:
		img.resize(map["width"] * scale, map["height"] * scale, Image.INTERPOLATE_NEAREST)
	return img
