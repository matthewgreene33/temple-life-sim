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
## One material is the hide, so stacked aspects never blend into mud: an aspect that says what
## the beast is MADE of beats its covering, which beats its element. Every material then shows by
## one rule, read from the sheet's "materials" table (assets/tools/beast_snake.py MATERIALS):
##   the hide's SURFACE (rock slabs, bark, metal plates, ice facets...),
##   every material's OVERLAYS (frost crust and icicles, flames, smoke, sparks, moss...),
##   and the hide's CRACKS, filled by the first other material that fills (ice, lava, gold...).
## A material with no overlay of its own still colours a pattern, so no word goes unseen.
## Each serpent also rolls a head shape and a shape for each pattern from its own seed.
## The Great Cat (assets/tools/cat/beast_cat.py) reads the same way, plus a tail style. Its tail
## carries the hide's patterns and looks on layers of its own (<look>__tail_<style>), so a
## broken tail takes its stripes with it.

const LayeredSprite3D = preload("res://scripts/render/layered_sprite_3d.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")

const ART_DIR := "res://assets/generated/beasts"

## Aspects that make the beast OF something, strongest first.
const ASPECT_MATERIAL := [
	["golden", "golden"], ["jade", "jade"], ["ghost", "ghost"], ["bone", "bone"], ["thousand_eye", "thousand_eye"], ["burning", "burning"],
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
	"serpent": ["horn", "antlers", "spines", "wings", "one_eye", "three_eyes", "six_eyes", "mother", "stone_plates", "bark", "bones"],
	"cat": ["horn", "antlers", "spines", "wings", "one_eye", "three_eyes", "six_eyes", "mane", "fox_tails", "stone_plates", "bark", "bones"],
}

## How each pattern shape reads in the examine panel.
const PATTERN_WORDS := {
	"belly_plates": "plated belly", "belly_plain": "plain belly", "belly_wide": "wide pale belly",
	"belly_checker": "checkered belly", "stripes_bands": "bands", "stripes_dorsal": "a back stripe",
	"stripes_diamond": "diamonds", "stripes_rings": "rings", "stripes_zigzag": "a zigzag",
	"spots_blotch": "blotches", "spots_dots": "dots", "spots_rosette": "rosettes", "spots_speckle": "speckles",
	"belly_pale": "a pale belly", "belly_bib": "a pale bib", "belly_socks": "pale socks",
	"stripes_tiger": "tiger stripes", "stripes_mackerel": "thin mackerel stripes",
}

## How surfaces, crack fillers and overlays read in the examine panel.
const SURFACE_WORDS := {
	"stone": "a hide of rock slabs", "bark": "a hide of bark", "metal": "a hide of metal plates",
	"ice": "a hide of ice facets", "bone": "a hide of bone plates", "jade": "a polished jade hide",
	"rot": "a rotting hide",
}
const OVERLAY_WORDS := {
	"ovl_frost": "a crust of frost", "ovl_icicles": "icicles", "ovl_rocks": "rocks fused to it",
	"ovl_moss": "moss", "ovl_gilt": "veins of gold", "ovl_inlay": "jade inlays", "ovl_veins": "red veins",
	"ovl_ribs": "ribs outside its body", "ovl_boils": "boils", "ovl_smoke": "smoke rising off it",
	"ovl_sparks": "sparks", "flames": "flames",
	"ovl_eyes": "eyes all over its hide", "ovl_eyes_few": "eyes opening among its scales",
}

## Eye styles: plain ones any beast can roll, and elemental ones that lean toward the
## beast's own element but can turn up on any beast.
const NATURAL_EYES := ["slit", "round", "compound", "socket", "glow"]
const ELEMENT_EYES := ["fire", "frost", "thunder", "mist", "jade", "ink", "plague"]
const ELEMENT_EYE := {"fire": "fire", "water": "frost", "thunder": "thunder", "mist": "mist",
	"jade": "jade", "ink": "ink", "plague": "plague"}
const EYE_STYLE_WORDS := {
	"slit": "slit-pupilled eyes", "round": "round-pupilled eyes", "compound": "faceted insect eyes",
	"socket": "empty dark sockets for eyes", "glow": "eyes that are only glowing light",
	"fire": "burning eyes", "frost": "ice-white frozen eyes", "thunder": "crackling storm eyes",
	"mist": "clouded misty eyes", "jade": "green jade eyes", "ink": "pitch-black ink eyes",
	"plague": "sickly yellow plague eyes",
}

## How each horn and spine style reads in the examine panel.
const HORN_STYLE_WORDS := {
	"swept": "swept back", "straight": "straight and pointed", "hooked": "hooked forward",
	"ram": "curled like a ram's", "branch": "branching like antlers",
}
const SPINE_STYLE_WORDS := {
	"crest": "a crest of spikes down its neck", "fin": "a webbed fin down its neck",
	"quills": "long splayed quills", "row": "a row of short studs down its back",
	"frill": "a frill fanned round its neck",
}
const TAIL_STYLE_WORDS := {
	"long": "a long whip of a tail", "plume": "a thick plumed tail", "curl": "a tail curled over its back",
	"fox": "seven tails fanned out like a fox spirit's",
}
const WING_STYLE_WORDS := {
	"feather": "feathered wings", "bat": "bat-like wings of skin", "insect": "thin insect wings",
	"finwing": "small fin-like wings",
}

static var _parts := {}
static var _sheets := {}


# Opt in to the neutral motion study while the other Mantis traits are in progress.
static var preview_mantis := OS.get_cmdline_user_args().has("--mantis-motion")


static func has_art(base_id: String) -> bool:
	return not sheet("mantis_motion" if preview_mantis and base_id == "mantis" else base_id).is_empty()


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
	if preview_mantis and base_id == "mantis":
		var arms: Array = b.mantis_arms()
		if arms.has("arm_left"):
			arms.append("arm_left_front")
		return {"body": "mantis_motion", "material": "natural", "parts": arms,
			"eyes": "", "mouth": false, "patterns": {}, "translucent": false,
			"scale": float(b.scale_f), "missing": b.extra_ids + b.aspect_ids}
	var sh := sheet(base_id)
	var g := RandomNumberGenerator.new()
	g.seed = int(b.seed_value) * 7919 + 17
	# Every material word the beast has, strongest first: made-of aspects, its covering, then
	# its element. The first is the hide; every other one still leaves a mark on it.
	var mats: Array = []
	for am in ASPECT_MATERIAL:
		if b.aspect_ids.has(am[0]) and not mats.has(am[1]):
			mats.append(am[1])
	for k in COVER_MATERIAL:
		if b.look.get(k, false) and not mats.has(COVER_MATERIAL[k]):
			mats.append(COVER_MATERIAL[k])
	var natural: String = NATURAL[g.randi() % NATURAL.size()]
	var use_element := g.randf() < 0.55
	var el_mat: String = ELEMENT_MATERIAL.get(b.element_id, "")
	if mats.is_empty() and not use_element:
		mats.append(natural)
	if el_mat != "" and not mats.has(el_mat):
		mats.append(el_mat)
	# The SDF randomizer quarantines these textures. Do the same for the old
	# layered fallback while a Season's real SDF monster is still rendering.
	if base_id == "serpent":
		mats = mats.filter(func(m): return m not in ["thicket", "vampire"])
	if mats.is_empty():
		mats.append("natural")
	var mat: String = mats[0]
	var marks: Array = mats.slice(1)
	var table: Dictionary = sh.get("materials", {})
	var info := func(m: String) -> Dictionary:
		return table.get(m, {})
	var surface: String = info.call(mat).get("surface", "")
	var filler := mat
	for m in marks:
		if info.call(m).get("fills", false):
			filler = m
			break
	var overlays: Array = []
	for m in mats:
		var key := "overlays" if m == mat else "mark_overlays"
		for o in info.call(m).get(key, info.call(m).get("overlays", [])):
			if base_id != "serpent" or o not in ["ovl_moss", "ovl_veins"]:
				overlays.append([o, m])
	var flames: bool = mats.has("burning")
	# A losing material with nothing of its own to show colours a pattern instead.
	var tinted: Array = marks.filter(func(m): return m != "ghost" and info.call(m).get("overlays", []).is_empty())
	# Patterns: which shape of each, rolled from the beast's own seed so a returning beast keeps
	# its markings. A pattern that carries a losing material is always there (stripes first,
	# then spots, then the belly).
	var sets: Dictionary = sh.get("patterns", {})
	var patterns := {}
	var roll := {"belly": 0.7, "stripes": 0.45, "spots": 0.3}
	for kind in ["stripes", "spots", "belly"]:
		var shapes: Array = sets.get(kind, [kind])
		var shape: String = shapes[g.randi() % shapes.size()]
		var on := g.randf() < float(roll[kind])
		if kind == "belly" and b.look.get("belly", false):
			on = true
		var m: String = mat
		if not tinted.is_empty():
			m = tinted.pop_front()
			on = true
		if on:
			patterns[kind] = [shape, m]
	var heads: Array = sh.get("heads", [])
	var head: String = heads[g.randi() % heads.size()] if not heads.is_empty() else ""
	# The legacy atlas still couples the hood to the cobra head; match the new
	# 15% independent-hood frequency as closely as this atlas allows.
	if base_id == "serpent" and heads.has("cobra"):
		var non_cobra: Array = heads.filter(func(h): return h != "cobra")
		if not non_cobra.is_empty():
			head = "cobra" if g.randf() < 0.15 else non_cobra[g.randi() % non_cobra.size()]
	# Parts: shown while at least one of their kind is unbroken.
	var parts: Array = []
	# Horn and spine styles come from their own roll so every other roll keeps its result.
	# Antlers are always the branching kind.
	var pg := RandomNumberGenerator.new()
	pg.seed = int(b.seed_value) * 104729 + 7
	var horn_styles: Array = sh.get("horn_styles", [])
	var spine_styles: Array = sh.get("spine_styles", [])
	var horn_style: String = horn_styles[pg.randi() % horn_styles.size()] if not horn_styles.is_empty() else ""
	var spine_style: String = spine_styles[pg.randi() % spine_styles.size()] if not spine_styles.is_empty() else ""
	var wing_styles: Array = sh.get("wing_styles", [])
	var wing_style: String = wing_styles[pg.randi() % wing_styles.size()] if not wing_styles.is_empty() else ""
	if b.look.get("antlers", false) and horn_styles.has("branch"):
		horn_style = "branch"
	var horns: int = b.total("horn")
	if horns > 0 and b.intact("horn") > 0:
		parts.append(("horn" if horns == 1 else "horns") + ("_" + horn_style if horn_style != "" else ""))
	if b.total("spines") > 0 and b.intact("spines") > 0:
		parts.append("spines" + ("_" + spine_style if spine_style != "" else ""))
	if wing_style != "" and b.total("wing") > 0 and b.intact("wing") > 0:
		parts.append("wings_" + wing_style)
	if sh.get("layers", []).has("mane") and b.total("mane") > 0 and b.intact("mane") > 0:
		parts.append("mane")
	# Tail style: its own roll, so every earlier roll keeps its result. The fan of seven is
	# only for a Seven-Tailed beast and is never rolled. A tail shows while any tail is whole.
	var tail := ""
	var tail_styles: Array = sh.get("tail_styles", []).filter(func(t): return t != "fox")
	if not tail_styles.is_empty() and b.total("tail") > 0 and b.intact("tail") > 0:
		var tg := RandomNumberGenerator.new()
		tg.seed = int(b.seed_value) * 104729 + 11
		tail = "tail_" + ("fox" if b.look.get("fox_tails", false) else tail_styles[tg.randi() % tail_styles.size()])
	var eyes := ""
	var n_eyes: int = b.total("eye")
	if n_eyes > 0 and b.intact("eye") > 0:
		eyes = "eyes_1" if n_eyes == 1 else ("eyes_2" if n_eyes == 2 else ("eyes_3" if n_eyes < 6 else "eyes_6"))
	# Eye style, rolled last so earlier rolls keep their old results. The beast's element
	# makes its own eye style five times as likely.
	var eg := RandomNumberGenerator.new()
	eg.seed = int(b.seed_value) * 104729 + 3
	var styles: Array = NATURAL_EYES + ELEMENT_EYES
	var weights: Array = []
	var own: String = ELEMENT_EYE.get(b.element_id, "")
	for st in styles:
		weights.append(3.0 if NATURAL_EYES.has(st) else (5.0 if st == own else 1.0))
	var eye_style: String = styles[eg.rand_weighted(PackedFloat32Array(weights))]
	var missing: Array = []
	var drawn: Array = DRAWN.get(base_id, [])
	for k in b.extra_ids + b.aspect_ids:
		if not drawn.has(k) and not ASPECT_MATERIAL.any(func(am): return am[0] == k):
			missing.append(k)
	return {
		"body": base_id, "material": mat, "marks": marks, "flames": flames, "head": head,
		"surface": surface, "filler": filler, "overlays": overlays,
		"decor": patterns.keys(), "patterns": patterns, "parts": parts, "eyes": eyes, "eye_style": eye_style,
		"horn_style": horn_style if horns > 0 else "", "spine_style": spine_style if b.total("spines") > 0 else "",
		"wing_style": wing_style if b.total("wing") > 0 else "", "tail": tail,
		"mouth": not b.look.get("no_organics", false),
		"translucent": b.look.get("translucent", false) or mats.has("ghost"),
		"scale": float(b.scale_f), "missing": missing,
	}


## [[layer, palette row], ...] in the sheet's draw order.
static func layers_of(look: Dictionary) -> Array:
	var sh := sheet(look["body"])
	if sh.is_empty():
		return []
	var mat: String = look["material"]
	var head: String = look.get("head", "")
	var head_parts: Array = sh.get("head_parts", [])
	var on_head := func(part_name: String) -> String:
		return part_name + "__" + head if head != "" else part_name
	var tail: String = look.get("tail", "")
	var tail_looks: Array = sh.get("tail_looks", [])
	var want := {"body": mat}
	if head != "":
		want["head_" + head] = mat
	if tail != "":
		want[tail] = mat
	for kind in look.get("patterns", {}):
		var pm: Array = look["patterns"][kind]
		want[pm[0]] = pm[1]
		if tail != "" and tail_looks.has(pm[0]):
			want[pm[0] + "__" + tail] = pm[1]
	var head_looks: Array = sh.get("head_looks", [])
	var on_both := func(layer: String, m: String) -> void:
		want[layer] = m
		if head != "" and head_looks.has(layer):
			want[layer + "__" + head] = m
		if tail != "" and tail_looks.has(layer):
			want[layer + "__" + tail] = m
	var surface: String = look.get("surface", "")
	if surface != "":
		on_both.call("surf_" + surface, mat)
		on_both.call("cracks_" + surface, look.get("filler", mat))
	for om in look.get("overlays", []):
		on_both.call(om[0], om[1])
	if look.get("flames", false):
		want["flames"] = "burning"
	for p in look["parts"]:
		# Parts that grow from the head have a version per head shape; the rest are one layer.
		var on_the_head: bool = head_parts.has(p) if not head_parts.is_empty() else not (str(p).begins_with("spines") or str(p).begins_with("wings"))
		want[on_head.call(p) if on_the_head else p] = mat
	if look["mouth"]:
		want[on_head.call("mouth")] = mat
		if sh.get("layers", []).has("claws"):
			want["claws"] = mat
	if look["eyes"] != "":
		want[on_head.call(look["eyes"])] = mat
	var out: Array = []
	var bank: RefCounted = DiscipleLook.palettes()
	for L in sh["layers"]:
		if not want.has(L):
			continue
		var row: String = sh["palette_layer"].get(L, L)
		if row == "eyes":
			row = "eyes_" + look.get("eye_style", "slit")
		var pal := "beast/%s/%s" % [want[L], row]
		if not bank.has(pal):
			pal = "beast/natural/%s" % row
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

