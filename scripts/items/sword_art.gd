extends RefCounted
## Drawing swords from their parts (sword_smith.gd specs), in code, at any size: the same shapes
## serve the big close-up in the sword maker, the scabbard on someone's back and the blade in hand.
##
## A sword is laid out pointing along +x in drawing units: the guard sits at x = 0, the blade runs
## to x = L (its style's base length x the sword's length), the grip runs back to x = -G.
## Every part is a filled, outlined, two-tone polygon, so a blade has an edge, a ridge and a point.

const OUTLINE := Color(0.08, 0.06, 0.05, 0.9)


static func _S():
	return load("res://scripts/items/sword_smith.gd")


static func blade_len(s: Dictionary) -> float:
	var st: Dictionary = _S().STYLES.get(str(s.get("style", "jian")), _S().STYLES["jian"])
	return float(st["len"]) * float(s.get("length", 1.0))


static func blade_w(s: Dictionary) -> float:
	var st: Dictionary = _S().STYLES.get(str(s.get("style", "jian")), _S().STYLES["jian"])
	return float(st["w"]) * float(s.get("width", 1.0))


static func grip_len(s: Dictionary) -> float:
	return {"dadao": 5.6, "zhanmadao": 6.4, "butterfly": 3.2}.get(str(s.get("style", "")), 4.2)


## The blade outline, as one closed polygon (top edge tip-ward, then bottom edge back).
static func blade_poly(s: Dictionary) -> PackedVector2Array:
	var L := blade_len(s)
	var w := blade_w(s) * 0.5
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	var n := 14
	match str(s.get("style", "jian")):
		"jian":
			top = [Vector2(0, -w), Vector2(L * 0.86, -w * 0.82), Vector2(L, 0)]
			bot = [Vector2(L * 0.86, w * 0.82), Vector2(0, w)]
		"needle":
			top = [Vector2(0, -w), Vector2(L * 0.55, -w * 0.7), Vector2(L, 0)]
			bot = [Vector2(L * 0.55, w * 0.7), Vector2(0, w)]
		"dao":
			# Straight back, a belly that broadens toward the tip, then sweeps up to a point on the back.
			top = [Vector2(0, -w), Vector2(L * 0.8, -w * 0.95), Vector2(L, -w * 0.75)]
			bot = [Vector2(L * 0.9, w * 0.5), Vector2(L * 0.72, w * 1.45), Vector2(L * 0.35, w * 1.15), Vector2(0, w)]
		"liuye":
			for i in n + 1:
				var f := float(i) / n
				var c := -0.09 * L * f * f
				var hw := w * (1.0 if f < 0.78 else (1.0 - f) / 0.22)
				top.append(Vector2(f * L, c - hw))
			for i in range(n - 1, -1, -1):
				var f2 := float(i) / n
				var c2 := -0.09 * L * f2 * f2
				var hw2 := w * (1.0 if f2 < 0.78 else (1.0 - f2) / 0.22)
				bot.append(Vector2(f2 * L, c2 + hw2))
		"dadao":
			top = [Vector2(0, -w), Vector2(L * 0.8, -w * 1.05), Vector2(L, -w * 1.25)]
			bot = [Vector2(L * 0.82, w * 1.2), Vector2(L * 0.6, w * 1.55), Vector2(0, w)]
		"flame":
			for i in n * 2 + 1:
				var f := float(i) / (n * 2)
				var hw := w * (1.0 + 0.32 * sin(f * TAU * 4.0)) * (1.0 if f < 0.82 else (1.0 - f) / 0.18)
				top.append(Vector2(f * L, -hw))
			for i in range(n * 2 - 1, -1, -1):
				var f2 := float(i) / (n * 2)
				var hw2 := w * (1.0 + 0.32 * sin(f2 * TAU * 4.0 + PI)) * (1.0 if f2 < 0.82 else (1.0 - f2) / 0.18)
				bot.append(Vector2(f2 * L, hw2))
		"oxtail":
			top = [Vector2(0, -w), Vector2(L * 0.55, -w * 0.9), Vector2(L * 0.85, -w * 1.15), Vector2(L, -w * 1.6)]
			bot = [Vector2(L * 0.95, w * 0.2), Vector2(L * 0.8, w * 1.9), Vector2(L * 0.5, w * 1.6), Vector2(0, w)]
		"zhanmadao":
			top = [Vector2(0, -w), Vector2(L, -w)]
			bot = [Vector2(L * 0.86, w), Vector2(0, w)]
		"butterfly":
			top = [Vector2(0, -w), Vector2(L * 0.7, -w * 1.05), Vector2(L, -w * 0.6)]
			bot = [Vector2(L * 0.82, w * 0.9), Vector2(L * 0.45, w * 1.25), Vector2(0, w)]
		"hook":
			# A straight body whose tip curls up and back over the spine, like a shepherd's crook.
			var x0 := L * 0.78
			var r := w * 2.2
			var cl: Array = []      # centreline points
			var hw: Array = []      # half-widths
			for i in 7:
				cl.append(Vector2(x0 * i / 6.0, 0))
				hw.append(w)
			for i in range(1, 13):
				var a := PI * 0.5 - PI * 1.25 * i / 12.0     # from straight down round to up-and-back
				cl.append(Vector2(x0, -r) + Vector2(cos(a), sin(a)) * r)
				hw.append(w * clampf((12 - i) / 5.0, 0.0, 1.0) if i > 7 else w)
			for i in cl.size():
				var tan: Vector2 = ((cl[mini(i + 1, cl.size() - 1)] - cl[maxi(i - 1, 0)]) as Vector2).normalized()
				var nrm := Vector2(tan.y, -tan.x)
				top.append(cl[i] + nrm * hw[i])
			for i in range(cl.size() - 1, -1, -1):
				var tan2: Vector2 = ((cl[mini(i + 1, cl.size() - 1)] - cl[maxi(i - 1, 0)]) as Vector2).normalized()
				var nrm2 := Vector2(tan2.y, -tan2.x)
				bot.append(cl[i] - nrm2 * hw[i])
	var out := top.duplicate()
	out.append_array(bot)
	return out


static func _shade(ci: CanvasItem, pts: PackedVector2Array, col: Color, outline_w: float) -> void:
	if pts.size() < 3:
		return
	if Geometry2D.triangulate_polygon(pts).is_empty():
		ci.draw_polyline(pts, col, maxf(outline_w * 2.0, 1.0))
		return
	ci.draw_colored_polygon(pts, col)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, OUTLINE, outline_w, true)


static func _ellipse(c: Vector2, rx: float, ry: float, n := 16) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out


## The whole sword (or just the hilt), drawn at `origin` (the guard) pointing along `angle`,
## `px` pixels per drawing unit. t animates the tassel and any glow.
static func draw_sword(ci: CanvasItem, s: Dictionary, origin: Vector2, angle: float, px: float, t := 0.0, hilt_only := false) -> void:
	var S = _S()
	var xf := Transform2D(angle, origin) * Transform2D(0.0, Vector2(px, px), 0.0, Vector2.ZERO)
	var ow := clampf(px * 0.18, 0.25, 2.2)
	var L := blade_len(s)
	var w := blade_w(s) * 0.5
	var steel: Color = S.METALS.get(str(s.get("metal", "steel")), S.METALS["steel"])["tint"]
	var gm: Color = S.GUARD_METALS.get(str(s.get("guard_metal", "brass")), S.GUARD_METALS["brass"])
	var wrap: Color = S.WRAPS.get(str(s.get("wrap", "leather")), S.WRAPS["leather"])
	var jewel: String = str(s.get("jewel", ""))
	var jc: Color = S.JEWELS.get(jewel, Color.WHITE)
	var glow: Color = Color.html(str(s.get("glow", ""))) if str(s.get("glow", "")) != "" else Color(0, 0, 0, 0)
	if not hilt_only:
		var bp := blade_poly(s)
		if glow.a > 0.0:
			var pulse := 0.22 + 0.1 * sin(t * 2.2)
			var halo := PackedVector2Array()
			for p in bp:
				halo.append(xf * (p + (p - Vector2(L * 0.5, 0)).normalized() * 0.9))
			ci.draw_colored_polygon(halo, Color(glow.r, glow.g, glow.b, pulse))
		_shade(ci, xf * bp, steel, ow)
		# The lit half of the blade, and the ridge or the bright edge.
		if str(s.get("style", "")) in ["jian", "needle", "flame"]:
			var half := PackedVector2Array()
			for p in bp:
				half.append(Vector2(p.x, maxf(p.y, 0.0)))
			if Geometry2D.triangulate_polygon(xf * half).size() > 0:
				ci.draw_colored_polygon(xf * half, steel.darkened(0.16))
			ci.draw_line(xf * Vector2(0.4, 0), xf * Vector2(L * 0.88, 0), steel.lightened(0.45), maxf(px * 0.12, 0.5))   # the ridge
		else:
			var edge := PackedVector2Array()
			for p in bp:
				if p.y > w * 0.3:
					edge.append(p)
			if edge.size() >= 2:
				ci.draw_polyline(xf * edge, steel.lightened(0.5), maxf(px * 0.16, 0.6))                      # the cutting edge
		# A fuller groove near the guard, and the smith's mark.
		if px >= 3.0 and str(s.get("style", "")) != "needle":
			ci.draw_line(xf * Vector2(1.0, -w * 0.25), xf * Vector2(L * 0.35, -w * 0.25), steel.darkened(0.35), maxf(px * 0.08, 0.5))
	# ---- grip, from the guard back to the pommel
	var G := grip_len(s)
	var gw := 0.55
	var grip := str(s.get("grip", "cord"))
	var gcol := wrap
	match grip:
		"rayskin":
			gcol = Color(0.88, 0.86, 0.78)
		"bone":
			gcol = Color(0.90, 0.86, 0.74)
		"wood":
			gcol = Color(0.45, 0.28, 0.14)
	_shade(ci, xf * PackedVector2Array([Vector2(0, -gw), Vector2(-G, -gw * 0.85), Vector2(-G, gw * 0.85), Vector2(0, gw)]), gcol, ow)
	if px >= 2.0:
		match grip:
			"cord", "silk":
				var step := 0.7 if grip == "cord" else 0.45
				var x := -0.3
				while x > -G + 0.2:
					ci.draw_line(xf * Vector2(x, -gw), xf * Vector2(x - step, gw), gcol.darkened(0.4), maxf(px * 0.1, 0.5))
					if grip == "cord":
						ci.draw_line(xf * Vector2(x - step, -gw), xf * Vector2(x, gw), gcol.lightened(0.2), maxf(px * 0.08, 0.5))
					x -= step
			"rayskin":
				var i := 0
				for xx in range(1, int(G * 3)):
					ci.draw_circle(xf * Vector2(-xx / 3.0, ((i % 3) - 1) * gw * 0.55), maxf(px * 0.07, 0.4), Color(0.6, 0.6, 0.55))
					i += 1
			"wood":
				for xx in [-G * 0.33, -G * 0.66]:
					ci.draw_line(xf * Vector2(xx, -gw), xf * Vector2(xx, gw), gm, maxf(px * 0.3, 0.8))
			"bone":
				for k in range(1, 6):
					var xx := -G * k / 6.0
					ci.draw_line(xf * Vector2(xx, -gw), xf * Vector2(xx, gw), gcol.darkened(0.3), maxf(px * 0.1, 0.5))
			"dragon":
				for k in range(0, int(G / 0.6)):
					var c := Vector2(-0.4 - k * 0.6, (k % 2) * 0.3 - 0.15)
					ci.draw_arc(xf * c, px * 0.35, angle - 1.2, angle + 1.2, 6, gm, maxf(px * 0.1, 0.5))
	# ---- pommel
	var pc := Vector2(-G - 0.45, 0)
	if grip == "ring":
		ci.draw_arc(xf * (pc + Vector2(-0.5, 0)), px * 0.95, 0.0, TAU, 18, OUTLINE, maxf(px * 0.5, 1.4))
		ci.draw_arc(xf * (pc + Vector2(-0.5, 0)), px * 0.95, 0.0, TAU, 18, gm, maxf(px * 0.32, 1.0))
	else:
		_shade(ci, xf * _ellipse(pc, 0.6, 0.75, 10), gm, ow)
		if jewel != "" and px >= 2.0:
			ci.draw_circle(xf * pc, px * 0.3, jc)
	# ---- tassel
	if str(s.get("tassel", "")) != "":
		var silk: Color = S.SILKS.get(str(s.get("silk", "red")), S.SILKS["red"])
		var hang := 3.4 if s["tassel"] == "long" else 2.0
		var root: Vector2 = xf * (pc + Vector2(-0.7 if grip != "ring" else -1.4, 0))
		var sway := sin(t * 1.7) * px * 0.4
		var down := Vector2(0, 1) * px
		ci.draw_line(root, root + down * 0.8, silk.darkened(0.2), maxf(px * 0.2, 0.8))
		var knot := root + down * 0.8
		if s["tassel"] == "bead":
			ci.draw_circle(knot, maxf(px * 0.35, 0.8), jc if jewel != "" else Color(0.35, 0.75, 0.55))
		var fan := PackedVector2Array([knot + Vector2(-px * 0.25, 0), knot + Vector2(px * 0.25, 0),
			knot + down * hang + Vector2(px * 0.6 + sway, 0), knot + down * hang + Vector2(-px * 0.6 + sway, 0)])
		ci.draw_colored_polygon(fan, silk)
		for k in [-0.35, 0.0, 0.35]:   # the silk strands
			ci.draw_line(knot + Vector2(px * k * 0.5, px * 0.3), knot + down * hang + Vector2(px * k * 1.4 + sway, 0), silk.darkened(0.3), maxf(px * 0.08, 0.4))
		ci.draw_line(knot + down * 0.3, knot + down * hang * 0.9 + Vector2(sway, 0), silk.lightened(0.3), maxf(px * 0.08, 0.4))
	# ---- guard, last: it sits over the blade's root and the grip's end
	var g := maxf(w * 1.6, 1.2)
	match str(s.get("guard", "bar")):
		"bar":
			_shade(ci, xf * PackedVector2Array([Vector2(-0.35, -g), Vector2(0.35, -g), Vector2(0.35, g), Vector2(-0.35, g)]), gm, ow)
			_shade(ci, xf * _ellipse(Vector2(0, -g), 0.5, 0.5, 8), gm, ow)
			_shade(ci, xf * _ellipse(Vector2(0, g), 0.5, 0.5, 8), gm, ow)
		"disc":
			_shade(ci, xf * _ellipse(Vector2(0, 0), 0.55, g * 0.95, 18), gm, ow)
		"wing":
			_shade(ci, xf * PackedVector2Array([Vector2(-0.4, -0.6), Vector2(0.4, -0.5), Vector2(1.4, -g * 1.25), Vector2(0.2, -g * 0.95),
				Vector2(-0.4, -0.9)]), gm, ow)
			_shade(ci, xf * PackedVector2Array([Vector2(-0.4, 0.6), Vector2(0.4, 0.5), Vector2(1.4, g * 1.25), Vector2(0.2, g * 0.95),
				Vector2(-0.4, 0.9)]), gm, ow)
			_shade(ci, xf * _ellipse(Vector2(0, 0), 0.5, 0.75, 10), gm, ow)
		"crescent":
			var arc := PackedVector2Array()
			for i in 9:
				var a := lerpf(-1.25, 1.25, i / 8.0)
				arc.append(Vector2(-cos(a) * 1.1 + 1.1, sin(a) * g))
			for i in range(8, -1, -1):
				var a2 := lerpf(-1.25, 1.25, i / 8.0)
				arc.append(Vector2(-cos(a2) * 0.6 + 0.4, sin(a2) * g * 0.8))
			_shade(ci, xf * arc, gm, ow)
		"cloud":
			for c in [Vector2(0, -g * 0.7), Vector2(0.3, 0), Vector2(0, g * 0.7)]:
				_shade(ci, xf * _ellipse(c, 0.6, g * 0.42, 12), gm, ow)
			ci.draw_arc(xf * Vector2(0.05, -g * 0.7), px * 0.25, 0.0, PI * 1.5, 6, gm.darkened(0.35), maxf(px * 0.1, 0.5))
			ci.draw_arc(xf * Vector2(0.05, g * 0.7), px * 0.25, 0.0, PI * 1.5, 6, gm.darkened(0.35), maxf(px * 0.1, 0.5))
		"beast":
			# A beast's head swallowing the blade (吞口): brow, eyes, a mouth around the steel.
			_shade(ci, xf * PackedVector2Array([Vector2(-0.6, -g * 0.8), Vector2(0.8, -g * 0.95), Vector2(1.6, -w * 1.2),
				Vector2(1.6, w * 1.2), Vector2(0.8, g * 0.95), Vector2(-0.6, g * 0.8)]), gm, ow)
			if px >= 2.0:
				ci.draw_circle(xf * Vector2(0.5, -g * 0.45), px * 0.22, jc if jewel != "" else OUTLINE)
				ci.draw_circle(xf * Vector2(0.5, g * 0.45), px * 0.22, jc if jewel != "" else OUTLINE)
				ci.draw_line(xf * Vector2(1.6, -w * 1.2), xf * Vector2(1.0, -w * 0.4), OUTLINE, maxf(px * 0.1, 0.5))
				ci.draw_line(xf * Vector2(1.6, w * 1.2), xf * Vector2(1.0, w * 0.4), OUTLINE, maxf(px * 0.1, 0.5))
		"lotus":
			for k in 5:
				var a := lerpf(-1.1, 1.1, k / 4.0)
				var c := Vector2(cos(a) * 0.5, sin(a) * g * 0.8)
				var petal := PackedVector2Array()
				for i in 10:
					var b := TAU * i / 10
					var p := Vector2(cos(b) * 0.95, sin(b) * 0.42).rotated(a)
					petal.append(c + p)
				_shade(ci, xf * petal, gm.lightened(0.06 * k), ow)
	if jewel != "" and str(s.get("guard", "")) != "beast":
		_shade(ci, xf * _ellipse(Vector2(0.1, 0), 0.42, 0.42, 10), jc, ow * 0.8)
		ci.draw_circle(xf * Vector2(0.0, -0.15), maxf(px * 0.12, 0.4), Color(1, 1, 1, 0.7))


## The sword in its scabbard, from `mouth` to `tip`: a shaped, lacquered sheath that follows the
## blade (broad for a saber, slim for a needle), metal bands, then the hilt over the mouth.
## fixed_px > 0 draws at that many pixels per unit (on a sprite, so short swords stay short);
## otherwise the scabbard is stretched to reach `tip`.
static func draw_sheathed(ci: CanvasItem, s: Dictionary, mouth: Vector2, tip: Vector2, t: float, with_sword := true, fixed_px := 0.0) -> void:
	var S = _S()
	var dir := (tip - mouth).normalized()
	var angle := dir.angle()
	var L := blade_len(s) + 0.8
	var px: float = fixed_px if fixed_px > 0.0 else mouth.distance_to(tip) / L
	var xf := Transform2D(angle, mouth) * Transform2D(0.0, Vector2(px, px), 0.0, Vector2.ZERO)
	var ow := clampf(px * 0.18, 0.25, 2.2)
	var lac: Color = S.LACQUERS.get(str(s.get("lacquer", "brown")), S.LACQUERS["brown"])["col"]
	var fit: Color = S.GUARD_METALS.get(str(s.get("fittings", "brass")), S.GUARD_METALS["brass"])
	var w := blade_w(s) * 0.5 + 0.35
	var w2 := w
	match str(s.get("style", "")):
		"dao", "oxtail":
			w2 = w * 1.45
		"butterfly":
			w2 = w * 1.2
		"dadao":
			w2 = w * 1.35
		"needle", "jian":
			w2 = w * 0.85
		"hook":
			w2 = w * 1.2
	var body := PackedVector2Array([Vector2(0, -w), Vector2(L * 0.75, -w2), Vector2(L, -w2 * 0.7), Vector2(L, w2 * 0.7),
		Vector2(L * 0.75, w2), Vector2(0, w)])
	_shade(ci, xf * body, lac, ow)
	ci.draw_line(xf * Vector2(0.4, -w * 0.45), xf * Vector2(L * 0.92, -w2 * 0.5), lac.lightened(0.28), maxf(px * 0.18, 0.6))   # shine
	for band in [[0.0, 1.0], [L * 0.22, 0.5], [L * 0.55, 0.5]]:
		var x0: float = band[0]
		var bw: float = band[1]
		var hw: float = lerpf(w, w2, x0 / L) + 0.12
		_shade(ci, xf * PackedVector2Array([Vector2(x0, -hw), Vector2(x0 + bw, -hw), Vector2(x0 + bw, hw), Vector2(x0, hw)]), fit, ow * 0.8)
	_shade(ci, xf * PackedVector2Array([Vector2(L - 1.6, -w2 * 0.8), Vector2(L, -w2 * 0.7), Vector2(L + 0.5, 0),
		Vector2(L, w2 * 0.7), Vector2(L - 1.6, w2 * 0.8)]), fit, ow * 0.8)                                          # the chape
	if with_sword:
		draw_sword(ci, s, mouth, angle, px, t, true)
