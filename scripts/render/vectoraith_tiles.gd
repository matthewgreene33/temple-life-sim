extends RefCounted
## Pieces of the purchased VectoRaith "Medieval Chinese" buildings tileset (32x32 version),
## drawn in place of the plain placeholder shapes. Crops are {sheet rect, size in tiles-high}.

const SHEET := "res://assets/third_party/vectoraith_medieval_chinese/buildings_1_32x32.png"

## name -> [source Rect2i in the sheet, draw offset from the tile's top-left]
const CROPS := {
	"tree": [Rect2i(224, 288, 32, 64), Vector2i(0, -32)],
	"well": [Rect2i(192, 192, 32, 32), Vector2i(0, 0)],
	"lantern": [Rect2i(128, 128, 32, 64), Vector2i(0, -32)],
	"barrel_water": [Rect2i(480, 448, 32, 32), Vector2i(0, 0)],
}

static var _tex: Texture2D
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
	return _tex


static func has(name: String) -> bool:
	return CROPS.has(name) and texture() != null


## Draws the crop with its tile's top-left at `tile_pos` (world pixels). Returns false if absent.
static func draw(ci: CanvasItem, name: String, tile_pos: Vector2, modulate := Color.WHITE) -> bool:
	if not has(name):
		return false
	var c: Array = CROPS[name]
	var src: Rect2i = c[0]
	var off: Vector2i = c[1]
	ci.draw_texture_rect_region(_tex, Rect2(tile_pos + Vector2(off), Vector2(src.size)), Rect2(src), modulate)
	return true
