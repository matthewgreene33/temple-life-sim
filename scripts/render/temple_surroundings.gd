extends Node3D
## The land beyond the map's edge for the HD-2D diorama (diorama_view.gd), so the temple sits
## on a mountain instead of floating in grey: slopes that climb behind and beside the temple and
## fall away in front (the temple stands on a ledge), pines and bamboo on those slopes, and
## three ridges of distant mountains fading into the haze.
##
## Built from the map's size alone, with nothing hand-placed, so any generated temple gets it.

const TempleMap = preload("res://scripts/temple_map.gd")

const REACH := 46          # how far past the map's edge the slopes run
const CELL := 2.0          # slope mesh resolution, in tiles
const MOSS := Color(0.33, 0.42, 0.27)
const SCREE := Color(0.46, 0.46, 0.42)


func build(_map = null) -> void:
	_build_slopes()
	_build_trees()
	_build_ridges()


## Ground height at (x, z) outside the map: rising behind and to the sides, dropping in front.
static func height(x: float, z: float) -> float:
	var w := float(TempleMap.W)
	var hh := float(TempleMap.H)
	var dx := maxf(maxf(-x, x - w), 0.0)
	var dz_back := maxf(-z, 0.0)
	var dz_front := maxf(z - hh, 0.0)
	var bumps := sin(x * 0.21) * 0.9 + sin(z * 0.17 + x * 0.05) * 0.8 + sin((x + z) * 0.43) * 0.35
	if dz_front > 0.0 and dz_front >= dx:
		# In front of the temple the ledge drops away into the valley.
		return -minf(dz_front * 0.55, 9.0) + bumps * 0.4
	var d := maxf(dx, dz_back)
	if d <= 0.0:
		return 0.0
	return minf(d * 0.42, 16.0) + bumps * minf(d / 6.0, 1.0)


func _build_slopes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := -REACH
	var x1 := TempleMap.W + REACH
	var z0 := -REACH
	var z1 := TempleMap.H + REACH * 0.6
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
	for i in 1400:
		var x := rng.randf_range(-REACH + 2, TempleMap.W + REACH - 2)
		var z := rng.randf_range(-REACH + 2, TempleMap.H + REACH * 0.5)
		if x > -1.0 and x < TempleMap.W + 1.0 and z > -1.0 and z < TempleMap.H + 1.0:
			continue
		var y := height(x, z)
		var grove := sin(x * 0.13) + sin(z * 0.11 + 1.7)
		var kind := "pine"
		if grove > 0.9:
			kind = "bamboo"
		elif rng.randf() < 0.35:
			kind = "bush"
		f.plant(kind, Vector3(x, 0, z), y, rng.randf_range(1.0, 1.6) if kind == "pine" else 1.0)
	f.finish()


## Distant mountains: flat, jagged silhouettes in three layers, paler with distance.
func _build_ridges() -> void:
	var layers := [
		{"z": -60.0, "base": 4.0, "peak": 26.0, "col": Color(0.36, 0.44, 0.42), "seed": 3},
		{"z": -85.0, "base": 6.0, "peak": 40.0, "col": Color(0.48, 0.54, 0.58), "seed": 7},
		{"z": -115.0, "base": 8.0, "peak": 56.0, "col": Color(0.62, 0.66, 0.72), "seed": 11},
	]
	for L in layers:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(L["seed"])
		var z: float = L["z"]
		var x := -140.0
		var prev := Vector3(x, float(L["base"]) + rng.randf() * float(L["peak"]) * 0.5, z)
		while x < TempleMap.W + 140.0:
			x += rng.randf_range(6.0, 16.0)
			var top := Vector3(x, float(L["base"]) + pow(rng.randf(), 1.6) * float(L["peak"]), z)
			var a := Vector3(prev.x, -30.0, z)
			var b := Vector3(top.x, -30.0, z)
			for p in [a, prev, top, a, top, b]:
				st.set_color(L["col"])
				st.set_normal(Vector3.BACK)
				st.add_vertex(p)
			prev = top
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
