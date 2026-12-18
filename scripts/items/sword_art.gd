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


static func _shapes():
	return load("res://scripts/items/blade_shapes.gd")


## Built from a body and a tip (blade_shapes.gd), unless it is a hook sword, which keeps its crook.
## The blade's centre line at x (0 for a straight blade).
static func _mid(s: Dictionary, L: float, x: float) -> float:
	if not has_parts(s):
		return 0.0
	return _shapes().centre_at(str(s["body"]), str(s["tip"]), L, x)


static func has_parts(s: Dictionary) -> bool:
	return str(s.get("body", "")) != "" and str(s.get("tip", "")) != "" and str(s.get("style", "")) != "hook"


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
	if has_parts(s):
		return _shapes().outline(str(s["body"]), str(s["tip"]), L, w)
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
	var deco: Array = s.get("deco", [])
	var broken: Array = s.get("broken", [])
	if not hilt_only:
		var bp := _wear_blade(s, blade_poly(s), L, w)
		if deco.has("echoes"):
			# Myriad blades: faint copies fanned out behind the real one.
			for k in [-1, 1]:
				var ex := Transform2D(angle + k * 0.09, origin + Vector2(0, -k * px * 1.2).rotated(angle)) * Transform2D(0.0, Vector2(px, px), 0.0, Vector2.ZERO)
				if Geometry2D.triangulate_polygon(ex * bp).size() > 0:
					ci.draw_colored_polygon(ex * bp, Color(steel.r, steel.g, steel.b, 0.28))
		if deco.has("ghost"):
			steel.a = 0.5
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
				half.append(Vector2(p.x, maxf(p.y, _mid(s, L, p.x))))
			if Geometry2D.triangulate_polygon(xf * half).size() > 0:
				ci.draw_colored_polygon(xf * half, steel.darkened(0.16))
			var reach := minf(L * 0.88, _reach(s, L) - 0.4)
			var ridge := PackedVector2Array()
			for k in 13:
				var rx := lerpf(0.4, reach, k / 12.0)
				ridge.append(xf * Vector2(rx, _mid(s, L, rx)))
			ci.draw_polyline(ridge, steel.lightened(0.45), maxf(px * 0.12, 0.5))   # the ridge
		else:
			var edge := PackedVector2Array()
			for p in bp:
				if p.y > _mid(s, L, p.x) + w * 0.3:
					edge.append(p)
			if edge.size() >= 2:
				ci.draw_polyline(xf * edge, steel.lightened(0.5), maxf(px * 0.16, 0.6))                      # the cutting edge
		# A fuller groove near the guard, and the smith's mark.
		if px >= 3.0 and str(s.get("style", "")) != "needle":
			ci.draw_line(xf * Vector2(1.0, -w * 0.25), xf * Vector2(L * 0.35, -w * 0.25), steel.darkened(0.35), maxf(px * 0.08, 0.5))
		steel.a = 1.0
		var deco2: Array = deco if not has_parts(s) else deco.filter(func(d): return not (d in ["hook", "fork", "saw"]))
		_draw_blade_deco(ci, deco2, broken, xf, px, L, w, steel, gm, t, _reach(s, L))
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
			ci.draw_circle(xf * pc, px * 0.3, jc if not broken.has("jewel") else jc.darkened(0.6))
	_draw_pommel_deco(ci, deco, broken, xf, px, pc, steel, t)
	# ---- tassel (nine tassels: three fans, side by side)
	var n_tassels := 3 if deco.has("tassels") and not broken.has("tassel") else 1
	for tk in (n_tassels if str(s.get("tassel", "")) != "" else 0):
		var silk: Color = S.SILKS.get(str(s.get("silk", "red")), S.SILKS["red"])
		var hang := 3.4 if s["tassel"] == "long" else 2.0
		var root: Vector2 = xf * (pc + Vector2((-0.7 if grip != "ring" else -1.4) - tk * 0.9, 0))
		var sway := sin(t * 1.7 + tk * 0.9) * px * 0.4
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
	if jewel != "" and str(s.get("guard", "")) != "beast" and not deco.has("eye"):
		_shade(ci, xf * _ellipse(Vector2(0.1, 0), 0.42, 0.42, 10), jc if not broken.has("jewel") else jc.darkened(0.6), ow * 0.8)
		ci.draw_circle(xf * Vector2(0.0, -0.15), maxf(px * 0.12, 0.4), Color(1, 1, 1, 0.7))
	_draw_guard_deco(ci, deco, broken, xf, px, g, ow, t)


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


# ---------------------------------------------------------------- layers: extras, aspects and wear

## The blade as it is now: a snapped tip ends in a jagged break, a broken blade stops halfway,
## a notched edge has bites out of it.
## How far the blade reaches now: all of it, most of it with the tip gone, half if it snapped.
static func _reach(s: Dictionary, L: float) -> float:
	if bool(s.get("snapped", false)):
		return L * 0.45
	if Array(s.get("broken", [])).has("tip"):
		return L * 0.8
	return L


static func _wear_blade(s: Dictionary, bp: PackedVector2Array, L: float, w: float) -> PackedVector2Array:
	var broken: Array = s.get("broken", [])
	var chipped: Array = s.get("chipped", [])
	if broken.is_empty() and chipped.is_empty():
		return bp
	var cut := _reach(s, L)
	if cut < L:
		var h := w * 4.0 + 4.0
		var mask := PackedVector2Array([Vector2(-1, -h), Vector2(cut, -h), Vector2(cut + 0.5, -w * 0.6), Vector2(cut - 0.4, -w * 0.15),
			Vector2(cut + 0.6, w * 0.3), Vector2(cut - 0.2, w * 0.8), Vector2(cut + 0.3, h), Vector2(-1, h)])
		var res := Geometry2D.intersect_polygons(bp, mask)
		var best := PackedVector2Array()
		for poly in res:
			if poly.size() > best.size():
				best = poly
		if best.size() >= 3:
			bp = best
	if broken.has("edge") or chipped.has("edge"):
		# Bites out of the edge, where the blade met something harder than it.
		for x in [0.38, 0.62]:
			var cx: float = minf(L, cut) * x
			var bite := PackedVector2Array([Vector2(cx - 0.45, w * 3.0), Vector2(cx + 0.45, w * 3.0), Vector2(cx + 0.2, w * 0.55), Vector2(cx - 0.1, w * 0.35)])
			var res2 := Geometry2D.clip_polygons(bp, bite)
			if not res2.is_empty() and res2[0].size() >= 3:
				var big := PackedVector2Array()
				for poly in res2:
					if not Geometry2D.is_polygon_clockwise(poly) and poly.size() > big.size():
						big = poly
				if big.size() < 3:
					big = res2[0]
				bp = big
	return bp


## Decorations laid on the blade by its extras and aspects (sword_data.gd "look": {"deco": [...]}).
static func _draw_blade_deco(ci: CanvasItem, deco: Array, broken: Array, xf: Transform2D, px: float, L0: float, w: float,
		steel: Color, gm: Color, t: float, reach: float = -1.0) -> void:
	if deco.is_empty():
		return
	var lw := maxf(px * 0.12, 0.5)
	var tipx := reach if reach > 0.0 else L0
	if tipx < L0 * 0.6 and (deco.has("hook") or deco.has("fork")):
		broken = broken + ["hook", "fork"]    # snapped off with the rest of the blade
	var L := tipx                              # everything laid along the blade stops where it does
	for d in deco:
		match str(d):
			"rings":
				if broken.has("rings"):
					continue
				for k in 9:
					var c := Vector2(lerpf(L * 0.12, L * 0.62, k / 8.0), -w * 1.05)
					ci.draw_arc(xf * c, px * 0.42, 0.0, TAU, 12, OUTLINE, maxf(px * 0.26, 1.0))
					ci.draw_arc(xf * c, px * 0.42, 0.0, TAU, 12, gm, maxf(px * 0.16, 0.7))
			"saw":
				if broken.has("teeth"):
					continue
				var tooth := PackedVector2Array()
				var x := L * 0.12
				while x < L * 0.58:
					tooth = PackedVector2Array([Vector2(x, -w * 0.9), Vector2(x + 0.25, -w - 0.55), Vector2(x + 0.55, -w * 0.9)])
					_shade(ci, xf * tooth, steel.darkened(0.1), lw * 0.6)
					x += 0.55
			"hook":
				if broken.has("hook"):
					continue
				_shade(ci, xf * PackedVector2Array([Vector2(tipx - 0.2, -w * 0.4), Vector2(tipx - 0.2, -w - 1.1), Vector2(tipx - 1.6, -w - 0.7),
					Vector2(tipx - 0.9, -w - 0.5), Vector2(tipx - 0.9, -w * 0.5)]), steel, lw * 0.8)
			"fork":
				if broken.has("fork"):
					continue
				for sg in [-1.0, 1.0]:
					_shade(ci, xf * PackedVector2Array([Vector2(tipx - 0.9, sg * w * 0.15), Vector2(tipx + 1.1, sg * w * 0.9),
						Vector2(tipx - 0.3, sg * w * 0.75)]), steel, lw * 0.8)
			"stars":
				if broken.has("stars"):
					continue
				var dip := [Vector2(0, 0), Vector2(0.12, 0.35), Vector2(0.27, 0.4), Vector2(0.4, 0.15), Vector2(0.58, 0.0), Vector2(0.8, -0.35), Vector2(1.0, -0.2)]
				for q in dip:
					var c2 := Vector2(L * 0.14 + q.x * L * 0.5, q.y * w)
					ci.draw_circle(xf * c2, maxf(px * 0.22, 0.7), Color(1.0, 0.84, 0.3))
			"sutra":
				if broken.has("sutra") or px < 2.0:
					continue
				var x2 := L * 0.12
				var k2 := 0
				while x2 < L * 0.7:
					var a: Vector2 = Vector2(x2, -w * 0.3)
					ci.draw_line(xf * a, xf * (a + (Vector2(0, w * 0.6) if k2 % 2 == 0 else Vector2(0.35, 0))), Color(0.12, 0.08, 0.06, 0.85), lw * 0.7)
					if k2 % 3 == 0:
						ci.draw_line(xf * (a + Vector2(-0.15, w * 0.3)), xf * (a + Vector2(0.2, w * 0.3)), Color(0.12, 0.08, 0.06, 0.85), lw * 0.7)
					x2 += 0.42
					k2 += 1
			"groove":
				ci.draw_line(xf * Vector2(0.8, -w * 0.15), xf * Vector2(tipx * 0.78, -w * 0.15), steel.darkened(0.5).lerp(Color(0.6, 0.05, 0.05), 0.4), maxf(px * 0.22, 0.8))
			"holes":
				if broken.has("holes"):
					continue
				for k in 5:
					var c3 := Vector2(lerpf(L * 0.2, L * 0.65, k / 4.0), 0)
					ci.draw_circle(xf * c3, maxf(px * 0.24, 0.6), OUTLINE)
			"rime":
				for k in 12:
					var x3 := lerpf(L * 0.1, tipx * 0.95, k / 11.0)
					var sgn := -1.0 if k % 2 == 0 else 1.0
					ci.draw_line(xf * Vector2(x3, sgn * w * 0.85), xf * Vector2(x3 + 0.3, sgn * (w + 0.35)), Color(0.92, 0.97, 1.0, 0.9), lw)
			"sparks":
				var zz := PackedVector2Array()
				for k in 9:
					zz.append(xf * Vector2(lerpf(L * 0.15, tipx * 0.95, k / 8.0), (0.5 if (k + int(t * 8.0)) % 2 == 0 else -0.5) * w))
				ci.draw_polyline(zz, Color(1.0, 0.97, 0.55, 0.9), lw)
			"embers":
				for k in 6:
					var base: Vector2 = xf * Vector2(L * (0.2 + 0.13 * k), -w)
					var rise := fmod(t * 0.6 + k * 0.37, 1.0)
					ci.draw_circle(base + Vector2(sin(t * 2.0 + k) * px * 0.4, -rise * px * 3.0), maxf(px * 0.16 * (1.0 - rise), 0.4), Color(1.0, 0.55, 0.12, 1.0 - rise))
			"veins":
				var vc := Color(0.75, 0.05, 0.1, 0.6 + 0.25 * sin(t * 3.0))
				for k in 3:
					var x4 := L * (0.15 + 0.22 * k)
					ci.draw_polyline(PackedVector2Array([xf * Vector2(x4, w * 0.2), xf * Vector2(x4 + 0.8, -w * 0.3), xf * Vector2(x4 + 1.5, w * 0.1),
						xf * Vector2(x4 + 2.3, -w * 0.25)]), vc, lw)
			"song":
				var tipp: Vector2 = xf * Vector2(tipx, 0)
				for k in 3:
					ci.draw_arc(tipp, px * (0.8 + k * 0.6 + fmod(t, 0.6)), -0.6, 0.6, 8, Color(0.85, 0.9, 1.0, 0.5 - k * 0.12), lw)
			"tears":
				for k in 4:
					var fall := fmod(t * 0.4 + k * 0.29, 1.0)
					var c4: Vector2 = xf * Vector2(L * (0.2 + 0.17 * k), w) + Vector2(0, fall * px * 1.5)
					ci.draw_circle(c4, maxf(px * 0.18, 0.5), Color(0.55, 0.7, 1.0, 0.85 - fall * 0.5))
			"smoke":
				for k in 5:
					var c5: Vector2 = xf * Vector2(L * (0.15 + 0.17 * k), 0) + Vector2(sin(t + k) * px * 0.5, -px * (0.5 + 0.3 * sin(t * 1.3 + k)))
					ci.draw_circle(c5, px * (0.7 + 0.2 * sin(t + k * 2.0)), Color(0.08, 0.04, 0.12, 0.28))
			"sheen":
				var sx := fmod(t * 0.35, 1.0) * L
				ci.draw_line(xf * Vector2(sx, -w), xf * Vector2(sx + 0.8, w), Color(1, 1, 1, 0.7), maxf(px * 0.35, 1.0))
			"petals":
				for k in 3:
					var fall2 := fmod(t * 0.3 + k * 0.33, 1.0)
					var c6: Vector2 = xf * Vector2(L * (0.3 + 0.2 * k), 0) + Vector2(sin(t * 1.5 + k) * px, fall2 * px * 3.0)
					ci.draw_colored_polygon(_ellipse(c6, maxf(px * 0.3, 0.8), maxf(px * 0.17, 0.5), 8), Color(1.0, 0.75, 0.85, 1.0 - fall2))
			"ribs":
				for k in 7:
					var x5 := lerpf(L * 0.1, tipx * 0.8, k / 6.0)
					ci.draw_line(xf * Vector2(x5, -w * 0.85), xf * Vector2(x5 + 0.25, w * 0.85), Color(0.95, 0.9, 0.78), maxf(px * 0.2, 0.7))
			"drips":
				for k in 3:
					var drop := fmod(t * 0.5 + k * 0.4, 1.0)
					var c7: Vector2 = xf * Vector2(L * (0.3 + 0.2 * k), w) + Vector2(0, drop * px * 1.2)
					ci.draw_circle(c7, maxf(px * 0.2, 0.5), Color(0.5, 0.85, 0.2, 0.9))
			"qi":
				for k in 4:
					var c8: Vector2 = xf * Vector2(L * (0.2 + 0.18 * k), 0)
					ci.draw_arc(c8, px * (1.0 + 0.3 * sin(t * 2.0 + k)), t + k, t + k + 2.0, 10, Color(0.45, 0.95, 0.6, 0.45), lw)
			"gold":
				for k in 4:
					var tw := 0.5 + 0.5 * sin(t * 3.0 + k * 1.7)
					var c9: Vector2 = xf * Vector2(L * (0.15 + 0.2 * k), (k % 2 - 0.5) * w)
					ci.draw_line(c9 - Vector2(px * 0.4 * tw, 0), c9 + Vector2(px * 0.4 * tw, 0), Color(1, 0.95, 0.7, tw), lw)
					ci.draw_line(c9 - Vector2(0, px * 0.4 * tw), c9 + Vector2(0, px * 0.4 * tw), Color(1, 0.95, 0.7, tw), lw)


## Things that hang off the pommel: a chain, or a second blade.
static func _draw_pommel_deco(ci: CanvasItem, deco: Array, broken: Array, xf: Transform2D, px: float, pc: Vector2, steel: Color, t: float) -> void:
	if deco.has("pommel_blade") and not broken.has("pommel_blade"):
		_shade(ci, xf * PackedVector2Array([Vector2(pc.x - 0.3, -0.45), Vector2(pc.x - 3.2, 0), Vector2(pc.x - 0.3, 0.45)]), steel, clampf(px * 0.18, 0.25, 2.2))
	if deco.has("chain") and not broken.has("chain"):
		var root: Vector2 = xf * (pc + Vector2(-0.6, 0))
		for k in 7:
			var c: Vector2 = root + Vector2(-px * 0.7 * k, px * (0.25 * k * k * 0.18 + 0.3 * sin(t + k * 0.5)))
			ci.draw_arc(c, maxf(px * 0.3, 0.8), 0.0, TAU, 8, Color(0.45, 0.46, 0.5), maxf(px * 0.12, 0.6))


## Things set in the guard: an eye that blinks, a rooster's crest.
static func _draw_guard_deco(ci: CanvasItem, deco: Array, broken: Array, xf: Transform2D, px: float, g: float, ow: float, t: float) -> void:
	if deco.has("comb") and not broken.has("comb"):
		var crest := PackedVector2Array([Vector2(-0.4, -g * 0.8)])
		for k in 5:
			crest.append(Vector2(-0.3 + k * 0.35, -g - 0.9 - 0.25 * (k % 2)))
			crest.append(Vector2(-0.15 + k * 0.35, -g - 0.35))
		crest.append(Vector2(1.4, -g * 0.8))
		_shade(ci, xf * crest, Color(0.85, 0.12, 0.1), ow)
	if deco.has("eye"):
		var c: Vector2 = xf * Vector2(0.15, 0)
		if broken.has("eye"):
			ci.draw_line(c - Vector2(px * 0.5, 0), c + Vector2(px * 0.5, 0), OUTLINE, maxf(px * 0.15, 0.8))
			return
		var open := 1.0 if fmod(t, 4.0) > 0.15 else 0.15   # it blinks
		ci.draw_colored_polygon(_ellipse(c, px * 0.55, px * 0.38 * open, 12), Color(0.95, 0.92, 0.82))
		ci.draw_circle(c, px * 0.22 * open, Color(0.75, 0.55, 0.1))
		ci.draw_circle(c, px * 0.1 * open, OUTLINE)
