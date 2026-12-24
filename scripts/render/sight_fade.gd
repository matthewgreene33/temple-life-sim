extends RefCounted
## While a fight is on screen, nothing stands between the camera and the fighters: walls, roofs,
## trees, bamboo, furniture and hillside nearer the camera than the nearest fighter are dithered
## away, whatever way the camera has turned and wherever the fight has moved. Only the drawing
## changes; the ground stays, and so do the collision and the arena the fight is fought on.

const MARGIN := 0.7     # how far in front of a fighter the world starts to be solid
const SOFT := 0.9       # the dithered band in front of that
const RESCAN := 0.5     # seconds between looks for meshes built since (a breach, a kicked table)
## Meshes that are the floor of the world: hiding them would leave holes, and they hide nobody.
const FLOORS := ["Ground", "Lake", "River"]

var _mats := {}         # StandardMaterial3D -> {was: [mode, min, max], tall: bool}
var _wall: ShaderMaterial
var _since := 0.0


## Call every frame while a fight is shown. near, far: how far the camera is from the nearest
## and the farthest fighter, along the way it looks. tall: scenery that can hide somebody
## (roofs, trees, the hillside): cleared up to the farthest fighter. low: furniture and the like,
## cleared only up to the nearest, so nobody's table vanishes from under them.
func update(delta: float, near: float, far: float, tall: Array, low: Array, wall_material: ShaderMaterial) -> void:
	_since -= delta
	if _since <= 0.0:
		_since = RESCAN
		for r in tall:
			if r != null:
				_scan(r, true)
		for r in low:
			if r != null:
				_scan(r, false)
	for m in _mats:
		var at := maxf(1.0, (far if _mats[m].tall else near) - MARGIN)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		m.distance_fade_min_distance = maxf(0.0, at - SOFT)
		m.distance_fade_max_distance = at
	_wall = wall_material
	if _wall != null:
		_wall.set_shader_parameter("clear_depth", maxf(1.0, far - MARGIN))


## Puts everything back the way it was.
func restore() -> void:
	for m in _mats:
		var was: Array = _mats[m].was
		m.distance_fade_mode = was[0]
		m.distance_fade_min_distance = was[1]
		m.distance_fade_max_distance = was[2]
	_mats.clear()
	if _wall != null:
		_wall.set_shader_parameter("clear_depth", 0.0)
	_wall = null
	_since = 0.0


func _scan(n: Node, tall: bool) -> void:
	if n is GeometryInstance3D and not str(n.name) in FLOORS:
		_keep(n.material_override, tall)
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = n.mesh
		elif n is MultiMeshInstance3D and n.multimesh != null:
			mesh = n.multimesh.mesh
		if mesh != null and n.material_override == null:
			for i in mesh.get_surface_count():
				_keep(mesh.surface_get_material(i), tall)
				if n is MeshInstance3D:
					_keep(n.get_surface_override_material(i), tall)
	for c in n.get_children():
		_scan(c, tall)


func _keep(m, tall: bool) -> void:
	if m is StandardMaterial3D and not _mats.has(m):
		_mats[m] = {"was": [m.distance_fade_mode, m.distance_fade_min_distance, m.distance_fade_max_distance], "tall": tall}
