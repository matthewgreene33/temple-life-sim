extends RefCounted
## Procedural legendary blades, built exactly the way Great Beasts are (beast.gd, docs/legendary-blades.md):
## one base form + 0-3 stacked extras (parts) + one material + 1-3 aspects, at a rank, then a
## generated lineage, an origin, a broken-translated name and a kind name ("Nine-Ringed Shadow
## Thirsting Saber"), hidden banes and sometimes a false legend. Great blades get a will (§26b),
## some get a spirit, some a curse. Every layer changes the look AND what the blade can do.
##
##   BladeForge.generate(rng, season, opts)               a random legendary blade (an Item)
##   BladeForge.forge_from_beast(rng, beast, traits, ...) late-Season forging from a slain beast: its
##                                                        parts, element and aspects become the blade's
##   BladeForge.combat_dict(rng)                          drop-in for the slice's combat.gd make_blade

const Item = preload("res://scripts/items/item.gd")
const Blade = preload("res://scripts/items/blade.gd")
const SwordSpirit = preload("res://scripts/items/sword_spirit.gd")
const SwordSmith = preload("res://scripts/items/sword_smith.gd")
const SD = preload("res://scripts/items/sword_data.gd")
const BladeShapes = preload("res://scripts/items/blade_shapes.gd")

## What a blade forged from a beast inherits (§26c). Old trait words, beast aspects and elements
## become blade aspects; the beast's parts become the blade's parts; its body picks the form.
const BEAST_TRAIT_ASPECT := {
	"darkness": "shadow", "vampire": "thirsting", "frost": "frost", "flame": "burning",
	"eyes": "singing", "iron": "mirror", "horned": "",
	# beast_data.gd ASPECTS
	"bone": "bone", "burning": "burning", "plague": "venom", "ghost": "ghost", "jade": "jade_hunger",
	"mother": "myriad", "weeping": "weeping", "golden": "golden", "thousand_eye": "singing",
}
const BEAST_ELEMENT_ASPECT := {"fire": "burning", "water": "frost", "thunder": "thunder", "ink": "shadow",
	"mist": "ghost", "plague": "venom", "jade": "jade_hunger", "metal": "mirror"}
const BEAST_EXTRA_EXTRA := {"two_heads": "forked", "three_heads": "forked", "nine_heads": "forked",
	"one_eye": "eye_guard", "three_eyes": "eye_guard", "six_eyes": "eye_guard", "spine_eyes": "eye_guard",
	"tusks": "beast_mouth", "belly_mouth": "beast_mouth", "spines": "saw_back", "fox_tails": "nine_tassels",
	"mane": "nine_tassels", "whiskers": "nine_tassels", "hand_tail": "chain", "wings": "chain",
	"stone_plates": "iron_scabbard", "shell": "iron_scabbard", "scorpion_tail": "hooked", "antlers": "hooked"}
const BEAST_BASE_FORM := {"serpent": "whip", "cat": "liuye", "ox": "great", "bird": "needle", "ape": "dao",
	"toad": "dao", "centipede": "whip", "carp": "liuye", "dragon": "jian", "mantis": "twin"}
const ERAS := ["the Season of Ashes", "the Season of Long Rain", "the Year the River Ran Backward",
	"the Season of Three Abbots", "the Winter Without Bells", "the Season of the Red Moon",
	"the Plum Blossom Season", "the Season of Locusts", "the Season Nobody Speaks Of"]
const SECTS := ["the Seven Rivers Sect", "the Cold Pine Sect", "the Iron Lotus Temple", "the Drunken Crane School",
	"the Hall of Falling Stars", "the White Cloud Nunnery", "the Southern Fist Clan", "the Moon Well Sect"]
const TITLES := ["Ninth Abbot", "First Abbot", "Drunken Immortal", "Widow of Cold River", "Nameless Swordsman",
	"Blind Master Gao", "Laughing Nun", "Bandit King of Black Pass", "Sleeping Elder", "Little Sister Who Never Lost"]
const PEOPLE_SURNAMES := ["Zhao", "Qian", "Sun", "Li", "Zhou", "Wu", "Zheng", "Wang", "Feng", "Chen", "Xu", "Lin", "Bai", "Tang", "Gao"]
const PEOPLE_GIVEN := ["Wen", "Jun", "Mei", "Bao", "Ming", "Hua", "Lan", "Yun", "Tao", "Ning", "Fei", "Hao", "Rui", "Xin"]
const BEAST_ADJ := ["Darkness", "Vampire", "Frost", "Burning", "Six-Eyed", "Bone", "Weeping", "Nine-Headed", "Plague", "Ghost", "Horned"]
const BEAST_BASE := SD.BEAST_KINDS
## Broken-translated name templates. {A} aspect adj, {N} aspect noun, {M} material adj, {F} form,
## {T} title, {B} beast. Lines with {B} are only used for blades that slew a beast.
const NAME_TEMPLATES := [
	"{A} {N} {F} of the {T}",
	"{A} {N} {F}",
	"Little {A} Who Bite",
	"{M} {N} Who Never Sleep",
	"The {F} That Is Kill the {B}",
	"{N} of {B} Ending",
	"Old {M} {F} Remember Everything",
	"{A} {F} of {M} Sorrow",
	"Please Do Not Touch {A} {N}",
	"{NUM} {N} {F}",
	"{N} Over {PL}",
	"The {T}'s Last {N}",
	"{A} {AN} Tooth",
	"{N}-Drinker",
	"{PL} {N}",
	"Ten Thousand {N}s Return",
	"{A} {N}, {A2} {N2}",
	"Who Cuts the {N2}",
	"{AN} That Sleeps in {PL}",
	"{N} Without End",
	"{M} Widow",
	"Broken {N} Still Sharp",
	"{A} {AN} Cries at Night",
	"Sorry For The {N}",
	"{F} of the {NUM} {N}s",
	"Heaven-Splitting {N}",
	"{N} Under the {N2}",
	"The {B}'s Revenge",
	"Moon Abandons {PL}",
	"{AN} Swallows the {N}",
	"{A} {AN} {F}",
	"Last {N} of {PL}",
	"{N} Is Coming, Run",
	"{M} {AN} Who Waits",
	"The {N} Nobody Returns",
	"{A2} {F} of {PL}",
	"Eats {N}, Spits {N2}",
	"{T}'s {A} Apology",
	"{NUM} Steps to {N}",
	"{AN} {N} Cutter",
	"Do Not Wake {A} {AN}",
	"{N2} That Remembers {B}",
	"Grandmother {A} {N}",
	"{PL} Weeps {N}",
	"{X} {N} of {PL}",
	"The {X} One Who {V}",
	"Old {X} {F}",
	"{X} {AN} of the {T}",
]
## Verbs for names ("The Nine-Ringed One Who Never Sleeps").
const NAME_VERBS := ["Never Sleeps", "Counts Graves", "Laughs at Kings", "Waits", "Remembers", "Cuts Rain", "Eats Bells", "Says No"]
## More words for names, so that two blades with the same power rarely share a name.
const NAME_WORDS := {
	"frost": [["Frost", "Winter", "Snow", "White Breath", "Ice"], ["Winter", "Snow", "Hoarfrost", "Cold Moon", "Glacier"]],
	"thunder": [["Thunder", "Storm", "Lightning", "Roaring"], ["Storm", "Thunder", "Lightning", "Heaven's Drum", "Bolt"]],
	"burning": [["Burning", "Ember", "Scorching", "Red Fire", "Ash"], ["Ember", "Flame", "Furnace", "Cinder", "Phoenix"]],
	"thirsting": [["Thirsting", "Crimson", "Red", "Hungry", "Bleeding"], ["Crimson", "Blood", "Red Rain", "Thirst", "Leech"]],
	"singing": [["Singing", "Humming", "Chiming", "Whistling"], ["Song", "Bell", "Flute", "Echo", "Lute"]],
	"weeping": [["Weeping", "Grieving", "Mourning", "Sad"], ["Sorrow", "Tears", "Rain", "Funeral", "Widow's Veil"]],
	"shadow": [["Shadow", "Midnight", "Dark", "Hidden", "Ink"], ["Midnight", "Shadow", "Night", "Eclipse", "Ink"]],
	"mirror": [["Mirror", "Moon", "Bright", "Silver"], ["Moon", "Mirror", "Reflection", "Still Water", "Lake"]],
	"gentle": [["Gentle", "Merciful", "Kind", "Soft"], ["Mercy", "Lotus", "Spring", "Feather", "Willow"]],
	"ghost": [["Ghost", "Pale", "Hollow", "Lantern"], ["Lantern", "Ghost", "Mist", "Grave", "Ninth Hell"]],
	"bone": [["Bone", "Rattling", "White", "Skull"], ["Skull", "Bone", "Grave", "Rib", "Ossuary"]],
	"venom": [["Venom", "Green", "Festering", "Viper"], ["Viper", "Venom", "Scorpion", "Centipede", "Fang"]],
	"jade_hunger": [["Hungry", "Qi-Eating", "Jade", "Starving"], ["Hunger", "Famine", "Jade", "Mouth", "Well"]],
	"golden": [["Golden", "Gilded", "Rich", "Shining"], ["Treasure", "Gold", "Emperor", "Ingot", "Sun"]],
	"myriad": [["Myriad", "Ten Thousand", "Swarming", "Countless"], ["Ten Thousand", "Swarm", "Rain", "Locust", "Flock"]],
}
const NUMBERS := ["Seven", "Nine", "Three", "Ten Thousand", "Hundred", "Eight", "Five", "Twelve", "Thirty-Six", "Single"]
const PLACES := ["the River", "Cold Mountain", "the Lake", "Black Pass", "the Capital", "Bamboo Forest", "the Ninth Hell",
	"the Southern Sea", "Broken Cloud Peak", "the Old Well", "Plum Valley", "the Frozen Lake", "the Desert", "Ten Mile Bridge"]
const ANIMALS := ["Dragon", "Tiger", "Crane", "Snake", "Fox", "Carp", "Phoenix", "Toad", "Monkey", "Moth", "Wolf", "Turtle", "Centipede", "Swallow"]
const DUEL_PLACES := ["on the frozen lake", "at the top of Broken Cloud Peak", "in the rain outside the capital",
	"on the roof of a teahouse", "at the Mid-Autumn tournament", "in a bamboo forest at midnight"]




static func _pick(rng: RandomNumberGenerator, arr: Array):
	return arr[rng.randi_range(0, arr.size() - 1)]


static func _person(rng: RandomNumberGenerator) -> String:
	return "%s %s" % [_pick(rng, PEOPLE_SURNAMES), _pick(rng, PEOPLE_GIVEN)]


static func _beast_name(rng: RandomNumberGenerator) -> String:
	return "%s %s" % [_pick(rng, BEAST_ADJ), _pick(rng, BEAST_BASE)]


static func new_id(season: int, rng: RandomNumberGenerator) -> String:
	# The process-global counter made the same Season produce new blade IDs
	# after a save replay. The full seeded RNG state identifies this draw.
	var draw_state := str(rng.state)
	return "s%d-b%s-%04x" % [season, draw_state, rng.randi() & 0xffff]


## A random legendary blade. opts:
##   tier: "lesser" | "great" | "heaven" (great and heaven blades always have a will) - default rolled
##   aspects: Array of forced aspect keys;  extras: Array of forced extra keys
##   material, form: forced keys;  body, tip: forced blade_shapes.gd ids ("leaf/saw", "spear/forked")
##   will_chance: float (default by rank);  curse_chance_mult: float
##   spirit_kind, spirit_nature: forced spirit (sword_spirit.gd)
static func generate(rng: RandomNumberGenerator, season: int, opts: Dictionary = {}):
	var b = Blade.new()
	b.form = str(opts.get("form", _pick(rng, Blade.FORMS.keys())))
	b.material = str(opts.get("material", _pick(rng, Blade.MATERIALS.keys())))
	var tier: String = str(opts.get("tier", ""))
	if not Blade.RANKS.has(tier):
		tier = _weighted(rng, Blade.RANKS)
	b.rank = tier
	var rk: Dictionary = Blade.RANKS[tier]
	var forced: Array = opts.get("aspects", [])
	b.aspects = _roll_aspects(rng, forced, maxi(forced.size(), rng.randi_range(int(rk["aspects"][0]), int(rk["aspects"][1]))))
	var forced_x: Array = opts.get("extras", [])
	b.extras = _roll_extras(rng, b.form, forced_x, maxi(forced_x.size(), rng.randi_range(int(rk["extras"][0]), int(rk["extras"][1]))))
	if b.material in ["beast_bone", "beast_horn"] and b.source_beast == "":
		b.source_beast = str(opts.get("beast", _beast_name(rng)))
	_roll_shape(rng, b, opts)
	b.build_body()
	_tint(b)
	var will_chance: float = float(opts.get("will_chance", rk["will"]))
	if rng.randf() < will_chance:
		_give_will(rng, b)
	b.lineage = _make_lineage(rng, b, rng.randi_range(int(rk["lineage"][0]), int(rk["lineage"][1])))
	b.blade_name = _make_name(rng, b)
	_write_origin(rng, b)
	_write_legends(rng, b)
	var curse_p: float = float(Blade.MATERIALS[b.material]["curse"]) * float(opts.get("curse_chance_mult", 1.0)) * float(rk["curse"])
	if b.has_aspect("thirsting") or b.has_aspect("venom"):
		curse_p += 0.15
	if b.has_aspect("gentle"):
		curse_p = 0.0
	if rng.randf() < curse_p:
		b.curse = str(_pick(rng, Blade.CURSES.keys()))
		b.curse_strength = rng.randf_range(0.0, 0.3)
	SwordSpirit.awaken(rng, b, {"kind": str(opts.get("spirit_kind", "")), "nature": str(opts.get("spirit_nature", "")),
		"chance": float(rk["spirit"])})
	return _wrap(rng, b, season, "lost to memory", tier)


## Late-Season forging (§26c): a slain beast's horn or bone, the right furnace and a master smith.
## `beast` is the beast itself (beast.gd) or, for older callers, just its name with `beast_traits`
## (trait words like "darkness", or beast_data.gd aspect ids). From a real beast the blade inherits:
##   its body (a serpent makes a whip-sword, a mantis twin swords), its horn (a horn blade),
##   its aspects and element (Vampire -> Thirsting, Fire -> Burning), its parts (tusks -> a biting
##   guard, spines -> a saw back, fox tails -> nine tassels, extra eyes -> an eye in the guard),
##   its size (a Colossal beast makes a Heaven-Shaking blade), and the beast itself, as its spirit.
static func forge_from_beast(rng: RandomNumberGenerator, beast, beast_traits: Array, season: int,
		smith: String, furnace_quality: float = 0.5):
	var b = Blade.new()
	var beast_name := ""
	var traits: Array = beast_traits.duplicate()
	var forced_x: Array = []
	var horned: bool = traits.has("horned")
	if beast is String:
		beast_name = beast
		b.form = str(_pick(rng, Blade.FORMS.keys()))
	else:
		beast_name = str(beast.beast_name)
		b.form = BEAST_BASE_FORM.get(str(beast.base_id), str(_pick(rng, Blade.FORMS.keys())))
		traits.append_array(beast.aspect_ids)
		var ea: String = BEAST_ELEMENT_ASPECT.get(str(beast.element_id), "")
		if ea != "":
			traits.append("@" + ea)
		for e in beast.extra_ids:
			var x: String = BEAST_EXTRA_EXTRA.get(str(e), "")
			if x != "" and not forced_x.has(x):
				forced_x.append(x)
		if str(beast.element_id) == "metal" or beast.has_ability("bell_ring"):
			forced_x.append("nine_rings")
		horned = horned or beast.total("horn") > 0
		b.rank = "heaven" if str(beast.size_id) == "colossal" or str(beast.base_id) == "dragon" else "great"
	if b.rank == "lesser":
		b.rank = "great"
	b.material = "beast_horn" if horned else "beast_bone"
	b.source_beast = beast_name
	var forced: Array = []
	for t in traits:
		var a: String = str(t).substr(1) if str(t).begins_with("@") else BEAST_TRAIT_ASPECT.get(str(t), "")
		if a != "" and Blade.ASPECTS.has(a) and not forced.has(a) and _compatible(a, forced):
			forced.append(a)
	forced = forced.slice(0, 3)
	b.aspects = _roll_aspects(rng, forced, maxi(1, forced.size()))
	b.extras = _roll_extras(rng, b.form, forced_x.slice(0, 3), mini(3, forced_x.size()))
	_roll_shape(rng, b, {})
	b.build_body()
	_tint(b)
	# A beast's bone remembers the beast: newly forged blades usually wake up hungry or proud.
	if rng.randf() < 0.4 + furnace_quality * 0.4:
		_give_will(rng, b)
		if rng.randf() < 0.5:
			b.temperament = str(_pick(rng, ["hungry", "proud", "cruel"]))
	b.lineage = [{"era": "this Season", "kind": "forged",
		"text": "Forged by %s from the %s of the %s." % [smith, "horn" if b.material == "beast_horn" else "bone", beast_name]}]
	b.blade_name = _make_name(rng, b)
	b.origin = "was forged this very Season by %s from the %s of the %s, which the temple killed" % [smith, "horn" if b.material == "beast_horn" else "bone", beast_name]
	_write_legends(rng, b)
	var curse_p: float = float(Blade.MATERIALS[b.material]["curse"]) * (1.2 - furnace_quality)
	if rng.randf() < curse_p and not b.has_aspect("gentle"):
		b.curse = str(_pick(rng, Blade.CURSES.keys()))
	SwordSpirit.awaken(rng, b, {"kind": "beast", "who": beast_name})   # a beast's bone remembers the beast
	var it = _wrap(rng, b, season, smith, b.rank)
	it.maker = "%s, from the %s" % [smith, beast_name]
	return it


## Drop-in for combat.gd make_blade: the old dictionary shape, with the full Item under "item".
static func combat_dict(rng: RandomNumberGenerator, season: int = 0) -> Dictionary:
	var it = generate(rng, season)
	var d: Dictionary = it.blade.to_combat_dict()
	d["item"] = it
	d["look"] = SwordSmith.for_blade(it.blade, rng)
	return d


# ---------------------------------------------------------------- internals

static func _roll_aspects(rng: RandomNumberGenerator, forced: Array, count: int) -> Array:
	var out: Array = forced.duplicate()
	var keys: Array = Blade.ASPECTS.keys()
	var tries := 0
	while out.size() < count and tries < 50:
		tries += 1
		var a: String = _pick(rng, keys)
		if out.has(a) or not _compatible(a, out):
			continue
		out.append(a)
	return out


## One of the 100 bodies and one of the 100 tips (blade_shapes.gd). A needle keeps a needle's
## lines; extras that change the shape (a hooked or forked tip, a saw back, a serpent edge) force it.
static func _roll_shape(rng: RandomNumberGenerator, b, opts: Dictionary) -> void:
	var sh := BladeShapes.roll(rng)
	var sil: String = sh[0].split("/")[0]
	var spine: String = sh[0].split("/")[1]
	var pt: String = sh[1].split("/")[0]
	var tx: String = sh[1].split("/")[1]
	if b.form == "needle":
		sil = _pick(rng, ["tapering", "straight", "waisted"])
		pt = _pick(rng, ["needle", "spear", "leaf"])
	elif b.form == "whip":
		sil = "wavy"
	if b.has_extra("hooked"):
		tx = "hooked"
	elif b.has_extra("forked"):
		tx = "forked"
	if b.has_extra("saw_back"):
		spine = "saw"
	if b.has_extra("serpent_edge"):
		sil = "wavy"
	b.body_shape = str(opts.get("body", "%s/%s" % [sil, spine]))
	b.tip_shape = str(opts.get("tip", "%s/%s" % [pt, tx]))


## One extra per slot, never one its form can't take; rare ones turn up a fifth as often.
static func _roll_extras(rng: RandomNumberGenerator, form: String, forced: Array, count: int) -> Array:
	var out: Array = []
	var slots := {}
	for x in forced:
		if Blade.EXTRAS.has(x) and not out.has(x) and not slots.has(Blade.EXTRAS[x]["slot"]) and not Blade.EXTRAS[x].get("not", []).has(form):
			out.append(x)
			slots[Blade.EXTRAS[x]["slot"]] = true
	var keys: Array = Blade.EXTRAS.keys()
	var tries := 0
	while out.size() < count and tries < 60:
		tries += 1
		var k: String = _pick(rng, keys)
		var e: Dictionary = Blade.EXTRAS[k]
		if slots.has(e["slot"]) or e.get("not", []).has(form) or (e.get("rare", false) and rng.randf() > 0.2):
			continue
		slots[e["slot"]] = true
		out.append(k)
	return out


static func _weighted(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var tot := 0.0
	for k in table.keys():
		tot += float(table[k]["weight"])
	var pick := rng.randf() * tot
	for k in table.keys():
		pick -= float(table[k]["weight"])
		if pick <= 0.0:
			return k
	return table.keys()[0]


static func _compatible(a: String, have: Array) -> bool:
	for pair in Blade.EXCLUSIVE:
		if pair.has(a):
			for other in pair:
				if other != a and have.has(other):
					return false
	return true


static func _tint(b) -> void:
	var m: Color = Blade.MATERIALS[b.material]["tint"]
	var a: String = b.primary_aspect()
	b.glow = m if a == "" else m.lerp(Blade.ASPECTS[a]["glow"], 0.75)


static func _give_will(rng: RandomNumberGenerator, b) -> void:
	b.temperament = str(_pick(rng, Blade.TEMPERAMENTS))
	if b.has_aspect("gentle") and b.temperament == "cruel":
		b.temperament = "lonely"
	var n := rng.randi_range(1, 2)
	var kinds: Array = ["battle", "taste", "return", "worthy"]
	if b.temperament == "hungry":
		kinds = ["battle", "taste", "taste"]
	elif b.temperament == "loyal":
		kinds = ["return", "worthy"]
	for _i in n:
		var k: String = _pick(rng, kinds)
		var target := ""
		match k:
			"taste":
				target = str(_pick(rng, BEAST_BASE))
			"return":
				if b.home_sect == "":
					b.home_sect = str(_pick(rng, SECTS))
				target = b.home_sect
		var dup := false
		for w in b.wants:
			if w["kind"] == k:
				dup = true
		if not dup:
			b.wants.append({"kind": k, "target": target})


static func _make_lineage(rng: RandomNumberGenerator, b, n: int) -> Array:
	var out: Array = []
	var eras: Array = ERAS.duplicate()
	Seeded.shuffle(eras, rng)
	var smith := _person(rng)
	var mat: String = Blade.MATERIALS[b.material]["name"]
	var src := "" if b.source_beast == "" else " of the %s" % b.source_beast
	out.append({"era": eras[0], "kind": "forged", "text": "Forged in %s by the smith %s, from %s%s." % [eras[0], smith, mat, src]})
	for i in range(1, n):
		var era: String = eras[i % eras.size()]
		var who := _person(rng)
		if rng.randf() < 0.35:
			who = "the " + str(_pick(rng, TITLES))
		var roll := rng.randf()
		if roll < 0.3:
			var beast := _beast_name(rng)
			out.append({"era": era, "kind": "slew", "wielder": who, "beast": beast,
				"text": "In %s, %s used it to kill the %s." % [era, who, beast]})
		elif roll < 0.55:
			var rival := _person(rng)
			out.append({"era": era, "kind": "duel", "wielder": who,
				"text": "In %s, %s fought %s with it %s, and %s." % [era, who, rival, _pick(rng, DUEL_PLACES), _pick(rng, ["won", "lost an ear but won", "lost, and the blade went quiet for ten years", "neither would yield until dawn"])]})
		elif roll < 0.75:
			var sect: String = b.home_sect if b.home_sect != "" else str(_pick(rng, SECTS))
			b.home_sect = sect
			out.append({"era": era, "kind": "stolen", "wielder": who, "sect": sect,
				"text": "In %s it was stolen from %s by %s." % [era, sect, who]})
		elif roll < 0.9:
			out.append({"era": era, "kind": "wielded", "wielder": who,
				"text": "%s carried it through %s and never once drew it in anger." % [who.capitalize() if who.begins_with("the") else who, era]})
		else:
			out.append({"era": era, "kind": "lost", "wielder": who,
				"text": "In %s it was lost when %s fell from a cliff. It turned up again in a pawn shop." % [era, who]})
	return out


static func _make_name(rng: RandomNumberGenerator, b) -> String:
	var a1: String = b.primary_aspect()
	var a2: String = b.aspects[1] if b.aspects.size() > 1 else a1
	var beast := ""
	for e in b.lineage:
		if e.get("kind", "") == "slew":
			beast = str(e["beast"])
	if beast == "" and b.source_beast != "":
		beast = b.source_beast
	var xword := ""
	if not b.extras.is_empty():
		xword = str(Blade.EXTRAS[_pick(rng, b.extras)]["word"])
	var templates: Array = []
	for t in NAME_TEMPLATES:
		if t.contains("{B}") and beast == "":
			continue
		if t.contains("{X}") and xword == "":
			continue
		templates.append(t)
	var t: String = _pick(rng, templates)
	var title: String = _pick(rng, TITLES)
	for e in b.lineage:
		if str(e.get("wielder", "")).begins_with("the ") and rng.randf() < 0.6:
			title = str(e["wielder"]).substr(4)
	var words1: Array = NAME_WORDS.get(a1, [["Old"], ["Iron"]])
	var words2: Array = NAME_WORDS.get(a2, [["Old"], ["Iron"]])
	return t.format({
		"A": _pick(rng, words1[0] + ([Blade.ASPECTS[a1]["adj"]] if a1 != "" else [])),
		"N": _pick(rng, words2[1] + ([Blade.ASPECTS[a2]["noun"]] if a2 != "" else [])),
		"A2": _pick(rng, words2[0]),
		"N2": _pick(rng, words1[1]),
		"NUM": _pick(rng, NUMBERS),
		"PL": _pick(rng, PLACES),
		"AN": _pick(rng, ANIMALS),
		"M": Blade.MATERIALS[b.material]["adj"],
		"F": Blade.FORMS[b.form]["name"],
		"T": title,
		"B": beast,
		"X": xword,
		"V": _pick(rng, NAME_VERBS),
	})


## Where it came from: its material's own origin, or one of the strange old stories.
static func _write_origin(rng: RandomNumberGenerator, b) -> void:
	b.origin = str(Blade.MATERIALS[b.material]["origin"]) if rng.randf() < 0.6 else str(_pick(rng, SD.ORIGINS))


## The true legend and the one people tell (sometimes wrongly, §26a).
static func _write_legends(rng: RandomNumberGenerator, b) -> void:
	var parts: Array = []
	for e in b.lineage:
		parts.append(e["text"])
	b.legend_true = " ".join(PackedStringArray(parts))
	var best = b.lineage[b.lineage.size() - 1]
	for e in b.lineage:
		if e["kind"] == "slew" or e["kind"] == "duel":
			best = e
	var told: String = best["text"]
	var r := rng.randf()
	if r < 0.25 and best.has("beast"):
		told = told.replace("the " + str(best["beast"]), "%s %s as big as a temple" % ["an" if str(best["beast"]).left(1).to_lower() in ["a", "e", "i", "o", "u"] else "a", str(best["beast"])])
	elif r < 0.45 and best.has("wielder"):
		told = told.replace(str(best["wielder"]), "the %s" % _pick(rng, TITLES))
	elif r < 0.6:
		told += " Some say it was the other way around."
	b.legend_told = "They say: \"%s\"" % told
	# Sometimes everybody knows something about it that isn't so (great-beasts.md §2g: the
	# legend is wrong). Otherwise, now and then, an old story gives away one real bane.
	if rng.randf() < 0.35:
		b.false_lore = str(_pick(rng, SD.FALSE_LORE))
		b.legend_told += " Everyone knows %s." % b.false_lore
	elif not b.banes.is_empty() and rng.randf() < 0.3:
		var bn: String = _pick(rng, b.banes)
		b.legend_told += " Old smiths say it is weaker against %s." % Blade.BANES[bn]["name"]


static func _wrap(rng: RandomNumberGenerator, b, season: int, maker: String, tier: String):
	var it = Item.new()
	it.id = new_id(season, rng)
	it.kind = "blade"
	it.name = b.blade_name
	it.true_name = b.blade_name
	it.blade = b
	it.maker = maker
	it.born_season = season
	var rk: Dictionary = Blade.RANKS.get(tier, Blade.RANKS["lesser"])
	it.value = float(rk["value"]) * float(b.value_mult)
	it.weight = (6.0 if b.form == "great" else 3.0) + (2.0 if b.has_extra("nine_rings") or b.has_extra("iron_scabbard") else 0.0)
	it.tags = ["legendary"]
	for t in b.hiding_tells():
		it.tags.append("tell")
		break
	# Legendary blades start with history already in them: they are Awakened from the first day.
	it.resonance.points = rng.randf_range(float(rk["resonance"][0]), float(rk["resonance"][1]))
	it.resonance.stage = 2 if it.resonance.points >= 45.0 else 1
	it.resonance.legend = b.legend_told
	it.resonance.by_source["battle"] = it.resonance.points
	for e in b.lineage:
		it.history.append({"season": -1, "day": 0, "text": e["text"]})
	return it
