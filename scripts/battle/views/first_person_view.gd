class_name FirstPersonView
extends BattleView
## Classic first person (mockup A3): the monsters face you over the whole
## backdrop, the party is not drawn, and the party's numbers sit in four
## boxes along the top. Getting hit shakes the screen.


func _init() -> void:
	horizon = 112.0
	hud = "boxes"


func _layout() -> void:
	var n := foe_nodes.size()
	var k := foe_scale(n, 310.0, 3.0)
	var gap := minf(310.0 / n, 32.0 * k + 10.0)
	var x0 := 160.0 - gap * (n - 1) / 2.0
	for i in n:
		# Slight up-and-down stagger so crowds don't look like a fence.
		var feet := 150.0 - (6.0 if n > 2 and i % 2 == 1 else 0.0)
		place_foe(i, x0 + gap * i, feet, k)
