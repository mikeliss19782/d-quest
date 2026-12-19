class_name BackView
extends BattleView
## Back view (mockup B3): the camera stands behind the party, so you see
## their backs in a row at the bottom and the monsters ahead of them.
## Party members step up when they act.


func _init() -> void:
	horizon = 86.0
	hud = "table"


func _layout() -> void:
	var n := foe_nodes.size()
	var k := foe_scale(n, 300.0, 2.5)
	var gap := minf(300.0 / n, 32.0 * k + 8.0)
	var x0 := 160.0 - gap * (n - 1) / 2.0
	for i in n:
		place_foe(i, x0 + gap * i, 108.0 - (4.0 if i % 2 == 1 else 0.0), k)
	var m := engine.heroes.size()
	for i in m:
		var t := make_hero_node(engine.heroes[i], 3, 3.0)
		var spacing := 70.0
		t.position = Vector2(roundf(160.0 - spacing * (m - 1) / 2.0 + spacing * i - 24), 108)
	sync_heroes()


func _lunge_dir() -> Vector2:
	return Vector2(0, 8)
