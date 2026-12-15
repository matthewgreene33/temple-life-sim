extends RefCounted
## A Great Beast's layered sprite, built the Forgotten Beast way
## (docs/reference/df-procedural-beasts-talk.md):
##
##   base body sheet  ->  part layers (horns, spines, eyes by count)  ->  one material palette
##   ->  organics (mouth, eyes) so a stone or gold beast still looks alive
##   ->  stackable decorations (belly, stripes, spots), each recoloured on its own palette row
##
## look_of(beast) turns a generated beast (beast.gd) into a plain Dictionary. The diorama builds
## a LayeredSprite3D from it (make_sprite), the flat map a BeastSprite2D, so both show the same
## beast. A body only uses this once its art exists (has_art); the rest still use beast.gd's
## old hand-drawn shapes until their sheets are made (assets/tools/beast_<body>.py).
##
## One material wins, so stacked aspects never blend into mud: an aspect that says what the
## beast is MADE of beats its covering, which beats its element. Otherwise the element's
## material is used about half the time, and a natural hide the rest.

const LayeredSprite3D = preload("res://scripts/render/layered_sprite_3d.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")

const ART_DIR := "res://assets/generated/beasts"

## Aspects that make the beast OF something, strongest first.
const ASPECT_MATERIAL := [
	["golden", "golden"], ["jade", "jade"], ["ghost", "ghost"], ["bone", "bone"], ["burning", "burning"],
	["darkness", "darkness"], ["vampire", "vampire"], ["frost", "frost"], ["plague", "plague"],
]
const COVER_MATERIAL := {"cover_stone": "stone", "cover_bark": "thicket", "cover_bones": "bone"}
const ELEMENT_MATERIAL := {
	"fire": "burning", "water": "frost", "wood": "thicket", "metal": "bronze", "earth": "stone",
	"mist": "mist", "plague": "plague", "thunder": "thunder", "jade": "jade", "ink": "ink",
}
const NATURAL := ["natural", "natural_brown", "natural_black", "natural_red", "natural_slate"]

## Generator extras and aspect looks each body has art for. Anything else a beast rolls is
## listed in look["missing"] (still real in play, just not drawn yet).
const DRAWN := {
	"serpent": ["horn", "antlers", "spines", "one_eye", "three_eyes", "six_eyes", "mother", "stone_plates", "bark", "bones"],
}

static var _parts := {}
static var _sheets := {}


static func has_art(base_id: String) -> bool:
	return not sheet(base_id).is_empty()


## The body's sheet.json (layer order, palette row per layer, eye layers).
static func sheet(base_id: String) -> Dictionary:
	if not _sheets.has(base_id):
		var path := "%s/%s/sheet.json" % [ART_DIR, base_id]
		var data = null
		if FileAccess.file_exists(path):
			data = JSON.parse_string(FileAccess.get_file_as_string(path))
		_sheets[base_id] = data if data is Dictionary and data.has("palette_layer") else {}
	return _sheets[base_id]


static func look_of(b) -> Dictionary:
	var base_id: String = b.base_id
	var g := RandomNumberGenerator.new()
	g.seed = int(b.seed_value) * 7919 + 17
	# Material: made-of aspect > covering > element (about half the time) > natural hide.
	var mat := ""
	for am in ASPECT_MATERIAL:
		if b.aspect_ids.has(am[0]):
			mat = am[1]
			break
	if mat == "":
		for k in COVER_MATERIAL:
			if b.look.get(k, false):
				mat = COVER_MATERIAL[k]
				break
	var natural: String = NATURAL[g.randi() % NATURAL.size()]
	var use_element := g.randf() < 0.55
	if mat == "":
		mat = ELEMENT_MATERIAL.get(b.element_id, "natural") if use_element else natural
	# Decorations: rolled from the beast's own seed, so a returning beast keeps its markings.
	var decor: Array = []
	if g.randf() < 0.7 or b.look.get("belly", false):
		decor.append("belly")
	if g.randf() < 0.45:
		decor.append("stripes")
	if g.randf() < 0.3:
		decor.append("spots")
	# Parts: shown while at least one of their kind is unbroken.
	var parts: Array = []
	var horns: int = b.total("horn")
	if horns > 0 and b.intact("horn") > 0:
		parts.append("horn" if horns == 1 else "horns")
	if b.total("spines") > 0 and b.intact("spines") > 0:
		parts.append("spines")
	var eyes := ""
	var n_eyes: int = b.total("eye")
	if n_eyes > 0 and b.intact("eye") > 0:
		eyes = "eyes_1" if n_eyes == 1 else ("eyes_2" if n_eyes == 2 else ("eyes_3" if n_eyes < 6 else "eyes_6"))
	var missing: Array = []
	var drawn: Array = DRAWN.get(base_id, [])
	for k in b.extra_ids + b.aspect_ids:
		if not drawn.has(k) and not ASPECT_MATERIAL.any(func(am): return am[0] == k):
			missing.append(k)
	return {
		"body": base_id, "material": mat, "decor": decor, "parts": parts, "eyes": eyes,
		"mouth": not b.look.get("no_organics", false), "translucent": b.look.get("translucent", false),
		"scale": float(b.scale_f), "missing": missing,
	}


## [[layer, palette row], ...] in the sheet's draw order.
static func layers_of(look: Dictionary) -> Array:
	var sh := sheet(look["body"])
	if sh.is_empty():
		return []
	var want := {"body": true}
	for d in look["decor"]:
		want[d] = true
	for p in look["parts"]:
		want[p] = true
	if look["mouth"]:
		want["mouth"] = true
	if look["eyes"] != "":
		want[look["eyes"]] = true
	var out: Array = []
	var bank: RefCounted = DiscipleLook.palettes()
	for L in sh["layers"]:
		if not want.has(L):
			continue
		var pal := "beast/%s/%s" % [look["material"], sh["palette_layer"].get(L, L)]
		if not bank.has(pal):
			pal = "beast/natural/%s" % sh["palette_layer"].get(L, L)
		out.append([L, pal])
	return out


static func part(body: String, layer: String) -> Dictionary:
	var key := body + "/" + layer
	if not _parts.has(key):
		_parts[key] = SpriteSheet.load_part("%s/%s" % [ART_DIR, body], layer)
	return _parts[key]


static func make_sprite(look: Dictionary) -> Node3D:
	var s = LayeredSprite3D.new()
	s.palettes = DiscipleLook.palettes()
	apply(s, look)
	return s


static func apply(s: Node3D, look: Dictionary) -> void:
	for l in s.layers.duplicate():
		s.remove_layer(l["name"])
	s.unbake()
	for lp in layers_of(look):
		s.add_layer(lp[0], part(look["body"], lp[0]), lp[1], {"translucent": look["translucent"]})
	s.scale = Vector3.ONE * float(look.get("scale", 1.0))
	if not look["translucent"]:
		s.bake()
