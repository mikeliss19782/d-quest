class_name BattleRules
extends RefCounted
## The world's battle settings, edited in the builder's Battle panel and
## stored in the game file under "battle_rules". Like WorldOptions, the panel
## is built from SETTINGS, so a new row here shows up on screen by itself.
##
## View shares: each battle picks one camera view. The three shares are
## weights, so 60/30/10 means about six in ten battles are first person.
## Set a share to 0 to never see that view. "Rotate" walks through the views
## in turn instead of rolling, skipping any set to 0.

const RETURNS := ["church", "inn", "castle"]
const RETURN_LABELS := {"church": "Chapel", "inn": "Inn", "castle": "Castle"}
const ORDERS := ["random", "rotate"]
const ORDER_LABELS := {"random": "Random", "rotate": "Rotate"}

const SETTINGS := [
	{"key": "view_first_person", "label": "1st person", "kind": "percent", "min": 0, "max": 100},
	{"key": "view_side", "label": "Side view", "kind": "percent", "min": 0, "max": 100},
	{"key": "view_back", "label": "Back view", "kind": "percent", "min": 0, "max": 100},
	{"key": "view_order", "label": "View order", "kind": "choice", "choices": ORDERS, "labels": ORDER_LABELS},
	{"key": "encounter_rate", "label": "Encounters", "kind": "percent", "min": 0, "max": 300, "step": 10},
	{"key": "max_foes", "label": "Max foes", "kind": "int", "min": 1, "max": 5, "step": 1},
	{"key": "xp_rate", "label": "XP gain", "kind": "percent", "min": 0, "max": 500, "step": 10},
	{"key": "gold_rate", "label": "Gold gain", "kind": "percent", "min": 0, "max": 500, "step": 10},
	{"key": "run_chance", "label": "Run chance", "kind": "percent", "min": 0, "max": 100},
	{"key": "death_gold", "label": "Death:gold", "kind": "percent", "min": 0, "max": 100},
	{"key": "death_xp", "label": "Death:XP", "kind": "percent", "min": 0, "max": 100},
	{"key": "death_items", "label": "Death:items", "kind": "percent", "min": 0, "max": 100},
	{"key": "death_return", "label": "Wake up at", "kind": "choice", "choices": RETURNS, "labels": RETURN_LABELS},
]

const HELP := {
	"view_first_person": "Share of battles seen first person: the monsters face you, no party on screen.",
	"view_side": "Share of battles seen from the side: monsters on the left, your party on the right.",
	"view_back": "Share of battles seen from behind your party: you see their backs and the monsters ahead.",
	"view_order": "Random: each battle rolls a view by the shares. Rotate: views take turns in order (views at 0 are skipped).",
	"encounter_rate": "How often monsters jump out while walking. 100 = normal, 0 = never.",
	"max_foes": "Most monsters in one battle.",
	"xp_rate": "Experience from battles. 100 = normal.",
	"gold_rate": "Gold from battles. 100 = normal.",
	"run_chance": "Base chance that Run works. Fast parties do better, and you can never run from a boss.",
	"death_gold": "Share of gold lost when the whole party falls.",
	"death_xp": "Share of experience toward the next level lost when the party falls (levels are never lost).",
	"death_items": "Share of carried items lost when the party falls.",
	"death_return": "Where the party wakes after falling: the chapel or inn of the last town visited, or the castle.",
}


static func defaults() -> Dictionary:
	return {
		"view_first_person": 50,
		"view_side": 30,
		"view_back": 20,
		"view_order": "random",
		"encounter_rate": 100,
		"max_foes": 4,
		"xp_rate": 100,
		"gold_rate": 100,
		"run_chance": 50,
		"death_gold": 50,
		"death_xp": 0,
		"death_items": 0,
		"death_return": "church",
	}


## The world's rules with any missing key filled from the defaults.
static func of(gd: GameData) -> Dictionary:
	var r := defaults()
	r.merge(gd.data.get("battle_rules", {}), true)
	return r
