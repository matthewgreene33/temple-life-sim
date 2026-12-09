extends RefCounted
## Procedural legendary blades, built the layered beast way (systems-map.md §26a):
## base form + material + stacked aspects + generated lineage + a broken-translated name,
## and for the greatest blades a will of their own (§26b) and sometimes a curse.
##
##   BladeForge.generate(rng, season)                     a random legendary blade (an Item)
##   BladeForge.forge_from_beast(rng, name, traits, ...)  late-Season forging from a beast's horn or bone
##   BladeForge.combat_dict(rng)                          drop-in for the slice's combat.gd make_blade

const Item = preload("res://scripts/items/item.gd")
const Blade = preload("res://scripts/items/blade.gd")
const SwordSpirit = preload("res://scripts/items/sword_spirit.gd")
const SwordSmith = preload("res://scripts/items/sword_smith.gd")

## Beast traits (beast.gd TRAITS) -> the blade aspect a weapon forged from it inherits.
const BEAST_TRAIT_ASPECT := {
	"darkness": "shadow", "vampire": "thirsting", "frost": "frost", "flame": "burning",
	"eyes": "singing", "iron": "mirror", "horned": "",
}
const ERAS := ["the Season of Ashes", "the Season of Long Rain", "the Year the River Ran Backward",
	"the Season of Three Abbots", "the Winter Without Bells", "the Season of the Red Moon",
	"the Plum Blossom Season", "the Season of Locusts", "the Season Nobody Speaks Of"]
const SECTS := ["the Seven Rivers Sect", "the Cold Pine Sect", "the Iron Lotus Temple", "the Drunken Crane School",
	"the Hall of Falling Stars", "the White Cloud Nunnery", "the Southern Fist Clan", "the Moon Well Sect"]
const TITLES := ["Ninth Abbot", "First Abbot", "Drunken Immortal", "Widow of Cold River", "Nameless Swordsman",
	"Blind Master Gao", "Laughing Nun", "Bandit King of Black Pass", "Sleeping Elder", "Little Sister Who Never Lost"]
const PEOPLE_SURNAMES := ["Zhao", "Qian", "Sun", "Li", "Zhou", "Wu", "Zheng", "Wang", "Feng", "Chen", "Xu", "Lin", "Bai", "Tang", "Gao"]
const PEOPLE_GIVEN := ["Wen", "Jun", "Mei", "Bao", "Ming", "Hua", "Lan", "Yun", "Tao", "Ning", "Fei", "Hao", "Rui", "Xin"]
const BEAST_ADJ := ["Darkness", "Vampire", "Frost", "Flame", "Many-Eyed", "Iron", "Weeping", "Hundred-Fanged"]
const BEAST_BASE := ["Snake", "Toad", "Centipede", "Ape", "Crane", "Carp", "Tiger", "Moth"]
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
]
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
}
const NUMBERS := ["Seven", "Nine", "Three", "Ten Thousand", "Hundred", "Eight", "Five", "Twelve", "Thirty-Six", "Single"]
const PLACES := ["the River", "Cold Mountain", "the Lake", "Black Pass", "the Capital", "Bamboo Forest", "the Ninth Hell",
	"the Southern Sea", "Broken Cloud Peak", "the Old Well", "Plum Valley", "the Frozen Lake", "the Desert", "Ten Mile Bridge"]
const ANIMALS := ["Dragon", "Tiger", "Crane", "Snake", "Fox", "Carp", "Phoenix", "Toad", "Monkey", "Moth", "Wolf", "Turtle", "Centipede", "Swallow"]
const DUEL_PLACES := ["on the frozen lake", "at the top of Broken Cloud Peak", "in the rain outside the capital",
	"on the roof of a teahouse", "at the Mid-Autumn tournament", "in a bamboo forest at midnight"]


static var _serial := 0


static func _pick(rng: RandomNumberGenerator, arr: Array):
	return arr[rng.randi_range(0, arr.size() - 1)]


static func _person(rng: RandomNumberGenerator) -> String:
	return "%s %s" % [_pick(rng, PEOPLE_SURNAMES), _pick(rng, PEOPLE_GIVEN)]


static func _beast_name(rng: RandomNumberGenerator) -> String:
	return "%s %s" % [_pick(rng, BEAST_ADJ), _pick(rng, BEAST_BASE)]


static func new_id(season: int, rng: RandomNumberGenerator) -> String:
	_serial += 1
	return "s%d-b%d-%04x" % [season, _serial, rng.randi() & 0xffff]


## A random legendary blade. opts:
##   tier: "lesser" | "great" (great blades always have a will) - default random
##   aspects: Array of forced aspect keys
##   material, form: forced keys
##   will_chance: float (default 0.35, 1.0 for great)
##   curse_chance_mult: float
static func generate(rng: RandomNumberGenerator, season: int, opts: Dictionary = {}):
	var b = Blade.new()
	b.form = str(opts.get("form", _pick(rng, Blade.FORMS.keys())))
	b.material = str(opts.get("material", _pick(rng, ["star_iron", "black_iron", "jade", "bronze", "crystal", "meteoric_silver", "beast_bone", "beast_horn"])))
	var tier: String = str(opts.get("tier", "great" if rng.randf() < 0.3 else "lesser"))
	var forced: Array = opts.get("aspects", [])
	b.aspects = _roll_aspects(rng, forced, 1 + (1 if tier == "great" else 0) + (1 if rng.randf() < 0.25 else 0))
	if b.material in ["beast_bone", "beast_horn"] and b.source_beast == "":
		b.source_beast = str(opts.get("beast", _beast_name(rng)))
	_tint(b)
	var will_chance: float = float(opts.get("will_chance", 1.0 if tier == "great" else 0.35))
	if rng.randf() < will_chance:
		_give_will(rng, b)
	b.lineage = _make_lineage(rng, b, rng.randi_range(2, 4 if tier == "lesser" else 6))
	b.blade_name = _make_name(rng, b)
	_write_legends(rng, b)
	var curse_p: float = float(Blade.MATERIALS[b.material]["curse"]) * float(opts.get("curse_chance_mult", 1.0))
	if b.has_aspect("thirsting"):
		curse_p += 0.15
	if b.has_aspect("gentle"):
		curse_p = 0.0
	if rng.randf() < curse_p:
		b.curse = str(_pick(rng, Blade.CURSES.keys()))
		b.curse_strength = rng.randf_range(0.0, 0.3)
	# Last, so every blade rolled before spirits existed keeps its name, history and curse.
	SwordSpirit.awaken(rng, b, {"kind": str(opts.get("spirit_kind", "")), "nature": str(opts.get("spirit_nature", "")),
		"chance": 0.8 if tier == "great" else 0.4})
	return _wrap(rng, b, season, "lost to memory", tier)


## Late-Season forging (§26c): a beast's horn or bone, the right furnace and a master smith.
## The blade's aspects come from the beast's traits. `beast_traits` are beast.gd TRAITS keys.
static func forge_from_beast(rng: RandomNumberGenerator, beast_name: String, beast_traits: Array, season: int,
		smith: String, furnace_quality: float = 0.5):
	var b = Blade.new()
	b.form = str(_pick(rng, Blade.FORMS.keys()))
	b.material = "beast_horn" if beast_traits.has("horned") else "beast_bone"
	b.source_beast = beast_name
	var forced: Array = []
	for t in beast_traits:
		var a: String = BEAST_TRAIT_ASPECT.get(t, "")
		if a != "" and not forced.has(a):
			forced.append(a)
	b.aspects = _roll_aspects(rng, forced, maxi(1, forced.size()))
	_tint(b)
	# A beast's bone remembers the beast: newly forged blades usually wake up hungry or proud.
	if rng.randf() < 0.4 + furnace_quality * 0.4:
		_give_will(rng, b)
		if rng.randf() < 0.5:
			b.temperament = str(_pick(rng, ["hungry", "proud", "cruel"]))
	b.lineage = [{"era": "this Season", "kind": "forged",
		"text": "Forged by %s from the %s of the %s." % [smith, "horn" if b.material == "beast_horn" else "bone", beast_name]}]
	b.blade_name = _make_name(rng, b)
	_write_legends(rng, b)
	var curse_p: float = float(Blade.MATERIALS[b.material]["curse"]) * (1.2 - furnace_quality)
	if rng.randf() < curse_p and not b.has_aspect("gentle"):
		b.curse = str(_pick(rng, Blade.CURSES.keys()))
	SwordSpirit.awaken(rng, b, {"kind": "beast"})   # a beast's bone remembers the beast
	var it = _wrap(rng, b, season, smith, "great")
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
	var templates: Array = []
	for t in NAME_TEMPLATES:
		if t.contains("{B}") and beast == "":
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
	})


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


static func _wrap(rng: RandomNumberGenerator, b, season: int, maker: String, tier: String):
	var it = Item.new()
	it.id = new_id(season, rng)
	it.kind = "blade"
	it.name = b.blade_name
	it.true_name = b.blade_name
	it.blade = b
	it.maker = maker
	it.born_season = season
	it.value = 200.0 if tier == "great" else 60.0
	it.weight = 6.0 if b.form == "great" else 3.0
	it.tags = ["legendary"]
	for t in b.hiding_tells():
		it.tags.append("tell")
		break
	# Legendary blades start with history already in them: they are Awakened from the first day.
	it.resonance.points = rng.randf_range(45.0, 80.0) if tier == "great" else rng.randf_range(15.0, 40.0)
	it.resonance.stage = 2 if it.resonance.points >= 45.0 else 1
	it.resonance.legend = b.legend_told
	it.resonance.by_source["battle"] = it.resonance.points
	for e in b.lineage:
		it.history.append({"season": -1, "day": 0, "text": e["text"]})
	return it
