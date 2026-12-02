extends RefCounted
## Pieces of the purchased VectoRaith "Medieval Chinese" buildings tileset (32x32 version),
## drawn in place of the plain placeholder shapes. Crops are {sheet rect, size in tiles-high}.

const SHEET := "res://assets/third_party/vectoraith_medieval_chinese/buildings_1_32x32.png"
const WALLS := "res://assets/third_party/vectoraith_medieval_chinese/walls_32x32.png"
const WALL_FACE := Rect2(16, 108, 32, 32)   # plaster wall face from the autotile sheet
const RED_WALL := Rect2(310, 129, 32, 29)   # red wall band with stone plinth, sheet 0
const SHEET0 := "res://assets/third_party/vectoraith_medieval_chinese/buildings_0_32x32.png"
## Flagstone floor tiles in sheet 0 (the "infrastructure" set).
const FLOORS := [Rect2(0, 128, 32, 32), Rect2(32, 128, 32, 32), Rect2(64, 128, 32, 32), Rect2(0, 224, 32, 32)]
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

static var _tex: Texture2D
static var _tex2: Texture2D
static var _walls: Texture2D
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
		if ResourceLoader.exists(WALLS):
			_walls = load(WALLS)
		elif FileAccess.file_exists(WALLS):
			var img3 := Image.load_from_file(WALLS)
			if img3:
				_walls = ImageTexture.create_from_image(img3)
		if ResourceLoader.exists(SHEET2):
			_tex2 = load(SHEET2)
		elif FileAccess.file_exists(SHEET2):
			var img2 := Image.load_from_file(SHEET2)
			if img2:
				_tex2 = ImageTexture.create_from_image(img2)
	return _tex


## A flagstone floor tile; `variant` picks one of a few stones, `tint` colours it for the room.
static func draw_floor(ci: CanvasItem, rect: Rect2, variant: int, tint := Color.WHITE) -> bool:
	texture()
	if _floor_tex == null:
		return false
	ci.draw_texture_rect_region(_floor_tex, rect, FLOORS[posmod(variant, FLOORS.size())], tint)
	return true


## A wall tile drawn from the autotile sheet (plaster face with a dark tiled cap).
static func draw_wall(ci: CanvasItem, rect: Rect2, tint := Color.WHITE) -> bool:
	texture()
	if _floor_tex == null:
		return false
	# The red temple wall with its stone plinth (building kit in sheet 0), one tile high.
	ci.draw_texture_rect_region(_floor_tex, rect, RED_WALL, tint)
	return true


static func texture2() -> Texture2D:
	texture()
	return _tex2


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
