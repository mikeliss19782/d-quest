class_name CharacterGen
extends RefCounted
## Generates the hero party and the story's key characters (king, sage,
## villain), tied to the lore so names line up everywhere.

const CLASSES := {
	"Hero":    {"hp": 1.1, "mp": 0.7, "atk": 1.1, "def": 1.1, "agi": 1.0, "spells": ["Heal", "Spark"]},
	"Warrior": {"hp": 1.4, "mp": 0.0, "atk": 1.4, "def": 1.3, "agi": 0.8, "spells": []},
	"Mage":    {"hp": 0.7, "mp": 1.6, "atk": 0.6, "def": 0.7, "agi": 1.1, "spells": ["Firebolt", "Frost", "Sleep"]},
	"Priest":  {"hp": 0.9, "mp": 1.3, "atk": 0.8, "def": 0.9, "agi": 0.9, "spells": ["Heal", "Ward", "Revive"]},
	"Rogue":   {"hp": 0.9, "mp": 0.4, "atk": 1.0, "def": 0.8, "agi": 1.5, "spells": ["Smoke"]},
}


static func generate(gd: GameData, rng: RandomNumberGenerator, _opts: Dictionary) -> void:
	var names := NameGen.new(rng)
	var lore: Dictionary = gd.data["lore"]
	var chars: Array = []
	var party_classes: Array = ["Hero"] + SeedUtil.shuffle(rng, ["Warrior", "Mage", "Priest", "Rogue"]).slice(0, 3)
	for i in party_classes.size():
		var cls: String = party_classes[i]
		var m: Dictionary = CLASSES[cls]
		chars.append({
			"id": "hero" if i == 0 else "ally_%d" % i,
			"name": names.person(),
			"role": "hero" if i == 0 else "party",
			"class": cls,
			"level": 1,
			"stats": {
				"hp": int(round(20 * float(m["hp"]))), "mp": int(round(10 * float(m["mp"]))),
				"atk": int(round(6 * float(m["atk"]))), "def": int(round(5 * float(m["def"]))),
				"agi": int(round(5 * float(m["agi"]))),
			},
			"spells": m["spells"],
			"sprite": i if i < 4 else 0,
			"bio": "",
		})
	chars[0]["bio"] = "Born with %s. Sets out from %s." % [lore.get("hero_mark", "a strange fate"), lore.get("capital", "the capital")]
	chars.append({"id": "king", "name": "King " + names.person(), "role": "king", "class": "Royal", "sprite": 5,
		"bio": "Ruler of %s, keeper of a fading peace." % lore.get("capital", "the capital")})
	chars.append({"id": "sage", "name": names.person() + " the Sage", "role": "sage", "class": "Sage", "sprite": 3,
		"bio": "Remembers where the %s was hidden." % lore.get("artifact", "relic")})
	var v: Dictionary = lore.get("villain", {"name": "The Foe", "title": ""})
	chars.append({"id": "villain", "name": v["name"], "role": "villain", "class": "Archfoe", "sprite": 7,
		"bio": "%s, %s." % [v["name"], v["title"]]})
	gd.data["characters"] = chars
