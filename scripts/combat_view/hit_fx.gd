extends Sprite2D
## One pixelfx hit effect (assets/generated/fx/, rendered by assets/tools/build_fx.sh from
## https://github.com/patch-gg/pixelfx, MIT). Plays once at the spot of the blow, then frees itself.
## Long effects (acid, life-steal) are cut short with a fade so a beat never outstays the blow.

const DIR := "res://assets/generated/fx"
const MAX_TIME := 1.1

static var _cache := {}   # name -> {tex, meta} or {} when missing

var _meta: Dictionary = {}
var _t := 0.0


static func load_fx(fx_name: String) -> Dictionary:
	if _cache.has(fx_name):
		return _cache[fx_name]
	var out := {}
	var json_path := "%s/%s.json" % [DIR, fx_name]
	if FileAccess.file_exists(json_path):
		var meta = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		var tex: Texture2D = null
		var png := "%s/%s.png" % [DIR, fx_name]
		if ResourceLoader.exists(png):
			tex = load(png)
		elif FileAccess.file_exists(png):
			tex = ImageTexture.create_from_image(Image.load_from_file(png))
		if meta is Dictionary and tex != null:
			out = {"tex": tex, "meta": meta}
	_cache[fx_name] = out
	return out


## Returns null when the effect is missing (the view then just skips it).
static func spawn(parent: Node, fx_name: String, at: Vector2, flip: bool, upright: float):
	var d := load_fx(fx_name)
	if d.is_empty():
		return null
	var s = load("res://scripts/combat_view/hit_fx.gd").new()
	s._meta = d["meta"]
	s.texture = d["tex"]
	var cols := int(s._meta["columns"])
	var n := int(s._meta["frames"])
	s.hframes = cols
	s.vframes = int(ceil(float(n) / float(cols)))
	s.centered = false
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var pivot: Array = s._meta["pivot"]
	var size: Array = s._meta["size"]
	s.flip_h = flip
	s.offset = Vector2(-(float(size[0]) - float(pivot[0])) if flip else -float(pivot[0]), -float(pivot[1]))
	s.position = at
	s.scale = Vector2(1.0, upright)
	s.z_index = 20
	parent.add_child(s)
	return s


func _process(delta: float) -> void:
	_t += delta
	var n := int(_meta["frames"])
	var f := int(_t * float(_meta["fps"]))
	if f >= n or _t > MAX_TIME:
		queue_free()
		return
	frame = f
	if _t > MAX_TIME - 0.3:
		modulate.a = clampf((MAX_TIME - _t) / 0.3, 0.0, 1.0)
