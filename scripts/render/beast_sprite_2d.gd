extends Node2D
## A Great Beast's layered sprite on the flat map: the same layers and palettes as the diorama
## (beast_look.gd), each a grey-index sheet recoloured by its palette row in a small shader.
## Also draws the beast's aura and element glow underneath, so beast.gd's own drawing (health
## bar, talismans, name) stays on top.

const BeastLook = preload("res://scripts/render/beast_look.gd")
const SpriteSheet = preload("res://scripts/render/sprite_sheet.gd")
const DiscipleLook = preload("res://scripts/render/disciple_look.gd")

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D palette : filter_nearest;
uniform int row = 0;
uniform float flash = 0.0;
uniform float alpha = 1.0;
uniform float dim = 0.0;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	if (t.a < 0.5) { discard; }
	int slot = int(floor(t.r * 255.0 / 16.0 + 0.01));
	vec4 c = texelFetch(palette, ivec2(slot, row), 0);
	// Palette alpha encodes glow (1 - a); fire and the like light themselves up.
	float glow = (1.0 - c.a) * (1.0 - dim);
	vec3 col = mix(c.rgb, c.rgb * 0.45, dim);
	col = mix(col, min(col * 1.9 + vec3(0.12, 0.08, 0.02), vec3(1.0)), glow);
	COLOR = vec4(mix(col, vec3(1.0, 0.96, 0.9), flash), alpha);
}
"""
## Where the sheet's feet sit relative to the beast's tile centre.
const FOOT := Vector2(0, 22)

static var _shader: Shader

var beast
var look: Dictionary = {}
var layers: Array = []     # {sprite: Sprite2D, part: Dictionary}
var facing := "right"
var frame := 0
var anim := "idle"
var _clock := 0.0


func setup(b) -> void:
	beast = b
	rebuild()


func rebuild() -> void:
	for l in layers:
		l["sprite"].queue_free()
	layers.clear()
	look = BeastLook.look_of(beast)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var bank: RefCounted = DiscipleLook.palettes()
	for lp in BeastLook.layers_of(look):
		var part: Dictionary = BeastLook.part(look["body"], lp[0])
		if part.is_empty():
			continue
		var sp := Sprite2D.new()
		sp.texture = part["index"]
		sp.centered = false
		sp.region_enabled = true
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("palette", bank.texture())
		m.set_shader_parameter("row", bank.row(lp[1]))
		sp.material = m
		add_child(sp)
		layers.append({"sprite": sp, "part": part})
	_refresh()


func _process(delta: float) -> void:
	if layers.is_empty() or beast == null:
		return
	var want: String = beast.facing4
	var af: Array = beast.anim_frame()
	if af[0] != anim:
		anim = af[0]
		frame = 0
		_clock = 0.0
	if int(af[1]) >= 0:
		frame = int(af[1])
	else:
		var info := SpriteSheet.cell_for(layers[0]["part"], anim, want, frame)
		var fps: float = info.get("fps", 3.0)
		_clock += delta
		if fps > 0.0 and _clock >= 1.0 / fps:
			_clock = 0.0
			frame += 1
	facing = want
	if FlatView.hidden:
		return
	_refresh()
	queue_redraw()


func _refresh() -> void:
	var s: float = look.get("scale", 1.0)
	scale = Vector2(s, s)
	var dead: bool = beast != null and beast.state == "slain"
	var flash: float = clampf(float(beast.hit_flash) * 4.0, 0.0, 0.8) if beast != null else 0.0
	for l in layers:
		var part: Dictionary = l["part"]
		var cell := SpriteSheet.cell_for(part, anim, facing, frame)
		if cell.is_empty():
			continue
		var sp: Sprite2D = l["sprite"]
		var r: Rect2 = cell["rect"]
		var size := Vector2(part["size"])
		sp.region_rect = Rect2(r.position * size, r.size * size)
		sp.flip_h = cell["flip"]
		var pivot := Vector2(part["layout"]["pivot"])
		if sp.flip_h:
			pivot.x = r.size.x * size.x - pivot.x
		sp.position = FOOT / s - pivot
		var m: ShaderMaterial = sp.material
		m.set_shader_parameter("flash", flash)
		m.set_shader_parameter("alpha", 0.55 if look.get("translucent", false) else 1.0)
		m.set_shader_parameter("dim", 1.0 if dead else 0.0)


## The aura and element glow, under the sprite (children draw over this).
func _draw() -> void:
	if beast == null or beast.state == "slain":
		return
	var s: float = look.get("scale", 1.0)
	var c := Vector2(0, FOOT.y / s - 26.0)
	if beast.aura.a > 0.0:
		draw_circle(c, 44.0 + sin(float(beast._t) * 3.0) * 3.0, beast.aura)
	if beast.glow.a > 0.0:
		draw_circle(c, 36.0, beast.glow)
