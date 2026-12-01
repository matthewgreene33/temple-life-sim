extends RefCounted
## Generates a normal map for a pixel-art sprite sheet from its coverage and grey index,
## in the spirit of Laigter / SpriteIlluminator's automatic pass (disciple-sprites.md §2).
## Used for placeholder parts and as a fallback when a part ships without a _n.png.
##
## Height = a rounded bevel from the silhouette edge, plus a little from the shade slot
## (lighter slots sit slightly higher). Output is OpenGL style (+Y up), as Godot expects.

## bevel: how many pixels from the edge before the surface is flat.
## strength: how steep the bevel looks under light.
## shade_weight: how much the grey index adds to the height.
static func generate(src: Image, bevel := 4.0, strength := 2.2, shade_weight := 0.35) -> Image:
	var img := src
	if img.is_compressed():
		img = img.duplicate()
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img = img.duplicate()
		img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var n := w * h
	# Chamfer distance to the nearest empty pixel (two passes).
	var dist := PackedFloat32Array()
	dist.resize(n)
	var big := 1e6
	for i in n:
		dist[i] = big if data[i * 4 + 3] > 127 else 0.0
	for y in h:
		for x in w:
			var i := y * w + x
			if dist[i] == 0.0:
				continue
			var d := dist[i]
			if x > 0: d = minf(d, dist[i - 1] + 1.0)
			else: d = minf(d, 1.0)
			if y > 0: d = minf(d, dist[i - w] + 1.0)
			else: d = minf(d, 1.0)
			if x > 0 and y > 0: d = minf(d, dist[i - w - 1] + 1.4142)
			if x < w - 1 and y > 0: d = minf(d, dist[i - w + 1] + 1.4142)
			dist[i] = d
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			if dist[i] == 0.0:
				continue
			var d := dist[i]
			if x < w - 1: d = minf(d, dist[i + 1] + 1.0)
			else: d = minf(d, 1.0)
			if y < h - 1: d = minf(d, dist[i + w] + 1.0)
			else: d = minf(d, 1.0)
			if x < w - 1 and y < h - 1: d = minf(d, dist[i + w + 1] + 1.4142)
			if x > 0 and y < h - 1: d = minf(d, dist[i + w - 1] + 1.4142)
			dist[i] = d
	# Height field: a rounded (circular) bevel profile plus shade.
	var height := PackedFloat32Array()
	height.resize(n)
	for i in n:
		if dist[i] == 0.0:
			height[i] = 0.0
			continue
		var t := clampf(dist[i] / bevel, 0.0, 1.0)
		var dome := sqrt(1.0 - (1.0 - t) * (1.0 - t))
		var slot := float(data[i * 4] >> 4) / 15.0
		height[i] = dome + slot * shade_weight
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var od := PackedByteArray()
	od.resize(n * 4)
	for y in h:
		for x in w:
			var i := y * w + x
			if dist[i] == 0.0:
				od[i * 4] = 128
				od[i * 4 + 1] = 128
				od[i * 4 + 2] = 255
				od[i * 4 + 3] = 0
				continue
			var hl := height[i - 1] if x > 0 else 0.0
			var hr := height[i + 1] if x < w - 1 else 0.0
			var hu := height[i - w] if y > 0 else 0.0
			var hd := height[i + w] if y < h - 1 else 0.0
			var nv := Vector3(-(hr - hl) * strength, (hd - hu) * strength, 1.0).normalized()
			od[i * 4] = int(clampf(nv.x * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			od[i * 4 + 1] = int(clampf(nv.y * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			od[i * 4 + 2] = int(clampf(nv.z * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			od[i * 4 + 3] = 255
	out.set_data(w, h, false, Image.FORMAT_RGBA8, od)
	return out
