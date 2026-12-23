extends Node3D
## The temple's Sacred Focus in the diorama view: one model for every kind in
## WorldGen.FOCUS_KINDS, each with its own glow and a little movement.
##
##   var f = TempleFoci.new(); f.kind = map.focus_id; add_child(f)
##
## The node sits at the north-west corner of the two "statue" tiles, so the model is built around
## (1, 0, 0.5) and faces south. The altar stands on the row in front of it (about 1.1 high with its
## offerings), so anything worth seeing is raised above that.

const HALO_SHADER := preload("res://shaders/hd2d/glow_halo.gdshader")
const FlameLight = preload("res://scripts/render/flame_light.gd")
const FocusDetails = preload("res://scripts/render/focus_details.gd")

const C := Vector3(1.0, 0.0, 0.5)
const SPRING_LIFT := 0.5
## The room a Focus has: nothing the parts add up to may stick out of this.
const ROOM_HALF_WIDTH := 1.45
const ROOM_HEIGHT := 3.15

const STONE := Color(0.50, 0.49, 0.47)
const STONE_DARK := Color(0.30, 0.29, 0.29)
const ROCK := Color(0.27, 0.26, 0.27)
const LACQUER := Color(0.55, 0.09, 0.07)
const LACQUER_DARK := Color(0.30, 0.05, 0.05)
const GOLD := Color(0.85, 0.60, 0.16)
const GOLD_DARK := Color(0.56, 0.38, 0.10)
const BRONZE := Color(0.44, 0.31, 0.14)
const VERDIGRIS := Color(0.22, 0.36, 0.29)
const IVORY := Color(0.82, 0.77, 0.62)
const WOOD := Color(0.30, 0.19, 0.11)
const SILK_RED := Color(0.75, 0.10, 0.08)

var kind := "buddha"
var design := {}            # worldgen/focus_design.gd: what makes this temple's one its own
var askew := false          # a capricious god's Focus will not sit straight

var _paint: SurfaceTool
var _metal: SurfaceTool
var _glow: SurfaceTool
var _floaters: Array = []   # {node, y, amp, speed, spin, phase}
var _rings: Array = []      # spreading ripples: {node, phase}
var _lights: Array = []     # {light, energy, phase}
var _drifters: Array = []   # sparks, snow, leaves...: {node, from, vy, swirl, phase}
var _bolts: Array = []      # lightning that flickers: {node, phase}
var _drops: Array = []      # falling drips: {node, top, bottom}
var _wheels: Array = []     # pinwheels
var _silk := SILK_RED       # the god's sacred colour
var _variant := 0           # which origin story the temple tells
var _t := 0.0


func _ready() -> void:
	_paint = _begin()
	_metal = _begin()
	_glow = _begin()
	_silk = design.get("accent", SILK_RED)
	_variant = int(design.get("variant", 0))
	var build := "_build_%s" % kind
	if not has_method(build):
		build = "_build_buddha"
	call(build)
	_build_backdrop()
	# The model so far is the Focus proper; what surrounds it stays level when it leans.
	var model := Node3D.new()
	model.name = "Model"
	for n in get_children():
		remove_child(n)
		model.add_child(n)
	add_child(model)
	if kind == "spring":   # up on its plinth, so the basin shows over the altar
		model.position.y = SPRING_LIFT
	_commit(model, _paint, _material(0.0, 0.85))
	_commit(model, _metal, _material(0.45, 0.42))
	_commit(model, _glow, _glow_material())
	_fit(model)
	_paint = _begin()
	_metal = _begin()
	_glow = _begin()
	FocusDetails.add(self)
	if askew:
		var lean := Basis(Vector3.BACK, 0.07)
		model.transform = Transform3D(lean, C - lean * C) * model.transform
	_commit(self, _paint, _material(0.0, 0.85))
	_commit(self, _metal, _material(0.45, 0.42))
	_commit(self, _glow, _glow_material())


func _process(delta: float) -> void:
	_t += delta
	for p in _drifters:
		var n: Node3D = p["node"]
		var from: Vector3 = p["from"]
		var a: float = _t * 0.9 + float(p["phase"])
		n.position = Vector3(from.x + cos(a) * float(p["swirl"]), 0.15 + fposmod(from.y + _t * float(p["vy"]), 2.5), from.z + sin(a) * float(p["swirl"]) * 0.5)
	for b in _bolts:
		b["node"].visible = fposmod(_t * 1.3 + float(b["phase"]), 2.4) < 0.35 and fposmod(_t * 17.0, 1.0) < 0.7
	for p in _drops:
		var top: Vector3 = p["top"]
		var u := fposmod(_t * 0.6, 1.0)
		p["node"].position = Vector3(top.x, lerpf(top.y, float(p["bottom"]), u * u), top.z)
	for w in _wheels:
		w.rotation.z += delta * 2.2
	for f in _floaters:
		var n: Node3D = f["node"]
		n.position.y = f["y"] + sin(_t * f["speed"] + f["phase"]) * f["amp"]
		n.rotation.y += delta * f["spin"]
	for r in _rings:
		var u := fposmod(_t * 0.35 + float(r["phase"]), 1.0)
		var n: MeshInstance3D = r["node"]
		n.scale = Vector3.ONE * lerpf(0.25, 1.0, u)
		(n.material_override as StandardMaterial3D).albedo_color.a = 0.55 * (1.0 - u)
	for l in _lights:
		var o: OmniLight3D = l["light"]
		o.light_energy = float(l["energy"]) * (1.0 + 0.12 * sin(_t * 1.7 + float(l["phase"])) + 0.06 * sin(_t * 5.3))


# ---------------------------------------------------------------- the eleven foci

## A seated Buddha with a halo behind: gesture, build, halo, headdress and seat are the temple's own.
func _build_buddha() -> void:
	_dais(LACQUER_DARK, GOLD_DARK, 0.55)
	var metal := _metal
	var gold := GOLD
	if _variant == 1:      # carved from one cedar
		_metal = _paint
		gold = Color(0.52, 0.27, 0.12)
	elif _variant == 2:    # already sitting there before the roof
		_metal = _paint
		gold = Color(0.50, 0.50, 0.46)
	match _pick("seat"):
		1:
			for i in 3:
				_box(_paint, C + Vector3(-0.78 + i * 0.09, 0.55 + i * 0.10, -0.40 + i * 0.05), Vector3(1.56 - i * 0.18, 0.10, 0.84 - i * 0.10), LACQUER if i % 2 == 0 else gold.darkened(0.2))
			for s in [-1.0, 1.0]:
				_ball(_metal, C + Vector3(s * 0.66, 0.70, 0.36), Vector3(0.12, 0.14, 0.11), gold)   # the lions' heads
				for e in [-1.0, 1.0]:
					_ball(_paint, C + Vector3(s * 0.66 + e * 0.045, 0.74, 0.46), Vector3.ONE * 0.022, Color(0.08, 0.04, 0.02), 6, 4)
		2:
			_rock(C + Vector3(0, 0.66, -0.02), Vector3(0.82, 0.24, 0.46), STONE_DARK, _rng(int(design.get("seed", 0))))
		_:
			_lotus(C + Vector3(0, 0.55, 0), 0.72, 0.30, Color(0.80, 0.42, 0.48), Color(0.93, 0.66, 0.66))
	var y := 0.85
	var build: Vector3 = [Vector3(1, 1, 1), Vector3(0.82, 1.14, 0.9), Vector3(1.16, 0.93, 1.1), Vector3(1.22, 1.02, 1.0)][_pick("build")]
	var part := _part_begin()
	_ball(_metal, C + Vector3(0, y + 0.15, 0.03), Vector3(0.62, 0.17, 0.40), gold.darkened(0.3))          # crossed legs
	for s in [-1.0, 1.0]:
		_ball(_metal, C + Vector3(s * 0.38, y + 0.14, 0.18), Vector3(0.26, 0.13, 0.22), gold)      # knees
	_lathe(_metal, C + Vector3(0, y + 0.2, -0.04), [[0.30, 0.0], [0.24, 0.22], [0.31, 0.50], [0.33, 0.66], [0.20, 0.76], [0.09, 0.80]], gold, 14, 0.72)
	if _pick("build") == 2:
		_ball(_metal, C + Vector3(0, y + 0.38, 0.06), Vector3(0.31, 0.24, 0.24), gold.lightened(0.08))
	_buddha_arms(_pick("gesture"), y, gold)
	_tube(_paint, [C + Vector3(-0.27, y + 0.84, 0.08), C + Vector3(-0.02, y + 0.56, 0.25 + (0.07 if _pick("build") == 2 else 0.0)), C + Vector3(0.24, y + 0.36, 0.19)], [0.04, 0.05, 0.035], _silk, 6)   # the sash
	var h := C + Vector3(0, y + 1.19, -0.02)
	_tube(_metal, [h - Vector3(0, 0.24, 0.01), h - Vector3(0, 0.12, 0)], [0.09, 0.085], gold.darkened(0.3), 8)
	_ball(_metal, h, Vector3(0.20, 0.23, 0.20), gold.lightened(0.08))
	var hair := Color(0.10, 0.12, 0.24)
	match _pick("head"):
		1:   # five-leaf crown
			_torus(_metal, h + Vector3(0, 0.15, 0), 0.17, 0.035, GOLD_DARK)
			for i in 5:
				var x := (i - 2) * 0.085
				_spike(_metal, h + Vector3(x, 0.15, 0.15 - absf(x) * 0.3), h + Vector3(x * 1.3, 0.42 - absf(x) * 0.7, 0.14), 0.05, GOLD)
			_ball(_glow, h + Vector3(0, 0.22, 0.185), Vector3(0.03, 0.04, 0.015), _silk.lightened(0.3))
		2:   # travelling hood
			_ball(_paint, h + Vector3(0, 0.08, -0.06), Vector3(0.25, 0.23, 0.22), _silk.darkened(0.2))
			for s in [-1.0, 1.0]:
				_tube(_paint, [h + Vector3(s * 0.19, 0.08, 0.02), h + Vector3(s * 0.27, -0.20, 0.02), h + Vector3(s * 0.30, -0.40, 0.04)], [0.07, 0.08, 0.02], _silk.darkened(0.2), 6)
		3:
			pass
		_:
			_ball(_paint, h + Vector3(0, 0.12, -0.03), Vector3(0.195, 0.15, 0.19), hair)
			_ball(_paint, h + Vector3(0, 0.27, -0.03), Vector3(0.09, 0.08, 0.09), hair)
	_ball(_glow, h + Vector3(0, 0.07, 0.197), Vector3(0.022, 0.022, 0.012), Color(1.0, 0.85, 0.5))
	for s in [-1.0, 1.0]:
		_ball(_metal, h + Vector3(s * 0.205, -0.05, -0.02), Vector3(0.035, 0.11, 0.05), gold)      # long ears
		_box(_paint, h + Vector3(s * 0.075 - 0.035, 0.0, 0.19), Vector3(0.07, 0.014, 0.012), Color(0.30, 0.18, 0.08))  # lowered eyes
	if _variant == 1:   # the eyes left unpainted
		for s in [-1.0, 1.0]:
			_ball(_paint, h + Vector3(s * 0.075, 0.0, 0.20), Vector3(0.03, 0.022, 0.012), IVORY)
	_box(_paint, h + Vector3(-0.045, -0.10, 0.188), Vector3(0.09, 0.02, 0.012), Color(0.60, 0.20, 0.14))
	build *= Vector3(_vary("girth", 0.9, 1.1), _vary("height", 0.92, 1.1), 1.0)
	_part_end(part, C + Vector3(0, y, 0), build)
	var hc := C + Vector3(0, y + 1.02 * build.y, -0.32)
	_buddha_halo(_pick("halo"), hc, gold)
	_metal = metal
	if _variant == 0:   # cast from the bells of seven ruined temples: seven little ones remember
		for i in 7:
			var a := lerpf(PI * 1.12, -PI * 0.12, i / 6.0)
			var p := hc + Vector3(cos(a) * 0.62, sin(a) * 0.62 - 0.10, 0.07)
			_lathe(_metal, p - Vector3(0, 0.11, 0), [[0.075, 0.0], [0.055, 0.07], [0.03, 0.11], [0.0, 0.12]], BRONZE, 8)
	elif _variant == 2:
		var rng := _rng(int(design.get("seed", 0)))
		for i in 16:
			_ball(_paint, C + Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(0.85, 1.25), rng.randf_range(0.15, 0.42)), Vector3(0.09, 0.035, 0.05), Color(0.22, 0.38, 0.14), 7, 4)
	_halo(hc + Vector3(0, 0, -0.04), 2.3, Color(1.0, 0.75, 0.30), 0.55)
	_light(C + Vector3(0, 2.1, 0.7), Color(1.0, 0.82, 0.45), 0.9, 3.5)


## Shoulders, arms and whatever the hands are doing.
func _buddha_arms(gesture: int, y: float, gold: Color) -> void:
	for s in [-1.0, 1.0]:
		var shoulder := C + Vector3(s * 0.30, y + 0.82, -0.02)
		var elbow := C + Vector3(s * 0.42, y + 0.50, 0.04)
		var wrist := C + Vector3(s * 0.34, y + 0.32, 0.20)
		var hand := C + Vector3(s * 0.07, y + 0.30, 0.32)
		if gesture == 1 and s < 0:      # touching the earth
			wrist = C + Vector3(s * 0.46, y + 0.28, 0.30)
			hand = C + Vector3(s * 0.48, y - 0.06, 0.46)
		elif gesture == 2 and s < 0:    # palm raised
			wrist = C + Vector3(s * 0.40, y + 0.50, 0.26)
			hand = C + Vector3(s * 0.30, y + 0.78, 0.34)
			_ball(_metal, hand + Vector3(0, 0.06, 0.02), Vector3(0.075, 0.11, 0.035), gold.lightened(0.15))
		elif gesture == 3:              # palms together
			wrist = C + Vector3(s * 0.22, y + 0.46, 0.28)
			hand = C + Vector3(s * 0.025, y + 0.62, 0.34)
			_ball(_metal, hand + Vector3(0, 0.07, 0), Vector3(0.035, 0.11, 0.06), gold.lightened(0.15))
		_tube(_metal, [shoulder, elbow, wrist, hand], [0.11, 0.09, 0.075, 0.055], gold, 8)
	if gesture in [0, 1, 2]:
		_ball(_metal, C + Vector3(0.0, y + 0.30, 0.33), Vector3(0.13, 0.055, 0.09), gold.lightened(0.15))   # hand in the lap
	elif gesture == 4:
		_lathe(_paint, C + Vector3(0, y + 0.30, 0.36), [[0.04, 0.0], [0.13, 0.07], [0.14, 0.13], [0.11, 0.14], [0.0, 0.10]], Color(0.10, 0.08, 0.07), 14)


func _buddha_halo(style: int, hc: Vector3, gold: Color) -> void:
	var back := Vector3.BACK
	match style:
		1:   # flames
			_torus(_metal, hc, 0.56, 0.035, gold, back)
			for i in 22:
				var a := TAU * i / 22.0
				var d := Vector3(cos(a), sin(a), 0)
				var side := Vector3(-d.y, d.x, 0)
				_tube(_glow, [hc + d * 0.58, hc + d * 0.74 + side * 0.07, hc + d * (0.92 if i % 2 == 0 else 0.82) - side * 0.02], [0.055, 0.04, 0.003], Color(1.0, 0.45, 0.08) if i % 2 == 0 else Color(1.0, 0.70, 0.18), 5)
		2:   # lotus petals
			_torus(_metal, hc, 0.54, 0.030, gold, back)
			for i in 14:
				var a := TAU * i / 14.0
				var d := Vector3(cos(a), sin(a), 0)
				_tube(_paint, [hc + d * 0.56, hc + d * 0.74, hc + d * 0.94], [0.05, 0.13, 0.004], Color(0.93, 0.55, 0.62) if i % 2 == 0 else Color(0.96, 0.78, 0.80), 4)
		3:   # three plain rings
			for i in 3:
				_torus(_metal, hc, 0.46 + i * 0.22, 0.030, gold.darkened(0.12 * (i % 2)), back)
		4:   # pointed aureole
			var pts := [Vector3(-0.30, -0.80, 0), Vector3(-0.82, -0.15, 0), Vector3(-0.72, 0.55, 0), Vector3(0, 1.22, 0), Vector3(0.72, 0.55, 0), Vector3(0.82, -0.15, 0), Vector3(0.30, -0.80, 0)]
			for scale in [1.0, 0.82]:
				_tube(_metal, pts.map(func(p): return hc + p * scale), [0.03, 0.035, 0.035, 0.008, 0.035, 0.035, 0.03], gold, 6)
			for i in range(1, 6):
				_ball(_glow, hc + pts[i] * 0.91, Vector3.ONE * 0.035, _silk.lightened(0.3), 8, 5)
		_:
			_torus(_metal, hc, 0.66, 0.035, gold, back)
			_torus(_metal, hc, 0.48, 0.022, gold.darkened(0.3), back)
			for i in 16:
				var a := TAU * i / 16.0
				var d := Vector3(cos(a), sin(a), 0)
				_spike(_metal, hc + d * 0.69, hc + d * (0.90 if i % 2 == 0 else 0.82), 0.05, gold)


## The Sword Sealed in the Mountain: blade, guard, crag, bindings and lean differ.
func _build_sword() -> void:
	var rng := _rng(int(design.get("seed", 11)))
	match _pick("rock"):
		1:   # split crag
			for s in [-1.0, 1.0]:
				_rock(C + Vector3(s * 0.46, 0.45, 0), Vector3(0.44, 0.74, 0.38), ROCK, rng)
				_rock(C + Vector3(s * 0.78, 0.18, 0.14), Vector3(0.30, 0.30, 0.24), STONE_DARK, rng)
			_rock(C + Vector3(0, 0.45, -0.05), Vector3(0.24, 0.50, 0.24), STONE_DARK.darkened(0.3), rng)
		2:   # slabs
			for i in 5:
				_box(_paint, C + Vector3(-0.90 + i * 0.13 + rng.randf_range(-0.05, 0.05), i * 0.19, -0.40 + i * 0.05), Vector3(1.80 - i * 0.28, 0.17, 0.80 - i * 0.10), ROCK.lightened(0.06 * (i % 2)))
		3:   # spire
			_rock(C + Vector3(0, 0.55, 0), Vector3(0.36, 0.80, 0.32), ROCK, rng)
			for i in 4:
				_rock(C + Vector3(-0.75 + i * 0.50, 0.14, 0.14), Vector3(0.24, 0.22, 0.20), STONE_DARK, rng)
		_:
			_rock(C + Vector3(0, 0.30, 0), Vector3(0.95, 0.55, 0.46), ROCK, rng)
			_rock(C + Vector3(-0.62, 0.20, 0.12), Vector3(0.40, 0.42, 0.30), STONE_DARK, rng)
			_rock(C + Vector3(0.66, 0.22, -0.06), Vector3(0.36, 0.52, 0.32), STONE_DARK, rng)
			_rock(C + Vector3(0.05, 0.75, -0.04), Vector3(0.46, 0.34, 0.34), ROCK.lightened(0.05), rng)
	var tip := C + Vector3(0, [0.90, 0.90, 0.92, 1.05][_pick("rock")], 0.02)
	if _variant == 1:   # found upright in a stream bed, the water parting round it
		_lathe(_glow, C + Vector3(0, 0.02, 0.05), [[1.05, 0.0], [0.0, 0.01]], Color(0.10, 0.36, 0.44), 20, 0.5)
		for i in 3:
			_ripple(C + Vector3(0, 0.05, 0.1), 1.1, Color(0.75, 0.95, 1.0), i / 3.0)
		for i in 9:
			_rock(C + Vector3(rng.randf_range(-1.0, 1.0), 0.08, rng.randf_range(0.2, 0.5)), Vector3(0.14, 0.09, 0.10), STONE, rng)
	elif _variant == 2:   # lent by a god: it does not quite touch the rock
		tip.y += 0.18
		for i in 3:
			_ripple(C + Vector3(0, tip.y + 0.04 + i * 0.07, 0.02), 0.42 - i * 0.08, _silk.lightened(0.4), i / 3.0)
	var lean: float = [0.0, 0.16, -0.16][_pick("lean")]
	var part := _part_begin()
	var g := _sword_blade(_pick("blade"), tip)
	_sword_hilt(_pick("guard"), g)
	var size := Vector3(_vary("blade_wide", 0.7, 1.45), _vary("blade_long", 0.8, 1.15), 1.0)
	lean *= _vary("lean", 0.4, 1.8)
	_part_end(part, tip, size, lean)
	var hold := tip + Vector3(0, 1.13 * size.y, 0).rotated(Vector3.BACK, lean)
	match _pick("bind"):
		0, 1:
			for z in ([0.28] if _pick("bind") == 0 else [0.34, -0.30]):
				for s in [-1.0, 1.0]:
					var a := C + Vector3(s * (0.90 if z > 0 else 1.0), 0.45, z)
					_chain(a, hold + Vector3(s * 0.08, 0, 0.05 * signf(z)), 0.22)
					_box(_metal, a + Vector3(-0.05, -0.2, -0.05), Vector3(0.1, 0.26, 0.1), BRONZE)
		2:
			for i in 5:
				var at := tip + Vector3(0, (0.30 + i * 0.17) * size.y, 0).rotated(Vector3.BACK, lean)
				_torus(_paint, at, 0.17, 0.022, _silk, Vector3(sin(i * 1.3) * 0.3, 1, 0.1).normalized())
			for s in [-1.0, 1.0]:
				_tube(_paint, [hold, hold + Vector3(s * 0.45, -0.35, 0.18), hold + Vector3(s * 0.52, -0.85, 0.24)], [0.015, 0.03, 0.05], _silk, 5)
	for s in [-1.0, 1.0]:
		var p := C + Vector3(s * 0.45, 0.45, 0.47)
		_box(_paint, p + Vector3(-0.08, 0, 0), Vector3(0.16, 0.42, 0.012), Color(0.92, 0.80, 0.34))   # paper wards
		_box(_paint, p + Vector3(-0.012, 0.05, 0.014), Vector3(0.024, 0.30, 0.005), _silk)
	_halo(hold + Vector3(0, -0.33, -0.12), 2.0, Color(0.45, 0.70, 1.0), 0.3)
	_light(C + Vector3(0, 1.8, 0.6), Color(0.55, 0.78, 1.0), 1.4, 4.0)


## The blade standing on `tip`; returns where the hilt starts.
func _sword_blade(style: int, tip: Vector3) -> Vector3:
	var steel := Color(0.66, 0.72, 0.80)
	var shine := Color(0.55, 0.85, 1.0)
	var top := tip + Vector3(0, 1.25, 0)
	match style:
		1:
			_slab(_metal, [[tip, 0.19], [top, 0.21]], 0.06, steel.darkened(0.15))
			_box(_glow, tip + Vector3(-0.025, 0.10, 0.062), Vector3(0.05, 1.05, 0.006), shine)
		2:   # sabre
			var secs: Array = []
			for i in 7:
				var u := i / 6.0
				secs.append([tip + Vector3(_vary("curve", 0.18, 0.55) * pow(1.0 - u, 2.0), u * 1.25, 0), lerpf(0.13, 0.09, u)])
			_slab(_metal, secs, 0.045, steel)
			for i in 6:
				_tube(_glow, [secs[i][0] + Vector3(0, 0, 0.05), secs[i + 1][0] + Vector3(0, 0, 0.05)], [0.012, 0.012], shine, 5)
		3:   # flame-shaped
			var secs: Array = []
			for i in 11:
				var u := i / 10.0
				secs.append([tip + Vector3(sin(u * PI * _vary("waves", 3.0, 8.0)) * _vary("ripple", 0.04, 0.10) * (1.0 - u * 0.5), u * 1.25, 0), 0.11])
			_slab(_metal, secs, 0.045, steel)
			for i in 10:
				_tube(_glow, [secs[i][0] + Vector3(0, 0, 0.05), secs[i + 1][0] + Vector3(0, 0, 0.05)], [0.012, 0.012], Color(1.0, 0.62, 0.25), 5)
		4:   # two points
			for s in [-1.0, 1.0]:
				_slab(_metal, [[tip + Vector3(s * 0.13, 0.05, 0), 0.055], [tip + Vector3(s * 0.085, 0.75, 0), 0.075]], 0.045, steel)
				_box(_glow, tip + Vector3(s * 0.105 - 0.01, 0.10, 0.047), Vector3(0.02, 0.62, 0.006), shine)
			_slab(_metal, [[tip + Vector3(0, 0.75, 0), 0.16], [top, 0.15]], 0.047, steel)
		_:
			_slab(_metal, [[tip, 0.10], [top, 0.15]], 0.05, steel)
			_box(_glow, tip + Vector3(-0.012, 0.12, 0.052), Vector3(0.024, 1.05, 0.006), shine)   # the fuller glows
	return top


func _sword_hilt(guard: int, g: Vector3) -> void:
	match guard:
		1:
			_lathe(_metal, g + Vector3(0, 0.045, -0.05), [[0.0, -0.01], [0.23, 0.0], [0.23, 0.09], [0.0, 0.10]], GOLD_DARK, 18, 1.0, Vector3.BACK)
			_torus(_metal, g + Vector3(0, 0.045, 0.055), 0.16, 0.022, GOLD, Vector3.BACK)
		2:
			_tube(_metal, [g + Vector3(-0.36, 0.30, 0), g + Vector3(-0.28, 0.07, 0), g + Vector3(0, 0.03, 0), g + Vector3(0.28, 0.07, 0), g + Vector3(0.36, 0.30, 0)], [0.012, 0.06, 0.08, 0.06, 0.012], GOLD_DARK, 8)
		3:
			_torus(_metal, g + Vector3(0, 0.02, 0), 0.075, 0.03, GOLD_DARK)
		_:
			_box(_metal, g + Vector3(-0.34, 0, -0.07), Vector3(0.68, 0.09, 0.14), GOLD_DARK)
			for s in [-1.0, 1.0]:
				_ball(_metal, g + Vector3(s * 0.37, 0.045, 0), Vector3(0.08, 0.08, 0.08), GOLD)
	_ball(_glow, g + Vector3(0, 0.045, 0.085), Vector3(0.04, 0.04, 0.02), Color(0.5, 0.9, 1.0))
	_tube(_paint, [g + Vector3(0, 0.09, 0), g + Vector3(0, 0.50, 0)], [0.055, 0.05], LACQUER_DARK, 8)
	for i in 5:
		_torus(_metal, g + Vector3(0, 0.14 + i * 0.08, 0), 0.058, 0.012, GOLD_DARK)
	_ball(_metal, g + Vector3(0, 0.56, 0), Vector3(0.09, 0.08, 0.09), GOLD)
	_tube(_paint, [g + Vector3(0, 0.56, 0.06), g + Vector3(0.10, 0.34, 0.12), g + Vector3(0.14, 0.02, 0.12)], [0.012, 0.02, 0.045], _silk, 6)   # tassel


## The Ever-Burning Lamp: its bowl, stem, upper lights and companions are the temple's own.
func _build_lamp() -> void:
	_dais(STONE_DARK, STONE, 0.45)
	if _variant == 0:   # the lightning that lit it split the old altar stone
		var bolt := [C + Vector3(-0.85, 2.3, -0.3), C + Vector3(-0.55, 1.8, -0.28), C + Vector3(-0.72, 1.6, -0.28), C + Vector3(-0.38, 0.95, -0.2), C + Vector3(-0.48, 0.45, 0.2)]
		_tube(_glow, bolt, [0.006, 0.03, 0.022, 0.028, 0.006], Color(0.70, 0.80, 1.0), 5)
		_box(_paint, C + Vector3(-0.66, 0.44, 0.02), Vector3(0.22, 0.03, 0.42), Color(0.04, 0.03, 0.03))
	elif _variant == 1:   # the pole it was carried up on, and the cloak that shielded it
		_tube(_paint, [C + Vector3(-1.0, 0.0, 0.28), C + Vector3(-0.62, 1.9, -0.22)], [0.03, 0.026], WOOD, 7)
		_tube(_paint, [C + Vector3(-0.70, 1.55, -0.12), C + Vector3(-0.90, 1.1, -0.05), C + Vector3(-0.82, 0.55, 0.05)], [0.05, 0.14, 0.20], _silk.darkened(0.3), 8)
	else:   # no one has ever seen it filled: the oil brims and spills over
		for i in 3:
			var a := PI * (0.22 + 0.28 * i)
			var lip := C + Vector3(cos(a) * 0.49, 1.52, sin(a) * 0.49)
			_tube(_glow, [lip, lip + Vector3(cos(a) * 0.04, -0.10, sin(a) * 0.04), lip + Vector3(cos(a) * 0.02, -0.34 - 0.08 * i, sin(a) * 0.02)], [0.022, 0.016, 0.008], Color(0.80, 0.45, 0.06), 6)
	match _pick("stem"):
		1:
			_tube(_metal, [C + Vector3(0, 0.45, 0), C + Vector3(0, 1.30, 0)], [0.11, 0.09], BRONZE, 10)
			var pts: Array = []
			var radii: Array = []
			for i in 25:
				var u := i / 24.0
				var a := u * TAU * 2.0
				pts.append(C + Vector3(cos(a) * 0.19, 0.50 + u * 0.72, sin(a) * 0.19))
				radii.append(lerpf(0.025, 0.07, u))
			_tube(_paint, pts, radii, Color(0.18, 0.48, 0.34), 7)
			_ball(_paint, pts[24] + Vector3(0.03, 0.04, 0.04), Vector3(0.11, 0.09, 0.10), Color(0.22, 0.55, 0.40))
		2:
			for i in 3:
				var a := PI / 2.0 + TAU * i / 3.0
				var d := Vector3(cos(a), 0, sin(a))
				_tube(_metal, [C + d * 0.52 + Vector3(0, 0.45, 0), C + d * 0.42 + Vector3(0, 0.80, 0), C + d * 0.14 + Vector3(0, 1.05, 0), C + d * 0.20 + Vector3(0, 1.30, 0)], [0.085, 0.07, 0.065, 0.05], BRONZE, 8)
		3:
			_box(_paint, C + Vector3(-0.26, 0.45, -0.26), Vector3(0.52, 0.12, 0.52), STONE_DARK)
			_box(_paint, C + Vector3(-0.16, 0.57, -0.16), Vector3(0.32, 0.62, 0.32), STONE)
			_box(_paint, C + Vector3(-0.28, 1.19, -0.28), Vector3(0.56, 0.12, 0.56), STONE_DARK)
		_:
			_lathe(_metal, C + Vector3(0, 0.45, 0), [[0.44, 0.0], [0.20, 0.14], [0.11, 0.34], [0.20, 0.46], [0.10, 0.58], [0.12, 0.72], [0.30, 0.84]], BRONZE, 14)
	var part := _part_begin()
	var oil := 1.455
	match _pick("bowl"):
		1:   # wide dish
			_lathe(_metal, C + Vector3(0, 1.28, 0), [[0.20, 0.0], [0.66, 0.12], [0.70, 0.19], [0.60, 0.19], [0.0, 0.14]], GOLD_DARK, 20)
			oil = 1.45
		2:   # square cauldron
			_box(_metal, C + Vector3(-0.42, 1.28, -0.32), Vector3(0.84, 0.30, 0.64), BRONZE)
			_box(_metal, C + Vector3(-0.46, 1.54, -0.36), Vector3(0.92, 0.07, 0.72), GOLD_DARK)
			for s in [-1.0, 1.0]:
				_torus(_metal, C + Vector3(s * 0.45, 1.68, 0), 0.10, 0.025, BRONZE, Vector3.BACK)
			oil = 1.615
		3:   # wine cup
			_lathe(_metal, C + Vector3(0, 1.28, 0), [[0.14, 0.0], [0.24, 0.10], [0.30, 0.34], [0.38, 0.48], [0.33, 0.48], [0.0, 0.42]], GOLD_DARK, 16)
			oil = 1.73
		_:
			_lotus(C + Vector3(0, 1.22, 0), 0.52, 0.34, BRONZE, GOLD)
			_lathe(_metal, C + Vector3(0, 1.28, 0), [[0.20, 0.0], [0.46, 0.14], [0.50, 0.24], [0.43, 0.24], [0.36, 0.17], [0.0, 0.17]], GOLD_DARK, 16)
	_part_end(part, C + Vector3(0, 1.28, 0), Vector3(_vary("bowl_wide", 0.78, 1.25), _vary("bowl_deep", 0.75, 1.3), 1.0))
	oil = 1.28 + (oil - 1.28) * _vary("bowl_deep", 0.75, 1.3)
	_lathe(_glow, C + Vector3(0, oil, 0), [[0.30, 0.0], [0.0, 0.012]], Color(0.75, 0.40, 0.08), 16)   # the oil
	var flame := C + Vector3(0, oil, 0)
	_flame(flame, _vary("flame", 0.32, 0.55))
	var wicks := int(_vary("wicks", 2.0, 8.99))
	for i in wicks:
		var a := TAU * i / wicks + PI / 4.0
		_flame(flame + Vector3(cos(a) * 0.24, -0.02, sin(a) * 0.24), 0.18)
	match _pick("tier"):
		1:
			_tube(_metal, [flame + Vector3(0, 0, -0.30), flame + Vector3(0, 0.66, -0.30), flame + Vector3(0, 0.70, 0)], [0.025, 0.025, 0.02], BRONZE, 6)
			_lathe(_metal, flame + Vector3(0, 0.66, 0), [[0.05, 0.0], [0.20, 0.08], [0.17, 0.10], [0.0, 0.07]], GOLD_DARK, 12)
			_flame(flame + Vector3(0, 0.76, 0), 0.22)
		2:
			_torus(_metal, flame + Vector3(0, 0.72, 0), 0.56, 0.02, GOLD_DARK)
			for i in 8:
				var a := TAU * i / 8.0
				var p := flame + Vector3(cos(a) * 0.56, 0.58, sin(a) * 0.56)
				_tube(_metal, [p + Vector3(0, 0.14, 0), p], [0.006, 0.006], GOLD_DARK, 4)
				_ball(_glow, p, Vector3(0.06, 0.05, 0.06), Color(1.0, 0.68, 0.22), 8, 5)
	var others: Array = [[0.74, 0.1], [0.92, -0.24]]
	for i in [1, 2, 0][_pick("side")]:
		for s in [-1.0, 1.0]:
			var p := C + Vector3(s * others[i][0], 0.45, others[i][1])
			_lathe(_metal, p, [[0.14, 0.0], [0.05, 0.10], [0.04, 0.50 + i * 0.3], [0.12, 0.62 + i * 0.3], [0.0, 0.62 + i * 0.3]], BRONZE, 10)
			_flame(p + Vector3(0, 0.62 + i * 0.3, 0), 0.16)
	_halo(flame + Vector3(0, 0.45, -0.05), 2.4, Color(1.0, 0.55, 0.18), 0.25)
	_light(flame + Vector3(0, 0.55, 0.35), Color(1.0, 0.64, 0.28), 1.3, 5.5)


## The Sleeping Dragon Pearl: the pearl's colour and size, and the dragon that guards it.
func _build_pearl() -> void:
	_dais(LACQUER_DARK, GOLD_DARK, 0.45)
	if _variant == 0:   # out of the mud of the lower pond: it still sits over the water, among lotus
		_lathe(_metal, C + Vector3(0, 0.45, 0), [[0.62, 0.0], [0.86, 0.34], [0.78, 0.36], [0.70, 0.24], [0.0, 0.24]], BRONZE, 18, 0.5)
		_lathe(_glow, C + Vector3(0, 0.75, 0), [[0.76, 0.0], [0.0, 0.006]], Color(0.06, 0.24, 0.24), 18, 0.5)
		for i in 3:
			_ripple(C + Vector3(0, 0.77, 0), 0.6, Color(0.75, 1.0, 0.95), i / 3.0)
		_lotus(C + Vector3(-0.42, 0.76, 0.02), 0.26, 0.16, Color(0.80, 0.42, 0.48), Color(0.95, 0.70, 0.72))
		_lotus(C + Vector3(0.46, 0.76, -0.04), 0.22, 0.14, Color(0.85, 0.82, 0.80), Color(0.98, 0.96, 0.92))
		for x in [-0.12, 0.14, 0.58]:
			_ball(_paint, C + Vector3(x, 0.775, 0.22), Vector3(0.13, 0.012, 0.09), Color(0.16, 0.40, 0.20), 10, 3)
		_pearl_orb()
		return
	if _variant == 2:   # it came down in a thunderstorm, through the roof
		for s in [-1.0, 1.0]:
			_tube(_paint, [C + Vector3(s * 0.95, 0.0, 0.1), C + Vector3(s * 0.30, 0.95, -0.12)], [0.07, 0.06], WOOD, 6)
			_box(_paint, C + Vector3(s * 0.62 - 0.14, 0.45, 0.12), Vector3(0.28, 0.07, 0.20), Color(0.20, 0.22, 0.26))
		_lathe(_metal, C + Vector3(0, 0.45, 0), [[0.40, 0.0], [0.16, 0.25], [0.14, 0.70], [0.40, 0.95], [0.32, 0.98], [0.0, 0.88]], BRONZE, 14)
		_lathe(_glow, C + Vector3(0, 2.05, -0.22), [[0.12, 0.0], [0.04, 0.75], [0.0, 0.76]], Color(0.55, 0.70, 0.90), 10)
		_pearl_orb()
		return
	var hide: Color = [Color(0.16, 0.52, 0.38), Color(0.86, 0.85, 0.80), Color(0.16, 0.15, 0.18), GOLD, Color(0.66, 0.10, 0.08)][_pick("dragon")]
	var trim := GOLD_DARK if _pick("dragon") != 3 else LACQUER
	var turns: float = [2.25, 3.5, 1.15][_pick("coil")] + _vary("turns", -0.3, 0.5)
	var thick: float = [0.14, 0.11, 0.19][_pick("coil")]
	var flip := -1.0 if _pick("neck") == 1 else 1.0
	var high := 0.40 if _pick("neck") == 2 else 0.0
	var pts: Array = []
	var radii: Array = []
	for i in 61:
		var u := i / 60.0
		var a := PI * 0.5 + (u - 1.0) * TAU * turns + TAU * 0.25   # every coil ends on the same side
		var r := lerpf(0.68, 0.42, u)
		pts.append(C + Vector3(flip * cos(a) * r * 1.15, 0.56 + u * 0.52, sin(a) * r * 0.66))
		radii.append(lerpf(0.03, thick, minf(u * 1.8, 1.0)))
	_tube(_paint if _pick("dragon") != 3 else _metal, pts, radii, hide, 8)
	var neck: Vector3 = pts[60]
	var head := C + Vector3(-0.56 * flip, 1.55 + high, 0.16)
	_tube(_paint, [neck, neck.lerp(head, 0.5) + Vector3(-0.18 * flip, 0.05, 0), head], [thick, 0.12, 0.11], hide, 8)
	_ball(_paint, head, Vector3(0.17, 0.13, 0.14), hide.lightened(0.08))
	_ball(_paint, head + Vector3(0.17 * flip, -0.03, 0.03), Vector3(0.14, 0.07, 0.09), hide.lightened(0.14))     # snout
	_ball(_paint, head + Vector3(0.13 * flip, -0.12, 0.02), Vector3(0.12, 0.035, 0.07), hide.darkened(0.2))      # jaw
	for z in [-0.09, 0.09]:
		_spike(_metal, head + Vector3(-0.06 * flip, 0.07, z), head + Vector3(-0.30 * flip, 0.32, z * 1.8), 0.035, GOLD)   # horns
		_box(_paint, head + Vector3(0.03 * flip - 0.035, 0.025, z * 1.45 - 0.012), Vector3(0.07, 0.016, 0.024), Color(0.05, 0.08, 0.06))  # closed eyes: it sleeps
		_tube(_metal, [head + Vector3(0.27 * flip, -0.02, z * 0.6), head + Vector3(0.36 * flip, -0.14, z * 2.2), head + Vector3(0.30 * flip, -0.34, z * 3.0)], [0.014, 0.01, 0.004], GOLD, 5)   # whiskers
	for i in range(10, 58, 4):
		var p: Vector3 = pts[i]
		_spike(_metal, p + Vector3(0, radii[i] * 0.8, 0), p + Vector3(0, radii[i] + 0.11, 0), 0.04, trim)
	_pearl_orb()


func _pearl_orb() -> void:
	var tone: Array = [
		[Color(0.72, 0.93, 0.90), Color(0.25, 0.75, 0.70)], [Color(0.98, 0.72, 0.76), Color(0.85, 0.30, 0.45)],
		[Color(0.12, 0.10, 0.18), Color(0.20, 0.08, 0.40)], [Color(1.00, 0.82, 0.34), Color(0.85, 0.52, 0.08)],
		[Color(0.66, 0.78, 1.00), Color(0.25, 0.40, 0.95)]][_pick("pearl")]
	var r: float = [0.30, 0.21, 0.40][_pick("size")] * _vary("pearl", 0.85, 1.15)
	var pearl := Node3D.new()
	pearl.position = C + Vector3(0.04, 1.78, 0)
	add_child(pearl)
	var st := _begin()
	_ball(st, Vector3.ZERO, Vector3.ONE * r, tone[0])
	var nacre := _material(0.3, 0.15)
	nacre.emission_enabled = true
	nacre.emission = tone[1]
	nacre.emission_energy_multiplier = 0.45
	_commit(pearl, st, nacre)
	_halo(Vector3.ZERO, r * 4.6, tone[1].lightened(0.35), 0.4, pearl)
	_float(pearl, 0.07, 1.1, 0.0)
	var company := _pick("company")
	if company > 0:
		var ring := Node3D.new()
		ring.position = pearl.position
		add_child(ring)
		var around := _begin()
		if company == 2:
			for tilt in [0.45, -0.45]:
				_torus(around, Vector3.ZERO, r + 0.22, 0.016, tone[1].lightened(0.55), Vector3(tilt, 1, 0.35).normalized())
		else:
			var count := int(_vary("moons", 2.0, 6.99)) if company == 1 else int(_vary("swarm", 10.0, 30.0))
			for i in count:
				var a := TAU * i / count
				_ball(around, Vector3(cos(a) * (r + 0.30), sin(a * 2.0) * 0.12, sin(a) * (r + 0.20)), Vector3.ONE * (0.085 if company == 1 else 0.035), tone[0].lightened(0.2), 9, 6)
		_commit(ring, around, _glow_material(1.1))
		_float(ring, 0.05, 1.1, 0.5 if company != 2 else 0.25)
	_light(pearl.position + Vector3(0, 0.1, 0.55), tone[1].lightened(0.5), 1.5, 4.5)


## The Bell That Rang Itself: its shape, metal, frame and ornament differ.
func _build_bell() -> void:
	_dais(STONE_DARK, STONE, 0.30)
	_bell_frame(_pick("frame"))
	var metal: Color = [VERDIGRIS, Color(0.66, 0.44, 0.16), Color(0.13, 0.13, 0.15), GOLD][_pick("metal")]
	var band := BRONZE if _pick("metal") != 1 else GOLD_DARK
	# [radius, height] from the lip up; the crown is always at height 1.25.
	var profile: Array = [
		[[0.56, 0.0], [0.54, 0.10], [0.47, 0.30], [0.43, 0.75], [0.39, 0.98], [0.29, 1.16], [0.12, 1.24], [0.0, 1.25]],
		[[0.42, 0.0], [0.40, 0.10], [0.34, 0.35], [0.32, 0.80], [0.29, 1.04], [0.20, 1.18], [0.08, 1.24], [0.0, 1.25]],
		[[0.70, 0.30], [0.68, 0.40], [0.60, 0.55], [0.56, 0.85], [0.50, 1.05], [0.36, 1.18], [0.14, 1.24], [0.0, 1.25]],
		[[0.60, 0.04], [0.55, 0.14], [0.45, 0.34], [0.41, 0.72], [0.37, 0.98], [0.27, 1.16], [0.11, 1.24], [0.0, 1.25]],
		[[0.40, 0.06], [0.52, 0.28], [0.56, 0.60], [0.53, 0.92], [0.42, 1.12], [0.24, 1.21], [0.10, 1.24], [0.0, 1.25]],
	][_pick("shape")]
	var wide := _vary("bell_wide", 0.82, 1.14)
	var belly := _vary("belly", 0.85, 1.2)
	for i in profile.size():   # this founder's own casting: the waist fuller or leaner, the whole wider or not
		var u: float = profile[i][1] / 1.25
		profile[i] = [float(profile[i][0]) * wide * lerpf(1.0, belly, sin(u * PI)), profile[i][1]]
	var base := C + Vector3(0, 0.98, 0)
	_torus(_metal, C + Vector3(0, 2.32, 0), 0.11, 0.035, BRONZE, Vector3.BACK)
	_lathe(_metal, base, profile, metal, 24)
	_torus(_metal, base + Vector3(0, profile[0][1] + 0.05, 0), _radius_at(profile, profile[0][1] + 0.05) + 0.004, 0.022, band)
	if _pick("shape") == 3:
		for i in 10:
			var a := TAU * i / 10.0
			_ball(_metal, base + Vector3(cos(a) * 0.57, 0.03, sin(a) * 0.57), Vector3(0.11, 0.09, 0.11), metal)
	match _pick("face"):
		0:
			var around := int(_vary("bosses", 8.0, 22.0))
			for row in int(_vary("rows", 1.0, 4.99)):
				for i in around:
					var a := TAU * (i + 0.5 * (row % 2)) / around
					var h := 0.56 + row * 0.11
					var r := _radius_at(profile, h)
					_ball(_metal, base + Vector3(cos(a) * r, h, sin(a) * r), Vector3.ONE * 0.028, GOLD_DARK)
		1:
			for h in [0.46, 0.72, 0.98]:
				_torus(_metal, base + Vector3(0, h, 0), _radius_at(profile, h) + 0.004, 0.022, band)
			for i in 11:
				var a := PI * (0.1 + 0.08 * i)
				var r := _radius_at(profile, 0.85) + 0.012
				_box(_glow, base + Vector3(cos(a) * r - 0.018, 0.79, sin(a) * r - 0.006), Vector3(0.036, 0.11 + 0.03 * (i % 2), 0.012), Color(0.85, 0.62, 0.20))
		2:
			var r := _radius_at(profile, 0.68)
			var at := base + Vector3(0, 0.68, r + 0.01)
			for i in 8:
				var a := TAU * i / 8.0
				_tube(_metal, [at, at + Vector3(cos(a) * 0.13, sin(a) * 0.13, 0.015), at + Vector3(cos(a) * 0.24, sin(a) * 0.24, -0.03)], [0.02, 0.06, 0.004], GOLD, 5)
			_ball(_glow, at + Vector3(0, 0, 0.02), Vector3(0.06, 0.06, 0.03), Color(1.0, 0.80, 0.35))
	if _pick("face") != 2:
		var z := _radius_at(profile, 0.42) + 0.012
		_box(_glow, base + Vector3(-0.05, 0.28, z), Vector3(0.10, 0.26, 0.012), Color(0.85, 0.62, 0.20))   # its one character
		_box(_glow, base + Vector3(-0.10, 0.40, z), Vector3(0.20, 0.035, 0.014), Color(0.85, 0.62, 0.20))
	if _variant == 1:   # cast to remember: the names on plaques round the frame
		for s in [-1.0, 1.0]:
			for i in 5:
				_box(_paint, C + Vector3(s * 0.84 - 0.09, 0.62 + i * 0.30, 0.14), Vector3(0.18, 0.24, 0.03), Color(0.09, 0.05, 0.03))
				_box(_glow, C + Vector3(s * 0.84 - 0.012, 0.66 + i * 0.30, 0.172), Vector3(0.024, 0.16, 0.004), Color(0.80, 0.62, 0.22))
	elif _variant == 2:   # a god's own striker, hanging where it was left
		_tube(_paint, [C + Vector3(0.50, 1.35, 0.68), C + Vector3(1.15, 1.42, 0.55)], [0.09, 0.09], WOOD, 9)
		for x in [0.60, 1.05]:
			_tube(_paint, [C + Vector3(x, 1.43, 0.66), C + Vector3(x * 0.9, 2.42, 0.05)], [0.012, 0.012], _silk, 5)
		_tube(_glow, [C + Vector3(-0.18, 1.32, 0.66), C + Vector3(-0.05, 1.56, 0.60), C + Vector3(-0.20, 1.76, 0.56), C + Vector3(-0.08, 2.02, 0.50)], [0.004, 0.016, 0.012, 0.003], Color(1.0, 0.88, 0.45), 4)
	for i in 3:   # it hums to itself: rings of sound spreading from the lip
		_ripple(C + Vector3(0, 0.96 + profile[0][1], 0), 0.95, Color(1.0, 0.85, 0.45), i / 3.0)
	_light(C + Vector3(0, 1.7, 0.9), Color(1.0, 0.80, 0.45), 0.7, 3.0)


static func _radius_at(profile: Array, h: float) -> float:
	for i in profile.size() - 1:
		if h <= float(profile[i + 1][1]):
			return lerpf(profile[i][0], profile[i + 1][0], clampf(inverse_lerp(profile[i][1], profile[i + 1][1], h), 0.0, 1.0))
	return 0.0


func _bell_frame(style: int) -> void:
	match style:
		1:   # timber A-frame
			for s in [-1.0, 1.0]:
				for z in [-0.34, 0.34]:
					_tube(_paint, [C + Vector3(s * 1.0, 0.30, z), C + Vector3(s * 0.82, 2.55, z * 0.1)], [0.07, 0.06], WOOD.lightened(0.15), 7)
			_tube(_paint, [C + Vector3(-1.1, 2.44, 0), C + Vector3(1.1, 2.44, 0)], [0.09, 0.09], WOOD, 8)
		2:   # stone arch
			for s in [-1.0, 1.0]:
				_box(_paint, C + Vector3(s * 0.90 - 0.14, 0.30, -0.16), Vector3(0.28, 1.70, 0.32), STONE)
			var pts: Array = []
			var radii: Array = []
			for i in 13:
				var a := PI - PI * i / 12.0
				pts.append(C + Vector3(cos(a) * 0.90, 2.00 + sin(a) * 0.62, 0))
				radii.append(0.15)
			_tube(_paint, pts, radii, STONE, 4)
			_box(_paint, C + Vector3(-0.03, 2.33, -0.03), Vector3(0.06, 0.20, 0.06), STONE_DARK)
		_:
			for s in [-1.0, 1.0]:
				_tube(_paint, [C + Vector3(s * 0.90, 0.30, 0), C + Vector3(s * 0.78, 2.46, 0)], [0.10, 0.085], LACQUER, 8)
				_ball(_metal, C + Vector3(s * 0.90, 0.36, 0), Vector3(0.17, 0.10, 0.17), BRONZE)
			_box(_paint, C + Vector3(-1.02, 2.40, -0.10), Vector3(2.04, 0.14, 0.20), LACQUER_DARK)
			if style == 0:
				_tube(_paint, [C + Vector3(-1.26, 2.70, 0), C + Vector3(-0.90, 2.58, 0), C + Vector3(0, 2.60, 0), C + Vector3(0.90, 2.58, 0), C + Vector3(1.26, 2.70, 0)],
					[0.04, 0.09, 0.10, 0.09, 0.04], Color(0.16, 0.18, 0.21), 8)
			else:   # a dragon's head at each end of the beam
				for s in [-1.0, 1.0]:
					var h := C + Vector3(s * 1.14, 2.50, 0)
					_ball(_metal, h, Vector3(0.19, 0.14, 0.13), GOLD)
					_ball(_metal, h + Vector3(s * 0.18, -0.03, 0), Vector3(0.13, 0.07, 0.09), GOLD)
					_ball(_glow, h + Vector3(s * 0.06, 0.06, 0.12), Vector3.ONE * 0.028, _silk.lightened(0.3), 6, 4)
					_spike(_metal, h + Vector3(-s * 0.02, 0.10, 0), h + Vector3(-s * 0.22, 0.34, 0), 0.04, GOLD_DARK)
					_tube(_paint, [h + Vector3(s * 0.22, -0.06, 0.04), h + Vector3(s * 0.28, -0.34, 0.06)], [0.012, 0.035], _silk, 5)


## The Thousand-Year Tree: trunk, crown and what people hang on it.
func _build_tree() -> void:
	var rng := _rng(int(design.get("seed", 5)))
	var plant: String = str(design.get("plant", ""))
	_lathe(_paint, C, [[0.92, 0.0], [0.92, 0.28], [0.82, 0.30], [0.0, 0.30]], STONE, 16, 0.55)
	_lathe(_paint, C + Vector3(0, 0.30, 0), [[0.80, 0.0], [0.0, 0.07]], Color(0.20, 0.30, 0.14), 16, 0.55)
	var bark := Color(0.32, 0.22, 0.14)
	var top := _tree_trunk(_pick("trunk"), bark)
	for i in 6:   # roots
		var a := TAU * i / 6.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a) * 0.55)
		_tube(_paint, [C + d * 0.18 + Vector3(0, 0.62, 0), C + d * 0.55 + Vector3(0, 0.40, 0), C + d * 0.90 + Vector3(0, 0.26, 0)], [0.13, 0.08, 0.02], bark, 6)
	var crown := _pick("crown")
	var tips: Array = [
		[Vector3(-0.85, 1.85, 0.05), Vector3(0.88, 1.78, 0.0), Vector3(-0.45, 2.30, -0.08), Vector3(0.52, 2.32, 0.05), Vector3(0.0, 2.55, -0.02), Vector3(0.15, 1.95, 0.28)],
		[Vector3(-1.35, 1.80, 0.05), Vector3(1.38, 1.76, 0.0), Vector3(-0.80, 2.05, -0.08), Vector3(0.85, 2.08, 0.05), Vector3(-0.15, 2.18, -0.02), Vector3(0.35, 1.90, 0.28)],
		[Vector3(-0.45, 1.70, 0.05), Vector3(0.48, 1.95, 0.0), Vector3(-0.38, 2.35, -0.08), Vector3(0.35, 2.60, 0.05), Vector3(0.0, 2.98, -0.02), Vector3(0.10, 1.55, 0.26)],
		[Vector3(-1.05, 1.55, 0.08), Vector3(-0.85, 1.72, 0.0), Vector3(1.05, 1.95, 0.0), Vector3(0.85, 2.12, 0.05), Vector3(0.0, 2.80, -0.02), Vector3(-0.22, 2.64, 0.10)],
	][crown]
	var spread := 0.60 if crown == 3 else 1.0
	var grow := Vector2(_vary("boughs_wide", 0.72, 1.02), _vary("boughs_tall", 0.9, 1.1))
	for i in tips.size():
		tips[i] = Vector3(tips[i].x * grow.x + rng.randf_range(-0.18, 0.18), tips[i].y * grow.y + rng.randf_range(-0.15, 0.15), tips[i].z)
	for i in int(_vary("limbs", 0.0, 3.99)):   # and a few boughs no other tree has
		tips.append(Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(1.5, 2.5), rng.randf_range(-0.1, 0.25)))
	for i in tips.size():
		var from: Vector3 = top + Vector3(0.05 if i % 2 == 0 else -0.02, -0.55 + 0.11 * i, 0)
		var to: Vector3 = C + tips[i]
		_tube(_paint, [from, from.lerp(to, 0.55) + Vector3(0, 0.12, 0), to], [0.09, 0.055, 0.02], bark, 6)
		if plant == "willow":
			for k in 10:
				var at := to + Vector3(rng.randf_range(-0.28, 0.28), rng.randf_range(-0.02, 0.14), rng.randf_range(-0.18, 0.18)) * spread
				_ball(_paint, at, Vector3(0.14, 0.07, 0.11), Color(0.36, 0.56, 0.20), 8, 5)
				_tube(_paint, [at, at + Vector3(rng.randf_range(-0.08, 0.08), -rng.randf_range(0.4, 0.8), 0.05)], [0.028, 0.004], Color(0.46, 0.66, 0.24), 4)
		for k in (0 if plant == "willow" else 7):
			var j := Vector3(rng.randf_range(-0.30, 0.30), rng.randf_range(-0.12, 0.20), rng.randf_range(-0.22, 0.22)) * spread
			var r := rng.randf_range(0.15, 0.28)
			var leaf := Color(0.14, 0.34, 0.16).lerp(Color(0.38, 0.55, 0.20), rng.randf())
			var flat := 0.62
			match plant:
				"pine":
					leaf = Color(0.07, 0.24, 0.18).lerp(Color(0.16, 0.36, 0.22), rng.randf())
					flat = 0.30
				"plum blossom":
					leaf = Color(0.92, 0.55, 0.64).lerp(Color(0.99, 0.86, 0.88), rng.randf())
					r *= 0.8
				"peach":
					if k % 2 == 0:
						_ball(_paint, to + j + Vector3(0, -0.08, r * 0.8), Vector3(0.075, 0.08, 0.07), Color(0.98, 0.58, 0.38), 8, 6)
				"bamboo":
					for n in 4:
						var tip := to + j + Vector3(rng.randf_range(-0.2, 0.2), -0.16, rng.randf_range(0.0, 0.15))
						_tube(_paint, [to + j, tip], [0.035, 0.002], Color(0.45, 0.66, 0.20), 4)
					r *= 0.55
			_ball(_paint, to + j, Vector3(r, r * flat, r * 0.8), leaf, 8, 5)
		for k in 2:
			var p := from.lerp(to, 0.6 + 0.3 * k) + Vector3(0, 0.04, 0.09)
			var drop := rng.randf_range(0.28, 0.55)
			_tree_hanging(_pick("hung"), p, drop, i + k)
	if _variant == 0:   # planted as a promise: the friend's cushion still waits
		_ball(_paint, C + Vector3(0.66, 0.40, 0.28), Vector3(0.20, 0.08, 0.17), _silk)
		_lathe(_paint, C + Vector3(0.40, 0.34, 0.40), [[0.04, 0.0], [0.07, 0.07], [0.0, 0.08]], Color(0.75, 0.82, 0.78), 8)
	elif _variant == 1:   # where the god first set foot
		var foot := C + Vector3(-0.62, 0.33, 0.30)
		_ball(_glow, foot, Vector3(0.09, 0.012, 0.13), Color(1.0, 0.82, 0.35))
		for i in 5:
			_ball(_glow, foot + Vector3(-0.08 + i * 0.04, 0, -0.17 + absf(i - 2) * 0.012), Vector3(0.018, 0.01, 0.02), Color(1.0, 0.82, 0.35), 6, 4)
	else:   # its roots have lifted the floor again
		for s in [-1.0, 1.0]:
			for i in 2:
				var at := C + Vector3(s * (0.95 + i * 0.22), 0.10 - i * 0.05, -0.20 + i * 0.35)
				_tube(_paint, [C + Vector3(s * 0.5, 0.30, 0.0), at, at + Vector3(s * 0.22, -0.1, 0.08)], [0.10, 0.07, 0.02], bark, 6)
				_box(_paint, at + Vector3(-0.14, 0.04, -0.10), Vector3(0.28, 0.06, 0.22), STONE)
	for i in 12:   # slow green-gold motes: the life in it
		var m := Node3D.new()
		m.position = C + Vector3(rng.randf_range(-1.1, 1.1), rng.randf_range(0.7, 2.4), rng.randf_range(-0.1, 0.55))
		add_child(m)
		var st := _begin()
		_ball(st, Vector3.ZERO, Vector3.ONE * 0.022, Color(0.80, 1.0, 0.45), 6, 4)
		_commit(m, st, _glow_material(1.8))
		_float(m, rng.randf_range(0.08, 0.20), rng.randf_range(0.4, 1.0), 0.0, rng.randf() * TAU)
	_light(C + Vector3(0, 1.4, 1.0), Color(0.75, 1.0, 0.55), 0.8, 3.5)


## The trunk (or trunks); returns the point the branches leave from.
func _tree_trunk(style: int, bark: Color) -> Vector3:
	match style:
		1:
			for s in [-1.0, 1.0]:
				var pts: Array = []
				var radii: Array = []
				for i in 13:
					var u := i / 12.0
					var a := u * TAU * 1.25 + (0.0 if s > 0 else PI)
					pts.append(C + Vector3(cos(a) * 0.20 * (1.0 - u * 0.5), 0.30 + u * 1.45, sin(a) * 0.16))
					radii.append(lerpf(0.20, 0.09, u))
				_tube(_paint, pts, radii, bark if s > 0 else bark.lightened(0.12), 8)
			return C + Vector3(0, 1.70, 0)
		2:
			for x in [-1.0, 0.0, 1.0]:
				_tube(_paint, [C + Vector3(x * 0.10, 0.30, 0), C + Vector3(x * 0.40, 0.95, 0), C + Vector3(x * 0.24, 1.70, 0)], [0.20, 0.12, 0.07], bark.darkened(0.08 * absf(x)), 8)
			return C + Vector3(0, 1.70, 0)
		3:
			_tube(_paint, [C + Vector3(0, 0.30, 0), C + Vector3(-0.02, 0.85, 0), C + Vector3(0.02, 1.45, 0), C + Vector3(0, 2.0, 0)], [0.50, 0.36, 0.30, 0.10], bark, 10)
			_ball(_paint, C + Vector3(0, 0.95, 0.30), Vector3(0.19, 0.42, 0.12), Color(0.05, 0.03, 0.02))
			_ball(_glow, C + Vector3(0, 0.82, 0.41), Vector3.ONE * 0.04, Color(0.80, 1.0, 0.45))
			return C + Vector3(0, 1.70, 0)
		4:
			_tube(_paint, [C + Vector3(-0.30, 0.30, 0), C + Vector3(-0.20, 0.90, 0), C + Vector3(0.20, 1.30, 0), C + Vector3(0.55, 1.55, 0)], [0.34, 0.20, 0.16, 0.10], bark, 9)
			_tube(_paint, [C + Vector3(0.72, 0.30, 0.20), C + Vector3(0.45, 1.42, 0.05)], [0.045, 0.04], WOOD, 6)
			for s in [-1.0, 1.0]:
				_tube(_paint, [C + Vector3(0.45, 1.42, 0.05), C + Vector3(0.45 + s * 0.14, 1.60, 0.05)], [0.035, 0.025], WOOD, 5)
			return C + Vector3(0.42, 1.60, 0)
		_:
			_tube(_paint, [C + Vector3(0, 0.30, 0), C + Vector3(-0.12, 0.75, 0.02), C + Vector3(0.12, 1.25, -0.02), C + Vector3(-0.04, 1.75, 0), C + Vector3(0.02, 2.05, 0)],
				[0.36, 0.22, 0.20, 0.13, 0.08], bark, 9)
			_tube(_paint, [C + Vector3(0.12, 0.35, 0.06), C + Vector3(0.14, 0.9, 0.12), C + Vector3(-0.08, 1.45, 0.08)], [0.13, 0.09, 0.07], bark.darkened(0.15), 7)
			return C + Vector3(0, 1.70, 0)


func _tree_hanging(style: int, p: Vector3, drop: float, n: int) -> void:
	var silk := _silk if n % 3 != 0 else Color(0.90, 0.68, 0.16)
	match style:
		2:   # wish tablets
			_tube(_paint, [p, p + Vector3(0, -drop, 0)], [0.006, 0.006], _silk, 4)
			_box(_paint, p + Vector3(-0.06, -drop - 0.14, -0.008), Vector3(0.12, 0.15, 0.016), Color(0.72, 0.50, 0.26))
			_box(_paint, p + Vector3(-0.008, -drop - 0.12, 0.009), Vector3(0.016, 0.10, 0.003), Color(0.15, 0.08, 0.04))
		3:   # paper lanterns
			_tube(_paint, [p, p + Vector3(0, -drop, 0)], [0.005, 0.005], WOOD, 4)
			_ball(_glow, p + Vector3(0, -drop - 0.08, 0), Vector3(0.075, 0.09, 0.075), Color(1.0, 0.55, 0.20) if n % 2 == 0 else Color(0.95, 0.80, 0.45), 9, 6)
		_:
			_box(_paint, p + Vector3(-0.022, -drop, 0), Vector3(0.044, drop, 0.008), silk)
			if style == 1:
				_lathe(_metal, p + Vector3(0, -drop - 0.11, 0), [[0.065, 0.0], [0.05, 0.07], [0.02, 0.11], [0.0, 0.11]], GOLD, 8)


## The Fallen Star: the shape of the rock, the colour of its fire and what circles it.
func _build_star() -> void:
	var rng := _rng(int(design.get("seed", 23)))
	_lathe(_paint, C, [[0.98, 0.0], [0.86, 0.22], [0.66, 0.24], [0.45, 0.10], [0.0, 0.10]], Color(0.20, 0.17, 0.16), 14, 0.55)
	for i in 9:
		var a := TAU * i / 9.0
		_rock(C + Vector3(cos(a) * 0.82, 0.24, sin(a) * 0.44), Vector3(0.14, 0.15, 0.11), STONE_DARK.darkened(0.25), rng)
	if _variant == 0:   # it landed softly, warm as bread, and was given a cushion
		_ball(_paint, C + Vector3(0, 0.48, 0), Vector3(0.62, 0.20, 0.38), _silk)
		for s in [-1.0, 1.0]:
			_tube(_paint, [C + Vector3(s * 0.55, 0.48, 0.22), C + Vector3(s * 0.66, 0.22, 0.32)], [0.02, 0.05], GOLD, 6)
	elif _variant == 2:   # a very expensive rock, kept in a cage to match
		for i in 8:
			var a := TAU * i / 8.0 + PI / 8.0
			var d := Vector3(cos(a) * 0.74, 0, sin(a) * 0.48)
			_tube(_metal, [C + d + Vector3(0, 0.2, 0), C + d + Vector3(0, 1.95, 0), C + Vector3(0, 2.45, 0)], [0.022, 0.022, 0.018], GOLD, 6)
		_ball(_metal, C + Vector3(0, 2.49, 0), Vector3.ONE * 0.08, GOLD)
	var fire: Color = [Color(0.55, 0.70, 1.0), Color(1.0, 0.72, 0.20), Color(0.40, 1.0, 0.50), Color(1.0, 0.16, 0.10), Color(0.95, 0.97, 1.0)][_pick("light")]
	var star := Node3D.new()
	star.position = C + Vector3(0, 1.38, 0)
	add_child(star)
	var paint := _begin()
	var glow := _begin()
	var dark := Color(0.14, 0.13, 0.18)
	match _pick("rock"):
		1:
			_rock(Vector3.ZERO, Vector3(0.28, 0.80, 0.26), dark, rng, paint)
			_cracks(glow, Vector3.ZERO, Vector3(0.28, 0.80, 0.26), 7, fire, rng)
		2:
			for at in [Vector3(-0.34, -0.18, 0), Vector3(0.36, -0.04, -0.05), Vector3(-0.03, 0.40, 0.04)]:
				_rock(at, Vector3(0.27, 0.27, 0.24), dark, rng, paint)
				_cracks(glow, at, Vector3(0.27, 0.27, 0.24), 3, fire, rng)
				_tube(glow, [at * 0.45, Vector3(0, 0.05, 0)], [0.016, 0.004], fire, 5)
		3:
			_rock(Vector3.ZERO, Vector3(0.66, 0.60, 0.17), dark, rng, paint)
			_cracks(glow, Vector3.ZERO, Vector3(0.66, 0.60, 0.17), 8, fire, rng)
		4:
			for i in 10:
				var a := TAU * i / 10.0
				_rock(Vector3(cos(a) * 0.44, sin(a) * 0.44, 0), Vector3(0.19, 0.19, 0.17), dark, rng, paint)
			_torus(glow, Vector3(0, 0, 0.06), 0.28, 0.022, fire, Vector3.BACK)
		_:
			_rock(Vector3.ZERO, Vector3(0.46, 0.52, 0.40), dark, rng, paint)
			_cracks(glow, Vector3.ZERO, Vector3(0.46, 0.52, 0.40), 7, fire, rng)
	var bulk := Vector3(_vary("star_w", 0.8, 1.2), _vary("star_h", 0.8, 1.2), 1.0)
	_commit(star, paint, _material(0.55, 0.35))
	_commit(star, glow, _glow_material(2.0))
	star.scale = bulk
	_halo(Vector3.ZERO, 2.2, fire.darkened(0.1), 0.55, star)
	_float(star, 0.08, 0.8, 0.12 if _pick("rock") in [0, 2] else 0.0)
	var count: int = [6, 3, 22, 0][_pick("shards")]
	if count > 0:
		count += int(_vary("shards", -1.0, 3.99))
	if count > 0:
		var ring := Node3D.new()
		ring.position = star.position
		add_child(ring)
		var shards := _begin()
		var big: float = [1.0, 2.0, 0.45, 1.0][_pick("shards")]
		for i in count:
			var a := TAU * i / count
			var p := Vector3(cos(a) * 0.84, rng.randf_range(-0.3, 0.35), sin(a) * 0.52)
			_spike(shards, p, p + Vector3(0, rng.randf_range(0.12, 0.24) * big, 0), 0.055 * big, fire.darkened(0.15))
			_spike(shards, p, p - Vector3(0, 0.09 * big, 0), 0.055 * big, fire.darkened(0.4))
		_commit(ring, shards, _glow_material(1.2))
		_float(ring, 0.05, 1.3, 0.5)
	_light(C + Vector3(0, 1.4, 0.8), fire.lightened(0.15), 1.6, 4.5)


## Cracks of light over a rock of radius rad at `at`.
func _cracks(st: SurfaceTool, at: Vector3, rad: Vector3, n: int, col: Color, rng: RandomNumberGenerator) -> void:
	for c in n:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(0.1, 1.0) * (1.0 if c < n - 2 else -1.0)).normalized()
		var pts: Array = []
		for k in 5:
			pts.append(at + dir * rad * 1.05)
			dir = (dir + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4))).normalized()
		_tube(st, pts, [0.008, 0.028, 0.022, 0.018, 0.005], col, 5)


## The Preserved Body of the Founder: robe, headwear, beard, hands and the niche.
func _build_body() -> void:
	_dais(LACQUER_DARK, GOLD_DARK, 0.62)
	_body_niche(_pick("niche"))
	var y := 0.62
	var robe: Color = [Color(0.62, 0.30, 0.07), Color(0.48, 0.34, 0.20), Color(0.38, 0.38, 0.40), Color(0.50, 0.07, 0.06), Color(0.08, 0.07, 0.09)][_pick("robe")]
	var skin := Color(0.46, 0.33, 0.19)
	if _variant == 0:       # lacquered and gilded
		skin = Color(0.90, 0.66, 0.20)
	elif _variant == 2:     # ask him anything: petitions are left in slips before him
		for i in 11:
			_box(_paint, C + Vector3(-0.95 + i * 0.19, 0.625 + 0.004 * i, 0.30), Vector3(0.07, 0.006, 0.17), IVORY)
		for s in [-1.0, 1.0]:
			_box(_paint, C + Vector3(s * 1.02 - 0.05, 0.55, 0.2), Vector3(0.10, 0.62, 0.10), WOOD)
			for i in 6:
				_box(_paint, C + Vector3(s * 1.02 - 0.085, 0.66 + i * 0.085, 0.30 + 0.002 * i), Vector3(0.17, 0.05, 0.008), IVORY.darkened(0.06 * (i % 3)))
	_ball(_paint, C + Vector3(0, y + 0.05, 0.02), Vector3(0.58, 0.06, 0.38), Color(0.90, 0.68, 0.18).lerp(_silk, _vary("cushion", 0.0, 1.0)))     # cushion
	var part := _part_begin()
	_ball(_paint, C + Vector3(0, y + 0.22, 0.04), Vector3(0.50, 0.17, 0.34), robe.darkened(0.2))
	_lathe(_paint, C + Vector3(0, y + 0.24, -0.04), [[0.34, 0.0], [0.26, 0.26], [0.27, 0.52], [0.18, 0.66], [0.08, 0.72]], robe, 12, 0.72)
	if _pick("robe") == 1:   # patches
		var rng := _rng(int(design.get("seed", 0)) + 5)
		for i in 26:
			var a := rng.randf_range(0.15, PI - 0.15)
			var h := rng.randf_range(0.04, 0.55)
			var r := lerpf(0.34, 0.27, h / 0.55)
			_ball(_paint, C + Vector3(cos(a) * r, y + 0.24 + h, -0.04 + sin(a) * r * 0.72), Vector3(0.055, 0.05, 0.02),
				[Color(0.62, 0.30, 0.07), Color(0.38, 0.38, 0.40), Color(0.50, 0.07, 0.06), Color(0.22, 0.34, 0.30), _silk][i % 5], 6, 4)
	for s in [-1.0, 1.0]:
		var arm := [C + Vector3(s * 0.25, y + 0.80, -0.02), C + Vector3(s * 0.36, y + 0.48, 0.08), C + Vector3(s * 0.08, y + 0.40, 0.28)]
		_tube(_paint, arm, [0.09, 0.08, 0.06], robe, 8)
		if _pick("robe") == 4:
			_torus(_metal, arm[2], 0.065, 0.014, GOLD, (arm[2] - arm[1]).normalized())
	_ball(_paint, C + Vector3(0, y + 0.40, 0.30), Vector3(0.11, 0.05, 0.07), skin)
	_tube(_paint, [C + Vector3(-0.21, y + 0.82, 0.10), C + Vector3(0.0, y + 0.58, 0.20), C + Vector3(0.22, y + 0.40, 0.17)], [0.045, 0.055, 0.045], _silk if _pick("robe") != 4 else GOLD, 6)
	_body_hands(_pick("hands"), C + Vector3(0, y + 0.40, 0.34))
	var h := C + Vector3(0, y + 1.10, 0.04)
	_ball(_paint, h, Vector3(0.155, 0.19, 0.16), skin)
	for s in [-1.0, 1.0]:
		_box(_paint, h + Vector3(s * 0.062 - 0.03, 0.005, 0.15), Vector3(0.06, 0.012, 0.012), Color(0.16, 0.09, 0.05))
	_body_head(_pick("head"), h, robe)
	var beard := _pick("beard")
	if beard != 1:
		var long := (0.55 if beard == 2 else 0.19) * _vary("beard", 0.6, 1.3)
		for s in [-1.0, 1.0]:
			_tube(_paint, [h + Vector3(s * 0.03, -0.065, 0.15), h + Vector3(s * 0.10, -0.12, 0.13), h + Vector3(s * 0.11, -0.28, 0.14)], [0.014, 0.012, 0.004], IVORY, 5)
		_tube(_paint, [h + Vector3(0, -0.14, 0.12), h + Vector3(0, -0.19 - long, 0.19 + long * 0.3)], [0.055 + long * 0.06, 0.006], IVORY, 7)
	if beard == 3:
		for s in [-1.0, 1.0]:
			_tube(_paint, [h + Vector3(s * 0.04, 0.05, 0.155), h + Vector3(s * 0.19, 0.06, 0.13), h + Vector3(s * 0.21, -0.30, 0.15)], [0.022, 0.022, 0.004], IVORY, 5)
	_part_end(part, C + Vector3(0, y + 0.05, 0), Vector3(_vary("frame", 0.84, 1.18), _vary("stature", 0.88, 1.14), 1.0))
	for s in [-1.0, 1.0]:
		var p := C + Vector3(s * 0.55, y, 0.28)
		_lathe(_paint, p, [[0.05, 0.0], [0.09, 0.08], [0.05, 0.12], [0.0, 0.13]], Color(0.75, 0.82, 0.78), 10)   # tea
		_flame(C + Vector3(s * 0.82, 0.62, 0.22), 0.14)
		_box(_paint, C + Vector3(s * 0.82 - 0.03, 0.44, 0.19), Vector3(0.06, 0.18, 0.06), IVORY)
	_light(C + Vector3(0, 1.9, 0.75), Color(1.0, 0.74, 0.42), 1.0, 3.5)


func _body_niche(style: int) -> void:
	match style:
		1:   # shrine cabinet with its doors open
			for s in [-1.0, 1.0]:
				_box(_paint, C + Vector3(s * 0.74 - 0.05, 0.62, -0.46), Vector3(0.10, 1.66, 0.40), LACQUER)
				_box(_paint, C + Vector3(s * 0.96 - 0.17, 0.66, -0.06), Vector3(0.34, 1.56, 0.05), LACQUER_DARK)
				for i in 3:
					_box(_metal, C + Vector3(s * 0.96 - 0.11, 0.80 + i * 0.48, -0.008), Vector3(0.22, 0.30, 0.012), GOLD_DARK)
			_box(_paint, C + Vector3(-0.80, 2.28, -0.46), Vector3(1.60, 0.16, 0.42), LACQUER)
			for i in 3:
				_box(_metal, C + Vector3(-0.62 + i * 0.16, 2.44 + i * 0.12, -0.42 + i * 0.03), Vector3(1.24 - i * 0.32, 0.12, 0.34 - i * 0.06), GOLD_DARK)
			_box(_paint, C + Vector3(-0.66, 0.62, -0.46), Vector3(1.32, 1.66, 0.05), Color(0.20, 0.10, 0.06))
		2:   # stone alcove
			var rng := _rng(int(design.get("seed", 0)) + 9)
			for i in 11:
				var a := PI - PI * i / 10.0
				_rock(C + Vector3(cos(a) * 0.88, 1.10 + sin(a) * 1.18, -0.32), Vector3(0.24, 0.24, 0.18), STONE_DARK, rng)
			for s in [-1.0, 1.0]:
				_rock(C + Vector3(s * 0.90, 0.80, -0.30), Vector3(0.22, 0.34, 0.20), STONE, rng)
			_box(_paint, C + Vector3(-0.70, 0.62, -0.47), Vector3(1.40, 1.30, 0.05), Color(0.10, 0.09, 0.09))
		_:
			for s in [-1.0, 1.0]:
				_tube(_paint, [C + Vector3(s * 0.78, 0.62, -0.32), C + Vector3(s * 0.78, 2.34, -0.32)], [0.06, 0.055], LACQUER, 8)
				for i in 3:   # drawn-back curtains
					_tube(_paint, [C + Vector3(s * (0.70 - i * 0.07), 2.28, -0.30), C + Vector3(s * (0.74 - i * 0.03), 1.55, -0.26), C + Vector3(s * (0.66 - i * 0.06), 0.64, -0.24)],
						[0.05, 0.035, 0.085], Color(0.85, 0.62, 0.14).darkened(0.08 * i), 7)
			_box(_paint, C + Vector3(-0.90, 2.28, -0.44), Vector3(1.80, 0.16, 0.44), LACQUER_DARK)
			_box(_metal, C + Vector3(-0.96, 2.44, -0.48), Vector3(1.92, 0.07, 0.52), GOLD_DARK)
			for i in 15:
				_box(_paint, C + Vector3(-0.88 + i * 0.12, 2.12, -0.02), Vector3(0.08, 0.17, 0.02), Color(0.85, 0.62, 0.14) if i % 2 == 0 else _silk)
			_box(_paint, C + Vector3(-0.66, 0.62, -0.46), Vector3(1.32, 1.50, 0.05), Color(0.16, 0.08, 0.06))   # the back of the niche


func _body_head(style: int, h: Vector3, robe: Color) -> void:
	match style:
		1:   # tall abbot's hat
			_lathe(_paint, h + Vector3(0, 0.11, -0.01), [[0.17, 0.0], [0.19, 0.12], [0.23, 0.30], [0.0, 0.42]], _silk, 4)
			_torus(_metal, h + Vector3(0, 0.12, -0.01), 0.17, 0.022, GOLD)
			_ball(_metal, h + Vector3(0, 0.54, -0.01), Vector3.ONE * 0.04, GOLD)
		2:   # hood
			_ball(_paint, h + Vector3(0, 0.07, -0.05), Vector3(0.20, 0.20, 0.17), robe.darkened(0.15))
			for s in [-1.0, 1.0]:
				_tube(_paint, [h + Vector3(s * 0.15, 0.08, 0.02), h + Vector3(s * 0.22, -0.16, 0.02), h + Vector3(s * 0.25, -0.34, 0.03)], [0.06, 0.08, 0.02], robe.darkened(0.15), 6)
		3:   # lotus crown
			for i in 9:
				var a := TAU * i / 9.0
				var d := Vector3(cos(a), 0, sin(a))
				_tube(_metal, [h + d * 0.11 + Vector3(0, 0.13, 0), h + d * 0.17 + Vector3(0, 0.23, 0), h + d * 0.15 + Vector3(0, 0.34, 0)], [0.03, 0.05, 0.003], GOLD, 5)
			_ball(_glow, h + Vector3(0, 0.22, 0.16), Vector3.ONE * 0.028, _silk.lightened(0.3), 6, 4)


func _body_hands(style: int, at: Vector3) -> void:
	match style:
		1:   # staff across the knees
			_tube(_paint, [at + Vector3(-0.68, -0.05, 0.02), at + Vector3(0.68, 0.06, 0.02)], [0.025, 0.025], WOOD, 7)
			_torus(_metal, at + Vector3(0.74, 0.065, 0.02), 0.07, 0.014, GOLD, Vector3.BACK)
		2:   # fly whisk
			_tube(_paint, [at + Vector3(0.05, 0.0, 0.03), at + Vector3(0.30, 0.34, 0.0)], [0.018, 0.018], LACQUER, 6)
			for i in 6:
				_tube(_paint, [at + Vector3(0.30, 0.34, 0.0), at + Vector3(0.44 + i * 0.012, 0.30, 0.02), at + Vector3(0.44 + i * 0.022, -0.02 + i * 0.012, 0.05)], [0.012, 0.014, 0.003], IVORY, 4)
		3:   # beads
			for i in 18:
				var a := TAU * i / 18.0
				_ball(_paint, at + Vector3(cos(a) * 0.17, -0.06 + sin(a) * 0.10, 0.04 + sin(a) * 0.02), Vector3.ONE * 0.028, Color(0.28, 0.10, 0.05), 6, 4)


## The Bones of the Sleeping Beast: the ribs, the skull's shape, its eyes and old marks on it.
func _build_bones() -> void:
	var rng := _rng(int(design.get("seed", 31)))
	var beast: String = str(design.get("animal", "ox"))
	_dais(STONE_DARK, STONE, 0.40)
	var bone := IVORY
	var style := _pick("ribs")
	var pairs: int = [4, 3, 6, 4][style] + int(_vary("ribs", 0.0, 2.99))
	var thick: float = [0.085, 0.13, 0.055, 0.085][style]
	for i in pairs:
		var x := 0.30 + i * 0.60 / (pairs - 1)
		var u := float(i) * 3.0 / (pairs - 1)
		for s in [-1.0, 1.0]:
			var pts := [C + Vector3(s * x, 0.40, -0.16), C + Vector3(s * (x + 0.30), 1.20 + u * 0.05, -0.30), C + Vector3(s * (x + 0.12), 2.00 - u * 0.12, -0.20), C + Vector3(s * (x - 0.18), 2.28 - u * 0.16, -0.06)]
			if style == 3:   # curled in like fingers
				pts = [C + Vector3(s * x, 0.40, -0.16), C + Vector3(s * (x + 0.38), 1.00 + u * 0.05, 0.0), C + Vector3(s * (x + 0.22), 1.45 - u * 0.08, 0.28), C + Vector3(s * (x - 0.08), 1.40 - u * 0.10, 0.38)]
			_tube(_paint, pts, [thick, thick * 0.82, thick * 0.6, 0.012], bone.darkened(0.06 + 0.05 * u), 7)
	for i in 6:   # the neck rising to the skull
		_ball(_paint, C + Vector3(0, 0.50 + i * 0.17, -0.34 + i * 0.015), Vector3(0.17 - i * 0.008, 0.09, 0.11), bone.darkened(0.15))
	var k := C + Vector3(0, 1.62, -0.02)
	var drop := 0.24 if _variant == 1 else 0.0                                              # died mid-sentence
	var part := _part_begin()
	_ball(_paint, k, Vector3(0.40, 0.30, 0.30), bone)                                       # cranium
	_lathe(_paint, k + Vector3(0, -0.46, 0.18), [[0.11, 0.0], [0.18, 0.12], [0.22, 0.34], [0.28, 0.50]], bone, 10, 0.7)   # muzzle
	for s in [-1.0, 1.0]:
		_ball(_paint, k + Vector3(s * 0.20, 0.08, 0.20), Vector3(0.17, 0.08, 0.13), bone.lightened(0.08))     # brow
		_ball(_paint, k + Vector3(s * 0.17, -0.04, 0.265), Vector3(0.10, 0.085, 0.05), Color(0.07, 0.04, 0.03))  # sockets
		if _pick("eyes") in [0, 2] or (_pick("eyes") == 1 and s < 0):
			_ball(_glow, k + Vector3(s * 0.17, -0.045, 0.315), Vector3(0.028, 0.022, 0.014), Color(1.0, 0.30, 0.08))  # not quite dead
		_ball(_paint, k + Vector3(s * 0.055, -0.36, 0.33), Vector3(0.028, 0.04, 0.02), Color(0.10, 0.06, 0.04))
		_beast_crown(k, s, beast, bone)
		_spike(_paint, k + Vector3(s * 0.11, -0.44, 0.27), k + Vector3(s * 0.14, -0.70, 0.30), 0.04, bone.lightened(0.15))   # fangs
		_tube(_paint, [k + Vector3(s * 0.30, -0.18, 0.04), k + Vector3(s * 0.24, -0.62 - drop, 0.18), k + Vector3(0, -0.74 - drop, 0.34)], [0.075, 0.06, 0.05], bone.darkened(0.1), 7)   # jaw
	for i in 4:
		_spike(_paint, k + Vector3(-0.075 + i * 0.05, -0.46, 0.33), k + Vector3(-0.075 + i * 0.05, -0.56, 0.34), 0.02, bone)
	if beast in ["heron", "crane", "crow", "rooster", "magpie", "owl"]:
		_tube(_paint, [k + Vector3(0, -0.22, 0.28), k + Vector3(0, -0.45, 0.60), k + Vector3(0, -0.72, 0.66)], [0.14, 0.07, 0.008], Color(0.55, 0.42, 0.20), 7)
	if _pick("eyes") == 2:
		_ball(_paint, k + Vector3(0, 0.15, 0.27), Vector3(0.065, 0.085, 0.045), Color(0.07, 0.04, 0.03))
		_ball(_glow, k + Vector3(0, 0.15, 0.31), Vector3(0.022, 0.034, 0.012), Color(1.0, 0.30, 0.08))
	match _pick("mark"):
		1:   # an old sword
			_tube(_metal, [k + Vector3(0.10, 0.16, 0.20), k + Vector3(0.34, 0.66, 0.30)], [0.035, 0.035], Color(0.45, 0.46, 0.48), 4)
			_box(_metal, k + Vector3(0.25, 0.64, 0.27), Vector3(0.20, 0.05, 0.06), BRONZE)
			_tube(_paint, [k + Vector3(0.35, 0.68, 0.30), k + Vector3(0.43, 0.86, 0.34)], [0.03, 0.03], LACQUER_DARK, 6)
		2:   # painted prayers
			for i in 5:
				_box(_paint, k + Vector3(-0.19 + i * 0.09, 0.17 - absf(i - 2) * 0.02, 0.235 - absf(i - 2) * 0.03), Vector3(0.035, 0.11, 0.06), Color(0.66, 0.08, 0.05))
		3:   # gold wire
			for i in 3:
				_torus(_metal, k + Vector3(0, 0.12 + i * 0.05, 0), 0.385 - i * 0.035, 0.011, GOLD, Vector3(0, 1, -0.25).normalized())
	if _variant == 2:   # set to sleep by the god: a seal on its brow
		_box(_paint, k + Vector3(-0.085, -0.10, 0.325), Vector3(0.17, 0.30, 0.012), Color(0.93, 0.80, 0.34))
		_box(_paint, k + Vector3(-0.012, -0.06, 0.34), Vector3(0.024, 0.22, 0.004), _silk)
		_box(_paint, k + Vector3(-0.055, 0.09, 0.34), Vector3(0.11, 0.024, 0.004), _silk)
	_part_end(part, k, [Vector3(1, 1, 1), Vector3(0.74, 1.20, 1.0), Vector3(1.30, 0.90, 1.0), Vector3(0.95, 1.22, 1.0)][_pick("skull")] * Vector3(_vary("skull_w", 0.85, 1.15), _vary("skull_h", 0.88, 1.12), 1.0))
	for i in 7:
		_rock(C + Vector3(rng.randf_range(-0.85, 0.85), 0.43, rng.randf_range(0.18, 0.36)), Vector3(0.09, 0.045, 0.06), bone.darkened(0.3), rng)
	_halo(k + Vector3(0, 0, -0.35), 2.2, Color(1.0, 0.35, 0.12), 0.35)
	_light(C + Vector3(0, 0.9, 0.95), Color(1.0, 0.52, 0.30), 0.9, 3.5)


## What the skull wears, one side at a time: horns, antlers, long ears or tusks by the god's beast.
func _beast_crown(k: Vector3, s: float, beast: String, bone: Color) -> void:
	var horn := Color(0.45, 0.36, 0.24)
	match beast:
		"deer":
			_tube(_paint, [k + Vector3(s * 0.20, 0.20, 0), k + Vector3(s * 0.55, 0.55, -0.05), k + Vector3(s * 0.62, 1.0, 0)], [0.07, 0.05, 0.008], horn, 7)
			for t in [[0.46, 0.50, 0.22, 0.90], [0.58, 0.72, 0.98, 0.90]]:
				_tube(_paint, [k + Vector3(s * t[0], t[1], -0.04), k + Vector3(s * t[2], t[3], 0.02)], [0.04, 0.006], horn, 6)
		"rabbit", "fox", "bat", "horse":
			var high := 0.95 if beast == "rabbit" else 0.62
			_tube(_paint, [k + Vector3(s * 0.20, 0.20, -0.02), k + Vector3(s * 0.34, 0.20 + high * 0.6, -0.06), k + Vector3(s * 0.38, 0.20 + high, -0.04)], [0.09, 0.08, 0.006], bone.darkened(0.12), 8)
		"tiger", "boar", "monkey":
			_spike(_paint, k + Vector3(s * 0.24, -0.30, 0.22), k + Vector3(s * 0.40, 0.02 if beast == "boar" else -0.72, 0.36), 0.07, bone.lightened(0.12))
			_ball(_paint, k + Vector3(s * 0.30, 0.22, -0.04), Vector3(0.12, 0.12, 0.08), bone.darkened(0.1))
		"heron", "crane", "crow", "rooster", "magpie", "owl":
			for i in 3:
				_tube(_paint, [k + Vector3(s * 0.08 * i, 0.24, -0.05), k + Vector3(s * (0.18 + 0.22 * i), 0.78 - i * 0.10, -0.12)], [0.045, 0.004], bone.darkened(0.1), 6)
		"snake", "carp", "toad", "tortoise", "dragonfly":
			for i in 4:
				_spike(_paint, k + Vector3(s * (0.10 + i * 0.09), 0.26 - i * i * 0.022, -0.02), k + Vector3(s * (0.14 + i * 0.16), 0.60 - i * 0.07, -0.08), 0.055, horn)
		_:  # ox and anything else: great curving horns
			_tube(_paint, [k + Vector3(s * 0.28, 0.12, -0.02), k + Vector3(s * 0.62, 0.30, -0.10), k + Vector3(s * 0.78, 0.66, -0.04), k + Vector3(s * 0.64, 0.94, 0.08)],
				[0.10, 0.08, 0.05, 0.008], horn, 8)


## The Spring That Never Freezes: the basin, how it is fed, the water and the rock behind.
func _build_spring() -> void:
	var rng := _rng(int(design.get("seed", 41)))
	var spout := _pick("spout")
	_box(_paint, Vector3(-0.12, -SPRING_LIFT, 0.04), Vector3(2.24, SPRING_LIFT, 0.92), STONE_DARK.darkened(0.1))
	var part := _part_begin()
	_spring_crag(_pick("crag"), rng)
	_part_end(part, Vector3(C.x, 0, 0), Vector3(_vary("crag_w", 0.85, 1.15), _vary("crag_h", 0.8, 1.3), 1.0))
	var water: Color = [Color(0.30, 0.78, 0.82), Color(0.24, 0.72, 0.42), Color(0.82, 0.88, 0.86), Color(0.90, 0.60, 0.18)][_pick("water")]
	var fall := water.lightened(0.35)
	match _pick("basin"):
		1:   # square trough
			for z in [-0.30, 0.46]:
				_box(_paint, C + Vector3(-0.88, 0, z), Vector3(1.76, 0.72, 0.14), STONE)
			for s in [-1.0, 1.0]:
				_box(_paint, C + Vector3(s * 0.81 - 0.07, 0, -0.16), Vector3(0.14, 0.72, 0.62), STONE)
				_box(_metal, C + Vector3(s * 0.45 - 0.14, 0.30, 0.601), Vector3(0.28, 0.24, 0.012), BRONZE)
			_box(_glow, C + Vector3(-0.74, 0.62, -0.16), Vector3(1.48, 0.04, 0.62), water.darkened(0.35))
		2:   # lotus basin
			_lathe(_paint, C + Vector3(0, 0, 0.10), [[0.46, 0.0], [0.80, 0.56], [0.74, 0.60], [0.0, 0.56]], STONE, 18, 0.5)
			_lotus(C + Vector3(0, 0.30, 0.10), 0.86, 0.34, STONE, STONE.lightened(0.2))
			_lathe(_glow, C + Vector3(0, 0.66, 0.10), [[0.74, 0.0], [0.0, 0.006]], water.darkened(0.35), 18, 0.5)
		3:   # two tiers
			_lathe(_paint, C + Vector3(0, 0, 0.16), [[0.92, 0.0], [0.96, 0.36], [0.84, 0.38], [0.80, 0.26], [0.0, 0.26]], STONE, 18, 0.44)
			_lathe(_glow, C + Vector3(0, 0.34, 0.16), [[0.82, 0.0], [0.0, 0.006]], water.darkened(0.45), 18, 0.44)
			_lathe(_paint, C + Vector3(0, 0.30, -0.02), [[0.30, 0.0], [0.58, 0.34], [0.52, 0.38], [0.46, 0.28], [0.0, 0.28]], STONE.lightened(0.08), 16, 0.6)
			_lathe(_glow, C + Vector3(0, 0.66, -0.02), [[0.50, 0.0], [0.0, 0.006]], water.darkened(0.35), 16, 0.6)
			for x in [-0.24, 0.24]:
				_tube(_glow, [C + Vector3(x, 0.66, 0.32), C + Vector3(x * 1.2, 0.58, 0.42), C + Vector3(x * 1.25, 0.35, 0.44)], [0.022, 0.026, 0.035], fall, 7)
		_:
			_lathe(_paint, C + Vector3(0, 0, 0.10), [[0.84, 0.0], [0.90, 0.62], [0.94, 0.70], [0.78, 0.72], [0.74, 0.56], [0.0, 0.56]], STONE, 18, 0.45)
			_lathe(_glow, C + Vector3(0, 0.66, 0.10), [[0.76, 0.0], [0.0, 0.006]], water.darkened(0.35), 18, 0.45)
	var mouth := C + Vector3(0, 1.30, -0.04)
	var land := 0.62
	match spout:
		0:
			_tube(_metal, [mouth + Vector3(0, 0, -0.16), mouth + Vector3(0, 0, 0.08)], [0.09, 0.07], BRONZE, 8)
		1:   # dragon's mouth
			_ball(_paint, mouth, Vector3(0.20, 0.15, 0.17), STONE.lightened(0.15))
			_ball(_paint, mouth + Vector3(0, -0.11, 0.08), Vector3(0.13, 0.05, 0.12), STONE)
			for s in [-1.0, 1.0]:
				_ball(_glow, mouth + Vector3(s * 0.09, 0.07, 0.14), Vector3.ONE * 0.03, _silk.lightened(0.3), 6, 4)
				_spike(_paint, mouth + Vector3(s * 0.10, 0.10, 0), mouth + Vector3(s * 0.28, 0.34, -0.06), 0.045, STONE_DARK)
		2:   # bamboo pipe from the side
			mouth = C + Vector3(-0.06, 1.24, 0.14)
			_tube(_paint, [C + Vector3(-1.05, 1.52, -0.16), mouth], [0.065, 0.06], Color(0.55, 0.66, 0.26), 8)
			for u in [0.3, 0.65]:
				_torus(_paint, (C + Vector3(-1.05, 1.52, -0.16)).lerp(mouth, u), 0.066, 0.012, Color(0.34, 0.44, 0.16), (mouth - C - Vector3(-1.05, 1.52, -0.16)).normalized())
			_tube(_paint, [C + Vector3(-0.90, 0.0, -0.12), C + Vector3(-0.90, 1.46, -0.14)], [0.04, 0.035], WOOD, 6)
	if spout == 3:
		for s in [-1.0, 1.0]:
			_tube(_glow, [C + Vector3(s * 0.42, 1.36, -0.02), C + Vector3(s * 0.40, 1.16, 0.14), C + Vector3(s * 0.36, land, 0.22)], [0.03, 0.04, 0.06], fall, 8)
			_ripple(C + Vector3(s * 0.36, 0.675, 0.22), 0.28, Color(0.90, 1.0, 1.0), 0.25 + s * 0.25)
	elif spout == 4:   # welling up
		_tube(_glow, [C + Vector3(0, 0.66, 0.08), C + Vector3(0, 1.02, 0.08)], [0.10, 0.03], fall, 10)
		_ball(_glow, C + Vector3(0, 1.04, 0.08), Vector3(0.09, 0.06, 0.09), fall)
		for i in 6:
			var a := TAU * i / 6.0
			var d := Vector3(cos(a), 0, sin(a) * 0.6)
			_tube(_glow, [C + Vector3(0, 1.04, 0.08), C + Vector3(0, 1.06, 0.08) + d * 0.18, C + Vector3(0, 0.68, 0.08) + d * 0.34], [0.022, 0.016, 0.008], fall, 5)
	else:
		_tube(_glow, [mouth + Vector3(0, -0.01, 0.10), mouth + Vector3(0, -0.14, 0.26), mouth + Vector3(0, land - mouth.y, 0.32)], [0.04, 0.045, 0.065], fall, 8)
	for i in 3:
		_ripple(C + Vector3(0, 0.675, 0.18), 0.46, water.lightened(0.6), i / 3.0)
	if _variant == 0:   # the staff that struck it, displayed and a little embarrassed
		_tube(_paint, [C + Vector3(-0.98, 0.0, 0.42), C + Vector3(-0.80, 1.75, 0.0)], [0.035, 0.03], WOOD, 7)
		_ball(_metal, C + Vector3(-0.80, 1.79, 0.0), Vector3.ONE * 0.07, GOLD)
	elif _variant == 1:   # three summers of the cook digging for the source
		for i in 3:
			var at := C + Vector3(-1.05 + i * 0.12, 0.0, -0.1 + i * 0.3)
			_rock(at + Vector3(0, 0.07, 0), Vector3(0.20, 0.12, 0.15), Color(0.32, 0.22, 0.12), rng)
		_tube(_paint, [C + Vector3(-1.0, 0.1, 0.25), C + Vector3(-0.82, 1.15, 0.0)], [0.025, 0.025], WOOD, 6)
		_box(_metal, C + Vector3(-1.08, 0.04, 0.17), Vector3(0.18, 0.22, 0.03), STONE_DARK)
	else:   # it came the night they prayed for rain, and the rain has not wholly stopped
		for i in 5:
			_ball(_paint, C + Vector3(-0.45 + i * 0.22, 2.30 + 0.08 * (i % 2), 0.0), Vector3(0.22, 0.13, 0.14), Color(0.55, 0.58, 0.64))
		for i in 12:
			_box(_glow, C + Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(1.5, 2.05), rng.randf_range(0.0, 0.2)), Vector3(0.01, 0.12, 0.01), Color(0.70, 0.88, 1.0))
	for i in 7:   # steam
		var p := C + Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(0.95, 1.5), rng.randf_range(0.05, 0.35))
		var m := Node3D.new()
		m.position = p
		add_child(m)
		_halo(Vector3.ZERO, rng.randf_range(0.35, 0.6), Color(0.75, 0.90, 0.92), 0.16, m)
		_float(m, 0.18, rng.randf_range(0.5, 0.9), 0.0, rng.randf() * TAU)
	_light(C + Vector3(0, 1.3, 0.85), water.lightened(0.3), 0.9, 3.5)


func _spring_crag(style: int, rng: RandomNumberGenerator) -> void:
	match style:
		1:   # a tall cliff
			for i in 4:
				_rock(C + Vector3([-0.55, 0.50, -0.05, 0.10][i], [0.70, 0.60, 1.15, 1.85][i], -0.30), Vector3([0.44, 0.46, 0.56, 0.34][i], [0.90, 0.78, 0.62, 0.48][i], 0.20), ROCK if i % 2 == 0 else STONE_DARK, rng)
		2:   # a low garden of boulders
			for i in 7:
				_rock(C + Vector3(-0.92 + i * 0.31, 0.35 + 0.30 * (i % 2), -0.26), Vector3(0.24, 0.34 + 0.16 * (i % 2), 0.20), STONE_DARK.lightened(0.08 * (i % 3)), rng)
			_rock(C + Vector3(0, 1.05, -0.30), Vector3(0.34, 0.34, 0.18), ROCK, rng)
		_:
			_rock(C + Vector3(0, 0.55, -0.22), Vector3(0.66, 0.72, 0.24), STONE_DARK, rng)
			_rock(C + Vector3(-0.62, 0.45, -0.22), Vector3(0.36, 0.52, 0.22), ROCK, rng)
			_rock(C + Vector3(0.64, 0.42, -0.22), Vector3(0.34, 0.60, 0.22), ROCK, rng)
			_rock(C + Vector3(0.05, 1.24, -0.28), Vector3(0.36, 0.34, 0.18), STONE_DARK.lightened(0.08), rng)
	for i in 14:
		_ball(_paint, C + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.7, 1.1 if style == 2 else 1.35), rng.randf_range(-0.12, -0.02)), Vector3(0.13, 0.07, 0.07), Color(0.20, 0.36, 0.16).lightened(rng.randf() * 0.15), 7, 4)


## The Bronze Mirror: its outline, stand, frame and the state of its face.
func _build_mirror() -> void:
	_dais(LACQUER_DARK, GOLD_DARK, 0.50)
	var c := C + Vector3(0, 1.62, 0)
	var frame: Color = [BRONZE, GOLD, Color(0.13, 0.13, 0.15), Color(0.20, 0.55, 0.40)][_pick("metal")]
	var trim := GOLD_DARK if _pick("metal") != 1 else BRONZE
	_mirror_stand(_pick("stand"))
	var shape := _pick("shape")
	var sides: int = [28, int(_vary("sides", 5.0, 10.99)), 28, 28][shape]
	var tall := (1.24 if shape == 3 else 1.0) * _vary("mirror_h", 0.9, 1.1)
	var wide := (0.80 if shape == 3 else 1.0) * _vary("mirror_w", 0.88, 1.08)
	var part := _part_begin()
	_lathe(_metal, c - Vector3(0, 0, 0.03), [[0.0, -0.04], [0.70, -0.03], [0.72, 0.03], [0.62, 0.06], [0.58, 0.03]], frame, sides, 1.0, Vector3.BACK)
	_lathe(_glow, c, [[0.58, 0.0], [0.30, 0.018], [0.0, 0.024]], Color(0.52, 0.68, 0.70), sides, 1.0, Vector3.BACK)
	if shape == 2:
		for i in 12:
			var a := TAU * i / 12.0
			_ball(_metal, c + Vector3(cos(a) * 0.70, sin(a) * 0.70, -0.02), Vector3(0.15, 0.15, 0.05), frame)
	for s in [[-0.20, 0.16, 0.42], [-0.02, 0.02, 0.26]]:   # the gleam across it
		_tube(_glow, [c + Vector3(s[0] - s[2] * 0.3, s[1] - s[2] * 0.3, 0.035), c + Vector3(s[0] + s[2] * 0.3, s[1] + s[2] * 0.3, 0.035)], [0.012, 0.012], Color(0.95, 1.0, 1.0), 5)
	if shape != 1:
		_torus(_metal, c + Vector3(0, 0, 0.03), 0.66, 0.030, trim, Vector3.BACK)
	for i in 8:   # the eight trigram bosses round the rim
		var a := TAU * i / 8.0 + PI / 8.0
		_ball(_metal, c + Vector3(cos(a) * 0.65, sin(a) * 0.65, 0.06), Vector3(0.055, 0.055, 0.035), GOLD)
	match _pick("face"):
		1:
			var crack := [c + Vector3(-0.45, 0.30, 0.04), c + Vector3(-0.14, 0.10, 0.045), c + Vector3(-0.04, -0.14, 0.045), c + Vector3(0.22, -0.20, 0.045), c + Vector3(0.40, -0.40, 0.04)]
			_tube(_paint, crack, [0.004, 0.018, 0.016, 0.012, 0.004], Color(0.05, 0.07, 0.08), 5)
			_tube(_paint, [crack[2], c + Vector3(-0.30, -0.36, 0.045)], [0.012, 0.003], Color(0.05, 0.07, 0.08), 4)
	_part_end(part, c, Vector3(wide, tall, 1.0))
	if _pick("face") == 2:
		for i in 3:
			var st := _begin()
			_torus(st, Vector3.ZERO, 0.50, 0.012, Color.WHITE, Vector3.BACK)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(0.25, 0.55, 0.75)
			var n := _commit(self, st, m)
			n.position = c + Vector3(0, 0, 0.045)
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_rings.append({"node": n, "phase": i / 3.0})
	if _variant == 0:   # the bride's red silk, still draped where she left it
		_tube(_paint, [c + Vector3(-0.62 * wide, 0.20, 0.09), c + Vector3(-0.40 * wide, 0.62 * tall, 0.11), c + Vector3(0, 0.72 * tall, 0.11), c + Vector3(0.42 * wide, 0.60 * tall, 0.11), c + Vector3(0.66 * wide, 0.0, 0.11), c + Vector3(0.62 * wide, -0.55, 0.13)],
			[0.05, 0.09, 0.11, 0.09, 0.07, 0.025], SILK_RED, 8)
		_ball(_metal, c + Vector3(0, 0.74 * tall, 0.19), Vector3(0.07, 0.07, 0.05), GOLD)
	elif _variant == 1:   # dug up: green with age, the spade's heap still beside it
		var rng := _rng(int(design.get("seed", 0)))
		for i in 14:
			var a := rng.randf() * TAU
			_ball(_paint, c + Vector3(cos(a) * 0.66 * wide, sin(a) * 0.66 * tall, 0.07), Vector3(0.07, 0.05, 0.02), VERDIGRIS, 6, 4)
		for i in 5:
			_rock(C + Vector3(-0.66 + i * 0.09, 0.58, 0.28), Vector3(0.15, 0.10, 0.10), Color(0.30, 0.21, 0.12), rng)
	else:   # made to reflect the heavens: the seven stars over it
		var dipper := [Vector2(-0.95, 0.60), Vector2(-0.70, 0.80), Vector2(-0.40, 0.86), Vector2(-0.08, 0.90), Vector2(0.22, 1.04), Vector2(0.62, 0.98), Vector2(0.70, 0.72)]
		for i in dipper.size():
			var at := c + Vector3(dipper[i].x, dipper[i].y * tall, 0.05)
			_ball(_glow, at, Vector3.ONE * 0.045, Color(1.0, 0.95, 0.70), 8, 5)
			if i > 0:
				_tube(_glow, [c + Vector3(dipper[i - 1].x, dipper[i - 1].y * tall, 0.05), at], [0.006, 0.006], Color(0.60, 0.65, 0.90), 4)
	_halo(c + Vector3(0, 0, -0.10), 2.3, Color(0.75, 0.90, 1.0), 0.45)
	_light(c + Vector3(0, 0.2, 0.9), Color(0.85, 0.94, 1.0), 1.0, 4.0)


func _mirror_stand(style: int) -> void:
	match style:
		1:   # two red posts
			for s in [-1.0, 1.0]:
				_tube(_paint, [C + Vector3(s * 0.82, 0.50, 0), C + Vector3(s * 0.82, 2.45, 0)], [0.07, 0.06], LACQUER, 8)
				_tube(_paint, [C + Vector3(s * 0.80, 1.90, 0), C + Vector3(s * 0.34, 2.14, -0.06)], [0.014, 0.014], _silk, 5)
			_box(_paint, C + Vector3(-0.96, 2.40, -0.07), Vector3(1.92, 0.12, 0.14), LACQUER_DARK)
		2:   # stone tortoise
			_ball(_paint, C + Vector3(0, 0.66, 0), Vector3(0.62, 0.26, 0.38), STONE)
			_ball(_paint, C + Vector3(0, 0.64, 0.40), Vector3(0.15, 0.13, 0.16), STONE.lightened(0.1))
			for s in [-1.0, 1.0]:
				_ball(_paint, C + Vector3(s * 0.06, 0.70, 0.54), Vector3.ONE * 0.025, Color(0.08, 0.05, 0.03), 6, 4)
				_ball(_paint, C + Vector3(s * 0.55, 0.56, 0.24), Vector3(0.16, 0.10, 0.14), STONE_DARK)
			_box(_paint, C + Vector3(-0.20, 0.86, -0.10), Vector3(0.40, 0.16, 0.14), STONE_DARK)
		3:   # two dragons
			for s in [-1.0, 1.0]:
				var head := C + Vector3(s * 0.74, 1.45, 0.06)
				_tube(_paint, [C + Vector3(s * 0.30, 0.56, 0.20), C + Vector3(s * 0.88, 0.62, 0.05), C + Vector3(s * 0.70, 0.95, -0.02), C + Vector3(s * 0.94, 1.22, 0), head], [0.04, 0.12, 0.11, 0.10, 0.09], Color(0.18, 0.48, 0.34), 8)
				_ball(_paint, head, Vector3(0.14, 0.11, 0.12), Color(0.22, 0.55, 0.40))
				_ball(_glow, head + Vector3(-s * 0.04, 0.05, 0.11), Vector3.ONE * 0.025, _silk.lightened(0.3), 6, 4)
				_spike(_metal, head + Vector3(s * 0.03, 0.08, 0), head + Vector3(s * 0.22, 0.34, 0), 0.035, GOLD)
		_:
			for s in [-1.0, 1.0]:
				_tube(_paint, [C + Vector3(s * 0.62, 0.50, 0.08), C + Vector3(s * 0.34, 0.72, 0), C + Vector3(s * 0.72, 1.20, 0), C + Vector3(s * 0.74, 1.68, 0)], [0.09, 0.08, 0.065, 0.045], WOOD, 8)
				_ball(_metal, C + Vector3(s * 0.74, 1.72, 0), Vector3(0.08, 0.08, 0.08), GOLD)
				_tube(_paint, [C + Vector3(s * 0.74, 1.66, 0.05), C + Vector3(s * 0.77, 1.36, 0.08), C + Vector3(s * 0.77, 1.10, 0.08)], [0.01, 0.02, 0.055], _silk, 6)
			_box(_paint, C + Vector3(-0.42, 0.66, -0.07), Vector3(0.84, 0.13, 0.14), WOOD)


# ---------------------------------------------------------------- pieces

## This temple's choice for one trait of the centrepiece (focus_design.gd SHAPES); 0 if none.
func _pick(key: String) -> int:
	return int(design.get("shape", {}).get(key, 0))


## Everything built between _part_begin and _part_end can be stretched or leant about one point.
func _part_begin() -> Array:
	var was := [_paint, _metal, _glow]
	_paint = _begin()
	_metal = _begin()
	_glow = _begin()
	# A carved or stone figure paints into the same surface as _metal; keep it that way.
	if was[1] == was[0]:
		_metal = _paint
	return was


func _part_end(was: Array, pivot: Vector3, stretch := Vector3.ONE, lean := 0.0) -> void:
	var node := Node3D.new()
	var basis := Basis(Vector3.BACK, lean) * Basis.from_scale(stretch)
	node.transform = Transform3D(basis, pivot - basis * pivot)
	add_child(node)
	_commit(node, _paint, _material(0.0, 0.85))
	if _metal != _paint:
		_commit(node, _metal, _material(0.45, 0.42))
	_commit(node, _glow, _glow_material())
	_paint = was[0]
	_metal = was[1]
	_glow = was[2]


## A number of this temple's own between lo and hi: the same every visit, different for every part.
func _vary(part: String, lo: float, hi: float) -> float:
	return lerpf(lo, hi, _rng(int(design.get("seed", 0)) * 31 + part.hash()).randf())


## Shrink the finished model about its footing until it is inside the room, however the parts added up.
func _fit(model: Node3D) -> void:
	var box := _bounds(model, Transform3D.IDENTITY)
	if box.size == Vector3.ZERO:
		return
	var half := maxf(C.x - box.position.x, box.end.x - C.x)
	var k := minf(1.0, minf(ROOM_HALF_WIDTH / half, (ROOM_HEIGHT - model.position.y) / box.end.y))
	var foot := Vector3(C.x, 0, C.z)
	model.scale = Vector3.ONE * k
	model.position += foot - foot * k


## The box round every built mesh (not the soft halo cards) under node.
static func _bounds(node: Node, at: Transform3D) -> AABB:
	var box := AABB()
	for n in node.get_children():
		if not n is Node3D:
			continue
		var t: Transform3D = at * (n as Node3D).transform
		var found := AABB()
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
			found = t * (n.mesh as ArrayMesh).get_aabb()
		var below := _bounds(n, t)
		for b in [found, below]:
			if b.size != Vector3.ZERO:
				box = b if box.size == Vector3.ZERO else box.merge(b)
	return box


## The platform most of them stand on: h is its top, whatever shape the temple's masons gave it.
func _dais(body: Color, trim: Color, h: float) -> void:
	var kit: Dictionary = design.get("kit", {})
	var sides: int = kit.get("sides", 0)
	var tiers: int = kit.get("tiers", 2)
	var taper: float = kit.get("taper", 0.08)
	var step := h / tiers
	for i in tiers:
		var in_by := taper * (float(i) / maxi(1, tiers - 1)) if tiers > 1 else 0.0
		var col := body.darkened(0.15) if i % 2 == 0 else body
		var lip := Vector2(1.0 - in_by, 0.46 - in_by * 0.45)   # half width, half depth
		var y := i * step
		if sides == 0:
			_box(_paint, Vector3(C.x - lip.x, y, C.z - lip.y), Vector3(lip.x * 2.0, step - 0.035, lip.y * 2.0), col)
			_box(_metal, Vector3(C.x - lip.x - 0.01, y + step - 0.035, C.z - lip.y - 0.01), Vector3(lip.x * 2.0 + 0.02, 0.035, lip.y * 2.0 + 0.02), trim)
		else:
			var at := Vector3(C.x, y, C.z)
			_lathe(_paint, at, [[lip.x * 1.04, 0.0], [lip.x, step - 0.035]], col, sides, lip.y / lip.x)
			_lathe(_metal, at + Vector3(0, step - 0.035, 0), [[lip.x * 1.02, 0.0], [lip.x * 1.02, 0.035], [0.0, 0.035]], trim, sides, lip.y / lip.x)
	for s in [-1.0, 1.0]:   # what finishes its front corners
		var p := Vector3(C.x + s * (0.93 - taper), h, C.z + 0.27)
		match int(kit.get("finial", 0)):
			1:
				_ball(_metal, p + Vector3(0, 0.08, 0), Vector3.ONE * 0.08, trim.lightened(0.1))
			2:
				_lathe(_paint, p, [[0.07, 0.0], [0.05, 0.22], [0.09, 0.26], [0.0, 0.38]], body.lightened(0.15), 6)
			3:
				_lotus(p, 0.11, 0.09, _silk, _silk.lightened(0.35))


## A screen on the wall behind, generated from the kit's numbers. It sits at the back of the room,
## behind every centrepiece.
func _build_backdrop() -> void:
	var kit: Dictionary = design.get("kit", {})
	var style: int = kit.get("backdrop", 0)
	if style == 0:
		return
	var n: int = kit.get("count", 7)
	var r: float = kit.get("spread", 1.0)
	var at := Vector3(C.x, 1.65 + float(kit.get("lift", 0.0)), 0.05)
	var col := GOLD_DARK.lerp(_silk, _vary("screen", 0.0, 0.6))
	match style:
		1:   # rays
			for i in n * 2:
				var a := TAU * i / (n * 2.0)
				var d := Vector3(cos(a), sin(a), 0)
				_spike(_metal, at + d * 0.55 * r, at + d * (r + (0.18 if i % 2 == 0 else 0.0)), 0.05, col)
			_torus(_metal, at, 0.55 * r, 0.03, col, Vector3.BACK)
		2:   # arches
			for k in n:
				var w := r * (1.15 - 0.55 * k / float(n))
				var pts: Array = []
				var radii: Array = []
				for i in 17:
					var a := PI * i / 16.0
					pts.append(Vector3(C.x - cos(a) * w, 1.25 + sin(a) * w * _vary("arch", 0.9, 1.4), 0.05 + 0.004 * k))
					radii.append(0.035)
				pts.push_front(Vector3(C.x - w, 0.3, 0.05))
				pts.append(Vector3(C.x + w, 0.3, 0.05))
				radii.append_array([0.035, 0.035])
				_tube(_metal, pts, radii, col.lightened(0.08 * (k % 2)), 6)
		3:   # rosette
			for i in n:
				var a := TAU * i / n + PI / 2.0
				var d := Vector3(cos(a), sin(a), 0)
				var side := Vector3(-d.y, d.x, 0) * r * sin(PI / n) * _vary("petal", 0.45, 0.85)
				var loop := [at + d * 0.35, at + d * 0.7 * r + side, at + d * 1.12 * r, at + d * 0.7 * r - side, at + d * 0.35]
				_tube(_metal, loop, [0.02, 0.03, 0.02, 0.03, 0.02], col, 5)
		4:   # banners
			var long := _vary("banner", 0.8, 1.7)
			_tube(_paint, [Vector3(C.x - 1.3, 2.7, 0.06), Vector3(C.x + 1.3, 2.7, 0.06)], [0.04, 0.04], WOOD, 7)
			for i in n:
				var x := C.x - 1.15 + 2.3 * i / float(n - 1)
				var drop := long * (1.0 - 0.3 * absf(sin(i * PI / maxf(1.0, n - 1))))
				_box(_paint, Vector3(x - 0.11, 2.68 - drop, 0.05), Vector3(0.22, drop, 0.015), _silk.darkened(0.15 * (i % 2)))
				_spike(_paint, Vector3(x, 2.68 - drop, 0.057), Vector3(x, 2.52 - drop, 0.057), 0.1, GOLD_DARK)
		5:   # lattice
			var half := 1.15 * r
			for i in n:
				var x := C.x - half + 2.0 * half * i / float(n - 1)
				_box(_paint, Vector3(x - 0.018, 0.4, 0.04), Vector3(0.036, 2.1, 0.02), LACQUER_DARK.lerp(_silk, 0.3))
			for k in 2 + n / 4:
				_box(_paint, Vector3(C.x - half - 0.04, 0.9 + k * 0.42, 0.05), Vector3(half * 2.0 + 0.08, 0.036, 0.02), col)


## A ring or two of petals round a lotus seat of radius r and height h.
func _lotus(base: Vector3, r: float, h: float, outer: Color, inner: Color) -> void:
	_lathe(_paint, base, [[r * 0.70, 0.0], [r * 0.90, h * 0.85], [r * 0.80, h], [0.0, h]], outer.darkened(0.25), 16, 0.66)
	for ring in 2:
		var n := 16
		for i in n:
			var a := TAU * (i + 0.5 * ring) / n
			var d := Vector3(cos(a), 0, sin(a) * 0.66)
			var lo := base + d * r * (0.82 - ring * 0.04) + Vector3(0, h * 0.10 * ring, 0)
			var tip := base + d * r * (1.14 - ring * 0.14) + Vector3(0, h * (0.66 + 0.34 * ring), 0)
			_tube(_paint, [lo, lo.lerp(tip, 0.55) + d * r * 0.05, tip], [r * 0.07, r * 0.13, 0.008], outer if ring == 0 else inner, 6)


func _chain(a: Vector3, b: Vector3, sag: float) -> void:
	var iron := Color(0.30, 0.28, 0.26)
	var pts: Array = []
	var radii: Array = []
	for i in 9:
		var u := i / 8.0
		pts.append(a.lerp(b, u) - Vector3(0, sin(u * PI) * sag, 0))
		radii.append(0.022)
	_tube(_metal, pts, radii, iron, 6)
	for i in pts.size() - 1:   # a knuckle of a link along each stretch
		_ball(_metal, (pts[i] + pts[i + 1]) * 0.5, Vector3(0.045, 0.045, 0.045), iron.lightened(0.1), 8, 5)


func _flame(pos: Vector3, size: float) -> void:
	var f = FlameLight.new()
	f.kind = "candle"
	f.auto_night = false     # these never go out
	f.with_prop = false
	f.position = pos - Vector3(0, 1.0 - size * 0.45, 0)   # a candle's flame sits at y 1.0 - size*0.45
	f.ready.connect(func():
		f._spec = (f._spec as Dictionary).duplicate()
		f._spec["energy"] = 0.0      # the focus has its own light; these only show the flame
		f._flame.scale = Vector3.ONE
		(f._flame.mesh as QuadMesh).size = Vector2(size, size * 1.5)
		(f._flame.mesh as QuadMesh).center_offset = Vector3(0, size * 0.75, 0)
		f._flame.position.y = 1.0 - size * 0.45
		(f._halo.mesh as QuadMesh).size = Vector2.ONE * size * 2.6
		f._halo.position.y = 1.0 - size * 0.45 + size * 0.6)
	add_child(f)


func _float(node: Node3D, amp: float, speed: float, spin: float, phase := 0.0) -> void:
	_floaters.append({"node": node, "y": node.position.y, "amp": amp, "speed": speed, "spin": spin, "phase": phase})


func _ripple(pos: Vector3, r: float, col: Color, phase: float) -> void:
	var st := _begin()
	_torus(st, Vector3.ZERO, r, 0.012, Color.WHITE)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	var n := _commit(self, st, m)
	n.position = pos
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rings.append({"node": n, "phase": phase})


func _halo(pos: Vector3, size: float, col: Color, energy: float, parent: Node3D = null) -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var m := ShaderMaterial.new()
	m.shader = HALO_SHADER
	m.set_shader_parameter("colour", col)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("flicker", 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	(parent if parent != null else self).add_child(mi)


func _light(pos: Vector3, col: Color, energy: float, reach: float) -> void:
	var o := OmniLight3D.new()
	o.position = pos
	o.light_color = col
	o.light_energy = energy
	o.omni_range = reach
	o.omni_attenuation = 1.3
	o.shadow_enabled = false
	add_child(o)
	_lights.append({"light": o, "energy": energy, "phase": pos.x * 3.0})


# ---------------------------------------------------------------- shapes

static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _commit(parent: Node3D, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if mi.mesh.get_surface_count() > 0:
		mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _material(metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.metallic = metallic
	m.roughness = roughness
	return m


static func _glow_material(strength := 1.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = Color(strength, strength, strength)
	return m


## One triangle that faces along its corners' normals, whatever order they came in.
static func _tri(st: SurfaceTool, p: Array, n: Array, col: Color) -> void:
	var order := [0, 1, 2]
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(n[0] + n[1] + n[2]) > 0.0:
		order = [0, 2, 1]
	for k in order:
		st.set_color(col)
		st.set_normal(n[k])
		st.add_vertex(p[k])


static func _quad(st: SurfaceTool, p: Array, n: Array, col: Color) -> void:
	_tri(st, [p[0], p[1], p[2]], [n[0], n[1], n[2]], col)
	_tri(st, [p[0], p[2], p[3]], [n[0], n[2], n[3]], col)


static func _box(st: SurfaceTool, o: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var c := o + h
	for axis in 3:
		for s in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var f := c + n * h[axis]
			_quad(st, [f - u - v, f + u - v, f + u + v, f - u + v], [n, n, n, n], col)


## A flat blade standing upright: sections are [point, half_width] from the tip end up; it comes
## to a point below the first one.
static func _slab(st: SurfaceTool, sections: Array, thick: float, col: Color) -> void:
	var rings: Array = []
	var first: Vector3 = sections[0][0]
	rings.append([first - Vector3(0, 0.22, 0), 0.004])
	rings.append_array(sections)
	for i in rings.size() - 1:
		var a: Vector3 = rings[i][0]
		var b: Vector3 = rings[i + 1][0]
		var wa: float = rings[i][1]
		var wb: float = rings[i + 1][1]
		var pa := [a + Vector3(-wa, 0, 0), a + Vector3(0, 0, thick), a + Vector3(wa, 0, 0), a + Vector3(0, 0, -thick)]
		var pb := [b + Vector3(-wb, 0, 0), b + Vector3(0, 0, thick), b + Vector3(wb, 0, 0), b + Vector3(0, 0, -thick)]
		for k in 4:
			var j := (k + 1) % 4
			var mid: Vector3 = (pa[k] + pa[j]) * 0.5 - a
			var n := Vector3(mid.x * 0.35, 0, mid.z * 3.0).normalized()
			_quad(st, [pa[k], pa[j], pb[j], pb[k]], [n, n, n, n], col.lightened(0.10) if k % 2 == 0 else col)


## A surface turned on a lathe round `axis`: profile is [radius, height] pairs from the bottom.
## depth squashes it front to back.
static func _lathe(st: SurfaceTool, base: Vector3, profile: Array, col: Color, sides := 12, depth := 1.0, axis := Vector3.UP) -> void:
	var u := Vector3.RIGHT
	var w := axis.cross(u).normalized()
	for i in profile.size() - 1:
		var r0: float = profile[i][0]
		var y0: float = profile[i][1]
		var r1: float = profile[i + 1][0]
		var y1: float = profile[i + 1][1]
		var slope := Vector2(y1 - y0, r0 - r1).normalized()
		for k in sides:
			var p: Array = []
			var n: Array = []
			for c in [[k, r0, y0], [k + 1, r0, y0], [k + 1, r1, y1], [k, r1, y1]]:
				var a := TAU * float(c[0]) / sides
				p.append(base + (u * cos(a) + w * sin(a) * depth) * float(c[1]) + axis * float(c[2]))
				n.append(((u * cos(a) + w * sin(a) / depth) * slope.x + axis * slope.y).normalized())
			_quad(st, p, n, col)


static func _ball(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, sides := 12, rows := 8) -> void:
	for i in rows:
		for k in sides:
			var p: Array = []
			var n: Array = []
			for q in [[k, i], [k + 1, i], [k + 1, i + 1], [k, i + 1]]:
				var a := TAU * float(q[0]) / sides
				var b := -PI * 0.5 + PI * float(q[1]) / rows
				var d := Vector3(cos(b) * cos(a), sin(b), cos(b) * sin(a))
				p.append(c + d * r)
				n.append((d / r).normalized())
			_quad(st, p, n, col)


## A lumpy, flat-faced rock filling roughly the ellipsoid r.
func _rock(c: Vector3, r: Vector3, col: Color, rng: RandomNumberGenerator, st: SurfaceTool = null) -> void:
	if st == null:
		st = _paint
	var sides := 8
	var rows := 5
	var grid: Array = []
	for i in rows + 1:
		var row: Array = []
		var b := -PI * 0.5 + PI * float(i) / rows
		for k in sides:
			var a := TAU * (k + 0.5 * (i % 2)) / sides
			var j := 1.0 if i == 0 or i == rows else rng.randf_range(0.72, 1.18)
			row.append(c + Vector3(cos(b) * cos(a), sin(b), cos(b) * sin(a)) * r * j)
		grid.append(row)
	for i in rows:
		for k in sides:
			var k1 := (k + 1) % sides
			for tri in [[grid[i][k], grid[i][k1], grid[i + 1][k]], [grid[i][k1], grid[i + 1][k1], grid[i + 1][k]]]:
				var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
				if n.length_squared() < 1e-10:
					continue
				n = n.normalized()
				if n.dot((tri[0] + tri[1] + tri[2]) / 3.0 - c) < 0.0:
					n = -n
				_tri(st, tri, [n, n, n], col.darkened(rng.randf() * 0.14))


## A round tube through points, with a radius at each.
static func _tube(st: SurfaceTool, pts: Array, radii: Array, col: Color, sides := 8) -> void:
	var rings: Array = []
	var prev_u := Vector3.ZERO
	for i in pts.size():
		var dir: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var u := prev_u - dir * prev_u.dot(dir)
		if u.length_squared() < 1e-6:
			u = (Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP).cross(dir)
		u = u.normalized()
		prev_u = u
		var w := dir.cross(u)
		var ring: Array = []
		for k in sides:
			var a := TAU * float(k) / sides
			var n := u * cos(a) + w * sin(a)
			ring.append([pts[i] + n * float(radii[i]), n])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in sides:
			var j := (k + 1) % sides
			var q := [rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]]
			_quad(st, q.map(func(e): return e[0]), q.map(func(e): return e[1]), col)
	for end in [0, pts.size() - 1]:
		var out: Vector3 = (pts[end] - pts[1 if end == 0 else end - 1]).normalized()
		for k in sides:
			_tri(st, [pts[end], rings[end][k][0], rings[end][(k + 1) % sides][0]], [out, out, out], col)


static func _spike(st: SurfaceTool, base: Vector3, tip: Vector3, r: float, col: Color) -> void:
	_tube(st, [base, tip], [r, 0.002], col, 6)


static func _torus(st: SurfaceTool, c: Vector3, r: float, thick: float, col: Color, axis := Vector3.UP) -> void:
	var u := Vector3.RIGHT
	var w := axis.cross(u).normalized()
	var seg := 28 if r > 0.2 else 10
	for i in seg:
		for k in 6:
			var p: Array = []
			var n: Array = []
			for q in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]:
				var a := TAU * float(q[0]) / seg
				var b := TAU * float(q[1]) / 6.0
				var out := u * cos(a) + w * sin(a)
				var nn := out * cos(b) + axis * sin(b)
				p.append(c + out * r + nn * thick)
				n.append(nn)
			_quad(st, p, n, col)
