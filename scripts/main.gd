extends Node
## Root of the app. Switches between the title screen, the saved worlds
## menu, the world builder and the world itself. While you Play Test from
## the builder, the builder is set aside (not closed) so you come back to it
## exactly as you left it.

var _current: Node
var _builder_layer: CanvasLayer # kept while play testing


func _ready() -> void:
	_add_wasd()
	show_title()


## UI screens live on a CanvasLayer so they fill the window.
func _screen(c: Control) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.add_child(c)
	return layer


func show_title() -> void:
	_drop_builder()
	var title := TitleScreen.new()
	title.start_game.connect(start_game)
	title.open_saved.connect(show_saved)
	title.open_builder.connect(show_builder)
	_swap(_screen(title))


func show_saved() -> void:
	var saved := SavedWorlds.new()
	saved.play.connect(start_game)
	saved.edit.connect(show_builder)
	saved.back.connect(show_title)
	_swap(_screen(saved))


func show_builder(gd: GameData) -> void:
	_drop_builder()
	var b := BuilderScreen.new(gd)
	b.play_test.connect(_play_test)
	b.exit_to_title.connect(show_title)
	_swap(_screen(b))


func start_game(gd: GameData) -> void:
	_drop_builder()
	var w := WorldView.new(gd)
	w.quit_to_title.connect(show_title)
	_swap(w)


func _play_test(gd: GameData, start: Dictionary) -> void:
	_builder_layer = _current
	remove_child(_builder_layer)
	_current = null
	var w := WorldView.new(gd, start)
	w.back_to_builder.connect(_back_to_builder)
	w.quit_to_title.connect(show_title)
	_swap(w)


func _back_to_builder() -> void:
	var layer := _builder_layer
	_builder_layer = null
	_swap(layer)


func _drop_builder() -> void:
	if _builder_layer:
		_builder_layer.queue_free()
		_builder_layer = null


func _swap(n: Node) -> void:
	if _current:
		_current.queue_free()
	_current = n
	add_child(n)


## Arrow keys work out of the box; also allow WASD.
func _add_wasd() -> void:
	var map := {"ui_up": KEY_W, "ui_down": KEY_S, "ui_left": KEY_A, "ui_right": KEY_D}
	for action: String in map:
		var ev := InputEventKey.new()
		ev.physical_keycode = map[action]
		InputMap.action_add_event(action, ev)
