extends SceneTree
## Screenshots of the battle screen in each view (run under xvfb, not headless):
##   xvfb-run godot --rendering-driver opengl3 --script res://tests/battle_shots.gd

var out := "/tmp/dq/battle"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func snap(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)


## Waits n sixtieths of a second (real time, so the battle's timers match).
func wait(n: int) -> void:
	await create_timer(n / 60.0).timeout


func _battle(gd: GameData, group: Array, view: String, scene: String, boss := false) -> BattleScreen:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var b := BattleScreen.new(gd, group, rng, {"view": view, "scene": scene, "boss": boss, "seed": 3})
	root.add_child(b)
	return b


func _run() -> void:
	var gd := GameGenerator.generate(4242)
	var e: Array = gd.data["enemies"]
	var shots := [
		["first_person", "forest", [e[3], e[4], e[3]]],
		["side", "grass", [e[1], e[1], e[2]]],
		["back", "desert", [e[6], e[7], e[6]]],
		["first_person", "snow", [e[10]]],
		["side", "swamp", [e[12], e[13], e[12], e[13]]],
		["back", "hills", [e[8], e[9]]],
	]
	var n := 0
	for s: Array in shots:
		var b := _battle(gd, s[2], s[0], s[1])
		await wait(20)
		await snap("%02d_%s_%s_intro" % [n, s[0], s[1]])
		await wait(100)
		await snap("%02d_%s_%s_menu" % [n, s[0], s[1]])
		b._on_command(1, "Magic")
		await wait(5)
		await snap("%02d_%s_%s_magic" % [n, s[0], s[1]])
		b._back_from_sub()
		b._on_command(0, "Attack")
		await wait(5)
		await snap("%02d_%s_%s_target" % [n, s[0], s[1]])
		b.queue_free()
		await wait(2)
		n += 1
	var boss := _battle(gd, [e.back()], "first_person", "cave", true)
	await wait(20)
	await snap("%02d_boss_cave" % n)
	boss.queue_free()
	# One full round played out in side view.
	var b2 := _battle(gd, [e[1], e[2]], "side", "grass")
	await wait(100)
	b2._set_cmd({"act": "attack", "target": 0})
	b2._set_cmd({"act": "defend"})
	await wait(40)
	await snap("%02d_side_round" % (n + 1))
	await wait(60)
	await snap("%02d_side_round_b" % (n + 1))
	b2.queue_free()
	# The builder's Battle panel.
	var layer := CanvasLayer.new()
	var bs := BuilderScreen.new(gd)
	layer.add_child(bs)
	root.add_child(layer)
	await wait(10)
	bs._open_battle()
	await wait(10)
	await snap("20_builder_battle_panel")
	layer.queue_free()
	# Losing in the world: wake at the chapel with the penalty shown.
	var w := WorldView.new(gd)
	root.add_child(w)
	await wait(10)
	w._on_battle_finished("lose", "")
	await wait(90)
	await snap("21_world_wake_after_defeat")
	w._dialog.visible = false
	w._on_menu(0, "Party")
	await wait(90)
	await snap("22_world_party_page")
	quit()
