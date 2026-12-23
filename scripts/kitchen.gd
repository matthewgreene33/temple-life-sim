extends Node2D
## The kitchen and the temple's supplies (systems-map.md §4b, §5, §8, §13, §15).
##
## The cook is only a role: anyone with the "cook" role stands at the stove. This file owns
## everything around them:
##   * Stores: batches of ingredients whose freshness rots faster when the storeroom is warm.
##   * Meals: what the cook can make from the stores, water and firewood, and how good it is.
##     Quality moves mood, energy and grudges. Spoiled food can make people sick.
##   * Extra dumplings: the cook's favourites and anyone who sweet-talks the kitchen get more.
##     It buys favours, and it makes the proud jealous.
##   * The kitchen as a gossip hub: everyone who delivers water or wood or begs a snack trades
##     rumours with the cook.
##   * Supply chores: carrying water from the well, chopping and hauling firewood, filling lamps.
##   * Poisoning: a ruthless grudge-holder fetches and carries a dose before tampering with
##     their target's bowl. When someone collapses, everyone looks at the cook first.
##
## Hooks in other files are one-liners: main.gd calls step(), share_gossip(), describe_person(),
## describe_tile() and nudge_poison(); disciple.gd calls candidates_for(), make_plan(), on_eat()
## and on_cook_done(). Other systems can call receive(), take_firewood(), take_water(),
## storeroom_temperature(), dark_at() and start_poison_scheme().

const Why = preload("res://scripts/why/why.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")

# ---------------------------------------------------------------- places (refectory row 27, woodshed)

var JARS := [Vector2i(2, 27), Vector2i(3, 27)]          # storage jars and sacks
var PANTRY_SPOT := Vector2i(3, 26)
var SHELF := [Vector2i(6, 27), Vector2i(7, 27)]         # everyone's bowl on a shelf
var SHELF_SPOT := Vector2i(6, 26)
var VAT := Vector2i(9, 27)
var VAT_SPOT := Vector2i(9, 26)
var BIN := Vector2i(10, 27)                              # firewood by the stove
var BIN_SPOT := Vector2i(10, 26)
var OIL_JAR := Vector2i(36, 22)
var OIL_SPOT := Vector2i(36, 23)
var BANE_JAR := Vector2i(37, 22)                         # rat bane, kept for the rats in the stores
var BANE_SPOT := Vector2i(37, 23)
var CHOP_SPOT := Vector2i(38, 24)
# The wood-splitting yard around the chopping spot: take a log from the pile, set it on the
# stump, split it with the axe from its peg, stack the halves in the basket.
var LOG_SPOT := Vector2i(39, 24)
var BASKET_SPOT := Vector2i(37, 24)
var AXE_SPOT := Vector2i(38, 23)
var LAMP_TILES := [Vector2i(20, 10), Vector2i(23, 10), Vector2i(12, 4), Vector2i(31, 4), Vector2i(14, 20), Vector2i(34, 23)]

# ---------------------------------------------------------------- cuisine (varies by temple and chef)

const REGIONS := [
	{"name": "wheat country", "staple": {"rice": "plain boiled rice", "millet": "golden millet porridge", "flour": "steamed mantou buns"},
		"dumpling": "jiaozi", "side": {"greens": "stir-fried cabbage", "tofu": "braised tofu", "pickles": "pickled turnip"}, "soup": "scallion and ginger soup"},
	{"name": "rice country", "staple": {"rice": "rice congee", "millet": "thin millet gruel", "flour": "rice-flour cakes"},
		"dumpling": "sticky rice dumplings", "side": {"greens": "bok choy", "tofu": "silken tofu", "pickles": "pickled mustard greens"}, "soup": "ginger soup"},
	{"name": "forest mountains", "staple": {"rice": "mushroom rice", "millet": "chestnut millet", "flour": "buckwheat noodles"},
		"dumpling": "wild-herb dumplings", "side": {"greens": "mountain ferns", "tofu": "smoked tofu", "pickles": "pickled bamboo shoots"}, "soup": "pine-needle broth"},
	{"name": "tea country", "staple": {"rice": "tea-scented rice", "millet": "millet porridge", "flour": "tea-leaf buns"},
		"dumpling": "jasmine dumplings", "side": {"greens": "steamed tea greens", "tofu": "tea-braised tofu", "pickles": "pickled tea stems"}, "soup": "hot tea broth"},
]
const FEAST := {"fruit": "temple fruit", "rice": "sweet rice cakes", "salt": "salted plums", "incense": "incense-smoked tofu",
	"songs": "festival noodles", "swords": "iron-pan bread", "paper money": "golden fried dough", "wine": "rice-wine sweets",
	"blood": "red date cakes"}
const CHEF_TOUCH := [["temper", "peppery"], ["kindness", "honeyed"], ["diligence", "carefully seasoned"], ["curiosity", "experimental"],
	["pride", "elegantly plated"], ["greed", "very salty"], ["piety", "blessed"]]

var cuisine: Dictionary = {}

## The temple's food follows its region (drawn from the god and the site) and its god's offerings.
func _make_cuisine() -> void:
	var seed_name := "temple"
	if not sim.temple.is_empty():
		seed_name = sim.temple["god"]["name"]
	cuisine = REGIONS[absi(hash(seed_name)) % REGIONS.size()].duplicate(true)
	cuisine["feast"] = "festival sweets"
	if not sim.temple.is_empty():
		for o in sim.temple["god"]["offerings"]:
			if FEAST.has(o):
				cuisine["feast"] = FEAST[o]
				break


func _chef_touch(c) -> String:
	if c == null:
		return ""
	var best := 0.62
	var word := ""
	for p in CHEF_TOUCH:
		var v: float = c.tv(p[0])
		if v > best:
			best = v
			word = p[1]
	return word


func _holy_day() -> bool:
	if sim.temple.is_empty():
		return false
	for h in sim.temple["festivals"]:
		if int(h["day"]) == sim.day():
			return true
	return false


## What is on the tables for this meal, once the cook has served it. "" before then.
func dish_for(ev: Dictionary) -> String:
	if food_is_out() and meal["ev"] == ev.get("id", ""):
		return meal["dish"]
	return ""


# ---------------------------------------------------------------- tuning

## One unit of an ingredient feeds the whole temple one meal. perish = freshness lost per day at 10°C.
const INGREDIENTS := {
	"rice": {"name": "rice", "perish": 0.01, "kind": "staple"},
	"millet": {"name": "millet", "perish": 0.01, "kind": "staple"},
	"flour": {"name": "wheat flour", "perish": 0.02, "kind": "staple"},
	"greens": {"name": "greens", "perish": 0.35, "kind": "side", "cellar": true},
	"tofu": {"name": "tofu", "perish": 0.6, "kind": "side", "cellar": true},
	"pickles": {"name": "pickled radish", "perish": 0.005, "kind": "side"},
	"ginger": {"name": "ginger", "perish": 0.05, "kind": "extra"},
}
const START_STORES := {"rice": 6.0, "millet": 3.0, "flour": 3.0, "greens": 3.0, "tofu": 2.0, "pickles": 4.0, "ginger": 2.0}
const DELIVERY := {"rice": 5.0, "millet": 2.0, "flour": 3.0, "greens": 3.0, "tofu": 2.0, "pickles": 2.0, "ginger": 1.0}
const SPOILED := 0.25           # freshness below this is off

const CLIMATES := [
	{"name": "deep winter", "base": -3.0},
	{"name": "late autumn", "base": 6.0},
	{"name": "early spring", "base": 10.0},
	{"name": "high summer", "base": 25.0},
]

const VAT_MAX := 20.0           # buckets
const WATER_PER_MEAL := 4.0
const BIN_MAX := 12.0           # bundles of split wood by the stove
const WOOD_PER_MEAL := 2.0
const OIL_PER_LAMP := 0.2       # jar units to fill one empty lamp

const RUTHLESS := 0.55          # how cold-blooded someone must be to poison
const POISON_GRUDGE := 0.6      # grudge at which they consider it

const KBARKS := {
	"good_food": ["Very nourish! Cook, you are hero.", "Today congee is like poem.", "Stomach is sing."],
	"bad_food": ["Congee is taste like sandal.", "Cook, is this food or punishment?", "Rice is burn. Also my hope."],
	"thin": ["This is not meal. This is wet idea of meal.", "Gruel. Again. Stomach is file complaint."],
	"extra": ["Two extra dumpling? Cook is my mother now.", "Shh. Cook like me."],
	"jealous": ["Why {who} get extra dumpling? I also have mouth.", "Cook has favourite. Is very clear."],
	"beg": ["Cook, you look very handsome today. Any dumpling?", "Small snack for poor disciple?", "I smell something. Is it for me?"],
	"shoo": ["Out! Kitchen is not your mother!", "Dumpling is for supper. Go!"],
	"give": ["Here. Do not tell anybody.", "Take, take. Quiet!"],
	"water": ["Bucket is heavy. Arms is make friends with ground.", "Well is deep. Patience is deeper."],
	"wood": ["Hya! Wood is enemy!", "Chop, chop. Is also training.", "Axe, today we are brothers."],
	"lamps": ["Light for the dark corners.", "Oil, oil. Night is coming."],
	"sort": ["Smell this tofu. No, really, smell.", "Is still fine. Smell only a little.", "Into the pig bucket, sad greens."],
	"sick": ["Stomach is... going on journey...", "Aiya. Something in congee is not friend."],
	"accused": ["Me? I feed you every day and this is thanks?", "My kitchen is clean! Clean like Buddha!"],
	"warily": ["(sniffs congee for long time)", "I let you taste first.", "Is this bowl... mine?"],
	"vouch": ["Cook would never. Cook give me dumpling.", "Cook is good heart. Look elsewhere."],
	"frozen": ["Well is frozen. Bring axe for the water.", "Ice is thick like Elder's eyebrows."],
}

# ---------------------------------------------------------------- state

var sim
var rng: RandomNumberGenerator
var map

var stores: Array = []              # {key, qty, fresh}
var water := 12.0
var firewood := 6.0                 # split, by the stove
var split_wood := 8.0               # split, stacked in the woodshed
var lamp_oil := 4.0                 # units in the woodshed jar
var lamps: Array = []               # {tile, oil 0..1}
var rat_bane := 3                   # doses left in the supply jar
var rat_bane_checked := 3           # what the jar held last time anyone looked
var has_cellar := false
var climate: Dictionary = {}
var weather_offset := 0.0
var stove_heat := 0.0
var auto_deliveries := true         # set false once a Gate Office system brings supplies

var skill := {}                     # cook id -> skill 0..1
var order := {}                     # what the cook chose: {ev, by, staple, side, ginger, dumplings}; {} = cook's habit
var served := {}                    # "day:event id" -> meal record
var preparation := {}               # meal key -> {cook, minutes, inspection_requested}
const PREP_MINUTES := 4.0
const STOVE_MINUTES := 12.0
const SERVING_GRACE := 12.0
const TRAY_TIMEOUT := 14.0
const RATION_GRACE := 25.0
const RATION_STORES := ["pickles", "tofu"]
var deputies := {}                  # meal key -> disciple covering the stove
var meal: Dictionary = {}           # the meal being eaten now
var rota := {}                      # "water"/"wood"/"lamps" -> disciple id
var supply_done := {}               # chore -> true when finished today
var sorted_today := {}              # cook id -> true once the stores are checked
var envied := {}                    # "day:observer:recipient" -> true, so envy stings once a day
var begged := {}                    # disciple id -> true, once a day
var promised := {}                  # disciple id -> true: extra dumplings at the next meal
var favours := {}                   # disciple id -> how many extra portions they owe the cook for
var rumours := {}                   # disciple id -> {key: rumour}
var schemes := {}                   # schemer id -> {target, stage, plot}
var tainted := {}                   # target id -> {by, dose, plot}
var plots := {}                     # plot id -> {schemer, target, witnesses: {id: strength}, day}
var incidents: Array = []           # pending investigations
var suspected_cook := 0.0           # how much the temple distrusts its cook right now
var _next_plot := 1
var _last_day := -1
var _last_hour := -1


## The hand-made map's coordinates, shifted onto whatever layout this temple generated:
## refectory things hang off the cook spot (mirrored when the layout is), woodshed things off its room.
func _relocate() -> void:
	var cs: Vector2i = map.COOK_SPOT
	var sx := 1 if map.objects.get(cs + Vector2i(1, 1), "") == "stove" else -1
	var r := func(t: Vector2i) -> Vector2i: return Vector2i(cs.x + sx * (t.x - 11), cs.y + (t.y - 26))
	JARS = JARS.map(r)
	PANTRY_SPOT = r.call(PANTRY_SPOT)
	SHELF = SHELF.map(r)
	SHELF_SPOT = r.call(SHELF_SPOT)
	VAT = r.call(VAT)
	VAT_SPOT = r.call(VAT_SPOT)
	BIN = r.call(BIN)
	BIN_SPOT = r.call(BIN_SPOT)
	if map.rooms.has("kitchen"):
		var local := func(x: int, y: int) -> Vector2i: return cs + Vector2i(x * sx, y)
		JARS = [local.call(-2, -2), local.call(-2, -1)]
		PANTRY_SPOT = local.call(-1, -1)
		SHELF = [local.call(1, -2), local.call(1, -1)]
		SHELF_SPOT = local.call(0, -1)
		VAT = local.call(-2, 1)
		VAT_SPOT = local.call(-2, 0)
		BIN = local.call(-1, 1)
		BIN_SPOT = local.call(-1, 0)
	if map.rooms.has("woodshed"):
		var rect: Rect2i = map.rooms["woodshed"]["rect"]
		var w := func(t: Vector2i) -> Vector2i:
			var dx: int = t.x - 35
			if sx == -1:
				dx = rect.size.x - 1 - dx
			return Vector2i(rect.position.x + dx, rect.position.y + (t.y - 21))
		OIL_JAR = w.call(OIL_JAR)
		OIL_SPOT = w.call(OIL_SPOT)
		BANE_JAR = w.call(BANE_JAR)
		BANE_SPOT = w.call(BANE_SPOT)
		CHOP_SPOT = w.call(CHOP_SPOT)
	LOG_SPOT = _walk_near(CHOP_SPOT, [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)])
	BASKET_SPOT = _walk_near(CHOP_SPOT, [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)], [LOG_SPOT])
	AXE_SPOT = _walk_near(CHOP_SPOT, [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(1, -1)], [LOG_SPOT, BASKET_SPOT])
	var rect2: Rect2i = map.rooms["refectory"]["rect"]
	var lamps_new: Array = []
	for t in LAMP_TILES:
		lamps_new.append(t)
	LAMP_TILES = lamps_new


func _walk_near(c: Vector2i, offs: Array, avoid: Array = []) -> Vector2i:
	for o in offs:
		if map.walkable(c + o) and not avoid.has(c + o):
			return c + o
	return c


func setup() -> void:
	map = sim.map
	_relocate()
	_make_cuisine()
	climate = CLIMATES[rng.randi_range(0, CLIMATES.size() - 1)]
	has_cellar = rng.randf() < 0.5
	for k in START_STORES.keys():
		stores.append({"key": k, "qty": START_STORES[k], "fresh": rng.randf_range(0.55, 0.95)})
	for t in LAMP_TILES:
		if map.walkable(t):
			lamps.append({"tile": t, "oil": 1.0})
	for t in JARS + SHELF + [VAT, BIN, OIL_JAR, BANE_JAR]:
		map.kind[map.idx(t)] = TempleMap.SOLID
		map.astar.set_point_solid(t, true)
	for d in sim.cast:
		if d.role == "cook":
			skill[d.id] = clampf(0.25 + 0.4 * d.tv("diligence") + rng.randf_range(0.0, 0.3), 0.0, 1.0)
	sim.log_event("It is %s on the mountain. The kitchen has %s and %s." % [climate["name"],
		"a cold cellar" if has_cellar else "no cellar", _stores_summary()], true)


# ---------------------------------------------------------------- the clock

## Cooking and dining require real usable spaces. Scorched floors by themselves
## do not cancel a meal; active danger, a collapsed roof, or substantial wall loss do.
func room_usable(room: String) -> bool:
	if not map.rooms.has(room):
		return false
	var rect: Rect2i = map.rooms[room].rect
	var walls := 0
	var broken := 0
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var tile := Vector2i(x,y)
			if not map.in_bounds(tile):
				continue
			if sim.env != null and (sim.env.is_burning(tile) or sim.env.smoke_at(tile) >= sim.env.SMOKE_THICK):
				return false
			if sim.structures != null:
				var part: Dictionary = sim.structures.parts.get(tile,{})
				if part.get("kind","") in ["wall","screen"]:
					walls += 1
					if part.get("broken",false):
						broken += 1
	if sim.structures != null and sim.structures.roof_frac(room) < 0.35:
		return false
	return walls == 0 or float(broken) / float(walls) < 0.4


func serving_location_usable() -> bool:
	return room_usable("refectory") and not _serving_tables().is_empty()


func ration_location_safe() -> bool:
	return room_usable(map.room_at(SHELF_SPOT)) and map.walkable(SHELF_SPOT)


func seat_usable(seat: Vector2i) -> bool:
	var table := _table_tile(seat)
	if table.x < 0 or not map.walkable(seat):
		return false
	if sim.structures != null and (sim.structures.hp_frac(seat) <= 0.0 or sim.structures.hp_frac(table) <= 0.0):
		return false
	if sim.env != null and (sim.env.is_burning(seat) or sim.env.smoke_at(seat) >= sim.env.SMOKE_THICK):
		return false
	return true


func step(m: float) -> void:
	var mod: float = sim.minute_of_day()
	if sim.day() != _last_day and mod >= 240.0:
		_last_day = sim.day()
		_new_day()
	_spoil(m)
	_burn_lamps(m, mod)
	stove_heat = maxf(0.0, stove_heat - m / 60.0)
	_reclaim_trays()
	for ev in sim.events_today:
		if ev["kind"] != "meal":
			continue
		var key := "%d:%s" % [sim.day(), ev["id"]]
		if mod >= float(ev["start"]) and mod < float(ev["end"]) and not served.has(key) and not serving_location_usable():
			# A prepared batch stays at the kitchen if the hall closes before service.
			if sim.temple_resilience_enabled and ration_location_safe() and _at_the_stove(ev) != null and preparation.get(key,{}).get("minutes",0.0) >= PREP_MINUTES + STOVE_MINUTES:
				_serve(ev,key)
				if meal.has("ready_at"):
					_check_meal_service(ev,mod)
			else:
				_cancel_service(ev,key,"The refectory is unsafe or has no usable tables.")
			continue
		if mod >= float(ev["start"]) - 60.0 and mod < float(ev["end"]) and not served.has(key):
			var c = _at_the_stove(ev)
			if sim.temple_resilience_enabled and c == null and mod >= float(ev["start"]) - 45.0 and int(mod) % 5 == 0:
				_assign_deputy(ev, key, mod)
			if c != null:
				_prepare_meal(c, key, m)
			if mod >= float(ev["start"]):
				var batch: Dictionary = preparation.get(key, {})
				if c != null and float(batch.get("minutes", 0.0)) >= PREP_MINUTES + STOVE_MINUTES:
					_serve(ev, key)
				elif mod >= minf(float(ev["start"]) + SERVING_GRACE, float(ev["end"]) - 1.0):
					_cancel_service(ev, key)
		elif sim.temple_resilience_enabled and meal.has("ready_at") and mod < float(ev["end"]) and meal.get("key", "") == key:
			_check_meal_service(ev, mod)
		elif mod >= float(ev["end"]) and meal.get("key", "") == key:
			meal = {}
	if auto_deliveries and sim.day() % 3 == 0 and mod >= 600.0 and _once("delivery"):
		_porters_arrive()
	if mod >= 330.0 and _once("kitchen_notice"):
		_post_notice()
	if mod >= 1250.0 and _once("dark_check"):
		_dark_check()
	var hour := int(sim.total_minutes / 60.0)
	if hour != _last_hour:
		_last_hour = hour
		_consider_poisoners()
	for inc in incidents.duplicate():
		if sim.total_minutes >= float(inc["at"]):
			incidents.erase(inc)
			_investigate(inc)


func _once(key: String) -> bool:
	return sim._once("kitchen:" + key)


func _new_day() -> void:
	weather_offset = clampf(weather_offset + rng.randf_range(-3.0, 3.0), -6.0, 6.0)
	supply_done.clear()
	begged.clear()
	envied.clear()
	for id in rumours.keys():
		for key in rumours[id].keys():
			if key.begins_with("favour:") and int(key.split(":")[1]) < sim.day() - 2:
				rumours[id].erase(key)
	sorted_today.clear()
	preparation.clear()
	deputies.clear()
	var outers: Array = sim.cast.filter(func(d): return d.role == "outer")
	rota.clear()
	if outers.size() >= 3:
		var base: int = (sim.day() * 3) % outers.size()
		rota["water"] = outers[base].id
		rota["wood"] = outers[(base + 1) % outers.size()].id
		rota["lamps"] = outers[(base + 2) % outers.size()].id
	suspected_cook = maxf(0.0, suspected_cook - 0.15)


# ---------------------------------------------------------------- temperature and spoilage

## Outdoor temperature, °C. Uses a weather system if another part of the game provides one.
func outdoor_temperature() -> float:
	if sim.has_method("outdoor_temperature"):
		return sim.outdoor_temperature()
	var mod: float = sim.minute_of_day()
	return float(climate.get("base", 10.0)) + weather_offset + 5.0 * cos((mod - 900.0) / 1440.0 * TAU)


## The stove warms the kitchen stores while cooking.
func storeroom_temperature() -> float:
	if sim.has_method("room_temperature"):
		return sim.room_temperature("kitchen" if map.rooms.has("kitchen") else "refectory")
	return outdoor_temperature() * 0.6 + 6.0 + stove_heat * 8.0


func cellar_temperature() -> float:
	return clampf(float(climate.get("base", 10.0)) * 0.3 + 2.0, 0.0, 9.0)


## RimWorld-style: rot doubles for every 10°C of warmth and nearly stops when frozen.
static func rot_factor(temp_c: float) -> float:
	if temp_c <= 0.0:
		return 0.05
	return pow(2.0, (temp_c - 10.0) / 10.0)


func _spoil(m: float) -> void:
	var room := rot_factor(storeroom_temperature())
	var cellar := rot_factor(cellar_temperature())
	for b in stores:
		var def: Dictionary = INGREDIENTS[b["key"]]
		var f: float = cellar if (has_cellar and def.get("cellar", false)) else room
		b["fresh"] = maxf(0.0, float(b["fresh"]) - float(def["perish"]) / 1440.0 * f * m)


func amount(key: String) -> float:
	var q := 0.0
	for b in stores:
		if b["key"] == key:
			q += float(b["qty"])
	return q


func spoiled_amount() -> float:
	var q := 0.0
	for b in stores:
		if float(b["fresh"]) < SPOILED:
			q += float(b["qty"])
	return q


## Public: the Gate Office, the gardens or a forager can add food or oil.
func receive(key: String, qty: float, fresh: float = 0.95) -> void:
	if key == "lamp_oil":
		lamp_oil += qty
		return
	if key == "firewood":
		split_wood += qty
		return
	if not INGREDIENTS.has(key):
		return
	stores.append({"key": key, "qty": qty, "fresh": fresh})


## Public: braziers, the bathhouse or the pill furnace can draw on the same supplies.
func take_firewood(qty: float) -> float:
	var got := minf(qty, split_wood)
	split_wood -= got
	return got


func take_water(qty: float) -> float:
	var got := minf(qty, water)
	water -= got
	return got


## Takes one meal's worth of an ingredient, oldest batches first. Returns its freshness, or -1.
func _use(key: String, qty: float = 1.0, min_fresh := 0.0) -> float:
	var need := qty
	var fresh_sum := 0.0
	var got := 0.0
	for b in stores:
		if need <= 0.0:
			break
		if b["key"] != key or float(b["qty"]) <= 0.0 or float(b["fresh"]) < min_fresh:
			continue
		var take := minf(need, float(b["qty"]))
		b["qty"] = float(b["qty"]) - take
		need -= take
		got += take
		fresh_sum += take * float(b["fresh"])
	stores = stores.filter(func(b): return float(b["qty"]) > 0.001)
	if got <= 0.0:
		return -1.0
	return fresh_sum / got


func _stores_summary() -> String:
	var parts: Array = []
	for k in INGREDIENTS.keys():
		var q := amount(k)
		if q > 0.0:
			parts.append("%s %.0f" % [INGREDIENTS[k]["name"], q])
	if parts.is_empty():
		return "empty stores"
	return "stores of " + ", ".join(PackedStringArray(parts))


func _porters_arrive() -> void:
	# With a garden, the porters bring only the staples: greens and tofu must come from the beds.
	var od = sim.get("outdoors")
	var has_garden: bool = od != null and od.get("garden") != null
	for k in DELIVERY.keys():
		var q: float = DELIVERY[k]
		if has_garden and k in ["greens", "tofu", "ginger"]:
			q *= 0.34
		receive(k, q, rng.randf_range(0.8, 1.0))
	lamp_oil += 3.0
	sim.log_event("Porters puff up the mountain road with sacks of rice, flour, greens, tofu and a jar of lamp oil.", true)


# ---------------------------------------------------------------- meals

func cook() -> Variant:
	for d in sim.cast:
		if d.role == "cook":
			return d
	return null


func cook_skill(d) -> float:
	if d == null:
		return 0.1
	return float(skill.get(d.id, 0.4))


func is_deputy(d, ev: Dictionary) -> bool:
	return sim.temple_resilience_enabled and deputies.get("%d:%s" % [sim.day(), ev["id"]], -1) == d.id


func _can_cover(d) -> bool:
	return d != null and not d.dead and not d.gone and not d.down and d.fight == null \
		and d.rescuer == null and d.rescue_patient == null and not d.get("controlled")


func _relief_worker(station: Vector2i, exclude):
	var best = null
	var best_cost := INF
	for d in sim.cast:
		if d == exclude or not _can_cover(d) or d.role in ["prior", "elder"] or has_tray(d):
			continue
		if sim.env.smoke_at(d.tile) >= sim.env.SMOKE_THICK:
			continue
		var path: Array = map.find_path(d.tile, station)
		if d.tile != station and path.is_empty():
			continue
		var cost: float = float(path.size()) / (0.8 + 0.4 * d.tv("diligence")) - 6.0 * cook_skill(d)
		if cost < best_cost:
			best = d
			best_cost = cost
	return best


func _assign_deputy(ev: Dictionary, key: String, minute: float) -> void:
	var official = cook()
	var current = sim.by_id.get(deputies.get(key, -1))
	if _can_cover(current) or sim.combat.beast_active():
		return
	deputies.erase(key)
	if official != null and official.get("controlled") and minute < float(ev["start"]) - 20.0:
		return
	if _can_cover(official) and not official.asleep:
		if official.goal_key == "cook:" + ev["id"] and (official.tile == map.COOK_SPOT or not official.path.is_empty()):
			return
		if minute < float(ev["start"]) - 30.0:
			return
	var substitute = _relief_worker(map.COOK_SPOT, official)
	if substitute != null:
		deputies[key] = substitute.id
		sim.log_event("%s is covering the stove for %s." % [sim.link(substitute), ev["name"].to_lower()], true)


func _cooking_here(d) -> bool:
	return d != null and not d.down and not d.gone and not d.dead and not d.asleep and d.activity == "cook" and d.tile == map.COOK_SPOT and room_usable(map.room_at(map.COOK_SPOT)) and (sim.structures == null or sim.structures.hp_frac(map.COOK_SPOT) > 0.0)


## Whoever is actively at the stove. A cooking goal alone doesn't prepare food.
func _at_the_stove(_ev: Dictionary):
	if sim.mode != null and not sim.mode.watch and _cooking_here(sim.mode.player):
		return sim.mode.player
	var c = cook()
	if _cooking_here(c):
		return c
	for d in sim.cast:
		if _cooking_here(d):
			return d
	return null


func _prepare_meal(cook_at_stove, key: String, minutes: float) -> void:
	var batch: Dictionary = preparation.get(key, {})
	if batch.get("cook", -1) != cook_at_stove.id:
		# A second cook can finish the same pot.
		if sim.temple_resilience_enabled and not batch.is_empty():
			batch["cook"] = cook_at_stove.id
		else:
			batch = {"cook": cook_at_stove.id, "minutes": 0.0, "inspection_requested": false}
		preparation[key] = batch
	batch["minutes"] = minf(PREP_MINUTES + STOVE_MINUTES, float(batch["minutes"]) + minutes)
	if batch["minutes"] < PREP_MINUTES:
		cook_at_stove.goal_text = "Preparing ingredients"
	elif batch["minutes"] < PREP_MINUTES + STOVE_MINUTES:
		cook_at_stove.goal_text = "Cooking at the stove"
	else:
		cook_at_stove.goal_text = "Laying out bowls for service"


func request_bowl_inspection(d, ev: Dictionary) -> bool:
	if not _cooking_here(d) or ev.is_empty():
		return false
	var key := "%d:%s" % [sim.day(), ev["id"]]
	if served.has(key):
		return false
	_prepare_meal(d, key, 0.0)
	preparation[key]["inspection_requested"] = true
	return true


func _cancel_service(ev: Dictionary, key: String, reason := "The stove wasn’t ready in time.") -> void:
	meal = {"key": key, "ev": ev["id"], "dish": "no cooked meal", "quality": 0.0, "grade": "missed",
		"available": false, "cook": -1, "extra": [], "sick": []}
	served[key] = meal
	preparation.erase(key)
	deputies.erase(key)
	if order.get("ev", "") == ev["id"]:
		order.clear()
	promised.clear()
	sim.log_event("Today's %s was not served. %s" % [ev["name"].to_lower(),reason], true)
	if sim.temple_resilience_enabled:
		_offer_rations(ev, sim.minute_of_day())


func _check_meal_service(ev: Dictionary, minute: float) -> void:
	if meal.has("shelf_bowls"):
		return
	if not serving_location_usable():
		# Reserve only food that never left the kitchen. A carried tray
		# or a plated table cannot reappear as a second batch of bowls.
		var seats := 0
		var batches: Array = []
		for table in meal.tables:
			if not meal.plated.has(table):
				batches.append(meal.tables[table].size())
		batches.sort()
		for i in range(maxi(0,batches.size() - meal.trays.size())):
			seats += int(batches[i])
		if meal.tables.is_empty() and meal.plated.is_empty() and meal.trays.is_empty():
			seats = map.seats.size()
		meal.shelf_bowls = maxi(0,mini(seats,sim.cast.size() - meal.get("diners",{}).size()))
		meal["available"] = false
		if _once("unsafe_tables:" + str(ev.id)):
			sim.log_event("Serving stops: the refectory is unsafe.",true)
			_offer_rations(ev,minute)
		return
	if meal["plated"].size() >= meal["tables"].size() and not meal["tables"].is_empty():
		return
	if minute >= float(ev["end"]) - 12.0 and _once("late_tables:" + str(ev["id"])):
		var waiting: int = meal["tables"].size() - meal["plated"].size()
		if waiting > 0:
			sim.log_event("%s was cooked, but %d tables are still waiting for a tray." % [ev["name"], waiting], true)
		else:
			sim.log_event("%s was cooked, but there are no usable serving tables." % ev["name"], true)
		_offer_rations(ev, minute)
	if not tray_available():
		return
	var c = sim.by_id.get(meal["cook"])
	if c != null and not c.gone and not c.dead and not c.down and not c.asleep and c.fight == null \
		and sim.total_minutes - float(meal["ready_at"]) < 6.0:
		return
	var backup = sim.by_id.get(meal.get("backup_server", -1))
	if not _can_cover(backup) and sim.total_minutes >= float(meal.get("next_server_check", 0.0)):
		meal["next_server_check"] = sim.total_minutes + 5.0
		backup = _relief_worker(SHELF_SPOT, c)
		meal["backup_server"] = backup.id if backup != null else -1


func _offer_rations(ev: Dictionary, minute: float) -> void:
	meal["ration_until"] = sim.total_minutes + float(ev["end"]) - minute + RATION_GRACE
	meal.get_or_add("rations_taken",{})
	if meal.get("shelf_bowls",0) > 0 and ration_location_safe():
		sim.log_event("%d bowls of %s remain at the kitchen shelf. Eat there while the hall is closed." % [meal.shelf_bowls,meal.dish],true)
		return
	var note := "Emergency rations are at the kitchen shelf." if _ration_ingredient() != "" and ration_location_safe() \
		else "Emergency rations are unavailable: no safe shelf access or fresh food."
	sim.log_event(note, true)


func _ration_portion() -> float:
	return 1.0 / maxf(1.0, float(sim.cast.size()))


func _ration_ingredient() -> String:
	for key in RATION_STORES:
		var fresh := 0.0
		for batch in stores:
			if batch["key"] == key and float(batch["fresh"]) >= SPOILED:
				fresh += float(batch["qty"])
		if fresh >= _ration_portion() - 0.000001:
			return key
	return ""


# A portable snack is a real ready-to-eat portion, drawn from the preserved food jar.
# It lives in Gear like any other small object and may be moved, dropped, or stolen.
func snack_stock() -> bool:
	var fresh := 0.0
	for b in stores:
		if b.key == "pickles" and float(b.fresh) >= SPOILED:
			fresh += float(b.qty)
	return fresh >= _ration_portion() * 0.5


func snack_slot(d, uid: int = -1) -> Dictionary:
	for slot in ["hand", "offhand"]:
		var it = sim.gear.hand_of(d) if slot == "hand" else sim.gear.offhand_of(d)
		if _usable_snack(it,uid):
			return {"slot":slot,"item":it}
	for it in sim.gear.sleeve_of(d):
		if _usable_snack(it,uid):
			return {"slot":"sleeve:%d" % it.uid,"item":it}
	return {}


func _usable_snack(it, uid: int) -> bool:
	return it != null and it.kind == "snack" and (uid < 0 or it.uid == uid) and float(it.get("expires",0)) > sim.total_minutes


func _snack_ready(d) -> bool:
	return d!=null and not d.dead and not d.down and not d.gone and not d.asleep and d.fight==null


func pack_snack(d, from_cook := false) -> bool:
	if not _snack_ready(d) or not snack_stock() or not snack_slot(d).is_empty() or not ration_location_safe():
		return false
	if from_cook:
		var c = cook()
		if not _snack_ready(c) or d.tile.distance_to(c.tile)>3.0 or not map.in_view(d.tile,c.tile) or map.room_at(d.tile) not in ["kitchen","refectory"] or map.room_at(c.tile) not in ["kitchen","refectory"]:
			return false
		if d.tile.distance_to(SHELF_SPOT)>7.0:
			return false
	elif d.tile != SHELF_SPOT:
		return false
	var it = sim.gear.make("snack")
	it["expires"] = sim.total_minutes + 1440.0
	var where: String = sim.gear.receive(d,it)
	if where == "":
		return false
	_use("pickles",_ration_portion()*0.5,SPOILED)
	sim.gear._changed()
	sim.log_event("%s packs a pickle snack from the kitchen stores." % sim.link(d), false)
	return true


func eat_snack(d, uid: int = -1) -> bool:
	if not _snack_ready(d):
		return false
	var source := snack_slot(d,uid)
	if source.is_empty():
		return false
	sim.gear._take_off(d,source.slot)
	sim.gear._changed()
	d.hunger = maxf(0.0,d.hunger-0.22)
	sim.log_event("%s eats a packed pickle snack." % sim.link(d),false)
	return true


func share_snack(d, partner, uid: int = -1) -> bool:
	if d==partner or not _snack_ready(d) or not _snack_ready(partner) or d.tile.distance_to(partner.tile)>2.0 or not map.in_view(d.tile,partner.tile):
		return false
	var source := snack_slot(d,uid)
	if source.is_empty():
		return false
	# Share a single item, immediately eaten together. No second item or pantry debit.
	sim.gear._take_off(d,source.slot)
	sim.gear._changed()
	d.hunger = maxf(0.0,d.hunger-0.11)
	partner.hunger = maxf(0.0,partner.hunger-0.11)
	sim.log_event("%s shares a packed pickle snack with %s." % [sim.link(d),sim.link(partner)],true)
	return true


func _active_ration_meal() -> Dictionary:
	for ev in sim.events_today:
		if ev["kind"] != "meal":
			continue
		var batch: Dictionary = served.get("%d:%s" % [sim.day(), ev["id"]], {})
		if float(batch.get("ration_until", -1.0)) >= sim.total_minutes:
			return batch
	return {}


func _ration_meal(d) -> Dictionary:
	if not sim.temple_resilience_enabled or d.dead or d.down or d.gone or d.hunger < 0.45:
		return {}
	var batch := _active_ration_meal()
	if batch.is_empty() or not ration_location_safe() or batch["rations_taken"].has(d.id) or batch.get("diners", {}).has(d.id):
		return {}
	if batch.get("key") == meal.get("key") and food_for(d) and d.activity == "eat":
		return {}
	return batch


## A pantry portion is independent of meal service. It never marks a meal
## attended or uses a serving tray. Recheck the shelf and stores on arrival.
func pantry_available(d) -> bool:
	if not sim.temple_resilience_enabled or not _snack_ready(d) or d.hunger <= sim.cultivation.EMPTY_STOMACH:
		return false
	if sim.current_event().get("kind","") == "meal" or not _active_ration_meal().is_empty():
		return false
	return ration_location_safe() and _ration_ingredient() != ""


func eat_from_pantry(d) -> bool:
	if d.tile != SHELF_SPOT or not pantry_available(d):
		return false
	var key := _ration_ingredient()
	if _use(key, _ration_portion(), SPOILED) < 0.0:
		return false
	d.hunger = maxf(0.0, d.hunger - 0.45)
	sim.log_event("%s eats a portion of %s at the kitchen shelf." % [sim.link(d), INGREDIENTS[key].name], false)
	return true


func ration_available(d) -> bool:
	var batch := _ration_meal(d)
	return not batch.is_empty() and (hot_bowls() or _ration_ingredient() != "")


func hot_bowls() -> bool:
	return meal.get("shelf_bowls",0)>0 and meal.get("ration_until",-1)>=sim.total_minutes


func take_ration(d) -> bool:
	if d.tile != SHELF_SPOT:
		return false
	var batch := _ration_meal(d)
	if batch.is_empty():
		return false
	if hot_bowls() and batch.key == meal.key:
		batch.shelf_bowls -= 1
		batch.rations_taken[d.id] = true
		d.done_events[batch.ev] = true
		d.hunger = minf(d.hunger,0.15)
		sim.log_event("%s eats a bowl of %s at the kitchen shelf." % [sim.link(d),batch.dish],false)
		_meal_effects(d)
		return true
	var key := _ration_ingredient()
	if key.is_empty():
		return false
	_use(key, _ration_portion(), SPOILED)
	batch["rations_taken"][d.id] = true
	d.done_events[batch["ev"]] = true
	d.hunger = maxf(0.0, d.hunger - 0.45)
	sim.log_event("%s takes a ration of %s from the kitchen shelf." % [sim.link(d), INGREDIENTS[key]["name"]], false)
	return true


func food_is_out() -> bool:
	return not meal.is_empty() and meal.get("available", true)


func _table_tile(seat: Vector2i) -> Vector2i:
	for dy in [1, -1]:
		var t := seat + Vector2i(0, dy)
		if map.objects.get(t) == "table":
			return t
	return Vector2i(-1, -1)


func table_group(tile: Vector2i) -> Vector2i:
	if map.objects.get(tile) != "table":
		return Vector2i(-1, -1)
	while map.objects.get(tile + Vector2i.LEFT) == "table":
		tile += Vector2i.LEFT
	return tile


func _serving_tables() -> Dictionary:
	var tables := {}
	for seat in map.seats:
		if not seat_usable(seat):
			continue
		var table := table_group(_table_tile(seat))
		if table.x >= 0:
			tables.get_or_add(table, []).append(seat)
	return tables


func food_for(d) -> bool:
	if not food_is_out() or not serving_location_usable():
		return false
	if d.seat.x < 0:
		return map.room_at(d.tile) == "refectory"
	return meal.get("plated", {}).has(table_group(_table_tile(d.seat)))


func has_tray(d) -> bool:
	return meal.get("trays", {}).has(d.id)


func tray_available() -> bool:
	return not meal.has("shelf_bowls") and meal.get("tables", {}).size() > meal.get("plated", {}).size() + meal.get("trays", {}).size()


func table_needs_service(tile: Vector2i) -> bool:
	var table := table_group(tile)
	return meal.get("tables", {}).has(table) and not meal.get("plated", {}).has(table)


func take_meal_tray(d) -> bool:
	if d.tile != SHELF_SPOT or d.gone or d.dead or d.down or d.fight != null or has_tray(d) or not tray_available():
		return false
	meal["trays"][d.id] = sim.total_minutes
	d.goal_text = "Carrying a meal tray"
	sim.log_event("%s picks up a tray of %s in the kitchen." % [sim.link(d), meal["dish"]], false)
	return true


func serve_meal_table(d, tile: Vector2i) -> bool:
	var distance := absi(d.tile.x - tile.x) + absi(d.tile.y - tile.y)
	if meal.has("shelf_bowls") or not serving_location_usable() or distance != 1 or d.gone or d.dead or d.down or d.fight != null or not has_tray(d) or not table_needs_service(tile):
		return false
	var table := table_group(tile)
	meal["trays"].erase(d.id)
	meal["plated"][table] = d.id
	meal["available"] = true
	d.goal_text = "Serving the refectory"
	sim.log_event("%s sets a tray of %s on the table." % [sim.link(d), meal["dish"]], true)
	return true


func _reclaim_trays() -> void:
	var trays: Dictionary = meal.get("trays", {})
	for id in trays.keys():
		var d = sim.by_id.get(id)
		var player_holds_it: bool = sim.mode != null and not sim.mode.watch and d == sim.mode.player
		var abandoned: bool = not player_holds_it and sim.total_minutes - float(trays[id]) >= TRAY_TIMEOUT
		if d == null or d.gone or d.dead or d.down or abandoned:
			trays.erase(id)


func _plan_meal_service(d) -> Array:
	if not has_tray(d):
		if not tray_available():
			return []
		return [{"walk": SHELF_SPOT, "text": "Going to the kitchen for a meal tray"},
			{"act": "lift_tray", "mins": 1.0, "text": "Picking up a meal tray", "done": take_meal_tray.bind(d)}]
	var best: Array = []
	var spot := Vector2i(-1, -1)
	for table in meal["tables"]:
		if meal["plated"].has(table):
			continue
		for seat in meal["tables"][table]:
			var tile := _table_tile(seat)
			if seat == d.tile:
				return [{"act": "serve_tray", "mins": 1.0, "text": "Setting out the bowls", "done": serve_meal_table.bind(d, tile)}]
			var path: Array = map.find_path(d.tile, seat)
			if not path.is_empty() and (spot.x < 0 or path.size() < best.size()):
				best = path
				spot = seat
	if spot.x < 0:
		return []
	return [{"walk": spot, "text": "Carrying a tray to the refectory"},
		{"act": "serve_tray", "mins": 1.0, "text": "Setting out the bowls", "done": serve_meal_table.bind(d, _table_tile(spot))}]


## The dishes the stores can make right now, for the cook to choose from.
## Each is {label, staple, side, ginger, dumplings}; the label names what it uses.
func menu_options(ev: Dictionary) -> Array:
	var out: Array = []
	var sides: Array = []
	for k in ["tofu", "greens", "pickles"]:
		if amount(k) >= 1.0:
			sides.append(k)
	var ginger_ok: bool = amount("ginger") >= 0.5
	if ev.get("id", "") == "supper" and amount("flour") >= 1.0:
		for k in ["tofu", "greens"]:
			if sides.has(k):
				out.append({"label": "%s (%s filling)" % [cuisine["dumpling"], "tofu" if k == "tofu" else "vegetable"],
					"staple": "flour", "side": k, "ginger": false, "dumplings": true})
	for st in ["rice", "millet", "flour"]:
		if amount(st) < 1.0:
			continue
		for sd in sides + [""]:
			var lbl: String = cuisine["staple"][st] + ("" if sd == "" else " with " + cuisine["side"][sd])
			out.append({"label": lbl, "staple": st, "side": sd, "ginger": false, "dumplings": false})
			if ginger_ok:
				out.append({"label": lbl + " and " + cuisine["soup"], "staple": st, "side": sd, "ginger": true, "dumplings": false})
	return out


## The cook (or whoever took the stove) picks the dish for this meal.
func choose_dish(d, ev: Dictionary, choice: Dictionary) -> void:
	order = choice.duplicate()
	order["ev"] = ev.get("id", "")
	order["by"] = d.id if d != null else -1


func _serve(ev: Dictionary, key: String) -> void:
	var official = cook()
	var c = _at_the_stove(ev)
	if c == null:
		_cancel_service(ev, key)
		return
	if c != official:
		# Someone else cooked. People notice; the cook takes it as help or as an insult.
		sim.log_event("[b]%s cooked %s[/b] instead of the cook." % [sim.link(c), ev["name"].to_lower()], true)
		c.add_memory("I cooked %s for the whole temple." % ev["name"].to_lower(), 0.6)
		if official != null:
			if official.goal_key.begins_with("cook:") or official.activity == "cook" or official.tv("pride") > 0.6:
				official.add_grudge(c, 0.1, "took over my kitchen")
				official.say("Who said you could touch my stove?")
			else:
				official.add_affection(c, 0.1, "took over the cooking")
		if not skill.has(c.id):
			skill[c.id] = clampf(0.15 + 0.3 * c.tv("diligence"), 0.0, 1.0)
	var cold: bool = outdoor_temperature() < 8.0
	var dumplings: bool = ev["id"] == "supper" and amount("flour") >= 1.0 and (amount("greens") >= 1.0 or amount("tofu") >= 1.0)
	# A dish chosen by whoever is at the stove, if the stores still hold what it needs.
	var chosen: Dictionary = {}
	if not order.is_empty() and order.get("ev", "") == ev["id"] and int(order.get("by", -1)) == c.id:
		var ok: bool = amount(order["staple"]) >= 1.0 and (order["side"] == "" or amount(order["side"]) >= 1.0)
		if ok:
			chosen = order
			dumplings = bool(order["dumplings"])
	order = {}
	var parts: Array = []
	var freshness: Array = []
	var q := 0.0
	var thin := false
	var spoil := 0.0
	var staple := ""
	if not chosen.is_empty():
		staple = chosen["staple"]
	elif dumplings:
		staple = "flour"
	else:
		for k in ["rice", "millet", "flour"]:
			if amount(k) >= 1.0:
				staple = k
				break
	if staple == "":
		thin = true
		var scrape := 0.0
		for k in ["rice", "millet", "flour"]:
			scrape = maxf(scrape, _use(k, amount(k)))
		parts.append("thin gruel")
	else:
		var f := _use(staple)
		freshness.append(f)
		parts.append(cuisine["staple"][staple])
	var side := ""
	if not chosen.is_empty():
		side = chosen["side"]
	else:
		for k in (["greens", "tofu"] if dumplings else ["tofu", "greens", "pickles"]):
			if amount(k) >= 1.0:
				side = k
				break
	if side != "":
		var fs := _use(side)
		freshness.append(fs)
		if not dumplings:
			parts.append("with " + cuisine["side"][side])
	if dumplings:
		parts = ["%s (%s filling)" % [cuisine["dumpling"], "tofu" if side == "tofu" else "vegetable"]]
	var ginger := false
	var want_ginger: bool = bool(chosen["ginger"]) if not chosen.is_empty() else cold
	if want_ginger and amount("ginger") >= 0.5:
		freshness.append(_use("ginger", 0.5))
		ginger = true
		parts.append("and " + cuisine["soup"])
	var feast: bool = _holy_day() and not thin
	if feast:
		parts.append("and " + cuisine["feast"] + " for the holy day")

	# Water and firewood.
	var water_ok := water >= WATER_PER_MEAL
	water = maxf(0.0, water - WATER_PER_MEAL)
	var wood_ok := firewood >= WOOD_PER_MEAL
	firewood = maxf(0.0, firewood - WOOD_PER_MEAL)
	stove_heat = 1.0

	var avg_fresh := 0.7
	if not freshness.is_empty():
		avg_fresh = 0.0
		for f in freshness:
			avg_fresh += f
			if f < SPOILED:
				spoil += (SPOILED - f) / SPOILED / freshness.size()
		avg_fresh /= freshness.size()
	q = 0.2 + 0.5 * cook_skill(c) + 0.25 * (avg_fresh - 0.5) + 0.08 * c.mood + c.fortune * 0.5
	skill[c.id] = minf(1.0, cook_skill(c) + 0.004)
	var touch := _chef_touch(c)
	if touch != "":
		parts[0] = touch + " " + parts[0]
		q += 0.04
	q += (0.1 if feast else 0.0)
	q += (0.05 if side != "" else -0.15) + (0.05 if ginger else 0.0) + (0.05 if dumplings else 0.0)
	q += rng.randf_range(-0.08, 0.08)
	var problems: Array = []
	if not water_ok:
		q -= 0.25
		problems.append("not enough water, so it's scorched")
	if not wood_ok:
		q -= 0.2
		problems.append("the fire ran out of wood, so it's half raw")
	if thin:
		q = minf(q, 0.15)
	q = clampf(q, 0.0, 1.0)

	# Extra portions: whoever charmed the cook today, plus the cook's favourite.
	var extra: Array = []
	for id in promised.keys():
		extra.append(id)
	var fav = null
	var best := 0.25
	for o in sim.cast:
		if o == c or extra.has(o.id):
			continue
		var a: float = c.rel_to(o.id)["affection"]
		if a > best:
			best = a
			fav = o
	if fav != null:
		extra.append(fav.id)
	promised.clear()

	var dish := " ".join(PackedStringArray(parts))
	var intercepted := _check_bowls(c, key)
	meal = {"key": key, "ev": ev["id"], "dish": dish, "quality": q, "grade": grade_word(q), "spoil": spoil,
		"extra": extra, "dumplings": dumplings, "thin": thin, "ginger": ginger, "cook": c.id if c != null else -1,
		"problems": problems, "sick": [], "intercepted": intercepted, "available": false,
		"ready_at": sim.total_minutes, "tables": _serving_tables(), "plated": {}, "trays": {}}
	preparation.erase(key)
	deputies.erase(key)
	served[key] = meal
	var line := "Today's %s is ready in the kitchen: [b]%s[/b] (%s)." % [ev["name"].to_lower(), dish, meal["grade"]]
	if not problems.is_empty():
		line += " Trouble: %s." % ", ".join(PackedStringArray(problems))
	sim.log_event(line, true)
	if spoil > 0.0:
		sim.log_event("Some of the %s in that pot had gone off. (risk of food sickness %d%%)" % [dish, int(spoil * 60.0)], false)
	if not water_ok and rota.has("water") and not supply_done.get("water", false):
		var slacker = sim.by_id[rota["water"]]
		c.add_grudge(slacker, 0.12, "left the water vat empty")
		sim.log_event("%s bangs a ladle on the empty vat: \"%s! Where is my water?\"" % [sim.link(c), slacker.given_name], true)
	if not wood_ok and rota.has("wood") and not supply_done.get("wood", false):
		var lazy = sim.by_id[rota["wood"]]
		c.add_grudge(lazy, 0.12, "no firewood for the stove")
		sim.log_event("%s glares at the empty firewood bin and mutters %s's name." % [sim.link(c), lazy.given_name], true)


static func grade_word(q: float) -> String:
	if q < 0.2:
		return "burnt and sad"
	if q < 0.45:
		return "plain"
	if q < 0.7:
		return "good"
	return "very nourish"


## disciple.gd calls this when someone finishes eating at a meal.
func on_eat(d, ev: Dictionary, in_kitchen := false) -> void:
	if not food_is_out() or (not in_kitchen and not food_for(d)) or meal["ev"] != ev.get("id", ""):
		return
	_meal_effects(d)


func _meal_effects(d) -> void:
	if sim.temple_resilience_enabled:
		meal.get_or_add("diners", {})[d.id] = true
	var q: float = meal["quality"]
	if meal["thin"]:
		d.hunger = 0.45
	d.mood = clampf(d.mood + (q - 0.45) * 0.35, -1.0, 1.0)
	if q >= 0.7:
		d.energy = minf(1.0, d.energy + 0.1)
	if meal["ginger"]:
		d.wounds["chill"] = maxf(0.0, float(d.wounds.get("chill", 0.0)) - 0.15)
	var c = sim.by_id.get(meal["cook"])
	if c != null and c != d:
		if q >= 0.7 and rng.randf() < 0.25:
			_say(d, "good_food")
			d.add_affection(c, 0.03, "cooked a good meal")
		elif meal["thin"] and rng.randf() < 0.4:
			_say(d, "thin")
		elif q < 0.3 and rng.randf() < 0.35:
			_say(d, "bad_food")
			if d.tv("temper") > 0.6 or d.tv("pride") > 0.7:
				d.add_grudge(c, 0.06, "the food was %s" % meal["grade"])
		if suspected_cook > 0.3 and _believes_cook_poisoner(d) and rng.randf() < 0.3:
			_say(d, "warily")
	if d.id in meal["extra"] and c != null and c != d:
		_extra_portion(d, c)
	# The bowl on the shelf.
	if tainted.has(d.id):
		var t: Dictionary = tainted[d.id]
		tainted.erase(d.id)
		_poisoned(d, t)
		return
	var spoil: float = meal["spoil"]
	if spoil > 0.0 and not sim.roll(d, 1.0 - spoil * 0.6):
		_food_sickness(d)


## The cook eats standing at the stove after the meal is served.
func on_cook_done(d, ev_id: String) -> void:
	var key := "%d:%s" % [sim.day(), ev_id]
	var batch: Dictionary = served.get(key, {})
	if meal.get("key", "") == key and food_is_out() and batch["cook"] == d.id:
		d.hunger = minf(d.hunger, 0.15)
		on_eat(d, {"id": ev_id}, true)


func _extra_portion(d, c) -> void:
	var what: String = "two extra dumplings" if meal["dumplings"] else "an extra scoop"
	d.hunger = 0.0
	d.mood = minf(1.0, d.mood + 0.1)
	d.add_affection(c, 0.08, "gave me an extra portion")
	favours[d.id] = int(favours.get(d.id, 0)) + 1
	if rng.randf() < 0.4:
		_say(d, "extra")
	sim.log_event("%s slips %s %s." % [sim.link(c), sim.link(d), what], true)
	# Who saw it? Neighbours at the table, and anyone sharp-eyed and greedy in the hall.
	var seen := 0
	for o in sim.cast:
		if o == d or o == c or o.asleep or o.activity != "eat":
			continue
		var dist: int = absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y)
		var p: float = 0.7 if dist <= 2 else 0.15 + 0.3 * o.tv("curiosity")
		if rng.randf() > p:
			continue
		seen += 1
		_add_rumour(o, "favour:%d:%d" % [sim.day(), d.id], {"type": "favour", "who": d.id, "what": what})
		_jealousy(o, d, c, what)
	if seen == 0:
		sim.log_event("Nobody notices the extra %s." % ("dumplings" if meal["dumplings"] else "scoop"), false)


func _jealousy(o, d, c, what: String) -> void:
	var seen_key := "%d:%d:%d" % [sim.day(), o.id, d.id]
	if envied.has(seen_key):
		return
	envied[seen_key] = true
	var envy: float = 0.5 * o.tv("pride") + 0.4 * o.tv("greed") + 0.2 * o.hunger - 0.3 * o.tv("kindness")
	if envy < 0.35:
		return
	var aff: float = o.rel_to(d.id)["affection"]
	if aff > 0.4:
		return
	if rng.randf() < 0.5:
		_say(o, "jealous", {"who": d.given_name})
	o.add_grudge(d, 0.04 + 0.1 * envy, "got %s and I didn't" % what)
	if envy > 0.6 and c != null and rng.randf() < 0.5:
		o.add_grudge(c, 0.04, "the cook has favourites")


func _food_sickness(d) -> void:
	d.take_hit("poison", rng.randf_range(0.15, 0.35))
	d.mood = maxf(-1.0, d.mood - 0.25)
	_say(d, "sick")
	d.add_memory("Got sick after %s." % meal["dish"], 0.6)
	sim.log_event("%s turns green and runs for the latrine. (food sickness)" % sim.link(d), true)
	meal["sick"].append(d.id)
	_open_incident({"kind": "spoiled", "victims": [d.id], "plot": -1, "meal": meal["key"], "dish": meal["dish"]})


# ---------------------------------------------------------------- supply chores

## disciple.gd adds these to the goals it scores.
func candidates_for(d, night: bool, in_chores: bool) -> Array:
	var c: Array = []
	if night or d.down:
		return c
	if has_tray(d) and not meal.has("shelf_bowls"):
		c.append({"key": "kitchen:serve_meal", "score": 1.24})
	elif tray_available():
		var c_at_stove = sim.by_id.get(meal["cook"])
		var help_needed: bool = c_at_stove == null or c_at_stove.gone or c_at_stove.dead or c_at_stove.down
		var delay: float = sim.total_minutes - float(meal["ready_at"])
		if sim.temple_resilience_enabled:
			if d == c_at_stove or d.id == meal.get("backup_server", -1):
				c.append({"key": "kitchen:serve_meal", "score": 1.18 if d == c_at_stove else 1.08})
		elif d == c_at_stove or (d.role == "cook" and delay >= 7.0) or ((help_needed or delay >= 12.0) and d.tv("kindness") > 0.65):
			c.append({"key": "kitchen:serve_meal", "score": 1.18 if d == c_at_stove else 1.04})
	if sim.temple_resilience_enabled:
		var batch := _ration_meal(d)
		if not batch.is_empty() and d.attending.get(batch["ev"], false) and (hot_bowls() or _ration_ingredient() != ""):
			c.append({"key": "kitchen:ration", "score": 1.07})
		elif not has_tray(d) and pantry_available(d):
			c.append({"key":"kitchen:pantry", "score":1.07})
	var m: float = sim.minute_of_day()
	var ev: Dictionary = sim.current_event()
	var at_meal: bool = not ev.is_empty() and ev["kind"] == "meal"
	var free: bool = (m >= 780.0 and m < 1020.0) or (m >= 1095.0 and m < 1250.0)

	# The poisoner's plot outranks almost everything.
	if schemes.has(d.id):
		var s: Dictionary = schemes[d.id]
		var needs_bane: bool = not carries_bane(d) if sim.carried_poison_rules else s["stage"] == "fetch"
		if s["stage"] != "waiting" and needs_bane and not at_meal and _bane_source_quiet(d):
			c.append({"key": "kitchen:fetch_bane", "score": 1.15})
		elif s["stage"] != "waiting" and not needs_bane and _kitchen_window(d):
			c.append({"key": "kitchen:taint", "score": 1.15})

	if d.role == "cook":
		if m >= 450.0 and m < 690.0 and not sorted_today.has(d.id):
			c.append({"key": "kitchen:sort", "score": 0.55 + 0.35 * d.tv("diligence")})
		if free and not at_meal:
			c.append({"key": "kitchen:tend", "score": 0.4 + 0.3 * d.tv("diligence") + d._jitter("tend")})
		return c

	# Supply rota: water and wood during chores, lamps at dusk.
	for chore in ["water", "wood"]:
		if rota.get(chore, -1) == d.id and in_chores and not supply_done.get(chore, false):
			c.append({"key": "kitchen:" + chore, "score": 0.5 + 0.4 * d.tv("diligence") + _urgency(chore)})
	if rota.get("lamps", -1) == d.id and m >= 1110.0 and m < 1250.0 and not supply_done.get("lamps", false):
		c.append({"key": "kitchen:lamps", "score": 0.7 + 0.25 * d.tv("diligence")})
	# Anyone kind pitches in when the vat or bin is nearly empty.
	if (in_chores or free) and d.tv("kindness") > 0.6:
		for chore in ["water", "wood"]:
			if _urgency(chore) >= 0.3:
				c.append({"key": "kitchen:" + chore, "score": 0.35 + 0.3 * d.tv("kindness")})

	# Sweet-talking the cook for a snack.
	if free and d.hunger>0.6 and not snack_slot(d).is_empty():
		c.append({"key":"kitchen:eat_snack","score":0.93})
	if free and not at_meal and not begged.has(d.id) and snack_stock() and snack_slot(d).is_empty():
		var k = cook()
		if k != null and not k.asleep and not k.down and map.room_at(k.tile) in ["refectory", "kitchen"]:
			var want: float = 0.1 + 0.35 * d.hunger + 0.3 * d.tv("greed") + 0.1 * d.tv("sociability") + d._jitter("beg")
			c.append({"key": "kitchen:beg", "score": want})
	return c


func _urgency(chore: String) -> float:
	match chore:
		"water":
			return clampf((10.0 - water) / 20.0, 0.0, 0.5)
		"wood":
			return clampf((6.0 - firewood) / 12.0, 0.0, 0.5)
	return 0.0


func make_plan(d, key: String) -> Array:
	match key:
		"kitchen:serve_meal":
			return _plan_meal_service(d)
		"kitchen:pantry":
			return [{"walk":SHELF_SPOT, "text":"Going to the kitchen shelf"},
				{"act":"eat_ration", "mins":2.0, "text":"Getting food between meals", "done":eat_from_pantry.bind(d)}]
		"kitchen:ration":
			return [{"walk": SHELF_SPOT, "text": "Going to the kitchen shelf"},
				{"act": "eat_ration", "mins": 2.0, "text": "Getting food at the shelf", "done": take_ration.bind(d)}]
		"kitchen:water":
			var frozen := outdoor_temperature() < -2.0
			return [{"walk": map.WELL_SIDE, "text": "Carrying buckets to the well"},
				{"act": "draw_water", "mins": 10.0 if frozen else 4.0, "text": "Breaking the ice on the well" if frozen else "Drawing water",
					"done": _drew_water.bind(d, frozen)},
				{"walk": VAT_SPOT, "text": "Carrying two full buckets on a yoke"},
				{"act": "pour", "mins": 1.0, "text": "Pouring water into the kitchen vat", "done": _poured.bind(d)}]
		"kitchen:wood":
			if split_wood >= 4.0 and firewood < BIN_MAX - 2.0:
				return [{"walk": CHOP_SPOT, "text": "Fetching split wood"},
					{"act": "load", "mins": 2.0, "text": "Loading firewood onto a back frame"},
					{"walk": BIN_SPOT, "text": "Carrying firewood to the kitchen"},
					{"act": "stack", "mins": 2.0, "text": "Stacking wood by the stove", "done": _hauled.bind(d)}]
			return [{"walk": CHOP_SPOT, "text": "Going to chop wood"},
				{"act": "chop", "mins": 20.0, "text": "Chopping firewood", "done": _chopped.bind(d)}]
		"kitchen:lamps":
			var p: Array = [{"walk": OIL_SPOT, "text": "Fetching the oil can"},
				{"act": "fill_can", "mins": 2.0, "text": "Filling the oil can"}]
			for i in lamps.size():
				p.append({"walk": lamps[i]["tile"], "text": "Going round the lamps"})
				p.append({"act": "fill_lamp", "mins": 1.5, "text": "Filling and lighting a lamp", "done": _filled_lamp.bind(d, i)})
			p.append({"call": _lamps_finished.bind(d)})
			return p
		"kitchen:eat_snack":
			return [{"act":"eat_snack","mins":2.0,"text":"Eating a packed snack","done":eat_snack.bind(d)}]
		"kitchen:beg":
			var k = cook()
			if k == null:
				return []
			var near: Vector2i = k.tile + Vector2i(0, -1)
			if not map.walkable(near):
				near = k.tile
			return [d._approach_step(near, k, "Wandering into the kitchen, sniffing"),
				{"act": "chat", "mins": 6.0, "text": "Sweet-talking the cook", "done": _begged.bind(d)}]
		"kitchen:sort":
			return [{"walk": PANTRY_SPOT, "text": "Checking the stores"},
				{"act": "sort", "mins": 15.0, "text": "Sniffing jars and sorting the stores", "done": _sorted.bind(d)}]
		"kitchen:tend":
			return [{"walk": map.COOK_SPOT, "text": "Back to the kitchen"},
				{"act": "tend", "mins": 30.0, "text": "Chopping greens and watching the pot"}]
		"kitchen:fetch_bane":
			var source := bane_source()
			var room: String = source["name"]
			return [{"walk": source["spot"], "text": "Going to the " + room, "cover": "Walking to the " + room},
				{"act": "fetch_bane", "mins": 3.0, "text": "Taking a dose from the rat bane jar",
					"cover": "Looking around the " + room, "done": _took_bane.bind(d)}]
		"kitchen:taint":
			return [{"walk": SHELF_SPOT, "text": "Slipping into the empty kitchen", "cover": "Looking for a snack"},
				{"act": "taint", "mins": 2.0, "text": "Rubbing rat bane into %s's bowl" % sim.by_id[schemes[d.id]["target"]].short_name(),
					"cover": "Looking at the bowls", "done": _tainted.bind(d)}]
	return []


func _drew_water(d, frozen: bool) -> void:
	d.energy = maxf(0.0, d.energy - 0.03)
	if frozen or rng.randf() < 0.25:
		_say(d, "frozen" if frozen else "water")


func _poured(d) -> void:
	water = minf(VAT_MAX, water + 2.0)
	_kitchen_chat(d)
	if water >= VAT_MAX - 3.0:
		_chore_done(d, "water", "The kitchen vat is full again.")


func _chopped(d) -> void:
	split_wood += 3.0
	d.energy = maxf(0.0, d.energy - 0.05)
	d.fighting = minf(1.0, d.fighting + 0.004)   # chopping wood is training (systems-map.md §5)
	if rng.randf() < 0.3:
		_say(d, "wood")


func _hauled(d) -> void:
	var moved := minf(minf(4.0, split_wood), BIN_MAX - firewood)
	split_wood -= moved
	firewood += moved
	_kitchen_chat(d)
	if firewood >= BIN_MAX - 2.0:
		_chore_done(d, "wood", "The firewood bin by the stove is stacked high.")


func _filled_lamp(d, i: int) -> void:
	if i >= lamps.size():
		return
	var need: float = (1.0 - float(lamps[i]["oil"])) * OIL_PER_LAMP
	if lamp_oil < need:
		lamps[i]["oil"] = float(lamps[i]["oil"]) + lamp_oil / OIL_PER_LAMP
		lamp_oil = 0.0
		return
	lamp_oil -= need
	lamps[i]["oil"] = 1.0


func _lamps_finished(d) -> Array:
	_chore_done(d, "lamps", "The lamps are lit around the courtyard." if lamp_oil > 0.0 else "The oil jar is empty. Some lamps stay dark.")
	if rng.randf() < 0.4:
		_say(d, "lamps")
	return []


func _chore_done(d, chore: String, text: String) -> void:
	if supply_done.get(chore, false):
		return
	supply_done[chore] = true
	sim.log_event("%s (%s)" % [text, sim.link(d)], true)
	var c = cook()
	if c != null and c != d:
		c.add_affection(d, 0.04, "did their kitchen chore")


func _burn_lamps(m: float, mod: float) -> void:
	if mod < 1140.0 and mod >= 330.0:
		return
	for l in lamps:
		l["oil"] = maxf(0.0, float(l["oil"]) - m / 600.0)


func lamp_lit(l: Dictionary) -> bool:
	var mod: float = sim.minute_of_day()
	return (mod >= 1140.0 or mod < 330.0) and float(l["oil"]) > 0.0


## Public: true if a tile is outdoors at night with no lit lamp nearby. Thieves love it.
func dark_at(t: Vector2i) -> bool:
	var mod: float = sim.minute_of_day()
	if mod < 1200.0 and mod >= 300.0:
		return false
	for l in lamps:
		if lamp_lit(l) and absi(l["tile"].x - t.x) + absi(l["tile"].y - t.y) <= 5:
			return false
	return true


func _dark_check() -> void:
	var dark := 0
	for l in lamps:
		if not lamp_lit(l):
			dark += 1
	if dark > lamps.size() / 2:
		sim.log_event("Half the courtyard lamps are dark tonight. Good night for thieves.", true)


# ---------------------------------------------------------------- the cook's own work

func _sorted(d) -> void:
	sorted_today[d.id] = true
	var off := spoiled_amount()
	if off <= 0.0:
		sim.log_event("%s checks the stores: %s." % [sim.link(d), _stores_summary()], false)
		return
	var careful: float = 0.3 + 0.5 * d.tv("diligence") + 0.3 * d.tv("honesty") - 0.4 * d.tv("greed")
	_say(d, "sort")
	if rng.randf() < careful:
		stores = stores.filter(func(b): return float(b["fresh"]) >= SPOILED)
		sim.log_event("%s throws out %.0f meals' worth of spoiled food. The pigs downhill will eat well." % [sim.link(d), off], true)
	else:
		sim.log_event("%s sniffs the old tofu and greens, shrugs, and keeps them. \"Is still fine.\"" % sim.link(d), false)


func _begged(d) -> void:
	begged[d.id] = true
	var k = cook()
	if k == null or absi(k.tile.x - d.tile.x) + absi(k.tile.y - d.tile.y) > 3:
		return
	_say(d, "beg")
	var chance: float = 0.25 + 0.6 * float(k.rel_to(d.id)["affection"]) + 0.2 * d.tv("sociability") - 0.15 * k.tv("honesty") + 0.1 * k.tv("kindness")
	_kitchen_chat(d)
	if sim.roll(d, chance) and pack_snack(d,true):
		_say(k, "give")
		if d.tv("kindness")<0.55 or d.hunger>0.6:
			eat_snack(d)
		d.mood = minf(1.0, d.mood + 0.1)
		d.add_affection(k, 0.08, "gave me food when I asked")
		k.add_affection(d, 0.05, "came to me hungry and I fed them")
		promised[d.id] = true
		var deal := ""
		if k.tv("greed") > 0.5 and rota.get("water", -1) != d.id:
			# A greedy cook trades food for labour: carry water tomorrow.
			deal = " In return, %s will carry water." % d.given_name
			supply_done.erase("water")
			rota["water"] = d.id
		sim.log_event("%s wheedles a snack out of %s and is promised extra at the next meal.%s" % [sim.link(d), sim.link(k), deal], true)
		for o in sim.cast:
			if o != d and o != k and not o.asleep and map.room_at(o.tile) == "refectory":
				_jealousy(o, d, k, "a snack from the kitchen")
	else:
		_say(k, "shoo")
		d.mood = maxf(-1.0, d.mood - 0.05)
		sim.log_event("%s tries to charm %s out of a snack and is chased out with a ladle." % [sim.link(d), sim.link(k)], true)


# ---------------------------------------------------------------- gossip hub

## Everyone who comes into the kitchen trades rumours with the cook (npc-minds.md §6).
func _kitchen_chat(d) -> void:
	var k = cook()
	if k == null or k == d or k.asleep or k.down:
		return
	if absi(k.tile.x - d.tile.x) + absi(k.tile.y - d.tile.y) > 5:
		return
	sim.share_gossip(k, d)
	sim.share_gossip(d, k)
	if rng.randf() < 0.15:
		sim.log_event("%s and %s trade whispers over the stove." % [sim.link(k), sim.link(d)], true)


func _add_rumour(o, key: String, data: Dictionary) -> void:
	if not rumours.has(o.id):
		rumours[o.id] = {}
	rumours[o.id][key] = data


func _believes_cook_poisoner(d) -> bool:
	var k = cook()
	if k == null or not rumours.has(d.id):
		return false
	for r in rumours[d.id].values():
		if r["type"] == "poison" and r["suspect"] == k.id:
			return true
	return false


## main.gd calls this from share_gossip, so kitchen rumours ride on every chat and meal.
func share_gossip(teller, listener) -> void:
	if teller == listener or not rumours.has(teller.id):
		return
	for key in rumours[teller.id].keys():
		if rumours.has(listener.id) and rumours[listener.id].has(key):
			continue
		var r: Dictionary = rumours[teller.id][key]
		if r["type"] == "favour":
			if r["who"] == listener.id or rng.randf() < 0.7:
				continue
			_add_rumour(listener, key, r)
			_jealousy(listener, sim.by_id[r["who"]], null, r["what"] + " (so they say)")
		elif r["type"] == "poison":
			if r["suspect"] == teller.id:
				continue
			_add_rumour(listener, key, r)
			var s = sim.by_id[r["suspect"]]
			var v = sim.by_id[r["victim"]]
			if listener == s:
				listener.mood = maxf(-1.0, listener.mood - 0.08)
				if s.role == "cook":
					_say(s, "accused")
				continue
			listener.add_affection(s, -0.1, "is said to have poisoned somebody")
			if float(listener.rel_to(v.id)["affection"]) > 0.3:
				listener.add_grudge(s, 0.15, "they say %s poisoned %s" % [s.given_name, v.given_name])
			sim.log_event("%s whispers to %s that %s poisoned %s." % [sim.link(teller), sim.link(listener), sim.link(s), sim.link(v)], false)


# ---------------------------------------------------------------- poisoning (systems-map.md §8, §13, §15)

func ruthlessness(d) -> float:
	return (1.0 - d.tv("kindness")) * 0.4 + (1.0 - d.tv("honesty")) * 0.3 + d.tv("temper") * 0.15 + d.tv("pride") * 0.15


## Grudges climb a ladder. Above theft and duels sits poison, for the cold-blooded.
func _consider_poisoners() -> void:
	for d in sim.cast:
		if schemes.has(d.id) or d.down or d.role == "prior" or ruthlessness(d) < RUTHLESS:
			continue
		var worst = null
		var g := POISON_GRUDGE
		for oid in d.rel.keys():
			if float(d.rel[oid]["grudge"]) >= g and oid != d.id:
				g = float(d.rel[oid]["grudge"])
				worst = sim.by_id[oid]
		if worst != null and rng.randf() < 0.35:
			start_poison_scheme(d, worst, "a grudge that won't heal")


## Public, so hidden-heart antagonists (a planted spy told to poison an Elder) can use it too.
func start_poison_scheme(d, target, reason: String) -> void:
	if schemes.has(d.id) or d == target:
		return
	schemes[d.id] = {"target": target.id, "stage": "fetch", "plot": -1}
	d.add_memory("Decided %s should taste something bitter." % target.short_name(), 0.95)
	d.say("(staring at %s's bowl)" % target.given_name)
	sim.log_event("%s decides to poison %s (%s). First, rat bane from the %s." % [sim.link(d), sim.link(target), reason, bane_source()["name"]], false)


## A watch-mode nudge (P): the coldest heart with the worst grudge starts a poison plot now.
func nudge_poison() -> void:
	var best = null
	var best_target = null
	var best_score := -INF
	for d in sim.cast:
		if schemes.has(d.id) or d.down:
			continue
		for o in sim.cast:
			if o == d:
				continue
			var s: float = ruthlessness(d) + float(d.rel_to(o.id)["grudge"]) + rng.randf() * 0.2
			if s > best_score:
				best_score = s
				best = d
				best_target = o
	if best == null:
		return
	var r: Dictionary = best.rel_to(best_target.id)
	Why.shift(best, best_target, "grudge", maxf(float(r["grudge"]), POISON_GRUDGE), "the grievance festered until poison came to mind")
	start_poison_scheme(best, best_target, "a nudge from the heavens")


func bane_source() -> Dictionary:
	if sim.carried_poison_rules and sim.outdoors.has_hall():
		return {"spot": sim.outdoors.brew_spot, "tile": sim.outdoors.cabinet, "room": "medicine_hall", "name": "Medicine Hall"}
	return {"spot": BANE_SPOT, "tile": BANE_JAR, "room": "woodshed", "name": "woodshed"}


func carries_bane(d) -> bool:
	return sim.gear.holding(d, "rat_bane") or sim.gear.count_sleeve(d, "rat_bane") > 0


func _can_carry_bane(d) -> bool:
	return sim.gear.hand_of(d) == null or sim.gear.sleeve_space(d)


func take_bane(d) -> bool:
	var source := bane_source()
	if rat_bane <= 0 or d.tile != source["spot"] or d.is_down() or d.fight != null or not _can_carry_bane(d):
		return false
	if sim.gear.receive(d, sim.gear.make("rat_bane")) == "":
		return false
	rat_bane -= 1
	sim.gear._changed()
	d.add_memory("Took a dose of rat bane from the " + str(source["name"]) + ".", 0.8)
	sim.log_event("%s takes a dose of rat bane from the %s." % [sim.link(d), source["name"]], false)
	return true


func _bane_source_quiet(d) -> bool:
	if rat_bane <= 0 or (sim.carried_poison_rules and not _can_carry_bane(d)):
		return false
	var room: String = bane_source()["room"]
	for o in sim.cast:
		if o != d and not o.asleep and map.room_at(o.tile) == room and o.activity != "nap":
			return false
	return true


## A bold antagonist may risk one person in the side kitchen. The dining room isn't counted.
func _kitchen_window(d) -> bool:
	var m: float = sim.minute_of_day()
	if m >= 1250.0 or m < 300.0:
		return false
	var ev: Dictionary = sim.current_event()
	if not ev.is_empty() and ev["kind"] == "meal":
		return false
	var present := 0
	var room := "kitchen" if map.rooms.has("kitchen") else "refectory"
	for o in sim.cast:
		if o != d and not o.asleep and not o.gone and not o.dead and not o.down and map.room_at(o.tile) == room:
			present += 1
	return present == 0 or (present == 1 and d.tv("courage") > 0.65)


func _took_bane(d) -> void:
	if not schemes.has(d.id) or rat_bane <= 0:
		return
	if sim.carried_poison_rules:
		if not take_bane(d):
			return
	else:
		rat_bane -= 1
		d.add_memory("Took a twist of rat bane from the woodshed.", 0.8)
		sim.log_event("%s pockets a twist of rat bane from the woodshed jar." % sim.link(d), false)
	schemes[d.id]["stage"] = "carry"
	var plot := _create_poison_plot(d, int(schemes[d.id]["target"]))
	schemes[d.id]["plot"] = plot
	_witness_check(d, plot, 4, 0.25, "taking something from the rat bane jar")


func _create_poison_plot(d, target_id: int) -> int:
	var plot := _next_plot
	_next_plot += 1
	plots[plot] = {"schemer": d.id, "target": target_id, "witnesses": {}, "day": sim.day()}
	return plot


func _tainted(d) -> void:
	if not schemes.has(d.id):
		return
	var s: Dictionary = schemes[d.id]
	var target = sim.by_id[s["target"]]
	if d.tile != SHELF_SPOT or not _kitchen_window(d) or target.gone or target.dead or tainted.has(target.id):
		return
	if sim.carried_poison_rules and not sim.gear.consume_carried(d, "rat_bane"):
		return
	if int(s["plot"]) < 0:
		s["plot"] = _create_poison_plot(d, target.id)
	s["stage"] = "waiting"
	_mark_bowl(d, target, int(s["plot"]))
	# A cunning poisoner gets ahead of the story and points at the kitchen.
	if tainted.has(target.id) and d.role != "cook" and d.tv("honesty") < 0.3 and cook() != null:
		_add_rumour(d, "poison:%d" % s["plot"], {"type": "poison", "suspect": cook().id, "victim": target.id, "plot": s["plot"]})


func _mark_bowl(d, target, plot: int) -> void:
	tainted[target.id] = {"by": d.id, "dose": rng.randf_range(0.75, 1.1), "plot": plot}
	d.add_memory("Rubbed rat bane into %s's bowl." % target.short_name(), 0.95)
	sim.log_event("%s rubs rat bane into %s's bowl on the kitchen shelf." % [sim.link(d), sim.link(target)], false)
	_witness_check(d, plot, 7, 0.45, "rubbing something into %s's bowl" % target.given_name, "poisoning")


func _witness_check(d, plot: int, radius: int, base: float, what: String, offence: String = "") -> void:
	for o in sim.cast:
		if o == d or o.asleep or o.down or o.gone or o.dead:
			continue
		var dist: int = absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y)
		if dist > radius or not map.in_view(o.tile, d.tile):
			continue
		var notice: float = base + 0.35 * o.tv("curiosity") - 0.03 * dist
		var watched_bowls: bool = offence == "poisoning" and _cooking_here(o)
		if watched_bowls:
			notice += 0.2 + 0.2 * cook_skill(o)
		if not sim.roll(d, 1.0 - notice):
			var strength := 1.0 if dist <= 3 else 0.5
			plots[plot]["witnesses"][o.id] = strength
			o.add_memory("Saw %s %s." % [d.short_name(), what], 0.6 + 0.2 * strength)
			sim.log_event("%s sees %s %s." % [sim.link(o), sim.link(d), what], false)
			if watched_bowls:
				tainted[plots[plot]["target"]]["flagged_by"] = o.id
				o.say("Leave that bowl here. I'll set another out.")
			if offence != "" and sim.get("word") != null and sim.word.can_see(o, d):
				sim.word.witness(o, d, offence, what, sim.by_id.get(plots[plot]["target"]))


func _check_bowls(c, meal_key: String) -> Array:
	var held: Array = []
	var batch: Dictionary = preparation.get(meal_key, {})
	var deliberate: bool = batch.get("cook", -1) == c.id and batch.get("inspection_requested", false)
	for id in tainted.keys():
		var bowl: Dictionary = tainted[id]
		if bowl["by"] == c.id:
			continue
		var witnessed: bool = bowl.get("flagged_by", -1) == c.id
		var attention: float = 0.12 + 0.38 * cook_skill(c) + 0.30 * c.tv("diligence")
		# A deliberate inspection always catches a disturbed bowl. A routine check can miss it.
		if not witnessed and not deliberate and rng.randf() >= attention:
			continue
		tainted.erase(id)
		var plot: Dictionary = plots.get(bowl["plot"], {})
		plot["intercepted"] = true
		var schemer_id: int = bowl["by"]
		if schemes.get(schemer_id, {}).get("plot", -1) == bowl["plot"]:
			schemes.erase(schemer_id)
		held.append(id)
		var recipient = sim.by_id[id]
		c.add_memory("Set aside %s's disturbed bowl before serving." % recipient.short_name(), 0.8)
		sim.log_event("%s sets aside %s's bowl and brings a fresh one from the pot." % [sim.link(c), sim.link(recipient)], true)
		if not witnessed:
			sim.log_event("The bowl had been disturbed. %s can't say who touched it." % sim.link(c), false)
	return held


func _poisoned(d, t: Dictionary) -> void:
	d.take_hit("poison", float(t["dose"]))
	d.mood = maxf(-1.0, d.mood - 0.5)
	d.add_memory("Collapsed after eating. Poison!", 1.0)
	var poisoner = sim.by_id[t["by"]]
	if schemes.has(poisoner.id):
		schemes.erase(poisoner.id)
		var r: Dictionary = poisoner.rel_to(d.id)
		Why.shift(poisoner, d, "grudge", maxf(0.0, float(r["grudge"]) - 0.5), "I have had my revenge")
		poisoner.add_memory("Watched %s fall. It is done." % d.short_name(), 0.9)
	if d.down:
		sim.log_event("[color=#ff9090]%s clutches their stomach and collapses at the table![/color]" % sim.link(d), true)
	else:
		sim.log_event("[color=#ff9090]%s doubles over, retching. Something in their bowl was wrong.[/color]" % sim.link(d), true)
	if not meal.is_empty():
		meal["sick"].append(d.id)
	_open_incident({"kind": "poison", "victims": [d.id], "plot": t["plot"], "meal": meal.get("key", ""), "dish": meal.get("dish", "food")})


func _open_incident(inc: Dictionary) -> void:
	# Several sick at one meal are one incident.
	for other in incidents:
		if other["meal"] == inc["meal"] and inc["meal"] != "":
			for v in inc["victims"]:
				if not other["victims"].has(v):
					other["victims"].append(v)
			if inc["kind"] == "poison":
				other["kind"] = "poison"
				other["plot"] = inc["plot"]
			return
	inc["at"] = sim.total_minutes + 25.0
	incidents.append(inc)
	var k = cook()
	if k != null and not inc["victims"].has(k.id):
		sim.log_event("Every head in the Refectory turns slowly toward %s." % sim.link(k), true)
		suspected_cook += 0.3


## The Prior asks questions. The cook is always asked first.
func _investigate(inc: Dictionary) -> void:
	var k = cook()
	var judge = null
	for d in sim.cast:
		if d.role == "prior" and not d.down:
			judge = d
	if judge == null:
		judge = sim.by_id[inc["victims"][0]]
	var victims: Array = []
	for v in inc["victims"]:
		victims.append(sim.by_id[v])
	var vnames: Array = victims.map(func(v): return v.short_name())
	sim.log_event("%s gathers everyone in the Refectory to ask who made %s sick." % [sim.link(judge), " and ".join(PackedStringArray(vnames))], true)

	var scores := {}
	if k != null and not inc["victims"].has(k.id):
		scores[k.id] = 0.5 + (0.3 if inc["kind"] == "spoiled" else 0.0) - 0.3 * float(judge.rel_to(k.id)["affection"]) + suspected_cook * 0.2
		sim.log_event("%s questions %s first. %s" % [sim.link(judge), sim.link(k), "\"Me? I feed you every day!\""], true)
		_say(k, "accused")
		k.face -= 0.1
		k.mood = maxf(-1.0, k.mood - 0.2)
		# Everyone the cook ever slipped extra dumplings to speaks up.
		var vouchers: Array = []
		for o in sim.cast:
			if o != k and int(favours.get(o.id, 0)) > 0 and float(o.rel_to(k.id)["affection"]) > 0.1 and o.tv("honesty") > 0.25:
				vouchers.append(o)
		for o in vouchers:
			scores[k.id] = float(scores[k.id]) - 0.12
		if not vouchers.is_empty():
			_say(vouchers[0], "vouch")
			var names: Array = vouchers.map(func(o): return o.short_name())
			sim.log_event("%s %s up for the cook. (%s eaten the cook's extra dumplings.)" % [" and ".join(PackedStringArray(names)), "speaks" if names.size() == 1 else "speak", "They have" if names.size() > 1 else "Has"], true)

	var plot: Dictionary = plots.get(inc["plot"], {})
	if inc["kind"] == "poison" and not plot.is_empty():
		# Compare the supply jar with its last count.
		if rat_bane < rat_bane_checked:
			sim.log_event("Someone checks the %s: the rat bane jar is lighter than it should be. This was no spoiled tofu." % bane_source()["name"], true)
			rat_bane_checked = rat_bane
		var schemer = sim.by_id[plot["schemer"]]
		for wid in plot["witnesses"].keys():
			var w = sim.by_id[wid]
			if w == schemer:
				continue
			var fear: float = maxf(0.0, schemer.fighting - w.fighting) * 0.5
			var speak: float = 0.3 + 0.5 * w.tv("honesty") + 0.3 * float(w.rel_to(inc["victims"][0]).get("affection", 0.0)) - fear - 0.3 * float(w.rel_to(schemer.id)["affection"])
			if sim.roll(w, speak):
				scores[schemer.id] = float(scores.get(schemer.id, 0.0)) + float(plot["witnesses"][wid])
				sim.log_event("%s steps forward: \"I saw %s by the bowls.\"" % [sim.link(w), sim.link(schemer)], true)
			else:
				sim.log_event("%s saw %s at the bowls, and says nothing." % [sim.link(w), sim.link(schemer)], false)
	elif inc["kind"] == "spoiled":
		var off := spoiled_amount()
		if off > 0.0 or inc["dish"].find("tofu") >= 0 or inc["dish"].find("greens") >= 0:
			sim.log_event("%s sniffs the stores. Some of it has turned. \"Not poison. Carelessness.\"" % sim.link(judge), true)
			if k != null:
				k.face -= 0.15
				var rr: Dictionary = judge.rel_to(k.id)
				Why.shift(judge, k, "respect", float(rr["respect"]) - 0.1, "was looked into over the poisoning")
				k.add_memory("Scolded before everyone for spoiled food.", 0.7)
				suspected_cook = maxf(0.0, suspected_cook - 0.2)
			return

	var accused = null
	var best := 0.45
	for id in scores.keys():
		if float(scores[id]) > best:
			best = float(scores[id])
			accused = sim.by_id[id]
	if accused == null:
		sim.log_event("Nobody is named. The case is left open, and people eat warily.", true)
		if k != null and not inc["victims"].has(k.id):
			for d in sim.cast:
				if d != k and rng.randf() < 0.5:
					_add_rumour(d, "poison:%d" % inc.get("plot", -1), {"type": "poison", "suspect": k.id, "victim": inc["victims"][0], "plot": inc.get("plot", -1)})
		return
	var truth: bool = not plot.is_empty() and accused.id == plot["schemer"]
	accused.face -= 0.4
	accused.mood = maxf(-1.0, accused.mood - 0.4)
	for v in victims:
		if v != accused:
			v.add_grudge(accused, 0.5, "poisoned my food")
	if accused.role == "cook":
		suspected_cook += 0.4
		sim.log_event("%s names %s: \"The pot is yours. The fault is yours.\" The cook is barred from the stove's spice jar and watched at every meal." % [sim.link(judge), sim.link(accused)], true)
		if not truth:
			accused.add_grudge(judge, 0.2, "blamed me for poison")
		if not truth and not plot.is_empty():
			sim.log_event("%s, who really did it, keeps very still." % sim.link(sim.by_id[plot["schemer"]]), false)
	else:
		sim.log_event("%s names %s as the poisoner. %s is sent to kneel in the Reflection Cave, and nobody sits beside them." % [sim.link(judge), sim.link(accused), accused.given_name], true)
		accused.add_memory("Exposed as a poisoner before the whole temple.", 1.0)
		if k != null:
			suspected_cook = maxf(0.0, suspected_cook - 0.4)
			k.mood = minf(1.0, k.mood + 0.2)
	for d in sim.cast:
		if d != accused:
			_add_rumour(d, "poison:%d" % inc.get("plot", -1), {"type": "poison", "suspect": accused.id, "victim": inc["victims"][0], "plot": inc.get("plot", -1)})


# ---------------------------------------------------------------- notice board

func _post_notice() -> void:
	sim.notices = sim.notices.filter(func(n): return n["kind"] != "kitchen")
	var t := "FROM THE KITCHEN.\n"
	for chore in ["water", "wood", "lamps"]:
		if rota.has(chore):
			var who = sim.by_id[rota[chore]]
			t += "  %s: %s\n" % [{"water": "Carry water to the vat", "wood": "Chop and haul firewood", "lamps": "Fill the lamps at dusk"}[chore], who.short_name()]
	t += "Stores: %s.\n" % _stores_summary()
	t += "Outside it is %d degrees. " % int(round(outdoor_temperature()))
	t += "Do not touch the rat bane in the %s. Is for rats. Only rats." % bane_source()["name"]
	var k = cook()
	sim.notices.append({"kind": "kitchen", "title": "Kitchen rota", "by": k.full_title() if k != null else "the kitchen", "text": t})
	sim.notices_version += 1


# ---------------------------------------------------------------- inspect

func describe_person(d) -> String:
	var s := ""
	if float(d.wounds.get("poison", 0.0)) > 0.05:
		s += "[color=#b0e080]Sick to the stomach[/color]\n"
	if d.role == "cook":
		s += "[b]Cooking:[/b] %s" % _skill_word(cook_skill(d))
		if suspected_cook > 0.3:
			s += "  [color=#ff9090](the temple suspects them)[/color]"
		s += "\n"
	if favours.has(d.id):
		s += "[b]Extra portions from the cook:[/b] %d\n" % int(favours[d.id])
	for key in ["water", "wood", "lamps"]:
		if rota.get(key, -1) == d.id:
			s += "[b]Kitchen duty:[/b] %s%s\n" % [key, " (done)" if supply_done.get(key, false) else ""]
	if sim.all_seeing:
		if schemes.has(d.id):
			var sc: Dictionary = schemes[d.id]
			s += "[color=#ff8080][b]Scheme:[/b] poison %s (%s)[/color]\n" % [sim.by_id[sc["target"]].short_name(), sc["stage"]]
		if tainted.has(d.id):
			s += "[color=#ff8080]Their bowl is poisoned.[/color]\n"
		s += "[b]Ruthlessness:[/b] %.2f\n" % ruthlessness(d)
	if s == "":
		return ""
	return "\n[b]Kitchen[/b]\n" + s


func describe_tile(t: Vector2i) -> String:
	if map.room_at(t) not in ["refectory", "kitchen", "woodshed"]:
		return ""
	var s := "\n[b]Kitchen and supplies[/b]\n"
	s += "Cuisine: %s style. " % cuisine.get("name", "plain")
	if food_is_out():
		s += "On the tables now: [b]%s[/b] (%s).\n" % [meal["dish"], meal["grade"]]
	elif meal.has("ready_at"):
		s += "Ready in the kitchen: [b]%s[/b]. Waiting to be served.\n" % meal["dish"]
	else:
		s += "No meal is out right now.\n"
	if sim.temple_resilience_enabled:
		if meal.has("tables"):
			s += "Tables served: %d of %d.\n" % [meal["plated"].size(), meal["tables"].size()]
		if hot_bowls() and ration_location_safe():
			s += "%d bowls of %s remain at the kitchen shelf.\n" % [meal.shelf_bowls,meal.dish]
		elif not _active_ration_meal().is_empty() and ration_location_safe() and _ration_ingredient() != "":
			s += "Emergency rations are available at the serving shelf.\n"
	for batch in preparation.values():
		var c = sim.by_id.get(batch["cook"])
		if _cooking_here(c):
			s += "%s: %s (%d/%d minutes).\n" % [c.short_name(), c.goal_text, int(batch["minutes"]), int(PREP_MINUTES + STOVE_MINUTES)]
	s += "Stores: %s\n" % _stores_summary()
	var off := spoiled_amount()
	if off > 0.0:
		s += "[color=#c0a060]Some of it smells off (%.0f meals' worth).[/color]\n" % off
	s += "Storeroom %d°C, outside %d°C%s\n" % [int(round(storeroom_temperature())), int(round(outdoor_temperature())),
		", cellar %d°C" % int(round(cellar_temperature())) if has_cellar else ""]
	s += "Water vat: %d of %d buckets   Firewood by stove: %d   Split in woodshed: %d\n" % [int(water), int(VAT_MAX), int(firewood), int(split_wood)]
	s += "Lamp oil: %.1f jars' worth\n" % lamp_oil
	if sim.all_seeing:
		s += "Rat bane doses in the %s jar: %d\n" % [bane_source()["name"], rat_bane]
		for b in stores:
			s += "  %s x%.1f, fresh %d%%\n" % [INGREDIENTS[b["key"]]["name"], b["qty"], int(float(b["fresh"]) * 100.0)]
	return s


## Bowls on the refectory tables while a meal is being eaten, and the dish name over the room.
## The splitting stump, the log pile and the basket of split wood (the hatchet lives in the tool chest).
func _draw_wood_yard(T: int) -> void:
	var font := ThemeDB.fallback_font
	var lp: Vector2 = Vector2(LOG_SPOT * T) + Vector2(T * 0.5, T * 0.75)
	for i in 3:
		draw_rect(Rect2(lp + Vector2(-12 + i * 2, -4 - i * 5), Vector2(22, 5)), Color(0.45, 0.30, 0.16))
		draw_circle(lp + Vector2(-12 + i * 2, -1.5 - i * 5), 2.5, Color(0.72, 0.58, 0.38))
	var st: Vector2 = Vector2(CHOP_SPOT * T) + Vector2(T * 0.5, T * 0.85)
	draw_rect(Rect2(st + Vector2(-8, -6), Vector2(16, 8)), Color(0.40, 0.27, 0.14))
	draw_circle(st + Vector2(0, -6), 8, Color(0.70, 0.56, 0.36))
	var bk: Vector2 = Vector2(BASKET_SPOT * T) + Vector2(T * 0.5, T * 0.8)
	draw_rect(Rect2(bk + Vector2(-9, -8), Vector2(18, 10)), Color(0.62, 0.48, 0.26))
	var fill: int = clampi(int(split_wood), 0, 6)
	for i in fill:
		draw_rect(Rect2(bk + Vector2(-8 + i * 3, -12), Vector2(2, 5)), Color(0.78, 0.62, 0.40))
	draw_string(font, st + Vector2(-26, 14), "Splitting stump", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 0.92, 0.75, 0.7))


func _draw_meal(T: int) -> void:
	if not food_is_out() or map == null:
		return
	var q: float = meal["quality"]
	var col := Color(0.85, 0.72, 0.45) if q > 0.45 else Color(0.55, 0.5, 0.42)
	if q > 0.7:
		col = Color(0.95, 0.8, 0.4)
	for s in sim.map.seats:
		var tbl := _table_tile(s)
		if not meal["plated"].has(table_group(tbl)):
			continue
		var c := Vector2(tbl * T) + Vector2(16, 16)
		var seat_here: bool = sim.seat_occ.has(s)
		var off := Vector2(0, -5 if tbl.y > s.y else 5)
		draw_circle(c + off, 6, Color(0.92, 0.9, 0.84))
		if seat_here:
			draw_circle(c + off, 4, col)
	var font := ThemeDB.fallback_font
	var rr: Rect2i = map.rooms["refectory"]["rect"]
	draw_string(font, Vector2(rr.position.x * T + 6, rr.position.y * T + 14), "%s: %s" % [meal["ev"].capitalize(), meal["dish"]],
		HORIZONTAL_ALIGNMENT_LEFT, 12 * T, 13, Color(1, 0.95, 0.75))


func _draw_tray_at(at: Vector2) -> void:
	draw_rect(Rect2(at - Vector2(8, 3), Vector2(16, 6)), Color(0.47, 0.26, 0.13))
	for x in [-4.0, 3.0]:
		draw_circle(at + Vector2(x, -1.5), 2.5, Color(0.93, 0.84, 0.64))


func _draw_service_trays() -> void:
	if tray_available():
		_draw_tray_at(map.tile_center(SHELF[0]))
	for id in meal.get("trays", {}):
		var d = sim.by_id.get(id)
		if d != null and d.visible:
			_draw_tray_at(d.position + Vector2(0, -9))


static func _skill_word(v: float) -> String:
	if v > 0.75:
		return "a master of the wok"
	if v > 0.5:
		return "a good cook"
	if v > 0.3:
		return "competent"
	return "dangerous with a ladle"


func _say(d, kind: String, subs: Dictionary = {}) -> void:
	var arr: Array = KBARKS.get(kind, [])
	if arr.is_empty():
		return
	var line: String = arr[rng.randi_range(0, arr.size() - 1)]
	for k in subs.keys():
		line = line.replace("{" + k + "}", str(subs[k]))
	d.say(line)


# ---------------------------------------------------------------- drawing (placeholder art)

func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var T: int = TempleMap.TILE
	_draw_meal(T)
	_draw_service_trays()
	_draw_wood_yard(T)
	# Storage jars.
	for i in JARS.size():
		var p: Vector2 = Vector2(JARS[i] * T)
		if not VectoraithTiles.draw_prop(self, "jar", p):
			draw_circle(p + Vector2(10, 18), 9, Color(0.55, 0.36, 0.22))
			draw_circle(p + Vector2(23, 20), 7, Color(0.62, 0.48, 0.30))
		if spoiled_amount() > 0.0 and i == 0:
			draw_circle(p + Vector2(16, 6), 3, Color(0.55, 0.7, 0.3, 0.7))
	# Bowl shelf.
	for t in SHELF:
		var p: Vector2 = Vector2(t * T)
		if not VectoraithTiles.draw_prop(self, "bench_half", p, Color(0.80, 0.69, 0.57)):
			draw_rect(Rect2(p + Vector2(0, 6), Vector2(32, 20)), Color(0.42, 0.26, 0.14))
		for j in 3:
			draw_circle(p + Vector2(6 + j * 10, 14), 4, Color(0.9, 0.88, 0.82))
	if sim.all_seeing and not tainted.is_empty():
		draw_circle(Vector2(SHELF[0] * T) + Vector2(16, 14), 7, Color(0.4, 1.0, 0.4, 0.6))
	# Water vat with its level.
	var vp := Vector2(VAT * T)
	if VectoraithTiles.draw_prop(self, "barrel", vp):
		# the barrel's water line: a blue sliver that sinks as the vat empties
		draw_rect(Rect2(vp + Vector2(9, 8), Vector2(14, 3.0 + 5.0 * clampf(water / VAT_MAX, 0.0, 1.0))), Color(0.25, 0.5, 0.75, 0.9))
	else:
		draw_circle(vp + Vector2(16, 16), 13, Color(0.35, 0.30, 0.26))
		draw_circle(vp + Vector2(16, 16), 10.0 * clampf(water / VAT_MAX, 0.05, 1.0), Color(0.25, 0.45, 0.65))
	# Firewood bin.
	var bp := Vector2(BIN * T)
	if firewood > 0.5 and VectoraithTiles.draw_prop(self, "logs", bp):
		pass
	elif not VectoraithTiles.draw_prop(self, "branches", bp):
		draw_rect(Rect2(bp + Vector2(2, 4), Vector2(28, 26)), Color(0.30, 0.22, 0.14))
	# Woodshed jars.
	if not VectoraithTiles.draw_prop(self, "jar", Vector2(OIL_JAR * T), Color(1.0, 0.9, 0.5)):
		draw_circle(Vector2(OIL_JAR * T) + Vector2(16, 16), 10, Color(0.62, 0.52, 0.20))
	var bane_in_woodshed: bool = not sim.carried_poison_rules or not sim.outdoors.has_hall()
	var jar_tint := Color(0.55, 0.62, 0.5) if bane_in_woodshed else Color(0.82, 0.74, 0.63)
	if not VectoraithTiles.draw_prop(self, "jar", Vector2(BANE_JAR * T), jar_tint):
		draw_circle(Vector2(BANE_JAR * T) + Vector2(16, 18), 8, Color(0.30, 0.33, 0.28))
		if bane_in_woodshed:
			draw_line(Vector2(BANE_JAR * T) + Vector2(12, 14), Vector2(BANE_JAR * T) + Vector2(20, 22), Color(0.9, 0.9, 0.85), 1.5)
			draw_line(Vector2(BANE_JAR * T) + Vector2(20, 14), Vector2(BANE_JAR * T) + Vector2(12, 22), Color(0.9, 0.9, 0.85), 1.5)
	# Stove smoke while cooking.
	if stove_heat > 0.0:
		var sp := Vector2(map.COOK_SPOT * T) + Vector2(32, 16)
		draw_circle(sp, 6.0 + 4.0 * stove_heat, Color(0.8, 0.8, 0.8, 0.25 * stove_heat))
	# Lamps.
	for l in lamps:
		var c: Vector2 = Vector2(l["tile"] * T) + Vector2(16, 16)
		if lamp_lit(l):
			draw_circle(c, 40, Color(1.0, 0.75, 0.3, 0.12))
		if not VectoraithTiles.draw(self, "lantern", Vector2(l["tile"] * T), Color.WHITE if lamp_lit(l) else Color(0.45, 0.4, 0.4)):
			draw_rect(Rect2(c + Vector2(-4, -12), Vector2(8, 10)), Color(0.85, 0.25, 0.15) if lamp_lit(l) else Color(0.35, 0.2, 0.15))
