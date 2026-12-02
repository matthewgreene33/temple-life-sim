extends Node2D
## The world outside the temple walls, drawn once behind the map: grass and mountain ground, the
## road down from the Mountain Gate lined with village buildings (two-storey shops, a fishing
## market, stalls), a river crossed by a stone bridge, boats, and woods. All of it comes from the
## tileset; the shape of it is seeded by the season so no two temples sit in the same valley.

const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")

## Large building crops: [sheet, rect]. Two-storey houses (sheet 3), fishing village (sheet 6).
const BUILDINGS := [
	[3, Rect2i(36, 8, 152, 226)], [3, Rect2i(262, 8, 186, 232)], [3, Rect2i(3, 262, 156, 246)], [3, Rect2i(262, 262, 216, 248)],
	[6, Rect2i(3, 40, 156, 190)], [6, Rect2i(258, 5, 160, 225)],
	[7, Rect2i(2, 65, 222, 232)], [7, Rect2i(288, 65, 222, 232)], [7, Rect2i(2, 312, 222, 198)], [7, Rect2i(290, 345, 222, 166)],
]
## The Mother Temple's palace (sheet 4) and the border fortress (sheet 5) on the far mountainsides.
const PALACE := [4, Rect2i(0, 28, 400, 484)]
const FORTRESS := [5, Rect2i(0, 8, 352, 504)]
const SMALL := [
	[6, Rect2i(258, 232, 100, 150)], [6, Rect2i(420, 190, 90, 60)], [6, Rect2i(420, 320, 90, 60)], [6, Rect2i(420, 452, 90, 56)],
]
const BOAT := [6, Rect2i(258, 396, 128, 50)]

var sim
var map


func _ready() -> void:
	z_index = -1


func setup(s) -> void:
	sim = s
	map = s.map
	queue_redraw()


func _upright(pos_bottom_center: Vector2) -> void:
	draw_set_transform(pos_bottom_center, 0.0, Vector2(1.0, 1.0 / map.OBLIQUE_Y))


func _plain() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _blit(sheet: int, src: Rect2i, bottom_center: Vector2, scale: float, tint := Color.WHITE) -> void:
	var tx: Texture2D = VectoraithTiles.sheet_texture(sheet)
	if tx == null:
		return
	var size := Vector2(src.size) * scale
	_upright(bottom_center)
	draw_texture_rect_region(tx, Rect2(Vector2(-size.x * 0.5, -size.y), size), Rect2(src), tint)
	_plain()


func _draw() -> void:
	if map == null or sim == null:
		return
	var T: int = map.TILE
	var rng := RandomNumberGenerator.new()
	rng.seed = sim.season_seed * 31 + 7
	var tw: int = map.temple_w
	var th: int = map.temple_h
	var gate: Vector2i = map.GATE_INSIDE
	var road_x: int = gate.x
	var river_y: int = th + 11
	var x0 := -18
	var x1: int = map.W + 12
	var y0 := -18
	var y1: int = map.H + 10
	var ground := "grass" if map.theme != "dirt" else "dirt"
	# --- ground
	for y in range(y0, y1):
		for x in range(x0, x1):
			if x >= 0 and x < tw and y >= 0 and y < th and map.kind[map.idx(Vector2i(x, y))] != map.ROCK:
				continue   # inside the walls; the mountain in the bays between the temple's blocks is drawn here too
			var r := Rect2(Vector2(x * T, y * T), Vector2(T, T))
			var mountain: bool = y < 0 or x < -2 or x >= tw + 3
			var kind_name := "dirt" if mountain else ground
			var shade := Color(0.78, 0.82, 0.74) if mountain else Color.WHITE
			VectoraithTiles.draw_terrain(self, r, kind_name, (x * 7 + y * 13) % 4, shade)
	# --- river across the valley, with a stone bridge where the road crosses
	for y in range(river_y, river_y + 3):
		for x in range(x0, x1):
			VectoraithTiles.draw_terrain(self, Rect2(Vector2(x * T, y * T), Vector2(T, T)), "water", (x + y) % 4)
	# --- road: flagstones from the gate south
	for y in range(th, y1):
		for dx in range(0, 2):
			VectoraithTiles.draw_floor(self, Rect2(Vector2((road_x + dx) * T, y * T), Vector2(T, T)), (y * 3 + dx) % 4, Color(0.95, 0.92, 0.85))
	VectoraithTiles.draw_bridge(self, Rect2(Vector2((road_x - 1) * T, river_y * T + 28), Vector2(4 * T, 34)))
	# --- village along the road: houses either side, market stalls in front
	var rows := [th + 2, th + 6, th + 15, th + 20, th + 25]
	for ry in rows:
		for side in [-1, 1]:
			var b: Array = BUILDINGS[rng.randi_range(0, BUILDINGS.size() - 1)]
			var src: Rect2i = b[1]
			var sc := 0.72
			var bx: float = (road_x + 1 + side * 6) * T
			var tint := Color(rng.randf_range(0.9, 1.05), rng.randf_range(0.9, 1.05), rng.randf_range(0.9, 1.05))
			_blit(int(b[0]), src, Vector2(bx, (ry + 5) * T), sc, tint)
			if rng.randf() < 0.7:
				var s: Array = SMALL[rng.randi_range(0, SMALL.size() - 1)]
				_blit(int(s[0]), s[1], Vector2((road_x + 1 + side * 3) * T, (ry + 6) * T), 0.7)
	# --- boats on the river
	for i in 3:
		var bx2: float = float(rng.randi_range(-10, tw + 6)) * T
		if absf(bx2 - road_x * T) > 3 * T:
			_blit(int(BOAT[0]), BOAT[1], Vector2(bx2, (river_y + 2) * T), 0.7)
	# --- the Mother Temple's palace on the mountain behind, a border fortress to the east
	_blit(int(PALACE[0]), PALACE[1], Vector2((tw * 0.5) * T, -2.0 * T), 0.5, Color(0.85, 0.88, 0.95))
	_blit(int(FORTRESS[0]), FORTRESS[1], Vector2((tw + 9) * T, (th * 0.5) * T), 0.45, Color(0.88, 0.9, 0.95))
	# --- woods: trees and shrubs on the grass and the mountainside
	# Trees in the bays of mountain the temple's outline wraps around.
	for y in range(1, th - 1):
		for x in range(1, tw - 1):
			if rng.randf() > 0.09:
				continue
			var clear := true
			for dy in range(-1, 3):
				for dx in range(-1, 2):
					var nt := Vector2i(x + dx, y + dy)
					if map.in_bounds(nt) and nt.x < tw and nt.y < th and map.kind[map.idx(nt)] != map.ROCK:
						clear = false
			if clear:
				_blit(1, Rect2i(224, 288, 32, 64), Vector2(x * T + 16, y * T + T), 1.0)
	for i in 170:
		var tx: int = rng.randi_range(x0, x1 - 1)
		var ty: int = rng.randi_range(y0, y1 - 1)
		if tx >= -1 and tx <= tw and ty >= -1 and ty <= th:
			continue
		if absi(tx - road_x) < 9 and ty >= th:
			continue
		if ty >= river_y - 1 and ty <= river_y + 3:
			continue
		var big: bool = rng.randf() < 0.3
		if big:
			_blit(2, Rect2i(26, 256, 76, 86), Vector2(tx * T + 16, ty * T + T), 0.9)
		else:
			_blit(1, Rect2i(224, 288, 32, 64), Vector2(tx * T + 16, ty * T + T), 1.0)
