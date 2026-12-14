extends RefCounted
## Temple traits: the independent rolls that make one Season's temple unlike the last.
##
## Nothing here is a preset. Each trait is rolled on its own (with a little nudging between them,
## so a cliff temple is likelier to have a waterfall ledge than a lakeside one), and any mix can
## come up: a gilded forest temple with a hot spring, a half-ruined lakeside temple with a cave
## shrine, a strict mirrored temple on a cliff with a dangerous lookout.
##
## The traits come from their own random stream (seeded from the Season's seed), so a temple that
## has to be laid out again after a failed attempt keeps the same character.
##
## Result (stored as layout["traits"]):
##   terrain    peak, cliff, valley, riverside, forest, lakeside (the layout's "site")
##   character  gilded, humble, worn, ruined
##   order      strict (mirrored), loose, or "" (the plan decides)
##   specials   any of SPECIALS' keys
##   outside    village, road, wilds: what lies beyond the walls
##   back_path  a hidden gate in a side wall
##   drop_side  "E", "W" or "": the side of the grounds that falls away as a sheer drop
##
## What each one does to play is in scripts/temple_features.gd.

const TERRAINS := ["peak", "cliff", "valley", "riverside", "forest", "lakeside"]

const CHARACTERS := {
	"gilded": {"weight": 0.18, "text": "rich and gilded, its roofs bright with new tiles"},
	"humble": {"weight": 0.32, "text": "humble and plain, built by the monks' own hands"},
	"worn": {"weight": 0.32, "text": "old and worn, patched more often than rebuilt"},
	"ruined": {"weight": 0.18, "text": "half in ruins, with whole halls fallen in"},
}

## Rare places. chance is the base chance; terrain adds to it.
const SPECIALS := {
	"hot_spring": {"name": "Hot Spring", "chance": 0.22, "terrain": {"peak": 0.18, "cliff": 0.14, "forest": 0.06},
		"text": "a hot spring steams in a corner of the grounds"},
	"pagoda": {"name": "Relic Pagoda", "chance": 0.25, "terrain": {"valley": 0.08, "lakeside": 0.08},
		"text": "a tall pagoda keeps the temple's relics"},
	"cave_shrine": {"name": "Cave Shrine", "chance": 0.22, "terrain": {"cliff": 0.2, "peak": 0.12, "forest": 0.06},
		"text": "a shrine is cut into the rock at the back of the grounds, far from anyone"},
	"waterfall_ledge": {"name": "Waterfall Ledge", "chance": 0.16, "terrain": {"cliff": 0.24, "riverside": 0.14, "forest": 0.12, "peak": 0.08},
		"text": "a waterfall spills past a slippery ledge where monks sit to meditate"},
	"library_tower": {"name": "Library Tower", "chance": 0.2, "terrain": {},
		"text": "a narrow library tower holds more scrolls than anyone has read"},
	"cliff_lookout": {"name": "Cliff Lookout", "chance": 0.0, "terrain": {"cliff": 0.8, "peak": 0.55},
		"text": "a lookout hangs over a sheer drop"},
}

const OUTSIDE := {
	"village": "a village sits at the foot of the temple's stairs",
	"road": "a pilgrims' road winds past the Mountain Gate",
	"wilds": "nothing but wilderness lies beyond the walls",
}

## Colour themes: each a set of colours that belong together (roof glaze, columns, walls, the
## painted band under the eaves), so a temple can have blue roofs and yellow columns without
## looking like a paint box. Buildings vary inside their temple's theme: the sacred ones get the
## main glaze and walls, the rest pick between the theme's alternatives, and every colour gets a
## little jitter. weight_rich and weight_poor say how likely each is on a rich or a poor temple.
const THEMES := {
	"imperial": {"name": "imperial gold", "roof": Color(0.86, 0.64, 0.20), "roof_alt": Color(0.48, 0.42, 0.38),
		"pillar": Color(0.66, 0.13, 0.09), "pillar_alt": Color(0.66, 0.13, 0.09), "wall": Color(0.64, 0.17, 0.12),
		"walls": [Color(0.90, 0.84, 0.70), Color(0.64, 0.17, 0.12)], "band": Color(0.18, 0.40, 0.38), "outer": Color(0.62, 0.18, 0.13),
		"gold": true, "weight_rich": 1.2, "weight_poor": 0.1},
	"azure": {"name": "azure and gold", "roof": Color(0.20, 0.33, 0.58), "roof_alt": Color(0.30, 0.38, 0.52),
		"pillar": Color(0.82, 0.60, 0.18), "pillar_alt": Color(0.62, 0.14, 0.10), "wall": Color(0.90, 0.87, 0.80),
		"walls": [Color(0.90, 0.87, 0.80), Color(0.80, 0.78, 0.74)], "band": Color(0.66, 0.14, 0.10), "outer": Color(0.84, 0.81, 0.74),
		"gold": true, "weight_rich": 1.0, "weight_poor": 0.3},
	"jade": {"name": "jade and vermilion", "roof": Color(0.24, 0.50, 0.36), "roof_alt": Color(0.34, 0.46, 0.40),
		"pillar": Color(0.66, 0.15, 0.10), "pillar_alt": Color(0.66, 0.15, 0.10), "wall": Color(0.88, 0.80, 0.60),
		"walls": [Color(0.88, 0.80, 0.60), Color(0.90, 0.86, 0.78)], "band": Color(0.22, 0.34, 0.60), "outer": Color(0.72, 0.30, 0.20),
		"gold": true, "weight_rich": 1.0, "weight_poor": 0.4},
	"turquoise": {"name": "turquoise and ochre", "roof": Color(0.18, 0.52, 0.55), "roof_alt": Color(0.28, 0.44, 0.48),
		"pillar": Color(0.78, 0.54, 0.16), "pillar_alt": Color(0.40, 0.18, 0.10), "wall": Color(0.58, 0.23, 0.16),
		"walls": [Color(0.86, 0.78, 0.62), Color(0.58, 0.23, 0.16)], "band": Color(0.90, 0.86, 0.76), "outer": Color(0.56, 0.24, 0.17),
		"gold": true, "weight_rich": 0.8, "weight_poor": 0.3},
	"mountain_slate": {"name": "slate and dark timber", "roof": Color(0.31, 0.33, 0.37), "roof_alt": Color(0.38, 0.37, 0.36),
		"pillar": Color(0.30, 0.18, 0.10), "pillar_alt": Color(0.22, 0.14, 0.09), "wall": Color(0.90, 0.88, 0.82),
		"walls": [Color(0.90, 0.88, 0.82), Color(0.62, 0.50, 0.36)], "band": Color(0.50, 0.14, 0.10), "outer": Color(0.70, 0.68, 0.64),
		"gold": false, "weight_rich": 0.4, "weight_poor": 1.3},
	"plum_dusk": {"name": "plum and black lacquer", "roof": Color(0.32, 0.27, 0.36), "roof_alt": Color(0.36, 0.34, 0.38),
		"pillar": Color(0.13, 0.11, 0.11), "pillar_alt": Color(0.42, 0.14, 0.16), "wall": Color(0.74, 0.62, 0.60),
		"walls": [Color(0.74, 0.62, 0.60), Color(0.86, 0.83, 0.80)], "band": Color(0.80, 0.62, 0.24), "outer": Color(0.46, 0.36, 0.38),
		"gold": true, "weight_rich": 0.6, "weight_poor": 0.6},
	"earthen": {"name": "terracotta and pine", "roof": Color(0.62, 0.32, 0.20), "roof_alt": Color(0.52, 0.36, 0.26),
		"pillar": Color(0.48, 0.31, 0.17), "pillar_alt": Color(0.36, 0.22, 0.12), "wall": Color(0.82, 0.68, 0.44),
		"walls": [Color(0.82, 0.68, 0.44), Color(0.90, 0.86, 0.76)], "band": Color(0.24, 0.40, 0.26), "outer": Color(0.66, 0.50, 0.34),
		"gold": false, "weight_rich": 0.5, "weight_poor": 1.2},
}

const TERRAIN_TEXT := {
	"peak": "on a misty peak",
	"cliff": "on a ledge above a sheer cliff",
	"valley": "on a green valley floor",
	"riverside": "on a riverbank under the mountain",
	"forest": "deep in an old forest",
	"lakeside": "on the shore of a mountain lake",
}


static func roll(seed_value: int, site: String, wealth: float, forced: Dictionary = {}) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, "temple traits"])
	var t := {"terrain": site}

	var cw := {}
	for k in CHARACTERS.keys():
		cw[k] = float(CHARACTERS[k]["weight"])
	cw["gilded"] += maxf(0.0, wealth - 0.6) * 0.8
	cw["ruined"] += maxf(0.0, 0.35 - wealth) * 0.8
	t["character"] = forced.get("character", _pick(r, cw))

	var o := r.randf()
	t["order"] = forced.get("order", "strict" if o < 0.3 else ("loose" if o < 0.6 else ""))

	var specials: Array = []
	for k in SPECIALS.keys():
		var def: Dictionary = SPECIALS[k]
		var chance := float(def["chance"]) + float(def["terrain"].get(site, 0.0))
		if k == "pagoda" and t["character"] == "gilded":
			chance += 0.2
		if r.randf() < chance:
			specials.append(k)
	if forced.has("specials"):
		specials = forced["specials"].duplicate()
	t["specials"] = specials

	var ow := {"village": 0.3, "road": 0.35, "wilds": 0.35}
	match site:
		"valley", "lakeside", "riverside":
			ow["village"] += 0.4
		"peak", "cliff":
			ow["wilds"] += 0.3
			ow["village"] -= 0.15
		"forest":
			ow["wilds"] += 0.5
	t["outside"] = forced.get("outside", _pick(r, ow))
	t["back_path"] = forced.get("back_path", r.randf() < 0.3)
	var drop := ""
	if site == "cliff" or site == "peak" or specials.has("cliff_lookout"):
		drop = "E" if r.randf() < 0.5 else "W"
	t["drop_side"] = forced.get("drop_side", drop)
	var rich: float = 1.0 if t["character"] == "gilded" else (0.0 if t["character"] in ["ruined", "humble"] else 0.5)
	var tw := {}
	for k in THEMES.keys():
		tw[k] = lerpf(float(THEMES[k]["weight_poor"]), float(THEMES[k]["weight_rich"]), rich)
	t["theme"] = forced.get("theme", _pick(r, tw))
	return t


## The colours one building gets inside its temple's theme: sacred halls take the main glaze,
## walls and columns; others pick among the theme's alternatives. Worn and ruined temples
## have faded, greyer paint. Same seed, same colours.
static func building_colours(traits: Dictionary, room_id: String, seed_value: int) -> Dictionary:
	var th: Dictionary = THEMES.get(traits.get("theme", ""), THEMES["mountain_slate"])
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, room_id, "colours"])
	var sacred: bool = room_id in ["buddha_hall", "sword_hall", "ancestor_hall", "scripture_pavilion", "library_tower", "prior_quarters", "bell_tower", "drum_tower", "river_shrine"]
	var plain: bool = room_id in ["woodshed", "granary", "works_yard", "forge_court"]
	var roof: Color = th["roof"] if sacred or r.randf() < 0.55 else th["roof_alt"]
	var pillar: Color = th["pillar"] if sacred or r.randf() < 0.7 else th["pillar_alt"]
	var walls: Array = th["walls"]
	var wall: Color = th["wall"] if sacred else walls[r.randi_range(0, walls.size() - 1)]
	if plain:
		roof = th["roof_alt"]
		pillar = th["pillar_alt"]
		wall = Color(0.55, 0.42, 0.30)
	var fade: float = {"gilded": 0.0, "humble": 0.12, "worn": 0.22, "ruined": 0.35}.get(traits.get("character", "worn"), 0.2)
	var jit := func(c: Color, amt: float) -> Color:
		var k := r.randf_range(1.0 - amt, 1.0 + amt)
		var faded := c.lerp(Color(c.get_luminance(), c.get_luminance(), c.get_luminance()), fade).lerp(Color(0.5, 0.48, 0.45), fade * 0.3)
		return Color(clampf(faded.r * k, 0, 1), clampf(faded.g * k, 0, 1), clampf(faded.b * k, 0, 1))
	return {
		"roof": jit.call(roof, 0.07), "pillar": jit.call(pillar, 0.05), "wall": jit.call(wall, 0.04),
		"band": jit.call(th["band"], 0.05), "gold": bool(th["gold"]) and (sacred or traits.get("character", "") == "gilded"),
		"theme_name": th["name"],
	}


## One plain sentence for the Season's opening note and the Chronicle.
static func describe(t: Dictionary) -> String:
	var parts: Array = []
	parts.append("The temple stands %s, %s." % [TERRAIN_TEXT.get(t.get("terrain", ""), "in the mountains"),
		CHARACTERS.get(t.get("character", "worn"), CHARACTERS["worn"])["text"]])
	for s in t.get("specials", []):
		if SPECIALS.has(s):
			parts.append(String(SPECIALS[s]["text"]).capitalize().left(1) + String(SPECIALS[s]["text"]).substr(1) + ".")
	parts.append(String(OUTSIDE.get(t.get("outside", ""), "")).left(1).to_upper() + String(OUTSIDE.get(t.get("outside", ""), "")).substr(1) + ".")
	return " ".join(parts)


static func _pick(r: RandomNumberGenerator, w: Dictionary) -> String:
	var total := 0.0
	for k in w.keys():
		total += maxf(0.0, float(w[k]))
	var x := r.randf() * total
	for k in w.keys():
		x -= maxf(0.0, float(w[k]))
		if x <= 0.0:
			return k
	return w.keys()[0]
