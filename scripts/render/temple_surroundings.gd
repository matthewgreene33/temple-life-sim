extends Node3D
## The land beyond the map's edge for the HD-2D diorama (diorama_view.gd), so the temple sits
## on a mountain instead of floating in grey: slopes that climb behind and beside the temple and
## fall away in front (the temple stands on a ledge), pines and bamboo on those slopes, and
## three rings of distant mountains fading into the haze all round, so the free camera finds
## land and peaks whichever way it looks.
##
## Built from the map's size alone, with nothing hand-placed, so any generated temple gets it.

const TempleMap = preload("res://scripts/temple_map.gd")
const TempleProps = preload("res://scripts/render/temple_props.gd")

const REACH := 46          # how far past the map's edge the slopes run
const SLOPE_REACH := 96    # the slopes run on this far, so a low camera sees land to the haze
const CELL := 3.0          # slope mesh resolution, in tiles
const MOSS := Color(0.33, 0.42, 0.27)
const SCREE := Color(0.46, 0.46, 0.42)


var terrain := "cliff"
var outside := "wilds"
var drop_side := ""
var gate_x := 30.0
var front_z := float(TempleMap.H)
const WATER_Y := -2.0


func build(map = null) -> void:
	if map != null:
		var tr = map.get("traits")
		if tr is Dictionary and not tr.is_empty():
			terrain = str(tr.get("terrain", terrain))
			outside = str(tr.get("outside", outside))
			drop_side = str(tr.get("drop_side", ""))
		gate_x = float(map.GATE_INSIDE.x) + 1.0
	_build_slopes()
	_build_water()
	_build_road_and_village()
	_build_trees()
	_build_ridges()


## Ground height at (x, z) outside the map. Behind and beside the temple the land rises; in
## front it falls away. The temple's terrain shapes it: a sheer drop on a cliff temple's open
## side, a lake or a river below a lakeside or riverside temple, a gentle valley floor.
func height(x: float, z: float) -> float:
	var w := float(TempleMap.W)
	var hh := float(TempleMap.H)
	var dx_e := maxf(x - w, 0.0)
	var dx_w := maxf(-x, 0.0)
	var dx := maxf(dx_e, dx_w)
	var dz_back := maxf(-z, 0.0)
	var dz_front := maxf(z - hh, 0.0)
	var bumps := sin(x * 0.21) * 0.9 + sin(z * 0.17 + x * 0.05) * 0.8 + sin((x + z) * 0.43) * 0.35
	# The drop: the land on that side falls away sheer.
	if (drop_side == "E" and dx_e > 0.0 and dx_e >= dz_back) or (drop_side == "W" and dx_w > 0.0 and dx_w >= dz_back):
		var dd := dx_e if drop_side == "E" else dx_w
		return -minf(dd * 2.2, 40.0) + bumps * 0.3
	if dz_front > 0.0 and dz_front >= dx:
		match terrain:
			"lakeside":
				return maxf(-dz_front * 0.5, -3.2) + bumps * 0.15
			"riverside":
				var river := absf(dz_front - 14.0) < 4.0
				return (-3.0 if river else -minf(dz_front * 0.3, 2.0)) + bumps * 0.3
			"valley", "forest":
				return -minf(dz_front * 0.22, 4.0) + bumps * 0.4
			_:
				return -minf(dz_front * 0.55, 9.0) + bumps * 0.4
	var d := maxf(dx, dz_back)
	if d <= 0.0:
		return 0.0
	match terrain:
		"peak":
			# A summit: the land falls on every side but a shoulder behind.
			if dx >= dz_back:
				return -minf(dx * 0.5, 14.0) + bumps * 0.5
			return minf(dz_back * 0.3, 7.0) + bumps * minf(d / 6.0, 1.0)
		"cliff":
			if dz_back >= dx:
				return minf(dz_back * 1.1, 30.0) + bumps * 0.6   # the cliff face behind
		"valley", "lakeside", "forest":
			return minf(d * 0.28, 10.0) + bumps * minf(d / 6.0, 1.0)
	return minf(d * 0.42, 16.0) + bumps * minf(d / 6.0, 1.0)


func _near_road(x: float, z: float) -> bool:
	if outside == "wilds" or z < front_z:
		return false
	return absf(x - _road_x(z)) < 1.3


## The road winds down from the Mountain Gate.
func _road_x(z: float) -> float:
	var dz := z - front_z
	return gate_x + sin(dz * 0.12) * minf(dz * 0.5, 9.0)


func _build_water() -> void:
	if terrain != "lakeside" and terrain != "riverside":
		return
	var mi := MeshInstance3D.new()
	mi.name = "Lake" if terrain == "lakeside" else "River"
	var pm := PlaneMesh.new()
	if terrain == "lakeside":
		pm.size = Vector2(TempleMap.W + REACH * 2.6, REACH * 1.6)
		mi.position = Vector3(TempleMap.W * 0.5, WATER_Y + 0.6, TempleMap.H + REACH * 0.8 + 2.0)
	else:
		pm.size = Vector2(TempleMap.W + REACH * 2.6, 7.0)
		mi.position = Vector3(TempleMap.W * 0.5, WATER_Y - 0.2, TempleMap.H + 14.0)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.24, 0.40, 0.46)
	m.roughness = 0.15
	m.metallic = 0.2
	mi.material_override = m
	add_child(mi)


## A road down from the gate (unless the temple stands in the wilds) and, if there is one, a
## village of small houses along it.
func _build_road_and_village() -> void:
	if outside == "wilds":
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road := Color(0.50, 0.44, 0.34)
	var z := front_z
	while z < front_z + REACH * 0.55:
		var x0 := _road_x(z)
		var x1 := _road_x(z + 1.0)
		var p := [Vector3(x0 - 1.0, height(x0 - 1.0, z) + 0.05, z), Vector3(x0 + 1.0, height(x0 + 1.0, z) + 0.05, z),
			Vector3(x1 + 1.0, height(x1 + 1.0, z + 1.0) + 0.05, z + 1.0), Vector3(x1 - 1.0, height(x1 - 1.0, z + 1.0) + 0.05, z + 1.0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(road.darkened(0.05 * float(int(z) % 2)))
			st.set_normal(Vector3.UP)
			st.add_vertex(p[k])
		z += 1.0
	if outside == "village":
		var rng := RandomNumberGenerator.new()
		rng.seed = 4410 + int(gate_x)
		var placed := 0
		var tries := 0
		while placed < 14 and tries < 200:
			tries += 1
			var hz := front_z + rng.randf_range(6.0, REACH * 0.5)
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var hx := _road_x(hz) + side * rng.randf_range(2.5, 9.0)
			var gy := height(hx, hz)
			if (terrain == "lakeside" or terrain == "riverside") and gy < WATER_Y + 0.8:
				continue
			_house(st, Vector3(hx, gy, hz), rng)
			placed += 1
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "RoadAndVillage"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	mi.material_override = m
	add_child(mi)


func _house(st: SurfaceTool, at: Vector3, rng: RandomNumberGenerator) -> void:
	var w := rng.randf_range(2.2, 3.4)
	var d := rng.randf_range(1.8, 2.6)
	var h := rng.randf_range(1.2, 1.7)
	var wall: Color = [Color(0.88, 0.85, 0.78), Color(0.70, 0.56, 0.40), Color(0.80, 0.76, 0.68)][rng.randi_range(0, 2)]
	var roof: Color = [Color(0.26, 0.27, 0.30), Color(0.34, 0.30, 0.28), Color(0.40, 0.36, 0.30)][rng.randi_range(0, 2)]
	TempleProps.add_box(st, at + Vector3(-w * 0.5, -0.6, -d * 0.5), Vector3(w, h + 0.6, d), wall)
	TempleProps.add_box(st, at + Vector3(-0.25, 0.0, d * 0.5 - 0.02), Vector3(0.5, 0.9, 0.04), Color(0.25, 0.16, 0.10))
	TempleProps.add_hip_roof(st, at + Vector3(0, h, 0), w * 0.5 + 0.35, d * 0.5 + 0.35, 0.7, roof)


func _build_slopes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := -SLOPE_REACH
	var x1 := TempleMap.W + SLOPE_REACH
	var z0 := -SLOPE_REACH
	var z1 := TempleMap.H + SLOPE_REACH
	var x := float(x0)
	while x < x1:
		var z := float(z0)
		while z < z1:
			# Skip cells wholly on the map; the diorama draws those.
			var inside := x >= 0.0 and z >= 0.0 and x + CELL <= TempleMap.W and z + CELL <= TempleMap.H
			if not inside:
				var p := [Vector3(x, 0, z), Vector3(x + CELL, 0, z), Vector3(x + CELL, 0, z + CELL), Vector3(x, 0, z + CELL)]
				for i in 4:
					var q: Vector3 = p[i]
					q.y = height(q.x, q.z) - 0.02
					p[i] = q
				for k in [0, 2, 1, 0, 3, 2]:
					var q: Vector3 = p[k]
					var steep := clampf(absf(q.y) / 10.0, 0.0, 1.0)
					var col := MOSS.lerp(SCREE, steep * 0.7)
					col = col.darkened(0.06 * float(int(q.x * 0.5 + q.z * 0.5) % 3))
					st.set_color(col)
					st.add_vertex(q)
			z += CELL
		x += CELL
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Slopes"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)


func _build_trees() -> void:
	var fol_script = load("res://scripts/render/temple_foliage.gd")
	if fol_script == null or not fol_script.can_instantiate():
		return
	var f = fol_script.new()
	add_child(f)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var count: int = {"forest": 2800, "valley": 1300, "lakeside": 1100, "riverside": 1200, "peak": 700, "cliff": 1000}.get(terrain, 1400)
	if outside == "wilds":
		count += 400
	for i in count:
		var x := rng.randf_range(-REACH + 2, TempleMap.W + REACH - 2)
		var z := rng.randf_range(-REACH + 2, TempleMap.H + REACH * 0.5)
		if x > -1.0 and x < TempleMap.W + 1.0 and z > -1.0 and z < TempleMap.H + 1.0:
			continue
		var y := height(x, z)
		if y < -12.0 or _near_road(x, z):
			continue   # nothing grows down the cliff face, or on the road
		if (terrain == "lakeside" or terrain == "riverside") and y < WATER_Y + 0.5:
			continue
		var grove := sin(x * 0.13) + sin(z * 0.11 + 1.7)
		var kind := "pine"
		if grove > 0.9:
			kind = "bamboo"
		elif terrain == "forest" and rng.randf() < 0.4:
			kind = "crown"
		elif rng.randf() < 0.35:
			kind = "bush"
		if kind == "crown":   # a broadleaf tree: a dark understorey and a canopy above it
			f.plant("bush", Vector3(x, 0, z), y, 1.2)
			f.plant("crown", Vector3(x, 0, z), y + 1.3, rng.randf_range(1.1, 1.5))
			continue
		f.plant(kind, Vector3(x, 0, z), y, rng.randf_range(1.0, 1.6) if kind == "pine" else 1.0)
	f.finish()


## Distant mountains: jagged silhouettes in three rings round the temple, paler with distance.
## Each ring is a band of upright panels facing the middle, so it reads the same from any side.
func _build_ridges() -> void:
	var centre := Vector3(TempleMap.W * 0.5, 0.0, TempleMap.H * 0.5)
	var layers := [
		{"r": 125.0, "base": 4.0, "peak": 26.0, "col": Color(0.36, 0.44, 0.42), "seed": 3},
		{"r": 155.0, "base": 6.0, "peak": 40.0, "col": Color(0.48, 0.54, 0.58), "seed": 7},
		{"r": 190.0, "base": 8.0, "peak": 56.0, "col": Color(0.62, 0.66, 0.72), "seed": 11},
	]
	for L in layers:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(L["seed"])
		var r: float = L["r"]
		var at := func(ang: float, h: float) -> Vector3:
			return centre + Vector3(sin(ang) * r, h, -cos(ang) * r)
		var ang := 0.0
		var first_h := float(L["base"]) + rng.randf() * float(L["peak"]) * 0.5
		var prev_h := first_h
		while ang < TAU - 0.001:
			var step := rng.randf_range(6.0, 16.0) / r
			var next := minf(ang + step, TAU)
			var h: float = first_h if next >= TAU else float(L["base"]) + pow(rng.randf(), 1.6) * float(L["peak"])
			var p0: Vector3 = at.call(ang, -30.0)
			var p1: Vector3 = at.call(ang, prev_h)
			var p2: Vector3 = at.call(next, h)
			var p3: Vector3 = at.call(next, -30.0)
			var n := (centre - (p0 + p3) * 0.5)
			n.y = 0.0
			n = n.normalized()
			for p in [p0, p1, p2, p0, p2, p3]:
				st.set_color(L["col"])
				st.set_normal(n)
				st.add_vertex(p)
			prev_h = h
			ang = next
		var mi := MeshInstance3D.new()
		mi.name = "Ridge"
		mi.mesh = st.commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		add_child(mi)
