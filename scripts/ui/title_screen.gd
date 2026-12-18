class_name TitleScreen
extends Control
## Title screen: Continue Last Game, the quick one-click New World (with a
## size and an optional seed), Saved Worlds, and the World Builder.

signal start_game(gd: GameData)
signal open_saved
signal open_builder(gd: GameData)

var _menu: RetroMenu
var _card := PanelContainer.new()
var _card_text := RichTextLabel.new()
var _card_menu: RetroMenu
var _seed_prompt: RetroPrompt
var _pending: GameData
static var size_name := "Large" # remembered while the app is open


func _ready() -> void:
	theme = RetroTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var title := RetroTheme.label("D-QUEST", RetroTheme.ACCENT, 32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 14)
	title.size = Vector2(320, 0)
	add_child(title)
	var sub := RetroTheme.label("World & Legend Builder", RetroTheme.FG)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(0, 54)
	sub.size = Vector2(320, 0)
	add_child(sub)
	var hint := RetroTheme.label("Mouse, or arrows + Z/Enter, X/Esc", RetroTheme.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, 228)
	hint.size = Vector2(320, 0)
	add_child(hint)

	_menu = RetroMenu.new(_title_items(), false)
	_menu.position = Vector2(48, 70)
	_menu.custom_minimum_size = Vector2(224, 0)
	_menu.chosen.connect(_on_title_choice)
	add_child(_menu)

	# Preview card of a generated game.
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.offset_left = 8
	_card.offset_top = 8
	_card.offset_right = -8
	_card.offset_bottom = -8
	var cv := VBoxContainer.new()
	_card_text.bbcode_enabled = true
	_card_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_text.scroll_active = false
	cv.add_child(_card_text)
	_card_menu = RetroMenu.new(["Begin Adventure", "Roll Again", "Open in Builder", "Back"])
	_card_menu.chosen.connect(_on_card_choice)
	_card_menu.cancelled.connect(_back_to_menu)
	cv.add_child(_card_menu)
	_card.add_child(cv)
	_card.visible = false
	add_child(_card)


func _title_items() -> Array:
	var items := []
	if WorldStore.last_played() != "":
		items.append("Continue Last Game")
	items.append_array(["Quick New World", "Size: %s %d" % [size_name, WorldOptions.preset_size(size_name)], "Quick World from Seed",
		"Saved Worlds", "World Builder", "Open Save Folder", "Quit"])
	return items


func _on_title_choice(_i: int, item: String) -> void:
	if item.begins_with("Size"):
		var names := WorldOptions.preset_names()
		size_name = names[(names.find(size_name) + 1) % names.size()]
		_menu.set_items(_title_items())
		return
	match item:
		"Continue Last Game":
			var gd := GameData.load_from(WorldStore.last_played())
			if gd:
				start_game.emit(gd)
		"Quick New World":
			_generate(SeedUtil.random_seed())
		"Quick World from Seed":
			_menu.active = false
			_seed_prompt = RetroPrompt.new("Type a seed number (the same seed always makes the same world):", "", true)
			_seed_prompt.position = Vector2(24, 100)
			_seed_prompt.submitted.connect(_on_seed_entered)
			_seed_prompt.cancelled.connect(_back_to_menu)
			add_child(_seed_prompt)
		"Saved Worlds":
			open_saved.emit()
		"World Builder":
			open_builder.emit(null)
		"Open Save Folder":
			DirAccess.make_dir_recursive_absolute(GameData.SAVE_DIR)
			OS.shell_open(ProjectSettings.globalize_path(GameData.SAVE_DIR))
		"Quit":
			get_tree().quit()


func _on_seed_entered(text: String) -> void:
	_close_prompt()
	var s := int(text) if text.is_valid_int() else absi(text.hash())
	_generate(maxi(1, s))


func _close_prompt() -> void:
	if _seed_prompt:
		_seed_prompt.queue_free()
		_seed_prompt = null


func _generate(game_seed: int) -> void:
	# Show a notice first: big worlds take a few seconds.
	var size := WorldOptions.preset_size(size_name)
	_menu.visible = false
	_card.visible = false
	var notice := PanelContainer.new()
	notice.add_child(RetroTheme.label("Building a %dx%d world..." % [size, size]))
	notice.position = Vector2(40, 150)
	add_child(notice)
	await get_tree().process_frame
	await get_tree().process_frame
	notice.queue_free()
	var t0 := Time.get_ticks_msec()
	_pending = GameGenerator.generate(game_seed, {"size_preset": size_name, "world_width": size, "world_height": size})
	var ms := Time.get_ticks_msec() - t0
	var gd := _pending
	var lore: Dictionary = gd.data["lore"]
	var ow := gd.get_map("overworld")
	var towns := 0
	var caves := 0
	for s: Dictionary in ow["sites"]:
		towns += 1 if s["kind"] == "town" else 0
		caves += 1 if s["kind"] == "cave" else 0
	_card_text.text = "[color=#f8b800]%s[/color]\nSeed %d  (built in %d ms)\n\n%s\n\nHero: %s   Foe: %s\n%dx%d world, %d regions\n%d towns, %d caves, %d enemies" % [
		gd.title(), game_seed, ms, lore["summary"],
		gd.get_character("hero")["name"], lore["villain"]["name"],
		ow["width"], ow["height"], ow.get("regions", []).size(), towns, caves, gd.data["enemies"].size()]
	_menu.visible = false
	_card_menu.index = 0
	_card.visible = true


func _on_card_choice(_i: int, item: String) -> void:
	match item:
		"Begin Adventure":
			_pending.save()
			WorldStore.set_last_played(_pending.path)
			start_game.emit(_pending)
		"Roll Again":
			_generate(SeedUtil.random_seed())
		"Open in Builder":
			open_builder.emit(_pending)
		"Back":
			_back_to_menu()


func _back_to_menu() -> void:
	_close_prompt()
	_card.visible = false
	_menu.visible = true
	await get_tree().process_frame
	_menu.active = true
