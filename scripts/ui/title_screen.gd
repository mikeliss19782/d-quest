class_name TitleScreen
extends Control
## Title screen with the one-click "New Random World" button, seed entry,
## continue, and a preview card of the freshly generated game.

signal start_game(gd: GameData)

var _menu: RetroMenu
var _card := PanelContainer.new()
var _card_text := RichTextLabel.new()
var _card_menu: RetroMenu
var _seed_box := PanelContainer.new()
var _seed_edit := LineEdit.new()
var _pending: GameData
var _seed_menu: RetroMenu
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
	title.position = Vector2(0, 36)
	title.size = Vector2(320, 0)
	add_child(title)
	var sub := RetroTheme.label("World & Legend Builder", RetroTheme.FG)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(0, 80)
	sub.size = Vector2(320, 0)
	add_child(sub)
	var hint := RetroTheme.label("Mouse, or arrows + Z/Enter, X/Esc", RetroTheme.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, 222)
	hint.size = Vector2(320, 0)
	add_child(hint)

	_menu = RetroMenu.new(_title_items(), false)
	_menu.position = Vector2(56, 104)
	_menu.custom_minimum_size = Vector2(208, 0)
	_menu.chosen.connect(_on_title_choice)
	add_child(_menu)

	# Seed entry window.
	var sv := VBoxContainer.new()
	sv.add_child(RetroTheme.label("Type a seed number:"))
	_seed_edit.custom_minimum_size = Vector2(200, 0)
	_seed_edit.max_length = 10
	_seed_edit.text_submitted.connect(_on_seed_entered)
	sv.add_child(_seed_edit)
	_seed_menu = RetroMenu.new(["OK", "Back"])
	_seed_menu.chosen.connect(func(i: int, _item: String) -> void:
		if i == 0:
			_on_seed_entered(_seed_edit.text)
		else:
			_back_to_menu())
	_seed_menu.cancelled.connect(_back_to_menu)
	sv.add_child(_seed_menu)
	_seed_box.add_child(sv)
	_seed_box.position = Vector2(50, 120)
	_seed_box.visible = false
	add_child(_seed_box)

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
	_card_menu = RetroMenu.new(["Begin Adventure", "Roll Again", "Back"])
	_card_menu.chosen.connect(_on_card_choice)
	_card_menu.cancelled.connect(_back_to_menu)
	cv.add_child(_card_menu)
	_card.add_child(cv)
	_card.visible = false
	add_child(_card)


func _title_items() -> Array:
	var size: int = WorldGen.SIZES[size_name]
	var items := ["New Random World", "World Size: %s %d" % [size_name, size], "Enter a Seed"]
	if FileAccess.file_exists(GameData.last_save_path()):
		items.append("Continue")
	items.append_array(["Open Save Folder", "Quit"])
	return items


func _on_title_choice(_i: int, item: String) -> void:
	if item.begins_with("World Size"):
		# Cycle Small -> Medium -> Large -> Huge -> Giant -> Small.
		var keys: Array = WorldGen.SIZES.keys()
		size_name = keys[(keys.find(size_name) + 1) % keys.size()]
		_menu.set_items(_title_items())
		return
	match item:
		"New Random World":
			_generate(SeedUtil.random_seed())
		"Enter a Seed":
			_menu.visible = false
			_seed_box.visible = true
			_seed_edit.text = ""
			_seed_edit.grab_focus()
		"Continue":
			var gd := GameData.load_from(GameData.last_save_path())
			if gd:
				start_game.emit(gd)
		"Open Save Folder":
			DirAccess.make_dir_recursive_absolute(GameData.SAVE_DIR)
			OS.shell_open(ProjectSettings.globalize_path(GameData.SAVE_DIR))
		"Quit":
			get_tree().quit()


func _on_seed_entered(text: String) -> void:
	_seed_box.visible = false
	var s := int(text) if text.is_valid_int() else absi(text.hash())
	_generate(maxi(1, s))


func _unhandled_input(event: InputEvent) -> void:
	if _seed_box.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back_to_menu()


func _generate(game_seed: int) -> void:
	# Show a notice first: giant worlds take a couple of seconds.
	var size: int = WorldGen.SIZES[size_name]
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
	_pending = GameGenerator.generate(game_seed, {"world_width": size, "world_height": size})
	var ms := Time.get_ticks_msec() - t0
	var gd := _pending
	var lore: Dictionary = gd.data["lore"]
	var ow := gd.get_map("overworld")
	var towns := 0
	var caves := 0
	for s: Dictionary in ow["sites"]:
		towns += 1 if s["kind"] == "town" else 0
		caves += 1 if s["kind"] == "cave" else 0
	_card_text.text = "[color=#f8b800]%s[/color]\nSeed %d  (built in %d ms)\n\n%s\n\nHero: %s   Foe: %s\n%dx%d world, %d towns, %d caves\n%d enemies, %d quests" % [
		gd.title(), game_seed, ms, lore["summary"],
		gd.get_character("hero")["name"], lore["villain"]["name"],
		ow["width"], ow["height"], towns, caves, gd.data["enemies"].size(), gd.data["quests"].size()]
	_menu.visible = false
	_card_menu.index = 0
	_card.visible = true


func _on_card_choice(_i: int, item: String) -> void:
	match item:
		"Begin Adventure":
			_pending.save_to(_pending.default_save_path())
			_pending.save_to(GameData.last_save_path())
			start_game.emit(_pending)
		"Roll Again":
			_generate(SeedUtil.random_seed())
		"Back":
			_back_to_menu()


func _back_to_menu() -> void:
	_card.visible = false
	_seed_box.visible = false
	_menu.visible = true
