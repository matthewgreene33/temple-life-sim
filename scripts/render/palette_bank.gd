extends RefCounted
## A bank of 16-entry palettes, one row each in a palette texture (disciple-sprites.md §5).
##
## Slot layout (shared with the art generator in assets/tools/):
##   0       empty (never drawn)
##   1       outline
##   2..6    shade ramp, dark to light
##   7       sheen / highlight
##   8..15   fixed per-family colours (eye, lips, trim, hair tie, pin...)
## Colour alpha is glow: 1.0 = an ordinary colour, lower = glows (glow = 1 - alpha).
## "Rule-breaking" palettes (fire, ghost, qi deviation) use that to make any part glow.

const SIZE := 16

## Row names follow the art generator: "skin/<tone>/<eye>", "hair/<colour>", "cloth/<cloth>",
## "material/<name>", "shoes/<colour>", and the rule-breaking "fx/fire", "fx/ghost",
## "fx/jade_statue", "fx/jade_statue_possessed", "fx/bronze_statue", "fx/restless_dead",
## "fx/qi_deviation", "fx/ink_wash", "fx/glow_eyes".

var names: Array[String] = []
var rows: Array[PackedColorArray] = []
var _texture: ImageTexture
var _dirty := true


func has(palette: String) -> bool:
	return names.has(palette)


func row(palette: String) -> int:
	var i := names.find(palette)
	if i < 0:
		push_warning("PaletteBank: no palette named '%s'" % palette)
		return 0
	return i


func count() -> int:
	return names.size()


## Adds or replaces a palette. Missing entries are padded with the last colour.
func add(palette: String, colours: Array) -> int:
	var arr := PackedColorArray()
	arr.resize(SIZE)
	var last := Color(1, 0, 1)
	for i in SIZE:
		if i < colours.size():
			last = colours[i]
		arr[i] = last
	var i := names.find(palette)
	if i >= 0:
		rows[i] = arr
	else:
		names.append(palette)
		rows.append(arr)
		i = names.size() - 1
	_dirty = true
	return i


func colour(palette: String, slot: int) -> Color:
	return rows[row(palette)][clampi(slot, 0, SIZE - 1)]


## Copies a palette with slots overridden: derive("skin_3", "skin_3_ghost", {1: Color.WHITE}).
func derive(from: String, to: String, overrides: Dictionary) -> int:
	var src: Array = Array(rows[row(from)])
	for k in overrides.keys():
		src[int(k)] = overrides[k]
	return add(to, src)


func texture() -> ImageTexture:
	if _dirty or _texture == null:
		var img := Image.create(SIZE, max(1, names.size()), false, Image.FORMAT_RGBA8)
		for y in rows.size():
			for x in SIZE:
				img.set_pixel(x, y, rows[y][x])
		if _texture == null:
			_texture = ImageTexture.create_from_image(img)
		else:
			_texture.set_image(img)
		_dirty = false
	return _texture


## A 256-entry lookup from grey index byte to colour, for CPU baking.
func lut(palette: String) -> PackedColorArray:
	var src := rows[row(palette)]
	var out := PackedColorArray()
	out.resize(256)
	for v in 256:
		out[v] = src[mini(v >> 4, SIZE - 1)]
	return out


# ---------------------------------------------------------------- loading

## Loads palettes.png plus palettes.json from the art generator
## (assets/generated/palettes/). The JSON is {"rows": {name: row}, "glow": {name: [16 x 0..255]}},
## or a plain list of row names. A "glow" list overrides the alpha-encoded glow.
func load_files(png_path: String, json_path: String) -> bool:
	var img: Image = null
	if ResourceLoader.exists(png_path):
		var tex: Texture2D = load(png_path)
		if tex:
			img = tex.get_image()
	if img == null and FileAccess.file_exists(png_path):
		img = Image.load_from_file(png_path)
	if img == null:
		return false
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var entries: Array = []
	var glow_map: Dictionary = {}
	if FileAccess.file_exists(json_path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		if data is Array:
			entries = data
		elif data is Dictionary:
			if data.get("glow") is Dictionary:
				glow_map = data["glow"]
			var named = null
			for key in ["rows", "palettes", "names"]:
				if data.has(key):
					named = data[key]
					break
			if named is Array:
				entries = named
			elif named is Dictionary:
				# {"name": row_index, ...}
				entries.resize(img.get_height())
				for k in named.keys():
					var r := int(named[k])
					if r >= 0 and r < entries.size():
						entries[r] = str(k)
	for y in img.get_height():
		var row_name := "row_%d" % y
		var glow: Array = []
		if y < entries.size() and entries[y] != null:
			var e = entries[y]
			if e is String:
				row_name = e
			elif e is Dictionary:
				row_name = str(e.get("name", row_name))
				glow = e.get("glow", [])
		if glow.is_empty() and glow_map.get(row_name) is Array:
			glow = glow_map[row_name]
		var scale := 1.0
		for g in glow:
			if float(g) > 1.0:
				scale = 1.0 / 255.0
				break
		var cols: Array = []
		for x in mini(SIZE, img.get_width()):
			var c := img.get_pixel(x, y)
			if x < glow.size():
				c.a = 1.0 - float(glow[x]) * scale
			cols.append(c)
		add(row_name, cols)
	return true


# ---------------------------------------------------------------- building ramps

## A pixel-art ramp with hue shifting: shadows lean cool, highlights lean warm.
## Returns 8 colours for slots 0..7 (slot 0 is unused but filled with the outline).
static func ramp(base: Color, hue_shift := 0.06, contrast := 1.0) -> Array:
	var out := []
	var outline := Color.from_hsv(fposmod(base.h + hue_shift * 1.5, 1.0), clampf(base.s * 0.9 + 0.1, 0, 1), clampf(base.v * 0.22, 0.03, 0.2))
	out.append(outline)
	out.append(outline)
	for i in 5:
		var t := (float(i) - 2.0) / 2.0 * contrast   # -1 .. 1
		var h := fposmod(base.h - t * hue_shift, 1.0)
		var s := clampf(base.s * (1.0 - t * 0.18), 0.0, 1.0)
		var v := clampf(base.v * (1.0 + t * 0.32), 0.0, 1.0)
		out.append(Color.from_hsv(h, s, v))
	var top: Color = out[6]
	out.append(Color.from_hsv(fposmod(top.h - hue_shift * 0.5, 1.0), top.s * 0.55, minf(1.0, top.v * 1.12 + 0.06)))
	return out


static func glowing(c: Color, glow: float) -> Color:
	return Color(c.r, c.g, c.b, 1.0 - clampf(glow, 0.0, 1.0))


# The organics (disciple-sprites.md §5): eyes, lips and mouth that make a body look alive.
const EYE := Color(0.08, 0.06, 0.07)
const EYE_WHITE := Color(0.93, 0.91, 0.86)
const LIPS := Color(0.68, 0.32, 0.30)
const MOUTH := Color(0.36, 0.10, 0.10)
const BLUSH := Color(0.86, 0.52, 0.46)
const TEETH := Color(0.95, 0.93, 0.88)

const SKIN_NAMES := ["porcelain", "ivory", "warm", "honey", "olive", "tan", "bronze", "umber"]
const SKINS := [
	Color(0.96, 0.84, 0.72), Color(0.93, 0.78, 0.64), Color(0.88, 0.71, 0.55), Color(0.82, 0.64, 0.47),
	Color(0.74, 0.55, 0.39), Color(0.64, 0.46, 0.32), Color(0.53, 0.37, 0.25), Color(0.42, 0.29, 0.20),
]
const HAIRS := {
	"black": Color(0.14, 0.12, 0.14), "blue_black": Color(0.12, 0.13, 0.20), "dark_brown": Color(0.25, 0.17, 0.12), "brown": Color(0.42, 0.28, 0.17),
	"salt_pepper": Color(0.42, 0.41, 0.42), "grey": Color(0.62, 0.62, 0.63), "white": Color(0.88, 0.87, 0.85),
}
## Rank colours (systems-map §3; final colours still to be decided).
const CLOTH := {
	"outer_grey": Color(0.55, 0.55, 0.52), "inner_ochre": Color(0.72, 0.52, 0.22), "core_saffron": Color(0.90, 0.58, 0.16),
	"elder_red": Color(0.55, 0.14, 0.12), "abbot_gold": Color(0.86, 0.68, 0.22), "novice_brown": Color(0.42, 0.30, 0.20),
	"hall_indigo": Color(0.20, 0.24, 0.52), "hall_jade": Color(0.22, 0.50, 0.38), "hall_crimson": Color(0.70, 0.16, 0.14),
	"hall_plum": Color(0.44, 0.24, 0.52), "hall_sky": Color(0.40, 0.62, 0.80), "hall_umber": Color(0.40, 0.26, 0.16),
	"undyed": Color(0.80, 0.75, 0.64), "dark_cloth": Color(0.16, 0.15, 0.16),
}
const MATERIALS := {
	"wood": Color(0.50, 0.32, 0.18), "bamboo": Color(0.70, 0.66, 0.36), "iron": Color(0.52, 0.54, 0.58),
	"bronze": Color(0.66, 0.46, 0.22), "jade": Color(0.40, 0.72, 0.54), "gold": Color(0.90, 0.72, 0.26),
	"paper": Color(0.92, 0.88, 0.76), "straw": Color(0.80, 0.68, 0.38), "lantern_red": Color(0.80, 0.14, 0.10),
	"stone": Color(0.58, 0.57, 0.53),
}


## The default bank: skins (with organics in slots 8..13), hair, rank and hall cloth,
## materials, and the rule-breaking palettes. The art generator's palettes.png can be
## loaded on top with load_files().
static func defaults() -> RefCounted:
	var bank = load("res://scripts/render/palette_bank.gd").new()
	var organics := [EYE, EYE_WHITE, LIPS, MOUTH, BLUSH, TEETH, EYE, EYE]
	for i in SKINS.size():
		bank.add("skin/%s/dark" % SKIN_NAMES[i], ramp(SKINS[i], 0.045) + organics)
	for k in HAIRS.keys():
		var tie := Color(0.70, 0.16, 0.14)
		bank.add("hair/" + k, ramp(HAIRS[k], 0.05, 0.8) + [tie, Color(0.86, 0.72, 0.30), tie, tie, tie, tie, tie, tie])
	for k in CLOTH.keys():
		var trim := Color(0.86, 0.72, 0.30)
		bank.add("cloth/" + k, ramp(CLOTH[k], 0.05) + [trim, trim.darkened(0.3), trim, trim, trim, trim, trim, trim])
	for k in ["black_cloth", "straw", "brown_leather"]:
		var sc: Color = {"black_cloth": Color(0.16, 0.15, 0.16), "straw": Color(0.80, 0.68, 0.38), "brown_leather": Color(0.45, 0.28, 0.16)}[k]
		var sr: Array = ramp(sc, 0.04)
		bank.add("shoes/" + k, sr + sr)
	for k in MATERIALS.keys():
		var r: Array = ramp(MATERIALS[k], 0.04)
		bank.add("material/" + k, r + r)

	# Rule-breaking palettes. Fire breaks the dark-to-light order: the "shadows" are the
	# brightest and everything glows.
	var fire := [Color(1, 0.95, 0.6), glowing(Color(1.0, 0.95, 0.55), 1.0), glowing(Color(1.0, 0.85, 0.35), 1.0),
		glowing(Color(1.0, 0.62, 0.18), 0.9), glowing(Color(0.95, 0.42, 0.10), 0.8), glowing(Color(0.85, 0.25, 0.06), 0.7),
		glowing(Color(0.70, 0.14, 0.05), 0.6), glowing(Color(1.0, 1.0, 0.85), 1.0)]
	bank.add("fx/fire", fire + fire)
	var ghost := [Color(0.6, 0.8, 1.0), glowing(Color(0.75, 0.92, 1.0), 0.9), glowing(Color(0.62, 0.80, 0.95), 0.6),
		glowing(Color(0.66, 0.84, 0.96), 0.45), glowing(Color(0.72, 0.88, 0.98), 0.35), glowing(Color(0.80, 0.93, 1.0), 0.3),
		glowing(Color(0.88, 0.97, 1.0), 0.3), glowing(Color(1, 1, 1), 0.5)]
	# A ghost is hollow: the organics are removed (eyes go to glowing white).
	bank.add("fx/ghost", ghost + [glowing(Color(0.9, 1, 1), 1.0), glowing(Color(0.9, 1, 1), 0.6)] + ghost.slice(2, 8))
	var jade: Array = ramp(MATERIALS["jade"], 0.03, 1.2)
	bank.add("fx/jade_statue", jade + jade)
	# "Possessed" statue: keeps the organics.
	bank.add("fx/jade_statue_possessed", jade + [glowing(Color(0.9, 0.2, 0.15), 1.0), EYE_WHITE, LIPS, MOUTH, jade[4], TEETH, EYE, EYE])
	var bronze: Array = ramp(MATERIALS["bronze"], 0.03, 1.2)
	bank.add("fx/bronze_statue", bronze + bronze)
	var dead: Array = ramp(Color(0.50, 0.56, 0.46), 0.03)
	bank.add("fx/restless_dead", dead + [Color(0.12, 0.10, 0.08), Color(0.55, 0.58, 0.45), Color(0.32, 0.30, 0.30), Color(0.15, 0.08, 0.08), dead[4], Color(0.7, 0.68, 0.55), EYE, EYE])
	var qi: Array = ramp(Color(0.30, 0.12, 0.12), 0.05)
	qi[7] = glowing(Color(1.0, 0.25, 0.1), 1.0)
	bank.add("fx/qi_deviation", qi + [glowing(Color(1.0, 0.35, 0.1), 1.0), glowing(Color(1.0, 0.6, 0.2), 1.0), glowing(Color(0.9, 0.15, 0.1), 0.8), MOUTH, qi[4], TEETH, EYE, EYE])
	var ink := [Color(0.05, 0.05, 0.05), Color(0.08, 0.08, 0.08), Color(0.22, 0.22, 0.21), Color(0.40, 0.40, 0.38),
		Color(0.60, 0.59, 0.56), Color(0.78, 0.77, 0.73), Color(0.88, 0.86, 0.80), Color(0.95, 0.93, 0.88)]
	bank.add("fx/ink_wash", ink + [Color(0.05, 0.05, 0.05), Color(0.95, 0.93, 0.88), Color(0.3, 0.3, 0.3), Color(0.1, 0.1, 0.1), ink[4], ink[7], ink[0], ink[0]])
	var spirit_eye := glowing(Color(1.0, 0.85, 0.35), 1.0)
	bank.add("fx/glow_eyes", [spirit_eye, spirit_eye])
	return bank
