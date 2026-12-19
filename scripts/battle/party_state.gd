class_name PartyState
extends RefCounted
## The party's journey state, saved in the game file under "party":
## current HP and MP, experience, gold, items, the last town visited and
## which bosses are beaten. Levels and full stats live on the characters
## themselves (gd.data.characters), so the builder can edit them.
##
##   "party": {"members": [{"id": "hero", "hp": 22, "mp": 7, "xp": 0, "status": {}}],
##             "gold": 60, "inventory": {"bitterleaf": 4}, "last_town": "town_2",
##             "defeated": ["cave_3:guardian"]}

const GROWTH := {"hp": 5.0, "mp": 3.0, "atk": 2.0, "def": 1.6, "agi": 1.6}
const MAX_LEVEL := 99


## The party state, created on first use from the hero and party characters.
static func ensure(gd: GameData) -> Dictionary:
	if gd.data.has("party") and not gd.data["party"].get("members", []).is_empty():
		return gd.data["party"]
	var b := ContentDB.battle()
	var members: Array = []
	for c: Dictionary in gd.data["characters"]:
		if c.get("role", "") in ["hero", "party"] and c.has("stats"):
			members.append({"id": c["id"], "hp": int(c["stats"]["hp"]), "mp": int(c["stats"]["mp"]), "xp": 0, "status": {}})
	gd.data["party"] = {
		"members": members,
		"gold": int(b.get("start_gold", 60)),
		"inventory": (b.get("start_inventory", {}) as Dictionary).duplicate(),
		"last_town": "",
		"defeated": [],
	}
	return gd.data["party"]


## Experience needed to reach a level (from level 1).
static func xp_for_level(level: int) -> int:
	return int(round(8.0 * pow(float(level - 1), 2.3)))


static func member(gd: GameData, id: String) -> Dictionary:
	for m: Dictionary in ensure(gd)["members"]:
		if m["id"] == id:
			return m
	return {}


## Adds experience; returns lines like "Sela reaches level 3!".
static func add_xp(gd: GameData, m: Dictionary, amount: int, rng: RandomNumberGenerator) -> Array:
	var lines: Array = []
	var c := gd.get_character(m["id"])
	m["xp"] = int(m["xp"]) + amount
	var level := int(c.get("level", 1))
	while level < MAX_LEVEL and int(m["xp"]) >= xp_for_level(level + 1):
		level += 1
		var mult: Dictionary = CharacterGen.CLASSES.get(c.get("class", ""), {})
		var gains: Array = []
		for k: String in GROWTH:
			var g := int(round(GROWTH[k] * float(mult.get(k, 1.0)) * rng.randf_range(0.6, 1.4)))
			if k != "mp" or float(mult.get("mp", 1.0)) > 0.0:
				g = maxi(g, 1)
			c["stats"][k] = int(c["stats"][k]) + g
			if k == "hp" or k == "mp":
				m[k] = int(m[k]) + g
		c["level"] = level
		lines.append("%s reaches level %d!" % [c["name"], level])
	return lines


static func add_item(gd: GameData, id: String, n: int = 1) -> void:
	var inv: Dictionary = ensure(gd)["inventory"]
	inv[id] = int(inv.get(id, 0)) + n
	if int(inv[id]) <= 0:
		inv.erase(id)


## Everyone back to full HP and MP, statuses cleared (inns, waking up).
static func restore_all(gd: GameData) -> void:
	for m: Dictionary in ensure(gd)["members"]:
		var c := gd.get_character(m["id"])
		m["hp"] = int(c["stats"]["hp"])
		m["mp"] = int(c["stats"]["mp"])
		m["status"] = {}


## Brings fallen members back with full HP (chapels).
static func revive_fallen(gd: GameData) -> int:
	var n := 0
	for m: Dictionary in ensure(gd)["members"]:
		if int(m["hp"]) <= 0:
			m["hp"] = int(gd.get_character(m["id"])["stats"]["hp"])
			n += 1
		m["status"] = {}
	return n


## What the party loses when everyone falls, per the world's battle rules.
## Returns lines to show. Levels are never lost, only progress toward the next.
static func apply_death_penalty(gd: GameData, rules: Dictionary, rng: RandomNumberGenerator) -> Array:
	var p := ensure(gd)
	var lines: Array = []
	var lost_gold := int(floor(int(p["gold"]) * int(rules.get("death_gold", 50)) / 100.0))
	p["gold"] = int(p["gold"]) - lost_gold
	if lost_gold > 0:
		lines.append("You lost %d gold." % lost_gold)
	var xp_pct := int(rules.get("death_xp", 0))
	if xp_pct > 0:
		for m: Dictionary in p["members"]:
			var floor_xp := xp_for_level(int(gd.get_character(m["id"]).get("level", 1)))
			var progress := int(m["xp"]) - floor_xp
			m["xp"] = int(m["xp"]) - int(progress * xp_pct / 100.0)
		lines.append("Some hard-won experience fades.")
	var item_pct := int(rules.get("death_items", 0))
	if item_pct > 0:
		var inv: Dictionary = p["inventory"]
		var lost := 0
		for id: String in inv.keys():
			var n := int(inv[id])
			var take := 0
			for i in n:
				if rng.randi_range(1, 100) <= item_pct:
					take += 1
			lost += take
			add_item(gd, id, -take)
		if lost > 0:
			lines.append("%d item(s) were lost." % lost)
	restore_all(gd)
	return lines
