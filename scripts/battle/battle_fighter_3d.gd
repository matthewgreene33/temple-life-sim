extends Node3D
## A fighter standing in the live temple scene during a battle (docs/battle-presentation-notes.md).
## The diorama camera flies down to the fight (diorama_view.gd battle_focus); each fighter is a
## stack of depth sprites (shaders/hd2d/battle_sprite.gdshader) on the real courtyard, so they
## stand on the floor, cast shadows and are lit by the sun and lanterns.
##
## Disciples: every layer of their own look (body, clothes, hair, face, gear...), from the
## battle-angle sheets (assets/tools/build_battle.py): allies turned away to the upper right,
## enemies turned toward the lower left, in a guard stance, playing strikes on the same skeleton.
## Beasts: Monster Builder beasts with battle3d frames (tools/monster_builder/add_battle_depth.py)
## the same way; any other beast is its own flat-map art, filmed in a little 2D viewport and
## held in front of its spot so it never cuts into the ground.

const Sprite3DShader = preload("res://shaders/hd2d/battle_sprite.gdshader")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const SwordArt = preload("res://scripts/items/sword_art.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")

const PX := 1.0 / 32.0          # world units per disciple sprite pixel (32 px a tile, as the overworld)
const PITCH := 18.0             # the battle camera's pitch; the frames are rendered at it
const SWORD_STRIKES := ["slash", "thrust"]
const BARE_STRIKES := ["punch", "kick"]

var kind := ""                  # "disciple", "beast" (depth frames) or "flat" (beast art in a viewport)
var side := "ally"
var armed := false
var head_height := 2.0          # world units above the feet where the name plate goes
var out := ""                   # "", "down", "dead", "fled", "yielded"... (greys the fighter)
var _parts: Array = []          # MeshInstance3D, one per layer
var facing := "ally"            # which way the art is turned: "ally" up and right, "enemy" down and left
var _sheets := {}               # facing -> {rows, grips, joints}
var _rows := {}                 # anim -> {row, frames, fps}
var _cols := 5
var _row_count := 1
var _stance := ""
var _anim := ""
var _t := 0.0
var _strike := ""
var _strike_t := 0.0
var _held := false              # frozen at the wind-up while the defender picks a reaction
var _flash := 0.0
var _recoil := Vector3.ZERO
var _toward := Vector3.ZERO     # unit vector toward the foe, on the ground
var _gl_compat := false
var _flat_vp: SubViewport
var _beast                      # the Beast node a flat fighter films (and plays attacks on)
var _grips := {}                # anim -> [[x, y, depth, dx, dy, dz] per frame] (build_battle.py grips)
var _grip: Array = []           # the current frame's
var _joints := {}               # anim -> [{joint: [x, y, depth]} per frame] (build_battle.py joints)
var _cur_anim := ""
var _cur_frame := 0
var _quad := {}                 # {cell, pivot, px}: the billboard, for where the art is on screen
var _bbox := {}                 # anim -> [Rect2 of the opaque pixels, in cell pixels, per frame]
var sword: MeshInstance3D       # the blade in hand, drawn from its recipe
var _sword_vp: SubViewport
var _sword_guard := Vector2.ZERO   # where the guard sits on the sword's quad, in world units from its centre


func _init() -> void:
	_gl_compat = RenderingServer.get_rendering_device() == null


## True when this body has battle-angle sheets.
static func has_battle_art(body: String) -> bool:
	return FileAccess.file_exists("%s/%s/battle/sheet.json" % [DiscipleLook.ART_DIR, body])


## layers: [{name, palette}] in the order the overworld sprite stacks them (DiscipleSprite2D.layers).
## sword_spec: the sword's recipe (sword_smith.gd); it is drawn the way its portrait is and put in
## the hand. Without one (or on sheets without grips) the stand-in jian from the sheets is used.
func setup_disciple(body: String, layers: Array, fighter_side: String, has_sword: bool, sword_spec: Dictionary = {}) -> bool:
	kind = "disciple"
	side = fighter_side
	armed = has_sword
	var dir := "%s/%s/battle" % [DiscipleLook.ART_DIR, body]
	var meta = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("sheet.json")))
	if not meta is Dictionary:
		return false
	var cell := Vector2(meta["cell"][0], meta["cell"][1])
	var pivot := Vector2(meta["pivot"][0], meta["pivot"][1])
	_cols = int(meta["cols"])
	var rows: Array = meta["rows"]
	_row_count = rows.size()
	facing = side
	for way in ["ally", "enemy"]:
		_sheets[way] = {"rows": {}, "grips": {}, "joints": {}}
	for r in rows.size():
		_sheets[rows[r]["facing"]].rows[rows[r]["anim"]] = {"row": r, "frames": int(rows[r]["frames"]), "fps": float(rows[r].get("fps", 12))}
	_rows = _sheets[facing].rows
	var have: Array = meta["layers"]
	var bank: RefCounted = DiscipleLook.palettes()
	var stack: Array = []
	var g = meta.get("grips", {})
	if g is Dictionary:
		for a in g:
			for way in g[a]:
				_sheets[way].grips[a] = g[a][way]
	var jt = meta.get("joints", {})
	if jt is Dictionary:
		for a in jt:
			for way in jt[a]:
				_sheets[way].joints[a] = jt[a][way]
	_grips = _sheets[facing].grips
	_joints = _sheets[facing].joints
	if armed and not sword_spec.is_empty() and not _grips.is_empty():
		_make_sword(sword_spec)
	elif armed:
		# the blade goes in first: sleeves and hands are drawn over it where they cross
		stack.append({"name": "blade_jian", "palette": "blade/steel"})
		stack.append({"name": "hilt_disc", "palette": "hilt/brass/red_cord"})
	stack.append_array(layers)
	var i := 0
	for l in stack:
		var nm: String = l["name"]
		if not nm in have:
			continue
		var idx := SpriteSheet._load_tex(dir.path_join(nm + ".png"))
		var dep := SpriteSheet._load_tex(dir.path_join(nm + "_d.png"))
		if idx == null or dep == null:
			continue
		var m := _material()
		m.set_shader_parameter("index_tex", idx)
		m.set_shader_parameter("normal_tex", SpriteSheet._load_tex(dir.path_join(nm + "_n.png")))
		m.set_shader_parameter("depth_tex", dep)
		m.set_shader_parameter("palette_tex", bank.texture())
		m.set_shader_parameter("palette_rows", float(bank.count()))
		m.set_shader_parameter("palette_row", float(bank.row(str(l["palette"]))))
		m.set_shader_parameter("world_per_px", PX)
		# layers that share a surface (a face on the body, a sash on the robe) are pulled a
		# little toward the camera in stacking order, so the later one shows
		m.set_shader_parameter("bias_px", 0.35 * i)
		_add_quad(m, cell, pivot, PX)
		i += 1
	head_height = (pivot.y - 8.0) * PX * 1.1
	set_stance("guard" if armed else "fist_guard")
	return not _parts.is_empty()


## A Monster Builder beast with battle-view depth frames (battle3d.*) in art_dir. scale: its size
## on the flat map (Beast.scale_f).
func setup_beast(art_dir: String, scale: float, fighter_side: String, beast = null) -> bool:
	if art_dir != "" and not (art_dir.begins_with("res://") or art_dir.begins_with("user://")):
		art_dir = "user://" + art_dir     # a beast sent from the Monster Builder (custom_monsters.gd)
	var metadata := art_dir.path_join("battle3d.json")
	if art_dir.is_empty() or not FileAccess.file_exists(metadata):
		return false
	var meta = JSON.parse_string(FileAccess.get_file_as_string(metadata))
	if not meta is Dictionary:
		return false
	kind = "beast"
	side = fighter_side
	_beast = beast
	var cell := Vector2(meta["cell"][0], meta["cell"][1])
	var pivot := Vector2(meta["pivot"][0], meta["pivot"][1])
	_cols = int(meta["cols"])
	var rows: Array = meta["rows"]
	var dep_tex := SpriteSheet._load_tex(art_dir.path_join("battle3d_d.png"))
	# the renderers leave a few pixels of air under some bodies (a serpent's belly sat ~4 px up,
	# about 15 screen pixels at its size): lower the frames until the lowest point of the
	# standing pose touches the floor
	pivot.y -= _ground_gap(dep_tex, cell, pivot, rows) / cos(deg_to_rad(PITCH))
	_row_count = rows.size()
	for r in rows.size():
		_rows[rows[r]["anim"]] = {"row": r, "frames": int(rows[r]["frames"]), "fps": float(rows[r].get("fps", 6))}
	var m := _material()
	m.set_shader_parameter("use_palette", false)
	m.set_shader_parameter("use_normal", false)
	m.set_shader_parameter("albedo_tex", SpriteSheet._load_tex(art_dir.path_join("battle3d.png")))
	m.set_shader_parameter("depth_tex", dep_tex)
	m.set_shader_parameter("world_per_px", PX * scale)
	# the frames are turned toward the lower left; a beast on the player's side is mirrored
	m.set_shader_parameter("flip_h", side == "ally")
	_add_quad(m, cell, pivot, PX * scale)
	_beast_bboxes(art_dir.path_join("battle3d.png"), cell)
	head_height = pivot.y * PX * scale * 0.8
	_art = art_dir
	_show_beast_wounds()
	set_stance("idle")
	return true


var _art := ""                   # a beast's art folder, for its severed-limb frames
var _severed: Array = []         # limbs already gone from the frames shown
var _whole_art: Array = []       # [albedo, depth] as they were


## Limbs the beast has lost are left out of its frames (custom_monsters.gd injury_battle), so
## what was behind them shows. Art without limb layers stays whole.
func _show_beast_wounds() -> void:
	if kind != "beast" or _beast == null or not is_instance_valid(_beast) or _parts.is_empty():
		return
	var parts = _beast.get("parts")
	if not parts is Array:
		return
	var keys: Array = CustomMonsters.severed_keys(parts)
	if keys == _severed:
		return
	_severed = keys
	var m := _parts[0].material_override as ShaderMaterial
	if _whole_art.is_empty():
		_whole_art = [m.get_shader_parameter("albedo_tex"), m.get_shader_parameter("depth_tex")]
	var made: Dictionary = CustomMonsters.injury_battle(_art, keys)
	m.set_shader_parameter("albedo_tex", made.get("albedo", _whole_art[0]))
	m.set_shader_parameter("depth_tex", made.get("depth", _whole_art[1]))


## How far (in sprite pixels, straight up) the lowest point of a beast's standing frames floats
## above the floor its pivot stands on, from the depth image (+ = air under it). Scans up from
## the bottom of each column, where the lowest points are.
static var _gap_cache := {}

static func _ground_gap(dep_tex: Texture2D, cell: Vector2, pivot: Vector2, rows: Array) -> float:
	if dep_tex == null:
		return 0.0
	var key := "%s|%s" % [dep_tex.resource_path if dep_tex.resource_path != "" else str(dep_tex.get_rid()), pivot]
	if _gap_cache.has(key):
		return _gap_cache[key]
	var img := dep_tex.get_image()
	if img == null:
		return 0.0
	if img.is_compressed():
		img.decompress()
	var cp := cos(deg_to_rad(PITCH))
	var sp := sin(deg_to_rad(PITCH))
	var low := INF
	for r in rows.size():
		if not str(rows[r].get("anim", "")) in ["idle", "move"]:
			continue        # strikes may dip a claw into the ground; standing and walking set the height
		for f in int(rows[r]["frames"]):
			var ox := int(f * cell.x)
			var oy := int(r * cell.y)
			if ox + cell.x > img.get_width() or oy + cell.y > img.get_height():
				continue
			var used := img.get_region(Rect2i(ox, oy, int(cell.x), int(cell.y))).get_used_rect()
			for x in range(used.position.x, used.end.x):
				var seen := 0
				var y := used.end.y - 1
				while y >= 0 and seen < 16:
					var c := img.get_pixel(ox + x, oy + y)
					if c.a > 0.5:
						var d := (roundf(c.r * 255.0) * 256.0 + roundf(c.g * 255.0)) / 16.0 - 1024.0
						low = minf(low, (pivot.y - y) * cp - d * sp)
						seen += 1
					elif seen > 0:
						break
					y -= 1
	var gap := 0.0 if low == INF else clampf(low, -4.0, 24.0)
	_gap_cache[key] = gap
	return gap


## Any other beast: its flat-map art (beast.gd and its sprites, in the battle pose) filmed in a
## small 2D viewport and shown on a quad held in front of its spot.
func setup_flat(beast: Node2D, fighter_side: String) -> void:
	kind = "flat"
	side = fighter_side
	_beast = beast
	var s: float = float(beast.get("scale_f")) if beast.get("scale_f") != null else 1.0
	var size := Vector2i(int(300 * s) + 40, int(240 * s) + 40)
	var pivot := Vector2(size.x * 0.5, size.y * 0.8)
	_flat_vp = SubViewport.new()
	_flat_vp.size = size
	_flat_vp.transparent_bg = true
	_flat_vp.disable_3d = true
	_flat_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_flat_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_flat_vp)
	beast.position = pivot
	_flat_vp.add_child(beast)
	var m := _material()
	m.set_shader_parameter("use_palette", false)
	m.set_shader_parameter("use_normal", false)
	m.set_shader_parameter("has_depth", false)
	m.set_shader_parameter("albedo_tex", _flat_vp.get_texture())
	m.set_shader_parameter("world_per_px", PX)
	# hold the whole picture in front of the spot by as much as its lowest pixels reach toward
	# the camera on the floor, so none of it cuts into the ground
	m.set_shader_parameter("flat_px", (size.y - pivot.y) / tan(deg_to_rad(PITCH)) + 8.0)
	_add_quad(m, Vector2(size), pivot, PX)
	_rows = {"idle": {"row": 0, "frames": 1, "fps": 1.0}}
	_cols = 1
	_row_count = 1
	head_height = 90.0 * s * PX if beast.get("scale_f") != null else 1.6


## Sprite pixels per sword drawing unit. 1.0 would match the blade the sheets draw on the same
## skeleton; the battle view shows swords bigger than life so the blades stand out.
const SWORD_PX_PER_UNIT := 1.7
const SWORD_TEX_PX := 6.0       # texture pixels per drawing unit: crisp enough for its details
## How much of a blade's true slant toward or away from the camera is kept (1 = all of it). Less
## keeps a blade pointed at the viewer from shrinking to a stub.
const SWORD_DEPTH_KEEP := 0.3


## The sword drawn from its recipe exactly as its portrait is (sword_art.gd), once, into a small
## texture, on a card that turns about the blade to face the camera, held at the grip.
func show_held(item) -> void:
	if kind == "flat":
		if _beast != null and _beast.has_method("show_held"):
			_beast.show_held(item)
		return
	if sword != null:
		sword.visible = false
		sword.queue_free()
		_sword_vp.queue_free()
		sword = null
	armed = item != null and item.kind == "sword"
	set_stance("guard" if item != null else "fist_guard")
	if item != null and not _grips.is_empty():
		_make_sword(item.get("spec", {}) if armed else {}, item.kind)


func _make_sword(spec: Dictionary, item_kind := "sword") -> void:
	var L: float = SwordArt.blade_len(spec)
	var G: float = SwordArt.grip_len(spec)
	var half := maxf(SwordArt.blade_w(spec), 2.0) + 7.0      # room for the guard and a hanging tassel
	var pad := 3.0
	var size := Vector2((L + G + pad * 2.0) * SWORD_TEX_PX, half * 2.0 * SWORD_TEX_PX)
	var guard_px := Vector2((G + pad) * SWORD_TEX_PX, half * SWORD_TEX_PX)
	if item_kind != "sword" or spec.is_empty():
		size = Vector2(28, 28) * SWORD_TEX_PX
		guard_px = size * 0.5
	_sword_vp = SubViewport.new()
	_sword_vp.size = Vector2i(size.ceil())
	_sword_vp.transparent_bg = true
	_sword_vp.disable_3d = true
	_sword_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_sword_vp)
	var drawer := Node2D.new()
	if item_kind == "sword" and not spec.is_empty():
		drawer.draw.connect(func(): SwordArt.draw_sword(drawer, spec, guard_px, 0.0, SWORD_TEX_PX, 0.0))
	else:
		var gear_art = load("res://scripts/items/gear.gd")
		drawer.draw.connect(func():
			drawer.draw_set_transform(guard_px, 0.0, Vector2.ONE * SWORD_TEX_PX)
			gear_art.draw_item(drawer, item_kind, Vector2.ZERO))
	_sword_vp.add_child(drawer)
	var k := SWORD_PX_PER_UNIT * PX / SWORD_TEX_PX          # world units per texture pixel
	var q := QuadMesh.new()
	q.size = size * k
	_sword_guard = Vector2(guard_px.x - size.x * 0.5, size.y * 0.5 - guard_px.y) * k
	q.center_offset = Vector3(-_sword_guard.x, -_sword_guard.y, 0.0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _sword_vp.get_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.5
	m.metallic_specular = 0.6
	var glow: Color = SwordSmith().glow_of(spec)
	if glow.a > 0.0:
		m.emission_enabled = true
		# The glow is multiplied into the drawing: added flat it painted the whole sword,
		# guard and grip too, one colour.
		m.emission = glow
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission_texture = _sword_vp.get_texture()
		m.emission_energy_multiplier = 0.6
	sword = MeshInstance3D.new()
	sword.mesh = q
	sword.material_override = m
	sword.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	sword.top_level = true      # placed in the world each frame, from the grip
	add_child(sword)


static func SwordSmith():
	return load("res://scripts/items/sword_smith.gd")


func set_sword_visible(on: bool) -> void:
	if sword != null:
		sword.visible = on


## Puts the blade in the hand for the frame shown: the grip and blade direction come in the
## battle camera's view (sprite pixels from the fighter's feet), so they follow the live camera.
func _place_sword() -> void:
	if sword == null or _grip.size() < 6:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var b := cam.global_transform.basis
	var right := b.x.normalized()
	var up := b.y.normalized()
	var fwd := -b.z.normalized()
	var at: Vector3 = global_position + (right * _grip[0] + up * _grip[1] + fwd * _grip[2]) * PX
	var d: Vector3 = (right * _grip[3] + up * _grip[4] + fwd * _grip[5] * SWORD_DEPTH_KEEP).normalized()
	# the card turns about the blade to face the camera, so its flat always shows
	var y := (-fwd).cross(d)
	if y.length() < 0.05:
		y = up.cross(d)
	y = y.normalized()
	# the edge faces the foe on both sides (the far side's card would otherwise show the blade's
	# back toward them, as if held the wrong way round)
	if _toward != Vector3.ZERO and y.dot(_toward) > 0.0:
		y = -y
	var z: Vector3 = d.cross(y).normalized()
	sword.global_transform = Transform3D(Basis(d, y, z), at)


func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Sprite3DShader
	m.set_shader_parameter("gl_compat", _gl_compat)
	return m


func _add_quad(m: ShaderMaterial, cell: Vector2, pivot: Vector2, px: float) -> void:
	_quad = {"cell": cell, "pivot": pivot, "px": px}
	var q := QuadMesh.new()
	q.size = cell * px
	q.center_offset = Vector3(cell.x * 0.5 - pivot.x, pivot.y - cell.y * 0.5, 0.0) * px
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	# the shadow pass turns the quad toward the sun: a fair silhouette on the ground
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.extra_cull_margin = 4.0
	add_child(mi)
	_parts.append(mi)


func face_toward(p: Vector3) -> void:
	var d := p - position
	d.y = 0.0
	_toward = d.normalized() if d.length() > 0.01 else Vector3.ZERO
	_turn_art()


## Someone who has slipped round behind a foe turns to look at them.
func _turn_art() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if kind != "disciple" or cam == null or _sheets.is_empty():
		return
	var across := _toward.dot(cam.global_transform.basis.x.normalized())
	if absf(across) < 0.25:
		return
	var way := "ally" if across > 0.0 else "enemy"
	if way == facing:
		return
	facing = way
	_rows = _sheets[way].rows
	_grips = _sheets[way].grips
	_joints = _sheets[way].joints
	_show(_cur_anim, _cur_frame)


## Walk, leap or be thrown to a new spot. hop: how high the arc goes; up: how high they stay.
func move_to(p: Vector3, hop := 0.0, up := 0.0) -> void:
	if not _home_set:
		_home = position
		_home_set = true
	_from = _home
	_goal = p + Vector3(0, up, 0)
	_hop = hop
	_go_t = 0.0
	_go_time = clampf(_from.distance_to(_goal) / 9.0, 0.18, 0.6)


func going() -> bool:
	return _go_t < _go_time


func goal() -> Vector3:
	return _goal if _go_time > 0.0 else position


## One pose, once (an answer, a trick, a fall), then back to the stance.
func perform(anim: String) -> void:
	if _held or not _rows.has(anim):
		return
	_strike = anim
	_strike_t = 0.0
	_step_in = false
	_show(anim, 0)


## The held stance (a looping animation).
func set_stance(anim: String) -> void:
	if not _rows.has(anim):
		anim = _rows.keys()[0] if not _rows.is_empty() else ""
	_stance = anim
	if _strike == "":
		_play(anim)


func _play(anim: String) -> void:
	_anim = anim
	_t = 0.0
	_show(anim, 0)


## Plays one strike, then goes back to the stance. move: the battle event's move ({kind...}).
func strike(move: Dictionary, rng: RandomNumberGenerator) -> String:
	_held = false
	var anim := ""
	_step_in = true
	if kind == "disciple" and str(move.get("anim", "")) in _rows:
		anim = move.anim          # a technique looks like its pieces
		var st := str(move.get("stance", ""))
		if st != "":
			_stance = st if _rows.has(st) else _stance
	elif kind == "disciple":
		var sword: bool = move.get("kind") == "tool" or (armed and str(move.get("kind", "")) != "kungfu")
		var pool: Array = (SWORD_STRIKES if sword else BARE_STRIKES).filter(func(a): return _rows.has(a))
		if pool.is_empty():
			return ""
		anim = pool[rng.randi() % pool.size()]
	elif kind == "beast":
		anim = beast_attack_animation(move, _rows.keys())
	_strike = anim
	_strike_t = 0.0
	if anim != "":
		_show(anim, 0)
	if kind == "flat" and _beast != null:
		if _beast.has_method("play_attack"):
			_beast.play_attack(null, move)
		elif _beast.get("art") != null:
			_beast.art.play_attack(null, move, rng)
	return anim


## The move is the real resolved beast technique, not a generic locomotion
## pose. Never choose a walk cycle to stand in for a bite or constriction.
static func beast_attack_animation(move: Dictionary, available: Array) -> String:
	var explicit: String = str(move.get("anim", ""))
	if explicit != "" and explicit in available:
		return explicit
	var needs: String = str(move.get("needs", ""))
	var candidates: Array = ["bite", "crush"] if needs in ["head", "mouth"] else ["crush", "bite"]
	if needs == "arm":
		candidates = ["scythe", "praying"]
	for name in candidates:
		if name in available:
			return name
	for name in ["scythe", "praying"]:
		if name in available:
			return name
	return ""


## Freezes the strike under way (or starts one) at the wind-up, just before the blow lands,
## for the close-up while the defender chooses a reaction.
func hold_windup(move: Dictionary, rng: RandomNumberGenerator) -> void:
	var anim := _strike if _strike != "" else strike(move, rng)
	_held = anim != "" or (kind == "flat" and _beast != null)
	if not anim.is_empty():
		_strike_t = _windup_time(anim)
		var r: Dictionary = _rows[anim]
		_show(anim, mini(int(r.frames) - 1, int(_strike_t * float(r.fps))))
	elif kind == "flat" and _beast != null and _beast.has_method("hold_attack"):
		_beast.hold_attack()


## Lets a held wind-up swing through.
func release_windup() -> void:
	_held = false
	if kind == "flat" and _beast != null and _beast.has_method("release_attack"):
		_beast.release_attack()


func _windup_time(anim: String) -> float:
	var r: Dictionary = _rows.get(anim, {})
	if r.is_empty():
		return 0.0
	# about 40% through the strike: arm drawn back, weight shifted, not yet swinging through
	var f := int(floor(float(r["frames"]) * 0.4))
	return (float(f) + 0.5) / float(r["fps"])


func hit(strength: float) -> void:
	_flash = 0.25
	_recoil = -_toward * 0.35 * clampf(strength, 0.2, 1.0)
	if kind == "flat" and _beast != null:
		if _beast.get("hit_flash") != null:
			_beast.hit_flash = 0.25
		elif _beast.get("art") != null:
			_beast.art.react_hit(0.0, clampf(strength, 0.2, 1.0))


func set_out(state: String) -> void:
	out = state
	var c := Color(0.45, 0.45, 0.45) if state != "" and state != "fled" else Color.WHITE
	for p in _parts:
		(p.material_override as ShaderMaterial).set_shader_parameter("modulate", c)


func _show(anim: String, frame: int) -> void:
	var r: Dictionary = _rows.get(anim, {})
	if r.is_empty():
		return
	_cur_anim = anim
	_cur_frame = frame
	var rect := Vector4(float(frame) / _cols, float(r["row"]) / _row_count, 1.0 / _cols, 1.0 / _row_count)
	var gr: Array = _grips.get(anim, [])
	if frame < gr.size():
		_grip = gr[frame]
	for p in _parts:
		(p.material_override as ShaderMaterial).set_shader_parameter("frame_rect", rect)


var missing: Array = []       # limbs cut off ("arm_l", "leg_r"...): not drawn below the elbow or the knee
var veiled := false           # half lost in the leaves, the rain or the fog
var _bones: Array = []        # joints of the frame shown
const STUMPS := {"arm_l": ["elbowL", "handL"], "arm_r": ["elbowR", "handR"], "leg_l": ["kneeL", "ankleL"], "leg_r": ["kneeR", "ankleR"]}


func _show_wounds() -> void:
	for p in _parts:
		var m := p.material_override as ShaderMaterial
		m.set_shader_parameter("veil", 1.0 if veiled else 0.0)
		m.set_shader_parameter("cuts", 0)
	if missing.is_empty() or _cur_frame >= _bones.size() or not _quad.has("pivot"):
		return
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	for k in missing:
		if STUMPS.has(k):
			for i in 2:
				var j: Array = _bones[_cur_frame][STUMPS[k][i]]
				(from if i == 0 else to).append(Vector3(j[0], j[1], j[2]))
	while from.size() < 4:
		from.append(Vector3.ZERO)
		to.append(Vector3.ZERO)
	for p in _parts:
		var m := p.material_override as ShaderMaterial
		m.set_shader_parameter("cuts", missing.filter(func(k): return STUMPS.has(k)).size())
		m.set_shader_parameter("cut_from", from)
		m.set_shader_parameter("cut_to", to)
		m.set_shader_parameter("cell_px", _quad.cell)
		m.set_shader_parameter("pivot_px", _quad.pivot)


var _home := Vector3.ZERO
var _from := Vector3.ZERO
var _goal := Vector3.ZERO
var _hop := 0.0
var _go_t := 1.0
var _go_time := 0.0
var _step_in := true          # strikes step toward the foe; answers do not
var _home_set := false


func _process(delta: float) -> void:
	if not _home_set:
		_home = position
		_home_set = true
	var step := Vector3.ZERO
	if _strike != "":
		var r: Dictionary = _rows[_strike]
		if not _held:
			_strike_t += delta
		var f := int(_strike_t * float(r["fps"]))
		var n: int = r["frames"]
		if f >= n:
			_strike = ""
			_play(_stance)
		else:
			_show(_strike, f)
			# step in toward the foe through the strike and back out at the end
			var k := float(f) / float(maxi(1, n - 1))
			step = Vector3.ZERO if not _step_in else _toward * sin(k * PI) * (0.6 if kind == "disciple" else 0.9)
	elif _anim != "" and _rows.has(_anim):
		var r: Dictionary = _rows[_anim]
		_t += delta
		_show(_anim, int(_t * float(r["fps"])) % int(r["frames"]))
	if _go_t < _go_time:
		_go_t = minf(_go_time, _go_t + delta)
		var k := ease(_go_t / _go_time, 0.6)
		_home = _from.lerp(_goal, k) + Vector3(0, sin(k * PI) * _hop, 0)
	if out == "fled":
		_home -= _toward * delta * 2.5
	_recoil = _recoil.lerp(Vector3.ZERO, clampf(delta * 8.0, 0.0, 1.0))
	position = _home + step + _recoil
	_place_sword()
	_show_beast_wounds()
	if kind == "disciple":
		_bones = _joints.get(_cur_anim, [])
		_show_wounds()
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		for p in _parts:
			(p.material_override as ShaderMaterial).set_shader_parameter("flash", _flash * 2.0)


# ---------------------------------------------------------------- aiming with the mouse

## The opaque box of every frame of a beast's battle sheet, so the aim zones sit on the beast.
func _beast_bboxes(png: String, cell: Vector2) -> void:
	var img: Image = null
	if ResourceLoader.exists(png):
		var t = load(png)
		if t is Texture2D:
			img = t.get_image()
	elif FileAccess.file_exists(ProjectSettings.globalize_path(png)) or FileAccess.file_exists(png):
		img = Image.load_from_file(ProjectSettings.globalize_path(png))
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	for anim in _rows:
		var r: Dictionary = _rows[anim]
		var list: Array = []
		for f in int(r["frames"]):
			var sub := img.get_region(Rect2i(int(f * cell.x), int(int(r["row"]) * cell.y), int(cell.x), int(cell.y)))
			list.append(Rect2(sub.get_used_rect()))
		_bbox[anim] = list


## Where this fighter is on screen, for aiming: {"joints": {name: Vector2} (disciples), "px": screen
## pixels per sprite pixel, "rect": the art's box on screen, "front": +1 if it faces right}.
func aim_geometry(cam: Camera3D) -> Dictionary:
	if cam == null or _quad.is_empty():
		return {}
	var b := cam.global_transform.basis
	var right := b.x.normalized()
	var up := b.y.normalized()
	var fwd := -b.z.normalized()
	var px: float = _quad["px"]
	var o := global_position
	var s0 := cam.unproject_position(o)
	var s1 := cam.unproject_position(o + right * px)
	var out := {"px": s0.distance_to(s1)}
	var cell: Vector2 = _quad["cell"]
	var pivot: Vector2 = _quad["pivot"]
	var box := Rect2(Vector2.ZERO, cell)
	var bl: Array = _bbox.get(_cur_anim, [])
	if _cur_frame < bl.size() and (bl[_cur_frame] as Rect2).has_area():
		box = bl[_cur_frame]
	if kind == "beast" and side == "ally":
		box.position.x = cell.x - box.end.x      # the sheet is mirrored for the player's side
	if kind == "flat":
		var ar := _flat_art_rect()
		if ar.has_area():
			box = ar
	var a := cam.unproject_position(o + right * (box.position.x - pivot.x) * px + up * (pivot.y - box.position.y) * px)
	var c := cam.unproject_position(o + right * (box.end.x - pivot.x) * px + up * (pivot.y - box.end.y) * px)
	out["rect"] = Rect2(a, c - a).abs()
	out["front"] = (-1.0 if side == "enemy" else 1.0) if kind != "flat" or _beast == null else signf(float(_beast.get("face")) if _beast.get("face") != null else -1.0)
	var fr: Array = _joints.get(_cur_anim, [])
	if _cur_frame < fr.size():
		var js := {}
		var jd: Dictionary = fr[_cur_frame]
		for j in jd:
			var v: Array = jd[j]
			js[j] = cam.unproject_position(o + (right * float(v[0]) + up * float(v[1]) + fwd * float(v[2])) * px)
		out["joints"] = js
	return out


## A point on this fighter's art (cell pixels, as drawn on the sheet) on screen.
func cell_point(cam: Camera3D, p: Vector2) -> Vector2:
	if cam == null or _quad.is_empty():
		return Vector2(-1000, -1000)
	var b := cam.global_transform.basis
	var px: float = _quad["px"]
	var cell: Vector2 = _quad["cell"]
	var pivot: Vector2 = _quad["pivot"]
	if kind == "beast" and side == "ally":
		p.x = cell.x - p.x
	return cam.unproject_position(global_position + b.x.normalized() * (p.x - pivot.x) * px + b.y.normalized() * (pivot.y - p.y) * px)


## The flat beast's drawing pivot in its viewport (cell pixels).
func flat_pivot() -> Vector2:
	return _quad.get("pivot", Vector2.ZERO)


## A flat beast's sprite art, in its viewport's pixels (= cell pixels): every sprite it is drawn
## from; or, failing that, a box of a beast's usual size over its feet.
func _flat_art_rect() -> Rect2:
	if _beast == null or not is_instance_valid(_beast):
		return Rect2()
	var out := Rect2()
	var stack: Array = [_beast]
	while not stack.is_empty():
		var nd = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if nd is Sprite2D and nd.visible and nd.texture != null:
			var r: Rect2 = nd.get_global_transform() * nd.get_rect()
			out = r if not out.has_area() else out.merge(r)
		elif nd is AnimatedSprite2D and nd.visible and nd.sprite_frames != null:
			var t: Texture2D = nd.sprite_frames.get_frame_texture(nd.animation, nd.frame)
			if t != null:
				var sz := t.get_size()
				var r2 := Rect2(-sz * 0.5 if nd.centered else Vector2.ZERO, sz)
				r2 = nd.get_global_transform() * r2
				out = r2 if not out.has_area() else out.merge(r2)
	if out.has_area():
		return out
	var sf: float = float(_beast.get("scale_f")) if _beast.get("scale_f") != null else 1.0
	var at: Vector2 = _beast.get_global_transform().origin
	return Rect2(at + Vector2(-55, -70) * sf, Vector2(110, 85) * sf)


## The art's box on its sheet (cell pixels) and how it stands, for framing the camera:
## {box: Rect2, pivot, px}. Disciples: the middle of the cell (the sword can reach its edges).
func art_box() -> Dictionary:
	if _quad.is_empty():
		return {}
	var cell: Vector2 = _quad["cell"]
	var box := Rect2(Vector2(10, 2), Vector2(cell.x - 20, cell.y - 2)) if kind == "disciple" else Rect2(Vector2.ZERO, cell)
	if kind == "beast":
		var bl: Array = _bbox.get(_cur_anim, [])
		if _cur_frame < bl.size() and (bl[_cur_frame] as Rect2).has_area():
			box = bl[_cur_frame]
			if side == "ally":
				box.position.x = cell.x - box.end.x
	elif kind == "flat":
		var ar := _flat_art_rect()
		if ar.has_area():
			box = ar
	return {"box": box, "pivot": _quad["pivot"], "px": _quad["px"]}


func anatomical_region(cam: Camera3D, key: String) -> Dictionary:
	if kind != "flat" or _beast == null or not is_instance_valid(_beast):
		return {"supported":false}
	var art = _beast.get("_art")
	if art == null or not art.has_method("anatomical_region"):
		return {"supported":false}
	var region: Dictionary = art.anatomical_region(key)
	if region.get("supported",false) and region.rect.has_area():
		var box: Rect2 = region.rect
		var a := cell_point(cam,box.position)
		var b := cell_point(cam,box.end)
		region.rect = Rect2(a,b-a).abs()
	return region
