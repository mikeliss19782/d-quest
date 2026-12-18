extends Node
## Root of the app. Switches between the title screen and the world.

var _current: Node


func _ready() -> void:
	_add_wasd()
	show_title()


func show_title() -> void:
	# UI screens live on a CanvasLayer so they fill the window.
	var layer := CanvasLayer.new()
	var title := TitleScreen.new()
	title.start_game.connect(start_game)
	layer.add_child(title)
	_swap(layer)


func start_game(gd: GameData) -> void:
	var w := WorldView.new(gd)
	w.quit_to_title.connect(show_title)
	_swap(w)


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
