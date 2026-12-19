class_name SideView
extends BattleView
## Side view (mockup B1): monsters on the left, the party on the right
## facing them, numbers in a table at the bottom. Party members step forward
## when they act.

## Monster spots (center x, feet y) for 1 to 5 monsters, in two staggered columns.
const SPOTS := [
	[[100, 140]],
	[[70, 124], [155, 144]],
	[[50, 116], [120, 146], [190, 118]],
	[[36, 112], [96, 148], [156, 112], [204, 148]],
	[[28, 108], [72, 148], [116, 108], [160, 148], [204, 108]],
]


func _init() -> void:
	horizon = 92.0
	hud = "table"


func _layout() -> void:
	var n := foe_nodes.size()
	var k: float = 4.0 if engine.boss else [2.5, 2.5, 2.0, 1.75, 1.5][clampi(n, 1, 5) - 1]
	var spots: Array = SPOTS[clampi(n, 1, SPOTS.size()) - 1]
	for i in n:
		var s: Array = spots[i] if i < spots.size() else [40 + i * 30, 150]
		place_foe(i, float(s[0]) + (30.0 if engine.boss else 0.0), float(s[1]), k)
	for i in engine.heroes.size():
		var t := make_hero_node(engine.heroes[i], 1, 2.0)
		t.position = Vector2(240 + (i % 2) * 28, 48 + i * 23)
		t.size = Vector2(16, 16) * 2.25
	sync_heroes()


func _lunge_dir() -> Vector2:
	return Vector2(10, 0)
