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
	# The model so far is the Focus proper; what surrounds it stays level when it leans.
	var model := Node3D.new()
	model.name = "Model"
	for n in get_children():
		remove_child(n)
		model.add_child(n)
	add_child(model)
	_commit(model, _paint, _material(0.0, 0.85))
	_commit(model, _metal, _material(0.45, 0.42))
	_commit(model, _glow, _glow_material())
	_paint = _begin()
	_metal = _begin()
	_glow = _begin()
	FocusDetails.add(self)
	if askew:
		model.position = Vector3(1.0, 0, 0.5) - Basis(Vector3.BACK, 0.07) * Vector3(1.0, 0, 0.5)
		model.rotation.z = 0.07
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

## A seated gilded Buddha on a lotus throne, a flaming halo behind.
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
	_lotus(C + Vector3(0, 0.55, 0), 0.72, 0.30, Color(0.80, 0.42, 0.48), Color(0.93, 0.66, 0.66))
	var y := 0.85
	_ball(_metal, C + Vector3(0, y + 0.15, 0.03), Vector3(0.62, 0.17, 0.40), gold.darkened(0.3))          # crossed legs
	for s in [-1.0, 1.0]:
		_ball(_metal, C + Vector3(s * 0.38, y + 0.14, 0.18), Vector3(0.26, 0.13, 0.22), gold)      # knees
	_lathe(_metal, C + Vector3(0, y + 0.2, -0.04), [[0.30, 0.0], [0.24, 0.22], [0.31, 0.50], [0.33, 0.66], [0.20, 0.76], [0.09, 0.80]], gold, 14, 0.72)
	for s in [-1.0, 1.0]:
		_tube(_metal, [C + Vector3(s * 0.30, y + 0.82, -0.02), C + Vector3(s * 0.42, y + 0.50, 0.04), C + Vector3(s * 0.34, y + 0.32, 0.20), C + Vector3(s * 0.07, y + 0.30, 0.32)],
			[0.11, 0.09, 0.075, 0.055], gold, 8)
	_ball(_metal, C + Vector3(0, y + 0.30, 0.33), Vector3(0.13, 0.055, 0.09), gold.lightened(0.15))   # hands in the lap
	_tube(_paint, [C + Vector3(-0.27, y + 0.84, 0.08), C + Vector3(-0.02, y + 0.56, 0.25), C + Vector3(0.24, y + 0.36, 0.19)], [0.04, 0.05, 0.035], _silk, 6)   # the sash
	var h := C + Vector3(0, y + 1.19, -0.02)
	_tube(_metal, [h - Vector3(0, 0.24, 0.01), h - Vector3(0, 0.12, 0)], [0.09, 0.085], gold.darkened(0.3), 8)
	_ball(_metal, h, Vector3(0.20, 0.23, 0.20), gold.lightened(0.08))
	_ball(_paint, h + Vector3(0, 0.12, -0.03), Vector3(0.195, 0.15, 0.19), Color(0.10, 0.12, 0.24))   # hair
	_ball(_paint, h + Vector3(0, 0.27, -0.03), Vector3(0.09, 0.08, 0.09), Color(0.10, 0.12, 0.24))
	_ball(_glow, h + Vector3(0, 0.07, 0.197), Vector3(0.022, 0.022, 0.012), Color(1.0, 0.85, 0.5))
	for s in [-1.0, 1.0]:
		_ball(_metal, h + Vector3(s * 0.205, -0.05, -0.02), Vector3(0.035, 0.11, 0.05), gold)      # long ears
		_box(_paint, h + Vector3(s * 0.075 - 0.035, 0.0, 0.19), Vector3(0.07, 0.014, 0.012), Color(0.30, 0.18, 0.08))  # lowered eyes
	if _variant == 1:   # the eyes left unpainted
		for s in [-1.0, 1.0]:
			_ball(_paint, h + Vector3(s * 0.075, 0.0, 0.20), Vector3(0.03, 0.022, 0.012), IVORY)
	_box(_paint, h + Vector3(-0.045, -0.10, 0.188), Vector3(0.09, 0.02, 0.012), Color(0.60, 0.20, 0.14))
	var hc := C + Vector3(0, y + 1.02, -0.30)
	_torus(_metal, hc, 0.66, 0.035, gold, Vector3.BACK)
	_torus(_metal, hc, 0.48, 0.022, gold.darkened(0.3), Vector3.BACK)
	for i in 16:
		var a := TAU * i / 16.0
		var d := Vector3(cos(a), sin(a), 0)
		_spike(_metal, hc + d * 0.69, hc + d * (0.90 if i % 2 == 0 else 0.82), 0.05, gold)
	_metal = metal
	if _variant == 0:   # cast from the bells of seven ruined temples: seven little ones remember
		for i in 7:
			var a := lerpf(PI * 1.12, -PI * 0.12, i / 6.0)
			var p := hc + Vector3(cos(a) * 0.62, sin(a) * 0.62 - 0.10, 0.05)
			_lathe(_metal, p - Vector3(0, 0.11, 0), [[0.075, 0.0], [0.055, 0.07], [0.03, 0.11], [0.0, 0.12]], BRONZE, 8)
	elif _variant == 2:
		var rng := _rng(int(design.get("seed", 0)))
		for i in 16:
			_ball(_paint, C + Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(0.85, 1.25), rng.randf_range(0.15, 0.42)), Vector3(0.09, 0.035, 0.05), Color(0.22, 0.38, 0.14), 7, 4)
	_halo(hc + Vector3(0, 0, -0.04), 2.3, Color(1.0, 0.75, 0.30), 0.55)
	_light(C + Vector3(0, 2.1, 0.7), Color(1.0, 0.82, 0.45), 0.9, 3.5)


## The Sword Sealed in the Mountain: a great blade driven into a crag, chained and warded.
func _build_sword() -> void:
	var rng := _rng(int(design.get("seed", 11)))
	_rock(C + Vector3(0, 0.30, 0), Vector3(0.95, 0.55, 0.46), ROCK, rng)
	_rock(C + Vector3(-0.62, 0.20, 0.12), Vector3(0.40, 0.42, 0.30), STONE_DARK, rng)
	_rock(C + Vector3(0.66, 0.22, -0.06), Vector3(0.36, 0.52, 0.32), STONE_DARK, rng)
	_rock(C + Vector3(0.05, 0.75, -0.04), Vector3(0.46, 0.34, 0.34), ROCK.lightened(0.05), rng)
	var steel := Color(0.66, 0.72, 0.80)
	var tip := C + Vector3(0, 0.90, 0.02)
	if _variant == 1:   # found upright in a stream bed, the water parting round it
		_lathe(_glow, C + Vector3(0, 0.02, 0.05), [[1.05, 0.0], [0.0, 0.01]], Color(0.10, 0.36, 0.44), 20, 0.5)
		for i in 3:
			_ripple(C + Vector3(0, 0.05, 0.1), 1.1, Color(0.75, 0.95, 1.0), i / 3.0)
		for i in 9:
			_rock(C + Vector3(rng.randf_range(-1.0, 1.0), 0.08, rng.randf_range(0.2, 0.5)), Vector3(0.14, 0.09, 0.10), STONE, rng)
	elif _variant == 2:   # lent by a god: it does not quite touch the rock
		tip.y += 0.22
		for i in 3:
			_ripple(C + Vector3(0, 1.16 + i * 0.07, 0.02), 0.42 - i * 0.08, _silk.lightened(0.4), i / 3.0)
	_slab(_metal, [[tip, 0.10], [tip + Vector3(0, 1.25, 0), 0.15]], 0.05, steel)
	_box(_glow, tip + Vector3(-0.012, 0.12, 0.052), Vector3(0.024, 1.05, 0.006), Color(0.55, 0.85, 1.0))   # the fuller glows
	var g := tip + Vector3(0, 1.25, 0)
	_box(_metal, g + Vector3(-0.34, 0, -0.07), Vector3(0.68, 0.09, 0.14), GOLD_DARK)
	for s in [-1.0, 1.0]:
		_ball(_metal, g + Vector3(s * 0.37, 0.045, 0), Vector3(0.08, 0.08, 0.08), GOLD)
	_ball(_glow, g + Vector3(0, 0.045, 0.085), Vector3(0.04, 0.04, 0.02), Color(0.5, 0.9, 1.0))
	_tube(_paint, [g + Vector3(0, 0.09, 0), g + Vector3(0, 0.50, 0)], [0.055, 0.05], LACQUER_DARK, 8)
	for i in 5:
		_torus(_metal, g + Vector3(0, 0.14 + i * 0.08, 0), 0.058, 0.012, GOLD_DARK)
	_ball(_metal, g + Vector3(0, 0.56, 0), Vector3(0.09, 0.08, 0.09), GOLD)
	_tube(_paint, [g + Vector3(0, 0.56, 0.06), g + Vector3(0.10, 0.34, 0.12), g + Vector3(0.14, 0.02, 0.12)], [0.012, 0.02, 0.045], _silk, 6)   # tassel
	for s in [-1.0, 1.0]:
		var a := C + Vector3(s * 0.90, 0.45, 0.28)
		_chain(a, g + Vector3(s * 0.08, -0.12, 0.05), 0.22)
		_box(_metal, a + Vector3(-0.05, -0.2, -0.05), Vector3(0.1, 0.26, 0.1), BRONZE)
		var p := C + Vector3(s * 0.45, 0.45, 0.47)
		_box(_paint, p + Vector3(-0.08, 0, 0), Vector3(0.16, 0.42, 0.012), Color(0.92, 0.80, 0.34))   # paper wards
		_box(_paint, p + Vector3(-0.012, 0.05, 0.014), Vector3(0.024, 0.30, 0.005), _silk)
	_halo(g + Vector3(0, -0.45, -0.12), 2.0, Color(0.45, 0.70, 1.0), 0.3)
	_light(C + Vector3(0, 1.8, 0.6), Color(0.55, 0.78, 1.0), 1.4, 4.0)


## The Ever-Burning Lamp: a great bronze lotus lamp with a tall flame that never goes out.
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
	_lathe(_metal, C + Vector3(0, 0.45, 0), [[0.44, 0.0], [0.20, 0.14], [0.11, 0.34], [0.20, 0.46], [0.10, 0.58], [0.12, 0.72], [0.30, 0.84]], BRONZE, 14)
	_lotus(C + Vector3(0, 1.22, 0), 0.52, 0.34, BRONZE, GOLD)
	_lathe(_metal, C + Vector3(0, 1.28, 0), [[0.20, 0.0], [0.46, 0.14], [0.50, 0.24], [0.43, 0.24], [0.36, 0.17], [0.0, 0.17]], GOLD_DARK, 16)
	_lathe(_glow, C + Vector3(0, 1.455, 0), [[0.34, 0.0], [0.0, 0.012]], Color(0.75, 0.40, 0.08), 16)   # the oil
	var flame := C + Vector3(0, 1.46, 0)
	_flame(flame, 0.42)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		_flame(flame + Vector3(cos(a) * 0.24, -0.02, sin(a) * 0.24), 0.18)
	for s in [-1.0, 1.0]:
		var p := C + Vector3(s * 0.74, 0.45, 0.1)
		_lathe(_metal, p, [[0.16, 0.0], [0.05, 0.10], [0.04, 0.50], [0.13, 0.62], [0.0, 0.62]], BRONZE, 10)
		_flame(p + Vector3(0, 0.62, 0), 0.16)
	_halo(flame + Vector3(0, 0.45, -0.05), 2.4, Color(1.0, 0.55, 0.18), 0.25)
	_light(flame + Vector3(0, 0.55, 0.35), Color(1.0, 0.64, 0.28), 1.3, 5.5)


## The Sleeping Dragon Pearl, floating over the coils of a carved jade dragon.
func _build_pearl() -> void:
	_dais(LACQUER_DARK, GOLD_DARK, 0.45)
	var jade := Color(0.16, 0.52, 0.38)
	var pts: Array = []
	var radii: Array = []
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
	for i in 49:
		var u := i / 48.0
		var a := PI * 0.5 + u * TAU * 2.25
		var r := lerpf(0.66, 0.42, u)
		pts.append(C + Vector3(cos(a) * r * 1.15, 0.56 + u * 0.52, sin(a) * r * 0.66))
		radii.append(lerpf(0.03, 0.14, minf(u * 1.8, 1.0)))
	_tube(_paint, pts, radii, jade, 8)
	var neck: Vector3 = pts[48]
	var head := C + Vector3(-0.56, 1.55, 0.16)
	_tube(_paint, [neck, neck.lerp(head, 0.5) + Vector3(-0.18, 0.05, 0), head], [0.14, 0.12, 0.11], jade, 8)
	_ball(_paint, head, Vector3(0.17, 0.13, 0.14), jade.lightened(0.08))
	_ball(_paint, head + Vector3(0.17, -0.03, 0.03), Vector3(0.14, 0.07, 0.09), jade.lightened(0.14))     # snout
	_ball(_paint, head + Vector3(0.13, -0.12, 0.02), Vector3(0.12, 0.035, 0.07), jade.darkened(0.2))      # jaw
	for z in [-0.09, 0.09]:
		_spike(_metal, head + Vector3(-0.06, 0.07, z), head + Vector3(-0.30, 0.32, z * 1.8), 0.035, GOLD)   # horns
		_box(_paint, head + Vector3(0.03, 0.025, z * 1.45 - 0.012), Vector3(0.07, 0.016, 0.024), Color(0.05, 0.10, 0.07))  # closed eyes: it sleeps
		_tube(_metal, [head + Vector3(0.27, -0.02, z * 0.6), head + Vector3(0.36, -0.14, z * 2.2), head + Vector3(0.30, -0.34, z * 3.0)], [0.014, 0.01, 0.004], GOLD, 5)   # whiskers
	for i in range(8, 46, 4):
		var p: Vector3 = pts[i]
		_spike(_metal, p + Vector3(0, radii[i] * 0.8, 0), p + Vector3(0, radii[i] + 0.11, 0), 0.04, GOLD_DARK)
	_pearl_orb()


func _pearl_orb() -> void:
	var pearl := Node3D.new()
	pearl.position = C + Vector3(0.04, 1.78, 0)
	add_child(pearl)
	var st := _begin()
	_ball(st, Vector3.ZERO, Vector3(0.30, 0.30, 0.30), Color(0.72, 0.93, 0.90))
	var nacre := _material(0.3, 0.15)
	nacre.emission_enabled = true
	nacre.emission = Color(0.25, 0.75, 0.70)
	nacre.emission_energy_multiplier = 0.45
	_commit(pearl, st, nacre)
	_halo(Vector3.ZERO, 1.4, Color(0.45, 0.95, 0.90), 0.4, pearl)
	_float(pearl, 0.07, 1.1, 0.0)
	_light(pearl.position + Vector3(0, 0.1, 0.55), Color(0.60, 1.0, 0.95), 1.5, 4.5)


## The Bell That Rang Itself, hung in a red frame.
func _build_bell() -> void:
	_dais(STONE_DARK, STONE, 0.30)
	for s in [-1.0, 1.0]:
		_tube(_paint, [C + Vector3(s * 0.90, 0.30, 0), C + Vector3(s * 0.78, 2.46, 0)], [0.10, 0.085], LACQUER, 8)
		_ball(_metal, C + Vector3(s * 0.90, 0.36, 0), Vector3(0.17, 0.10, 0.17), BRONZE)
	_box(_paint, C + Vector3(-1.02, 2.40, -0.10), Vector3(2.04, 0.14, 0.20), LACQUER_DARK)
	_tube(_paint, [C + Vector3(-1.26, 2.70, 0), C + Vector3(-0.90, 2.58, 0), C + Vector3(0, 2.60, 0), C + Vector3(0.90, 2.58, 0), C + Vector3(1.26, 2.70, 0)],
		[0.04, 0.09, 0.10, 0.09, 0.04], Color(0.16, 0.18, 0.21), 8)
	_torus(_metal, C + Vector3(0, 2.32, 0), 0.11, 0.035, BRONZE, Vector3.BACK)
	_lathe(_metal, C + Vector3(0, 0.98, 0), [[0.56, 0.0], [0.54, 0.10], [0.47, 0.30], [0.43, 0.75], [0.39, 0.98], [0.29, 1.16], [0.12, 1.24], [0.0, 1.25]], VERDIGRIS, 20)
	for b in [[0.545, 0.06], [0.455, 0.44], [0.415, 0.90]]:
		_torus(_metal, C + Vector3(0, 0.98 + b[1], 0), b[0], 0.022, BRONZE)
	for row in 3:
		for i in 14:
			var a := TAU * (i + 0.5 * (row % 2)) / 14.0
			var r := 0.425 - row * 0.012
			_ball(_metal, C + Vector3(cos(a) * r, 1.58 + row * 0.11, sin(a) * r), Vector3(0.028, 0.028, 0.028), GOLD_DARK)
	_box(_glow, C + Vector3(-0.055, 1.12, 0.47), Vector3(0.11, 0.28, 0.02), Color(0.85, 0.62, 0.20))   # its one character
	_box(_glow, C + Vector3(-0.11, 1.24, 0.47), Vector3(0.22, 0.035, 0.022), Color(0.85, 0.62, 0.20))
	if _variant == 1:   # cast to remember: the names on plaques round the frame
		for s in [-1.0, 1.0]:
			for i in 5:
				_box(_paint, C + Vector3(s * 0.84 - 0.09, 0.62 + i * 0.30, 0.10), Vector3(0.18, 0.24, 0.03), Color(0.09, 0.05, 0.03))
				_box(_glow, C + Vector3(s * 0.84 - 0.012, 0.66 + i * 0.30, 0.132), Vector3(0.024, 0.16, 0.004), Color(0.80, 0.62, 0.22))
	elif _variant == 2:   # a god's own striker, hanging where it was left
		_tube(_paint, [C + Vector3(0.50, 1.35, 0.55), C + Vector3(1.15, 1.42, 0.45)], [0.09, 0.09], WOOD, 9)
		for x in [0.60, 1.05]:
			_tube(_paint, [C + Vector3(x, 1.43, 0.53), C + Vector3(x * 0.9, 2.42, 0.05)], [0.012, 0.012], _silk, 5)
		_tube(_glow, [C + Vector3(-0.18, 1.02, 0.55), C + Vector3(-0.05, 1.30, 0.47), C + Vector3(-0.20, 1.55, 0.42), C + Vector3(-0.08, 1.85, 0.36)], [0.004, 0.016, 0.012, 0.003], Color(1.0, 0.88, 0.45), 4)
	for i in 3:   # it hums to itself: rings of sound spreading from the lip
		_ripple(C + Vector3(0, 0.96, 0), 0.95, Color(1.0, 0.85, 0.45), i / 3.0)
	_light(C + Vector3(0, 1.7, 0.9), Color(1.0, 0.80, 0.45), 0.7, 3.0)


## The Thousand-Year Tree, rooted in the hall floor and hung with prayer ribbons.
func _build_tree() -> void:
	var rng := _rng(int(design.get("seed", 5)))
	var plant: String = str(design.get("plant", ""))
	_lathe(_paint, C, [[0.92, 0.0], [0.92, 0.28], [0.82, 0.30], [0.0, 0.30]], STONE, 16, 0.55)
	_lathe(_paint, C + Vector3(0, 0.30, 0), [[0.80, 0.0], [0.0, 0.07]], Color(0.20, 0.30, 0.14), 16, 0.55)
	var bark := Color(0.32, 0.22, 0.14)
	_tube(_paint, [C + Vector3(0, 0.30, 0), C + Vector3(-0.12, 0.75, 0.02), C + Vector3(0.12, 1.25, -0.02), C + Vector3(-0.04, 1.75, 0), C + Vector3(0.02, 2.05, 0)],
		[0.36, 0.22, 0.20, 0.13, 0.08], bark, 9)
	_tube(_paint, [C + Vector3(0.12, 0.35, 0.06), C + Vector3(0.14, 0.9, 0.12), C + Vector3(-0.08, 1.45, 0.08)], [0.13, 0.09, 0.07], bark.darkened(0.15), 7)
	for i in 6:   # roots
		var a := TAU * i / 6.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a) * 0.55)
		_tube(_paint, [C + d * 0.18 + Vector3(0, 0.62, 0), C + d * 0.55 + Vector3(0, 0.40, 0), C + d * 0.90 + Vector3(0, 0.26, 0)], [0.13, 0.08, 0.02], bark, 6)
	var tips := [Vector3(-0.85, 1.85, 0.05), Vector3(0.88, 1.78, 0.0), Vector3(-0.45, 2.30, -0.08), Vector3(0.52, 2.32, 0.05), Vector3(0.0, 2.55, -0.02), Vector3(0.15, 1.95, 0.28)]
	for i in tips.size():
		var from: Vector3 = C + Vector3(0.05 if i % 2 == 0 else -0.02, 1.15 + 0.14 * i, 0)
		var to: Vector3 = C + tips[i]
		_tube(_paint, [from, from.lerp(to, 0.55) + Vector3(0, 0.12, 0), to], [0.09, 0.055, 0.02], bark, 6)
		if plant == "willow":
			for k in 10:
				var at := to + Vector3(rng.randf_range(-0.28, 0.28), rng.randf_range(-0.02, 0.14), rng.randf_range(-0.18, 0.18))
				_ball(_paint, at, Vector3(0.14, 0.07, 0.11), Color(0.36, 0.56, 0.20), 8, 5)
				_tube(_paint, [at, at + Vector3(rng.randf_range(-0.08, 0.08), -rng.randf_range(0.4, 0.8), 0.05)], [0.028, 0.004], Color(0.46, 0.66, 0.24), 4)
		for k in (0 if plant == "willow" else 7):
			var j := Vector3(rng.randf_range(-0.30, 0.30), rng.randf_range(-0.12, 0.20), rng.randf_range(-0.22, 0.22))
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
			_box(_paint, p + Vector3(-0.022, -drop, 0), Vector3(0.044, drop, 0.008), _silk if (i + k) % 3 != 0 else Color(0.90, 0.68, 0.16))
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


## The Fallen Star: a meteorite in its scorched crater, still burning inside, shards circling it.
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
			var d := Vector3(cos(a) * 0.72, 0, sin(a) * 0.46)
			_tube(_metal, [C + d + Vector3(0, 0.2, 0), C + d + Vector3(0, 1.85, 0), C + Vector3(0, 2.3, 0)], [0.022, 0.022, 0.018], GOLD, 6)
		_ball(_metal, C + Vector3(0, 2.34, 0), Vector3.ONE * 0.08, GOLD)
	var star := Node3D.new()
	star.position = C + Vector3(0, 1.38, 0)
	add_child(star)
	var paint := _begin()
	var glow := _begin()
	var rad := Vector3(0.46, 0.52, 0.40)
	_rock(Vector3.ZERO, rad, Color(0.14, 0.13, 0.18), rng, paint)
	for c in 7:   # cracks of light over its skin
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(0.1, 1.0) * (1.0 if c < 5 else -1.0)).normalized()
		var pts: Array = []
		for k in 5:
			pts.append(dir * rad * 1.04)
			dir = (dir + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4), rng.randf_range(-0.4, 0.4))).normalized()
		_tube(glow, pts, [0.008, 0.028, 0.022, 0.018, 0.005], Color(0.55, 0.70, 1.0), 5)
	_commit(star, paint, _material(0.55, 0.35))
	_commit(star, glow, _glow_material(2.0))
	_halo(Vector3.ZERO, 2.2, Color(0.45, 0.55, 1.0), 0.6, star)
	_float(star, 0.08, 0.8, 0.12)
	var ring := Node3D.new()
	ring.position = star.position
	add_child(ring)
	var shards := _begin()
	for i in 6:
		var a := TAU * i / 6.0
		var p := Vector3(cos(a) * 0.82, rng.randf_range(-0.3, 0.35), sin(a) * 0.50)
		_spike(shards, p, p + Vector3(0, rng.randf_range(0.12, 0.24), 0), 0.055, Color(0.45, 0.55, 0.95))
		_spike(shards, p, p - Vector3(0, 0.09, 0), 0.055, Color(0.30, 0.36, 0.75))
	_commit(ring, shards, _glow_material(1.2))
	_float(ring, 0.05, 1.3, 0.5)
	_light(C + Vector3(0, 1.4, 0.8), Color(0.60, 0.68, 1.0), 1.6, 4.5)


## The Preserved Body of the Founder, seated under a canopy with tea set out.
func _build_body() -> void:
	_dais(LACQUER_DARK, GOLD_DARK, 0.62)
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
	var y := 0.62
	var robe := Color(0.62, 0.30, 0.07)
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
	_ball(_paint, C + Vector3(0, y + 0.05, 0.02), Vector3(0.58, 0.06, 0.38), Color(0.90, 0.68, 0.18))     # cushion
	_ball(_paint, C + Vector3(0, y + 0.22, 0.04), Vector3(0.50, 0.17, 0.34), robe.darkened(0.2))
	_lathe(_paint, C + Vector3(0, y + 0.24, -0.04), [[0.34, 0.0], [0.26, 0.26], [0.27, 0.52], [0.18, 0.66], [0.08, 0.72]], robe, 12, 0.72)
	for s in [-1.0, 1.0]:
		_tube(_paint, [C + Vector3(s * 0.25, y + 0.80, -0.02), C + Vector3(s * 0.36, y + 0.48, 0.08), C + Vector3(s * 0.08, y + 0.40, 0.28)], [0.09, 0.08, 0.06], robe, 8)
	_ball(_paint, C + Vector3(0, y + 0.40, 0.30), Vector3(0.11, 0.05, 0.07), skin)
	_tube(_paint, [C + Vector3(-0.21, y + 0.82, 0.10), C + Vector3(0.0, y + 0.58, 0.20), C + Vector3(0.22, y + 0.40, 0.17)], [0.045, 0.055, 0.045], _silk, 6)
	var h := C + Vector3(0, y + 1.10, 0.04)
	_ball(_paint, h, Vector3(0.155, 0.19, 0.16), skin)
	for s in [-1.0, 1.0]:
		_box(_paint, h + Vector3(s * 0.062 - 0.03, 0.005, 0.15), Vector3(0.06, 0.012, 0.012), Color(0.16, 0.09, 0.05))
		_tube(_paint, [h + Vector3(s * 0.03, -0.065, 0.15), h + Vector3(s * 0.10, -0.12, 0.13), h + Vector3(s * 0.11, -0.28, 0.14)], [0.014, 0.012, 0.004], IVORY, 5)
	_tube(_paint, [h + Vector3(0, -0.14, 0.12), h + Vector3(0, -0.38, 0.19)], [0.055, 0.006], IVORY, 7)    # long white beard
	for s in [-1.0, 1.0]:
		var p := C + Vector3(s * 0.55, y, 0.28)
		_lathe(_paint, p, [[0.05, 0.0], [0.09, 0.08], [0.05, 0.12], [0.0, 0.13]], Color(0.75, 0.82, 0.78), 10)   # tea
		_flame(C + Vector3(s * 0.82, 0.62, 0.22), 0.14)
		_box(_paint, C + Vector3(s * 0.82 - 0.03, 0.44, 0.19), Vector3(0.06, 0.18, 0.06), IVORY)
	_light(C + Vector3(0, 1.9, 0.75), Color(1.0, 0.74, 0.42), 1.0, 3.5)


## The Bones of the Sleeping Beast: a horned skull on a stone bier, the ribs arching behind.
func _build_bones() -> void:
	var rng := _rng(int(design.get("seed", 31)))
	var beast: String = str(design.get("animal", "ox"))
	_dais(STONE_DARK, STONE, 0.40)
	var bone := IVORY
	for i in 4:   # ribs
		var x := 0.30 + i * 0.20
		for s in [-1.0, 1.0]:
			_tube(_paint, [C + Vector3(s * x, 0.40, -0.16), C + Vector3(s * (x + 0.30), 1.20 + i * 0.05, -0.30), C + Vector3(s * (x + 0.12), 2.00 - i * 0.12, -0.20), C + Vector3(s * (x - 0.18), 2.28 - i * 0.16, -0.06)],
				[0.085, 0.07, 0.05, 0.012], bone.darkened(0.06 + 0.05 * i), 7)
	for i in 6:   # the neck rising to the skull
		_ball(_paint, C + Vector3(0, 0.50 + i * 0.17, -0.34 + i * 0.015), Vector3(0.17 - i * 0.008, 0.09, 0.11), bone.darkened(0.15))
	var k := C + Vector3(0, 1.62, -0.02)
	var drop := 0.24 if _variant == 1 else 0.0                                              # died mid-sentence
	_ball(_paint, k, Vector3(0.40, 0.30, 0.30), bone)                                       # cranium
	_lathe(_paint, k + Vector3(0, -0.46, 0.18), [[0.11, 0.0], [0.18, 0.12], [0.22, 0.34], [0.28, 0.50]], bone, 10, 0.7)   # muzzle
	for s in [-1.0, 1.0]:
		_ball(_paint, k + Vector3(s * 0.20, 0.08, 0.20), Vector3(0.17, 0.08, 0.13), bone.lightened(0.08))     # brow
		_ball(_paint, k + Vector3(s * 0.17, -0.04, 0.265), Vector3(0.10, 0.085, 0.05), Color(0.07, 0.04, 0.03))  # sockets
		_ball(_glow, k + Vector3(s * 0.17, -0.045, 0.315), Vector3(0.028, 0.022, 0.014), Color(1.0, 0.30, 0.08))  # not quite dead
		_ball(_paint, k + Vector3(s * 0.055, -0.36, 0.33), Vector3(0.028, 0.04, 0.02), Color(0.10, 0.06, 0.04))
		_beast_crown(k, s, beast, bone)
		_spike(_paint, k + Vector3(s * 0.11, -0.44, 0.27), k + Vector3(s * 0.14, -0.70, 0.30), 0.04, bone.lightened(0.15))   # fangs
		_tube(_paint, [k + Vector3(s * 0.30, -0.18, 0.04), k + Vector3(s * 0.24, -0.62 - drop, 0.18), k + Vector3(0, -0.74 - drop, 0.34)], [0.075, 0.06, 0.05], bone.darkened(0.1), 7)   # jaw
	for i in 4:
		_spike(_paint, k + Vector3(-0.075 + i * 0.05, -0.46, 0.33), k + Vector3(-0.075 + i * 0.05, -0.56, 0.34), 0.02, bone)
	for i in 7:
		_rock(C + Vector3(rng.randf_range(-0.85, 0.85), 0.43, rng.randf_range(0.18, 0.36)), Vector3(0.09, 0.045, 0.06), bone.darkened(0.3), rng)
	if beast in ["heron", "crane", "crow", "rooster", "magpie", "owl"]:
		_tube(_paint, [k + Vector3(0, -0.22, 0.28), k + Vector3(0, -0.45, 0.60), k + Vector3(0, -0.72, 0.66)], [0.14, 0.07, 0.008], Color(0.55, 0.42, 0.20), 7)
	if _variant == 2:   # set to sleep by the god: a seal on its brow
		_box(_paint, k + Vector3(-0.085, -0.08, 0.305), Vector3(0.17, 0.36, 0.012), Color(0.93, 0.80, 0.34))
		_box(_paint, k + Vector3(-0.012, -0.04, 0.32), Vector3(0.024, 0.28, 0.004), _silk)
		_box(_paint, k + Vector3(-0.055, 0.14, 0.32), Vector3(0.11, 0.024, 0.004), _silk)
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


## The Spring That Never Freezes: a stone basin fed from a mossy rock, steaming.
func _build_spring() -> void:
	var rng := _rng(int(design.get("seed", 41)))
	_rock(C + Vector3(0, 0.55, -0.22), Vector3(0.66, 0.72, 0.24), STONE_DARK, rng)
	_rock(C + Vector3(-0.62, 0.45, -0.22), Vector3(0.36, 0.52, 0.22), ROCK, rng)
	_rock(C + Vector3(0.64, 0.42, -0.22), Vector3(0.34, 0.60, 0.22), ROCK, rng)
	_rock(C + Vector3(0.05, 1.24, -0.28), Vector3(0.36, 0.34, 0.18), STONE_DARK.lightened(0.08), rng)
	for i in 14:
		_ball(_paint, C + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.7, 1.35), rng.randf_range(-0.12, -0.02)), Vector3(0.13, 0.07, 0.07), Color(0.20, 0.36, 0.16).lightened(rng.randf() * 0.15), 7, 4)
	_lathe(_paint, C + Vector3(0, 0, 0.10), [[0.84, 0.0], [0.90, 0.62], [0.94, 0.70], [0.78, 0.72], [0.74, 0.56], [0.0, 0.56]], STONE, 18, 0.45)
	var water := Color(0.30, 0.78, 0.82)
	_lathe(_glow, C + Vector3(0, 0.66, 0.10), [[0.76, 0.0], [0.0, 0.006]], water.darkened(0.35), 18, 0.45)
	var mouth := C + Vector3(0, 1.30, -0.06)
	_tube(_metal, [mouth + Vector3(0, 0, -0.14), mouth + Vector3(0, 0, 0.08)], [0.09, 0.07], BRONZE, 8)
	_tube(_glow, [mouth + Vector3(0, -0.01, 0.08), mouth + Vector3(0, -0.14, 0.24), mouth + Vector3(0, -0.62, 0.30)], [0.04, 0.045, 0.065], Color(0.60, 0.85, 0.92), 8)
	for i in 3:
		_ripple(C + Vector3(0, 0.675, 0.24), 0.46, Color(0.80, 1.0, 1.0), i / 3.0)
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
	_light(C + Vector3(0, 1.3, 0.85), Color(0.55, 0.92, 1.0), 0.9, 3.5)


## The Bronze Mirror in a carved stand, shining with more light than the room gives it.
func _build_mirror() -> void:
	_dais(LACQUER_DARK, GOLD_DARK, 0.50)
	var c := C + Vector3(0, 1.62, 0)
	for s in [-1.0, 1.0]:
		_tube(_paint, [C + Vector3(s * 0.62, 0.50, 0.08), C + Vector3(s * 0.34, 0.72, 0), C + Vector3(s * 0.72, 1.20, 0), C + Vector3(s * 0.74, 1.68, 0)], [0.09, 0.08, 0.065, 0.045], WOOD, 8)
		_ball(_metal, C + Vector3(s * 0.74, 1.72, 0), Vector3(0.08, 0.08, 0.08), GOLD)
		_tube(_paint, [C + Vector3(s * 0.74, 1.66, 0.05), C + Vector3(s * 0.77, 1.36, 0.08), C + Vector3(s * 0.77, 1.10, 0.08)], [0.01, 0.02, 0.055], _silk, 6)
	_box(_paint, C + Vector3(-0.42, 0.66, -0.07), Vector3(0.84, 0.13, 0.14), WOOD)
	_lathe(_metal, c - Vector3(0, 0, 0.03), [[0.0, -0.04], [0.70, -0.03], [0.72, 0.03], [0.62, 0.06], [0.58, 0.03]], BRONZE, 24, 1.0, Vector3.BACK)
	_lathe(_glow, c, [[0.58, 0.0], [0.30, 0.018], [0.0, 0.024]], Color(0.52, 0.68, 0.70), 24, 1.0, Vector3.BACK)
	for s in [[-0.20, 0.16, 0.42], [-0.02, 0.02, 0.26]]:   # the gleam across it
		_tube(_glow, [c + Vector3(s[0] - s[2] * 0.3, s[1] - s[2] * 0.3, 0.035), c + Vector3(s[0] + s[2] * 0.3, s[1] + s[2] * 0.3, 0.035)], [0.012, 0.012], Color(0.95, 1.0, 1.0), 5)
	_torus(_metal, c + Vector3(0, 0, 0.03), 0.66, 0.030, GOLD_DARK, Vector3.BACK)
	for i in 8:   # the eight trigram bosses round the rim
		var a := TAU * i / 8.0 + PI / 8.0
		_ball(_metal, c + Vector3(cos(a) * 0.66, sin(a) * 0.66, 0.06), Vector3(0.055, 0.055, 0.035), GOLD)
	if _variant == 0:   # the bride's red silk, still draped where she left it
		_tube(_paint, [c + Vector3(-0.62, 0.20, 0.08), c + Vector3(-0.40, 0.62, 0.10), c + Vector3(0, 0.72, 0.10), c + Vector3(0.42, 0.60, 0.10), c + Vector3(0.66, 0.0, 0.10), c + Vector3(0.62, -0.55, 0.12)],
			[0.05, 0.09, 0.11, 0.09, 0.07, 0.025], SILK_RED, 8)
		_ball(_metal, c + Vector3(0, 0.74, 0.18), Vector3(0.07, 0.07, 0.05), GOLD)
	elif _variant == 1:   # dug up: green with age, the spade's heap still beside it
		var rng := _rng(int(design.get("seed", 0)))
		for i in 14:
			var a := rng.randf() * TAU
			_ball(_paint, c + Vector3(cos(a) * 0.66, sin(a) * 0.66, 0.06), Vector3(0.07, 0.05, 0.02), VERDIGRIS, 6, 4)
		for i in 5:
			_rock(C + Vector3(-0.66 + i * 0.09, 0.58, 0.28), Vector3(0.15, 0.10, 0.10), Color(0.30, 0.21, 0.12), rng)
	else:   # made to reflect the heavens: the seven stars over it
		var dipper := [Vector2(-0.95, 0.60), Vector2(-0.70, 0.80), Vector2(-0.40, 0.86), Vector2(-0.08, 0.90), Vector2(0.22, 1.04), Vector2(0.62, 0.98), Vector2(0.70, 0.72)]
		for i in dipper.size():
			var at := c + Vector3(dipper[i].x, dipper[i].y, 0.05)
			_ball(_glow, at, Vector3.ONE * 0.045, Color(1.0, 0.95, 0.70), 8, 5)
			if i > 0:
				_tube(_glow, [c + Vector3(dipper[i - 1].x, dipper[i - 1].y, 0.05), at], [0.006, 0.006], Color(0.60, 0.65, 0.90), 4)
	_halo(c + Vector3(0, 0, -0.10), 2.3, Color(0.75, 0.90, 1.0), 0.45)
	_light(c + Vector3(0, 0.2, 0.9), Color(0.85, 0.94, 1.0), 1.0, 4.0)


# ---------------------------------------------------------------- pieces

## The two-step platform most of them stand on: h is its top.
func _dais(body: Color, trim: Color, h: float) -> void:
	_box(_paint, Vector3(0.0, 0.0, 0.04), Vector3(2.0, h * 0.4, 0.92), body.darkened(0.15))
	_box(_paint, Vector3(0.08, h * 0.4, 0.10), Vector3(1.84, h * 0.6 - 0.05, 0.80), body)
	_box(_metal, Vector3(0.04, h - 0.05, 0.07), Vector3(1.92, 0.05, 0.86), trim)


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
