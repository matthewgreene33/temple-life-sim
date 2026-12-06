extends RefCounted
## World generation front door (pantheon.md §7 pipeline).
##
##   var world := WorldGen.get_world(world_seed)      # pantheon + clans, same for every Season
##   var temple := WorldGen.generate_temple(world, rng) # this Season's god, site, layout, focus...
##   map = TempleMap.new(temple["layout"])             # an empty layout means the hand-made map
##
## Worlds are cached by seed. main.gd seeds the world from the Season seed, so every Season is
## its own world with its own gods and families; nothing carries over between Seasons.

const Pantheon = preload("res://scripts/worldgen/pantheon.gd")
const Clans = preload("res://scripts/worldgen/clans.gd")
const TempleLayout = preload("res://scripts/worldgen/temple_layout.gd")

static var _world_cache := {}

## Sacred Focus kinds (systems-map.md §22 table). "blessing" must be one main.gd understands:
## fortune, combat, mood, health, energy.
const FOCUS_KINDS := {
	"buddha": {"name": "the Great Statue of %s", "hall": "Hall of %s", "short": "Statue", "blessing": "fortune", "blessing_text": "extra Fortune"},
	"sword": {"name": "the Sword Sealed in the Mountain", "hall": "Hall of the Sealed Sword", "short": "Sealed Sword", "blessing": "combat", "blessing_text": "Fortune counts double in a fight, and training goes faster"},
	"lamp": {"name": "the Ever-Burning Lamp of %s", "hall": "Hall of the Undying Flame", "short": "Lamp", "blessing": "mood", "blessing_text": "a lighter heart for the day"},
	"pearl": {"name": "the Sleeping Dragon Pearl", "hall": "Hall of the Dragon Pearl", "short": "Dragon Pearl", "blessing": "health", "blessing_text": "wounds heal"},
	"bell": {"name": "the Bell That Rang Itself", "hall": "Hall of the Bell", "short": "Bell", "blessing": "energy", "blessing_text": "a burst of energy"},
	"tree": {"name": "the Thousand-Year %s Tree", "hall": "Hall of the Old Tree", "short": "Old Tree", "blessing": "health", "blessing_text": "wounds heal and gardens grow"},
	"star": {"name": "the Fallen Star", "hall": "Hall of the Fallen Star", "short": "Fallen Star", "blessing": "fortune", "blessing_text": "flashes of insight and extra Fortune"},
	"body": {"name": "the Preserved Body of the Founder", "hall": "Hall of the Founder", "short": "Founder", "blessing": "fortune", "blessing_text": "the Founder's wise advice (extra Fortune)"},
	"bones": {"name": "the Bones of the Sleeping %s", "hall": "Hall of the Great Bones", "short": "Great Bones", "blessing": "combat", "blessing_text": "fierce courage in a fight"},
	"spring": {"name": "the Spring That Never Freezes", "hall": "Hall of the Warm Spring", "short": "Spring", "blessing": "health", "blessing_text": "wounds heal and the cold is kept out"},
	"mirror": {"name": "the Bronze Mirror of %s", "hall": "Hall of the Mirror", "short": "Mirror", "blessing": "mood", "blessing_text": "a clear and steady heart"},
}

const FOUNDERS := ["a one-armed swordswoman", "a disgraced court astrologer", "a reformed bandit chief", "a wandering monk who never gave his name",
	"two brothers who stopped speaking to each other halfway through the building", "a widow who sold her house to buy the land", "a fox spirit, according to the cook"]
const DISASTERS := ["a fire that took the east wing", "a flood that filled the lower courtyard with mud", "a winter so hard the monks burned the doors",
	"a bandit raid that stole the old bell", "a plague year when only nine monks were left", "an earthquake that cracked the main hall's beam"]


static func get_world(world_seed: int) -> Dictionary:
	if _world_cache.has(world_seed):
		return _world_cache[world_seed]
	var pantheon := Pantheon.generate(world_seed)
	var world := {"seed": world_seed, "pantheon": pantheon, "clans": Clans.generate(world_seed, pantheon)}
	_world_cache[world_seed] = world
	return world


## This Season's temple: god, weights, site, layout, Sacred Focus, precepts, calendar,
## starting Favour, a short history, and trait tendencies for the people who join.
static func generate_temple(world: Dictionary, rng: RandomNumberGenerator, god_id: int = -1, size_scale: float = 1.0, require_medicine_hall := true) -> Dictionary:
	var pantheon: Array = world["pantheon"]
	var god: Dictionary
	if god_id >= 0 and god_id < pantheon.size():
		god = pantheon[god_id]
	else:
		# Great and Lesser gods have more temples than local spirits.
		var tw := {}
		for g in pantheon:
			if g.get("hearth_spirit", false):
				continue
			tw[g["id"]] = {"Great God": 3.0, "Lesser God": 2.0, "Deified Mortal": 1.5, "Local Spirit": 0.6}.get(g["rank"], 1.0)
		god = pantheon[int(Pantheon.pick_weighted(rng, tw, 0))]
	var weights := Pantheon.temple_weights(god)
	var wealth := clampf(rng.randf() * 0.8 + (0.2 if god["rank"] == "Great God" else 0.0), 0.0, 1.0)
	var lopts := {"weights": weights, "wealth": wealth, "god": god, "require_medicine_hall": require_medicine_hall}
	if size_scale != 1.0:
		lopts["size_scale"] = size_scale
	var GS = load("res://scripts/game_setup.gd")
	if GS.active:
		for sw in GS.swords:
			if str(sw.get("place", "")) == "hall":
				lopts["sword_hall"] = true
	var layout := TempleLayout.generate(rng, lopts)
	if layout.is_empty() and size_scale != 1.0:
		lopts.erase("size_scale")   # a cramped plot that would not fit: build an ordinary temple instead
		layout = TempleLayout.generate(rng, lopts)
	var focus := make_focus(rng, god, weights)
	if not layout.is_empty():
		layout["rooms"]["buddha_hall"]["name"] = focus["hall"]
		layout["feng_shui"] = TempleLayout.analyse_feng_shui(layout)
	var rival := {}
	for r in god["relations"]:
		if r["kind"] == "rival" or r["kind"] == "old enemy":
			rival = pantheon[int(r["god"])]
			break
	var t := {
		"god": god,
		"weights": weights,
		"wealth": wealth,
		"condition": _condition_text(wealth),
		"layout": layout,
		"focus": focus,
		"precepts": god["taboos"].map(func(x): return x["precept"]),
		"festivals": god["holy_days"].duplicate(true),
		"favour": snappedf(0.45 + 0.2 * wealth + rng.randf_range(-0.1, 0.1), 0.01),
		"trait_bias": weights["trait"],
		"event_bias": weights["event"],
		"rival_god": rival.get("name", ""),
		"hearth_spirit": _hearth_spirit_name(pantheon),
	}
	t["history"] = _history(rng, t)
	return t


static func make_focus(rng: RandomNumberGenerator, god: Dictionary, weights: Dictionary) -> Dictionary:
	var kind: String = Pantheon.pick_weighted(rng, weights["focus"], "buddha")
	if not FOCUS_KINDS.has(kind):
		kind = "buddha"
	var def: Dictionary = FOCUS_KINDS[kind]
	var name: String = def["name"]
	var hall: String = def["hall"]
	if "%s" in name:
		match kind:
			"tree":
				name = name % god["sacred"]["plant"].capitalize()
			"bones":
				name = name % god["sacred"]["animal"].capitalize()
			_:
				name = name % god["name"]
	if "%s" in hall:
		hall = hall % god["name"]
	return {"id": kind, "name": name, "hall": hall, "short": def["short"], "blessing": def["blessing"],
		"blessing_text": def["blessing_text"], "god_id": god["id"], "god_name": god["name"]}


## Opening lines for the event feed.
static func intro_lines(t: Dictionary) -> Array:
	var god: Dictionary = t["god"]
	var lines: Array = []
	lines.append("This temple belongs to [b]%s, %s[/b] (%s of %s). The god is %s." % [god["name"], god["title"], god["rank"], " and ".join(god["domains"]), god["temperament"]])
	if not t["layout"].is_empty():
		lines.append("It stands on %s, %s. Water comes from %s." % [t["layout"]["site_name"], t["condition"], t["layout"]["water_source"]])
		var fs: Dictionary = t["layout"]["feng_shui"]
		if not fs["notes"].is_empty():
			lines.append("Feng shui: " + " ".join(fs["notes"].slice(0, 2)))
	for h in t["history"]:
		lines.append(h)
	if not t["precepts"].is_empty():
		lines.append("Precept of the god: \"%s\"" % t["precepts"][0])
	return lines


static func _condition_text(wealth: float) -> String:
	if wealth > 0.75:
		return "rich and well kept"
	if wealth > 0.5:
		return "comfortable, if a little worn"
	if wealth > 0.3:
		return "poor, with leaking roofs"
	return "poor, leaky and half staffed"


static func _history(rng: RandomNumberGenerator, t: Dictionary) -> Array:
	var out: Array = []
	var god: Dictionary = t["god"]
	out.append("The temple was founded by %s, who heard %s speak from %s." % [FOUNDERS[rng.randi_range(0, FOUNDERS.size() - 1)], god["name"], t["focus"]["name"]])
	out.append("Old monks still talk about %s." % DISASTERS[rng.randi_range(0, DISASTERS.size() - 1)])
	if t["rival_god"] != "":
		out.append("The sect of %s, down the valley, has hated this temple for generations." % t["rival_god"])
	return out


static func _hearth_spirit_name(pantheon: Array) -> String:
	for g in pantheon:
		if g.get("hearth_spirit", false):
			return g["name"]
	return ""
