extends Node2D
## The generated layered HD-2D disciple art (assets/generated/disciples) drawn in the 2D game.
## Each layer is a grey-index sprite recoloured by a palette row in a small shader, so the
## same parts serve every colour. Look comes from DiscipleLook (rank, gender, seed).

const DiscipleLook = preload("res://scripts/render/disciple_look.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D palette : filter_nearest;
uniform int row = 0;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	if (t.a < 0.5) { discard; }
	int slot = int(floor(t.r * 255.0 / 16.0 + 0.01));
	vec4 c = texelFetch(palette, ivec2(slot, row), 0);
	COLOR = vec4(c.rgb, 1.0);
}
"""

static var _shader: Shader

var disciple
var look: Dictionary = {}
var layers: Array = []     # {sprite, part}
var facing := "down"
var _last_pos := Vector2.ZERO
var _t := 0.0
var _moving_for := 0.0
var has_sword := false
var sword_layers: Array = []    # sprites shown only while the sword is sheathed on the back
var extras: Dictionary = {}     # what the look picked beyond the base parts (for inspection and tests)
## Shared attack animations (assets/generated/disciples/<body>/attacks/, built by
## assets/tools/build_attacks.py): 5 unarmed and 3 sword strikes on the same skeleton as every
## part, so whatever someone wears or carries follows the blow. Drawn facing right, mirrored left.
const UNARMED := ["punch", "palm", "kick", "sweep", "rising"]
const SWORD := ["slash", "thrust", "rising_cut"]
const ATTACK_FPS := 12.0
const ATTACK_PIVOT := Vector2(22, 60)
var attack := ""                # the attack playing now, or ""
var attack_t := 0.0
var attack_facing := "right"
var _attack_parts := {}         # part name -> attack sheet part ({} if missing)
var _dir := ""

const EPIC := ["famous", "alone, in winter", "dragon", "ghost", "flooded", "swordswoman", "hero", "general", "champion", "bandit", "army", "war", "magistrate", "capital"]
const HAIR_NATURAL := ["black", "black", "black", "blue_black", "dark_brown", "brown"]
const HAIR_UNUSUAL := ["chestnut", "auburn", "ginger", "copper", "dirty_blond", "golden", "ash_blond", "indigo_dye", "crimson_dye", "jade_dye", "plum_dye", "sky_dye", "rose_dye"]
const BLADES := ["jian", "dao", "liuye", "dadao", "dagger"]
const BLADE_MATS := ["steel", "bright_steel", "dark_iron", "bronze", "jade_blade", "black_iron"]
const HILTS := ["disc", "wing", "cloud", "ring"]
const HILT_METALS := ["brass", "iron", "bronze"]
const HILT_WRAPS := ["red_cord", "black_cord", "white_cord", "blue_cord", "leather"]
const TASSELS := ["short", "long", "bead"]
const SILKS := ["black", "blue", "gold", "jade", "purple", "red", "white"]


static func available() -> bool:
	return DiscipleLook.has_art()


func setup(d) -> void:
	disciple = d
	look = _look_for(d)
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
	# A procedurally combined sword, carried sheathed on the back until a fight draws it.
	has_sword = d.blade != null or rng.randf() < _sword_chance(d)
	if has_sword:
		var legendary: bool = d.blade != null
		var kind: String = pick.call(BLADES)
		var mat: String = "jade_blade" if legendary else pick.call(BLADE_MATS)
		var hilt: String = pick.call(HILTS)
		var tassel: String = pick.call(TASSELS)
		var silk: String = "gold" if legendary else pick.call(SILKS)
		extras["sword"] = "%s %s, %s hilt, %s %s tassel" % [mat.replace("_", " "), kind, hilt, silk, tassel]
		var before := layers.size()
		_add(bank, dir, "blade_" + kind, _first(bank, ["blade/" + mat, "blade/steel"]))
		_add(bank, dir, "hilt_" + hilt, _first(bank, ["hilt/%s/%s" % [pick.call(HILT_METALS), pick.call(HILT_WRAPS)], "hilt/brass/leather"]))
		_add(bank, dir, "tassel_" + tassel, _first(bank, ["tassel/" + silk]))
		for i in range(before, layers.size()):
			sword_layers.append(layers[i]["sprite"])
	_last_pos = d.position
	z_index = 0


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
	layers.append({"sprite": s, "part": part})


## Not everyone carries a sword: rare for ordinary disciples, likelier for Elders and the Prior,
## and for people whose backstory is epic or who already fight well.
func _sword_chance(d) -> float:
	var c := 0.05
	if d.role == "prior" or int(d.rank_level) >= 3:
		c = 0.8
	elif int(d.rank_level) == 2:
		c = 0.25
	var story := " ".join(PackedStringArray(d.backstory)).to_lower()
	for w in EPIC:
		if w in story:
			c += 0.35
			break
	if float(d.fighting) > 0.6:
		c += 0.15
	return minf(c, 0.95)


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
	var anim := "walk" if _moving_for > 0.0 else "idle"
	visible = not disciple.down
	if attack != "" and _draw_attack(delta):
		return
	for l in layers:
		var sp0: Sprite2D = l["sprite"]
		if sp0.texture != l["part"]["index"]:
			sp0.texture = l["part"]["index"]
		if not (sp0 in sword_layers):
			sp0.visible = true
	for sp in sword_layers:
		sp.visible = disciple.fight == null   # drawn swords are shown by the fight, sheathed ones ride the back
	var fade: float = 0.55 if disciple.asleep else 1.0
	modulate = Color(fade, fade, fade * 1.05, 1.0)
	for l in layers:
		var c: Dictionary = SpriteSheet.cell_for(l["part"], anim, facing, int(_t * (8.0 if anim == "walk" else 3.0)))
		if c.is_empty():
			continue
		var sz: Vector2i = l["part"]["size"]
		var r: Rect2 = c["rect"]
		var s: Sprite2D = l["sprite"]
		s.region_rect = Rect2(r.position.x * sz.x, r.position.y * sz.y, r.size.x * sz.x, r.size.y * sz.y)
		s.flip_h = c["flip"]
		s.position = Vector2(-16, -34)


static func has_attacks(body_dir: String) -> bool:
	return FileAccess.file_exists(body_dir.path_join("attacks/sheet.json"))


## Which attack animation fits a move: sword moves (or a drawn sword) use the sword strikes,
## kicks and sweeps their own, palms the palm strike, anything else a random unarmed one.
func attack_for(move: Dictionary, r: RandomNumberGenerator) -> String:
	var blade_move: bool = move.get("blade", false) or (has_sword and disciple != null and str(disciple.style.get("family", "")) == "sword")
	if blade_move and has_sword:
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
	var tx: float = target.position.x if target != null and is_instance_valid(target) else disciple.position.x + 1.0
	attack_facing = "right" if tx >= disciple.position.x else "left"
	facing = attack_facing
	return attack


func _attack_part(part_name: String) -> Dictionary:
	if not _attack_parts.has(part_name):
		_attack_parts[part_name] = SpriteSheet.load_part(_dir.path_join("attacks"), part_name) if FileAccess.file_exists(_dir.path_join("attacks/%s.png" % part_name)) else {}
	return _attack_parts[part_name]


func _draw_attack(delta: float) -> bool:
	attack_t += delta
	var frame := int(attack_t * ATTACK_FPS)
	if frame >= 5:
		attack = ""
		return false
	var sword_anim: bool = attack in SWORD
	for l in layers:
		var s: Sprite2D = l["sprite"]
		var part: Dictionary = _attack_part(l["part"]["name"])
		if part.is_empty():
			s.visible = false
			continue
		var c: Dictionary = SpriteSheet.cell_for(part, attack, attack_facing, frame)
		if c.is_empty():
			s.visible = false
			continue
		s.visible = sword_anim if s in sword_layers else true
		s.texture = part["index"]
		var sz: Vector2i = part["size"]
		var r: Rect2 = c["rect"]
		s.region_rect = Rect2(r.position.x * sz.x, r.position.y * sz.y, r.size.x * sz.x, r.size.y * sz.y)
		s.flip_h = c["flip"]
		var px: float = (64.0 - ATTACK_PIVOT.x) if c["flip"] else ATTACK_PIVOT.x
		s.position = Vector2(-px, 12.0 - ATTACK_PIVOT.y)
	return true


static func _first(bank: RefCounted, names: Array) -> String:
	for n in names:
		if bank.has(n):
			return n
	return names[names.size() - 1]
