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
const GUARDS := {"disc": "disc guard", "wing": "winged guard", "cloud": "cloud-shaped guard", "ring": "ring pommel"}
const GUARD_METALS := {"brass": Color(0.82, 0.66, 0.28), "iron": Color(0.45, 0.46, 0.5), "bronze": Color(0.70, 0.48, 0.24)}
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
	"Ninth", "Plum", "Rain", "Iron", "Moon", "Willow", "Crane", "Frost", "Swallow", "Pine"]
const NAME_B := ["Cicada", "Water", "Snake Tongue", "Dragon", "Lotus", "Rain", "Cloud", "Wind", "Crane", "Lamp",
	"Bell", "River", "Swallow", "Mountain", "Pearl", "Tiger", "Lantern", "Thunder", "Blossom", "Silk"]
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
	var s := {
		"form": str(_pick(rng, ["jian", "jian", "dao", "liuye", "dadao", "dagger"])),
		"metal": metal_w,
		"guard": str(_pick(rng, GUARDS)),
		"guard_metal": "iron" if grade == "practice" else str(_pick(rng, GUARD_METALS)),
		"wrap": "leather" if grade == "practice" else str(_pick(rng, WRAPS)),
		"tassel": str(_pick(rng, TASSELS)),
		"silk": str(_pick(rng, SILKS)),
		"lacquer": "brown" if grade == "practice" else str(_pick(rng, ["black", "black", "cinnabar", "brown", "green", "white", "leather"] + (["gold"] if grade == "masterwork" else []))),
		"fittings": str(_pick(rng, GUARD_METALS)),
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
	var form: String = FORMS[s["form"]]["name"]
	match str(s["grade"]):
		"practice":
			return "iron practice " + ("sword" if s["form"] == "jian" else form)
		"plain":
			return "plain %s %s" % [METALS[s["metal"]]["name"], form]
		"fine":
			return "fine %s %s" % [METALS[s["metal"]]["name"], form]
	return "%s %s" % [_pick(rng, NAME_A), _pick(rng, NAME_B)]


## "a dark-iron willow-leaf saber with a cloud-shaped guard, red cord grip and a long blue tassel,
##  in a cinnabar-red lacquered scabbard"
static func describe(s: Dictionary) -> String:
	var gmet := str(s.get("guard_metal", "iron"))
	var t := "%s %s with %s %s %s, %s grip" % [METALS.get(s["metal"], METALS["steel"])["name"], FORMS.get(s["form"], FORMS["jian"])["long"],
		"an" if gmet.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a", gmet, GUARDS.get(s["guard"], "guard"), str(s.get("wrap", "leather")).replace("_", " ")]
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


static func for_blade(b, rng: RandomNumberGenerator) -> Dictionary:
	var s := forge(rng, {"grade": "legendary"})
	s["form"] = BLADE_FORM_SPRITE.get(b.form, "jian")
	s["metal"] = BLADE_MATERIAL_METAL.get(b.material, "steel")
	s["glow"] = b.glow.to_html(false) if b.primary_aspect() != "" else ""
	s["name"] = b.blade_name
	s["lacquer"] = str(_pick(rng, ["black", "cinnabar", "green", "white", "gold"]))
	s["silk"] = str(_pick(rng, ["gold", "red", "white", "black", "jade"]))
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
## part: "all", "hilt" (only what shows above the shoulder) or "scabbard" (only the sheath).
## t is time in seconds, for the tassel's sway and a legendary blade's pulse.
static func draw_sheathed(ci: CanvasItem, s: Dictionary, mouth: Vector2, tip: Vector2, t: float, part := "all", with_sword := true) -> void:
	var dir := (tip - mouth).normalized()
	var side := Vector2(-dir.y, dir.x)
	var lac: Color = LACQUERS.get(str(s.get("lacquer", "brown")), LACQUERS["brown"])["col"]
	var fit: Color = GUARD_METALS.get(str(s.get("fittings", "brass")), GUARD_METALS["brass"])
	if part != "hilt":
		ci.draw_line(mouth, tip, lac.darkened(0.45), 3.6)
		ci.draw_line(mouth, tip, lac, 2.6)
		ci.draw_line(mouth + side * 0.7, tip + side * 0.7, lac.lightened(0.25), 0.8)        # a lacquer shine
		ci.draw_line(mouth - side * 1.7, mouth + side * 1.7, fit, 1.6)                       # the throat band
		var mid := mouth.lerp(tip, 0.45)
		ci.draw_line(mid - side * 1.6, mid + side * 1.6, fit, 1.2)                           # the strap ring
		ci.draw_line(tip - dir * 2.0, tip, fit, 3.0)                                         # the chape
	if not with_sword or part == "scabbard":
		return
	var hilt_end := mouth - dir * 5.5
	var wrap: Color = WRAPS.get(str(s.get("wrap", "leather")), WRAPS["leather"])
	var gm: Color = GUARD_METALS.get(str(s.get("guard_metal", "brass")), GUARD_METALS["brass"])
	var gl := glow_of(s)
	if gl.a > 0.0:
		var pulse := 0.25 + 0.15 * sin(t * 2.2)
		ci.draw_circle(mouth - dir * 2.5, 4.5, Color(gl.r, gl.g, gl.b, pulse * 0.6))
	ci.draw_line(mouth - dir * 0.8, hilt_end, wrap.darkened(0.35), 2.4)
	ci.draw_line(mouth - dir * 0.8, hilt_end, wrap, 1.6)
	match str(s.get("guard", "disc")):
		"disc":
			ci.draw_circle(mouth - dir * 0.6, 1.8, gm)
		"wing":
			ci.draw_line(mouth - dir * 0.6 - side * 3.2, mouth - dir * 0.6 + side * 3.2, gm, 1.6)
		"cloud":
			ci.draw_circle(mouth - dir * 0.6 - side * 1.6, 1.3, gm)
			ci.draw_circle(mouth - dir * 0.6 + side * 1.6, 1.3, gm)
		"ring":
			ci.draw_line(mouth - dir * 0.6 - side * 2.0, mouth - dir * 0.6 + side * 2.0, gm, 1.4)
			ci.draw_arc(hilt_end - dir * 1.2, 1.5, 0.0, TAU, 10, gm, 1.0)
	if str(s.get("guard", "")) != "ring":
		ci.draw_circle(hilt_end, 1.1, gm)                                                    # the pommel
	if str(s.get("tassel", "")) != "":
		var silk: Color = SILKS.get(str(s.get("silk", "red")), SILKS["red"])
		var sway := sin(t * 1.7) * 1.2
		var n := 7.0 if s["tassel"] == "long" else 4.0
		var end := hilt_end + Vector2(sway, n)
		ci.draw_line(hilt_end, end, silk, 1.2)
		ci.draw_line(hilt_end, end + Vector2(1.0, 0.0), silk.darkened(0.2), 1.0)
		if s["tassel"] == "bead":
			ci.draw_circle(hilt_end + Vector2(sway * 0.4, 1.8), 1.0, Color(0.35, 0.75, 0.55))


## A drawn sword held at `at`, pointing along angle (gear.draw_item for swords with a spec).
static func draw_bare(ci: CanvasItem, s: Dictionary, at: Vector2, angle: float, t := 0.0) -> void:
	var dir := Vector2(cos(angle), sin(angle))
	var side := Vector2(-dir.y, dir.x)
	var ln: float = float(FORMS.get(str(s.get("form", "jian")), FORMS["jian"])["length"]) * 1.1
	var steel := blade_tint(s)
	var gl := glow_of(s)
	if gl.a > 0.0:
		ci.draw_line(at, at + dir * ln, Color(gl.r, gl.g, gl.b, 0.3 + 0.12 * sin(t * 2.2)), 4.0)
	var w := 2.4 if s.get("form", "") in ["dao", "dadao"] else 1.8
	ci.draw_line(at, at + dir * ln, steel, w)
	if s.get("form", "") in ["dao", "liuye", "dadao"]:
		ci.draw_line(at + dir * ln * 0.6, at + dir * ln + side * 1.0, steel, w * 0.8)   # the curve near the tip
	var gm: Color = GUARD_METALS.get(str(s.get("guard_metal", "brass")), GUARD_METALS["brass"])
	ci.draw_line(at - side * 2.5, at + side * 2.5, gm, 1.8)
	ci.draw_line(at, at - dir * 4.0, WRAPS.get(str(s.get("wrap", "leather")), WRAPS["leather"]), 2.0)
