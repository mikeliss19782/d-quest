class_name BattleEngine
extends RefCounted
## The rules of a turn based battle, with no drawing at all (so it can be
## tested headless and shown by any battle view).
##
## Each round every standing hero picks a command, then everyone acts in
## order of agility (with some luck). run_round() returns the round as a list
## of events; the battle screen plays them one by one.
##
## Commands (one per hero, by party slot):
##   {"act": "attack", "target": foe_index}
##   {"act": "spell", "spell": "Heal", "target": index}   target side depends on the spell
##   {"act": "defend"}
##   {"act": "item", "item": "bitterleaf", "target": hero_index}
##   {"act": "run"}                                       the whole party tries to flee
##
## Events: {"text": "...", "fx": "", "side": "hero"|"foe", "idx": i,
##          "actor_side": "hero"|"foe", "actor_idx": j}
## fx is a hint for the view: hit, heal, down, spell, buff, miss, run.

const BOSS_HP := 3.0
const BOSS_STAT := 1.2
const BOSS_REWARD := 3.0

var gd: GameData
var rules: Dictionary
var rng: RandomNumberGenerator
var heroes: Array = []
var foes: Array = []
var boss := false
var outcome := "" # "", "win", "lose", "fled"
var round_no := 0
var _content: Dictionary


func _init(p_gd: GameData, enemy_defs: Array, p_rng: RandomNumberGenerator, p_boss: bool = false) -> void:
	gd = p_gd
	rng = p_rng
	boss = p_boss
	rules = BattleRules.of(gd)
	_content = ContentDB.battle()
	var party := PartyState.ensure(gd)
	for i in party["members"].size():
		var m: Dictionary = party["members"][i]
		var c := gd.get_character(m["id"])
		var s: Dictionary = c["stats"]
		heroes.append({
			"side": "hero", "idx": i, "ref": m["id"], "name": c["name"], "class": c.get("class", ""),
			"level": int(c.get("level", 1)), "sprite": int(c.get("sprite", 0)),
			"hp": int(m["hp"]), "max_hp": int(s["hp"]), "mp": int(m["mp"]), "max_mp": int(s["mp"]),
			"atk": int(s["atk"]), "def": int(s["def"]), "agi": int(s["agi"]),
			"spells": c.get("spells", []), "status": (m.get("status", {}) as Dictionary).duplicate(),
			"defending": false,
		})
	# Same kind twice: "Bog Wolf A", "Bog Wolf B".
	var counts := {}
	for e: Dictionary in enemy_defs:
		counts[e["name"]] = int(counts.get(e["name"], 0)) + 1
	var seen := {}
	for i in enemy_defs.size():
		var e: Dictionary = enemy_defs[i]
		var nm: String = e["name"]
		if int(counts[nm]) > 1:
			nm += " " + "ABCDEFGH"[int(seen.get(e["name"], 0))]
			seen[e["name"]] = int(seen.get(e["name"], 0)) + 1
		var s: Dictionary = e["stats"]
		var k_hp := BOSS_HP if boss else 1.0
		var k := BOSS_STAT if boss else 1.0
		var k_r := BOSS_REWARD if boss else 1.0
		var hp := maxi(1, int(round(int(s["hp"]) * k_hp)))
		foes.append({
			"side": "foe", "idx": i, "ref": e["id"], "name": nm, "level": int(e.get("level", 1)),
			"hp": hp, "max_hp": hp, "mp": int(s.get("mp", 0)), "max_mp": int(s.get("mp", 0)),
			"atk": int(round(int(s["atk"]) * k)), "def": int(round(int(s["def"]) * k)), "agi": int(s["agi"]),
			"abilities": e.get("abilities", []), "element": e.get("element", "none"),
			"weakness": e.get("weakness", ""), "xp": int(round(int(e.get("xp", 1)) * k_r)),
			"gold": int(round(int(e.get("gold", 0)) * k_r)), "drops": e.get("drops", []),
			"sprite": e.get("sprite", {}), "family": e.get("family", ""), "status": {}, "defending": false,
		})


# --- queries -----------------------------------------------------------------

static func alive(c: Dictionary) -> bool:
	return int(c["hp"]) > 0


func living(side: Array) -> Array:
	return side.filter(func(c: Dictionary) -> bool: return alive(c))


## Heroes who get a command this round (standing and awake).
func can_act(h: Dictionary) -> bool:
	return alive(h) and int(h["status"].get("sleep", 0)) <= 0


func spell_def(spell_name: String) -> Dictionary:
	return _content.get("spells", {}).get(spell_name, {})


func can_cast(h: Dictionary, spell_name: String) -> bool:
	var sp := spell_def(spell_name)
	return not sp.is_empty() and int(h["mp"]) >= int(sp.get("mp", 0))


## Which side a spell or item is aimed at: "enemy", "all_enemies", "ally", "party", "fallen".
func spell_target(spell_name: String) -> String:
	return spell_def(spell_name).get("target", "enemy")


static func item_target(item_id: String) -> String:
	return "fallen" if ContentDB.item_def(item_id).get("effect", "") == "revive" else "ally"


# --- a round ---------------------------------------------------------------------

func run_round(commands: Array) -> Array:
	var ev: Array = []
	round_no += 1
	for c: Dictionary in heroes + foes:
		c["defending"] = false
	for i in commands.size():
		var cmd: Dictionary = commands[i] if commands[i] is Dictionary else {}
		if cmd.get("act", "") == "run":
			if _try_run(heroes[i], ev):
				return ev
			commands = [] # the party lost its turn trying
			break
	for i in commands.size():
		if commands[i] is Dictionary and commands[i].get("act", "") == "defend" and alive(heroes[i]):
			heroes[i]["defending"] = true

	var order: Array = living(heroes) + living(foes)
	for c: Dictionary in order:
		c["speed"] = float(c["agi"]) * rng.randf_range(0.55, 1.0) + rng.randf() * 0.01
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["speed"]) > float(b["speed"]))

	for c: Dictionary in order:
		if outcome != "" or not alive(c):
			continue
		var sl := int(c["status"].get("sleep", 0))
		if sl > 0:
			if rng.randf() < 0.34 or sl <= 1:
				c["status"].erase("sleep")
				_say(ev, "%s wakes up." % c["name"], "", c)
			else:
				c["status"]["sleep"] = sl - 1
				_say(ev, "%s is fast asleep." % c["name"], "", c)
			continue
		if c["side"] == "hero":
			var cmd: Dictionary = commands[c["idx"]] if c["idx"] < commands.size() and commands[c["idx"]] is Dictionary else {}
			_hero_act(c, cmd, ev)
		else:
			_foe_act(c, ev)
		_check_end()

	if outcome == "":
		_end_of_round(ev)
		_check_end()
	return ev


func _check_end() -> void:
	if outcome != "":
		return
	if living(foes).is_empty():
		outcome = "win"
	elif living(heroes).is_empty():
		outcome = "lose"


func _end_of_round(ev: Array) -> void:
	for c: Dictionary in living(heroes) + living(foes):
		var st: Dictionary = c["status"]
		if st.get("poison", false):
			var d := maxi(1, int(c["max_hp"]) / 12)
			_hurt(c, d)
			_say(ev, "Poison burns %s for %d." % [c["name"], d], "hit", c, c)
			if not alive(c):
				_say(ev, _down_text(c), "down", c, c)
		for k: String in ["ward", "buff"]:
			if st.has(k):
				st[k] = int(st[k]) - 1
				if int(st[k]) <= 0:
					st.erase(k)


func _try_run(h: Dictionary, ev: Array) -> bool:
	_say(ev, "%s tries to run..." % h["name"], "run", h, h)
	var chance := 0.0
	if not boss:
		var ha := _avg_agi(living(heroes))
		var fa := maxf(1.0, _avg_agi(living(foes)))
		chance = clampf(float(rules["run_chance"]) * ha / fa, 5.0, 95.0)
		if int(rules["run_chance"]) <= 0:
			chance = 0.0
	if rng.randf() * 100.0 < chance:
		outcome = "fled"
		_say(ev, "The party escapes!", "run", h, h)
		return true
	_say(ev, "There is no escape!" if boss else "But the way is blocked!", "", h, h)
	return false


func _avg_agi(cs: Array) -> float:
	if cs.is_empty():
		return 1.0
	var t := 0.0
	for c: Dictionary in cs:
		t += float(c["agi"])
	return t / cs.size()


# --- heroes ----------------------------------------------------------------------

func _hero_act(h: Dictionary, cmd: Dictionary, ev: Array) -> void:
	match cmd.get("act", ""):
		"attack":
			var t := _retarget(foes, int(cmd.get("target", 0)))
			if not t.is_empty():
				_attack(h, t, ev)
		"spell":
			_cast(h, str(cmd.get("spell", "")), int(cmd.get("target", 0)), ev)
		"defend":
			_say(ev, "%s braces for the blow." % h["name"], "", h, h)
		"item":
			_use_item(h, str(cmd.get("item", "")), int(cmd.get("target", 0)), ev)


## The chosen target, or another standing one if it already fell.
func _retarget(side: Array, i: int) -> Dictionary:
	if i >= 0 and i < side.size() and alive(side[i]):
		return side[i]
	var l := living(side)
	return {} if l.is_empty() else SeedUtil.pick(rng, l)


func _attack(a: Dictionary, t: Dictionary, ev: Array, mult: float = 1.0, verb: String = "attacks") -> void:
	var miss := 0.04 + clampf((float(t["agi"]) - float(a["agi"])) / 400.0, 0.0, 0.12)
	if rng.randf() < miss:
		_say(ev, "%s %s! %s dodges." % [a["name"], verb, t["name"]], "miss", t, a)
		return
	var crit: bool = a["side"] == "hero" and rng.randf() < 1.0 / 24.0
	var d := 0
	if crit:
		d = int(round(_atk(a) * rng.randf_range(0.9, 1.1)))
	else:
		d = _phys(a, t, mult)
	if t["defending"]:
		d = d / 2
	_hurt(t, d)
	var txt := "%s %s! %s%s takes %d damage." % [a["name"], verb, "A mighty blow! " if crit else "", t["name"], d]
	if d == 0:
		txt = "%s %s! %s takes no damage." % [a["name"], verb, t["name"]]
	_say(ev, txt, "hit", t, a)
	_after_hit(t, ev, a)


func _atk(c: Dictionary) -> float:
	return float(c["atk"]) * (1.5 if c["status"].has("buff") else 1.0)


func _def(c: Dictionary) -> float:
	return float(c["def"]) * (1.6 if c["status"].has("ward") else 1.0)


## Classic formula: (attack - defense / 2), with some spread.
func _phys(a: Dictionary, t: Dictionary, mult: float) -> int:
	var base := (_atk(a) - _def(t) / 2.0) * mult
	if base < _atk(a) / 6.0:
		base = _atk(a) / 6.0 * rng.randf_range(0.0, 1.0)
	return maxi(0, int(round(base * rng.randf_range(0.8, 1.0))))


func _hurt(c: Dictionary, d: int) -> void:
	c["hp"] = maxi(0, int(c["hp"]) - d)


func _after_hit(t: Dictionary, ev: Array, by: Dictionary) -> void:
	if not alive(t):
		_say(ev, _down_text(t), "down", t, by)
	elif t["status"].has("sleep") and rng.randf() < 0.5:
		t["status"].erase("sleep")
		_say(ev, "%s wakes up!" % t["name"], "", t, by)


func _down_text(c: Dictionary) -> String:
	return ("%s is defeated!" if c["side"] == "foe" else "%s falls!") % c["name"]


func _cast(h: Dictionary, spell_name: String, target: int, ev: Array) -> void:
	var sp := spell_def(spell_name)
	if sp.is_empty():
		return
	if not can_cast(h, spell_name):
		_say(ev, "%s tries %s, but lacks the MP." % [h["name"], spell_name], "", h, h)
		return
	h["mp"] = int(h["mp"]) - int(sp["mp"])
	_say(ev, "%s casts %s!" % [h["name"], spell_name], "spell", h, h)
	var power := float(sp.get("power", 10)) + int(h["level"]) * 1.5
	match sp.get("type", ""):
		"damage":
			var targets: Array = living(foes) if sp.get("target", "") == "all_enemies" else [_retarget(foes, target)]
			for t: Dictionary in targets:
				if t.is_empty():
					continue
				var d := power * rng.randf_range(0.85, 1.15)
				var el: String = sp.get("element", "")
				var note := ""
				if el != "" and el == t["weakness"]:
					d *= 1.5
					note = " It's weak to %s!" % el
				elif el != "" and el == t["element"]:
					d *= 0.5
				var di := int(round(d))
				_hurt(t, di)
				_say(ev, "%s takes %d damage.%s" % [t["name"], di, note], "hit", t, h)
				_after_hit(t, ev, h)
		"heal":
			var t := _retarget(heroes, target)
			if not t.is_empty():
				_heal(t, int(round(power * rng.randf_range(0.9, 1.1))), ev, h)
		"sleep":
			for t: Dictionary in living(foes):
				var chance := float(sp.get("power", 50)) / 100.0 * (0.5 if boss else 1.0)
				if rng.randf() < chance:
					t["status"]["sleep"] = 3
					_say(ev, "%s falls asleep." % t["name"], "buff", t, h)
				else:
					_say(ev, "%s resists." % t["name"], "miss", t, h)
		"ward":
			for t: Dictionary in living(heroes):
				t["status"]["ward"] = int(sp.get("power", 3)) + 1
			_say(ev, "A shimmering ward surrounds the party.", "buff", h, h)
		"revive":
			var t: Dictionary = heroes[target] if target >= 0 and target < heroes.size() else {}
			if t.is_empty() or alive(t):
				_say(ev, "But nothing happens.", "", h, h)
			else:
				t["hp"] = maxi(1, int(int(t["max_hp"]) * float(sp.get("power", 50)) / 100.0))
				t["status"] = {}
				_say(ev, "%s rises again!" % t["name"], "heal", t, h)
		"escape":
			if boss:
				_say(ev, "The smoke clears. There is no escape!", "", h, h)
			else:
				outcome = "fled"
				_say(ev, "Smoke fills the air. The party slips away!", "run", h, h)


func _heal(t: Dictionary, amount: int, ev: Array, by: Dictionary) -> void:
	var before := int(t["hp"])
	t["hp"] = mini(int(t["max_hp"]), before + amount)
	_say(ev, "%s recovers %d HP." % [t["name"], int(t["hp"]) - before], "heal", t, by)


func _use_item(h: Dictionary, item_id: String, target: int, ev: Array) -> void:
	var it := ContentDB.item_def(item_id)
	var inv: Dictionary = PartyState.ensure(gd)["inventory"]
	if it.is_empty() or int(inv.get(item_id, 0)) <= 0:
		_say(ev, "%s reaches for an item, but there are none left." % h["name"], "", h, h)
		return
	var t: Dictionary = heroes[target] if target >= 0 and target < heroes.size() else h
	var eff: String = it.get("effect", "")
	if eff != "revive" and not alive(t):
		t = h
	PartyState.add_item(gd, item_id, -1)
	_say(ev, "%s uses %s." % [h["name"], it["name"]], "", h, h)
	match eff:
		"heal":
			_heal(t, int(it.get("power", 30)), ev, h)
		"mp":
			var before := int(t["mp"])
			t["mp"] = mini(int(t["max_mp"]), before + int(it.get("power", 10)))
			_say(ev, "%s recovers %d MP." % [t["name"], int(t["mp"]) - before], "heal", t, h)
		"cure":
			t["status"].erase("poison")
			_say(ev, "%s is cured." % t["name"], "heal", t, h)
		"wake":
			for x: Dictionary in heroes:
				x["status"].erase("sleep")
			_say(ev, "The bell rings out. Everyone is wide awake.", "heal", t, h)
		"revive":
			if alive(t):
				_say(ev, "But nothing happens.", "", t, h)
			else:
				t["hp"] = maxi(1, int(int(t["max_hp"]) * float(it.get("power", 25)) / 100.0))
				t["status"] = {}
				_say(ev, "%s rises again!" % t["name"], "heal", t, h)


# --- monsters --------------------------------------------------------------------

func _foe_act(f: Dictionary, ev: Array) -> void:
	var targets := living(heroes)
	if targets.is_empty():
		return
	var t: Dictionary = SeedUtil.pick(rng, targets)
	var abilities: Array = f["abilities"]
	if not abilities.is_empty() and rng.randf() < (0.5 if boss else 0.33):
		var ab: String = SeedUtil.pick(rng, abilities)
		_use_ability(f, ab, t, ev)
	else:
		_attack(f, t, ev)


func _ability_rule(ab: String) -> Dictionary:
	for r: Dictionary in _content.get("abilities", []):
		for word: String in r["match"]:
			if word.to_lower() in ab.to_lower():
				return r
	return {"effect": "heavy", "power": 1.3}


func _use_ability(f: Dictionary, ab: String, t: Dictionary, ev: Array) -> void:
	var r := _ability_rule(ab)
	var p := float(r.get("power", 1.0))
	match r["effect"]:
		"group":
			_say(ev, "%s uses %s!" % [f["name"], ab], "spell", f, f)
			for h: Dictionary in living(heroes):
				var d := _phys(f, h, p)
				if h["defending"]:
					d = d / 2
				_hurt(h, d)
				_say(ev, "%s takes %d damage." % [h["name"], d], "hit", h, f)
				_after_hit(h, ev, f)
		"buff":
			f["status"]["buff"] = 3
			_say(ev, "%s uses %s! Its power swells." % [f["name"], ab], "buff", f, f)
		"drain":
			var d := _phys(f, t, p)
			_hurt(t, d)
			f["hp"] = mini(int(f["max_hp"]), int(f["hp"]) + d)
			_say(ev, "%s uses %s! %s loses %d HP to it." % [f["name"], ab, t["name"], d], "hit", t, f)
			_after_hit(t, ev, f)
		"steal":
			var party := PartyState.ensure(gd)
			var n := mini(int(party["gold"]), int(f["level"]) * 3 + rng.randi_range(1, 10))
			party["gold"] = int(party["gold"]) - n
			_say(ev, "%s steals %d gold!" % [f["name"], n] if n > 0 else "%s grabs for your purse, but it's empty." % f["name"], "hit", t, f)
		"sleep":
			if rng.randf() * 100.0 < p:
				t["status"]["sleep"] = 3
				_say(ev, "%s uses %s! %s is held fast and drifts off." % [f["name"], ab, t["name"]], "buff", t, f)
			else:
				_say(ev, "%s uses %s! %s shakes it off." % [f["name"], ab, t["name"]], "miss", t, f)
		"poison":
			var d := _phys(f, t, p)
			_hurt(t, d)
			var txt := "%s uses %s! %s takes %d damage." % [f["name"], ab, t["name"], d]
			if alive(t) and rng.randf() < 0.5:
				t["status"]["poison"] = true
				txt += " Poisoned!"
			_say(ev, txt, "hit", t, f)
			_after_hit(t, ev, f)
		"magic":
			# Spells ignore most armor.
			var d := int(round(_atk(f) * p * 0.7 * rng.randf_range(0.85, 1.15)))
			if t["status"].has("ward"):
				d = d / 2
			_hurt(t, d)
			_say(ev, "%s uses %s! %s takes %d damage." % [f["name"], ab, t["name"], d], "hit", t, f)
			_after_hit(t, ev, f)
		"heal":
			var before := int(f["hp"])
			f["hp"] = mini(int(f["max_hp"]), before + int(int(f["max_hp"]) * p))
			_say(ev, "%s uses %s and recovers %d HP." % [f["name"], ab, int(f["hp"]) - before], "heal", f, f)
		"guard":
			f["defending"] = true
			_say(ev, "%s uses %s! It's hard to hit now." % [f["name"], ab], "buff", f, f)
		_:
			_attack(f, t, ev, p, "uses " + ab)


func _say(ev: Array, text: String, fx: String = "", target: Dictionary = {}, actor: Dictionary = {}) -> void:
	ev.append({
		"text": text, "fx": fx,
		"side": target.get("side", ""), "idx": int(target.get("idx", -1)),
		"actor_side": actor.get("side", ""), "actor_idx": int(actor.get("idx", -1)),
	})


# --- after the battle ---------------------------------------------------------------

## Copies HP, MP and lasting statuses back to the saved party.
func write_back() -> void:
	var party := PartyState.ensure(gd)
	for h: Dictionary in heroes:
		var m: Dictionary = party["members"][h["idx"]]
		m["hp"] = int(h["hp"])
		m["mp"] = int(h["mp"])
		var st := {}
		if h["status"].get("poison", false) and alive(h):
			st["poison"] = true
		m["status"] = st


## Experience, gold and drops for a win (already scaled by the world's rates).
## Applies them to the party and returns {"xp", "gold", "items": [ids], "lines": [...]}.
func claim_rewards() -> Dictionary:
	write_back()
	var xp := 0
	var gold := 0
	var items: Array = []
	for f: Dictionary in foes:
		xp += int(f["xp"])
		gold += int(f["gold"])
		var drops: Array = f["drops"]
		if drops.is_empty():
			if rng.randf() < 0.125:
				items.append(_random_drop())
		else:
			for d: Dictionary in drops:
				if rng.randf() < float(d.get("chance", 0.1)):
					items.append(d["item"])
	xp = int(round(xp * int(rules["xp_rate"]) / 100.0))
	gold = int(round(gold * int(rules["gold_rate"]) / 100.0))
	var party := PartyState.ensure(gd)
	party["gold"] = int(party["gold"]) + gold
	var lines: Array = ["Victory! Each fighter earns %d XP." % xp if living(heroes).size() > 1 else "Victory! %d XP earned." % xp]
	if gold > 0:
		lines.append("Found %d gold." % gold)
	for id: String in items:
		PartyState.add_item(gd, id)
		lines.append("The enemy dropped %s." % ContentDB.item_def(id).get("name", id))
	for h: Dictionary in heroes:
		if alive(h):
			lines.append_array(PartyState.add_xp(gd, party["members"][h["idx"]], xp, rng))
	return {"xp": xp, "gold": gold, "items": items, "lines": lines}


## Cheap items drop more often than dear ones.
func _random_drop() -> String:
	var its: Array = _content.get("items", [])
	var total := 0.0
	for it: Dictionary in its:
		total += 1.0 / maxf(1.0, float(it.get("price", 10)))
	var r := rng.randf() * total
	for it: Dictionary in its:
		r -= 1.0 / maxf(1.0, float(it.get("price", 10)))
		if r <= 0.0:
			return it["id"]
	return its[0]["id"]
