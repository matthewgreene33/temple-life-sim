extends RefCounted
## The temple garden: vegetables for the kitchen and herbs for the Hall of Healing
## (systems-map.md §8 The Gardens, §4b temperature touches gardens).
##
## Each plot grows one crop. Crops need water (rain helps), weeding and the right season;
## frost kills tender plants and a heat wave dries them out. Spirit herbs planted side by
## side can cross into a rare new strain when harvested.
##
## Other systems use: store (id -> count), take(id, n), has(id, n), crop_name(id).

## Crops. days = game days to ripen. min/max = the temperature range (°C) they tolerate.
## seasons = when the gardener will plant them. spirit = can cross-pollinate.
const CROPS := {
	"cabbage": {"name": "cabbage", "type": "veg", "days": 3.5, "min": -4.0, "max": 28.0, "yield": [3, 5],
		"seasons": ["spring", "autumn", "winter"], "color": Color(0.55, 0.78, 0.45)},
	"radish": {"name": "white radish", "type": "veg", "days": 2.5, "min": -3.0, "max": 26.0, "yield": [3, 6],
		"seasons": ["spring", "autumn", "winter"], "color": Color(0.92, 0.92, 0.86)},
	"greens": {"name": "bok choy", "type": "veg", "days": 2.0, "min": 0.0, "max": 30.0, "yield": [3, 5],
		"seasons": ["spring", "summer", "autumn"], "color": Color(0.35, 0.70, 0.35)},
	"soybean": {"name": "soybeans", "type": "veg", "days": 4.0, "min": 6.0, "max": 36.0, "yield": [4, 7],
		"seasons": ["summer"], "color": Color(0.70, 0.72, 0.35)},
	"ginger": {"name": "ginger", "type": "herb", "days": 3.0, "min": 4.0, "max": 34.0, "yield": [2, 4],
		"seasons": ["spring", "summer"], "color": Color(0.85, 0.70, 0.35), "spirit": true},
	"mugwort": {"name": "mugwort", "type": "herb", "days": 2.0, "min": -6.0, "max": 34.0, "yield": [3, 5],
		"seasons": ["spring", "summer", "autumn", "winter"], "color": Color(0.55, 0.65, 0.55)},
	"honeysuckle": {"name": "honeysuckle", "type": "herb", "days": 2.5, "min": -2.0, "max": 32.0, "yield": [2, 4],
		"seasons": ["spring", "summer", "autumn"], "color": Color(0.98, 0.92, 0.60), "spirit": true},
	"chrysanthemum": {"name": "chrysanthemum", "type": "herb", "days": 2.5, "min": -2.0, "max": 28.0, "yield": [2, 4],
		"seasons": ["autumn", "summer"], "color": Color(0.98, 0.80, 0.25), "spirit": true},
	"licorice": {"name": "licorice root", "type": "herb", "days": 3.0, "min": -5.0, "max": 34.0, "yield": [2, 3],
		"seasons": ["spring", "summer", "autumn"], "color": Color(0.60, 0.45, 0.30)},
	"notoginseng": {"name": "notoginseng", "type": "herb", "days": 4.0, "min": 0.0, "max": 28.0, "yield": [1, 3],
		"seasons": ["spring", "summer", "autumn"], "color": Color(0.75, 0.25, 0.25), "spirit": true},
	"angelica": {"name": "angelica root", "type": "herb", "days": 3.5, "min": -3.0, "max": 28.0, "yield": [1, 3],
		"seasons": ["spring", "autumn"], "color": Color(0.80, 0.85, 0.70), "spirit": true},
	"goji": {"name": "goji berries", "type": "herb", "days": 3.0, "min": -2.0, "max": 34.0, "yield": [2, 4],
		"seasons": ["summer", "autumn"], "color": Color(0.90, 0.25, 0.20), "spirit": true},
	"ginseng": {"name": "mountain ginseng", "type": "herb", "days": 5.0, "min": -6.0, "max": 26.0, "yield": [1, 2],
		"seasons": ["spring", "autumn", "winter"], "color": Color(0.95, 0.85, 0.65), "spirit": true},
	# Only ever comes from cross-pollination. Worth stealing.
	"moon_orchid": {"name": "Moon-Dew Orchid", "type": "herb", "days": 4.0, "min": -6.0, "max": 30.0, "yield": [1, 2],
		"seasons": [], "color": Color(0.75, 0.80, 1.0), "spirit": true, "rare": true},
}

var sim
var rng: RandomNumberGenerator
var plots: Array = []          # {tile, crop, growth, water, weeds, health, pests, planted}
var store := {}                # crop id -> count (vegetables and dried herbs)
var seeds := {}                # rare seed id -> count
var area := Rect2i()           # garden bed area (for drawing)
var harvested_total := 0
var frost_logged := -1
var planted_logged := -1


func setup(s, r: RandomNumberGenerator, plot_tiles: Array, bed_area: Rect2i) -> void:
	sim = s
	rng = r
	area = bed_area
	for t in plot_tiles:
		plots.append({"tile": t, "crop": "", "growth": 0.0, "water": 0.6, "weeds": rng.randf_range(0.0, 0.3),
			"health": 1.0, "pests": false, "planted": 0.0})
	# The Season starts with a garden already half grown and a little in store.
	var season: String = sim.outdoors.weather.season_id()
	for p in plots:
		if rng.randf() < 0.75:
			var c := pick_crop_for(season, p)
			if c != "":
				p["crop"] = c
				p["growth"] = rng.randf_range(0.1, 0.9)
	for id in ["mugwort", "ginger", "honeysuckle", "licorice", "notoginseng", "angelica", "chrysanthemum"]:
		store[id] = rng.randi_range(1, 3)
	store["cabbage"] = rng.randi_range(2, 6)
	store["radish"] = rng.randi_range(2, 6)


func crop_name(id: String) -> String:
	return CROPS[id]["name"] if CROPS.has(id) else id


func has(id: String, n: int = 1) -> bool:
	return int(store.get(id, 0)) >= n


func take(id: String, n: int = 1) -> bool:
	if not has(id, n):
		return false
	store[id] = int(store[id]) - n
	return true


func veg_total() -> int:
	var n := 0
	for k in store.keys():
		if CROPS.has(k) and CROPS[k]["type"] == "veg":
			n += int(store[k])
	return n


## Vegetables (and ginger) go straight to the kitchen stores, so a good garden means fuller bowls
## and a failed one means the porters' sacks are all there is.
const TO_KITCHEN := {"cabbage": "greens", "greens": "greens", "radish": "pickles", "soybean": "tofu", "ginger": "ginger"}

func _to_kitchen(crop: String, n: int) -> void:
	if not TO_KITCHEN.has(crop):
		return
	var k = sim.get("kitchen") if sim != null else null
	if k == null or not k.has_method("receive"):
		return
	k.receive(TO_KITCHEN[crop], float(n) * 0.5, 1.0)
	if CROPS[crop]["type"] == "veg":
		store[crop] = maxi(0, int(store.get(crop, 0)) - n)   # it left the garden for the kitchen


func plot_at(t: Vector2i) -> Dictionary:
	for p in plots:
		if p["tile"] == t:
			return p
	return {}


## The gardener's choice: herbs the Hall of Healing is short of, else vegetables, in season.
func pick_crop_for(season: String, p: Dictionary) -> String:
	if int(seeds.get("moon_orchid", 0)) > 0:
		seeds["moon_orchid"] = int(seeds["moon_orchid"]) - 1
		return "moon_orchid"
	var options: Array = []
	for id in CROPS.keys():
		var c: Dictionary = CROPS[id]
		if season in c["seasons"] and float(c["min"]) <= sim.outdoors.weather.outdoor_temp_c() + 3.0:
			var want := 1.0
			if c["type"] == "herb":
				want += maxf(0.0, 3.0 - float(store.get(id, 0))) * 0.6
			else:
				want += maxf(0.0, 8.0 - float(veg_total())) * 0.15
			# Plots on the right half are kept for herbs, the left half for vegetables.
			var herb_side: bool = (int(p["tile"].x) - area.position.x) * 2 >= area.size.x
			if (c["type"] == "herb") == herb_side:
				want *= 2.5
			options.append([id, want])
	if options.is_empty():
		return ""
	var total := 0.0
	for o in options:
		total += float(o[1])
	var r := rng.randf() * total
	for o in options:
		r -= float(o[1])
		if r <= 0.0:
			return o[0]
	return options[0][0]


# ---------------------------------------------------------------- growth

func step(m: float) -> void:
	var w = sim.outdoors.weather
	var t: float = w.outdoor_temp_c()
	var rain: float = w.precip() if w.is_raining() else 0.0
	var snowing: bool = w.is_snowing()
	var dry_rate: float = 0.00045 + maxf(0.0, t - 15.0) * 0.00004 + w.wind() * 0.0002
	var frosted := 0
	var died: Array = []
	for p in plots:
		p["water"] = clampf(float(p["water"]) - m * dry_rate + m * rain * 0.004 + (m * 0.0005 if snowing else 0.0), 0.0, 1.0)
		if p["crop"] == "":
			p["weeds"] = minf(1.0, float(p["weeds"]) + m * 0.00012)
			continue
		var c: Dictionary = CROPS[p["crop"]]
		p["weeds"] = minf(1.0, float(p["weeds"]) + m * 0.00025 * (1.5 if rain > 0.0 else 1.0))
		# Temperature: frost bites tender crops, heat wilts them.
		if t < float(c["min"]):
			# Lying snow tucks the beds in like a quilt.
			var cover: float = 1.0 - 0.6 * w.snow_depth
			p["health"] = float(p["health"]) - m * (float(c["min"]) - t) * 0.00025 * cover
			frosted += 1
		elif t > float(c["max"]):
			p["health"] = float(p["health"]) - m * (t - float(c["max"])) * 0.0006 * (2.0 if float(p["water"]) < 0.2 else 1.0)
		if float(p["water"]) <= 0.02:
			p["health"] = float(p["health"]) - m * 0.0008
		if p["pests"]:
			p["health"] = float(p["health"]) - m * 0.0004
		if w.is_storm() and rng.randf() < m * 0.0004:
			p["health"] = float(p["health"]) - 0.2
		if float(p["health"]) <= 0.0:
			died.append(p)
			continue
		if float(p["growth"]) < 1.0:
			var temp_ok := 1.0 if (t > float(c["min"]) + 3.0 and t < float(c["max"]) - 2.0) else 0.4
			var water_ok := clampf(float(p["water"]) * 2.5, 0.1, 1.0)
			var weed_pen := 1.0 - 0.6 * float(p["weeds"])
			var rate: float = 1.0 / (float(c["days"]) * 1440.0) * temp_ok * water_ok * weed_pen * (0.5 + 0.5 * float(p["health"]))
			p["growth"] = minf(1.0, float(p["growth"]) + m * rate)
		if not p["pests"] and rng.randf() < m * 0.00004 * (2.0 if w.season_id() == "summer" else 1.0):
			p["pests"] = true
	if not died.is_empty():
		var names := {}
		for p in died:
			names[crop_name(p["crop"])] = true
			_clear(p)
		sim.log_event("In the garden, the %s died%s." % [", ".join(PackedStringArray(names.keys())), " of frost" if frosted > 0 else ""], true)
	if frosted > 2 and frost_logged != sim.day():
		frost_logged = sim.day()
		sim.log_event("[b]Frost[/b] whitens the garden. The tender plants droop.", true)


func _clear(p: Dictionary) -> void:
	p["crop"] = ""
	p["growth"] = 0.0
	p["health"] = 1.0
	p["pests"] = false


# ---------------------------------------------------------------- gardener's work

## What most needs doing, in order: harvest, plant, water, weed, pests. Returns {job, plots}.
func can_plant_now() -> bool:
	if int(seeds.get("moon_orchid", 0)) > 0:
		return true
	var w = sim.outdoors.weather
	var season: String = w.season_id()
	var temperature: float = w.outdoor_temp_c()
	return CROPS.values().any(func(c): return season in c["seasons"] and float(c["min"]) <= temperature + 3.0)


func next_job() -> Dictionary:
	var w = sim.outdoors.weather
	var ripe := plots.filter(func(p): return p["crop"] != "" and float(p["growth"]) >= 1.0)
	if not ripe.is_empty():
		return {"job": "harvest", "plots": ripe.slice(0, 3)}
	var bare := plots.filter(func(p): return p["crop"] == "")
	if not bare.is_empty() and can_plant_now():
		return {"job": "plant", "plots": bare.slice(0, 3)}
	if not w.is_raining() and not w.is_snowing():
		var dry := plots.filter(func(p): return p["crop"] != "" and float(p["water"]) < 0.4)
		if not dry.is_empty():
			dry.sort_custom(func(a, b): return float(a["water"]) < float(b["water"]))
			return {"job": "water", "plots": dry.slice(0, 4)}
	var bugs := plots.filter(func(p): return p["pests"])
	if not bugs.is_empty():
		return {"job": "pests", "plots": bugs.slice(0, 2)}
	var weedy := plots.filter(func(p): return float(p["weeds"]) > 0.35)
	if not weedy.is_empty():
		weedy.sort_custom(func(a, b): return float(a["weeds"]) > float(b["weeds"]))
		return {"job": "weed", "plots": weedy.slice(0, 3)}
	return {}


func do_job(d, job: String, ps: Array) -> String:
	var said := ""
	match job:
		"harvest":
			var got: Array = []
			for p in ps:
				if p["crop"] == "" or float(p["growth"]) < 1.0:
					continue
				var c: Dictionary = CROPS[p["crop"]]
				var n: int = rng.randi_range(int(c["yield"][0]), int(c["yield"][1]))
				n = maxi(1, int(round(float(n) * (0.5 + 0.5 * float(p["health"])))))
				store[p["crop"]] = int(store.get(p["crop"], 0)) + n
				harvested_total += n
				_to_kitchen(p["crop"], n)
				got.append("%d %s" % [n, c["name"]])
				if c.get("spirit", false):
					_try_cross(d, p)
				_clear(p)
			if not got.is_empty():
				said = "%s harvests %s from the garden." % [sim.link(d), ", ".join(PackedStringArray(got))]
		"plant":
			var season: String = sim.outdoors.weather.season_id()
			var names: Array = []
			for p in ps:
				if p["crop"] != "":
					continue
				var c := pick_crop_for(season, p)
				if c == "":
					continue
				p["crop"] = c
				p["growth"] = 0.0
				p["health"] = 1.0
				p["weeds"] = 0.0
				p["water"] = maxf(float(p["water"]), 0.5)
				p["planted"] = sim.total_minutes
				names.append(crop_name(c))
			if not names.is_empty() and planted_logged != sim.day():
				planted_logged = sim.day()
				said = "%s is out planting %s in the garden." % [sim.link(d), ", ".join(PackedStringArray(names))]
		"water":
			for p in ps:
				p["water"] = 1.0
		"weed":
			for p in ps:
				p["weeds"] = 0.0
		"pests":
			for p in ps:
				p["pests"] = false
			said = "%s picks caterpillars off the leaves and flicks them over the wall." % sim.link(d)
	return said


## Cross-pollination (systems-map.md §8): a spirit herb next to a different spirit herb
## sometimes yields seed of a new strain.
func _try_cross(d, p: Dictionary) -> void:
	var t: Vector2i = p["tile"]
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var o: Dictionary = plot_at(t + off)
		if o.is_empty() or o["crop"] == "" or o["crop"] == p["crop"]:
			continue
		if not CROPS[o["crop"]].get("spirit", false):
			continue
		if sim.roll(d, 0.06):
			seeds["moon_orchid"] = int(seeds.get("moon_orchid", 0)) + 1
			sim.log_event("[color=#c0d0ff][b]%s finds strange silver seed[/b][/color] where the %s and the %s grew together: a new strain, the Moon-Dew Orchid!" % [d.short_name(), crop_name(p["crop"]), crop_name(o["crop"])], true)
			d.add_memory("Found the seed of the Moon-Dew Orchid in the garden.", 0.8)
			d.mood = minf(1.0, d.mood + 0.3)
		return


func describe_plot(p: Dictionary) -> String:
	if p["crop"] == "":
		return "Bare soil. Weeds %d%%, water %d%%." % [int(float(p["weeds"]) * 100.0), int(float(p["water"]) * 100.0)]
	var stage := "seedling"
	var g: float = p["growth"]
	if g >= 1.0:
		stage = "ripe, ready to pick"
	elif g > 0.6:
		stage = "nearly ready"
	elif g > 0.25:
		stage = "growing"
	var s := "[b]%s[/b], %s (%d%%).\nWater %d%%, weeds %d%%, health %d%%" % [crop_name(p["crop"]).capitalize(), stage, int(g * 100.0),
		int(float(p["water"]) * 100.0), int(float(p["weeds"]) * 100.0), int(float(p["health"]) * 100.0)]
	if p["pests"]:
		s += ", [color=#ffb060]caterpillars![/color]"
	var c: Dictionary = CROPS[p["crop"]]
	s += "\nLikes %d°C to %d°C." % [int(c["min"]), int(c["max"])]
	return s


func store_text() -> String:
	var parts: Array = []
	for k in store.keys():
		if int(store[k]) > 0:
			parts.append("%s %d" % [crop_name(k), int(store[k])])
	if int(seeds.get("moon_orchid", 0)) > 0:
		parts.append("Moon-Dew Orchid seed %d" % int(seeds["moon_orchid"]))
	return ", ".join(PackedStringArray(parts)) if not parts.is_empty() else "empty"
