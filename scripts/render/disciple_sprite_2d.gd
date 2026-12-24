extends Node2D
## The generated layered HD-2D disciple art (assets/generated/disciples) drawn in the 2D game.
## Each layer is a grey-index sprite recoloured by a palette row in a small shader, so the
## same parts serve every colour. Look comes from DiscipleLook (rank, gender, seed).

const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const DisciplePortrait = preload("res://scripts/render/disciple_portrait.gd")
const SwordArt = preload("res://scripts/items/sword_art.gd")
const LimbCut = preload("res://scripts/render/limb_cut.gd")
const SwordSmith = preload("res://scripts/items/sword_smith.gd")

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D palette : filter_nearest;
uniform int row = 0;
uniform float flash = 0.0;
uniform sampler2D limb_mask : filter_nearest, hint_default_transparent;
uniform vec4 limb_cut = vec4(0.0);
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	if (t.a < 0.5) { discard; }
	float shade = 1.0;
	if (limb_cut != vec4(0.0)) {
		vec4 m = texture(limb_mask, UV);
		int limb = int(m.r * 255.0 / 50.0 + 0.5);
		if (m.a > 0.5 && limb > 0 && limb < 5 && limb_cut[limb - 1] > 0.5) {
			if (m.g < 0.5) { discard; }
			shade = 0.55;
		}
	}
	int slot = int(floor(t.r * 255.0 / 16.0 + 0.01));
	vec4 c = texelFetch(palette, ivec2(slot, row), 0);
	COLOR = vec4(mix(c.rgb * shade, vec3(1.0, 0.96, 0.9), flash), 1.0);
}
"""

static var _shader: Shader

var disciple
var look: Dictionary = {}
var _original_cloth := {}
var layers: Array = []     # {sprite, part, palette}
var _portraits := {}
var facing := "down"
var _last_pos := Vector2.ZERO
var _t := 0.0
var _moving_for := 0.0
var extras: Dictionary = {}     # what the look picked beyond the base parts (for inspection and tests)
## Shared attack animations (assets/generated/disciples/<body>/attacks/, built by
## assets/tools/build_attacks.py): 5 unarmed and 3 sword strikes on the same skeleton as every
## part, so whatever someone wears or carries follows the blow. Drawn facing right, mirrored left.
const UNARMED := ["punch", "palm", "kick", "sweep", "rising"]
const SWORD := ["slash", "thrust", "rising_cut"]
const ATTACK_FPS := 12.0
## How long each of the 5 attack frames is held: a quick wind-up, the blow lands on frame 3 and
## hangs there a beat (the hit-stop that sells it), then the recovery. Impact at 0.22 s.
const ATTACK_TIMES := [0.07, 0.07, 0.08, 0.2, 0.14]
## Training-yard stances drawn on the shared skeleton (build_attacks.py --training): held poses
## with a slow drill in them, facing down, left/right and up. FIST_GUARD is the bare-hand guard.
const TRAINING := ["horse", "bow", "empty"]
const FIST_GUARD := "fist_guard"
const DRILL_FPS := 2.2
var attack_target = null        # who the playing attack is aimed at (the attacker steps in to reach them)
var _recoil := Vector2.ZERO     # knockback from a blow, easing back to zero
var _flash := 0.0               # white hit flash, 0..1
var _limbs := Vector4.ZERO      # lost limbs, cut out by the shader
var _sheet_pose := false        # the current pose is drawn from sheet frames, not squashed
const ATTACK_PIVOT := Vector2(22, 60)
var attack := ""                # the attack playing now, or ""
var _sword_frame := {}          # {anim, frame, facing} while a made sword is drawn in an attack or stance frame
var attack_t := 0.0
var _dummy_t := 0.0             # time since the last strike at a wooden dummy
var attack_facing := "right"
var _attack_parts := {}         # part name -> attack sheet part ({} if missing)
var _dir := ""
var _back: Node2D               # the scabbard slung across the back: over the body seen from behind, under it from the front
var _props: Node2D              # tools in hand for the current activity (bowl, duster, broom...), drawn over the body
var pose := ""                  # the activity animation playing now (see ACT_POSE)

## Activity -> pose. Poses are code-driven motion of the whole layered sprite plus a prop in hand
## (no extra sprite-sheet frames needed).
const ACT_POSE := {"eat": "eat", "dust": "dust", "sweep": "sweep", "job": "sweep", "smash": "smash", "repair": "hammer",
	"pray": "pray", "incense": "pray", "kneel": "kneel", "meditate": "sit", "breathe": "sit", "listen": "sit", "lecture": "sit",
	"cook": "stir", "fetch_water": "bucket", "douse": "bucket", "copy": "write", "paint_talisman": "write", "study": "read", "read": "read",
	"chat": "talk", "chop": "chop", "garden": "hoe", "inspect": "look", "sweep_chimney": "sweep"}

const HAIR_NATURAL := ["black", "black", "black", "blue_black", "dark_brown", "brown"]
const HAIR_UNUSUAL := ["chestnut", "auburn", "ginger", "copper", "dirty_blond", "golden", "ash_blond", "indigo_dye", "crimson_dye", "jade_dye", "plum_dye", "sky_dye", "rose_dye"]
const SILKS := ["black", "blue", "gold", "jade", "purple", "red", "white"]


static func available() -> bool:
	return DiscipleLook.has_art()


func setup(d) -> void:
	disciple = d
	look = _look_for(d)
	_original_cloth = {"cloth":look.cloth,"sash":look.sash,"trim":look.trim}
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var bank: RefCounted = DiscipleLook.palettes()
	var dir := "%s/%s" % [DiscipleLook.ART_DIR, look["body"]]
	_dir = dir
	var skin := _first(bank, ["skin/%s/%s" % [look["skin"], look["eye"]], "skin/%s/dark" % look["skin"], "skin/warm/dark"])
	var hair := _first(bank, ["stubble/%s/%s" % [look["skin"], look["hair_col"]], skin]) if look["hair"] == "shaved" else _first(bank, ["hair/" + look["hair_col"], "hair/black"])
	var robe := _first(bank, ["cloth/" + look["cloth"], "cloth/outer_grey"])
	var sash := _first(bank, ["cloth/" + look["sash"], "cloth/hall_indigo"])
	var leg := _first(bank, ["cloth/undyed"])
	var shoe := _first(bank, ["shoes/" + look["shoe_col"], "shoes/black_cloth"])
	_add(bank, dir, "body", skin)
	_add(bank, dir, "legwear_" + look["legwear"], leg)
	_add(bank, dir, "shoes_" + look["shoes"], shoe)
	_add(bank, dir, "robe_" + look["robe"], robe)
	_add(bank, dir, "sash_knot", sash)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d.id) * 104729 + int(d.sim.season_seed)
	var pick := func(xs: Array): return xs[rng.randi() % xs.size()]
	var ordained: bool = look["hair"] == "shaved"
	if rng.randf() < 0.35:
		extras["gear"] = pick.call(["satchel", "gourd", "scroll_case"])
		_add(bank, dir, "gear_" + extras["gear"], _first(bank, ["gear/" + pick.call(["black", "blue_cloth", "brown", "green_cloth", "tan"])]))
	if ordained and rng.randf() < 0.5:
		extras["neck"] = "mala"
		_add(bank, dir, "neck_mala", _first(bank, ["beads/" + pick.call(["amber_beads", "black_wood", "bone", "jade_beads", "rosewood", "sandalwood"])]))
	elif not ordained and rng.randf() < 0.18:
		extras["neck"] = "scarf"
		_add(bank, dir, "neck_scarf", _first(bank, ["cloth/" + look["sash"]]))
	_add(bank, dir, "face_" + look["face"], skin)
	if rng.randf() < 0.1:
		extras["mark"] = pick.call(["scar", "plaster", "dot", "stripes"])
		_add(bank, dir, "mark_" + extras["mark"], _first(bank, ["mark/" + pick.call(["ink_blue", "scar_pink", "soot", "war_red", "white_paint"])]))
	if look["beard"] != "":
		_add(bank, dir, "beard_" + look["beard"], _first(bank, ["hair/" + look["hair_col"], "hair/black"]))
	_add(bank, dir, "hair_" + look["hair"], hair)
	if not ordained and rng.randf() < 0.3:
		extras["headwear"] = pick.call(["headband", "scholar_cap", "guan", "douli"])
		_add(bank, dir, "headwear_" + extras["headwear"], _first(bank, ["cap/" + pick.call(["black_cap", "brown_cap", "indigo_cap", "straw_hat", "white_cap"])]))
	if d.sister and rng.randf() < 0.5 or (not d.sister and rng.randf() < 0.06):
		extras["ornament"] = pick.call(["hairpin", "flower", "dangle", "bow"])
		var orn_pal: String = {"hairpin": "jewel/silver", "dangle": "jewel/jade", "bow": "tassel/" + pick.call(SILKS), "flower": "flower/" + pick.call(["red", "gold", "blue", "purple", "crimson_dye"])}[extras["ornament"]]
		_add(bank, dir, "ornament_" + extras["ornament"], _first(bank, [orn_pal, "jewel/brass"]))
	if rng.randf() < 0.2:
		extras["earring"] = pick.call(["stud", "drop", "long"])
		_add(bank, dir, "earring_" + extras["earring"], _first(bank, ["jewel/" + pick.call(["brass", "bronze", "jade", "silver"])]))
	_last_pos = d.position
	z_index = 0
	_props = Node2D.new()
	add_child(_props)
	_props.draw.connect(_draw_props)
	_back = Node2D.new()
	add_child(_back)
	move_child(_back, 0)   # drawn before the body layers: under them from the front
	_back.draw.connect(_draw_back)


## Reuse undyed cloth for the permanent base layer until it has its own art.
## The diorama also watches this look dictionary for changes.
func refresh_clothing() -> void:
	if _original_cloth.is_empty():
		return
	look.merge(_original_cloth,true)
	if disciple.clothing == "undergarments":
		look.merge({"cloth":"undyed","sash":"undyed","trim":""},true)
	elif disciple.clothing == "padded_robe":
		look.cloth = "hall_indigo"
	var bank = DiscipleLook.palettes()
	for layer in layers:
		var name: String = layer.part.name
		if name.begins_with("robe_") or name == "sash_knot":
			var cloth: String = look.sash if name == "sash_knot" else look.cloth
			layer.palette = _first(bank,["cloth/" + cloth,"cloth/undyed"])
			layer.sprite.material.set_shader_parameter("row",bank.row(layer.palette))
	_portraits.clear()


func _add(bank: RefCounted, dir: String, part_name: String, palette: String) -> void:
	var part: Dictionary = SpriteSheet.load_part(dir, part_name)
	if part.is_empty():
		return
	var s := Sprite2D.new()
	s.texture = part["index"]
	s.centered = false
	s.region_enabled = true
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("palette", bank.texture())
	mat.set_shader_parameter("row", bank.row(palette))
	s.material = mat
	add_child(s)
	layers.append({"sprite": s, "part": part, "palette": palette})


func get_portrait(expression: String) -> Texture2D:
	if not _portraits.has(expression):
		_portraits[expression] = DisciplePortrait.build(look, layers, expression)
	return _portraits[expression]


func _look_for(d) -> Dictionary:
	var rank := "outer"
	match int(d.rank_level):
		1:
			rank = "inner"
		2:
			rank = "core"
		3:
			rank = "elder"
	if d.role == "prior":
		rank = "abbot"
	var l: Dictionary = DiscipleLook.random_look(int(d.id) * 7919 + int(d.sim.season_seed), rank)
	var hrng := RandomNumberGenerator.new()
	hrng.seed = int(d.id) * 31337 + int(d.sim.season_seed)
	if rank != "elder" and rank != "abbot":
		# Mostly natural colours, now and then something striking or dyed.
		l["hair_col"] = HAIR_UNUSUAL[hrng.randi() % HAIR_UNUSUAL.size()] if hrng.randf() < 0.28 else HAIR_NATURAL[hrng.randi() % HAIR_NATURAL.size()]
	var o = d.get("look_override")
	if o is Dictionary and not o.is_empty():
		# Hand-made in the character maker (game_setup.gd): use exactly what was picked.
		for k in o.keys():
			l[k] = o[k]
		return l
	var want := "f" if d.sister else "m"
	var body: String = l["body"]
	if not body.ends_with("_" + want):
		l["body"] = body.substr(0, body.length() - 1) + want
		if want == "f":
			l["beard"] = ""
			if l["hair"] != "shaved":
				l["hair"] = ["twin_buns", "braid", "long", "ponytail", "topknot"][int(d.id) % 5]
		elif l["hair"] in ["twin_buns", "braid"]:
			l["hair"] = "topknot"
	return l


func _process(delta: float) -> void:
	if disciple == null or not is_instance_valid(disciple):
		return
	if FlatView.hidden:   # the diorama draws this person; nothing reads the flat sprite's pose
		_last_pos = disciple.position
		return
	_t += delta
	var move: Vector2 = disciple.position - _last_pos
	_last_pos = disciple.position
	var moving := move.length() > 0.05
	var player_facing := false
	var own = disciple.get("facing")   # the player character always knows which way they face
	if own is Vector2i and own != Vector2i.ZERO and disciple.get("controlled") == true:
		facing = "right" if own.x > 0 else ("left" if own.x < 0 else ("down" if own.y > 0 else "up"))
		moving = moving or disciple.is_stepping()
		move = Vector2.ZERO
		player_facing = true
	if moving:
		_moving_for = 0.25
		if player_facing:
			pass
		elif absf(move.x) > absf(move.y):
			facing = "right" if move.x > 0.0 else "left"
		else:
			facing = "down" if move.y > 0.0 else "up"
	else:
		_moving_for = maxf(0.0, _moving_for - delta)
	# Standing still doing something: turn to face it (the focus, the table, the wall, the opponent).
	if _moving_for <= 0.0 and disciple.has_method("face_point"):
		var fp = disciple.standing_face_point() if disciple.has_method("standing_face_point") else disciple.face_point()
		if fp != null:
			var v: Vector2 = fp - disciple.position
			if v.length() > 2.0:
				if absf(v.x) > absf(v.y):
					facing = "right" if v.x > 0.0 else "left"
				else:
					facing = "down" if v.y > 0.0 else "up"
	pose = "" if _moving_for > 0.0 or disciple.asleep else String(ACT_POSE.get(disciple.activity, ""))
	if _moving_for <= 0.0 and not disciple.asleep and disciple.activity == "train":
		pose = "stance_" + disciple.held_stance
		if str(disciple.get("train_kind")) == "dummy":
			_strike_dummy(delta)
	var in_bed: bool = disciple.asleep and disciple.activity == "sleep" and disciple.tile == disciple.bed_tile \
		and disciple.map != null and disciple.map.objects.get(disciple.tile) == "bed"
	if in_bed:
		facing = "down"
		pose = "bed_sleep"
	elif disciple.fight != null and _moving_for <= 0.0:
		pose = "fight"
	_sheet_pose = pose.begins_with("stance_") and has_attacks(_dir) and _attack_part("body").get("layout", {}).get("anims", {}).has(pose.substr(7))
	_apply_pose()
	_limbs = LimbCut.of(disciple)
	_recoil = _recoil.lerp(Vector2.ZERO, minf(1.0, delta * 7.0))
	_flash = maxf(0.0, _flash - delta * 5.0)
	position += _recoil
	for layer in layers:
		(layer["sprite"].material as ShaderMaterial).set_shader_parameter("flash", _flash)
	var anim := "walk" if _moving_for > 0.0 and not in_bed else "idle"
	visible = not disciple.down
	var fade: float = 0.82 if in_bed else (0.55 if disciple.asleep else 1.0)
	modulate = Color(fade, fade, fade * 1.05, 1.0)
	if not in_bed and attack != "" and _draw_attack(delta):
		return
	_sword_frame = {}
	if pose == "fight" and not _weapon_in_hand().is_empty() and has_attacks(_dir):
		# A drawn sword uses the guard sheet while the fighter waits for the next blow.
		var sf := facing if facing in ["left", "right"] else ("left" if facing == "up" else "right")
		if _pose_attack(STANCE, int(_t * 2.5) % 5, sf, true):
			return
	if pose == "fight" and _weapon_in_hand().is_empty() and has_attacks(_dir):
		# Bare hands: up on the toes in a fighting guard, facing the opponent.
		if _pose_attack(FIST_GUARD, int(_t * 4.0) % 5, _side_to_foe(), false):
			return
	if _sheet_pose:
		var stance := pose.substr(7)
		var ph := int(_t * DRILL_FPS + float(disciple.id) * 0.7) % 5
		if _pose_attack(stance, ph, facing, false):
			return
	# Also the fallback when a combat frame is unavailable. Restore the regular art
	# and keep the action's transform and props.
	for layer in layers:
		var part: Dictionary = layer["part"]
		var sprite: Sprite2D = layer["sprite"]
		var cell := SpriteSheet.cell_for(part, anim, facing, int(_t * (8.0 if anim == "walk" else 3.0)))
		sprite.visible = not cell.is_empty()
		if sprite.visible:
			_set_frame(sprite, part, cell, Vector2(-16, -34))


## Working the wooden dummy: a strike at it every second or so, toward the dummy's side.
func _strike_dummy(delta: float) -> void:
	if attack != "" or _dir == "" or not has_attacks(_dir):
		return
	_dummy_t += delta
	if _dummy_t < 1.1 + 0.2 * float(disciple.id % 3):
		return
	_dummy_t = 0.0
	attack = UNARMED[(int(_t * 7.0) + int(disciple.id)) % UNARMED.size()]
	attack_t = 0.0
	attack_target = null
	var fp = disciple.face_point() if disciple.has_method("face_point") else null
	attack_facing = "left" if fp != null and fp.x < disciple.position.x else "right"
	facing = attack_facing


## Left or right, whichever way the opponent is (fight frames are drawn side-on).
func _side_to_foe() -> String:
	if facing in ["left", "right"]:
		return facing
	var fp = disciple.face_point() if disciple.has_method("face_point") else null
	if fp != null and absf(fp.x - disciple.position.x) > 0.5:
		return "right" if fp.x > disciple.position.x else "left"
	return "right"


## A blow landed on this person: knocked back away from the attacker, a white flash.
func react_hit(from_x: float, strength: float) -> void:
	var away := 1.0 if disciple.position.x >= from_x else -1.0
	_recoil = Vector2(away * lerpf(3.0, 9.0, clampf(strength, 0.0, 1.0)), 0)
	_flash = 1.0


## A blow missed: a quick hop back (dodge) or a small shove (block, parry).
func react_miss(from_x: float, how: String) -> void:
	var away := 1.0 if disciple.position.x >= from_x else -1.0
	_recoil = Vector2(away * (6.0 if how == "dodge" else 2.5), -3.0 if how == "dodge" else 0.0)


static func has_attacks(body_dir: String) -> bool:
	var dir := body_dir.path_join("attacks")
	return FileAccess.file_exists(dir.path_join("sheet.json")) and _has_texture(dir.path_join("body.png"))


static func _has_texture(path: String) -> bool:
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)


## Which attack animation fits a move: sword moves (or a drawn sword) use the sword strikes,
## kicks and sweeps their own, palms the palm strike, anything else a random unarmed one.
func attack_for(move: Dictionary, r: RandomNumberGenerator) -> String:
	var armed: bool = not _weapon_in_hand().is_empty()
	var blade_move: bool = move.get("blade", false) or (armed and disciple != null and str(disciple.style.get("family", "")) == "sword")
	if blade_move and armed:
		return SWORD[r.randi() % SWORD.size()]
	var words := (str(move.get("name", "")) + " " + str(move.get("verb", ""))).to_lower()
	if move.get("effect", "") == "sweep" or "sweep" in words:
		return "sweep"
	if "kick" in words or "leg" in words or "heel" in words:
		return "kick"
	if "palm" in words or "push" in words:
		return "palm"
	if "rising" in words or "upper" in words or "elbow" in words:
		return "rising"
	return UNARMED[r.randi() % UNARMED.size()]


## Play one strike toward a target. Returns the animation chosen ("" when there is no attack art).
func play_attack(target, move: Dictionary, r: RandomNumberGenerator) -> String:
	if _dir == "" or not has_attacks(_dir):
		return ""
	attack = attack_for(move, r)
	attack_t = 0.0
	attack_target = target
	var tx: float = target.position.x if target != null and is_instance_valid(target) else disciple.position.x + 1.0
	attack_facing = "right" if tx >= disciple.position.x else "left"
	facing = attack_facing
	return attack


func _attack_part(part_name: String) -> Dictionary:
	if not _attack_parts.has(part_name):
		var dir := _dir.path_join("attacks")
		_attack_parts[part_name] = SpriteSheet.load_part(dir, part_name) if _has_texture(dir.path_join(part_name + ".png")) else {}
	return _attack_parts[part_name]


func _draw_attack(delta: float) -> bool:
	attack_t += delta
	var frame := 0
	var acc := 0.0
	while frame < ATTACK_TIMES.size() and attack_t >= acc + float(ATTACK_TIMES[frame]):
		acc += float(ATTACK_TIMES[frame])
		frame += 1
	if frame < 5 and _pose_attack(attack, frame, attack_facing, attack in SWORD):
		position += Vector2(_step_in(attack_t), 0)
		return true
	attack = ""
	_sword_frame = {}
	return false


## How far the attacker has stepped toward the target this far into the strike: in fast,
## held while the blow lands, back out on the recovery. Closes most of the gap, never all of it.
func _step_in(t: float) -> float:
	if attack_target == null or not is_instance_valid(attack_target):
		return 0.0
	var gap: float = absf(attack_target.position.x - disciple.position.x)
	var reach := 36.0 if attack in SWORD else 27.0   # the lunge pose itself reaches ~10 px past the feet
	var d := maxf(0.0, gap - reach)
	var total := 0.0
	for x in ATTACK_TIMES:
		total += float(x)
	var hit_at := float(ATTACK_TIMES[0] + ATTACK_TIMES[1] + ATTACK_TIMES[2])
	var k := 0.0
	if t < hit_at:
		k = ease(t / hit_at, 0.5)
	elif t < total - float(ATTACK_TIMES[4]) * 0.5:
		k = 1.0
	else:
		k = clampf((total - t) / (float(ATTACK_TIMES[4]) * 0.5), 0.0, 1.0)
	return d * k * (1.0 if attack_facing == "right" else -1.0)


## Check the body and robe before changing the sprite. A missing sheet or row
## leaves the regular pose intact rather than hiding the person.
func _pose_attack(anim: String, frame: int, face: String, sword_anim: bool) -> bool:
	var frames: Array = []
	var has_body := false
	for layer in layers:
		var name: String = layer["part"]["name"]
		var part := _attack_part(name)
		var cell := {}
		if not part.is_empty() and part["layout"]["anims"].has(anim):
			cell = SpriteSheet.cell_for(part, anim, face, frame)
			if not cell.is_empty() and not Rect2(Vector2.ZERO, Vector2.ONE).grow(0.0001).encloses(cell["rect"]):
				cell = {}
		if cell.is_empty() and (name == "body" or name.begins_with("robe_")):
			return false
		has_body = has_body or name == "body"
		frames.append({"sprite": layer["sprite"], "part": part, "cell": cell})
	if not has_body:
		return false

	_sword_frame = {"anim": anim, "frame": frame, "facing": face} if sword_anim and not _weapon_in_hand().is_empty() else {}
	_props.z_index = 1
	_props.queue_redraw()
	for entry in frames:
		var sprite: Sprite2D = entry["sprite"]
		var cell: Dictionary = entry["cell"]
		sprite.visible = not cell.is_empty()
		if sprite.visible:
			var px := (64.0 - ATTACK_PIVOT.x) if cell["flip"] else ATTACK_PIVOT.x
			_set_frame(sprite, entry["part"], cell, Vector2(-px, 12.0 - ATTACK_PIVOT.y))
	return true


func _set_frame(sprite: Sprite2D, part: Dictionary, cell: Dictionary, offset: Vector2) -> void:
	var tex: Texture2D = part["index"]
	if sprite.texture != tex:
		sprite.texture = tex
	var sz: Vector2i = part["size"]
	var rect: Rect2 = cell["rect"]
	sprite.region_rect = Rect2(rect.position * Vector2(sz), rect.size * Vector2(sz))
	sprite.flip_h = cell["flip"]
	sprite.position = offset
	var mat := sprite.material as ShaderMaterial
	mat.set_shader_parameter("limb_cut", _limbs)
	if _limbs != Vector4.ZERO:
		# The attack sheets are laid out differently, so they have their own mask.
		mat.set_shader_parameter("limb_mask", LimbCut.mask(_dir.path_join("attacks") if is_same(part, _attack_parts.get(part["name"])) else _dir))


## Only a real item in the hand can choose a sword attack.
func _weapon_in_hand() -> Dictionary:
	var sim = disciple.get("sim") if disciple != null else null
	if sim != null and sim.get("gear") != null and sim.gear.holds_sword(disciple):
		return sim.gear.hand_of(disciple)
	return {}


## Where the hand is on each frame of each sword attack, found from the sheet's hilt layer
## (cell pixels, facing right). Cached per body.
static var _grips := {}


func _grip_at(anim: String, frame: int) -> Vector2:
	if not _grips.has(_dir):
		var out := {}
		var sheet = JSON.parse_string(FileAccess.get_file_as_string(_dir.path_join("attacks/sheet.json")))
		var tex := SpriteSheet._load_tex(_dir.path_join("attacks/hilt_disc.png"))
		var img: Image = tex.get_image() if tex != null else null
		if sheet is Dictionary and img != null:
			if img.is_compressed():
				img.decompress()
			var cell: Array = sheet.get("cell", [64, 64])
			var rows: Array = sheet.get("rows", [])
			for r in rows.size():
				var a: String = rows[r]["anim"]
				if not (a in SWORD or a == STANCE):
					continue
				var pts: Array = []
				for f in int(rows[r]["frames"]):
					var sum := Vector2.ZERO
					var n := 0
					for y in int(cell[1]):
						for x in int(cell[0]):
							var px := Vector2i(f * int(cell[0]) + x, r * int(cell[1]) + y)
							if px.x < img.get_width() and px.y < img.get_height() and img.get_pixelv(px).a > 0.5:
								sum += Vector2(x, y)
								n += 1
					pts.append(sum / n if n > 0 else Vector2(ATTACK_PIVOT.x + 10, ATTACK_PIVOT.y - 20))
				out[a] = pts
		_grips[_dir] = out
	var g: Array = _grips[_dir].get(anim, [])
	return g[frame] if frame < g.size() else Vector2(ATTACK_PIVOT.x + 10, ATTACK_PIVOT.y - 20)


## The blade's angle on each sword frame (degrees: 0 points up, 90 ahead), the keyframes of
## assets/tools/disciple.py that drew the sheet.
const BLADE_DEG := {"slash": [-40, 20, 105, 140, 40], "thrust": [90, 90, 90, 92, 60], "rising_cut": [150, 95, 25, -10, 40], "guard": [42, 43, 44, 43, 42]}
const STANCE := "guard"   # one leg back, both hands on the hilt, blade tilted up


func _draw_held_sword() -> void:
	var f: Dictionary = _sword_frame
	var sword := _weapon_in_hand()
	if f.is_empty() or sword.is_empty():
		return
	var spec: Dictionary = sword.get("spec", {})
	var cellp := _grip_at(f["anim"], int(f["frame"]))
	var deg: float = float(BLADE_DEG.get(f["anim"], [90, 90, 90, 90, 90])[int(f["frame"])])
	var ang := deg_to_rad(deg - 90.0)
	var at := Vector2(cellp.x - ATTACK_PIVOT.x, cellp.y + 12.0 - ATTACK_PIVOT.y)
	if f["facing"] == "left":
		at.x = -at.x
		ang = PI - ang
	var dir := Vector2(cos(ang), sin(ang))
	if spec.is_empty():
		disciple.sim.gear.draw_item(_props, sword["kind"], at, ang)
	else:
		SwordSmith.draw_bare(_props, spec, at + dir * 1.5, ang, _t, 1.15)


static func _first(bank: RefCounted, names: Array) -> String:
	for n in names:
		if bank.has(n):
			return n
	return names[names.size() - 1]


# ---------------------------------------------------------------- activity poses

func _face_dir() -> Vector2:
	match facing:
		"left":
			return Vector2(-1, 0)
		"right":
			return Vector2(1, 0)
		"up":
			return Vector2(0, -1)
	return Vector2(0, 1)


## Moves, squashes and tilts the whole sprite for the current pose.
func _apply_pose() -> void:
	var dv := _face_dir()
	var off := Vector2.ZERO
	var sc := Vector2.ONE
	var rot := 0.0
	var ph: float = _t + float(disciple.id) * 0.37
	match pose:
		"bed_sleep":
			# The feet are the sprite's origin. Turn the pillow end to the left and keep the body above the coffer.
			off = disciple.map.tile_center(disciple.tile) - disciple.position + Vector2(10, -5)
			sc = Vector2(0.63, 0.74)
			rot = -PI * 0.5
		"eat":
			off.y = absf(sin(ph * 3.0)) * 1.5                  # dipping to the bowl
		"dust":
			off.x = sin(ph * 6.0) * 2.0
		"sweep", "hoe":
			rot = sin(ph * 4.0) * 0.05
			off.x = sin(ph * 4.0) * 1.5
		"smash":
			var c := fposmod(ph * 1.6, 1.0)                   # wind up, then lunge into it
			var lunge := (-0.4 * sin(c / 0.6 * PI)) if c < 0.6 else sin((c - 0.6) / 0.4 * PI) * 1.0
			off = dv * lunge * 6.0
			rot = dv.x * lunge * 0.12
		"hammer", "chop":
			off.y = maxf(0.0, sin(ph * 7.0)) * 1.5
		"pray":
			var bow := (sin(ph * 0.9) * 0.5 + 0.5)
			sc.y = 1.0 - 0.07 * bow
			off.y = 2.0 * bow
		"kneel":
			sc.y = 0.82
			off.y = 4.0
		"sit":
			sc.y = 0.8 + 0.015 * sin(ph * 1.2)              # seated, breathing
			off.y = 5.0
		"stir":
			off.x = sin(ph * 3.0) * 1.0
		"write", "read":
			off.y = 1.0 + sin(ph * 0.7) * 0.5
		"talk":
			off.y = -absf(sin(ph * 5.0)) * 1.0 if fposmod(ph, 3.0) < 1.2 else 0.0
		"look":
			rot = sin(ph * 0.8) * 0.04
		"stance_horse", "stance_bow", "stance_empty" when _sheet_pose:
			pass   # drawn from the stance sheet
		"stance_horse":
			sc = Vector2(1.28, 0.77)
			off.y = 5.0
		"stance_bow":
			sc = Vector2(1.15, 0.9)
			var side := signf(dv.x) if dv.x != 0.0 else 1.0
			off.x = side * 4.0
			rot = side * 0.20
		"stance_empty":
			sc = Vector2(0.82, 1.03)
			off.x = -4.0 if dv.x >= 0.0 else 4.0
			rot = -0.08 if dv.x >= 0.0 else 0.08
		"fight":
			off = dv * maxf(0.0, sin(ph * 5.0)) * 3.0
	if pose.begins_with("stance_") and disciple.activity == "train":
		match str(disciple.get("train_kind")):
			"posts":
				off.y -= 5.0 + absf(sin(ph * 1.3)) * 1.0      # up on a post, wavering
			"stones":
				off.y -= absf(sin(ph * 2.2)) * 2.0           # heaving the weight up
	position = off
	scale = sc
	rotation = rot
	if _props != null:
		_props.visible = pose != "bed_sleep"
		_props.z_index = -1 if facing == "up" else 1
		if not FlatView.hidden:
			_props.queue_redraw()
	if _back != null:
		_back.visible = pose != "bed_sleep"
		_back.z_index = 1 if facing == "up" else 0
		if not FlatView.hidden:
			_back.queue_redraw()


## The hand position for the facing direction, relative to the feet.
func _hand() -> Vector2:
	match facing:
		"left":
			return Vector2(-9, -15)
		"right":
			return Vector2(9, -15)
		"up":
			return Vector2(7, -17)
	return Vector2(-7, -14)


func _draw_props() -> void:
	if not _sword_frame.is_empty():
		_draw_held_sword()
		return
	_draw_gear()
	if pose == "":
		return
	var p := _props
	var h := _hand()
	var dv := _face_dir()
	var ph: float = _t + float(disciple.id) * 0.37
	match pose:
		"eat":
			p.draw_rect(Rect2(h + Vector2(-4, 2), Vector2(8, 4)), Color(0.85, 0.82, 0.75))     # bowl
			p.draw_rect(Rect2(h + Vector2(-3, 1), Vector2(6, 1)), Color(0.95, 0.95, 0.9))      # rice
			var up := absf(sin(ph * 3.0))
			p.draw_line(h + Vector2(1, 2), h + Vector2(3, -6 - 4 * up), Color(0.5, 0.32, 0.15), 1.0)   # chopsticks to the mouth
			p.draw_line(h + Vector2(2, 2), h + Vector2(4, -6 - 4 * up), Color(0.5, 0.32, 0.15), 1.0)
		"dust":
			var a := sin(ph * 6.0) * 0.8
			var tip := h + Vector2(cos(a - 1.2), sin(a - 1.2)) * 10.0 + dv * 4.0
			p.draw_line(h, tip, Color(0.45, 0.3, 0.15), 1.5)
			p.draw_circle(tip, 3.0, Color(0.95, 0.85, 0.6))                                    # feather duster
			if fposmod(ph * 2.0, 1.0) < 0.3:
				p.draw_circle(tip + Vector2(3, -2), 1.0, Color(0.8, 0.78, 0.7, 0.6))             # dust motes
		"sweep", "hoe":
			var sw := sin(ph * 4.0) * 5.0
			var base := Vector2(h.x + sw + dv.x * 6.0, 0)
			p.draw_line(h, base + Vector2(0, -2), Color(0.5, 0.35, 0.18), 1.5)
			if pose == "sweep":
				p.draw_rect(Rect2(base + Vector2(-4, -3), Vector2(8, 3)), Color(0.8, 0.7, 0.35))   # broom head
			else:
				p.draw_rect(Rect2(base + Vector2(-3, -2), Vector2(6, 2)), Color(0.5, 0.5, 0.5))
		"smash":
			var c := fposmod(ph * 1.6, 1.0)
			if c > 0.6 and c < 0.8:
				var hit := dv * 14.0 + Vector2(0, -12)
				for k in 5:
					var a2 := float(k) * 1.3 + ph
					p.draw_rect(Rect2(hit + Vector2(cos(a2), sin(a2)) * (3.0 + 6.0 * (c - 0.6) * 5.0), Vector2(2, 2)), Color(0.6, 0.5, 0.4))
				p.draw_arc(hit, 4.0 + (c - 0.6) * 20.0, 0, TAU, 12, Color(1, 0.95, 0.8, 0.7), 1.5)
		"hammer", "chop":
			var sw2 := maxf(0.0, sin(ph * 7.0))
			var head := h + Vector2(dv.x * 6.0, -6.0 * sw2 + 2.0)
			p.draw_line(h, head, Color(0.45, 0.3, 0.15), 1.5)
			p.draw_rect(Rect2(head + Vector2(-2, -2), Vector2(5, 3)), Color(0.4, 0.4, 0.45) if pose == "hammer" else Color(0.6, 0.62, 0.66))
		"pray":
			p.draw_rect(Rect2(Vector2(-2, -19), Vector2(4, 5)), Color(0.9, 0.75, 0.55))          # palms together
			if disciple.activity == "incense":
				p.draw_line(h, h + Vector2(0, -10), Color(0.75, 0.55, 0.3), 1.0)
				p.draw_circle(h + Vector2(0, -10), 1.2, Color(1.0, 0.45, 0.2))
		"stir":
			var a3 := ph * 3.0
			p.draw_line(h, h + Vector2(cos(a3) * 4.0, 6 + sin(a3) * 2.0), Color(0.55, 0.38, 0.2), 1.5)
		"bucket":
			p.draw_rect(Rect2(h + Vector2(-3, 2), Vector2(6, 6)), Color(0.5, 0.36, 0.2))
			p.draw_rect(Rect2(h + Vector2(-3, 2), Vector2(6, 1)), Color(0.4, 0.6, 0.85))
		"write":
			p.draw_rect(Rect2(h + Vector2(-6, 2), Vector2(12, 4)), Color(0.95, 0.92, 0.82))      # paper
			p.draw_line(h + Vector2(sin(ph * 4.0) * 3.0, 3), h + Vector2(sin(ph * 4.0) * 3.0 + 2, -4), Color(0.15, 0.1, 0.08), 1.0)
		"read":
			p.draw_rect(Rect2(h + Vector2(-5, -1), Vector2(10, 6)), Color(0.9, 0.85, 0.7))
			p.draw_line(h + Vector2(0, -1), h + Vector2(0, 5), Color(0.55, 0.4, 0.25), 1.0)
		"look":
			if fposmod(ph, 2.5) < 0.8:
				p.draw_line(h, h + dv * 8.0 + Vector2(0, -3), Color(0.9, 0.8, 0.65), 1.5)            # a finger along the shelf


## What they carry (scripts/items/gear.gd): the thing in their hand (the scabbard is _draw_back).
func _draw_gear() -> void:
	var sim = disciple.get("sim")
	if sim == null or sim.get("gear") == null or disciple.get("dead"):
		return
	_draw_hand(sim.gear)


## The scabbard across the back. From behind it lies over the robe, hilt over the right shoulder;
## from the front it is under the body, so only the hilt, the tassel and the tip show.
func _draw_back() -> void:
	var sim = disciple.get("sim")
	if sim == null or sim.get("gear") == null or disciple.get("dead"):
		return
	var sc = sim.gear.scabbard_of(disciple)
	if sc == null:
		return
	var a := Vector2(-11, -21)  # the mouth: the hilt pokes out over the shoulder
	var b := Vector2(10, -1)    # the tip, by the far hip
	match facing:
		"up":
			a = Vector2(7, -24)   # seen from behind: the hilt just over the shoulder blade, the sheath down the back
			b = Vector2(-7, 1)
		"left":
			a = Vector2(3, -31)
			b = Vector2(8, -4)
		"right":
			a = Vector2(-3, -31)
			b = Vector2(-8, -4)
	var sw = sc["sword"]
	var sword_spec: Dictionary = sw.get("spec", {}) if sw != null else {}
	var scabbard_spec: Dictionary = sc["item"].get("spec", sword_spec)
	if scabbard_spec.is_empty():
		_back.draw_line(a, b, Color(0.30, 0.16, 0.10), 2.5)
	else:
		SwordSmith.draw_sheathed(_back, scabbard_spec, a, b, _t, false, 1.3)
	if not sword_spec.is_empty():
		SwordArt.draw_sword(_back, sword_spec, a, (b - a).angle(), 1.3, _t, true)
	elif sw != null:
		_back.draw_line(a, a + (a - b).normalized() * 5.0, Color(0.35, 0.2, 0.12), 2.0)   # the hilt over the shoulder
		_back.draw_circle(a, 1.5, Color(0.7, 0.55, 0.2))


func _draw_hand(g) -> void:
	var h = g.hand_of(disciple)
	if h == null:
		return
	if pose == "fight":
		g.draw_item(_props, h["kind"], _hand() + Vector2(0, 2), _face_dir().angle(), h.get("spec", {}))
	elif pose == "":   # an activity pose draws its own tool
		var ang := -1.2 if facing != "left" else -1.94
		g.draw_item(_props, h["kind"], _hand() + Vector2(0, 2), ang, h.get("spec", {}))

