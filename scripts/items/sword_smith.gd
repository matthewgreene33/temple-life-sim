extends RefCounted
## Everyday swords, made the way the beasts and legendary blades are: parts stacked from tables.
## A sword is a plain dictionary ("spec") that gear items, the sprite and the character maker share:
##
##   form     jian | dao | liuye | dadao | dagger          (the sprite has a blade shape for each)
##   metal    a METALS key (colour of the blade, and what a legendary blade is made of)
##   guard    disc | wing | cloud | ring,  guard_metal brass | iron | bronze,  wrap (grip cord)
##   tassel   short | long | bead,  silk (tassel colour)
##   lacquer  scabbard colour (LACQUERS key),  fittings (the scabbard's metal bands)
##   grade    practice | plain | fine | masterwork | legendary
##   name, smith, desc, glow ("" or a html colour for blades with a power in them)
##
##   SwordSmith.forge(rng, opts)        a random everyday sword (opts may force any key above)
##   SwordSmith.for_blade(blade, rng)   the look of a legendary blade (scripts/items/blade.gd)
##   SwordSmith.carries_sword(d, rng)   does this person start the Season with a sword on their back
##   SwordSmith.draw_sheathed(...)      the sword in its scabbard, drawn in code over/under the sprite

const SwordArt = preload("res://scripts/items/sword_art.gd")

const FORMS := {
	"jian": {"name": "jian", "long": "straight double-edged jian", "power": 1.0, "speed": 1.0, "length": 16.0},
	"dao": {"name": "saber", "long": "single-edged dao saber", "power": 1.1, "speed": 0.95, "length": 15.0},
	"liuye": {"name": "willow-leaf saber", "long": "curved willow-leaf saber", "power": 1.0, "speed": 1.1, "length": 15.0},
	"dadao": {"name": "great saber", "long": "heavy two-handed great saber", "power": 1.3, "speed": 0.75, "length": 19.0},
	"dagger": {"name": "short sword", "long": "short sword hardly longer than a dagger", "power": 0.75, "speed": 1.35, "length": 10.0},
}
## palette: the sprite palette row (assets/generated/palettes, "blade/<palette>"); tint: drawn colour;
## blade: the legendary blade material (blade.gd MATERIALS) this metal becomes, "" if it cannot.
const METALS := {
	"iron": {"name": "iron", "palette": "steel", "tint": Color(0.62, 0.64, 0.68), "blade": "black_iron", "everyday": true},
	"steel": {"name": "steel", "palette": "steel", "tint": Color(0.78, 0.80, 0.84), "blade": "star_iron", "everyday": true},
	"bright_steel": {"name": "bright steel", "palette": "bright_steel", "tint": Color(0.90, 0.92, 0.96), "blade": "meteoric_silver", "everyday": true},
	"dark_iron": {"name": "dark iron", "palette": "dark_iron", "tint": Color(0.40, 0.42, 0.46), "blade": "black_iron", "everyday": true},
	"black_iron": {"name": "black iron", "palette": "black_iron", "tint": Color(0.24, 0.25, 0.30), "blade": "black_iron", "everyday": true},
	"bronze": {"name": "bronze", "palette": "bronze", "tint": Color(0.80, 0.58, 0.30), "blade": "bronze", "everyday": true},
	"star_iron": {"name": "star iron", "palette": "bright_steel", "tint": Color(0.75, 0.80, 1.0), "blade": "star_iron", "everyday": false},
	"meteoric_silver": {"name": "meteoric silver", "palette": "bright_steel", "tint": Color(0.92, 0.92, 0.98), "blade": "meteoric_silver", "everyday": false},
	"jade": {"name": "jade", "palette": "jade_blade", "tint": Color(0.45, 0.85, 0.62), "blade": "jade", "everyday": false},
	"crystal": {"name": "crystal", "palette": "bright_steel", "tint": Color(0.85, 0.95, 1.0), "blade": "crystal", "everyday": false},
	"beast_bone": {"name": "beast bone", "palette": "steel", "tint": Color(0.93, 0.88, 0.76), "blade": "beast_bone", "everyday": false},
	"beast_horn": {"name": "beast horn", "palette": "dark_iron", "tint": Color(0.50, 0.40, 0.30), "blade": "beast_horn", "everyday": false},
}
## Seven blade styles. len/w: base length and width in drawing units (scaled by the sword's own
## length and width); form: the sprite-sheet blade shape it is closest to.
const STYLES := {
	"jian": {"name": "jian", "long": "straight double-edged jian", "len": 15.0, "w": 1.3, "form": "jian"},
	"dao": {"name": "saber", "long": "single-edged dao saber, broadening to the tip", "len": 14.0, "w": 1.6, "form": "dao"},
	"liuye": {"name": "willow-leaf saber", "long": "curved willow-leaf saber", "len": 14.5, "w": 1.3, "form": "liuye"},
	"dadao": {"name": "great saber", "long": "heavy great saber with a square-cut tip", "len": 16.5, "w": 2.3, "form": "dadao"},
	"needle": {"name": "needle sword", "long": "needle-thin piercing sword", "len": 15.5, "w": 0.75, "form": "jian"},
	"flame": {"name": "flame sword", "long": "wavy flame-edged sword", "len": 14.5, "w": 1.5, "form": "liuye"},
	"hook": {"name": "hook sword", "long": "sword with a hooked tip", "len": 14.0, "w": 1.2, "form": "jian"},
	"oxtail": {"name": "oxtail saber", "long": "oxtail saber, its belly swelling wide near the tip", "len": 14.0, "w": 1.5, "form": "dao"},
	"zhanmadao": {"name": "horse-cutter", "long": "long straight horse-cutting zhanmadao with an angled tip", "len": 18.0, "w": 1.35, "form": "dadao"},
	"butterfly": {"name": "butterfly sword", "long": "butterfly sword", "len": 9.0, "w": 1.9, "form": "dao"},
}
const FORM_STYLE := {"jian": "jian", "dao": "dao", "liuye": "liuye", "dadao": "dadao", "dagger": "jian"}
## Seven guards (where blade meets grip) and seven grips (with their pommels).
const GUARDS := {"bar": "straight crossbar guard", "disc": "disc guard", "wing": "upswept winged guard", "crescent": "crescent guard",
	"cloud": "cloud-shaped guard", "beast": "beast-mouth guard", "lotus": "lotus-petal guard"}
const GRIPS := {"cord": "cord-wrapped grip", "rayskin": "ray-skin grip", "wood": "banded wooden grip", "silk": "silk-wound grip",
	"bone": "ridged bone grip", "ring": "grip ending in a ring pommel", "dragon": "dragon-scaled grip"}
const JEWELS := {"jade": Color(0.30, 0.80, 0.55), "ruby": Color(0.85, 0.12, 0.20), "sapphire": Color(0.20, 0.35, 0.90),
	"pearl": Color(0.95, 0.93, 0.88), "amber": Color(0.95, 0.62, 0.15), "onyx": Color(0.10, 0.08, 0.12), "amethyst": Color(0.60, 0.30, 0.80)}
const GUARD_METALS := {"brass": Color(0.82, 0.66, 0.28), "iron": Color(0.45, 0.46, 0.5), "bronze": Color(0.70, 0.48, 0.24),
	"silver": Color(0.85, 0.86, 0.90), "gold": Color(0.95, 0.78, 0.25), "black_iron": Color(0.20, 0.20, 0.24)}
const WRAPS := {"red_cord": Color(0.70, 0.16, 0.12), "black_cord": Color(0.12, 0.10, 0.10), "white_cord": Color(0.88, 0.86, 0.80),
	"blue_cord": Color(0.20, 0.30, 0.62), "leather": Color(0.42, 0.26, 0.14)}
const TASSELS := ["short", "long", "bead"]
const SILKS := {"black": Color(0.12, 0.12, 0.14), "blue": Color(0.22, 0.36, 0.75), "gold": Color(0.92, 0.75, 0.25),
	"jade": Color(0.30, 0.72, 0.50), "purple": Color(0.50, 0.28, 0.65), "red": Color(0.80, 0.15, 0.15), "white": Color(0.92, 0.92, 0.90)}
## Scabbards (鞘): wood under lacquer, or ray-skin, or plain leather.
const LACQUERS := {
	"black": {"name": "black-lacquered", "col": Color(0.10, 0.08, 0.08)},
	"cinnabar": {"name": "cinnabar-red lacquered", "col": Color(0.62, 0.14, 0.10)},
	"brown": {"name": "plain wooden", "col": Color(0.36, 0.22, 0.12)},
	"green": {"name": "green ray-skin", "col": Color(0.30, 0.42, 0.34)},
	"white": {"name": "white ray-skin", "col": Color(0.82, 0.80, 0.72)},
	"leather": {"name": "leather", "col": Color(0.30, 0.18, 0.10)},
	"gold": {"name": "gold-lacquered", "col": Color(0.70, 0.52, 0.16)},
}
const GRADES := {
	"practice": {"name": "practice", "quality": 0.6, "value": 2.0},
	"plain": {"name": "plain", "quality": 0.85, "value": 6.0},
	"fine": {"name": "fine", "quality": 1.0, "value": 20.0},
	"masterwork": {"name": "masterwork", "quality": 1.15, "value": 60.0},
	"legendary": {"name": "legendary", "quality": 1.25, "value": 200.0},
}

## Masterwork swords get a proper name: two halves, like the old named swords (poetic, not legendary).
const NAME_A := ["Autumn", "Cold", "Green", "Sleeping", "Falling", "Quiet", "Red", "White", "Drunken", "Lonely",
	"Ninth", "Plum", "Rain", "Iron", "Moon", "Willow", "Crane", "Frost", "Swallow", "Pine",
	"Spring", "Winter", "Black", "Jade", "Golden", "Silver", "Hidden", "Laughing", "Weeping", "Wandering",
	"Morning", "Evening", "Midnight", "First", "Last", "Northern", "Southern", "Distant", "Broken", "Patient",
	"Thousand-Year", "Seventh", "Floating", "Burning", "Singing", "Silent", "Bamboo", "Lotus", "Peach", "Tea"]
const NAME_B := ["Cicada", "Water", "Snake Tongue", "Dragon", "Lotus", "Rain", "Cloud", "Wind", "Crane", "Lamp",
	"Bell", "River", "Swallow", "Mountain", "Pearl", "Tiger", "Lantern", "Thunder", "Blossom", "Silk",
	"Moon", "Star", "Frost", "Fox", "Phoenix", "Pine", "Tide", "Ember", "Echo", "Mirror",
	"Brush", "Scroll", "Gate", "Bridge", "Well", "Boat", "Feather", "Tooth", "Claw", "Wave",
	"Petal", "Mist", "Shadow", "Flute", "Kite", "Arrow", "Lake", "Snow", "Smoke", "Root"]
## Masterwork name patterns ({A} {B} picked above; {C} a second noun).
const NAME_PATTERNS := ["{A} {B}", "{A} {B}", "{A} {B}", "{B} of the {A} {C}", "{A} {B} Cuts {C}", "{B} in the {C}",
	"{A} {B}, {A2} {C}", "Old {B}", "{B} and {C}", "The {A} One", "{B} Without {C}"]
const SMITH_SURNAMES := ["Ou", "Gan", "Mo", "Feng", "Tang", "Lu", "Shen", "Bai", "Hu", "Kong"]
const SMITH_PLACES := ["Dragon Spring", "Cold Well", "the river town", "Black Pass", "the capital", "Seven Pines", "Iron Hill"]


static func _pick(rng: RandomNumberGenerator, arr):
	var a: Array = arr if arr is Array else arr.keys()
	return a[rng.randi_range(0, a.size() - 1)]


static func everyday_metals() -> Array:
	return METALS.keys().filter(func(k): return bool(METALS[k]["everyday"]))


## A random everyday sword. opts may force any spec key ("grade", "form", "metal"...).
## Stock in the temple's racks and chests is mostly practice and plain; people bring better ones.
static func forge(rng: RandomNumberGenerator, opts: Dictionary = {}) -> Dictionary:
	var grade: String = str(opts.get("grade", ""))
	if grade == "":
		var r := rng.randf()
		grade = "practice" if r < 0.35 else ("plain" if r < 0.75 else ("fine" if r < 0.94 else "masterwork"))
	var metals: Array = everyday_metals()
	var metal_w: String = "iron" if grade == "practice" else _pick(rng, metals)
	var style: String = str(opts.get("style", ""))
	if not STYLES.has(style):
		style = FORM_STYLE.get(str(opts.get("form", "")), "")
	if style == "":
		style = str(_pick(rng, ["jian", "jian", "jian", "dao", "dao", "liuye", "liuye", "dadao", "needle", "flame", "hook", "oxtail", "zhanmadao", "butterfly"]))
	var jewel_p: float = {"practice": 0.0, "plain": 0.05, "fine": 0.25, "masterwork": 0.6, "legendary": 0.8}.get(grade, 0.1)
	var s := {
		"style": style,
		"form": STYLES[style]["form"],
		"length": snappedf(rng.randf_range(0.85, 1.2), 0.01),
		"width": snappedf(rng.randf_range(0.8, 1.3), 0.01),
		"grip": "wood" if grade == "practice" else str(_pick(rng, GRIPS)),
		"jewel": str(_pick(rng, JEWELS)) if rng.randf() < jewel_p else "",
		"metal": metal_w,
		"guard": str(_pick(rng, GUARDS)),
		"guard_metal": "iron" if grade == "practice" else str(_pick(rng, ["brass", "brass", "iron", "bronze", "bronze", "silver", "black_iron"] + (["gold"] if grade in ["masterwork", "legendary"] else []))),
		"wrap": "leather" if grade == "practice" else str(_pick(rng, WRAPS)),
		"tassel": str(_pick(rng, TASSELS)),
		"silk": str(_pick(rng, SILKS)),
		"lacquer": "brown" if grade == "practice" else str(_pick(rng, ["black", "black", "cinnabar", "brown", "green", "white", "leather"] + (["gold"] if grade == "masterwork" else []))),
		"fittings": str(_pick(rng, ["brass", "iron", "bronze", "silver"])),
		"grade": grade,
		"glow": "",
		"smith": "",
		"name": "",
	}
	for k in opts.keys():
		s[k] = opts[k]
	if grade == "practice":
		s["tassel"] = ""   # practice swords have no tassel
	if s["smith"] == "" and grade in ["fine", "masterwork"]:
		s["smith"] = "Master %s of %s" % [_pick(rng, SMITH_SURNAMES), _pick(rng, SMITH_PLACES)]
	if s["name"] == "":
		s["name"] = _name_for(rng, s)
	s["desc"] = describe(s)
	return s


static func _name_for(rng: RandomNumberGenerator, s: Dictionary) -> String:
	var form: String = STYLES.get(str(s.get("style", "")), FORMS.get(str(s.get("form", "jian")), FORMS["jian"]))["name"]
	match str(s["grade"]):
		"practice":
			return "iron practice " + ("sword" if form == "jian" else form)
		"plain":
			return "plain %s %s" % [METALS[s["metal"]]["name"], form]
		"fine":
			return "fine %s %s" % [METALS[s["metal"]]["name"], form]
	return str(_pick(rng, NAME_PATTERNS)).format({"A": _pick(rng, NAME_A), "B": _pick(rng, NAME_B),
		"C": _pick(rng, NAME_B), "A2": _pick(rng, NAME_A)})


## "a dark-iron willow-leaf saber with a cloud-shaped guard, red cord grip and a long blue tassel,
##  in a cinnabar-red lacquered scabbard"
static func describe(s: Dictionary) -> String:
	var gmet := str(s.get("guard_metal", "iron"))
	var st: Dictionary = STYLES.get(str(s.get("style", "")), FORMS.get(str(s.get("form", "jian")), FORMS["jian"]))
	var size := ""
	if float(s.get("length", 1.0)) > 1.12:
		size = "long "
	elif float(s.get("length", 1.0)) < 0.9:
		size = "short "
	if float(s.get("width", 1.0)) > 1.2:
		size += "broad "
	elif float(s.get("width", 1.0)) < 0.88:
		size += "slender "
	var grip: String = GRIPS.get(str(s.get("grip", "")), "grip")
	var t := "%s%s %s with %s %s %s and a %s %s" % [size, METALS.get(s["metal"], METALS["steel"])["name"], st["long"],
		"an" if gmet.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a", gmet.replace("_", " "), GUARDS.get(s["guard"], "guard"),
		str(s.get("wrap", "leather")).replace("_cord", "").replace("_", " "), grip]
	if str(s.get("jewel", "")) != "":
		t += ", set with %s" % s["jewel"]
	if str(s.get("tassel", "")) != "":
		t += " and a %s %s tassel" % [str(s["tassel"]) if s["tassel"] != "bead" else "beaded", str(s.get("silk", "red"))]
	t = ("an " if t.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a ") + t
	t += ", in a %s scabbard" % LACQUERS.get(s.get("lacquer", "brown"), LACQUERS["brown"])["name"]
	if str(s.get("glow", "")) != "":
		t += ". There is a faint light in the steel"
	return t


## How much a sword in hand helps in a fight (gear.sword_bonus).
static func fight_bonus(s: Dictionary) -> float:
	var q: float = float(GRADES.get(str(s.get("grade", "plain")), GRADES["plain"])["quality"])
	var f: Dictionary = FORMS.get(str(s.get("form", "jian")), FORMS["jian"])
	return 0.06 * q * (float(f["power"]) * 0.6 + float(f["speed"]) * 0.4)


## The look of a legendary blade (blade.gd): its form and material decide the shape and colour,
## its power the glow. Anything else (guard, tassel, scabbard) is rolled once and kept on the blade.
const BLADE_FORM_SPRITE := {"jian": "jian", "dao": "dao", "twin": "liuye", "great": "dadao", "needle": "jian",
	"fan": "dagger", "cane": "jian", "whip": "liuye"}
const BLADE_MATERIAL_METAL := {"star_iron": "star_iron", "black_iron": "black_iron", "jade": "jade", "bronze": "bronze",
	"crystal": "crystal", "beast_bone": "beast_bone", "beast_horn": "beast_horn", "meteoric_silver": "meteoric_silver"}


## A legendary blade's look follows its story: its form and material decide the shape and colour,
## its powers the jewel and glow, a sealed beast or a slain one the guard, an old master the grip.
const BLADE_FORM_STYLE := {"jian": "jian", "dao": "oxtail", "twin": "butterfly", "great": "zhanmadao", "needle": "needle",
	"fan": "hook", "cane": "jian", "whip": "flame"}
const ASPECT_JEWEL := {"frost": "sapphire", "thunder": "amber", "burning": "ruby", "thirsting": "ruby", "singing": "jade",
	"weeping": "pearl", "shadow": "onyx", "mirror": "pearl", "gentle": "jade"}
const ASPECT_LOOK := {"frost": {"silk": "white", "lacquer": "white"}, "burning": {"style": "flame", "silk": "red", "lacquer": "cinnabar"},
	"thirsting": {"silk": "red", "lacquer": "black", "wrap": "red_cord"}, "thunder": {"silk": "gold", "guard": "wing"},
	"shadow": {"silk": "black", "lacquer": "black", "guard_metal": "black_iron"}, "weeping": {"silk": "blue", "guard": "lotus"},
	"singing": {"silk": "jade", "guard": "cloud"}, "mirror": {"guard_metal": "silver", "guard": "disc"}, "gentle": {"silk": "white", "guard": "lotus"}}


static func for_blade(b, rng: RandomNumberGenerator) -> Dictionary:
	var s := forge(rng, {"grade": "legendary", "style": BLADE_FORM_STYLE.get(b.form, "jian")})
	s["metal"] = BLADE_MATERIAL_METAL.get(b.material, "steel")
	# Its powers: the strongest first, so it wins.
	var asp: Array = b.aspects.duplicate()
	asp.reverse()
	for a in asp:
		for k in ASPECT_LOOK.get(a, {}).keys():
			if k == "style" and b.form in ["great", "needle"]:
				continue
			s[k] = ASPECT_LOOK[a][k]
		s["jewel"] = ASPECT_JEWEL.get(a, s["jewel"])
	if b.form == "great":
		s["width"] = maxf(float(s["width"]), 1.1)
		s["length"] = maxf(float(s["length"]), 1.1)
	# Its history.
	var slew := false
	var stolen := false
	var duels := 0
	for e in b.lineage:
		match str(e.get("kind", "")):
			"slew":
				slew = true
			"stolen":
				stolen = true
			"duel":
				duels += 1
	var sp: Dictionary = b.get("spirit") if b.get("spirit") is Dictionary else {}
	if b.source_beast != "" or slew or str(sp.get("kind", "")) == "beast":
		s["guard"] = "beast"                       # a beast's mouth swallows the blade
	if b.material in ["beast_bone", "beast_horn"]:
		s["grip"] = "bone"
	elif str(sp.get("kind", "")) == "master" or b.lineage.size() >= 5:
		s["grip"] = "silk" if duels == 0 else "cord"   # worn smooth by old hands
	if stolen:
		s["fittings"] = "gold"                     # temple-made, and it shows
	if duels >= 2:
		s["dragon_count"] = duels
		s["grip"] = "dragon"
	if b.curse != "":
		s["jewel"] = "onyx"
		s["silk"] = "black"
	s["glow"] = b.glow.to_html(false) if b.primary_aspect() != "" else ""
	s["name"] = b.blade_name
	if not s.has("silk") or rng.randf() < 0.2:
		s["silk"] = str(_pick(rng, ["gold", "red", "white", "black", "jade"]))
	s["form"] = STYLES[s["style"]]["form"]
	s["desc"] = describe(s)
	return s


## Not everyone carries a sword: rare for ordinary disciples, likelier for Elders and the Prior,
## and for people whose backstory is epic or who already fight well.
const EPIC := ["famous", "alone, in winter", "dragon", "ghost", "flooded", "swordswoman", "hero", "general", "champion", "bandit", "army", "war", "magistrate", "capital"]


static func sword_chance(d) -> float:
	var c := 0.05
	if d.role == "prior" or int(d.rank_level) >= 3:
		c = 0.8
	elif int(d.rank_level) == 2:
		c = 0.25
	var story := " ".join(PackedStringArray(d.backstory)).to_lower()
	for w in EPIC:
		if w in story:
			c += 0.35
			break
	if float(d.fighting) > 0.6:
		c += 0.15
	return minf(c, 0.95)


## Seeded per person and Season, so the sprite and the gear agree without sharing state.
static func person_rng(d) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d.id) * 7_368_787 + int(d.sim.season_seed) * 31 + 11
	return rng


static func carries_sword(d) -> bool:
	if d.blade != null:
		return true
	var custom = d.get("custom")
	if custom is Dictionary and not custom.is_empty():
		var sw = custom.get("sword", {})
		return sw is Dictionary and str(sw.get("kind", "none")) != "none"
	return person_rng(d).randf() < sword_chance(d)


## The sword this person starts with: their legendary blade's look, the one they made in the
## character maker, or a sword that fits their rank.
static func starting_spec(d) -> Dictionary:
	var rng := person_rng(d)
	rng.randf()
	if d.blade != null:
		var lk = d.blade.get("look", null)
		if lk is Dictionary and not lk.is_empty():
			return lk
		var it = d.blade.get("item", null)
		if it != null and it.blade != null:
			var s := for_blade(it.blade, rng)
			d.blade["look"] = s
			return s
		return forge(rng, {"grade": "legendary", "name": str(d.blade.get("name", "a legendary blade"))})
	var custom = d.get("custom")
	if custom is Dictionary and custom.get("sword", {}) is Dictionary and not custom.get("sword", {}).is_empty():
		var cs: Dictionary = custom["sword"].get("spec", {})
		if not cs.is_empty():
			return cs.duplicate()
	var grade := "plain"
	var r := rng.randf()
	if d.role == "prior" or int(d.rank_level) >= 3:
		grade = "masterwork" if r < 0.35 else "fine"
	elif int(d.rank_level) == 2:
		grade = "fine" if r < 0.5 else "plain"
	return forge(rng, {"grade": grade})


# ---------------------------------------------------------------- drawing

static func blade_tint(s: Dictionary) -> Color:
	return METALS.get(str(s.get("metal", "steel")), METALS["steel"])["tint"]


static func glow_of(s: Dictionary) -> Color:
	var g: String = str(s.get("glow", ""))
	return Color.html(g) if g != "" else Color(0, 0, 0, 0)


## The sword in its scabbard, slung from `mouth` (where the hilt comes out, over a shoulder) to `tip`.
## Drawn by sword_art.gd: the shaped scabbard, then the hilt (guard, grip, pommel, jewel, tassel).
static func draw_sheathed(ci: CanvasItem, s: Dictionary, mouth: Vector2, tip: Vector2, t: float, with_sword := true, fixed_px := 0.0) -> void:
	SwordArt.draw_sheathed(ci, s, mouth, tip, t, with_sword, fixed_px)


## A drawn sword held at `at` (the guard), pointing along angle. size: pixels per drawing unit.
static func draw_bare(ci: CanvasItem, s: Dictionary, at: Vector2, angle: float, t := 0.0, size := 0.75) -> void:
	SwordArt.draw_sword(ci, s, at, angle, size, t)
