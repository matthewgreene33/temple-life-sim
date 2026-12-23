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


static func make(temple: Dictionary, focus: Dictionary, annals: Array = []) -> Dictionary:
	var kind := str(focus.get("id", "buddha"))
	var d := {"kind": kind, "variant": TempleLore.origin_index(temple, focus), "accent": ACCENTS["red"], "wealth": 0.5,
		"animal": "", "plant": "", "number": 0, "domains": [], "temperament": "merciful", "disasters": [], "founder": "",
		"rival": "", "marks": []}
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
