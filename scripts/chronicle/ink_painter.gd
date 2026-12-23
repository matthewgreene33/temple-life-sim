extends RefCounted
## Procedural ink-wash painting for the Chronicle scroll (disciple-sprites.md §5, "Ink wash").
## Everything is drawn with CanvasItem calls, seeded per panel so a scroll always paints the
## same way. Only ink greys plus a little seal-red vermilion for blood, fire and eyes.
##
## paint_panel(ci, rect, panel, people) is the entry point. Each moment kind has a scene;
## unknown kinds get a landscape with the actors standing in it.

const PAPER := Color(0.925, 0.886, 0.800)
const PAPER_DARK := Color(0.86, 0.81, 0.71)
const INK := Color(0.075, 0.066, 0.06)
const RED := Color(0.72, 0.13, 0.10)
const FLAME := Color(0.86, 0.38, 0.12)


static func ink(a: float) -> Color:
	return Color(INK.r, INK.g, INK.b, clampf(a, 0.0, 1.0))


static func font() -> Font:
	return ThemeDB.fallback_font


# ---------------------------------------------------------------- primitives

## A vertical wash: alpha a_top at y0 fading to a_bot at y1, across x0..x1.
static func wash_rect(ci: CanvasItem, r: Rect2, a_top: float, a_bot: float, col := INK) -> void:
	var c0 := Color(col.r, col.g, col.b, a_top)
	var c1 := Color(col.r, col.g, col.b, a_bot)
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c0, c0, c1, c1]))


static func ellipse_pts(c: Vector2, rx: float, ry: float, n: int = 20, rot: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	return pts


static func blob(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, rng: RandomNumberGenerator, wobble := 0.12) -> void:
	var pts := PackedVector2Array()
	var n := 18
	for i in n:
		var a := TAU * i / n
		var k := 1.0 + rng.randf_range(-wobble, wobble)
		pts.append(c + Vector2(cos(a) * rx * k, sin(a) * ry * k))
	ci.draw_colored_polygon(pts, col)


## A tapering brush stroke along pts: thick at w0, thin at w1, with a dry-brush echo.
static func brush(ci: CanvasItem, pts: PackedVector2Array, w0: float, w1: float, col: Color, rng: RandomNumberGenerator = null, dry := true) -> void:
	if pts.size() < 2:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var t := float(i) / float(n - 1)
		var dir: Vector2
		if i == 0:
			dir = pts[1] - pts[0]
		elif i == n - 1:
			dir = pts[n - 1] - pts[n - 2]
		else:
			dir = pts[i + 1] - pts[i - 1]
		var nrm := dir.normalized().orthogonal()
		# Pressure: swell in the first third, taper to the tip.
		var w := lerpf(w0, w1, t) * (0.75 + 0.35 * sin(minf(t * 3.0, 1.0) * PI * 0.5))
		left.append(pts[i] + nrm * w * 0.5)
		right.append(pts[i] - nrm * w * 0.5)
	right.reverse()
	var poly := left + right
	if Geometry2D.triangulate_polygon(poly).size() > 0:
		ci.draw_colored_polygon(poly, col)
	else:
		ci.draw_polyline(pts, col, maxf(1.0, (w0 + w1) * 0.5), true)
	if dry and rng != null:
		var off := Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
		var echo := PackedVector2Array()
		for p in pts:
			echo.append(p + off)
		ci.draw_polyline(echo, Color(col.r, col.g, col.b, col.a * 0.35), 1.0, true)


## A smooth curve through control points (Catmull-Rom), for brush paths.
static func curve(ctrl: Array, steps := 8) -> PackedVector2Array:
	var out := PackedVector2Array()
	if ctrl.size() < 2:
		for c in ctrl:
			out.append(c)
		return out
	for i in ctrl.size() - 1:
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, ctrl.size() - 1)]
		for s in steps:
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(ctrl[ctrl.size() - 1])
	return out


# ---------------------------------------------------------------- landscape

static func mountains(ci: CanvasItem, r: Rect2, rng: RandomNumberGenerator, layers := 3, base_y := 0.72) -> void:
	for L in layers:
		var depth := float(L) / maxf(1.0, layers - 1)     # 0 far .. 1 near
		var a := lerpf(0.10, 0.42, depth)
		var top := r.position.y + r.size.y * lerpf(0.12, 0.38, depth) + rng.randf_range(-10, 10)
		var bottom := r.position.y + r.size.y * (base_y + 0.05 * depth)
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var x := r.position.x - 10.0
		var peaks := rng.randi_range(2, 4)
		var step := (r.size.x + 20.0) / (peaks * 4)
		var i := 0
		while x <= r.end.x + 10.0:
			var phase := float(i % 4) / 4.0
			var h := sin(phase * PI) * rng.randf_range(0.5, 1.0)
			var y := lerpf(bottom - 10.0, top, h) + rng.randf_range(-6, 6)
			pts.append(Vector2(x, y))
			cols.append(ink(a))
			x += step
			i += 1
		# Close downward with transparent base: mist rising off the foot of the mountain.
		pts.append(Vector2(r.end.x + 10.0, bottom))
		cols.append(ink(0.0))
		pts.append(Vector2(r.position.x - 10.0, bottom))
		cols.append(ink(0.0))
		_fan_polygon(ci, pts, cols)
		# Ridge line in darker ink.
		var ridge := PackedVector2Array()
		for k in pts.size() - 2:
			ridge.append(pts[k])
		ci.draw_polyline(ridge, ink(a + 0.2), 1.2 + depth, true)
		# A few texture strokes (cun) down the slopes.
		for k in range(1, ridge.size() - 1):
			if rng.randf() < 0.5:
				var p := ridge[k]
				var q := p + Vector2(rng.randf_range(-8, 8), rng.randf_range(16, 40) * (1.0 + depth))
				brush(ci, PackedVector2Array([p, p.lerp(q, 0.5) + Vector2(rng.randf_range(-4, 4), 0), q]), 2.0 + depth * 2.0, 0.3, ink(a * 0.8), null, false)


## Polygons with per-vertex colours need to be convex-ish; split a ridge into vertical strips.
static func _fan_polygon(ci: CanvasItem, pts: PackedVector2Array, cols: PackedColorArray) -> void:
	var n := pts.size() - 2
	var b0 := pts[n]       # bottom right
	var b1 := pts[n + 1]   # bottom left
	var by := b0.y
	for k in n - 1:
		var p := pts[k]
		var q := pts[k + 1]
		var quad := PackedVector2Array([p, q, Vector2(q.x, by), Vector2(p.x, by)])
		ci.draw_polygon(quad, PackedColorArray([cols[k], cols[k + 1], cols[n], cols[n + 1]]))
	var _unused := b1


static func ground(ci: CanvasItem, r: Rect2, y: float, rng: RandomNumberGenerator) -> void:
	wash_rect(ci, Rect2(r.position.x, y, r.size.x, r.end.y - y), 0.05, 0.16)
	var pts := PackedVector2Array()
	var x := r.position.x
	while x < r.end.x:
		pts.append(Vector2(x, y + rng.randf_range(-2, 2)))
		x += r.size.x / 10.0
	pts.append(Vector2(r.end.x, y))
	brush(ci, pts, 2.5, 0.8, ink(0.55), rng)
	for i in 6:
		var gx := rng.randf_range(r.position.x + 10, r.end.x - 10)
		var gy := y + rng.randf_range(4, r.end.y - y - 4)
		brush(ci, PackedVector2Array([Vector2(gx, gy), Vector2(gx + rng.randf_range(8, 22), gy - rng.randf_range(0, 3))]), 1.6, 0.2, ink(0.3), null, false)


static func pine(ci: CanvasItem, base: Vector2, h: float, rng: RandomNumberGenerator, a := 0.8) -> void:
	var lean := rng.randf_range(-0.25, 0.25)
	var trunk := curve([base, base + Vector2(h * lean * 0.4, -h * 0.5), base + Vector2(h * lean, -h)], 6)
	brush(ci, trunk, h * 0.07, h * 0.03, ink(a), rng)
	for i in 4:
		var t := 0.45 + i * 0.17
		var p := trunk[int(t * (trunk.size() - 1))]
		var w := h * (0.45 - i * 0.07)
		var side := -1.0 if i % 2 == 0 else 1.0
		var c := p + Vector2(side * w * 0.25, 0)
		blob(ci, c, w * 0.5, h * 0.055, ink(a * 0.55), rng, 0.25)
		for k in 7:
			var nx := c.x + rng.randf_range(-w * 0.5, w * 0.5)
			ci.draw_line(Vector2(nx, c.y), Vector2(nx + rng.randf_range(-3, 3), c.y - h * 0.05), ink(a * 0.7), 1.0, true)


static func moon(ci: CanvasItem, c: Vector2, rad: float, night := true) -> void:
	if night:
		ci.draw_circle(c, rad * 1.8, Color(PAPER.r, PAPER.g, PAPER.b, 0.25))
	ci.draw_circle(c, rad, PAPER)
	ci.draw_arc(c, rad, 0, TAU, 40, ink(0.35), 1.2, true)


static func night_sky(ci: CanvasItem, r: Rect2, rng: RandomNumberGenerator) -> void:
	wash_rect(ci, Rect2(r.position, Vector2(r.size.x, r.size.y * 0.75)), 0.42, 0.12)
	moon(ci, r.position + Vector2(r.size.x * rng.randf_range(0.65, 0.85), r.size.y * 0.18), r.size.y * 0.07)


static func clouds(ci: CanvasItem, r: Rect2, rng: RandomNumberGenerator, n := 3) -> void:
	for i in n:
		var c := r.position + Vector2(rng.randf_range(0.1, 0.9) * r.size.x, rng.randf_range(0.1, 0.3) * r.size.y)
		var pts: Array = []
		for k in 5:
			pts.append(c + Vector2(k * 14.0 - 28.0, sin(k * 1.7) * 5.0))
		ci.draw_polyline(curve(pts, 5), ink(0.28), 1.2, true)
		ci.draw_arc(c + Vector2(-20, -4), 8, PI, TAU, 10, ink(0.28), 1.2, true)


# ---------------------------------------------------------------- buildings and things

static func temple_hall(ci: CanvasItem, base: Vector2, w: float, rng: RandomNumberGenerator, a := 0.85) -> void:
	var h := w * 0.42
	# Platform and steps
	ci.draw_rect(Rect2(base.x - w * 0.55, base.y - h * 0.12, w * 1.1, h * 0.12), ink(a * 0.35))
	for i in 3:
		ci.draw_line(Vector2(base.x - w * 0.12, base.y - h * 0.04 * i), Vector2(base.x + w * 0.12, base.y - h * 0.04 * i), ink(a * 0.6), 1.0)
	# Pillars and wall
	var wall_top := base.y - h * 0.55
	ci.draw_rect(Rect2(base.x - w * 0.4, wall_top, w * 0.8, h * 0.43), ink(a * 0.12))
	for i in 5:
		var x := base.x - w * 0.4 + i * w * 0.2
		brush(ci, PackedVector2Array([Vector2(x, base.y - h * 0.12), Vector2(x, wall_top)]), 3.0, 2.5, ink(a), null, false)
	# Door
	ci.draw_rect(Rect2(base.x - w * 0.07, base.y - h * 0.38, w * 0.14, h * 0.26), ink(a * 0.55))
	# Roof with upturned eaves
	var eave_l := Vector2(base.x - w * 0.62, wall_top - h * 0.02)
	var eave_r := Vector2(base.x + w * 0.62, wall_top - h * 0.02)
	var roof := PackedVector2Array([
		eave_l + Vector2(-6, -14),
		eave_l + Vector2(w * 0.12, 0),
		Vector2(base.x, wall_top + 4),
		eave_r + Vector2(-w * 0.12, 0),
		eave_r + Vector2(6, -14),
		Vector2(base.x + w * 0.3, wall_top - h * 0.32),
		Vector2(base.x - w * 0.3, wall_top - h * 0.32),
	])
	ci.draw_colored_polygon(roof, ink(a * 0.8))
	brush(ci, curve([eave_l + Vector2(-6, -14), eave_l + Vector2(w * 0.15, 2), Vector2(base.x, wall_top + 2), eave_r + Vector2(-w * 0.15, 2), eave_r + Vector2(6, -14)], 6), 4.0, 2.0, ink(a), rng)
	# Ridge ornaments
	ci.draw_line(Vector2(base.x - w * 0.3, wall_top - h * 0.32), Vector2(base.x + w * 0.3, wall_top - h * 0.32), ink(a), 3.0)
	for sx in [-1.0, 1.0]:
		brush(ci, curve([Vector2(base.x + sx * w * 0.3, wall_top - h * 0.32), Vector2(base.x + sx * w * 0.34, wall_top - h * 0.42), Vector2(base.x + sx * w * 0.29, wall_top - h * 0.45)], 4), 3.0, 0.6, ink(a), null, false)


static func gate(ci: CanvasItem, base: Vector2, w: float, rng: RandomNumberGenerator) -> void:
	var h := w * 0.9
	for sx in [-1.0, 1.0]:
		brush(ci, PackedVector2Array([base + Vector2(sx * w * 0.4, 0), base + Vector2(sx * w * 0.4, -h)]), 6.0, 5.0, ink(0.85), rng)
	brush(ci, curve([base + Vector2(-w * 0.62, -h - 6), base + Vector2(0, -h + 4), base + Vector2(w * 0.62, -h - 6)], 6), 7.0, 4.0, ink(0.9), rng)
	ci.draw_line(base + Vector2(-w * 0.45, -h * 0.82), base + Vector2(w * 0.45, -h * 0.82), ink(0.8), 3.0)
	ci.draw_rect(Rect2(base + Vector2(-w * 0.12, -h * 0.8), Vector2(w * 0.24, h * 0.12)), ink(0.25))


static func chest(ci: CanvasItem, base: Vector2, s: float, open := false) -> void:
	var r := Rect2(base + Vector2(-s, -s * 1.1), Vector2(s * 2.0, s * 1.1))
	ci.draw_rect(r, ink(0.35))
	ci.draw_rect(r, ink(0.85), false, 1.5)
	ci.draw_line(r.position + Vector2(0, s * 0.35), Vector2(r.end.x, r.position.y + s * 0.35), ink(0.8), 1.2)
	if open:
		ci.draw_colored_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x + s * 0.3, r.position.y - s * 0.9), Vector2(r.position.x + s * 0.3, r.position.y - s * 0.9)]), ink(0.5))
		ci.draw_rect(Rect2(r.position + Vector2(s * 0.2, s * 0.1), Vector2(s * 1.6, s * 0.2)), ink(0.9))
	else:
		ci.draw_rect(Rect2(base + Vector2(-s * 0.12, -s * 0.85), Vector2(s * 0.24, s * 0.24)), ink(0.9))


static func bowl(ci: CanvasItem, c: Vector2, s: float, spilled := false) -> void:
	ci.draw_arc(c, s, 0, PI, 12, ink(0.85), 2.0, true)
	ci.draw_line(c + Vector2(-s, 0), c + Vector2(s, 0), ink(0.85), 1.5)
	if spilled:
		ci.draw_colored_polygon(ellipse_pts(c + Vector2(s * 1.8, s * 0.9), s * 1.4, s * 0.35), ink(0.18))


static func incense_burner(ci: CanvasItem, base: Vector2, s: float, rng: RandomNumberGenerator) -> void:
	ci.draw_colored_polygon(PackedVector2Array([base + Vector2(-s, -s * 0.8), base + Vector2(s, -s * 0.8), base + Vector2(s * 0.7, 0), base + Vector2(-s * 0.7, 0)]), ink(0.75))
	for i in 3:
		var x := base.x + (i - 1) * s * 0.4
		ci.draw_line(Vector2(x, base.y - s * 0.8), Vector2(x, base.y - s * 1.6), ink(0.8), 1.2)
		var pts: Array = []
		for k in 6:
			pts.append(Vector2(x + sin(k * 1.3 + i + rng.randf()) * 6.0, base.y - s * 1.6 - k * s * 0.45))
		ci.draw_polyline(curve(pts, 4), ink(0.25), 1.0, true)


static func bell(ci: CanvasItem, c: Vector2, s: float) -> void:
	ci.draw_line(c + Vector2(-s * 1.6, -s * 1.4), c + Vector2(s * 1.6, -s * 1.4), ink(0.9), 4.0)
	ci.draw_line(c + Vector2(0, -s * 1.4), c + Vector2(0, -s * 1.0), ink(0.9), 2.0)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.55, -s), c + Vector2(s * 0.55, -s), c + Vector2(s * 0.8, s * 0.6), c + Vector2(-s * 0.8, s * 0.6)]), ink(0.7))
	for i in 3:
		ci.draw_line(c + Vector2(-s * 0.6, -s * 0.5 + i * s * 0.35), c + Vector2(s * 0.6, -s * 0.5 + i * s * 0.35), ink(0.95), 1.0)
	for k in 3:
		ci.draw_arc(c + Vector2(s * 1.3, 0), s * (0.5 + k * 0.4), -0.6, 0.6, 8, ink(0.4 - k * 0.1), 1.2, true)


static func fortune_cup(ci: CanvasItem, base: Vector2, s: float, rng: RandomNumberGenerator) -> void:
	for i in 7:
		var x := base.x + rng.randf_range(-s * 0.4, s * 0.4)
		ci.draw_line(Vector2(x, base.y - s * 1.1), Vector2(x + rng.randf_range(-4, 4), base.y - s * 2.0), ink(0.75), 1.5)
	ci.draw_rect(Rect2(base + Vector2(-s * 0.5, -s * 1.2), Vector2(s, s * 1.2)), ink(0.65))
	# The one that fell out
	ci.draw_line(base + Vector2(s * 0.8, -2), base + Vector2(s * 2.0, -s * 0.3), RED, 2.0)


static func fire(ci: CanvasItem, base: Vector2, w: float, h: float, rng: RandomNumberGenerator) -> void:
	for i in 7:
		var x := base.x + rng.randf_range(-w * 0.5, w * 0.5)
		var fh := h * rng.randf_range(0.4, 1.0)
		var tip := Vector2(x + rng.randf_range(-12, 12), base.y - fh)
		var pts := curve([Vector2(x - w * 0.08, base.y), Vector2(x - w * 0.04, base.y - fh * 0.5), tip, Vector2(x + w * 0.05, base.y - fh * 0.45), Vector2(x + w * 0.08, base.y)], 4)
		if pts.size() >= 3:
			ci.draw_colored_polygon(pts, Color(FLAME.r, FLAME.g, FLAME.b, 0.35))
		ci.draw_polyline(pts, Color(RED.r, RED.g, RED.b, 0.7), 1.2, true)
	for i in 4:
		var sx := base.x + rng.randf_range(-w * 0.4, w * 0.4)
		var pts2: Array = []
		for k in 6:
			pts2.append(Vector2(sx + sin(k * 1.1 + i) * 10.0, base.y - h - k * 16.0))
		ci.draw_polyline(curve(pts2, 4), ink(0.35), 3.0, true)


static func blood(ci: CanvasItem, c: Vector2, s: float, rng: RandomNumberGenerator) -> void:
	for i in 4:
		ci.draw_circle(c + Vector2(rng.randf_range(-s, s), rng.randf_range(-s * 0.3, s * 0.3)), rng.randf_range(1.0, s * 0.25), Color(RED.r, RED.g, RED.b, 0.75))


# ---------------------------------------------------------------- people

## An ink figure. tone (0..1) from the person's robe colour sets how dark their robe wash is,
## so the same people are recognisable from panel to panel. pose: stand, bow, fight, fallen,
## sneak, pray, run, cheer, sit, point. facing: 1 right, -1 left.
static func figure(ci: CanvasItem, base: Vector2, s: float, person: Dictionary, pose := "stand", facing := 1.0, rng: RandomNumberGenerator = null, show_name := true) -> void:
	var tone := float(person.get("tone", 0.5))
	var robe_a := lerpf(0.75, 0.2, clampf(tone, 0.0, 1.0))
	var f := facing
	if pose == "fallen":
		var body := PackedVector2Array([base + Vector2(-s * 1.1, 0), base + Vector2(s * 0.7, -s * 0.05), base + Vector2(s * 0.7, -s * 0.45), base + Vector2(-s * 1.0, -s * 0.4)])
		ci.draw_colored_polygon(body, ink(robe_a))
		ci.draw_polyline(body + PackedVector2Array([body[0]]), ink(0.85), 1.3, true)
		ci.draw_circle(base + Vector2(s * 1.0 * f if f > 0 else -s * 1.35, -s * 0.25), s * 0.26, PAPER)
		ci.draw_arc(base + Vector2(s * 1.0 * f if f > 0 else -s * 1.35, -s * 0.25), s * 0.26, 0, TAU, 14, ink(0.9), 1.3, true)
		if rng != null:
			blood(ci, base + Vector2(0, 2), s * 0.6, rng)
		if show_name:
			_name(ci, base + Vector2(0, s * 0.45), person)
		return
	var lean := 0.0
	var crouch := 1.0
	match pose:
		"bow":
			lean = 0.35 * f
		"sneak":
			lean = 0.25 * f
			crouch = 0.8
		"run":
			lean = 0.3 * f
		"sit", "pray":
			crouch = 0.6
	var hip := base + Vector2(0, -s * 0.9 * crouch)
	var neck := hip + Vector2(lean * s * 1.2, -s * 1.1 * crouch)
	var head := neck + Vector2(lean * s * 0.3, -s * 0.32)
	# Robe: a trapezoid from shoulders to hem, hem flared.
	var hem_w := s * (0.75 if pose != "sit" and pose != "pray" else 1.0)
	var robe := PackedVector2Array([
		neck + Vector2(-s * 0.32, 0), neck + Vector2(s * 0.32, 0),
		base + Vector2(hem_w, 0), base + Vector2(-hem_w, 0)])
	ci.draw_colored_polygon(robe, ink(robe_a))
	ci.draw_polyline(PackedVector2Array([robe[0], robe[3]]), ink(0.85), 1.4, true)
	ci.draw_polyline(PackedVector2Array([robe[1], robe[2]]), ink(0.85), 1.4, true)
	ci.draw_line(robe[2], robe[3], ink(0.6), 1.0)
	# Sash
	var sash_y := lerpf(neck.y, base.y, 0.42)
	ci.draw_line(Vector2(lerpf(robe[0].x, robe[3].x, 0.42), sash_y), Vector2(lerpf(robe[1].x, robe[2].x, 0.42), sash_y), ink(0.9), 2.0)
	# Legs for running and fighting
	if pose in ["run", "fight", "sneak"]:
		ci.draw_line(base + Vector2(-hem_w * 0.4, 0), base + Vector2(-hem_w * 0.9 * f, s * 0.15), ink(0.9), 2.0)
		ci.draw_line(base + Vector2(hem_w * 0.4, 0), base + Vector2(hem_w * 1.0 * f, s * 0.1), ink(0.9), 2.0)
	# Arms (sleeves)
	var sh := neck + Vector2(s * 0.25 * f, s * 0.08)
	var sh2 := neck + Vector2(-s * 0.25 * f, s * 0.08)
	match pose:
		"fight":
			var hand := sh + Vector2(s * 0.9 * f, -s * 0.15)
			brush(ci, PackedVector2Array([sh, sh.lerp(hand, 0.5) + Vector2(0, s * 0.12), hand]), s * 0.32, s * 0.15, ink(robe_a + 0.15), rng)
			# Blade
			brush(ci, PackedVector2Array([hand, hand + Vector2(s * 1.3 * f, -s * 0.9)]), 2.5, 0.8, ink(0.95), null, false)
			brush(ci, PackedVector2Array([sh2, sh2 + Vector2(-s * 0.5 * f, s * 0.2)]), s * 0.3, s * 0.15, ink(robe_a + 0.15), rng)
		"cheer":
			brush(ci, PackedVector2Array([sh, sh + Vector2(s * 0.3 * f, -s * 0.8)]), s * 0.28, s * 0.12, ink(robe_a + 0.15), rng)
			brush(ci, PackedVector2Array([sh2, sh2 + Vector2(-s * 0.3 * f, -s * 0.8)]), s * 0.28, s * 0.12, ink(robe_a + 0.15), rng)
		"point", "sneak":
			brush(ci, PackedVector2Array([sh, sh + Vector2(s * 0.9 * f, s * 0.1)]), s * 0.3, s * 0.12, ink(robe_a + 0.15), rng)
		"pray", "bow":
			var c := neck + Vector2(s * 0.3 * f, s * 0.35)
			brush(ci, PackedVector2Array([sh, c]), s * 0.3, s * 0.18, ink(robe_a + 0.15), rng)
			brush(ci, PackedVector2Array([sh2, c]), s * 0.3, s * 0.18, ink(robe_a + 0.15), rng)
		_:
			brush(ci, PackedVector2Array([sh, sh + Vector2(s * 0.15 * f, s * 0.75)]), s * 0.34, s * 0.22, ink(robe_a + 0.15), rng)
			brush(ci, PackedVector2Array([sh2, sh2 + Vector2(-s * 0.15 * f, s * 0.75)]), s * 0.34, s * 0.22, ink(robe_a + 0.15), rng)
	# Head: paper face, ink outline, topknot or bald by role.
	var hr := s * 0.27
	ci.draw_circle(head, hr, PAPER)
	ci.draw_arc(head, hr, 0, TAU, 16, ink(0.9), 1.4, true)
	if person.get("role", "") in ["prior", "incense"]:
		ci.draw_arc(head, hr * 0.7, PI * 1.1, PI * 1.9, 8, ink(0.3), 1.0, true)
	else:
		ci.draw_colored_polygon(ellipse_pts(head + Vector2(0, -hr * 0.55), hr * 0.95, hr * 0.5), ink(0.9))
		ci.draw_circle(head + Vector2(0, -hr * 1.15), hr * 0.32, ink(0.9))
	ci.draw_circle(head + Vector2(hr * 0.45 * f, -hr * 0.05), 1.2, ink(1.0))
	if person.get("blade", "") != "" and pose != "fight":
		ci.draw_line(neck + Vector2(-s * 0.45 * f, -s * 0.15), neck + Vector2(s * 0.3 * f, s * 0.9), ink(0.9), 2.0)
	if show_name:
		_name(ci, base + Vector2(0, s * 0.42), person)


static func _name(ci: CanvasItem, at: Vector2, person: Dictionary) -> void:
	var fnt := font()
	var nm: String = str(person.get("given", person.get("name", "")))
	if nm == "":
		return
	var w := fnt.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	ci.draw_string(fnt, at + Vector2(-w * 0.5, 8), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink(0.7))


# ---------------------------------------------------------------- beasts

static func beast(ci: CanvasItem, c: Vector2, s: float, body: String, rng: RandomNumberGenerator, facing := -1.0, slain := false) -> void:
	var f := facing
	match body:
		"toad":
			blob(ci, c, s * 1.3, s * 0.85, ink(0.7), rng, 0.08)
			for sx in [-1.0, 1.0]:
				brush(ci, curve([c + Vector2(sx * s * 0.9, s * 0.4), c + Vector2(sx * s * 1.5, s * 0.6), c + Vector2(sx * s * 1.4, s * 0.95)], 4), s * 0.35, s * 0.12, ink(0.8), rng)
			for k in 8:
				ci.draw_circle(c + Vector2(rng.randf_range(-s, s), rng.randf_range(-s * 0.6, s * 0.3)), rng.randf_range(2, 5), ink(0.95))
			var eye := c + Vector2(s * 0.7 * f, -s * 0.6)
			ci.draw_circle(eye, s * 0.2, PAPER)
			ci.draw_circle(eye, s * 0.09, RED if not slain else ink(0.9))
		"centipede":
			var pts: Array = []
			for k in 10:
				pts.append(c + Vector2(-f * (k - 4.5) * s * 0.45, sin(k * 0.9) * s * 0.35))
			for k in pts.size():
				var p: Vector2 = pts[k]
				ci.draw_circle(p, s * 0.32, ink(0.75))
				ci.draw_line(p, p + Vector2(-s * 0.2, s * 0.6), ink(0.9), 1.4)
				ci.draw_line(p, p + Vector2(s * 0.2, s * 0.6), ink(0.9), 1.4)
			var head: Vector2 = pts[0]
			ci.draw_circle(head, s * 0.42, ink(0.9))
			ci.draw_line(head, head + Vector2(f * s * 0.6, -s * 0.7), ink(0.9), 1.6)
			ci.draw_line(head, head + Vector2(f * s * 0.8, -s * 0.4), ink(0.9), 1.6)
			ci.draw_circle(head + Vector2(f * s * 0.18, -s * 0.1), 2.5, RED if not slain else PAPER)
		_:  # snake and anything unknown
			var pts2: Array = []
			for k in 9:
				pts2.append(c + Vector2(-f * (k - 4) * s * 0.55, sin(k * 1.1) * s * 0.55 - (s * 0.5 if k == 0 and not slain else 0.0)))
			var path := curve(pts2, 6)
			brush(ci, path, s * 0.75, s * 0.12, ink(0.78), rng)
			# Scales: short strokes along the body
			for k in range(2, path.size() - 4, 3):
				ci.draw_arc(path[k], s * 0.16, 0.2, PI - 0.2, 5, Color(PAPER.r, PAPER.g, PAPER.b, 0.6), 1.0, true)
			var head2: Vector2 = pts2[0]
			blob(ci, head2, s * 0.45, s * 0.3, ink(0.9), rng, 0.05)
			ci.draw_circle(head2 + Vector2(f * s * 0.15, -s * 0.08), 2.5, RED if not slain else PAPER)
			if not slain:
				ci.draw_line(head2 + Vector2(f * s * 0.42, 0), head2 + Vector2(f * s * 0.75, s * 0.05), RED, 1.2)
	if slain:
		blood(ci, c + Vector2(0, s * 0.6), s, rng)


# ---------------------------------------------------------------- scenes

## Paint one moment into rect r. people: id -> snapshot from chronicle.gd.
static func paint_panel(ci: CanvasItem, r: Rect2, panel: Dictionary, people: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(panel.get("seed", 1))
	var kind: String = str(panel.get("kind", "generic"))
	var actors: Array = []
	for id in panel.get("actors", []):
		var key = id
		if not people.has(key):
			key = str(id)     # after a JSON round trip, keys are strings
		if people.has(key):
			actors.append(people[key])
	var subs: Dictionary = panel.get("subs", {})
	var gy := r.position.y + r.size.y * 0.8
	var cx := r.position.x + r.size.x * 0.5
	var s := r.size.y * 0.085       # figure scale

	match kind:
		"theft", "theft_found":
			if kind == "theft":
				night_sky(ci, r, rng)
			else:
				clouds(ci, r, rng, 2)
			mountains(ci, r, rng, 2, 0.6)
			temple_hall(ci, Vector2(r.position.x + r.size.x * 0.28, gy - 6), r.size.x * 0.42, rng, 0.45)
			ground(ci, r, gy, rng)
			chest(ci, Vector2(cx + r.size.x * 0.12, gy), s * 0.8, true)
			if kind == "theft":
				if actors.size() > 0:
					figure(ci, Vector2(cx - s * 0.6, gy), s, actors[0], "sneak", 1.0, rng)
				# Footprints in the dust
				for k in 5:
					ci.draw_colored_polygon(ellipse_pts(Vector2(cx - s * 2.5 - k * s * 0.7, gy + 8 + (k % 2) * 6), 3.5, 2.0, 8), ink(0.45))
			else:
				var victim = actors[1] if actors.size() > 1 else (actors[0] if actors.size() > 0 else {})
				if not victim.is_empty():
					figure(ci, Vector2(cx - s * 0.4, gy), s, victim, "point", 1.0, rng)
				ci.draw_string(font(), Vector2(cx + r.size.x * 0.2, gy - s * 2.2), "?!", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ink(0.85))
		"duel", "duel_draw", "duel_refused":
			clouds(ci, r, rng)
			mountains(ci, r, rng, 3)
			ground(ci, r, gy, rng)
			# Ring of spectators (small, faint)
			for k in 9:
				var px := r.position.x + r.size.x * (0.08 + k * 0.105)
				ci.draw_circle(Vector2(px, gy - s * 1.6), s * 0.18, ink(0.3))
				ci.draw_colored_polygon(PackedVector2Array([Vector2(px - s * 0.3, gy - s * 0.4), Vector2(px + s * 0.3, gy - s * 0.4), Vector2(px + s * 0.18, gy - s * 1.4), Vector2(px - s * 0.18, gy - s * 1.4)]), ink(0.18))
			var a = actors[0] if actors.size() > 0 else {}
			var b = actors[1] if actors.size() > 1 else {}
			var pose_b := "fight"
			if kind == "duel":
				pose_b = "fallen"
			elif kind == "duel_refused":
				pose_b = "stand"
			if not a.is_empty():
				figure(ci, Vector2(cx - s * 1.6, gy + 4), s * 1.15, a, "fight", 1.0, rng)
			if not b.is_empty():
				figure(ci, Vector2(cx + s * 1.8, gy + 4), s * 1.15, b, pose_b, -1.0, rng)
			# Speed lines
			for k in 4:
				var y := gy - s * (1.2 + k * 0.4)
				ci.draw_line(Vector2(cx - s * 0.3, y), Vector2(cx + s * 0.5, y - 4), ink(0.35), 1.0, true)
		"beast_arrives", "beast_unsealed", "beast_slain", "beast_fled", "fight_beast_hero":
			clouds(ci, r, rng, 2)
			mountains(ci, r, rng, 3)
			ground(ci, r, gy, rng)
			if panel.get("place", "") == "gate":
				gate(ci, Vector2(r.position.x + r.size.x * 0.78, gy), r.size.x * 0.22, rng)
			var slain := kind == "beast_slain"
			beast(ci, Vector2(cx + r.size.x * 0.12, gy - s * 0.9), s * 1.4, str(subs.get("body", "snake")), rng, -1.0, slain)
			var n := mini(actors.size(), 4)
			if kind == "beast_unsealed" and n > 0:
				figure(ci, Vector2(r.position.x + r.size.x * 0.22, gy), s, actors[0], "stand", 1.0, rng)
			elif kind != "beast_arrives":
				for k in n:
					var pose := "cheer" if slain else "fight"
					figure(ci, Vector2(r.position.x + r.size.x * (0.14 + k * 0.12), gy), s * 0.95, actors[k], pose, 1.0, rng)
		"divination":
			mountains(ci, r, rng, 2, 0.55)
			temple_hall(ci, Vector2(cx, gy - 4), r.size.x * 0.62, rng, 0.55)
			ground(ci, r, gy, rng)
			incense_burner(ci, Vector2(cx + r.size.x * 0.24, gy), s * 0.7, rng)
			if actors.size() > 0:
				figure(ci, Vector2(cx - s * 1.3, gy), s, actors[0], "pray", 1.0, rng)
			fortune_cup(ci, Vector2(cx + s * 0.2, gy), s * 0.55, rng)
		"praise", "spill", "festival", "letter":
			mountains(ci, r, rng, 2, 0.55)
			ground(ci, r, gy, rng)
			# Refectory table
			ci.draw_rect(Rect2(cx - r.size.x * 0.3, gy - s * 0.9, r.size.x * 0.6, 4), ink(0.85))
			ci.draw_line(Vector2(cx - r.size.x * 0.27, gy - s * 0.9), Vector2(cx - r.size.x * 0.27, gy), ink(0.85), 2.0)
			ci.draw_line(Vector2(cx + r.size.x * 0.27, gy - s * 0.9), Vector2(cx + r.size.x * 0.27, gy), ink(0.85), 2.0)
			for k in 3:
				bowl(ci, Vector2(cx - r.size.x * 0.2 + k * r.size.x * 0.2, gy - s * 0.9 - 1), s * 0.22, kind == "spill" and k == 0)
			if actors.size() > 0:
				figure(ci, Vector2(cx - r.size.x * 0.18, gy), s, actors[0], "sit" if kind == "spill" else "bow", 1.0, rng)
			if actors.size() > 1:
				figure(ci, Vector2(cx + r.size.x * 0.18, gy), s, actors[1], "point" if kind == "spill" else "stand", -1.0, rng)
		"fire", "ruin", "raid":
			wash_rect(ci, Rect2(r.position, Vector2(r.size.x, r.size.y * 0.7)), 0.3, 0.05)
			mountains(ci, r, rng, 2, 0.6)
			temple_hall(ci, Vector2(cx, gy - 4), r.size.x * 0.6, rng, 0.75)
			fire(ci, Vector2(cx, gy - r.size.y * 0.25), r.size.x * 0.5, r.size.y * 0.3, rng)
			ground(ci, r, gy, rng)
			for k in mini(actors.size(), 3):
				figure(ci, Vector2(r.position.x + r.size.x * (0.1 + k * 0.1), gy), s * 0.85, actors[k], "run" if kind != "raid" else "fight", 1.0, rng)
		"death", "ghost":
			wash_rect(ci, Rect2(r.position, r.size), 0.2, 0.05)
			moon(ci, r.position + Vector2(r.size.x * 0.75, r.size.y * 0.2), r.size.y * 0.06)
			mountains(ci, r, rng, 2, 0.6)
			ground(ci, r, gy, rng)
			pine(ci, Vector2(r.position.x + r.size.x * 0.2, gy), r.size.y * 0.55, rng)
			# Memorial tablet
			ci.draw_rect(Rect2(cx - s * 0.35, gy - s * 1.7, s * 0.7, s * 1.7), ink(0.6))
			ci.draw_rect(Rect2(cx - s * 0.5, gy - s * 0.2, s, s * 0.2), ink(0.8))
			incense_burner(ci, Vector2(cx + s * 1.2, gy), s * 0.4, rng)
			if kind == "ghost" and actors.size() > 0:
				figure(ci, Vector2(cx + r.size.x * 0.25, gy - s * 0.3), s, actors[0], "stand", -1.0, rng)
		"bell", "descent":
			clouds(ci, r, rng, 3)
			mountains(ci, r, rng, 3, 0.7)
			bell(ci, Vector2(r.position.x + r.size.x * 0.22, r.position.y + r.size.y * 0.35), s * 0.9)
			# A path winding down the mountain with a procession
			var path := curve([Vector2(r.end.x - 20, r.position.y + r.size.y * 0.45), Vector2(cx + 30, r.position.y + r.size.y * 0.58), Vector2(cx - 10, r.position.y + r.size.y * 0.7), Vector2(r.position.x + 30, gy + 10)], 8)
			ci.draw_polyline(path, ink(0.3), 6.0, true)
			for k in mini(actors.size(), 6):
				var p := path[int(float(k + 1) / 7.0 * (path.size() - 1))]
				figure(ci, p, s * lerpf(0.4, 0.8, float(k) / 6.0), actors[k], "stand", -1.0, rng, false)
		"exposure", "confession":
			night_sky(ci, r, rng)
			mountains(ci, r, rng, 2, 0.6)
			ground(ci, r, gy, rng)
			# Pond reflection (the true form shows in the water)
			ci.draw_colored_polygon(ellipse_pts(Vector2(cx, gy + r.size.y * 0.1), r.size.x * 0.3, r.size.y * 0.05), ink(0.25))
			if actors.size() > 0:
				figure(ci, Vector2(cx - s, gy), s, actors[0], "stand", 1.0, rng)
				beast(ci, Vector2(cx - s, gy + r.size.y * 0.1), s * 0.5, "snake", rng, 1.0)
			if actors.size() > 1:
				figure(ci, Vector2(cx + s * 1.8, gy), s, actors[1], "point", -1.0, rng)
		_:  # season_start and anything new
			clouds(ci, r, rng, 2)
			mountains(ci, r, rng, 3)
			pine(ci, Vector2(r.position.x + r.size.x * 0.12, gy), r.size.y * 0.5, rng)
			temple_hall(ci, Vector2(cx + r.size.x * 0.1, gy - 4), r.size.x * 0.5, rng)
			ground(ci, r, gy, rng)
			var k2 := 0
			for p in actors.slice(0, 5):
				figure(ci, Vector2(r.position.x + r.size.x * (0.22 + k2 * 0.13), gy + 6), s * 0.75, p, "stand", 1.0, rng, kind != "season_start")
				k2 += 1


## A red seal chop with blocky seal-script-like strokes (no CJK font needed).
static func seal(ci: CanvasItem, c: Vector2, size: float, text: String, rng_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var r := Rect2(c - Vector2(size, size) * 0.5, Vector2(size, size))
	ci.draw_rect(r, Color(RED.r, RED.g, RED.b, 0.88))
	ci.draw_rect(r.grow(-size * 0.06), PAPER, false, size * 0.035)
	# Four "characters", each a little maze of strokes
	for q in 4:
		var cell := Rect2(r.position + Vector2((q % 2) * size * 0.5, (q / 2) * size * 0.5), Vector2(size * 0.5, size * 0.5)).grow(-size * 0.09)
		for k in 4:
			var horiz := rng.randf() < 0.5
			var a := rng.randf_range(0.1, 0.9)
			if horiz:
				ci.draw_line(Vector2(cell.position.x, cell.position.y + cell.size.y * a), Vector2(cell.end.x - rng.randf_range(0, cell.size.x * 0.4), cell.position.y + cell.size.y * a), PAPER, size * 0.04)
			else:
				ci.draw_line(Vector2(cell.position.x + cell.size.x * a, cell.position.y + rng.randf_range(0, cell.size.y * 0.3)), Vector2(cell.position.x + cell.size.x * a, cell.end.y), PAPER, size * 0.04)
	var fnt := font()
	var fs := int(size * 0.13)
	var w := fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(fnt, Vector2(c.x - w * 0.5, r.end.y + fs + 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(RED.r, RED.g, RED.b, 0.9))
