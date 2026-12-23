extends RefCounted
## The temple's furniture and props for the HD-2D diorama, built from simple shapes in a
## Chinese temple style: lacquered wood, bronze, stone, paper and silk.
##
## TempleDiorama calls add(st, what, tile, map) for every object on the map; it returns false
## for things it doesn't know, which then fall back to a plain block. Everything goes into the
## caller's one SurfaceTool, so the whole set of props is still a single mesh.
##
## Tiles are 1 unit; o is the tile's north-west corner on the ground; things face south, toward
## the camera.

# A small palette, shared so the temple reads as one place.
const WOOD := Color(0.47, 0.29, 0.16)
const WOOD_DARK := Color(0.30, 0.18, 0.10)
const WOOD_PALE := Color(0.66, 0.50, 0.32)
const LACQUER := Color(0.66, 0.13, 0.10)
const LACQUER_DARK := Color(0.42, 0.08, 0.07)
const GOLD := Color(0.90, 0.70, 0.26)
const BRONZE := Color(0.42, 0.34, 0.20)
const BRONZE_GREEN := Color(0.30, 0.40, 0.32)
const STONE := Color(0.62, 0.61, 0.58)
const STONE_DARK := Color(0.42, 0.41, 0.40)
const PAPER := Color(0.94, 0.90, 0.80)
const LEAF := Color(0.27, 0.46, 0.22)
const SOIL := Color(0.30, 0.22, 0.15)
const ROOF := Color(0.24, 0.26, 0.30)
const SILKS := [Color(0.20, 0.32, 0.55), Color(0.55, 0.20, 0.18), Color(0.70, 0.55, 0.22), Color(0.26, 0.42, 0.36)]


static func add(st: SurfaceTool, what: String, t: Vector2i, map) -> bool:
	var o := Vector3(t.x, 0, t.y)
	var v := absi(hash(t)) % 4         # a little per-tile variety
	match what:
		"cushion":
			_cyl(st, o + Vector3(0.5, 0, 0.5), 0.30, 0.10, Color(0.86, 0.55, 0.18), 10)
			_cyl(st, o + Vector3(0.5, 0.10, 0.5), 0.22, 0.02, Color(0.95, 0.70, 0.28), 10)
		"seat", "bench", "prop:bench":
			_box(st, o + Vector3(0.05, 0.32, 0.36), Vector3(0.9, 0.07, 0.3), WOOD)
			for x in [0.12, 0.8]:
				_box(st, o + Vector3(x, 0, 0.4), Vector3(0.08, 0.32, 0.22), WOOD_DARK)
		"bed":
			_bed(st, o, SILKS[v], true)
		"cot":
			_bed(st, o, Color(0.62, 0.55, 0.38), false)
		"table":
			_table(st, o, 0.55)
			if v == 0:
				_cyl(st, o + Vector3(0.5, 0.63, 0.45), 0.09, 0.12, Color(0.32, 0.42, 0.48), 8)   # teapot
				_cyl(st, o + Vector3(0.28, 0.63, 0.55), 0.04, 0.05, PAPER, 6)
				_cyl(st, o + Vector3(0.72, 0.63, 0.55), 0.04, 0.05, PAPER, 6)
		"prop:tea_table":
			_table(st, o, 0.42)
			_cyl(st, o + Vector3(0.5, 0.49, 0.45), 0.09, 0.12, Color(0.32, 0.42, 0.48), 8)       # teapot
			for x in [0.26, 0.74]:
				_cyl(st, o + Vector3(x, 0.49, 0.58), 0.04, 0.05, PAPER, 6)
		"desk":
			_table(st, o, 0.38)
			_box(st, o + Vector3(0.25, 0.46, 0.35), Vector3(0.5, 0.01, 0.28), PAPER)           # paper
			_box(st, o + Vector3(0.75, 0.46, 0.35), Vector3(0.1, 0.03, 0.15), Color(0.1, 0.1, 0.1))  # ink stone
			_box(st, o + Vector3(0.12, 0.46, 0.4), Vector3(0.06, 0.06, 0.25), WOOD_DARK)        # brush rest
		"plot":
			_box(st, o + Vector3(0.04, 0, 0.04), Vector3(0.92, 0.10, 0.92), SOIL)
			for r in 3:
				for c in 3:
					_box(st, o + Vector3(0.14 + c * 0.28, 0.10, 0.14 + r * 0.28), Vector3(0.16, 0.10 + 0.04 * ((r + c + v) % 2), 0.16), LEAF.lightened(0.05 * ((r * 3 + c) % 3)))
		"screen":
			for i in 3:
				var x := 0.06 + i * 0.30
				var z := 0.42 + (0.06 if i == 1 else 0.0)
				_box(st, o + Vector3(x, 0, z), Vector3(0.30, 1.25, 0.05), LACQUER_DARK)
				_box(st, o + Vector3(x + 0.04, 0.2, z + 0.05), Vector3(0.22, 0.95, 0.01), PAPER)
				_box(st, o + Vector3(x + 0.08, 0.55, z + 0.06), Vector3(0.14, 0.25, 0.01), Color(0.3, 0.42, 0.32))   # a painted hill
		"chest", "tool_chest":
			_box(st, o + Vector3(0.12, 0, 0.25), Vector3(0.76, 0.42, 0.5), LACQUER if what == "chest" else WOOD)
			_box(st, o + Vector3(0.10, 0.42, 0.23), Vector3(0.80, 0.08, 0.54), LACQUER_DARK if what == "chest" else WOOD_DARK)
			_box(st, o + Vector3(0.44, 0.22, 0.74), Vector3(0.12, 0.14, 0.02), GOLD)
			for x in [0.22, 0.72]:
				_box(st, o + Vector3(x, 0, 0.745), Vector3(0.05, 0.5, 0.01), GOLD.darkened(0.2))
		"shelf", "herb_shelf":
			_shelf(st, o, what == "herb_shelf")
		"broom_cabinet", "herb_cabinet":
			_box(st, o + Vector3(0.08, 0, 0.3), Vector3(0.84, 1.3, 0.45), WOOD)
			_box(st, o + Vector3(0.05, 1.3, 0.27), Vector3(0.9, 0.06, 0.5), WOOD_DARK)
			if what == "herb_cabinet":
				for r in 4:
					for c in 4:
						_box(st, o + Vector3(0.12 + c * 0.2, 0.15 + r * 0.28, 0.75), Vector3(0.16, 0.22, 0.01), WOOD_PALE)
						_box(st, o + Vector3(0.18 + c * 0.2, 0.25 + r * 0.28, 0.76), Vector3(0.04, 0.03, 0.01), GOLD)
			else:
				_box(st, o + Vector3(0.12, 0.1, 0.75), Vector3(0.36, 1.1, 0.01), WOOD_PALE)
				_box(st, o + Vector3(0.52, 0.1, 0.75), Vector3(0.36, 1.1, 0.01), WOOD_PALE)
		"sword_stand":
			_box(st, o + Vector3(0.1, 0, 0.4), Vector3(0.8, 0.1, 0.25), WOOD_DARK)
			for x in [0.14, 0.8]:
				_box(st, o + Vector3(x, 0.1, 0.46), Vector3(0.06, 0.8, 0.1), LACQUER)
			for i in 3:
				_box(st, o + Vector3(0.12, 0.35 + i * 0.18, 0.5), Vector3(0.76, 0.03, 0.03), Color(0.78, 0.80, 0.82))
				_box(st, o + Vector3(0.12, 0.34 + i * 0.18, 0.49), Vector3(0.14, 0.05, 0.05), WOOD_DARK)
		"cane_rack", "tool_rack":
			_box(st, o + Vector3(0.08, 0, 0.55), Vector3(0.84, 0.08, 0.2), WOOD_DARK)
			_box(st, o + Vector3(0.08, 0.9, 0.55), Vector3(0.84, 0.06, 0.08), WOOD_DARK)
			for i in 5:
				_box(st, o + Vector3(0.14 + i * 0.16, 0, 0.6), Vector3(0.04, 1.05 - 0.05 * (i % 2), 0.04), Color(0.64, 0.56, 0.30) if what == "cane_rack" else WOOD_PALE)
		"pillar":
			_box(st, o + Vector3(0.22, 0, 0.22), Vector3(0.56, 0.16, 0.56), STONE)
			_cyl(st, o + Vector3(0.5, 0.16, 0.5), 0.18, 2.0, LACQUER, 10)
			_box(st, o + Vector3(0.26, 2.12, 0.26), Vector3(0.48, 0.12, 0.48), GOLD.darkened(0.15))
		"prop:guardian":
			_guardian_lion(st, o)
		"garden_pavilion":
			_garden_pavilion(st, o, map)
		"paving":
			for k in 4:
				var q := Vector3(0.04 + (k % 2) * 0.47, 0, 0.04 + (k / 2) * 0.47)
				_box(st, o + q, Vector3(0.45, 0.03, 0.45), STONE.darkened(0.04 * ((k + v) % 3)))
		"prop:lantern_post", "lantern":
			_stone_lantern(st, o)
		"woodpile", "lumber":
			for j in 3:
				for i in 3 - j:
					var c := o + Vector3(0.1, 0.1 + j * 0.18, 0.28 + (i + j * 0.5) * 0.2)
					if what == "woodpile":
						_cyl_x(st, c, 0.09, 0.8, WOOD_PALE.darkened(0.08 * ((i + j) % 3)), 7)
					else:
						_box(st, c - Vector3(0, 0.08, 0.08), Vector3(0.8, 0.08, 0.17), WOOD_PALE.darkened(0.06 * i))
		"log":
			_cyl_x(st, o + Vector3(0.05, 0.18, 0.5), 0.18, 0.9, WOOD, 8)
		"prop:barrel":
			_cyl(st, o + Vector3(0.5, 0, 0.5), 0.28, 0.6, WOOD, 10)
			for y in [0.1, 0.48]:
				_cyl(st, o + Vector3(0.5, y, 0.5), 0.295, 0.04, WOOD_DARK, 10)
		"prop:urns", "prop:jar":
			var n := 3 if what == "prop:urns" else 1
			for i in n:
				var c := o + Vector3(0.25 + i * 0.25 if n > 1 else 0.5, 0, 0.5 + (0.12 if i == 1 else 0.0))
				_urn(st, c, 0.16 if n > 1 else 0.24, Color(0.36, 0.26, 0.20).lightened(0.08 * i))
		"prop:crates":
			_box(st, o + Vector3(0.08, 0, 0.3), Vector3(0.5, 0.45, 0.5), WOOD_PALE)
			_box(st, o + Vector3(0.5, 0, 0.42), Vector3(0.42, 0.38, 0.42), WOOD_PALE.darkened(0.1))
			_box(st, o + Vector3(0.18, 0.45, 0.36), Vector3(0.36, 0.32, 0.36), WOOD_PALE.darkened(0.05))
		"prop:hay":
			_box(st, o + Vector3(0.08, 0, 0.25), Vector3(0.84, 0.4, 0.55), Color(0.80, 0.68, 0.34))
			_box(st, o + Vector3(0.2, 0.4, 0.32), Vector3(0.6, 0.3, 0.42), Color(0.86, 0.74, 0.38))
		"prop:fence":
			for i in 5:
				_box(st, o + Vector3(0.05 + i * 0.2, 0, 0.48), Vector3(0.07, 0.7 + 0.05 * (i % 2), 0.07), Color(0.62, 0.58, 0.32))
			for y in [0.25, 0.55]:
				_box(st, o + Vector3(0, y, 0.5), Vector3(1.0, 0.04, 0.04), Color(0.55, 0.50, 0.28))
		"spirit_wall":
			_box(st, o + Vector3(0, 0, 0.3), Vector3(1.0, 0.3, 0.4), STONE_DARK)
			_box(st, o + Vector3(0.02, 0.3, 0.35), Vector3(0.96, 1.5, 0.3), LACQUER)
			_box(st, o + Vector3(0.2, 0.6, 0.65), Vector3(0.6, 0.8, 0.01), GOLD.darkened(0.1))
			_box(st, o + Vector3(-0.08, 1.8, 0.25), Vector3(1.16, 0.15, 0.5), ROOF)
		"statue":
			if map.objects.get(t + Vector2i(-1, 0), "") != "statue":
				_statue(st, o)
		"altar", "small_altar":
			_altar(st, o, what == "altar")
		"stove":
			_box(st, o + Vector3(0.05, 0, 0.1), Vector3(0.9, 0.62, 0.8), Color(0.55, 0.36, 0.28))
			_box(st, o + Vector3(0.02, 0.62, 0.07), Vector3(0.96, 0.06, 0.86), STONE_DARK)
			_cyl(st, o + Vector3(0.3, 0.66, 0.5), 0.17, 0.03, Color(0.08, 0.08, 0.08), 10)
			_cyl(st, o + Vector3(0.7, 0.66, 0.5), 0.17, 0.03, Color(0.08, 0.08, 0.08), 10)
			_box(st, o + Vector3(0.35, 0.12, 0.88), Vector3(0.3, 0.25, 0.03), Color(0.06, 0.04, 0.03))   # fire mouth
			_box(st, o + Vector3(0.78, 0.62, 0.12), Vector3(0.16, 0.9, 0.16), Color(0.50, 0.33, 0.26))  # chimney
		"burner":
			_ding(st, o + Vector3(0.5, 0, 0.5), 0.3)
		"dummy":   # mu ren zhuang: a post man with two arms and a leg, facing the practice tile (east)
			_box(st, o + Vector3(0.22, 0, 0.22), Vector3(0.56, 0.08, 0.56), STONE_DARK)
			_cyl(st, o + Vector3(0.5, 0.08, 0.5), 0.15, 1.25, WOOD, 10)
			_cyl(st, o + Vector3(0.5, 1.33, 0.5), 0.16, 0.04, WOOD_DARK, 10)
			for z in [0.4, 0.6]:   # the arms reach east, toward the practice tile
				_cyl_x(st, o + Vector3(0.6, 1.02, z), 0.035, 0.4, WOOD_PALE, 6)
			_cyl_x(st, o + Vector3(0.6, 0.78, 0.5), 0.035, 0.34, WOOD_PALE, 6)
			_cyl_x(st, o + Vector3(0.6, 0.36, 0.5), 0.045, 0.32, WOOD_PALE, 6)
			for y in [0.6, 1.2]:
				_cyl(st, o + Vector3(0.5, y, 0.5), 0.155, 0.03, LACQUER_DARK, 10)   # iron bands
		"plum_post":   # mei hua zhuang: a low post to stand on
			_cyl(st, o + Vector3(0.5, 0, 0.5), 0.2, 0.18 + 0.02 * v, WOOD_DARK, 10)
			_cyl(st, o + Vector3(0.5, 0.18 + 0.02 * v, 0.5), 0.17, 0.02, WOOD_PALE, 10)
		"stone_lock":   # shi suo: a stone padlock weight beside the lifter
			_box(st, o + Vector3(0.66, 0, 0.30), Vector3(0.26, 0.2, 0.18), STONE)
			_box(st, o + Vector3(0.68, 0.2, 0.35), Vector3(0.04, 0.12, 0.08), STONE_DARK)
			_box(st, o + Vector3(0.86, 0.2, 0.35), Vector3(0.04, 0.12, 0.08), STONE_DARK)
			_box(st, o + Vector3(0.68, 0.3, 0.35), Vector3(0.22, 0.04, 0.08), STONE_DARK)
			_box(st, o + Vector3(0.08, 0, 0.62), Vector3(0.22, 0.16, 0.16), STONE.darkened(0.1))
		"pill_furnace":
			_ding(st, o + Vector3(0.5, 0, 0.5), 0.38)
			_cyl(st, o + Vector3(0.5, 0.95, 0.5), 0.2, 0.2, BRONZE.darkened(0.1), 8)
			_cyl(st, o + Vector3(0.5, 1.15, 0.5), 0.06, 0.12, GOLD, 6)
		"well":
			_cyl(st, o + Vector3(0.5, 0, 0.5), 0.42, 0.45, STONE, 12)
			_cyl(st, o + Vector3(0.5, 0.05, 0.5), 0.32, 0.41, Color(0.10, 0.18, 0.24), 12)
			for x in [0.04, 0.88]:
				_box(st, o + Vector3(x, 0, 0.45), Vector3(0.08, 1.3, 0.08), WOOD_DARK)
			_cyl_x(st, o + Vector3(0.1, 1.0, 0.49), 0.05, 0.8, WOOD, 6)
			_hip_roof(st, o + Vector3(0.5, 1.3, 0.5), 0.62, 0.38, 0.35, ROOF)
		"prop:shrine":
			_box(st, o + Vector3(0.15, 0, 0.25), Vector3(0.7, 0.5, 0.55), STONE)
			_box(st, o + Vector3(0.22, 0.5, 0.3), Vector3(0.56, 0.45, 0.45), LACQUER)
			_box(st, o + Vector3(0.36, 0.56, 0.75), Vector3(0.28, 0.3, 0.01), Color(0.10, 0.06, 0.05))
			_cyl(st, o + Vector3(0.5, 0.56, 0.7), 0.05, 0.12, GOLD, 6)
			_hip_roof(st, o + Vector3(0.5, 0.95, 0.52), 0.5, 0.42, 0.3, ROOF)
		"relic_pagoda":
			# Three tiles square: drawn once, from its north-west tile.
			if map.objects.get(t + Vector2i(-1, 0), "") != "relic_pagoda" and map.objects.get(t + Vector2i(0, -1), "") != "relic_pagoda":
				_relic_pagoda(st, o, map)
		"cave_rock", "cave_mouth":
			_cave_rock(st, o, t, map, what == "cave_mouth")
		"waterfall":
			_waterfall(st, o, t, map)
		"railing":
			_box(st, o + Vector3(0.38, 0, 0.0), Vector3(0.24, 0.12, 1.0), STONE_DARK)
			_box(st, o + Vector3(0.42, 0.12, 0.1), Vector3(0.16, 0.5, 0.16), STONE)
			_box(st, o + Vector3(0.42, 0.12, 0.74), Vector3(0.16, 0.5, 0.16), STONE)
			_box(st, o + Vector3(0.40, 0.56, -0.02), Vector3(0.2, 0.1, 1.04), STONE)
		"prop:pagoda":
			for i in 4:
				var w := 0.46 - i * 0.08
				var y := i * 0.42
				_box(st, o + Vector3(0.5 - w * 0.6, y, 0.5 - w * 0.6), Vector3(w * 1.2, 0.3, w * 1.2), STONE if i == 0 else Color(0.80, 0.76, 0.66))
				_hip_roof(st, o + Vector3(0.5, y + 0.3, 0.5), w + 0.12, w + 0.12, 0.14, ROOF)
			_cyl(st, o + Vector3(0.5, 1.8, 0.5), 0.03, 0.35, GOLD, 6)
		"prop:stele":
			_box(st, o + Vector3(0.15, 0, 0.3), Vector3(0.7, 0.25, 0.45), STONE_DARK)
			_box(st, o + Vector3(0.25, 0.25, 0.42), Vector3(0.5, 1.2, 0.16), STONE)
			_box(st, o + Vector3(0.22, 1.45, 0.39), Vector3(0.56, 0.12, 0.22), STONE_DARK)
			for i in 4:
				_box(st, o + Vector3(0.33 + (i % 2) * 0.22, 0.5 + (i / 2) * 0.4, 0.58), Vector3(0.12, 0.3, 0.01), Color(0.25, 0.24, 0.22))
		"prop:banner":
			_cyl(st, o + Vector3(0.3, 0, 0.5), 0.04, 2.6, WOOD_DARK, 6)
			_box(st, o + Vector3(0.34, 1.0, 0.49), Vector3(0.38, 1.4, 0.02), LACQUER)
			_box(st, o + Vector3(0.42, 1.3, 0.51), Vector3(0.22, 0.8, 0.01), GOLD.darkened(0.2))
		"prop:signpost":
			_box(st, o + Vector3(0.46, 0, 0.46), Vector3(0.08, 1.3, 0.08), WOOD_DARK)
			_box(st, o + Vector3(0.2, 0.95, 0.44), Vector3(0.6, 0.2, 0.06), WOOD_PALE)
		"prop:cart":
			_box(st, o + Vector3(0.1, 0.35, 0.2), Vector3(0.8, 0.1, 0.6), WOOD)
			_box(st, o + Vector3(0.1, 0.45, 0.2), Vector3(0.8, 0.2, 0.05), WOOD_DARK)
			_box(st, o + Vector3(0.1, 0.45, 0.75), Vector3(0.8, 0.2, 0.05), WOOD_DARK)
			for z in [0.14, 0.82]:
				_cyl_z(st, o + Vector3(0.5, 0.3, z), 0.3, 0.06, WOOD_DARK, 10)
		"great_bell":
			for x in [0.0, 0.9]:
				_box(st, o + Vector3(x, 0, 0.45), Vector3(0.12, 2.0, 0.12), LACQUER)
			_box(st, o + Vector3(-0.1, 2.0, 0.42), Vector3(1.22, 0.14, 0.18), LACQUER_DARK)
			_cyl(st, o + Vector3(0.56, 0.7, 0.51), 0.34, 1.1, BRONZE_GREEN, 12)
			_cyl(st, o + Vector3(0.56, 0.65, 0.51), 0.38, 0.1, BRONZE_GREEN.darkened(0.15), 12)
		"great_drum":
			_box(st, o + Vector3(0.12, 0, 0.35), Vector3(0.08, 0.9, 0.3), LACQUER_DARK)
			_box(st, o + Vector3(0.8, 0, 0.35), Vector3(0.08, 0.9, 0.3), LACQUER_DARK)
			_cyl_z(st, o + Vector3(0.5, 0.75, 0.32), 0.4, 0.36, LACQUER, 14)
			_cyl_z(st, o + Vector3(0.5, 0.75, 0.31), 0.34, 0.38, Color(0.86, 0.78, 0.60), 14)
		"rock":
			_box(st, o + Vector3(0.12, 0, 0.18), Vector3(0.72, 0.45, 0.6), STONE_DARK)
			_box(st, o + Vector3(0.22, 0.45, 0.28), Vector3(0.45, 0.25, 0.4), STONE)
		"prop:big_tree":
			_box(st, o + Vector3(0.38, 0, 0.38), Vector3(0.26, 2.2, 0.26), Color(0.33, 0.22, 0.15))
		"prop:hedge", "prop:bush", "prop:none":
			pass      # plants come from temple_foliage.gd
		_:
			return false
	return true


# ---------------------------------------------------------------- composite pieces

static func _bed(st: SurfaceTool, o: Vector3, quilt: Color, frame: bool) -> void:
	if frame:
		for x in [0.1, 0.82]:
			for z in [0.08, 0.84]:
				_box(st, o + Vector3(x, 0, z), Vector3(0.08, 0.22, 0.08), WOOD_DARK)
		_box(st, o + Vector3(0.08, 0.22, 0.06), Vector3(0.84, 0.08, 0.88), WOOD)
		_box(st, o + Vector3(0.08, 0.30, 0.04), Vector3(0.84, 0.35, 0.06), WOOD)          # headboard
		_box(st, o + Vector3(0.12, 0.30, 0.12), Vector3(0.76, 0.06, 0.76), PAPER.darkened(0.08))
		_box(st, o + Vector3(0.12, 0.36, 0.42), Vector3(0.76, 0.07, 0.46), quilt)
		_box(st, o + Vector3(0.14, 0.43, 0.44), Vector3(0.72, 0.03, 0.12), quilt.lightened(0.2))  # folded edge
		_box(st, o + Vector3(0.28, 0.36, 0.14), Vector3(0.44, 0.08, 0.18), PAPER)          # pillow
	else:
		_box(st, o + Vector3(0.1, 0, 0.1), Vector3(0.8, 0.06, 0.8), Color(0.70, 0.60, 0.38))  # straw mat
		_box(st, o + Vector3(0.14, 0.06, 0.42), Vector3(0.72, 0.06, 0.44), quilt.darkened(0.2))
		_box(st, o + Vector3(0.3, 0.06, 0.14), Vector3(0.4, 0.07, 0.16), PAPER.darkened(0.1))


static func _table(st: SurfaceTool, o: Vector3, h: float) -> void:
	_box(st, o + Vector3(0.04, h, 0.12), Vector3(0.92, 0.07, 0.76), WOOD)
	_box(st, o + Vector3(0.08, h - 0.06, 0.16), Vector3(0.84, 0.06, 0.68), WOOD_DARK)   # apron
	for x in [0.08, 0.84]:
		for z in [0.16, 0.76]:
			_box(st, o + Vector3(x, 0, z), Vector3(0.08, h - 0.06, 0.08), WOOD_DARK)


static func _shelf(st: SurfaceTool, o: Vector3, herbs: bool) -> void:
	_box(st, o + Vector3(0.06, 0, 0.35), Vector3(0.06, 1.5, 0.4), WOOD_DARK)
	_box(st, o + Vector3(0.88, 0, 0.35), Vector3(0.06, 1.5, 0.4), WOOD_DARK)
	for i in 4:
		var y := 0.1 + i * 0.42
		_box(st, o + Vector3(0.06, y, 0.35), Vector3(0.88, 0.05, 0.4), WOOD)
		if i == 3:
			continue
		for j in 4:
			var x := 0.16 + j * 0.18
			if herbs:
				_cyl(st, o + Vector3(x + 0.05, y + 0.05, 0.55), 0.06, 0.16 + 0.03 * ((i + j) % 2), [Color(0.55, 0.40, 0.25), Color(0.30, 0.42, 0.36), PAPER.darkened(0.2)][(i + j) % 3], 6)
			else:
				_box(st, o + Vector3(x, y + 0.05, 0.42), Vector3(0.12, 0.28 - 0.04 * ((i + j) % 3), 0.26), [Color(0.55, 0.20, 0.16), Color(0.22, 0.30, 0.45), PAPER.darkened(0.15), Color(0.40, 0.35, 0.20)][(i * 3 + j) % 4])


static func _guardian_lion(st: SurfaceTool, o: Vector3) -> void:
	var s := Color(0.58, 0.57, 0.54)
	_box(st, o + Vector3(0.12, 0, 0.18), Vector3(0.76, 0.35, 0.7), STONE_DARK)          # plinth
	_box(st, o + Vector3(0.25, 0.35, 0.35), Vector3(0.5, 0.45, 0.45), s)                 # haunches
	_box(st, o + Vector3(0.28, 0.35, 0.68), Vector3(0.12, 0.35, 0.12), s)                # forelegs
	_box(st, o + Vector3(0.6, 0.35, 0.68), Vector3(0.12, 0.35, 0.12), s)
	_box(st, o + Vector3(0.26, 0.7, 0.5), Vector3(0.48, 0.45, 0.38), s.darkened(0.08))  # mane
	_box(st, o + Vector3(0.32, 0.78, 0.82), Vector3(0.36, 0.28, 0.12), s.lightened(0.05)) # face
	_box(st, o + Vector3(0.62, 0.35, 0.7), Vector3(0.16, 0.16, 0.16), s.darkened(0.15))  # the ball under a paw


static func _stone_lantern(st: SurfaceTool, o: Vector3) -> void:
	_box(st, o + Vector3(0.28, 0, 0.28), Vector3(0.44, 0.12, 0.44), STONE_DARK)
	_cyl(st, o + Vector3(0.5, 0.12, 0.5), 0.08, 0.55, STONE, 8)
	_box(st, o + Vector3(0.3, 0.67, 0.3), Vector3(0.4, 0.06, 0.4), STONE)
	_box(st, o + Vector3(0.34, 0.73, 0.34), Vector3(0.32, 0.26, 0.32), STONE)
	_box(st, o + Vector3(0.4, 0.78, 0.655), Vector3(0.2, 0.16, 0.01), Color(1.0, 0.86, 0.55))   # lit window
	_hip_roof(st, o + Vector3(0.5, 0.99, 0.5), 0.3, 0.3, 0.18, STONE_DARK)


static func _urn(st: SurfaceTool, c: Vector3, r: float, col: Color) -> void:
	_cyl(st, c, r * 0.6, r * 0.3, col.darkened(0.1), 8)
	_cyl(st, c + Vector3(0, r * 0.3, 0), r, r * 1.2, col, 8)
	_cyl(st, c + Vector3(0, r * 1.5, 0), r * 0.55, r * 0.4, col.lightened(0.1), 8)


static func _statue(st: SurfaceTool, o: Vector3) -> void:
	# Spans two tiles: a lotus throne and a seated gilded figure.
	_box(st, o + Vector3(0.1, 0, 0.05), Vector3(1.8, 0.4, 0.9), LACQUER_DARK)
	_cyl(st, o + Vector3(1.0, 0.4, 0.5), 0.72, 0.18, Color(0.85, 0.55, 0.55), 12)        # lotus
	_cyl(st, o + Vector3(1.0, 0.58, 0.5), 0.6, 0.22, GOLD.darkened(0.1), 12)              # crossed legs
	_box(st, o + Vector3(0.72, 0.8, 0.3), Vector3(0.56, 0.8, 0.4), GOLD)                  # body
	_cyl(st, o + Vector3(1.0, 1.6, 0.5), 0.17, 0.32, GOLD.lightened(0.05), 10)            # head
	_cyl(st, o + Vector3(1.0, 1.92, 0.5), 0.08, 0.1, Color(0.2, 0.2, 0.3), 8)             # topknot
	_cyl_z(st, o + Vector3(1.0, 1.55, 0.25), 0.55, 0.04, GOLD.darkened(0.3), 14)          # halo


static func _altar(st: SurfaceTool, o: Vector3, big: bool) -> void:
	var w := 0.96 if big else 0.7
	var x0 := (1.0 - w) * 0.5
	_box(st, o + Vector3(x0, 0, 0.2), Vector3(w, 0.75, 0.6), LACQUER)
	_box(st, o + Vector3(x0 - 0.03, 0.75, 0.17), Vector3(w + 0.06, 0.06, 0.66), LACQUER_DARK)
	_box(st, o + Vector3(x0 + 0.08, 0.3, 0.8), Vector3(w - 0.16, 0.35, 0.01), GOLD.darkened(0.2))   # embroidered front
	_ding(st, o + Vector3(0.5, 0.81, 0.48), 0.12)
	for x in [x0 + 0.1, x0 + w - 0.1]:
		_cyl(st, o + Vector3(x, 0.81, 0.45), 0.03, 0.22, Color(0.92, 0.2, 0.15), 6)       # candles
	if big:
		for x in [0.25, 0.75]:
			_cyl(st, o + Vector3(x, 0.81, 0.65), 0.08, 0.04, PAPER, 8)                       # offering plates
			_cyl(st, o + Vector3(x, 0.85, 0.65), 0.05, 0.06, Color(0.95, 0.55, 0.15), 6)     # oranges


## A bronze tripod cauldron (ding) with incense sticks.
static func _ding(st: SurfaceTool, c: Vector3, r: float) -> void:
	for a in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		_box(st, c + Vector3(cos(a) * r * 0.7 - r * 0.08, 0, sin(a) * r * 0.7 - r * 0.08), Vector3(r * 0.16, r * 0.6, r * 0.16), BRONZE.darkened(0.15))
	_cyl(st, c + Vector3(0, r * 0.5, 0), r, r * 1.2, BRONZE, 10)
	_cyl(st, c + Vector3(0, r * 1.7, 0), r * 1.08, r * 0.12, BRONZE_GREEN, 10)
	for x in [-1.0, 1.0]:
		_box(st, c + Vector3(x * r * 0.75 - r * 0.08, r * 1.8, -r * 0.05), Vector3(r * 0.16, r * 0.4, r * 0.1), BRONZE)   # handles
	for i in 3:
		_box(st, c + Vector3(-0.04 + i * 0.04, r * 1.7, 0.0), Vector3(0.012, r * 1.4, 0.012), Color(0.55, 0.25, 0.15))


## A four-sided roof, centred at c (its eave level).
## Which way a place at the grounds' edge faces: into the grounds, away from the rock.
static func _inward(t: Vector2i, map) -> Vector2i:
	for a in map.areas:
		if (a["rect"] as Rect2i).has_point(t):
			match str(a.get("side", "")):
				"W":
					return Vector2i(1, 0)
				"E":
					return Vector2i(-1, 0)
				"N":
					return Vector2i(0, 1)
	return Vector2i(1, 0) if t.x < int(map.temple_w) / 2 else Vector2i(-1, 0)


## A colour from the temple's colour theme, if it has one.
static func _theme(map, key: String, fallback: Color) -> Color:
	var tr = map.get("traits")
	if tr is Dictionary and tr.has("theme"):
		var th: Dictionary = preload("res://scripts/worldgen/temple_traits.gd").THEMES.get(tr["theme"], {})
		return th.get(key, fallback)
	return fallback


## The relic pagoda: seven storeys on a stone base, three tiles square, in the temple's colours.
static func _relic_pagoda(st: SurfaceTool, o: Vector3, map) -> void:
	var c := o + Vector3(1.5, 0, 1.5)
	var roof := _theme(map, "roof", ROOF)
	var pillar := _theme(map, "pillar", LACQUER)
	var wall := _theme(map, "wall", PAPER)
	_box(st, c + Vector3(-1.45, 0, -1.45), Vector3(2.9, 0.3, 2.9), STONE_DARK)
	_box(st, c + Vector3(-1.3, 0.3, -1.3), Vector3(2.6, 0.12, 2.6), STONE)
	var y := 0.42
	for i in 7:
		var hw := 1.0 - i * 0.1
		var sh := 0.78 - i * 0.05
		_box(st, c + Vector3(-hw, y, -hw), Vector3(hw * 2.0, sh, hw * 2.0), wall)
		for cx in [-hw, hw - 0.12]:
			for cz in [-hw, hw - 0.12]:
				_box(st, c + Vector3(cx - 0.02, y, cz - 0.02), Vector3(0.16, sh, 0.16), pillar)
		_box(st, c + Vector3(-0.16, y + 0.12, hw - 0.01), Vector3(0.32, sh * 0.6, 0.03), WOOD_DARK)   # a little door on each storey
		y += sh
		_box(st, c + Vector3(-hw - 0.05, y, -hw - 0.05), Vector3(hw * 2.0 + 0.1, 0.08, hw * 2.0 + 0.1), pillar.darkened(0.3))
		_hip_roof(st, c + Vector3(0, y + 0.08, 0), hw + 0.38, hw + 0.38, 0.26, roof)
		y += 0.3
	_cyl(st, c + Vector3(0, y, 0), 0.05, 0.9, GOLD, 8)
	for k in 3:
		_cyl(st, c + Vector3(0, y + 0.2 + k * 0.2, 0), 0.14 - k * 0.03, 0.05, GOLD, 8)


## Bare rock where the grounds run into the mountain; the mouth tile has a dark cleft with a
## lamp, the cave shrine's way in.
static func _cave_rock(st: SurfaceTool, o: Vector3, t: Vector2i, map, mouth: bool) -> void:
	var v := absi(hash(t)) % 5
	var h := 2.4 + float(v) * 0.25
	var moss := Color(0.30, 0.36, 0.26)
	_box(st, o + Vector3(-0.05, 0, -0.05), Vector3(1.1, h, 1.1), Color(0.22, 0.21, 0.20).darkened(0.04 * v))
	_box(st, o + Vector3(0.1, h, 0.1), Vector3(0.8, 0.35, 0.8), Color(0.27, 0.26, 0.24))
	_box(st, o + Vector3(-0.08, h - 0.15, -0.08), Vector3(1.16, 0.2, 1.16), moss)
	if mouth:
		var d := _inward(t, map)
		var f := o + Vector3(0.5, 0, 0.5) + Vector3(d.x, 0, d.y) * 0.56
		var across := Vector3(absf(float(d.y)), 0, absf(float(d.x)))
		_box(st, f - across * 0.32 + Vector3(0, 0, 0) - Vector3(d.x, 0, d.y) * 0.02, across * 0.64 + Vector3(0, 1.5, 0) + Vector3(absf(d.x), 0, absf(d.y)) * 0.04, Color(0.05, 0.04, 0.04))
		_box(st, f - across * 0.42 + Vector3(0, 1.5, 0), across * 0.84 + Vector3(0, 0.12, 0) + Vector3(absf(d.x), 0, absf(d.y)) * 0.08, LACQUER)   # a red lintel
		_cyl(st, f + Vector3(d.x, 0, d.y) * 0.18 + Vector3(0, 1.62, 0), 0.07, 0.14, Color(1.0, 0.75, 0.35), 6)


## A waterfall down the rock at the grounds' edge: a sheer face, water in front, foam below.
static func _waterfall(st: SurfaceTool, o: Vector3, t: Vector2i, map) -> void:
	var d := _inward(t, map)
	var v := absi(hash(t)) % 3
	_box(st, o + Vector3(-0.05, 0, -0.05), Vector3(1.1, 4.2 + v * 0.3, 1.1), Color(0.33, 0.34, 0.33))
	_box(st, o + Vector3(-0.08, 4.0 + v * 0.3, -0.08), Vector3(1.16, 0.25, 1.16), Color(0.30, 0.38, 0.26))
	var f := o + Vector3(0.5, 0, 0.5) + Vector3(d.x, 0, d.y) * 0.56
	var across := Vector3(absf(float(d.y)), 0, absf(float(d.x)))
	var thick := Vector3(absf(float(d.x)), 0, absf(float(d.y))) * 0.08
	var water := Color(0.72, 0.86, 0.92)
	_box(st, f - across * 0.5, across * 1.0 + thick + Vector3(0, 4.1 + v * 0.3, 0), water)
	_box(st, f - across * 0.52 + Vector3(d.x, 0, d.y) * 0.05, across * 1.04 + thick * 3.0 + Vector3(0, 0.18, 0), Color(0.93, 0.96, 0.97))   # foam


## For other builders (the village in temple_surroundings.gd).
static func add_box(st: SurfaceTool, origin: Vector3, size: Vector3, col: Color) -> void:
	_box(st, origin, size, col)


static func add_hip_roof(st: SurfaceTool, c: Vector3, hx: float, hz: float, rise: float, col: Color) -> void:
	_hip_roof(st, c, hx, hz, rise, col)


static func _hip_roof(st: SurfaceTool, c: Vector3, hx: float, hz: float, rise: float, col: Color) -> void:
	var top := c + Vector3(0, rise, 0)
	var e := [c + Vector3(-hx, 0.04, -hz), c + Vector3(hx, 0.04, -hz), c + Vector3(hx, 0.04, hz), c + Vector3(-hx, 0.04, hz)]
	for i in 4:
		var a: Vector3 = e[i]
		var b: Vector3 = e[(i + 1) % 4]
		var n := (b - a).cross(top - a).normalized()
		if n.y < 0.0:
			n = -n
		_face(st, a, b, top, n, col)
		_face(st, a, b, c, Vector3.DOWN, col.darkened(0.3))      # underside


# ---------------------------------------------------------------- primitives

static func _box(st: SurfaceTool, origin: Vector3, size: Vector3, col: Color) -> void:
	var p := [
		origin, origin + Vector3(size.x, 0, 0), origin + Vector3(size.x, 0, size.z), origin + Vector3(0, 0, size.z),
		origin + Vector3(0, size.y, 0), origin + Vector3(size.x, size.y, 0), origin + size, origin + Vector3(0, size.y, size.z),
	]
	var faces := [[4, 5, 6, 7], [3, 2, 1, 0], [0, 1, 5, 4], [2, 3, 7, 6], [3, 0, 4, 7], [1, 2, 6, 5]]
	var normals := [Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
	for fi in faces.size():
		var f: Array = faces[fi]
		var n: Vector3 = normals[fi]
		var a: Vector3 = p[f[0]]
		var b: Vector3 = p[f[1]]
		var c: Vector3 = p[f[2]]
		var order := [0, 1, 2, 0, 2, 3]
		if (b - a).cross(c - a).dot(n) > 0.0:
			order = [0, 2, 1, 0, 3, 2]
		for k in order:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(p[f[k]])


## An upright cylinder standing on c.
static func _cyl(st: SurfaceTool, c: Vector3, r: float, h: float, col: Color, sides := 8) -> void:
	_cyl_axis(st, c, Vector3.UP, r, h, col, sides)


## A cylinder lying along +x from c.
static func _cyl_x(st: SurfaceTool, c: Vector3, r: float, length: float, col: Color, sides := 8) -> void:
	_cyl_axis(st, c, Vector3.RIGHT, r, length, col, sides)


## A cylinder lying along z, centred on c (wheels, drums facing the camera).
static func _cyl_z(st: SurfaceTool, c: Vector3, r: float, length: float, col: Color, sides := 8) -> void:
	_cyl_axis(st, c - Vector3(0, 0, length * 0.5), Vector3.BACK, r, length, col, sides)


static func _cyl_axis(st: SurfaceTool, c: Vector3, axis: Vector3, r: float, h: float, col: Color, sides: int) -> void:
	var u := Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP
	u = (u - axis * u.dot(axis)).normalized()
	var w := axis.cross(u)
	var top := c + axis * h
	for i in sides:
		var a0 := TAU * float(i) / sides
		var a1 := TAU * float(i + 1) / sides
		var d0 := u * cos(a0) + w * sin(a0)
		var d1 := u * cos(a1) + w * sin(a1)
		var p0 := c + d0 * r
		var p1 := c + d1 * r
		var q0 := top + d0 * r
		var q1 := top + d1 * r
		_quad(st, p0, p1, q1, q0, (d0 + d1).normalized(), col)
		_face(st, top, q0, q1, axis, col.lightened(0.06))
		_face(st, c, p1, p0, -axis, col.darkened(0.1))


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_face(st, a, b, c, n, col)
	_face(st, a, c, d, n, col)


## One triangle that faces along n, whatever order its corners came in.
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var pts := [a, b, c]
	if (b - a).cross(c - a).dot(n) > 0.0:
		pts = [a, c, b]
	for p in pts:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p)


## An open eight-sided pavilion over a stone table: eight posts, a rail at knee height and a
## tiled roof sweeping up to a gilded finial. Stands on its own tile and the ring around it.
static func _garden_pavilion(st: SurfaceTool, o: Vector3, map) -> void:
	var c := o + Vector3(0.5, 0, 0.5)
	var roof: Color = _theme(map, "roof", ROOF)
	var post: Color = _theme(map, "pillar", LACQUER)
	var tr = map.get("traits")
	var gold: Color = GOLD if not (tr is Dictionary) or str(tr.get("character", "")) != "ruined" else BRONZE_GREEN
	var rad := 1.45
	# a raised stone base
	_cyl(st, c, rad + 0.25, 0.18, STONE, 8)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var p := c + Vector3(cos(a), 0, sin(a)) * rad
		_cyl(st, p + Vector3(0, 0.18, 0), 0.08, 2.0, post, 6)
	# the table and two stools
	_cyl(st, c + Vector3(0, 0.18, 0), 0.32, 0.55, STONE_DARK, 8)
	_cyl(st, c + Vector3(0, 0.73, 0), 0.5, 0.08, STONE, 10)
	for dx in [-0.75, 0.75]:
		_cyl(st, c + Vector3(dx, 0.18, 0.1), 0.16, 0.35, STONE, 6)
	# the roof: rings of tiles curving up from the eave to a point
	var eave := 2.15
	var rings := 6
	for i in rings:
		var u0 := float(i) / rings
		var u1 := float(i + 1) / rings
		var r0 := (rad + 0.65) * (1.0 - u0)
		var r1 := (rad + 0.65) * (1.0 - u1)
		var y0 := eave + 1.25 * pow(u0, 1.7) + 0.22 * pow(1.0 - u0, 3.0)
		var y1 := eave + 1.25 * pow(u1, 1.7) + 0.22 * pow(1.0 - u1, 3.0)
		var col := roof.darkened(0.06 * (i % 2))
		for k in 8:
			var a0 := TAU * k / 8.0
			var a1 := TAU * (k + 1) / 8.0
			var p00 := c + Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p01 := c + Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p10 := c + Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var p11 := c + Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var n := (p01 - p00).cross(p10 - p00).normalized()
			if n.y < 0:
				n = -n
			for q in [p00, p01, p11, p00, p11, p10]:
				st.set_color(col)
				st.set_normal(n)
				st.add_vertex(q)
	_cyl(st, c + Vector3(0, eave + 1.2, 0), 0.12, 0.35, gold, 6)
	_cyl(st, c + Vector3(0, eave + 1.55, 0), 0.06, 0.3, gold, 6)
