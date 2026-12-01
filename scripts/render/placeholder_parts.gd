extends RefCounted
## Code-drawn stand-in parts in the art generator's sheet format (grey index, 32x48 cells,
## 8 rows: idle down/left/right/up x4, walk down/left/right/up x6). Lets the HD-2D pipeline
## run and be tested when assets/generated/ isn't present. Real parts come from
## assets/generated/disciples/<body>/ via SpriteSheet.load_part().
##
## Parts: body, legwear, shoes, robe, sash, face, hair_<topknot|long|buns|shaved>, back_sword,
## glow_eyes (an emission-only "live" layer for yaoguai tells and qi).

const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const NormalMapGen = preload("res://scripts/render/normal_map_gen.gd")

const CELL := Vector2i(32, 48)
const COLS := 6
const ROWS := 8
const PARTS := ["body", "legwear", "shoes", "robe", "sash", "face", "hair_topknot", "hair_long",
	"hair_buns", "hair_shaved", "back_sword", "glow_eyes"]

static var _cache := {}


static func part(part_name: String) -> Dictionary:
	if _cache.has(part_name):
		return _cache[part_name]
	var img := Image.create(CELL.x * COLS, CELL.y * ROWS, false, Image.FORMAT_RGBA8)
	var facings := ["down", "left", "right", "up"]
	for row in ROWS:
		var walk := row >= 4
		var f: String = facings[row % 4]
		var frames := 6 if walk else 4
		for col in frames:
			var mask := {}
			var detail := {}
			_draw(part_name, f, walk, col, mask, detail)
			_shade(img, Vector2i(col * CELL.x, row * CELL.y), mask, detail)
	var index := ImageTexture.create_from_image(img)
	var normal := ImageTexture.create_from_image(NormalMapGen.generate(img, 3.0, 2.0))
	var emission: Texture2D = null
	if part_name == "glow_eyes":
		var e: Image = img.duplicate()
		for y in e.get_height():
			for x in e.get_width():
				if e.get_pixel(x, y).a > 0.5:
					e.set_pixel(x, y, Color(1, 1, 1, 1))
		emission = ImageTexture.create_from_image(e)
	var p := SpriteSheet.make_part(part_name, index, normal, emission, SpriteSheet.default_layout())
	_cache[part_name] = p
	return p


# Pose for one frame: body bob and leg/arm swing.
static func _pose(walk: bool, frame: int) -> Dictionary:
	if walk:
		var phase := float(frame) / 6.0 * TAU
		return {"bob": 1 if frame % 3 == 1 else 0, "swing": int(round(sin(phase) * 2.0))}
	return {"bob": 1 if frame >= 2 else 0, "swing": 0}


static func _rect(mask: Dictionary, x0: int, y0: int, w: int, h: int, v := 1) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			if x >= 0 and y >= 0 and x < CELL.x and y < CELL.y:
				mask[Vector2i(x, y)] = v


static func _ellipse(mask: Dictionary, cx: float, cy: float, rx: float, ry: float, v := 1) -> void:
	for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0 and x >= 0 and y >= 0 and x < CELL.x and y < CELL.y:
				mask[Vector2i(x, y)] = v


## Fills mask (pixels of the part) and detail (pixel -> fixed slot, drawn over the shading).
static func _draw(p: String, f: String, walk: bool, frame: int, mask: Dictionary, detail: Dictionary) -> void:
	var pose := _pose(walk, frame)
	var b: int = pose["bob"]
	var s: int = pose["swing"]
	var side := f == "left" or f == "right"
	var dirx := -1 if f == "left" else 1
	var top := 4 + b            # top of head
	match p:
		"body":
			_ellipse(mask, 16, top + 8, 6.5, 7.5)                 # head
			_rect(mask, 14, top + 15, 4, 3)                      # neck
			var tw := 8 if side else 12
			_rect(mask, 16 - tw / 2, top + 18, tw, 15)           # torso
			if side:
				_rect(mask, 15 + s, top + 19, 3, 12)             # one arm
			else:
				_rect(mask, 16 - tw / 2 - 3, top + 19 - s, 3, 12)
				_rect(mask, 16 + tw / 2, top + 19 + s, 3, 12)
			_legs(mask, side, s, b, 3)
		"legwear":
			_legs(mask, side, s, b, 3, 2)
		"shoes":
			if side:
				_rect(mask, 13 + s * dirx, 44, 5, 3)
				_rect(mask, 15 - s * dirx, 44, 5, 3)
			else:
				_rect(mask, 12, 44 - maxi(0, s), 4, 3)
				_rect(mask, 17, 44 - maxi(0, -s), 4, 3)
		"robe":
			var tw2 := 10 if side else 14
			for y in range(top + 17, 41):
				var flare := (y - (top + 17)) / 6
				_rect(mask, 16 - tw2 / 2 - flare, y, tw2 + flare * 2, 1)
			if side:
				_rect(mask, 14 + s, top + 18, 5, 10)
			else:
				_rect(mask, 16 - tw2 / 2 - 4, top + 18 - s, 4, 11)
				_rect(mask, 16 + tw2 / 2, top + 18 + s, 4, 11)
			# collar trim (slot 8)
			if f == "down":
				for i in 5:
					detail[Vector2i(14 + i, top + 17 + mini(i, 4 - i))] = 8
		"sash":
			var tw3 := 10 if side else 14
			_rect(mask, 16 - tw3 / 2, top + 28, tw3, 3)
			if not side:
				_rect(mask, 18, top + 31, 2, 4)
		"face":
			if f == "down":
				detail[Vector2i(13, top + 9)] = 8
				detail[Vector2i(13, top + 10)] = 8
				detail[Vector2i(19, top + 9)] = 8
				detail[Vector2i(19, top + 10)] = 8
				detail[Vector2i(16, top + 13)] = 10
				detail[Vector2i(17, top + 13)] = 10
				for k in detail.keys():
					mask[k] = 1
			elif side:
				var ex := 16 + 4 * dirx
				detail[Vector2i(ex, top + 9)] = 8
				detail[Vector2i(ex, top + 10)] = 8
				detail[Vector2i(16 + 5 * dirx, top + 13)] = 10
				for k in detail.keys():
					mask[k] = 1
		"hair_topknot", "hair_long", "hair_buns":
			_ellipse(mask, 16, top + 5, 7.0, 4.5)
			if f == "up":
				_ellipse(mask, 16, top + 8, 7.0, 7.0)
			elif side:
				_rect(mask, 16 - 6 * dirx - (2 if dirx > 0 else 0), top + 4, 4, 8)
			if p == "hair_topknot":
				_ellipse(mask, 16, top, 2.5, 2.5)
				detail[Vector2i(16, top + 2)] = 8
			elif p == "hair_long":
				if f == "up":
					_rect(mask, 11, top + 8, 10, 16)
				elif side:
					_rect(mask, 16 - 5 * dirx - 2, top + 8, 4, 14)
				else:
					_rect(mask, 9, top + 6, 2, 12)
					_rect(mask, 21, top + 6, 2, 12)
			else:
				_ellipse(mask, 10, top + 2, 3, 3)
				_ellipse(mask, 22, top + 2, 3, 3)
		"hair_shaved":
			_ellipse(mask, 16, top + 4, 6.0, 3.0)
			if f == "down":
				for d in [Vector2i(14, top + 2), Vector2i(16, top + 2), Vector2i(18, top + 2)]:
					detail[d] = 8
		"back_sword":
			for i in 22:
				var x := 9 + i * 14 / 22
				var y := top + 12 + i
				if side:
					x = 16 - 4 * dirx + (i % 2)
				mask[Vector2i(x, y)] = 1
				mask[Vector2i(x + 1, y)] = 1
			_rect(mask, 7, top + 10, 4, 4)
			for k in [Vector2i(7, top + 10), Vector2i(8, top + 11), Vector2i(9, top + 12), Vector2i(10, top + 13)]:
				detail[k] = 9
		"glow_eyes":
			if f == "down":
				for k in [Vector2i(13, top + 9), Vector2i(19, top + 9)]:
					mask[k] = 1
					detail[k] = 7
			elif side:
				var k2 := Vector2i(16 + 4 * dirx, top + 9)
				mask[k2] = 1
				detail[k2] = 7


static func _legs(mask: Dictionary, side: bool, s: int, b: int, w: int, inset := 0) -> void:
	var hip := 35 + b
	if side:
		_rect(mask, 14 + s, hip, w, 45 - hip)
		_rect(mask, 16 - s, hip, w, 45 - hip)
	else:
		_rect(mask, 12 + inset / 2, hip, w + 1, 45 - hip - maxi(0, s))
		_rect(mask, 17, hip, w + 1, 45 - hip - maxi(0, -s))


## Paints a mask into the sheet with the shared slot layout: 1 outline, 2..6 shade
## (lit from the upper left), 7 sheen, details at fixed slots.
static func _shade(img: Image, origin: Vector2i, mask: Dictionary, detail: Dictionary) -> void:
	if mask.is_empty():
		return
	var minx := 99
	var maxx := -1
	for k in mask.keys():
		minx = mini(minx, k.x)
		maxx = maxi(maxx, k.x)
	var span := maxf(1.0, float(maxx - minx))
	for k in mask.keys():
		var slot: int
		if detail.has(k):
			slot = detail[k]
		else:
			var edge := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not mask.has(k + d):
					edge = true
					break
			if edge:
				slot = 1
			else:
				var t := float(k.x - minx) / span          # 0 = left (lit) .. 1 = right
				slot = 6 - int(round(t * 3.0))
				if not mask.has(k + Vector2i(0, 2)):
					slot -= 1                               # undersides darker
				if not mask.has(k + Vector2i(0, -2)) and t < 0.5:
					slot = 7                                # top-left sheen
				slot = clampi(slot, 2, 7)
		var v := slot * 16 + 8
		img.set_pixel(origin.x + k.x, origin.y + k.y, Color8(v, v, v, 255))
