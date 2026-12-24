extends Node3D
## A disciple (or beast) built from stacked sprite parts, standing in the 3D world
## (disciple-sprites.md §3, §11). Each layer is a grey-index sheet recoloured by a palette
## row in the shader, lit with its own normal map, with optional emission.
##
##   var s = LayeredSprite3D.new()
##   s.palettes = bank
##   s.add_layer("body", part, "skin/warm/brown")
##   s.add_layer("robe", robe_part, "cloth/inner_ochre")
##   s.play("walk"); s.facing = "left"
##
## Layers are drawn back to front in the order added (or by "order"). Call bake() once a
## disciple is generated to merge the static layers into one colour atlas (one draw call);
## layers added with {"live": true} (dirt, emotes, glow) stay separate overlays.

const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const OPAQUE_SHADER := preload("res://shaders/hd2d/palette_sprite.gdshader")
const TRANSLUCENT_SHADER := preload("res://shaders/hd2d/palette_sprite_translucent.gdshader")
const BLOB_SHADER := preload("res://shaders/hd2d/blob_shadow.gdshader")

const PIXELS_PER_UNIT := 32.0
const LAYER_STEP := 0.0025   # world units between stacked layers, toward the camera

signal animation_looped(anim: String)

var palettes: RefCounted          # PaletteBank
var layers: Array = []            # of Dictionary, see add_layer()
var anim := "idle"
var facing := "down":
	set(v):
		if v != facing:
			facing = v
			_refresh_frames()
var frame := 0
var speed_scale := 1.0
var playing := true
var baked := false
var tint := Color(1, 1, 1, 1):    # multiplies every layer (fade a ghost, flash on a hit)
	set(v):
		tint = v
		_refresh_materials()
var emission_energy := 2.5:
	set(v):
		emission_energy = v
		_refresh_materials()
var lean := 0.0:
	set(v):
		lean = v
		_refresh_materials()
## The way the sprite faces on the ground (x, z), set by face_towards(). While set, `facing` is
## worked out from it and the camera every frame, so a person walking north shows their back
## to a camera looking north and their front to one looking south.
var world_dir := Vector3.ZERO
var limb_cut := Vector4.ZERO     # lost limbs (see LimbCut), set with set_limbs()
var limb_mask: Texture2D
var cast_shadows := true
var flat_stretch := 0.0      # above 0: the picture lies on the ground (lie_flat)
var flat_lift := 0.0
var blob_shadow := true

var _clock := 0.0
var _baked_layer: Dictionary = {}
var _blob: MeshInstance3D
var _meshes := {}   # Vector2i cell -> QuadMesh, shared between layers of the same cell size


func _ready() -> void:
	if blob_shadow and _blob == null:
		_blob = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.75, 0.42)
		q.orientation = PlaneMesh.FACE_Y
		_blob.mesh = q
		var m := ShaderMaterial.new()
		m.shader = BLOB_SHADER
		_blob.material_override = m
		_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_blob.position = Vector3(0, 0.01, 0)
		add_child(_blob)


func _process(delta: float) -> void:
	_face_camera()
	if flat_stretch > 0.0:
		_apply_flat()
	if not playing or layers.is_empty():
		return
	var info := _cell_info()
	if info.is_empty():
		return
	var fps: float = info["fps"] * speed_scale
	if fps <= 0.0:
		return
	_clock += delta
	var step := 1.0 / fps
	if _clock >= step:
		_clock = fmod(_clock, step)
		frame += 1
		if frame >= int(info["frames"]):
			frame = 0
			animation_looped.emit(anim)
		_refresh_frames()


## Turns the sprite upright towards the camera. This is done on the node, not in the shader,
## so the shadow pass sees the same quad as the camera: a shader billboard turns towards the
## light while shadows are drawn, and that quad then shades half of the sprite down its middle.
func _face_camera() -> void:
	if not is_inside_tree() or lean > 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var back := cam.global_transform.basis.z
	if Vector2(back.x, back.z).length_squared() < 0.0001:
		return
	var yaw := atan2(back.x, back.z)
	if world_dir != Vector3.ZERO:
		_pick_facing(Basis(Vector3.UP, -yaw) * world_dir)
	var parent_yaw := 0.0
	var p := get_parent() as Node3D
	if p != null:
		parent_yaw = p.global_rotation.y
	rotation.y = yaw - parent_yaw


## Lays the picture on the ground, its top away from a camera at this yaw (degrees), stretched by
## `stretch` along the ground (diorama_view.gd, for serpents).
func lie_flat(camera_yaw: float, stretch: float, lift: float) -> void:
	flat_stretch = stretch
	flat_lift = lift
	rotation.y = deg_to_rad(camera_yaw)
	_apply_flat()


func _apply_flat() -> void:
	for l in _all_drawn():
		var mi: MeshInstance3D = l["mesh"]
		mi.rotation.x = -PI / 2.0
		mi.scale = Vector3(1.0, flat_stretch, 1.0)
		mi.position.y = flat_lift / maxf(scale.y, 0.01)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi.material_override as ShaderMaterial).set_shader_parameter("fold_floor", false)


## Starts an animation ("idle", "walk", ...). Unknown names fall back to idle.
func play(anim_name: String, restart := false) -> void:
	if anim_name == anim and not restart:
		return
	anim = anim_name
	frame = 0
	_clock = 0.0
	_refresh_frames()


## Holds one frame of an animation (for moments the game times itself, like a strike).
func show_frame(anim_name: String, n: int) -> void:
	playing = false
	if anim_name == anim and n == frame:
		return
	anim = anim_name
	frame = n
	_refresh_frames()


## Faces the direction of a world-space movement vector (x/z plane).
func face_towards(dir: Vector3) -> void:
	if dir.length_squared() < 0.0001:
		return
	world_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var back := cam.global_transform.basis.z
		if Vector2(back.x, back.z).length_squared() > 0.0001:
			_pick_facing(Basis(Vector3.UP, -atan2(back.x, back.z)) * world_dir)
			return
	_pick_facing(world_dir)


## Picks one of the four drawn facings for a direction seen from the camera (+z toward it).
func _pick_facing(dir: Vector3) -> void:
	if absf(dir.x) > absf(dir.z):
		facing = "right" if dir.x > 0.0 else "left"
	else:
		facing = "down" if dir.z > 0.0 else "up"


## Adds a layer. part: from SpriteSheet.load_part()/make_part(). opts:
##   order: int (draw order; default = after the last layer)
##   modulate: Color, live: bool (keep separate when baking), translucent: bool,
##   emission_energy: float, order_up: int (draw order when facing up, e.g. a sword on the back)
func add_layer(layer_name: String, part: Dictionary, palette := "", opts: Dictionary = {}) -> void:
	if part.is_empty():
		return
	remove_layer(layer_name)
	var order: int = opts.get("order", layers.size())
	var layer := {
		"name": layer_name, "part": part, "palette": palette,
		"modulate": opts.get("modulate", Color(1, 1, 1, 1)),
		"live": opts.get("live", false), "translucent": opts.get("translucent", false),
		"emission_energy": opts.get("emission_energy", -1.0),
		"order": order, "order_up": opts.get("order_up", order),
		"visible": true,
	}
	layer["mesh"] = _make_mesh(layer)
	layers.append(layer)
	_sort_layers()
	if baked and not layer["live"]:
		bake()
	else:
		_refresh_materials()
		_refresh_frames()


func remove_layer(layer_name: String) -> void:
	for i in layers.size():
		if layers[i]["name"] == layer_name:
			var mi: MeshInstance3D = layers[i]["mesh"]
			mi.queue_free()
			layers.remove_at(i)
			if baked:
				bake()
			return


func get_layer(layer_name: String) -> Dictionary:
	for l in layers:
		if l["name"] == layer_name:
			return l
	return {}


func set_layer_palette(layer_name: String, palette: String) -> void:
	var l := get_layer(layer_name)
	if l.is_empty():
		return
	l["palette"] = palette
	if baked and not l["live"]:
		bake()
	else:
		_refresh_materials()


func set_layer_visible(layer_name: String, on: bool) -> void:
	var l := get_layer(layer_name)
	if l.is_empty():
		return
	l["visible"] = on
	if baked and not l["live"]:
		bake()
	else:
		(l["mesh"] as MeshInstance3D).visible = on


## Takes lost limbs off the drawn figure.
func set_limbs(cut: Vector4, mask: Texture2D) -> void:
	if cut == limb_cut and mask == limb_mask:
		return
	limb_cut = cut
	limb_mask = mask
	_refresh_materials()


## Recolours every layer at once with one palette (statue, ghost, ink-wash).
## Pass "" to restore each layer's own palette.
func set_override_palette(palette: String) -> void:
	set_meta("override_palette", palette)
	if baked:
		bake()
	else:
		_refresh_materials()


# ---------------------------------------------------------------- baking

## Merges all non-live layers into one colour atlas + normal + emission (CPU, once per
## appearance change: rank, injury, haircut). Afterwards the merged layer is one draw call.
func bake() -> void:
	unbake()
	var static_layers := []
	for l in layers:
		if not l["live"] and l["visible"] and not l["translucent"]:
			static_layers.append(l)
	if static_layers.size() < 2 or palettes == null:
		return
	var size: Vector2i = static_layers[0]["part"]["size"]
	var n := size.x * size.y
	var albedo := PackedByteArray()
	albedo.resize(n * 4)
	albedo.fill(0)
	var normal := PackedByteArray()
	normal.resize(n * 4)
	for i in n:
		normal[i * 4] = 128
		normal[i * 4 + 1] = 128
		normal[i * 4 + 2] = 255
		normal[i * 4 + 3] = 255
	var glow := PackedByteArray()
	glow.resize(n * 4)
	glow.fill(0)
	var has_glow := false
	var override: String = get_meta("override_palette", "")
	for l in static_layers:
		var part: Dictionary = l["part"]
		if part["size"] != size:
			continue   # different sheet layout: leave it out of the bake
		var idx := _rgba8(part["index"])
		var nrm := _rgba8(part["normal"]) if part["normal"] else PackedByteArray()
		var emi := _rgba8(part["emission"]) if part["emission"] else PackedByteArray()
		var lut: PackedColorArray = palettes.lut(override if override != "" else l["palette"])
		var mod: Color = l["modulate"]
		for i in n:
			if idx[i * 4 + 3] < 128:
				continue
			var c: Color = lut[idx[i * 4]] * mod
			albedo[i * 4] = int(clampf(c.r, 0, 1) * 255.0)
			albedo[i * 4 + 1] = int(clampf(c.g, 0, 1) * 255.0)
			albedo[i * 4 + 2] = int(clampf(c.b, 0, 1) * 255.0)
			albedo[i * 4 + 3] = 255
			if not nrm.is_empty():
				normal[i * 4] = nrm[i * 4]
				normal[i * 4 + 1] = nrm[i * 4 + 1]
				normal[i * 4 + 2] = nrm[i * 4 + 2]
			var g := 1.0 - lut[idx[i * 4]].a
			if not emi.is_empty():
				g = maxf(g, emi[i * 4] / 255.0)
			var gb := int(g * 255.0)
			glow[i * 4] = gb
			glow[i * 4 + 3] = 255
			if gb > 0:
				has_glow = true
	var a_img := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, albedo)
	var n_img := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, normal)
	var base: Dictionary = static_layers[0]["part"]
	var merged := SpriteSheet.make_part("baked", ImageTexture.create_from_image(a_img), ImageTexture.create_from_image(n_img),
		ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, glow)) if has_glow else null,
		base["layout"])
	_baked_layer = {
		"name": "baked", "part": merged, "palette": "", "modulate": Color(1, 1, 1, 1), "live": false,
		"translucent": false, "emission_energy": -1.0, "order": static_layers[0]["order"],
		"order_up": static_layers[0]["order_up"], "visible": true, "baked": true,
	}
	_baked_layer["mesh"] = _make_mesh(_baked_layer)
	for l in static_layers:
		l["baked_into"] = true
		(l["mesh"] as MeshInstance3D).visible = false
	baked = true
	_refresh_materials()
	_refresh_frames()


func unbake() -> void:
	if _baked_layer.has("mesh"):
		(_baked_layer["mesh"] as MeshInstance3D).queue_free()
	_baked_layer = {}
	baked = false
	for l in layers:
		l.erase("baked_into")
		(l["mesh"] as MeshInstance3D).visible = l["visible"]
	_refresh_materials()
	_refresh_frames()


static func _rgba8(tex: Texture2D) -> PackedByteArray:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img.get_data()


# ---------------------------------------------------------------- internals

func _make_mesh(layer: Dictionary) -> MeshInstance3D:
	var part: Dictionary = layer["part"]
	var layout: Dictionary = part["layout"]
	var cell: Vector2i = layout["cell"]
	var pivot: Vector2i = layout["pivot"]
	if not _meshes.has(cell):
		var q := QuadMesh.new()
		q.size = Vector2(cell) / PIXELS_PER_UNIT
		q.center_offset = Vector3((cell.x * 0.5 - pivot.x) / PIXELS_PER_UNIT, (pivot.y - cell.y * 0.5) / PIXELS_PER_UNIT, 0.0)
		# one row of vertices per pixel, so there is one exactly at the feet; the shader lays the
		# rows below the feet flat on the floor instead of letting them sink into it
		q.subdivide_depth = cell.y - 1
		_meshes[cell] = q
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[cell]
	var m := ShaderMaterial.new()
	m.shader = TRANSLUCENT_SHADER if layer["translucent"] else OPAQUE_SHADER
	m.set_shader_parameter("normal_tex", part["normal"])
	if part["emission"]:
		m.set_shader_parameter("emission_tex", part["emission"])
	if layer.get("baked", false):
		m.set_shader_parameter("use_palette", false)
		m.set_shader_parameter("albedo_tex", part["index"])
	else:
		m.set_shader_parameter("index_tex", part["index"])
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast_shadows and not layer["translucent"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sprites are thin: keep them from being culled when the quad's bounds are off-screen.
	mi.extra_cull_margin = 0.5
	add_child(mi)
	return mi


func _sort_layers() -> void:
	var key := "order_up" if facing == "up" else "order"
	layers.sort_custom(func(a, b): return a[key] < b[key])


func _all_drawn() -> Array:
	var out := []
	if baked and not _baked_layer.is_empty():
		out.append(_baked_layer)
	for l in layers:
		if not l.has("baked_into"):
			out.append(l)
	return out


func _cell_info() -> Dictionary:
	if layers.is_empty():
		return {}
	var l: Dictionary = _baked_layer if baked and not _baked_layer.is_empty() else layers[0]
	return SpriteSheet.cell_for(l["part"], anim, facing, frame)


func _refresh_frames() -> void:
	_sort_layers()
	var drawn := _all_drawn()
	var depth := 0
	for l in drawn:
		var cell := SpriteSheet.cell_for(l["part"], anim, facing, frame)
		var mi: MeshInstance3D = l["mesh"]
		var m: ShaderMaterial = mi.material_override
		if cell.is_empty():
			mi.visible = false
			continue
		mi.visible = l["visible"]
		var r: Rect2 = cell["rect"]
		m.set_shader_parameter("frame_rect", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
		m.set_shader_parameter("flip_h", cell["flip"])
		m.set_shader_parameter("layer_depth", depth * LAYER_STEP)
		# Opaque layers sort by render priority too, so translucent overlays land on top.
		m.render_priority = clampi(depth, -128, 127)
		depth += 1


func _refresh_materials() -> void:
	if palettes == null:
		return
	var ptex: Texture2D = palettes.texture()
	var rows: int = palettes.count()
	var override: String = get_meta("override_palette", "")
	for l in _all_drawn():
		var m: ShaderMaterial = (l["mesh"] as MeshInstance3D).material_override
		m.set_shader_parameter("palette_tex", ptex)
		m.set_shader_parameter("palette_rows", float(rows))
		if not l.get("baked", false):
			var pal: String = override if (override != "" and not l["live"]) else l["palette"]
			m.set_shader_parameter("palette_row", float(palettes.row(pal)) if pal != "" else 0.0)
		m.set_shader_parameter("modulate", l["modulate"] * tint)
		var e: float = l["emission_energy"]
		m.set_shader_parameter("emission_energy", e if e >= 0.0 else emission_energy)
		m.set_shader_parameter("lean", lean)
		m.set_shader_parameter("billboard_y", lean > 0.0)   # lean 0: the node faces the camera itself
		m.set_shader_parameter("fold_floor", true)
		m.set_shader_parameter("limb_mask", limb_mask)
		m.set_shader_parameter("limb_cut", limb_cut if limb_mask != null else Vector4.ZERO)
