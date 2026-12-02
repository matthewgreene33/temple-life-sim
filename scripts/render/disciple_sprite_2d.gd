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
	_add(bank, dir, "face_" + look["face"], skin)
	if look["beard"] != "":
		_add(bank, dir, "beard_" + look["beard"], _first(bank, ["hair/" + look["hair_col"], "hair/black"]))
	_add(bank, dir, "hair_" + look["hair"], hair)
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
	if moving:
		_moving_for = 0.25
		if absf(move.x) > absf(move.y):
			facing = "right" if move.x > 0.0 else "left"
		else:
			facing = "down" if move.y > 0.0 else "up"
	else:
		_moving_for = maxf(0.0, _moving_for - delta)
	var anim := "walk" if _moving_for > 0.0 else "idle"
	visible = not disciple.down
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


static func _first(bank: RefCounted, names: Array) -> String:
	for n in names:
		if bank.has(n):
			return n
	return names[names.size() - 1]
