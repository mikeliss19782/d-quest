class_name NameGen
extends RefCounted
## Builds names from the syllables in data/name_parts.json.
## Keeps track of names already used so one game never repeats a name.

var rng: RandomNumberGenerator
var _used: Dictionary = {}


func _init(p_rng: RandomNumberGenerator) -> void:
	rng = p_rng


func make(style: String = "person") -> String:
	var parts: Dictionary = ContentDB.name_parts()["styles"].get(style, ContentDB.name_parts()["styles"]["person"])
	for _attempt in 20:
		var n: String = SeedUtil.pick(rng, parts["start"])
		if rng.randf() < 0.45:
			n += SeedUtil.pick(rng, parts["middle"])
		n += SeedUtil.pick(rng, parts["end"])
		n = n.capitalize().replace(" ", "")
		if not _used.has(n):
			_used[n] = true
			return n
	return "%s%d" % [SeedUtil.pick(rng, parts["start"]), rng.randi_range(2, 99)]


func place() -> String:
	return make("place")


func person() -> String:
	return make("person")


## Marks a name as taken (for names made elsewhere or loaded from a file).
func reserve(n: String) -> void:
	_used[n] = true
