extends RefCounted
## Blade shapes from interchangeable parts, the way beasts are drawn from stacked parts:
##   100 BODIES  = 10 silhouettes (how the blade's width and line run)  x 10 spines (what its back does)
##   100 TIPS    = 10 points (the shape of the end)                       x 10 tip extras (what is added or cut there)
## so 10,000 blade shapes before guards, metals and powers are stacked on. A body id is
## "silhouette/spine" ("leaf/saw"), a tip id "point/extra" ("spear/forked").
##
## Every part changes how the blade fights a little (blade.gd build_body applies it):
##   silhouette: edge (power of cutting moves), speed      spine: edge, thrust, evasion, a cut effect
##   point:      thrust (power of moves that need the tip), edge      tip extra: an effect for its thrusts
## and every part has a word for the blade's description.
##
## outline() builds the blade's polygon in drawing units (guard at x = 0, pointing along +x,
## the back (spine) toward -y): the body is sampled along its length, the point is joined on,
## then spine and tip extras are merged on (spurs, teeth, barbs, prongs) or cut out (notches,
## scallops, forks, hollows).

# ---------------------------------------------------------------- bodies

const SILHOUETTES := {
	"straight": {"name": "straight", "edge": 1.0, "speed": 1.0, "says": "a straight blade"},
	"tapering": {"name": "tapering", "edge": 0.95, "speed": 1.08, "says": "a blade that tapers all the way down"},
	"leaf": {"name": "leaf-shaped", "edge": 1.05, "speed": 1.0, "says": "a leaf-shaped blade, widest past the middle"},
	"waisted": {"name": "waisted", "edge": 1.0, "speed": 1.04, "says": "a blade that pinches in at the waist"},
	"broadening": {"name": "broadening", "edge": 1.12, "speed": 0.94, "says": "a blade that broadens toward the end"},
	"oxtail": {"name": "ox-bellied", "edge": 1.15, "speed": 0.92, "says": "a blade with a great swelling belly"},
	"curved": {"name": "curved", "edge": 1.08, "speed": 1.02, "says": "a blade curved like a willow leaf"},
	"recurved": {"name": "recurved", "edge": 1.06, "speed": 1.0, "says": "a blade that curves one way and then the other"},
	"wavy": {"name": "wavy", "edge": 1.1, "speed": 0.98, "says": "a blade whose edges wave like a flame"},
	"stepped": {"name": "stepped", "edge": 1.0, "speed": 1.05, "says": "a blade that steps down to a narrow fore-blade"},
}
const SPINES := {
	"plain": {"name": "plain-backed", "says": ""},
	"clipped": {"name": "clip-backed", "thrust": 1.1, "says": "its back clipped away near the end"},
	"notched": {"name": "notch-backed", "evasion": 0.03, "says": "a sword-breaker notch in its back"},
	"saw": {"name": "saw-backed", "edge": 1.05, "effect": "sever", "says": "saw teeth along its back"},
	"ridged": {"name": "ridge-backed", "edge": 1.05, "says": "a thick raised ridge down its back"},
	"false_edge": {"name": "false-edged", "thrust": 1.05, "speed": 1.03, "says": "a sharpened false edge on its back"},
	"scalloped": {"name": "scallop-backed", "speed": 1.05, "says": "scallops cut out of its back"},
	"spurred": {"name": "spurred", "evasion": 0.02, "effect": "guard", "says": "a forward spur jutting from its back"},
	"twice_waisted": {"name": "twice-waisted", "speed": 1.05, "says": "a back that dips twice"},
	"stepped_back": {"name": "step-backed", "edge": 1.05, "says": "a back that steps down in stages"},
}

# ---------------------------------------------------------------- tips

## len: how much of the blade the point takes up. shape: the point's outline from the back corner
## (0,-1) round the front to the edge corner (0,1); u runs forward over the tip's length, v is in
## half-widths of the blade where the point starts.
const POINTS := {
	"spear": {"name": "spear point", "len": 0.14, "thrust": 1.15, "edge": 1.0, "shape": [[0, -1], [1, 0], [0, 1]]},
	"clipped": {"name": "clipped point", "len": 0.16, "thrust": 1.12, "edge": 1.0, "shape": [[0, -1], [0.45, -0.85], [0.7, -0.75], [1, -0.4], [0, 1]]},
	"chisel": {"name": "chisel point", "len": 0.09, "thrust": 1.05, "edge": 1.02, "shape": [[0, -1], [1, -0.9], [0.55, 1], [0, 1]]},
	"round": {"name": "rounded end", "len": 0.07, "thrust": 0.7, "edge": 1.08, "shape": "round"},
	"square": {"name": "square-cut end", "len": 0.03, "thrust": 0.65, "edge": 1.1, "shape": [[0, -1], [1, -1], [1, 1], [0, 1]]},
	"angled": {"name": "angled cut", "len": 0.12, "thrust": 0.9, "edge": 1.08, "shape": [[0, -1], [1, -1], [0, 1]]},
	"needle": {"name": "needle point", "len": 0.28, "thrust": 1.25, "edge": 0.95, "shape": [[0, -1], [0.35, -0.45], [1, 0], [0.35, 0.45], [0, 1]]},
	"leaf": {"name": "leaf point", "len": 0.2, "thrust": 1.08, "edge": 1.04, "shape": [[0, -1], [0.3, -1.25], [0.65, -0.8], [1, 0], [0.65, 0.8], [0.3, 1.25], [0, 1]]},
	"crescent": {"name": "crescent point", "len": 0.17, "thrust": 1.0, "edge": 1.06, "shape": [[0, -1], [0.55, -1.3], [1, -2.0], [0.78, -0.7], [0.35, 0.6], [0, 1]]},
	"upswept": {"name": "upswept point", "len": 0.15, "thrust": 1.05, "edge": 1.05, "shape": [[0, -1], [1, -1.15], [0.6, 0.35], [0.25, 0.85], [0, 1]]},
}
## effect: given to its thrusts that have none of their own. power: on its thrusts.
const TIP_EXTRAS := {
	"plain": {"name": "", "says": ""},
	"forked": {"name": "forked", "effect": "combo", "says": "split into two prongs"},
	"barbed": {"name": "barbed", "effect": "sever", "says": "with a barb that tears on the way out"},
	"hooked": {"name": "hooked", "effect": "sweep", "says": "with a hook curling back off it"},
	"notched": {"name": "notched", "effect": "guard", "says": "with a notch to catch a blade"},
	"double_barb": {"name": "double-barbed", "effect": "sever", "power": 1.05, "says": "with barbs on both sides"},
	"trident": {"name": "three-pronged", "effect": "combo", "power": 1.05, "says": "flanked by two side prongs"},
	"serrated": {"name": "serrated", "power": 1.1, "says": "its last hand's-width serrated"},
	"flame": {"name": "flame-tongued", "power": 1.08, "effect": "sever", "says": "licked by little flame-shaped tongues of steel"},
	"hollow": {"name": "hollow-ended", "effect": "stun", "says": "hollowed into two horns, like a crescent moon"},
}


static func body_ids() -> Array:
	var out: Array = []
	for a in SILHOUETTES.keys():
		for b in SPINES.keys():
			out.append("%s/%s" % [a, b])
	return out


static func tip_ids() -> Array:
	var out: Array = []
	for a in POINTS.keys():
		for b in TIP_EXTRAS.keys():
			out.append("%s/%s" % [a, b])
	return out


static func split(id: String, table1: Dictionary, table2: Dictionary) -> Array:
	var p := id.split("/")
	var a: String = p[0] if p.size() > 0 and table1.has(p[0]) else table1.keys()[0]
	var b: String = p[1] if p.size() > 1 and table2.has(p[1]) else table2.keys()[0]
	return [a, b]


## "saw-backed leaf-shaped", "forked spear point": names for menus.
static func body_name(id: String) -> String:
	var p := split(id, SILHOUETTES, SPINES)
	var sp: String = SPINES[p[1]]["name"]
	return ("%s %s" % [sp, SILHOUETTES[p[0]]["name"]]) if p[1] != "plain" else str(SILHOUETTES[p[0]]["name"])


static func tip_name(id: String) -> String:
	var p := split(id, POINTS, TIP_EXTRAS)
	var x: String = TIP_EXTRAS[p[1]]["name"]
	return ("%s %s" % [x, POINTS[p[0]]["name"]]) if x != "" else str(POINTS[p[0]]["name"])


## "a leaf-shaped blade with saw teeth along its back, ending in a spear point split into two prongs"
static func describe(body: String, tip: String) -> String:
	var b := split(body, SILHOUETTES, SPINES)
	var t := split(tip, POINTS, TIP_EXTRAS)
	var s: String = SILHOUETTES[b[0]]["says"]
	if SPINES[b[1]]["says"] != "":
		s += " with " + SPINES[b[1]]["says"]
	s += ", ending in a " + str(POINTS[t[0]]["name"])
	if TIP_EXTRAS[t[1]]["says"] != "":
		s += " " + str(TIP_EXTRAS[t[1]]["says"])
	return s


## What the body and tip do in a fight, folded together: {edge, thrust, speed, evasion, edge_effect, tip_effect, tip_power}.
static func stats(body: String, tip: String) -> Dictionary:
	var b := split(body, SILHOUETTES, SPINES)
	var t := split(tip, POINTS, TIP_EXTRAS)
	var sil: Dictionary = SILHOUETTES[b[0]]
	var sp: Dictionary = SPINES[b[1]]
	var pt: Dictionary = POINTS[t[0]]
	var tx: Dictionary = TIP_EXTRAS[t[1]]
	return {
		"edge": float(sil["edge"]) * float(sp.get("edge", 1.0)) * float(pt["edge"]),
		"thrust": float(pt["thrust"]) * float(sp.get("thrust", 1.0)) * float(tx.get("power", 1.0)),
		"speed": float(sil["speed"]) * float(sp.get("speed", 1.0)),
		"evasion": float(sp.get("evasion", 0.0)),
		"edge_effect": str(sp.get("effect", "")),
		"tip_effect": str(tx.get("effect", "")),
	}


## A random body and tip; `common` leans to the plain ones (everyday swords).
static func roll(rng: RandomNumberGenerator, common := false) -> Array:
	var sils: Array = SILHOUETTES.keys()
	var spines: Array = SPINES.keys()
	var pts: Array = POINTS.keys()
	var txs: Array = TIP_EXTRAS.keys()
	var body := "%s/%s" % [sils[rng.randi_range(0, sils.size() - 1)], "plain" if common and rng.randf() < 0.75 else spines[rng.randi_range(0, spines.size() - 1)]]
	var tip := "%s/%s" % [pts[rng.randi_range(0, pts.size() - 1)], "plain" if common and rng.randf() < 0.8 else txs[rng.randi_range(0, txs.size() - 1)]]
	return [body, tip]


# ---------------------------------------------------------------- geometry

## The width at fraction f along the body, for the back (top) and edge (bottom), in half-widths,
## and the centre line's offset in blade lengths.
static func _profile(sil: String, spine: String, f: float) -> Array:
	var wt := 1.0
	var wb := 1.0
	var c := 0.0
	match sil:
		"tapering":
			wt = 1.0 - 0.45 * f
			wb = wt
		"leaf":
			wt = 0.8 + 0.4 * sin(PI * pow(f, 0.8))
			wb = wt
		"waisted":
			wt = 1.0 - 0.3 * sin(PI * f)
			wb = wt
		"broadening":
			wt = 0.75 + 0.6 * f
			wb = wt
		"oxtail":
			wb = 1.0 + 1.0 * f * f
		"curved":
			c = -0.09 * f * f
		"recurved":
			c = 0.045 * sin(TAU * f)
		"wavy":
			wt = 1.0 + 0.28 * sin(f * TAU * 4.0)
			wb = 1.0 + 0.28 * sin(f * TAU * 4.0 + PI)
		"stepped":
			wt = 1.0 if f < 0.42 else (0.72 if f > 0.5 else lerpf(1.0, 0.72, (f - 0.42) / 0.08))
			wb = wt
	match spine:
		"clipped":
			if f > 0.7:
				wt *= lerpf(1.0, 0.3, minf(1.0, (f - 0.7) / 0.1))
		"false_edge":
			if f > 0.5:
				wt *= lerpf(1.0, 0.4, (f - 0.5) / 0.5)
		"ridged":
			wt *= 1.0 + 0.5 * clampf((f - 0.06) / 0.06, 0.0, 1.0) * clampf((0.78 - f) / 0.08, 0.0, 1.0)
		"twice_waisted":
			wt *= 1.0 - 0.42 * absf(sin(TAU * f))
		"stepped_back":
			wt *= 1.0 if f < 0.35 else (0.75 if f < 0.65 else 0.5)
	return [wt, wb, c]


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q: Vector2 = p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return absf(a) * 0.5


static func _biggest(polys: Array, fallback: PackedVector2Array) -> PackedVector2Array:
	var best := fallback
	var ba := -1.0
	for poly in polys:
		var a := _area(poly)
		if a > ba:
			ba = a
			best = poly
	return best if best.size() >= 3 else fallback


static func _add(base: PackedVector2Array, piece: PackedVector2Array) -> PackedVector2Array:
	return _biggest(Geometry2D.merge_polygons(base, piece), base)


static func _cut(base: PackedVector2Array, piece: PackedVector2Array) -> PackedVector2Array:
	# A cut that splits the blade keeps the biggest piece; one that would only make a hole is skipped.
	return _biggest(Geometry2D.clip_polygons(base, piece), base)


static func _circle(c: Vector2, r: float, n := 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(c + Vector2(cos(TAU * i / n), sin(TAU * i / n)) * r)
	return out


## The blade's outline. L: length, w: half-width, both in drawing units.
## The blade's centre line at x, so shading and the ridge follow a curved or S-bent blade.
static func centre_at(body: String, tip: String, L: float, x: float) -> float:
	var b := split(body, SILHOUETTES, SPINES)
	var t := split(tip, POINTS, TIP_EXTRAS)
	var Lb: float = L * (1.0 - float(POINTS[t[0]]["len"]))
	var f := clampf(x / maxf(Lb, 0.01), 0.0, 1.0)
	var c: float = float(_profile(b[0], b[1], f)[2]) * L
	if x > Lb:
		var pre: float = float(_profile(b[0], b[1], 0.97)[2]) * L
		c += (c - pre) / (0.03 * Lb) * (x - Lb)
	return c


static func outline(body: String, tip: String, L: float, w: float) -> PackedVector2Array:
	var b := split(body, SILHOUETTES, SPINES)
	var t := split(tip, POINTS, TIP_EXTRAS)
	var pt: Dictionary = POINTS[t[0]]
	var Lt: float = L * float(pt["len"])
	var Lb: float = L - Lt
	var n := 28
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for i in n + 1:
		var f := float(i) / n
		var pr := _profile(b[0], b[1], f)
		var c: float = float(pr[2]) * L
		top.append(Vector2(f * Lb, c - w * float(pr[0])))
		bot.append(Vector2(f * Lb, c + w * float(pr[1])))
	# The point, joined on at the body's end and turned to follow its line.
	var end := _profile(b[0], b[1], 1.0)
	var pre := _profile(b[0], b[1], 0.97)
	var cy: float = float(end[2]) * L
	var ang := atan2((float(end[2]) - float(pre[2])) * L, 0.03 * Lb)
	var ht: float = w * float(end[0])
	var hb: float = w * float(end[1])
	var shape: Array = []
	if pt["shape"] is String:
		for k in 9:
			var a := lerpf(-PI * 0.5, PI * 0.5, k / 8.0)
			shape.append([cos(a), sin(a)])
	else:
		shape = pt["shape"]
	var tipline := PackedVector2Array()
	for k in range(1, shape.size() - 1):
		var u: float = float(shape[k][0])
		var v: float = float(shape[k][1])
		var local := Vector2(u * Lt, v * (ht if v < 0.0 else hb))
		tipline.append(Vector2(Lb, cy) + local.rotated(ang))
	# The apex: the foremost point, or the middle of a flat end.
	var front := -INF
	for p in tipline:
		front = maxf(front, p.x)
	var apex := Vector2.ZERO
	var na := 0
	for p in tipline:
		if p.x >= front - 0.05:
			apex += p
			na += 1
	apex = apex / maxf(1.0, float(na))
	var out := top.duplicate()
	out.append_array(tipline)
	var rb := bot.duplicate()
	rb.reverse()
	out.append_array(rb)
	# ---- the spine's added and cut-away parts (along the back, -y)
	var yt := func(f: float) -> float:
		var pr2 := _profile(b[0], b[1], f)
		return float(pr2[2]) * L - w * float(pr2[0])
	match b[1]:
		"notched":
			var x: float = Lb * 0.28
			for k in 2:
				var xk: float = x + k * w * 1.6
				var yk: float = yt.call(xk / Lb)
				out = _cut(out, PackedVector2Array([Vector2(xk - w * 0.6, yk - w * 0.15), Vector2(xk + w * 0.6, yk - w * 0.15), Vector2(xk + w * 0.1, yk + w * 0.8)]))
		"saw":
			var x2: float = Lb * 0.1
			while x2 < Lb * 0.58:
				var y0: float = yt.call(x2 / Lb)
				out = _add(out, PackedVector2Array([Vector2(x2, y0 + 0.05), Vector2(x2 + w * 0.35, y0 - w * 0.75), Vector2(x2 + w * 0.7, y0 + 0.05)]))
				x2 += w * 0.7
		"scalloped":
			for k in 4:
				var f2 := 0.15 + 0.14 * k
				out = _cut(out, _circle(Vector2(f2 * Lb, yt.call(f2) - w * 0.1), w * 0.45, 10))
		"spurred":
			var x3: float = Lb * 0.32
			var y3: float = yt.call(0.32)
			out = _add(out, PackedVector2Array([Vector2(x3 - w * 0.6, y3 + 0.1), Vector2(x3 + w * 2.0, y3 - w * 1.5), Vector2(x3 + w * 0.6, y3 + 0.1)]))
	# ---- the tip's added and cut-away parts
	var back_end := Vector2(Lb, cy - ht)
	var edge_end := Vector2(Lb, cy + hb)
	var fwd := Vector2.RIGHT.rotated(ang)
	var up := Vector2.UP.rotated(ang)
	var hw: float = (ht + hb) * 0.5
	match t[1]:
		"forked":
			out = _cut(out, PackedVector2Array([apex + fwd * hw + up * hw * 0.7, apex - fwd * maxf(Lt * 0.6, hw * 1.8), apex + fwd * hw - up * hw * 0.7]))
		"barbed":
			out = _add(out, PackedVector2Array([edge_end + fwd * Lt * 0.3 - up * 0.05, edge_end - fwd * Lt * 0.25 - up * hw * 0.9, edge_end + fwd * Lt * 0.05 + up * hw * 0.2]))
		"hooked":
			out = _add(out, PackedVector2Array([apex - fwd * 0.2 + up * 0.0, apex - fwd * 0.2 + up * (hw + 1.1), apex - fwd * 1.6 + up * (hw + 0.7),
				apex - fwd * 0.9 + up * (hw + 0.5), apex - fwd * 1.0 - up * hw * 0.1]))
		"notched":
			var m := back_end - fwd * hw * 0.8
			out = _cut(out, PackedVector2Array([m - fwd * hw * 0.6 + up * hw * 0.15, m + fwd * hw * 0.6 + up * hw * 0.15, m - fwd * hw * 0.1 - up * hw * 0.75]))
		"double_barb":
			out = _add(out, PackedVector2Array([edge_end + fwd * Lt * 0.3 - up * 0.05, edge_end - fwd * Lt * 0.25 - up * hw * 0.9, edge_end + fwd * Lt * 0.05 + up * hw * 0.2]))
			out = _add(out, PackedVector2Array([back_end + fwd * Lt * 0.3 + up * 0.05, back_end - fwd * Lt * 0.25 + up * hw * 0.9, back_end + fwd * Lt * 0.05 - up * hw * 0.2]))
		"trident":
			for sg in [1.0, -1.0]:
				var root := back_end if sg > 0.0 else edge_end
				out = _add(out, PackedVector2Array([root - fwd * 0.6 - up * sg * hw * 0.2, root + fwd * maxf(Lt * 0.8, 1.6) + up * sg * hw * 0.9,
					root + fwd * 0.2 - up * sg * hw * 0.3]))
		"serrated":
			for sg in [1.0, -1.0]:
				var root2 := back_end if sg > 0.0 else edge_end
				for k in 4:
					var m2 := (root2 - fwd * hw * 1.6).lerp(apex, 0.05 + 0.2 * k)
					out = _cut(out, PackedVector2Array([m2 + up * sg * hw * 0.7, m2 + fwd * hw * 0.65 + up * sg * hw * 0.7, m2 + fwd * hw * 0.65 - up * sg * hw * 0.3]))
		"flame":
			for sg in [1.0, -1.0]:
				var root3 := back_end if sg > 0.0 else edge_end
				for k in 3:
					var m3 := (root3 - fwd * hw * 2.0).lerp(apex, 0.3 * k)
					out = _add(out, PackedVector2Array([m3 - fwd * hw * 0.4 - up * sg * hw * 0.1, m3 + fwd * hw * 1.3 + up * sg * hw * 0.9, m3 + fwd * hw * 0.6 - up * sg * hw * 0.1]))
		"hollow":
			out = _cut(out, _circle(apex - fwd * Lt * 0.2, maxf(Lt * 0.32, hw * 0.75), 16))
	return out
