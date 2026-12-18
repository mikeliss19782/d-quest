extends SceneTree
## Takes screenshots of the new screens (run under xvfb, not headless).

var out := "/tmp/dq/shots"
var main: Node


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func snap(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("shot ", name)


func wait(n: int) -> void:
	for i in n:
		await process_frame


func key(code: Key, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.shift_pressed = shift
	root.push_input(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	root.push_input(e)
	await process_frame


func _run() -> void:
	# Two saved worlds so the list has something in it.
	var a := GameGenerator.generate(111, {"world_width": 1024, "world_height": 1024})
	a.save()
	WorldStore.set_last_played(a.path)
	var b := GameGenerator.generate(222, {"world_width": 128000, "world_height": 128000})
	b.save()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await wait(5)
	await snap("01_title")
	main._current.get_child(0)._on_title_choice(0, "Quick New World")
	await wait(60)
	await snap("01b_quick_card")
	main.show_saved()
	await wait(5)
	await snap("02_saved")
	await key(KEY_ENTER)
	await wait(3)
	await snap("03_saved_actions")
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	await wait(3)
	await snap("04_delete_twice")
	main.show_builder(GameGenerator.generate(4242, {"world_width": 2048, "world_height": 2048, "size_preset": "Huge"}))
	await wait(30)
	await snap("05_builder")
	var bs: BuilderScreen = main._current.get_child(0)
	bs._map.mode = MapPainter.REGIONS
	bs._map.redraw()
	bs._menu.set_items(bs._menu_items())
	await wait(30)
	await snap("06_builder_regions")
	bs._map.mode = MapPainter.DANGER
	bs._map.redraw()
	await wait(30)
	await snap("07_builder_danger")
	bs._open_world()
	await wait(3)
	await snap("08_world_settings")
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	await snap("09_world_settings_scrolled")
	var panel: SettingsList = bs._stack.back()
	for r in panel.rows.size():
		if panel.rows[r]["key"] == "enemies":
			panel.index = r
	panel._activate(panel.index)
	await wait(3)
	await snap("09b_number_picker")
	var picker: NumberPicker = bs.get_children().back()
	picker._choose(2)
	await wait(3)
	await snap("09c_number_picker_cascade")
	picker.cancelled.emit()
	await wait(3)
	await bs._close_all()
	bs._open_regions()
	await wait(3)
	await snap("10_regions")
	await key(KEY_DOWN)
	await key(KEY_ENTER)
	await wait(3)
	await snap("11_region_detail")
	await bs._close_all()
	var ow := bs.gd.get_map("overworld")
	ow["regions"][1]["locked"] = true
	AssetLibrary.save_region(RegionStamp.make(ow, 1))
	bs._open_library()
	await wait(3)
	await snap("12_library")
	await bs._close_all()
	bs._map.mode = MapPainter.PLAIN
	bs._map.center_on(Vector2(ow["regions"][1]["x"], ow["regions"][1]["y"]), 2.0)
	await wait(30)
	await snap("13_zoomed")
	bs._open_reroll()
	await wait(3)
	await snap("14_reroll")
	await bs._close_all()
	# Play test on the region center.
	bs._map.selected = Vector2i(int(ow["regions"][1]["x"]), int(ow["regions"][1]["y"]))
	bs._play_test()
	await wait(20)
	await snap("15_playtest")
	await key(KEY_ESCAPE)
	await wait(3)
	await snap("16_playtest_menu")
	# Walk across the wrap seam of a small globe world.
	var g := GameGenerator.generate(5, {"edges": "globe"})
	var gow := g.get_map("overworld")
	var y := 0
	for yy in range(10, 118):
		if ContentDB.is_walkable_char(GameData.tile_at(gow, 0, yy)) and ContentDB.is_walkable_char(GameData.tile_at(gow, 127, yy)) and ContentDB.is_walkable_char(GameData.tile_at(gow, 1, yy)):
			y = yy
			break
	main._swap(WorldView.new(g, {"map": "overworld", "x": 1, "y": y}))
	await wait(10)
	Input.action_press("ui_left")
	await create_timer(0.75).timeout
	Input.action_release("ui_left")
	await wait(15)
	await snap("17_wrap_seam")
	print("player at ", main._current.player_cell, " norm ", main._current._norm(main._current.player_cell))
	# Terrain variety on a huge world.
	for v in [20, 80]:
		var big := GameGenerator.generate(4242, {"world_width": 64000, "world_height": 64000, "volatility": v})
		main._swap(WorldView.new(big))
		await wait(20)
		await snap("18_terrain_64000_vol%d" % v)
	quit()
