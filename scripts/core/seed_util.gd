class_name SeedUtil
extends RefCounted
## Helpers for deterministic, seeded randomness.
##
## Every generator gets its own RandomNumberGenerator derived from the game
## seed plus a key (like "enemies"), so re-rolling one part of a game never
## changes the others, and the same seed always rebuilds the same game.


## Derives a stable child seed from a parent seed and a text key.
static func derive(game_seed: int, key: String) -> int:
	return absi(("%d::%s" % [game_seed, key]).hash())


## Makes a seeded RNG for a given key.
static func rng_for(game_seed: int, key: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = derive(game_seed, key)
	return rng


## A fresh random seed (for the "generate new game" button).
static func random_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return rng.randi_range(1, 2147483646)


static func pick(rng: RandomNumberGenerator, arr: Array) -> Variant:
	if arr.is_empty():
		return null
	return arr[rng.randi_range(0, arr.size() - 1)]


## Fisher-Yates shuffle using our seeded RNG (Array.shuffle() uses the global RNG).
static func shuffle(rng: RandomNumberGenerator, arr: Array) -> Array:
	var out := arr.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out
