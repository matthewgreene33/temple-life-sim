extends RefCounted
## Builds a disciple's layered sprite from a seed (or a chosen rank), following the art
## generator's rules (assets/tools/generator.py): rank picks robe cut, cloth and whether the
## head is shaved; age picks hair colour and beards; hall picks the sash.
##
## Uses the generated parts in assets/generated/disciples/ when they exist, and falls back
## to PlaceholderParts so the pipeline always runs.

const LayeredSprite3D = preload("res://scripts/render/layered_sprite_3d.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const PlaceholderParts = preload("res://scripts/render/placeholder_parts.gd")
const PaletteBank = preload("res://scripts/render/palette_bank.gd")

const ART_DIR := "res://assets/generated/disciples"
const PALETTE_PNG := "res://assets/generated/palettes/palettes.png"
const PALETTE_JSON := "res://assets/generated/palettes/palettes.json"

const RANKS := {
	"outer": {"robe": "work_tunic", "cloth": "outer_grey", "ordained": false},
	"inner": {"robe": "standard", "cloth": "inner_ochre", "ordained": false},
	"core": {"robe": "standard", "cloth": "core_saffron", "ordained": true},
	"elder": {"robe": "formal", "cloth": "elder_red", "ordained": true},
	"abbot": {"robe": "formal", "cloth": "abbot_gold", "ordained": true},
}
const HALLS := ["hall_indigo", "hall_jade", "hall_crimson", "hall_plum", "hall_sky", "hall_umber"]
const SKINS := ["porcelain", "ivory", "warm", "honey", "olive", "tan", "bronze", "umber"]
const EYES := ["dark", "brown", "amber", "grey"]
const LAY_HAIR_M := ["topknot", "ponytail", "cropped", "long"]
const LAY_HAIR_F := ["twin_buns", "braid", "long", "ponytail", "topknot"]
const FACES := ["plain", "bright", "narrow", "stern", "soft"]
const BEARDS := ["moustache", "goatee", "full", "long"]

static var _bank: RefCounted
static var _parts := {}


## The shared palette bank: built-in defaults, with the art generator's palettes on top.
static func palettes() -> RefCounted:
	if _bank == null:
		_bank = PaletteBank.defaults()
		_bank.load_files(PALETTE_PNG, PALETTE_JSON)
	return _bank


static func has_art() -> bool:
	return DirAccess.dir_exists_absolute(ART_DIR) and (ResourceLoader.exists(ART_DIR + "/average_m/body.png") or FileAccess.file_exists(ART_DIR + "/average_m/body.png"))


## A random appearance. Same seed, same look.
static func random_look(seed: int, rank := "") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var pick := func(xs: Array): return xs[rng.randi() % xs.size()]
	if rank == "":
		rank = pick.call(["outer", "outer", "outer", "outer", "outer", "inner", "inner", "inner", "core", "core", "elder"])
	var build: String = pick.call(["m", "f"])
	var shape: String
	if rank in ["elder", "abbot"]:
		shape = pick.call(["elder", "elder", "average", "heavy", "slim"])
	elif rank == "outer":
		shape = pick.call(["child", "slim", "average", "average", "broad", "heavy"])
	else:
		shape = pick.call(["slim", "average", "average", "broad", "heavy"])
	var old := shape == "elder" or rank in ["elder", "abbot"]
	var r: Dictionary = RANKS[rank]
	var hair: String = "shaved" if r["ordained"] else pick.call(LAY_HAIR_M if build == "m" else LAY_HAIR_F)
	var hair_col: String = pick.call(["grey", "white", "salt_pepper"]) if old else pick.call(["black", "black", "black", "black", "blue_black", "dark_brown", "brown"])
	var beard := ""
	if build == "m" and old and rng.randf() < 0.8:
		beard = pick.call(BEARDS)
	elif build == "m" and shape != "child" and rng.randf() < 0.12:
		beard = pick.call(["moustache", "goatee"])
	return {
		"seed": seed, "rank": rank, "body": "%s_%s" % [shape, build], "robe": r["robe"], "cloth": r["cloth"],
		"hair": hair, "hair_col": hair_col, "beard": beard, "skin": pick.call(SKINS), "eye": pick.call(EYES),
		"face": pick.call(FACES), "sash": pick.call(HALLS), "legwear": pick.call(["trousers", "wrapped"]),
		"shoes": pick.call(["cloth", "sandals"]), "shoe_col": pick.call(["black_cloth", "straw", "brown_leather"]),
		"trim": pick.call(["", "", "dark_cloth"]),
	}


## Makes the sprite node for a look. Call bake() on it afterwards for one draw call.
static func make_sprite(look: Dictionary) -> Node3D:
	var s = LayeredSprite3D.new()
	s.palettes = palettes()
	apply(s, look)
	return s


static func apply(s: Node3D, look: Dictionary) -> void:
	for l in s.layers.duplicate():
		s.remove_layer(l["name"])
	var bank: RefCounted = palettes()
	var skin_row := _first(bank, ["skin/%s/%s" % [look["skin"], look["eye"]], "skin/%s/dark" % look["skin"], "skin/warm/dark"])
	var hair_row: String
	if look["hair"] == "shaved":
		hair_row = _first(bank, ["stubble/%s/%s" % [look["skin"], look["hair_col"]], skin_row])
	else:
		hair_row = _first(bank, ["hair/" + look["hair_col"], "hair/black"])
	var robe_row := _first(bank, ["cloth/%s/trim_dark" % look["cloth"] if look["trim"] != "" else "cloth/" + look["cloth"], "cloth/" + look["cloth"], "cloth/outer_grey"])
	var sash_row := _first(bank, ["cloth/" + look["sash"], "cloth/hall_indigo"])
	var leg_row := _first(bank, ["cloth/undyed"])
	var shoe_row := _first(bank, ["shoes/" + look["shoe_col"], "shoes/black_cloth"])
	if has_art():
		var dir := "%s/%s" % [ART_DIR, look["body"]]
		s.add_layer("body", _art(dir, "body"), skin_row)
		s.add_layer("legwear", _art(dir, "legwear_" + look["legwear"]), leg_row)
		s.add_layer("shoes", _art(dir, "shoes_" + look["shoes"]), shoe_row)
		s.add_layer("robe", _art(dir, "robe_" + look["robe"]), robe_row)
		s.add_layer("sash", _art(dir, "sash_knot"), sash_row)
		s.add_layer("face", _art(dir, "face_" + look["face"]), skin_row)
		if look["beard"] != "":
			s.add_layer("beard", _art(dir, "beard_" + look["beard"]), _first(bank, ["hair/" + look["hair_col"]]))
		s.add_layer("hair", _art(dir, "hair_" + look["hair"]), hair_row)
	else:
		s.add_layer("body", PlaceholderParts.part("body"), skin_row)
		s.add_layer("legwear", PlaceholderParts.part("legwear"), leg_row)
		s.add_layer("shoes", PlaceholderParts.part("shoes"), shoe_row)
		s.add_layer("robe", PlaceholderParts.part("robe"), robe_row)
		s.add_layer("sash", PlaceholderParts.part("sash"), sash_row)
		s.add_layer("face", PlaceholderParts.part("face"), skin_row)
		var h: String = {"twin_buns": "hair_buns", "long": "hair_long", "shaved": "hair_shaved"}.get(look["hair"], "hair_topknot")
		s.add_layer("hair", PlaceholderParts.part(h), hair_row)


static func _art(dir: String, part_name: String) -> Dictionary:
	var key := dir + "/" + part_name
	if not _parts.has(key):
		_parts[key] = SpriteSheet.load_part(dir, part_name)
	return _parts[key]


static func _first(bank: RefCounted, names: Array) -> String:
	for n in names:
		if bank.has(n):
			return n
	return names[names.size() - 1]
