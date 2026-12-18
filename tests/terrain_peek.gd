extends SceneTree
## Renders a 120x90-tile window of real tiles near the start of a world, and
## counts terrain types in a 400x400 area. Usage:
##   godot --headless --script res://tests/terrain_peek.gd -- size volatility out.png
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var size := int(a[0])
	var vol := int(a[1])
	var gd := GameGenerator.generate(4242, {"world_width": size, "world_height": size, "volatility": vol})
	var ow := gd.get_map("overworld")
	var st: Dictionary = gd.data["world"]["start"]
	var info := ContentDB.tiles()
	var atlas := (load(info["atlas"]) as Texture2D).get_image()
	atlas.convert(Image.FORMAT_RGBA8)
	var cols: int = info["atlas_columns"]
	var W := 120
	var H := 90
	var img := Image.create(W * 16, H * 16, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var cx: int = st["x"] - W / 2 + x
			var cy: int = st["y"] - H / 2 + y
			var td := ContentDB.tile_by_char(GameData.tile_at(ow, cx, cy))
			var at := int(td.get("atlas", 0))
			var vs: Array = td.get("variants", [])
			if vs.size() > 1:
				at = int(vs[WorldView.variant_index(posmod(cx, size), cy, vs.size())])
			img.blit_rect(atlas, Rect2i((at % cols) * 16, (at / cols) * 16, 16, 16), Vector2i(x * 16, y * 16))
	img.save_png(a[2])
	var counts := {}
	for y in range(0, 400, 2):
		for x in range(0, 400, 2):
			var id: String = ContentDB.tile_by_char(GameData.tile_at(ow, st["x"] - 200 + x, st["y"] - 200 + y)).get("id", "?")
			counts[id] = counts.get(id, 0) + 1
	var keys := counts.keys()
	keys.sort_custom(func(p, q): return counts[p] > counts[q])
	print("size ", size, " vol ", vol, ": ", keys.size(), " types near start: ", keys.map(func(k): return "%s %d" % [k, counts[k]]))
	quit()
