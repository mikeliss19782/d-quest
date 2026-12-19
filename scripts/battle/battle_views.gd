class_name BattleViews
extends RefCounted
## The list of battle camera views and how a battle picks one.
## Each view has a share setting in BattleRules (0-100). To add a view, write
## a BattleView subclass, add a row here and a share row in BattleRules.

const VIEWS := [
	{"id": "first_person", "label": "First person", "rule": "view_first_person"},
	{"id": "side", "label": "Side view", "rule": "view_side"},
	{"id": "back", "label": "Back view", "rule": "view_back"},
]


static func make(id: String) -> BattleView:
	match id:
		"side":
			return SideView.new()
		"back":
			return BackView.new()
	return FirstPersonView.new()


## Picks the view for the next battle. counter is how many battles came
## before (used by "rotate"). With every share at 0, first person is used.
static func pick(rules: Dictionary, rng: RandomNumberGenerator, counter: int = 0) -> String:
	var ids: Array = []
	var weights: Array = []
	var total := 0
	for v: Dictionary in VIEWS:
		var w := maxi(0, int(rules.get(v["rule"], 0)))
		if w > 0:
			ids.append(v["id"])
			weights.append(w)
			total += w
	if total == 0:
		return "first_person"
	if rules.get("view_order", "random") == "rotate":
		return ids[posmod(counter, ids.size())]
	var r := rng.randi_range(1, total)
	for i in ids.size():
		r -= int(weights[i])
		if r <= 0:
			return ids[i]
	return ids.back()
