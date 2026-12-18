class_name WorldOptions
extends RefCounted
## Every knob of the world generator in one place: size presets, map shape,
## edge wrapping and the terrain sliders. The builder's World panel is built
## from SETTINGS below, so adding a slider here adds it to the screen too.
## Values are stored in meta.options of the game file.

## 8 named size presets (presets stop at 64000; custom goes to 128000).
const PRESETS := [
	["Small", 128], ["Medium", 512], ["Large", 1024], ["Huge", 2048],
	["Giant", 4096], ["Vast", 16000], ["Colossal", 32000], ["Titanic", 64000],
]
const MIN_SIZE := 64
const MAX_CUSTOM := 128000

const SHAPES := ["continuous", "continents"]
const SHAPE_LABELS := {"continuous": "One world", "continents": "Continents"}
## globe = east and west edges join (walk off the right, come back on the left);
## torus = every edge joins; border = hard edges with sea around them.
const EDGES := ["globe", "torus", "border"]
const EDGE_LABELS := {"globe": "Wrap E-W", "torus": "Wrap all", "border": "Hard edge"}

## Rows of the World panel. kind: preset, int, choice, percent.
## For "int" rows with auto=true, 0 means "pick automatically from the size".
const SETTINGS := [
	{"key": "size_preset", "label": "Size", "kind": "preset"},
	{"key": "world_width", "label": "Width", "kind": "int", "min": MIN_SIZE, "max": MAX_CUSTOM, "step": 64},
	{"key": "world_height", "label": "Height", "kind": "int", "min": MIN_SIZE, "max": MAX_CUSTOM, "step": 64},
	{"key": "shape", "label": "Shape", "kind": "choice", "choices": SHAPES, "labels": SHAPE_LABELS},
	{"key": "continents", "label": "Continents", "kind": "int", "min": 2, "max": 16, "step": 1},
	{"key": "edges", "label": "Edges", "kind": "choice", "choices": EDGES, "labels": EDGE_LABELS},
	{"key": "water", "label": "Water", "kind": "percent", "min": 10, "max": 85},
	{"key": "land_scale", "label": "Land size", "kind": "percent", "min": 25, "max": 400, "step": 25},
	{"key": "coast", "label": "Coastline", "kind": "percent", "min": 0, "max": 100},
	{"key": "volatility", "label": "Volatility", "kind": "percent", "min": 0, "max": 100},
	{"key": "mountains", "label": "Mountains", "kind": "percent", "min": 0, "max": 40},
	{"key": "hills", "label": "Hills", "kind": "percent", "min": 0, "max": 40},
	{"key": "forest", "label": "Forest", "kind": "percent", "min": 0, "max": 70},
	{"key": "desert", "label": "Desert", "kind": "percent", "min": 0, "max": 60},
	{"key": "swamp", "label": "Swamp", "kind": "percent", "min": 0, "max": 50},
	{"key": "snow", "label": "Snow", "kind": "percent", "min": 0, "max": 100},
	{"key": "heat", "label": "Heat", "kind": "percent", "min": 0, "max": 100},
	{"key": "rivers", "label": "Rivers", "kind": "percent", "min": 0, "max": 100},
	{"key": "lakes", "label": "Lakes", "kind": "percent", "min": 0, "max": 100},
	{"key": "regions", "label": "Regions", "kind": "int", "min": 0, "max": 64, "step": 1, "auto": true},
	{"key": "start_difficulty", "label": "Start rank", "kind": "int", "min": 1, "max": 50, "step": 1},
	{"key": "max_difficulty", "label": "Top rank", "kind": "int", "min": 0, "max": 50, "step": 1, "auto": true},
	{"key": "towns", "label": "Towns", "kind": "int", "min": 0, "max": 500, "step": 1, "auto": true},
	{"key": "caves", "label": "Caves", "kind": "int", "min": 0, "max": 300, "step": 1, "auto": true},
	{"key": "enemies", "label": "Enemy kinds", "kind": "int", "min": 0, "max": 999, "step": 1, "auto": true},
]

const HELP := {
	"size_preset": "Pick a named size, or Custom to type any width and height up to 128000.",
	"world_width": "Tiles across. Huge worlds are generated as you explore; only your edits are saved.",
	"world_height": "Tiles from top to bottom.",
	"shape": "One world joined by land and bridges, or separate continents linked by warp shrines (ships come later).",
	"continents": "How many continents, when Shape is Continents.",
	"edges": "Wrap E-W: walk off the east edge and appear in the west, like a globe. Wrap all: every edge joins. Hard edge: sea all around.",
	"water": "How much of the world is sea.",
	"land_scale": "Bigger = larger landmasses and longer coasts.",
	"coast": "How ragged and detailed coastlines are.",
	"volatility": "How fast the terrain changes as you walk: low = wide, calm stretches; high = a new kind of land every few steps. Works the same on every world size.",
	"mountains": "Share of the world that is impassable mountain.",
	"hills": "Share of the world that is hills.",
	"forest": "How much of the green land is forest.",
	"desert": "How much dry land turns to desert.",
	"swamp": "How much wet lowland turns to swamp.",
	"snow": "How far the snow reaches from the poles.",
	"heat": "Hotter worlds allow deserts further from the equator.",
	"rivers": "How many rivers cross the land (0 = none). Roads bridge them.",
	"lakes": "How many lakes dot the land.",
	"regions": "Named regions (like Crashell Swamp), each with its own theme and danger rank. 0 = automatic.",
	"start_difficulty": "Danger rank (1-50) of the region you start in.",
	"max_difficulty": "Danger rank of the hardest region. 0 = automatic from size. You can set each region by hand too.",
	"towns": "Number of towns. 0 = automatic from size.",
	"caves": "Number of caves and dungeons. 0 = automatic from size.",
	"enemies": "Kinds of monster in the bestiary (up to 999). 0 = automatic from size.",
}


static func defaults() -> Dictionary:
	return {
		"size_preset": "Large",
		"world_width": 1024,
		"world_height": 1024,
		"shape": "continuous",
		"continents": 4,
		"edges": "globe",
		"water": 44,
		"land_scale": 100,
		"coast": 50,
		"volatility": 50,
		"mountains": 7,
		"hills": 7,
		"forest": 23,
		"desert": 18,
		"swamp": 15,
		"snow": 30,
		"heat": 50,
		"rivers": 35,
		"lakes": 25,
		"regions": 0,
		"start_difficulty": 1,
		"max_difficulty": 0,
		"towns": 0,
		"caves": 0,
		"enemies": 0,
	}


static func preset_size(preset_name: String) -> int:
	for p: Array in PRESETS:
		if p[0] == preset_name:
			return p[1]
	return 0


static func preset_names() -> Array:
	return PRESETS.map(func(p: Array) -> String: return p[0])


## Options with every missing key filled from the defaults.
static func complete(opts: Dictionary) -> Dictionary:
	var o := defaults()
	o.merge(opts, true)
	o["world_width"] = clampi(int(o["world_width"]), MIN_SIZE, MAX_CUSTOM)
	o["world_height"] = clampi(int(o["world_height"]), MIN_SIZE, MAX_CUSTOM)
	return o


## Automatic region count: about 6 for small worlds, up to 40 for the largest.
static func region_count(o: Dictionary) -> int:
	if int(o.get("regions", 0)) > 0:
		return int(o["regions"])
	var size := maxi(int(o["world_width"]), int(o["world_height"]))
	var k := log(maxf(1.0, size / 128.0)) / log(2.0)
	return clampi(int(round(6 + k * 3.5)), 6, 40)


static func max_difficulty(o: Dictionary) -> int:
	if int(o.get("max_difficulty", 0)) > 0:
		return maxi(int(o["max_difficulty"]), int(o.get("start_difficulty", 1)))
	var size := maxi(int(o["world_width"]), int(o["world_height"]))
	var k := log(maxf(1.0, size / 128.0)) / log(2.0)
	return clampi(int(round(20 + k * 4)), int(o.get("start_difficulty", 1)), 50)


## Short description, e.g. "Large 1024x1024, wrap E-W".
static func describe(o: Dictionary) -> String:
	return "%dx%d %s, %s" % [int(o.get("world_width", 0)), int(o.get("world_height", 0)),
		SHAPE_LABELS.get(o.get("shape", "continuous"), ""), EDGE_LABELS.get(o.get("edges", "globe"), "")]
