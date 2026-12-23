extends RefCounted
## The things around a Sacred Focus that make it this temple's and nobody else's: guardian beasts,
## vases of the sacred plant, the sacred number, the god's element and temper, the founder's
## keepsake and the scars of the temple's history. What to build comes from focus_design.gd.
##
## Everything goes outside the altar's footprint (left of x 0, right of x 2, or up on the back
## wall), where it can be seen. f is the TempleFoci node, whose shape helpers build it.

const FocusDesign = preload("res://scripts/worldgen/focus_design.gd")

const LEFT := Vector3(-0.42, 0.0, 0.34)
const RIGHT := Vector3(2.42, 0.0, 0.34)


static func add(f) -> void:
	var d: Dictionary = f.design
	if d.get("animal", "") == "":
		return
	var rng: RandomNumberGenerator = f._rng(int(d["seed"]) + 1)
	_guardians(f, d, rng)
	_vases(f, d, rng)
	_number(f, d)
	var seen: Array = []
	for dom in d["domains"]:
		var e: String = FocusDesign.element(dom)
		if not seen.has(e) and seen.size() < 2:
			seen.append(e)
			_element(f, d, e, rng)
	_temperament(f, d)
	_founder(f, d)
	for x in d["disasters"]:
		_scar(f, d, x, rng)
	if d["rival"] != "":
		for p in [LEFT, RIGHT]:
			f._box(f._paint, p + Vector3(-0.07, 0.04, 0.265), Vector3(0.14, 0.32, 0.01), Color(0.92, 0.80, 0.34))
			f._box(f._paint, p + Vector3(-0.012, 0.08, 0.277), Vector3(0.024, 0.22, 0.004), Color(0.65, 0.08, 0.06))


# ---------------------------------------------------------------- guardians

## [surface, colour] for a side (-1 left, 1 right): what the temple could afford.
static func _stuff(f, d: Dictionary, side: float) -> Array:
	var w: float = d["wealth"]
	var out: Array
	if w < 0.34:
		out = [f._paint, Color(0.40, 0.25, 0.13)]
	elif w < 0.67:
		out = [f._paint, Color(0.52, 0.51, 0.47)]
	else:
		out = [f._metal, f.GOLD]
	if d["founder"] == "brothers" and side > 0.0:
		out = [f._paint, Color(0.62, 0.30, 0.18)] if w >= 0.34 else [f._paint, Color(0.55, 0.53, 0.48)]
	return out


static func _guardians(f, d: Dictionary, rng: RandomNumberGenerator) -> void:
	for side in [-1.0, 1.0]:
		var p: Vector3 = LEFT if side < 0 else RIGHT
		var m := _stuff(f, d, side)
		f._box(f._paint, p + Vector3(-0.26, 0.0, -0.26), Vector3(0.52, 0.42, 0.52), f.STONE_DARK)
		f._box(f._metal, p + Vector3(-0.29, 0.40, -0.29), Vector3(0.58, 0.05, 0.58), Color(d["accent"]).darkened(0.25))
		animal(f, m[0], m[1], str(d["animal"]), p + Vector3(0, 0.45, 0), -side, rng)
		f._tube(f._paint, [p + Vector3(-0.16, 0.72, 0.05), p + Vector3(0, 0.66, 0.19), p + Vector3(0.16, 0.72, 0.05)], [0.022, 0.03, 0.022], d["accent"], 6)


## One guardian about 0.8 tall standing on p, its head turned `turn` (-1 or 1) towards the middle.
static func animal(f, st: SurfaceTool, col: Color, kind: String, p: Vector3, turn: float, rng: RandomNumberGenerator) -> void:
	var dark := col.darkened(0.35)
	var eye := Color(0.05, 0.03, 0.02)
	var t := turn * 0.06
	match kind:
		"heron", "crane", "crow", "rooster", "magpie", "owl":
			var legs: float = {"heron": 0.34, "crane": 0.36, "rooster": 0.16, "magpie": 0.14, "crow": 0.12, "owl": 0.05}[kind]
			var neck: float = {"heron": 0.28, "crane": 0.30, "rooster": 0.14, "magpie": 0.07, "crow": 0.07, "owl": 0.02}[kind]
			for s in [-1.0, 1.0]:
				f._tube(st, [p + Vector3(s * 0.07, 0, 0), p + Vector3(s * 0.06, legs + 0.06, 0)], [0.022, 0.022], dark, 5)
			var body := p + Vector3(0, legs + 0.16, 0)
			f._ball(st, body, Vector3(0.17, 0.21 if kind == "owl" else 0.15, 0.17), col)
			for s in [-1.0, 1.0]:
				f._ball(st, body + Vector3(s * 0.14, 0, -0.04), Vector3(0.05, 0.13, 0.17), col.darkened(0.15), 8, 5)
			var head := body + Vector3(t * 2.0, neck + 0.16, 0.08)
			f._tube(st, [body + Vector3(0, 0.08, 0.08), body + Vector3(t, neck * 0.6 + 0.1, 0.13), head], [0.07, 0.04, 0.045], col, 7)
			f._ball(st, head, Vector3.ONE * (0.13 if kind == "owl" else 0.075), col, 9, 6)
			var bill: float = {"heron": 0.22, "crane": 0.20, "rooster": 0.08, "magpie": 0.09, "crow": 0.13, "owl": 0.04}[kind]
			f._spike(st, head + Vector3(0, -0.01, 0.06), head + Vector3(t, -0.04, 0.06 + bill), 0.035, dark)
			for s in [-1.0, 1.0]:
				f._ball(st, head + Vector3(s * 0.05, 0.02, 0.11 if kind == "owl" else 0.055), Vector3.ONE * (0.03 if kind == "owl" else 0.015), eye, 6, 4)
				if kind == "owl":
					f._spike(st, head + Vector3(s * 0.07, 0.09, 0), head + Vector3(s * 0.11, 0.21, 0), 0.03, col)
			if kind == "rooster":
				for i in 3:
					f._spike(st, head + Vector3(0, 0.05, 0.04 - i * 0.05), head + Vector3(0, 0.15, 0.03 - i * 0.06), 0.03, f.SILK_RED)
				for i in 5:
					f._tube(st, [body + Vector3(0, 0.05, -0.12), body + Vector3((i - 2) * 0.07, 0.34, -0.24), body + Vector3((i - 2) * 0.12, 0.12, -0.38)], [0.035, 0.025, 0.006], col.darkened(0.1 * (i % 2)), 5)
			else:
				var tail: float = 0.34 if kind == "magpie" else 0.16
				f._tube(st, [body + Vector3(0, 0, -0.12), body + Vector3(0, 0.05 if kind == "magpie" else -0.06, -0.12 - tail)], [0.06, 0.012], dark, 6)
		"carp":
			f._tube(st, [p + Vector3(-turn * 0.12, 0.06, -0.06), p + Vector3(-turn * 0.14, 0.28, 0), p + Vector3(0, 0.50, 0.04), p + Vector3(turn * 0.06, 0.68, 0.06)], [0.04, 0.12, 0.15, 0.07], col, 9)
			for s in [-1.0, 1.0]:
				f._spike(st, p + Vector3(-turn * 0.12, 0.08, -0.06), p + Vector3(-turn * 0.12 + s * 0.20, 0.02, -0.06), 0.06, dark)
				f._spike(st, p + Vector3(s * 0.11, 0.46, 0.05), p + Vector3(s * 0.27, 0.34, 0.02), 0.05, col.lightened(0.1))
				f._ball(st, p + Vector3(turn * 0.05 + s * 0.065, 0.66, 0.11), Vector3.ONE * 0.022, eye, 6, 4)
			f._torus(st, p + Vector3(turn * 0.07, 0.74, 0.07), 0.05, 0.018, dark, Vector3.BACK)
		"snake":
			for i in 3:
				f._torus(st, p + Vector3(0, 0.07 + i * 0.11, 0), 0.20 - i * 0.04, 0.062, col.darkened(0.08 * i))
			var head := p + Vector3(turn * 0.08, 0.72, 0.10)
			f._tube(st, [p + Vector3(-turn * 0.10, 0.34, 0), p + Vector3(-turn * 0.06, 0.56, -0.02), head], [0.06, 0.05, 0.05], col, 8)
			f._ball(st, head + Vector3(0, 0, 0.04), Vector3(0.08, 0.055, 0.11), col, 9, 6)
			for s in [-1.0, 1.0]:
				f._ball(st, head + Vector3(s * 0.055, 0.03, 0.09), Vector3.ONE * 0.016, eye, 6, 4)
				f._spike(st, head + Vector3(0, -0.02, 0.14), head + Vector3(s * 0.04, -0.05, 0.24), 0.01, f.SILK_RED)
		"tortoise", "toad":
			var shell := kind == "tortoise"
			f._ball(st, p + Vector3(0, 0.22, -0.02), Vector3(0.27, 0.20, 0.28), col, 10, 7)
			if shell:
				for i in 7:
					var a := TAU * i / 6.0
					var o := Vector3(0, 0.42, -0.02) if i == 6 else Vector3(cos(a) * 0.16, 0.34, sin(a) * 0.17 - 0.02)
					f._ball(st, p + o, Vector3(0.085, 0.045, 0.085), dark, 6, 4)
			else:
				for i in 9:
					f._ball(st, p + Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(0.34, 0.40), rng.randf_range(-0.18, 0.12)), Vector3.ONE * 0.035, dark, 6, 4)
			var head := p + Vector3(t, 0.30 if shell else 0.34, 0.28 if shell else 0.20)
			f._ball(st, head, Vector3(0.09, 0.08, 0.10) if shell else Vector3(0.17, 0.10, 0.12), col.lightened(0.08), 9, 6)
			for s in [-1.0, 1.0]:
				f._ball(st, head + Vector3(s * (0.055 if shell else 0.10), 0.05 if shell else 0.09, 0.05), Vector3.ONE * (0.022 if shell else 0.045), eye, 7, 5)
				for z in [-0.18, 0.14]:
					f._ball(st, p + Vector3(s * 0.24, 0.07, z), Vector3(0.09, 0.07, 0.10), dark, 7, 5)
		"bat", "dragonfly":
			f._tube(st, [p, p + Vector3(0, 0.36, 0)], [0.06, 0.03], f.STONE_DARK, 7)
			var c := p + Vector3(0, 0.52, 0)
			if kind == "bat":
				f._ball(st, c, Vector3(0.10, 0.16, 0.09), col, 9, 6)
				f._ball(st, c + Vector3(t, 0.19, 0.02), Vector3.ONE * 0.085, col, 9, 6)
				for s in [-1.0, 1.0]:
					f._spike(st, c + Vector3(t + s * 0.05, 0.24, 0), c + Vector3(t + s * 0.11, 0.40, 0), 0.035, col)
					f._ball(st, c + Vector3(t + s * 0.035, 0.21, 0.095), Vector3.ONE * 0.016, eye, 6, 4)
					var wrist := c + Vector3(s * 0.26, 0.24, -0.02)
					f._tube(st, [c + Vector3(s * 0.07, 0.07, 0), wrist], [0.02, 0.015], dark, 5)
					for k in 3:
						var tip := c + Vector3(s * (0.40 - k * 0.11), 0.05 - k * 0.11, -0.02)
						f._tube(st, [wrist, tip], [0.012, 0.004], dark, 4)
						f._tri(st, [c + Vector3(s * 0.07, 0.02 - k * 0.04, -0.02), wrist, tip], [Vector3.BACK, Vector3.BACK, Vector3.BACK], col.darkened(0.15))
						f._tri(st, [c + Vector3(s * 0.07, 0.02 - k * 0.04, -0.03), wrist + Vector3(0, 0, -0.01), tip + Vector3(0, 0, -0.01)], [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD], col.darkened(0.25))
			else:
				f._tube(st, [c + Vector3(0, -0.22, 0), c + Vector3(0, 0.10, 0)], [0.012, 0.045], col, 7)
				f._ball(st, c + Vector3(0, 0.14, 0.01), Vector3(0.07, 0.08, 0.06), col, 8, 6)
				for s in [-1.0, 1.0]:
					f._ball(st, c + Vector3(t + s * 0.045, 0.24, 0.03), Vector3.ONE * 0.048, eye.lightened(0.15), 8, 6)
					f._tube(st, [c + Vector3(s * 0.04, 0.14, -0.02), c + Vector3(s * 0.22, 0.24, -0.02), c + Vector3(s * 0.42, 0.22, -0.02)], [0.012, 0.055, 0.02], col.lightened(0.3), 4)
					f._tube(st, [c + Vector3(s * 0.04, 0.09, -0.02), c + Vector3(s * 0.20, 0.03, -0.02), c + Vector3(s * 0.34, -0.03, -0.02)], [0.012, 0.045, 0.015], col.lightened(0.3), 4)
		_:
			_beast(f, st, col, kind, p, turn)


## The four-footed ones, sitting up: haunches, chest, forelegs, and a head with its own marks.
static func _beast(f, st: SurfaceTool, col: Color, kind: String, p: Vector3, turn: float) -> void:
	var dark := col.darkened(0.35)
	var eye := Color(0.05, 0.03, 0.02)
	var heavy := 1.18 if kind in ["ox", "boar", "tiger"] else (0.82 if kind in ["rabbit", "monkey", "fox"] else 1.0)
	f._ball(st, p + Vector3(0, 0.17, -0.10), Vector3(0.21 * heavy, 0.17, 0.20), col, 10, 7)
	f._tube(st, [p + Vector3(0, 0.18, -0.08), p + Vector3(0, 0.42, 0.04)], [0.16 * heavy, 0.12 * heavy], col, 9)
	for s in [-1.0, 1.0]:
		f._tube(st, [p + Vector3(s * 0.10, 0.36, 0.08), p + Vector3(s * 0.11, 0.0, 0.15)], [0.055 * heavy, 0.04], col, 6)
		f._ball(st, p + Vector3(s * 0.11, 0.03, 0.18), Vector3(0.055, 0.035, 0.07), dark, 6, 4)
	var h := p + Vector3(turn * 0.05, 0.60, 0.09)
	if kind in ["deer", "horse"]:
		h.y += 0.08
		f._tube(st, [p + Vector3(0, 0.40, 0.03), h], [0.09, 0.065], col, 8)
	f._ball(st, h, Vector3(0.13 * heavy, 0.12, 0.12), col, 10, 7)
	var muzzle: float = {"horse": 0.17, "ox": 0.11, "boar": 0.13, "fox": 0.12, "deer": 0.11}.get(kind, 0.05)
	f._tube(st, [h + Vector3(0, -0.03, 0.05), h + Vector3(turn * 0.02, -0.06, 0.08 + muzzle)], [0.08 * heavy, 0.045], col.lightened(0.12), 8)
	f._ball(st, h + Vector3(turn * 0.02, -0.05, 0.13 + muzzle), Vector3(0.028, 0.022, 0.02), eye, 6, 4)
	var ear: float = {"rabbit": 0.30, "fox": 0.14, "horse": 0.11, "deer": 0.10}.get(kind, 0.07)
	for s in [-1.0, 1.0]:
		f._ball(st, h + Vector3(s * 0.055, 0.02, 0.105), Vector3.ONE * 0.018, eye, 6, 4)
		if kind == "monkey":
			f._ball(st, h + Vector3(s * 0.14, 0.01, 0), Vector3(0.05, 0.055, 0.03), col.lightened(0.1), 7, 5)
		else:
			f._spike(st, h + Vector3(s * 0.07, 0.08, -0.01), h + Vector3(s * (0.09 if kind == "rabbit" else 0.13), 0.08 + ear, -0.03), 0.04, col)
		match kind:
			"ox":
				f._tube(st, [h + Vector3(s * 0.10, 0.07, 0), h + Vector3(s * 0.26, 0.12, 0), h + Vector3(s * 0.28, 0.27, 0.03)], [0.035, 0.025, 0.004], f.IVORY, 6)
			"deer":
				f._tube(st, [h + Vector3(s * 0.05, 0.10, -0.02), h + Vector3(s * 0.15, 0.27, -0.04), h + Vector3(s * 0.14, 0.42, -0.02)], [0.022, 0.016, 0.004], dark, 5)
				f._tube(st, [h + Vector3(s * 0.14, 0.26, -0.04), h + Vector3(s * 0.27, 0.34, 0)], [0.014, 0.003], dark, 5)
			"boar":
				f._tube(st, [h + Vector3(s * 0.06, -0.08, 0.17), h + Vector3(s * 0.11, -0.03, 0.22), h + Vector3(s * 0.10, 0.04, 0.21)], [0.018, 0.012, 0.003], f.IVORY, 5)
			"tiger":
				for i in 3:
					f._box(st, p + Vector3(s * 0.20 * heavy - 0.012, 0.09 + i * 0.07, -0.20), Vector3(0.024, 0.035, 0.18), dark)
	if kind == "tiger":
		for i in 3:
			f._box(st, h + Vector3(-0.055 + i * 0.045, 0.06, 0.09), Vector3(0.018, 0.07, 0.04), dark)
	match kind:
		"horse":
			for i in 5:
				f._ball(st, h + Vector3(0, 0.06 - i * 0.07, -0.09 - i * 0.008), Vector3(0.03, 0.06, 0.05), dark, 6, 4)
			f._tube(st, [p + Vector3(0, 0.20, -0.28), p + Vector3(turn * 0.14, 0.05, -0.30)], [0.05, 0.09], dark, 7)
		"fox":
			f._tube(st, [p + Vector3(0, 0.12, -0.28), p + Vector3(turn * 0.30, 0.16, -0.16), p + Vector3(turn * 0.31, 0.42, -0.08)], [0.06, 0.11, 0.02], col, 9)
		"tiger", "ox", "monkey":
			f._tube(st, [p + Vector3(0, 0.12, -0.28), p + Vector3(-turn * 0.28, 0.16, -0.20), p + Vector3(-turn * 0.24, 0.42, -0.20), p + Vector3(-turn * 0.14, 0.45, -0.20)], [0.035, 0.028, 0.024, 0.02], col if kind != "ox" else dark, 6)
		"rabbit", "deer", "boar":
			f._ball(st, p + Vector3(0, 0.22, -0.30), Vector3.ONE * 0.06, col.lightened(0.3), 7, 5)


# ---------------------------------------------------------------- vases, numbers

static func _vases(f, d: Dictionary, rng: RandomNumberGenerator) -> void:
	for side in [-1.0, 1.0]:
		var p: Vector3 = (LEFT if side < 0 else RIGHT) + Vector3(side * 0.06, 0.0, 0.52)
		var m := _stuff(f, d, side)
		f._lathe(m[0], p, [[0.09, 0.0], [0.15, 0.12], [0.14, 0.24], [0.07, 0.32], [0.10, 0.37], [0.0, 0.36]], m[1], 12)
		f._torus(f._paint, p + Vector3(0, 0.30, 0), 0.085, 0.018, d["accent"])
		plant(f, str(d["plant"]), p + Vector3(0, 0.35, 0), rng)


## A sprig of the sacred plant standing in a vase mouth at p.
static func plant(f, kind: String, p: Vector3, rng: RandomNumberGenerator) -> void:
	var green := Color(0.22, 0.46, 0.18)
	var bark := Color(0.30, 0.20, 0.12)
	var tip := func() -> Vector3: return p + Vector3(rng.randf_range(-0.16, 0.16), rng.randf_range(0.22, 0.50), rng.randf_range(-0.10, 0.10))
	match kind:
		"bamboo":
			for i in 3:
				var base := p + Vector3((i - 1) * 0.05, 0, 0)
				var top := base + Vector3((i - 1) * 0.05, 0.50 + 0.08 * (i % 2), 0)
				f._tube(f._paint, [base, top], [0.018, 0.014], Color(0.45, 0.62, 0.22), 6)
				for k in 3:
					var at := base.lerp(top, 0.35 + 0.28 * k)
					f._torus(f._paint, at, 0.02, 0.006, green)
					f._tube(f._paint, [at, at + Vector3(0.11 if (i + k) % 2 == 0 else -0.11, 0.05, 0.02)], [0.022, 0.002], green, 4)
		"lotus":
			for i in 3:
				var t: Vector3 = tip.call()
				f._tube(f._paint, [p, t], [0.01, 0.01], green, 5)
				if i == 0:
					f._ball(f._paint, t + Vector3(0, -0.02, 0.02), Vector3(0.10, 0.012, 0.10), green, 10, 3)
					continue
				for k in 6:
					var a := TAU * k / 6.0
					f._tube(f._paint, [t, t + Vector3(cos(a) * 0.045, 0.045, sin(a) * 0.045), t + Vector3(cos(a) * 0.06, 0.10, sin(a) * 0.06)], [0.012, 0.028, 0.002], Color(0.95, 0.60, 0.68), 4)
				f._ball(f._paint, t + Vector3(0, 0.03, 0), Vector3.ONE * 0.022, Color(0.95, 0.80, 0.20), 6, 4)
		"willow":
			f._tube(f._paint, [p, p + Vector3(0, 0.42, 0)], [0.022, 0.014], bark, 6)
			for i in 9:
				var a := TAU * i / 9.0
				var out := Vector3(cos(a) * 0.17, 0, sin(a) * 0.12)
				f._tube(f._paint, [p + Vector3(0, 0.42, 0), p + out * 0.7 + Vector3(0, 0.50, 0), p + out + Vector3(0, 0.10 + rng.randf() * 0.14, 0)], [0.012, 0.010, 0.004], Color(0.48, 0.66, 0.24), 4)
		"pine":
			f._tube(f._paint, [p, p + Vector3(-0.05, 0.22, 0), p + Vector3(0.04, 0.46, 0)], [0.03, 0.022, 0.012], bark, 6)
			for y in [[-0.11, 0.22], [0.13, 0.32], [-0.06, 0.40], [0.04, 0.49]]:
				f._ball(f._paint, p + Vector3(y[0], y[1], 0), Vector3(0.13, 0.04, 0.09), Color(0.10, 0.30, 0.20), 9, 5)
		"ginseng":
			f._tube(f._paint, [p + Vector3(0, -0.04, 0), p + Vector3(0, 0.30, 0)], [0.012, 0.01], green, 5)
			for i in 5:
				var a := TAU * i / 5.0
				f._tube(f._paint, [p + Vector3(0, 0.22, 0), p + Vector3(cos(a) * 0.08, 0.25, sin(a) * 0.08), p + Vector3(cos(a) * 0.17, 0.22, sin(a) * 0.14)], [0.006, 0.035, 0.002], green, 4)
			for i in 7:
				f._ball(f._paint, p + Vector3(rng.randf_range(-0.04, 0.04), 0.33 + rng.randf() * 0.04, rng.randf_range(-0.03, 0.03)), Vector3.ONE * 0.022, f.SILK_RED, 6, 4)
		"orchid":
			for i in 7:
				var s := -1.0 if i % 2 == 0 else 1.0
				f._tube(f._paint, [p, p + Vector3(s * (0.04 + i * 0.012), 0.24 + rng.randf() * 0.08, 0), p + Vector3(s * (0.14 + i * 0.015), 0.12 + rng.randf() * 0.1, 0.02)], [0.016, 0.012, 0.002], green, 4)
			for i in 3:
				var t := p + Vector3((i - 1) * 0.07, 0.34 + 0.06 * (i % 2), 0.03)
				for k in 3:
					var a := TAU * k / 3.0 + PI / 2.0
					f._spike(f._paint, t, t + Vector3(cos(a) * 0.06, sin(a) * 0.06, 0.01), 0.022, Color(0.72, 0.50, 0.90))
		_:  # plum blossom, peony, chrysanthemum, peach
			for i in 5:
				var t: Vector3 = tip.call()
				f._tube(f._paint, [p, p.lerp(t, 0.5) + Vector3(rng.randf_range(-0.05, 0.05), 0.03, 0), t], [0.016, 0.01, 0.006], bark if kind in ["plum blossom", "peach"] else green, 5)
				match kind:
					"peony":
						f._ball(f._paint, t, Vector3(0.075, 0.055, 0.07), Color(0.85, 0.18, 0.36), 9, 5)
						f._ball(f._paint, t + Vector3(0, 0.03, 0.02), Vector3.ONE * 0.035, Color(0.96, 0.50, 0.62), 7, 4)
					"chrysanthemum":
						for k in 10:
							var a := TAU * k / 10.0
							f._spike(f._paint, t, t + Vector3(cos(a) * 0.075, sin(a) * 0.075, 0.015), 0.016, Color(0.97, 0.76, 0.12))
						f._ball(f._paint, t + Vector3(0, 0, 0.02), Vector3.ONE * 0.022, Color(0.75, 0.40, 0.05), 6, 4)
					"peach":
						f._ball(f._paint, t, Vector3(0.065, 0.07, 0.06), Color(0.98, 0.62, 0.42), 9, 6)
						f._spike(f._paint, t + Vector3(0, 0.06, 0), t + Vector3(0.02, 0.10, 0), 0.02, Color(0.90, 0.30, 0.30))
						f._tube(f._paint, [t, t + Vector3(0.10, 0.02, 0)], [0.026, 0.002], green, 4)
					_:
						for k in 4:
							var b := t.lerp(p, rng.randf() * 0.35) + Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.02, 0.05), 0.02)
							f._ball(f._paint, b, Vector3.ONE * 0.028, Color(0.98, 0.72, 0.76), 7, 4)
							f._ball(f._paint, b + Vector3(0, 0, 0.025), Vector3.ONE * 0.009, Color(0.75, 0.15, 0.25), 5, 3)


## The sacred number: that many bosses in an arc on the wall behind (in rings when there are many).
static func _number(f, d: Dictionary) -> void:
	var n: int = d["number"]
	var accent: Color = d["accent"]
	var rings := 1 if n <= 12 else (3 if n <= 81 else 4)
	var size := 0.085 if n <= 12 else 0.027
	var left := n
	for r in rings:
		var here := int(ceil(float(left) / (rings - r)))
		left -= here
		var rad := 1.34 - r * 0.10
		for i in here:
			var a := lerpf(PI * 0.94, PI * 0.06, (i + 0.5) / here)
			var p := Vector3(1.0 + cos(a) * rad * 1.12, 0.95 + sin(a) * rad, 0.04)
			f._ball(f._metal, p, Vector3(size, size, 0.03), f.GOLD, 9, 5)
			if n <= 12:
				f._ball(f._glow, p + Vector3(0, 0, 0.028), Vector3(0.038, 0.038, 0.012), accent.lightened(0.2), 7, 4)


# ---------------------------------------------------------------- the god's element and temper

static func _element(f, d: Dictionary, kind: String, rng: RandomNumberGenerator) -> void:
	var accent: Color = d["accent"]
	match kind:
		"storm":
			for i in 4:
				var p := Vector3(rng.randf_range(-0.6, 2.6), rng.randf_range(1.3, 2.4), rng.randf_range(0.2, 0.8))
				var pts: Array = [p]
				for k in 4:
					p += Vector3(rng.randf_range(-0.14, 0.14), -0.13, rng.randf_range(-0.05, 0.05))
					pts.append(p)
				var st: SurfaceTool = f._begin()
				f._tube(st, pts, [0.004, 0.018, 0.012, 0.014, 0.003], Color(0.75, 0.82, 1.0), 4)
				var n: MeshInstance3D = f._commit(f, st, f._glow_material(2.0))
				f._bolts.append({"node": n, "phase": rng.randf() * 10.0})
		"spirits", "stars":
			for i in 7:
				var at := Vector3(rng.randf_range(-0.7, 2.7), rng.randf_range(0.7, 2.5), rng.randf_range(0.1, 0.95))
				var col := Color(0.62, 0.95, 0.85) if kind == "spirits" else Color(1.0, 0.96, 0.75)
				var m := Node3D.new()
				m.position = at
				f.add_child(m)
				var st: SurfaceTool = f._begin()
				if kind == "spirits":
					f._tube(st, [Vector3(0, 0.05, 0), Vector3(0.02, -0.05, 0), Vector3(-0.03, -0.17, 0)], [0.05, 0.028, 0.002], col, 7)
					f._halo(Vector3.ZERO, 0.45, col, 0.35, m)
				else:
					for axis in [Vector3(0.06, 0, 0), Vector3(0, 0.09, 0)]:
						f._spike(st, Vector3.ZERO, axis, 0.012, col)
						f._spike(st, Vector3.ZERO, -axis, 0.012, col)
				f._commit(m, st, f._glow_material(1.6))
				f._float(m, rng.randf_range(0.08, 0.2), rng.randf_range(0.4, 1.1), 0.0 if kind == "spirits" else 0.8, rng.randf() * TAU)
		_:
			var spec: Dictionary = {
				"fire": {"n": 16, "col": Color(1.0, 0.55, 0.12), "size": Vector3(0.018, 0.03, 0.018), "vy": 0.34, "glow": 2.2, "swirl": 0.08},
				"rain": {"n": 26, "col": Color(0.62, 0.80, 1.0), "size": Vector3(0.006, 0.07, 0.006), "vy": -1.5, "glow": 1.1, "swirl": 0.0},
				"snow": {"n": 22, "col": Color(0.96, 0.98, 1.0), "size": Vector3(0.022, 0.022, 0.022), "vy": -0.22, "glow": 1.1, "swirl": 0.14},
				"wind": {"n": 14, "col": Color(0.55, 0.70, 0.28), "size": Vector3(0.05, 0.008, 0.028), "vy": -0.10, "glow": 0.8, "swirl": 0.55},
				"water": {"n": 14, "col": Color(0.45, 0.85, 0.95), "size": Vector3(0.026, 0.032, 0.026), "vy": 0.16, "glow": 1.2, "swirl": 0.1},
				"petals": {"n": 16, "col": accent.lightened(0.45), "size": Vector3(0.034, 0.008, 0.024), "vy": -0.16, "glow": 0.95, "swirl": 0.25},
				"smoke": {"n": 12, "col": Color(0.75, 0.72, 0.70), "size": Vector3(0.022, 0.05, 0.022), "vy": 0.20, "glow": 0.7, "swirl": 0.12},
			}[kind]
			var mat: StandardMaterial3D = f._glow_material(spec["glow"])
			for i in int(spec["n"]):
				var st: SurfaceTool = f._begin()
				f._ball(st, Vector3.ZERO, spec["size"], spec["col"], 5, 3)
				var n: MeshInstance3D = f._commit(f, st, mat)
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var at := Vector3(rng.randf_range(-0.75, 2.75), rng.randf_range(0.3, 2.6), rng.randf_range(0.05, 0.95))
				n.position = at
				f._drifters.append({"node": n, "from": at, "vy": float(spec["vy"]) * rng.randf_range(0.8, 1.2), "swirl": spec["swirl"], "phase": rng.randf() * TAU})


static func _temperament(f, d: Dictionary) -> void:
	match str(d["temperament"]):
		"merciful":
			f._light(Vector3(1.0, 1.3, 1.2), Color(1.0, 0.80, 0.55), 0.5, 3.0)
		"wrathful":
			f._light(Vector3(1.0, 1.2, 0.9), Color(1.0, 0.10, 0.05), 2.2, 3.6)
			f._halo(Vector3(1.0, 1.35, 0.08), 3.0, Color(1.0, 0.12, 0.05), 0.35)
		"capricious":
			f.askew = true   # the Focus itself leans, not the floor round it
		"aloof":
			for x in [-0.78, 2.78]:
				for z in [0.1, 0.98]:
					f._tube(f._paint, [Vector3(x, 0, z), Vector3(x, 0.55, z)], [0.035, 0.03], f.WOOD, 6)
					f._ball(f._metal, Vector3(x, 0.58, z), Vector3.ONE * 0.05, f.BRONZE, 7, 5)
				f._tube(f._paint, [Vector3(x, 0.52, 0.1), Vector3(x, 0.36, 0.54), Vector3(x, 0.52, 0.98)], [0.022, 0.022, 0.022], d["accent"], 6)
		"playful":
			for x in [-0.82, 2.82]:
				f._tube(f._paint, [Vector3(x, 0, 0.6), Vector3(x, 1.15, 0.6)], [0.018, 0.015], f.WOOD, 5)
				var wheel := Node3D.new()
				wheel.position = Vector3(x, 1.15, 0.65)
				f.add_child(wheel)
				var st: SurfaceTool = f._begin()
				for k in 6:
					var a := TAU * k / 6.0
					var tip := Vector3(cos(a), sin(a), 0) * 0.19
					var side := Vector3(cos(a + 0.9), sin(a + 0.9), 0) * 0.10
					f._tri(st, [Vector3.ZERO, tip, side], [Vector3.BACK, Vector3.BACK, Vector3.BACK], Color(d["accent"]) if k % 2 == 0 else Color(0.95, 0.90, 0.75))
				var m: StandardMaterial3D = f._material(0.0, 0.9)
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				f._commit(wheel, st, m)
				f._wheels.append(wheel)
		"jealous":
			for p in [LEFT, RIGHT]:
				for y in [0.62, 0.92]:
					f._chain(p + Vector3(-0.3, y, 0.28), p + Vector3(0.3, y + 0.12, 0.28), 0.07)
				f._box(f._metal, p + Vector3(-0.07, 0.62, 0.29), Vector3(0.14, 0.16, 0.07), f.BRONZE)
		"sorrowful":
			var p := Vector3(2.72, 0.0, 0.92)
			f._lathe(f._metal, p, [[0.05, 0.0], [0.07, 0.10], [0.17, 0.20], [0.15, 0.22], [0.0, 0.17]], f.BRONZE, 12)
			f._ripple(p + Vector3(0, 0.215, 0), 0.13, Color(0.75, 0.90, 1.0), 0.0)
			var st: SurfaceTool = f._begin()
			f._ball(st, Vector3.ZERO, Vector3(0.022, 0.04, 0.022), Color(0.70, 0.86, 1.0), 6, 4)
			var drop: MeshInstance3D = f._commit(f, st, f._glow_material(1.4))
			f._drops.append({"node": drop, "top": p + Vector3(0, 1.7, 0), "bottom": 0.23})
		"stern":
			for x in [-0.80, 2.80]:
				f._box(f._paint, Vector3(x - 0.11, 0, 0.12), Vector3(0.22, 0.10, 0.20), f.STONE_DARK)
				f._box(f._paint, Vector3(x - 0.09, 0.10, 0.19), Vector3(0.18, 1.25, 0.06), Color(0.07, 0.06, 0.06))
				for i in 6:
					f._box(f._glow, Vector3(x - 0.035, 0.30 + i * 0.16, 0.252), Vector3(0.07, 0.09, 0.008), Color(0.80, 0.60, 0.18))


# ---------------------------------------------------------------- founder and history

static func _founder(f, d: Dictionary) -> void:
	var p := Vector3(-0.70, 0.0, 0.92)
	match str(d["founder"]):
		"swordswoman":
			f._slab(f._metal, [[p + Vector3(0, 0.26, 0), 0.04], [p + Vector3(0.12, 0.86, -0.12), 0.05]], 0.018, Color(0.55, 0.57, 0.60))
			var g := p + Vector3(0.12, 0.86, -0.12)
			f._box(f._metal, g + Vector3(-0.11, 0, -0.03), Vector3(0.22, 0.04, 0.06), f.BRONZE)
			f._tube(f._paint, [g, g + Vector3(0.04, 0.22, -0.04)], [0.028, 0.025], f.LACQUER_DARK, 6)
		"astrologer":
			f._tube(f._paint, [p, p + Vector3(0, 0.34, 0)], [0.10, 0.04], f.WOOD, 8)
			var c := p + Vector3(0, 0.55, 0)
			for axis in [Vector3.UP, Vector3.BACK, Vector3(0, 0.7, 0.7).normalized()]:
				f._torus(f._metal, c, 0.21, 0.012, f.GOLD_DARK, axis)
			f._ball(f._metal, c, Vector3.ONE * 0.05, f.GOLD, 8, 6)
		"bandit":
			f._box(f._paint, p + Vector3(-0.14, 0, -0.14), Vector3(0.28, 0.22, 0.28), f.WOOD)
			f._slab(f._metal, [[p + Vector3(0, 0.36, 0), 0.08], [p + Vector3(0, 0.72, 0), 0.11]], 0.02, Color(0.40, 0.38, 0.36))
			f._tube(f._paint, [p + Vector3(0, 0.72, 0), p + Vector3(0, 0.98, 0)], [0.03, 0.03], f.LACQUER_DARK, 6)
			f._torus(f._metal, p + Vector3(0, 1.04, 0), 0.05, 0.014, f.BRONZE, Vector3.BACK)
		"monk":
			f._tube(f._paint, [p, p + Vector3(0.05, 1.45, -0.05)], [0.022, 0.02], f.WOOD, 6)
			var top := p + Vector3(0.05, 1.52, -0.05)
			f._torus(f._metal, top, 0.09, 0.014, f.BRONZE, Vector3.BACK)
			for s in [-1.0, 1.0]:
				f._torus(f._metal, top + Vector3(s * 0.085, -0.05, 0), 0.04, 0.008, f.GOLD_DARK, Vector3.BACK)
			f._lathe(f._paint, p + Vector3(0.22, 0, 0.02), [[0.05, 0.0], [0.11, 0.09], [0.10, 0.11], [0.0, 0.06]], Color(0.20, 0.13, 0.09), 10)
		"widow":
			f._tube(f._paint, [p, p + Vector3(0, 1.05, 0), p + Vector3(0.18, 1.12, 0)], [0.025, 0.022, 0.018], f.WOOD, 6)
			f._ball(f._glow, p + Vector3(0.18, 0.94, 0), Vector3(0.10, 0.13, 0.10), Color(0.95, 0.78, 0.45), 10, 7)
			for y in [1.07, 0.81]:
				f._ball(f._paint, p + Vector3(0.18, y, 0), Vector3(0.055, 0.02, 0.055), f.LACQUER_DARK, 8, 3)
			f._halo(p + Vector3(0.18, 0.94, 0), 0.7, Color(1.0, 0.65, 0.30), 0.4)
		"fox":
			f._box(f._paint, p + Vector3(-0.12, 0, -0.12), Vector3(0.24, 0.14, 0.24), f.STONE_DARK)
			var st: SurfaceTool = f._begin()
			animal(f, st, Color(0.88, 0.42, 0.10), "fox", Vector3.ZERO, 1.0, f._rng(3))
			var n: MeshInstance3D = f._commit(f, st, f._material(0.0, 0.7))
			n.position = p + Vector3(0, 0.14, 0)
			n.scale = Vector3.ONE * 0.55


static func _scar(f, d: Dictionary, kind: String, rng: RandomNumberGenerator) -> void:
	match kind:
		"fire":
			var soot := Color(0.06, 0.05, 0.045)
			for i in 14:
				var p := Vector3(rng.randf_range(1.7, 2.9), 0.012 + i * 0.001, rng.randf_range(0.1, 1.0))
				f._ball(f._paint, p, Vector3(rng.randf_range(0.08, 0.22), 0.006, rng.randf_range(0.06, 0.16)), soot, 8, 3)
			for i in 16:   # soot licked up the back wall
				var u := rng.randf()
				var at := Vector3(2.35 + rng.randf_range(-0.35, 0.35) * (1.0 - u * 0.6), 0.1 + u * 1.7, 0.008 + i * 0.0006)
				f._ball(f._paint, at, Vector3(0.20 - u * 0.13, 0.24 - u * 0.10, 0.005), soot.lightened(u * 0.12), 8, 4)
		"flood":
			var mud := Color(0.34, 0.24, 0.12)
			for p in [LEFT, RIGHT]:
				f._box(f._paint, p + Vector3(-0.272, 0.19, -0.272), Vector3(0.544, 0.05, 0.544), mud)
			f._box(f._paint, Vector3(-0.9, 0.19, 0.012), Vector3(3.8, 0.05, 0.02), mud)
			for i in 10:
				var p := Vector3(rng.randf_range(-0.9, 2.9), 0.008, rng.randf_range(0.5, 1.05))
				f._ball(f._paint, p, Vector3(rng.randf_range(0.08, 0.2), 0.006, rng.randf_range(0.04, 0.1)), mud, 8, 3)
		"winter":
			for i in 6:
				var x := -0.95 + i * 0.09 if i < 3 else 2.68 + (i - 3) * 0.11
				var h := rng.randf_range(0.10, 0.22)
				f._tube(f._paint, [Vector3(x, 0, 1.04), Vector3(x, h, 1.04)], [0.035, 0.033], f.WOOD, 7)
				f._ball(f._paint, Vector3(x, h, 1.04), Vector3(0.033, 0.008, 0.033), Color(0.75, 0.58, 0.36), 7, 3)
		"bandits":
			var a := Vector3(2.55, 1.28, 0.02)
			var b := Vector3(2.80, 1.50, 0.62)
			f._tube(f._paint, [a, b], [0.016, 0.016], Color(0.55, 0.40, 0.20), 5)
			for s in [-1.0, 1.0]:
				f._tri(f._paint, [b, b.lerp(a, 0.25), b.lerp(a, 0.05) + Vector3(0, s * 0.09, 0)], [Vector3.LEFT, Vector3.LEFT, Vector3.LEFT], f.SILK_RED)
				f._tri(f._paint, [b, b.lerp(a, 0.25), b.lerp(a, 0.05) + Vector3(0, s * 0.09, 0)], [Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT], f.SILK_RED)
		"plague":
			f._box(f._paint, Vector3(2.62, 0, 0.66), Vector3(0.34, 0.16, 0.40), f.WOOD)
			for i in 9:
				var p := Vector3(2.66 + (i % 3) * 0.11, 0.16 + (2 - i / 3) * 0.07, 0.72 + (i / 3) * 0.13)
				f._box(f._paint, p - Vector3(0.035, 0, 0.012), Vector3(0.07, 0.17, 0.024), Color(0.10, 0.06, 0.04))
				f._box(f._glow, p + Vector3(-0.01, 0.04, 0.013), Vector3(0.02, 0.09, 0.004), Color(0.80, 0.62, 0.22))
		"quake":
			var pts: Array = []
			var x := -0.95
			while x < 2.9:
				pts.append(Vector3(x, 0.014, 0.98 + rng.randf_range(-0.09, 0.09) - maxf(0.0, x - 1.6) * 0.55))
				x += 0.24
			var radii: Array = pts.map(func(_p): return 0.02)
			radii[0] = 0.002
			f._tube(f._paint, pts, radii, Color(0.04, 0.035, 0.03), 4)
			for i in [1, 3, 12, 14]:
				if i < pts.size():
					var p: Vector3 = pts[i]
					f._box(f._metal, p + Vector3(-0.025, 0.0, -0.09), Vector3(0.05, 0.03, 0.18), Color(0.20, 0.19, 0.18))
			var crack: Array = [Vector3(2.0, 0.9, 0.025), Vector3(2.13, 1.3, 0.025), Vector3(2.04, 1.62, 0.025), Vector3(2.22, 2.05, 0.025)]
			f._tube(f._paint, crack, [0.022, 0.018, 0.012, 0.002], Color(0.05, 0.04, 0.03), 4)
