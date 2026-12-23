extends RefCounted
## What this temple's Sacred Focus looks like, worked out from its god, its origin story and its
## history. Data only: temple_foci.gd and focus_details.gd build it, and the Focus's lore page
## lists the same marks under "What you can see", so everything on the altar can be explained.
##
## make(temple, focus, annals) -> {kind, seed, variant, accent, wealth, animal, plant, number,
##   domains, temperament, disasters, founder, rival, marks: Array of sentences}
## Stable for a temple and never touches the simulation's random stream.

const TempleLore = preload("res://scripts/worldgen/temple_lore.gd")
const WorldGen = preload("res://scripts/worldgen/world_gen.gd")

const ACCENTS := {
	"red": Color(0.75, 0.10, 0.08), "gold": Color(0.92, 0.68, 0.14), "black": Color(0.09, 0.08, 0.10), "white": Color(0.90, 0.89, 0.84),
	"blue-green": Color(0.08, 0.52, 0.55), "jade": Color(0.20, 0.62, 0.40), "vermilion": Color(0.90, 0.27, 0.08), "indigo": Color(0.17, 0.18, 0.55),
	"ochre": Color(0.75, 0.48, 0.14), "silver": Color(0.68, 0.72, 0.78), "violet": Color(0.48, 0.20, 0.62), "grey": Color(0.45, 0.45, 0.47),
}

## Ids in the order of WorldGen.DISASTERS and WorldGen.FOUNDERS.
const DISASTER_IDS := ["fire", "flood", "winter", "bandits", "plague", "quake"]
const FOUNDER_IDS := ["swordswoman", "astrologer", "bandit", "monk", "brothers", "widow", "fox"]

const DISASTER_MARKS := {
	"fire": "Scorch marks climb the platform and the floor around it, left by the fire that took the east wing.",
	"flood": "A brown tide line runs round everything near the floor, from the flood that filled the lower courtyard.",
	"winter": "The old wooden rail is down to sawn stumps: it went into the stove in the winter the monks burned the doors.",
	"bandits": "An arrow is still stuck beside it, from the bandit raid. Nobody has been willing to pull it out.",
	"plague": "Nine small memorial tablets stand beside it, one for each monk left after the plague year.",
	"quake": "A crack from the earthquake runs across the floor to the platform, stapled with iron cramps.",
}

const FOUNDER_MARKS := {
	"swordswoman": "A worn one-handed sword leans beside it: the founder's, who had only the one arm to use it with.",
	"astrologer": "A small brass armillary sphere sits at its side, the disgraced court astrologer's only luggage.",
	"bandit": "A notched broadsword lies point-down in a block beside it, where the reformed bandit chief gave up the trade.",
	"monk": "A ringed staff and an empty bowl wait beside it for the wandering monk who never gave his name.",
	"brothers": "The two sides do not match: each of the two founding brothers insisted on doing his own half.",
	"widow": "A widow's house lantern still hangs beside it. She sold the house; she kept the lantern.",
	"fox": "A very small fox statue watches it from the side. The cook insists this was the founder.",
}

const TEMPERAMENT_MARKS := {
	"merciful": "Its light is soft and warm, as befits a merciful god.",
	"wrathful": "A red light throbs about it. The god is wrathful, and the monks do not lean on anything.",
	"capricious": "It has been set slightly askew, and every time the monks straighten it, it is askew again.",
	"aloof": "A rope on low posts keeps worshippers at a distance, as the aloof god prefers.",
	"playful": "Paper pinwheels spin beside it for a playful god, with or without any wind.",
	"jealous": "Iron chains are stretched across its sides: the god is jealous and shares nothing.",
	"sorrowful": "A basin catches a slow drip that comes from nowhere. The god is sorrowful.",
	"stern": "Two black tablets of precepts stand upright either side, for a stern god.",
}


## The shape of the centrepiece itself: each trait is picked per temple, and the phrase says what
## it looks like. Option 0 is the plain form. temple_foci.gd builds by the same indexes.
const FocusKit = preload("res://scripts/worldgen/focus_kit.gd")

const SHAPES := {
	"buddha": {
		"gesture": ["its hands rest in its lap in meditation", "one hand reaches down to touch the earth", "its right hand is raised, palm out: do not be afraid", "its palms are pressed together", "it holds a begging bowl"],
		"build": ["it sits upright and even", "it is slender and very tall", "it is round-bellied and broad", "it is as broad-shouldered as a wrestler"],
		"halo": ["a ring of sun rays stands behind it", "a halo of leaping flames stands behind it", "a halo of lotus petals stands behind it", "three plain rings stand behind it", "a tall pointed aureole stands behind it"],
		"head": ["its hair is in a topknot", "it wears a five-leaf crown", "it wears a travelling hood", "its head is shaved smooth"],
		"seat": ["it sits on a lotus throne", "it sits on a stepped lion throne", "it sits on a flat slab of rock"],
	},
	"sword": {
		"blade": ["the blade is straight and double-edged", "it is a broad, heavy greatsword", "it is a curved single-edged sabre", "the blade ripples like a flame", "the blade splits into two points"],
		"guard": ["a long straight crossguard", "a round disc guard", "a crescent guard with upturned horns", "no guard at all"],
		"rock": ["one broad crag holds it", "the crag beneath is split down the middle", "it stands in a stack of flat slabs", "a tall thin spire of rock holds it"],
		"bind": ["two chains hold it down", "four chains hold it down", "old silk cords are wound about it", "nothing binds it"],
		"lean": ["it stands dead upright", "it leans to the left", "it leans to the right"],
	},
	"lamp": {
		"bowl": ["the bowl is ringed with lotus petals", "the bowl is a wide shallow dish", "the bowl is a square bronze cauldron", "the bowl is tall as a wine cup"],
		"stem": ["on a turned stem", "with a dragon coiled up its stem", "on three bent legs", "on a plain square pillar"],
		"tier": ["a single great flame", "a second small bowl burning above the first", "a ring of small lamps hanging over it"],
		"side": ["two standing lamps beside it", "four standing lamps beside it", "no other lamp near it, by custom"],
	},
	"pearl": {
		"pearl": ["the pearl is pale green as river ice", "the pearl is rose-coloured", "the pearl is as dark as a well", "the pearl is golden", "the pearl is moon blue"],
		"size": ["as large as a head", "small enough to cup in two hands", "wider than a cart hub"],
		"company": ["it hangs alone", "lesser pearls circle it", "two hoops of light turn about it", "a swarm of tiny pearls circles it"],
		"dragon": ["the dragon is jade", "the dragon is white marble", "the dragon is black iron", "the dragon is gilded", "the dragon is red lacquer"],
		"coil": ["coiled about its seat", "coiled tight, many times over", "lying in one loose coil"],
		"neck": ["its head resting to the left", "its head resting to the right", "its head reared high over the pearl"],
	},
	"bell": {
		"shape": ["a flared bell", "a tall narrow bell", "a squat bell as wide as it is high", "a bell with a scalloped lotus lip", "a round-shouldered drum of a bell"],
		"metal": ["green with age", "of bright bronze", "of black iron", "gilded"],
		"frame": ["under a red roofed frame", "on a plain timber A-frame", "beneath a stone arch", "slung from a beam with a dragon's head at each end"],
		"face": ["rows of bosses on its shoulder", "bands of raised script round it", "one great lotus cast on its face", "its skin completely plain"],
	},
	"tree": {
		"trunk": ["a single twisting trunk", "twin trunks wound round each other", "three trunks from one root", "a hollow old trunk with a dark heart", "a trunk bent far over and propped on a crutch"],
		"crown": ["a round full crown", "a wide flat crown", "a tall narrow crown", "foliage gathered in three separate clouds"],
		"hung": ["hung with prayer ribbons", "hung with ribbons and small bronze bells", "hung with wooden wish tablets", "hung with little paper lanterns"],
	},
	"star": {
		"rock": ["one rounded lump", "a long splinter standing on end", "three pieces that never quite touch", "a flat disc like a millstone", "a rough ring with a hole through it"],
		"light": ["its cracks burn blue", "its cracks burn gold", "its cracks burn green", "its cracks burn blood red", "its cracks burn white"],
		"shards": ["a few shards circling it", "great shards circling it", "a swarm of small shards circling it", "nothing circling it at all"],
	},
	"body": {
		"robe": ["in saffron robes", "in a patchwork robe of many scraps", "in plain grey robes", "in deep red robes", "in black robes edged with gold"],
		"head": ["bare-headed", "wearing a tall abbot's hat", "wearing a meditation hood", "wearing a lotus crown"],
		"beard": ["with a long white beard", "clean-shaven", "with a beard down to the lap", "with white eyebrows hanging past the chin"],
		"hands": ["hands folded", "a staff across the knees", "a fly whisk over one arm", "a string of prayer beads in the hands"],
		"niche": ["beneath a curtained canopy", "inside a lacquered shrine cabinet", "in a rough stone alcove"],
	},
	"bones": {
		"ribs": ["a ring of ribs arches over it", "huge heavy ribs arch over it", "many fine ribs arch over it", "its ribs curl in around it like fingers"],
		"skull": ["the skull is deep and heavy", "the skull is long and narrow", "the skull is very broad", "the skull is high-domed"],
		"eyes": ["an ember in each socket", "one socket still lit", "a third socket in its brow", "both sockets dark"],
		"mark": ["otherwise unmarked", "an old sword still lodged in the skull", "red prayers painted on the brow", "gold wire bound round the brow"],
	},
	"spring": {
		"basin": ["a round stone basin", "a square carved trough", "a basin shaped like a lotus", "two basins, one spilling into the other"],
		"spout": ["fed from a bronze spout", "fed from a stone dragon's mouth", "fed along a split bamboo pipe", "fed by twin falls from two clefts", "welling up from the middle"],
		"water": ["the water clear blue", "the water jade green", "the water milky white", "the water warm amber"],
		"crag": ["a mossy crag behind", "a tall cliff of rock behind", "a low garden of boulders behind"],
	},
	"mirror": {
		"shape": ["a round mirror", "a many-cornered mirror", "a mirror with a flower-petal edge", "a tall oval mirror"],
		"stand": ["cradled by curved wooden arms", "hung between two red posts", "carried on a stone tortoise", "held up by two dragons"],
		"metal": ["in a bronze frame", "in a gilt frame", "in a black iron frame", "in a jade frame"],
		"face": ["its face clear", "a crack running across its face", "its face rippling like water"],
	},
}

## Traits that only exist when the dragon does (the pearl's sleeping-dragon story).
const DRAGON_TRAITS := ["dragon", "coil", "neck"]


static func make(temple: Dictionary, focus: Dictionary, annals: Array = []) -> Dictionary:
	var kind := str(focus.get("id", "buddha"))
	var d := {"kind": kind, "variant": TempleLore.origin_index(temple, focus), "accent": ACCENTS["red"], "wealth": 0.5,
		"animal": "", "plant": "", "number": 0, "domains": [], "temperament": "merciful", "disasters": [], "founder": "",
		"rival": "", "shape": {}, "kit": {}, "marks": []}
	if temple.is_empty():
		d["seed"] = hash(kind)
		return d
	var god: Dictionary = temple["god"]
	var sacred: Dictionary = god["sacred"]
	var history: Array = temple.get("history", [])
	d["seed"] = hash("%s|%s|%s|%.3f" % [god["name"], kind, "|".join(history), float(temple.get("wealth", 0.5))])
	d["wealth"] = float(temple.get("wealth", 0.5))
	d["accent"] = ACCENTS.get(sacred["colour"], ACCENTS["red"])
	d["animal"] = sacred["animal"]
	d["plant"] = sacred["plant"]
	d["number"] = int(sacred["number"])
	d["domains"] = god["domains"]
	d["temperament"] = god["temperament"]
	d["rival"] = str(temple.get("rival_god", ""))
	var told := " ".join(history)
	for i in WorldGen.FOUNDERS.size():
		if i < FOUNDER_IDS.size() and told.contains(WorldGen.FOUNDERS[i]):
			d["founder"] = FOUNDER_IDS[i]
	for i in WorldGen.DISASTERS.size():
		if i < DISASTER_IDS.size() and told.contains(WorldGen.DISASTERS[i]):
			d["disasters"].append(DISASTER_IDS[i])
	# Years of simulated history (New Game) leave their own damage on top of the founding tale.
	for e in annals:
		var text := str(e.get("text", ""))
		for pair in [["fire in the kitchens", "fire"], ["Spring floods", "flood"], ["hard winter", "winter"], ["Bandits", "bandits"], ["fever came up", "plague"], ["earthquake", "quake"]]:
			if text.contains(pair[0]) and not d["disasters"].has(pair[1]) and d["disasters"].size() < 3:
				d["disasters"].append(pair[1])

	var marks: Array = d["marks"]
	var wealth: float = d["wealth"]
	var own := shape_for(kind, int(d["seed"]), int(d["variant"]))
	d["shape"] = own["shape"]
	d["kit"] = FocusKit.make(kind, int(d["seed"]))
	var parts: Array = FocusKit.words(kind, d["kit"])
	if not parts.is_empty():
		marks.append("Put together from %s." % " and ".join(parts))
	if not own["words"].is_empty():
		marks.append("Its own shape: %s." % "; ".join(own["words"]))
	marks.append("Its silks and ribbons are %s, the god's sacred colour." % sacred["colour"])
	var made := "plain wood and fired clay, which is what the temple could afford" if wealth < 0.34 \
		else ("grey stone and bronze" if wealth < 0.67 else "gilded metal, paid for by better years than most temples see")
	marks.append("A pair of guardian %s, made of %s, stands either side. The %s is sacred to %s." % [plural(sacred["animal"]), made, sacred["animal"], god["name"]])
	marks.append("Vases of %s stand before the guardians." % sacred["plant"])
	marks.append("On the wall behind are %d bosses, the god's sacred number." % d["number"])
	marks.append("The air around it moves with %s, for the god of %s." % [element_words(god["domains"]), " and ".join(god["domains"])])
	marks.append(TEMPERAMENT_MARKS.get(d["temperament"], ""))
	if d["founder"] != "":
		marks.append(FOUNDER_MARKS[d["founder"]])
	for x in d["disasters"]:
		marks.append(DISASTER_MARKS[x])
	if d["rival"] != "":
		marks.append("Yellow paper wards are pasted to the guardians' plinths against the sect of %s." % d["rival"])
	return d


## One pick for every trait of this kind: {shape: {trait: index}, words: the visible ones}.
static func shape_for(kind: String, seed_value: int, variant: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 99
	var shape := {}
	var words: Array = []
	for key in SHAPES.get(kind, {}):
		var options: Array = SHAPES[kind][key]
		var i := rng.randi_range(0, options.size() - 1)
		if kind == "pearl" and variant != 1 and key in DRAGON_TRAITS:
			continue
		shape[key] = i
		words.append(options[i])
	return {"shape": shape, "words": words}


static func plural(animal: String) -> String:
	return {"fox": "foxes", "ox": "oxen", "deer": "deer", "carp": "carp", "dragonfly": "dragonflies", "tortoise": "tortoises"}.get(animal, animal + "s")


## Which drifting effect a domain brings: fire, rain, snow, wind, storm, stars, spirits, water, petals or smoke.
static func element(domain: String) -> String:
	for pair in [["fire", ["Fire", "Sun", "Smithing", "the Hearth", "Alchemy"]], ["rain", ["Rain", "Clouds"]], ["snow", ["Snow"]],
			["wind", ["Wind", "Travellers", "Music", "Mischief"]], ["storm", ["Thunder", "Earthquakes", "War", "Courage", "Swords", "Victory"]],
			["stars", ["Stars", "Moon", "Fate", "Luck", "Dreams", "Wisdom", "Scholarship"]],
			["spirits", ["Death", "Ghosts", "Ancestors", "Graves", "Judgment of the Dead", "Rebirth", "Secrets", "Caves", "Vengeance"]],
			["water", ["Rivers", "Sea", "Springs"]],
			["petals", ["Healing", "Fertility", "Harvest", "Forests", "Medicine", "Longevity", "Love", "Family", "Animals"]]]:
		if domain in pair[1]:
			return pair[0]
	return "smoke"


static func element_words(domains: Array) -> String:
	var words := {"fire": "rising sparks", "rain": "a fine falling rain", "snow": "falling snow", "wind": "circling leaves", "storm": "little cracks of lightning",
		"stars": "points of starlight", "spirits": "pale wandering wisps", "water": "floating beads of water", "petals": "drifting petals", "smoke": "curls of incense"}
	var out: Array = []
	for dom in domains:
		var w: String = words[element(dom)]
		if not out.has(w):
			out.append(w)
	return " and ".join(out.slice(0, 2))
