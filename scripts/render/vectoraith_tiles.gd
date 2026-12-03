extends RefCounted
## Pieces of the purchased VectoRaith "Medieval Chinese" buildings tileset (32x32 version),
## drawn in place of the plain placeholder shapes. Crops are {sheet rect, size in tiles-high}.

const SHEET := "res://assets/third_party/vectoraith_medieval_chinese/buildings_1_32x32.png"
const WALLS := "res://assets/third_party/vectoraith_medieval_chinese/walls_32x32.png"
const WALL_FACE := Rect2(16, 108, 32, 32)   # plaster wall face from the autotile sheet
const RED_COLUMN := Rect2(261, 176, 22, 32)   # the narrow red wall panel for walls running north-south
const WHITE_WALL := Rect2(440, 129, 32, 29)   # plaster wall band with stone plinth, sheet 0
const RED_WALL := Rect2(310, 129, 32, 29)   # red wall band with stone plinth, sheet 0
const SHEET0 := "res://assets/third_party/vectoraith_medieval_chinese/buildings_0_32x32.png"
## Flagstone floor tiles in sheet 0 (the "infrastructure" set).
const FLOORS := [Rect2(0, 128, 32, 32), Rect2(32, 128, 32, 32), Rect2(64, 128, 32, 32), Rect2(0, 224, 32, 32)]
const TERRAINS := "res://assets/third_party/vectoraith_medieval_chinese/terrains_3x3_32x32.png"
## Plain fill tiles (centres of the 3x3 autotile blocks) for each ground type.
const TERRAIN_FILL := {
	"grass": [Rect2(192, 288, 32, 32), Rect2(224, 288, 32, 32), Rect2(192, 320, 32, 32), Rect2(224, 320, 32, 32)],
	"dirt": [Rect2(192, 160, 32, 32), Rect2(224, 160, 32, 32), Rect2(192, 192, 32, 32), Rect2(224, 192, 32, 32)],
	"sand": [Rect2(320, 64, 32, 32), Rect2(192, 32, 32, 32), Rect2(320, 64, 32, 32), Rect2(224, 64, 32, 32)],
	"water": [Rect2(320, 576, 32, 32), Rect2(320, 576, 32, 32), Rect2(320, 832, 32, 32), Rect2(320, 576, 32, 32)],
}
const DOORS := "res://assets/third_party/vectoraith_medieval_chinese/doors_32x32.png"
const DOOR_CROP := Rect2(0, 15, 32, 37)        # left leaf of the closed red double door
const WINDOW_CROP := Rect2(290, 15, 32, 37)    # white lattice window
const SHEET2 := "res://assets/third_party/vectoraith_medieval_chinese/buildings_2_32x32.png"

## name -> [source Rect2i in the sheet, draw offset from the tile's top-left]
const CROPS := {
	"tree": [Rect2i(224, 288, 32, 64), Vector2i(0, -32)],
	"well": [Rect2i(192, 192, 32, 32), Vector2i(0, 0)],
	"lantern": [Rect2i(128, 128, 32, 64), Vector2i(0, -32)],
	"barrel_water": [Rect2i(480, 448, 32, 32), Vector2i(0, 0)],
	# sheet 2: gate arch and guardian lions
	"gate_arch": [Rect2i(352, 128, 160, 124), Vector2i(-64, -96), 2],
	"lion_l": [Rect2i(288, 40, 32, 56), Vector2i(0, -24), 2],
	"lion_r": [Rect2i(320, 40, 32, 56), Vector2i(0, -24), 2],
}

## Free-standing props (sheet 1 unless marked 2): name -> [sheet, source rect].
const PROPS := {
	"bench": [1, Rect2i(66, 4, 60, 26)], "signboard": [1, Rect2i(192, 74, 64, 52)], "lantern_post": [1, Rect2i(166, 128, 18, 94)],
	"stele": [1, Rect2i(158, 150, 34, 50)], "jar": [1, Rect2i(352, 222, 34, 34)], "barrel": [1, Rect2i(418, 222, 30, 34)],
	"hedge": [1, Rect2i(448, 224, 64, 32)], "banner": [1, Rect2i(160, 326, 64, 90)], "crates": [1, Rect2i(224, 384, 32, 64)],
	"signpost": [1, Rect2i(482, 350, 26, 32)], "bush": [1, Rect2i(224, 288, 32, 32)],
	"big_tree": [2, Rect2i(26, 256, 76, 86)], "guardian": [2, Rect2i(354, 14, 28, 50)], "cart": [2, Rect2i(164, 354, 90, 62)],
	"hay": [2, Rect2i(190, 478, 62, 34)],
	# sheet 0: low stone fence, and a lantern string between two red posts (anchored at its left post)
	"fence": [0, Rect2i(432, 320, 32, 20)],
	"chest": [1, Rect2i(134, 42, 52, 50)],
	"logs": [1, Rect2i(480, 66, 32, 30)], "branches": [1, Rect2i(480, 100, 32, 26)],
	"urn": [4, Rect2i(416, 240, 34, 46)], "bench_half": [1, Rect2i(66, 4, 32, 26)],
	# sheets 4 and 5: a gold-roofed shrine, stone urns, and the five-storey pagoda (drawn at half size)
	"shrine": [4, Rect2i(416, 0, 66, 150), "", 0.6],
	"urns": [4, Rect2i(416, 240, 66, 46)],
	"pagoda": [5, Rect2i(352, 45, 160, 467), "", 0.5],
	"lantern_string": [0, Rect2i(364, 400, 136, 50), "left"],
}
const BRIDGE := Rect2(0, 366, 160, 25)   # stone arch bridge, sheet 0

static var _tex: Texture2D
static var _tex2: Texture2D
static var _tex4: Texture2D
static var _tex5: Texture2D
static var _walls: Texture2D
static var _doors: Texture2D
static var _terrain_tex: Texture2D
static var _floor_tex: Texture2D
static var _tried := false


static func texture() -> Texture2D:
	if not _tried:
		_tried = true
		if ResourceLoader.exists(SHEET):
			_tex = load(SHEET)
		elif FileAccess.file_exists(SHEET):
			var img := Image.load_from_file(SHEET)
			if img:
				_tex = ImageTexture.create_from_image(img)
		if ResourceLoader.exists(SHEET0):
			_floor_tex = load(SHEET0)
		elif FileAccess.file_exists(SHEET0):
			var img0 := Image.load_from_file(SHEET0)
			if img0:
				_floor_tex = ImageTexture.create_from_image(img0)
		if ResourceLoader.exists(TERRAINS):
			_terrain_tex = load(TERRAINS)
		elif FileAccess.file_exists(TERRAINS):
			var imgt := Image.load_from_file(TERRAINS)
			if imgt:
				_terrain_tex = ImageTexture.create_from_image(imgt)
		if ResourceLoader.exists(DOORS):
			_doors = load(DOORS)
		elif FileAccess.file_exists(DOORS):
			var imgd := Image.load_from_file(DOORS)
			if imgd:
				_doors = ImageTexture.create_from_image(imgd)
		if ResourceLoader.exists(WALLS):
			_walls = load(WALLS)
		elif FileAccess.file_exists(WALLS):
			var img3 := Image.load_from_file(WALLS)
			if img3:
				_walls = ImageTexture.create_from_image(img3)
		_tex4 = _load_sheet("res://assets/third_party/vectoraith_medieval_chinese/buildings_4_32x32.png")
		_tex5 = _load_sheet("res://assets/third_party/vectoraith_medieval_chinese/buildings_5_32x32.png")
		if ResourceLoader.exists(SHEET2):
			_tex2 = load(SHEET2)
		elif FileAccess.file_exists(SHEET2):
			var img2 := Image.load_from_file(SHEET2)
			if img2:
				_tex2 = ImageTexture.create_from_image(img2)
	return _tex


## One facade piece of a building front: "wall" (red panel), "window" or "door".
static func draw_facade_piece(ci: CanvasItem, piece: String, rect: Rect2, tint := Color.WHITE) -> bool:
	texture()
	match piece:
		"wall", "wall_red":
			if _floor_tex == null:
				return false
			ci.draw_texture_rect_region(_floor_tex, rect, RED_WALL, tint)
		"wall_white":
			if _floor_tex == null:
				return false
			ci.draw_texture_rect_region(_floor_tex, rect, WHITE_WALL, tint)
		"window":
			if _doors == null:
				return false
			ci.draw_texture_rect_region(_doors, rect, WINDOW_CROP, tint)
		"door":
			if _doors == null:
				return false
			ci.draw_texture_rect_region(_doors, rect, DOOR_CROP, tint)
	return true


## A plain ground tile of the given type ("grass", "dirt", "sand", "water").
static func draw_terrain(ci: CanvasItem, rect: Rect2, kind: String, variant: int, tint := Color.WHITE) -> bool:
	texture()
	if _terrain_tex == null or not TERRAIN_FILL.has(kind):
		return false
	var opts: Array = TERRAIN_FILL[kind]
	ci.draw_texture_rect_region(_terrain_tex, rect, opts[posmod(variant, opts.size())], tint)
	return true


## A flagstone floor tile; `variant` picks one of a few stones, `tint` colours it for the room.
static func draw_floor(ci: CanvasItem, rect: Rect2, variant: int, tint := Color.WHITE) -> bool:
	texture()
	if _floor_tex == null:
		return false
	ci.draw_texture_rect_region(_floor_tex, rect, FLOORS[posmod(variant, FLOORS.size())], tint)
	return true


## A wall tile drawn from the autotile sheet (plaster face with a dark tiled cap).
static func draw_wall(ci: CanvasItem, rect: Rect2, tint := Color.WHITE, vertical := false) -> bool:
	texture()
	if _floor_tex == null:
		return false
	# The red temple wall with its stone plinth (building kit in sheet 0), one tile high.
	ci.draw_texture_rect_region(_floor_tex, rect, RED_COLUMN if vertical else RED_WALL, tint)
	return true


static func texture2() -> Texture2D:
	texture()
	return _tex2


## A stone bridge stretched over `rect` (world pixels).
static func draw_bridge(ci: CanvasItem, rect: Rect2) -> bool:
	texture()
	if _floor_tex == null:
		return false
	ci.draw_texture_rect_region(_floor_tex, rect, BRIDGE)
	return true


## Any building sheet 0-7 by number (cached).
static var _sheet_cache := {}


static func sheet_texture(n: int) -> Texture2D:
	texture()
	match n:
		0:
			return _floor_tex
		1:
			return _tex
		2:
			return _tex2
		4:
			return _tex4
		5:
			return _tex5
	if not _sheet_cache.has(n):
		_sheet_cache[n] = _load_sheet("res://assets/third_party/vectoraith_medieval_chinese/buildings_%d_32x32.png" % n)
	return _sheet_cache[n]


static func _load_sheet(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			return ImageTexture.create_from_image(img)
	return null


static var _ponds := {}


## The pack's animated pond sprites (stone rim, lily pads): 3x3, 5x4 and 5x5 tiles. 3 frames across,
## 4 rows of water variants. `rect` is where it goes in world pixels; it must match one of those sizes.
static func draw_pond(ci: CanvasItem, rect: Rect2, frame: int, variant: int) -> bool:
	# Nearest of the pack's three pond shapes; other sizes are stretched a little to fit.
	var w: float = rect.size.x / 32.0
	var h: float = rect.size.y / 32.0
	var best := "pond_5x5"
	var best_d := 1e9
	for opt in [["pond_3x3", 3.0, 3.0], ["pond_5x4", 5.0, 4.0], ["pond_5x5", 5.0, 5.0]]:
		var dd: float = absf(w - float(opt[1])) + absf(h - float(opt[2]))
		if dd < best_d:
			best_d = dd
			best = opt[0]
	var file: String = best
	if not _ponds.has(file):
		_ponds[file] = _load_sheet("res://assets/third_party/vectoraith_medieval_chinese/%s.png" % file)
	var tx: Texture2D = _ponds[file]
	if tx == null:
		return false
	var cw: float = tx.get_width() / 3.0
	var ch: float = tx.get_height() / 4.0
	var src := Rect2(Vector2(posmod(frame, 3) * cw, posmod(variant, 4) * ch), Vector2(cw, ch))
	ci.draw_texture_rect_region(tx, rect, src)
	return true


static func has_prop(name: String) -> bool:
	texture()
	return PROPS.has(name) and _tex != null


## Draws a prop standing on the tile whose top-left is `tile_pos`: centred, resting on the tile's bottom edge.
static func draw_prop(ci: CanvasItem, name: String, tile_pos: Vector2, tint := Color.WHITE, tile := 32.0) -> bool:
	if not has_prop(name):
		return false
	var p: Array = PROPS[name]
	var src: Rect2i = p[1]
	var tx: Texture2D = _tex
	match int(p[0]):
		0:
			tx = _floor_tex
		2:
			tx = _tex2
		4:
			tx = _tex4
		5:
			tx = _tex5
	if tx == null:
		return false
	var sc: float = float(p[3]) if p.size() > 3 else 1.0
	var size := Vector2(src.size) * sc
	var pos := tile_pos + Vector2((tile - size.x) * 0.5, tile - size.y)
	if p.size() > 2 and p[2] == "left":
		pos = tile_pos + Vector2(tile * 0.5 - 6.0, tile - size.y)
	ci.draw_texture_rect_region(tx, Rect2(pos, size), Rect2(src), tint)
	return true


## Where draw_prop puts a prop, as [sheet texture, screen rect, source rect], or [] if it can't draw.
static func prop_rect(name: String, tile_pos: Vector2, tile := 32.0) -> Array:
	if not has_prop(name):
		return []
	var p: Array = PROPS[name]
	var src: Rect2i = p[1]
	var tx: Texture2D = {0: _floor_tex, 2: _tex2, 4: _tex4, 5: _tex5}.get(int(p[0]), _tex)
	var sc: float = float(p[3]) if p.size() > 3 else 1.0
	var size := Vector2(src.size) * sc
	var pos := tile_pos + Vector2((tile - size.x) * 0.5, tile - size.y)
	if p.size() > 2 and p[2] == "left":
		pos = tile_pos + Vector2(tile * 0.5 - 6.0, tile - size.y)
	return [tx, Rect2(pos, size), src]


## Where draw() puts a crop, in the same shape as prop_rect().
static func crop_rect(name: String, tile_pos: Vector2) -> Array:
	if not has(name):
		return []
	var c: Array = CROPS[name]
	var src: Rect2i = c[0]
	var tx: Texture2D = _tex2 if c.size() > 2 and int(c[2]) == 2 else _tex
	return [tx, Rect2(tile_pos + Vector2(c[1]), Vector2(src.size)), src]


static var _hit_images := {}   # Texture2D -> Image, for click tests

## True if `point` (in the same space as the rect) lands on a drawn, non-transparent pixel.
static func hits(r: Array, point: Vector2) -> bool:
	if r.is_empty() or not r[1].has_point(point):
		return false
	var tx: Texture2D = r[0]
	if tx == null:
		return true
	if not _hit_images.has(tx):
		_hit_images[tx] = tx.get_image()
	var img: Image = _hit_images[tx]
	if img == null:
		return true
	var rect: Rect2 = r[1]
	var src: Rect2i = r[2]
	var u := (point - rect.position) / rect.size
	var px := Vector2i(src.position.x + int(u.x * src.size.x), src.position.y + int(u.y * src.size.y))
	px = px.clamp(Vector2i.ZERO, Vector2i(img.get_width() - 1, img.get_height() - 1))
	return img.get_pixelv(px).a > 0.2


static func has(name: String) -> bool:
	return CROPS.has(name) and texture() != null


## Draws the crop with its tile's top-left at `tile_pos` (world pixels). Returns false if absent.
static func draw(ci: CanvasItem, name: String, tile_pos: Vector2, modulate := Color.WHITE) -> bool:
	if not has(name):
		return false
	var c: Array = CROPS[name]
	var src: Rect2i = c[0]
	var off: Vector2i = c[1]
	var tx: Texture2D = _tex2 if c.size() > 2 and int(c[2]) == 2 else _tex
	if tx == null:
		return false
	ci.draw_texture_rect_region(tx, Rect2(tile_pos + Vector2(off), Vector2(src.size)), Rect2(src), modulate)
	return true
