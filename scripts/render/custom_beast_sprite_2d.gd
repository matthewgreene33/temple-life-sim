extends Node2D
## A hand-made monster's sprite on the flat map: the frames the Monster Builder rendered with the
## real art generator (scripts/custom_monsters.gd), already in colour, so no palette shader.
## Placed like beast_sprite_2d.gd so both kinds of beast stand on their tile the same way.

const CustomMonsters = preload("res://scripts/custom_monsters.gd")
const FOOT := Vector2(0, 22)

var beast
var sheet: Dictionary = {}
var sprite: Sprite2D
var anim := "idle"
var frame := 0
var _clock := 0.0
var _injuries: Array = []


func setup(b) -> void:
	beast = b
	sheet = CustomMonsters.sheet(str(b.art_dir))
	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.region_enabled = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not sheet.is_empty():
		sprite.texture = sheet["texture"]
	add_child(sprite)
	_refresh()


func rebuild() -> void:
	_refresh_injuries()


## True when the sheet has rows drawn from this direction (older sheets have no "battle" row).
func has_facing(f: String) -> bool:
	if sheet.is_empty():
		return false
	for r in sheet["info"].get("rows", []):
		if r["facing"] == f:
			return true
	return false


func _process(delta: float) -> void:
	if beast == null or sheet.is_empty():
		return
	var af: Array = beast.anim_frame()
	if af[0] != anim:
		anim = af[0]
		frame = 0
		_clock = 0.0
	if int(af[1]) >= 0:
		var n: int = CustomMonsters.cell(sheet, anim, beast.facing4, 0)["frames"]
		frame = int(af[1]) * n / 6 if n != 6 else int(af[1])
	else:
		var fps: float = CustomMonsters.cell(sheet, anim, beast.facing4, frame)["fps"]
		_clock += delta * (beast.stride_rate() if anim=="move" else 1.0)
		if fps > 0.0 and _clock >= 1.0 / fps:
			_clock = 0.0
			frame += 1
	_refresh()
	queue_redraw()


func _refresh_injuries() -> void:
	if beast == null or sprite == null or sheet.is_empty():
		return
	var keys: Array = CustomMonsters.severed_keys(beast.parts)
	if keys != _injuries:
		_injuries = keys
		sprite.texture = CustomMonsters.injury_texture(str(beast.art_dir), keys)


func _refresh() -> void:
	_refresh_injuries()
	if sheet.is_empty():
		return
	var s: float = CustomMonsters.draw_scale(beast.base_id, float(beast.scale_f)) if beast != null else 1.0
	# the battle view is drawn turned to the left; a beast on the player's side is mirrored
	var flip: bool = beast != null and beast.battle_mirror and beast.facing4 == "battle"
	scale = Vector2(-s if flip else s, s)
	var c := CustomMonsters.cell(sheet, anim, beast.facing4 if beast != null else "down", frame)
	sprite.region_rect = c["rect"]
	var info: Dictionary = sheet["info"]
	sprite.position = FOOT / s - Vector2(info["pivot"][0], info["pivot"][1])
	var dead: bool = beast != null and beast.state == "slain"
	var flash: float = clampf(float(beast.hit_flash) * 4.0, 0.0, 0.8) if beast != null else 0.0
	var m := Color(1, 1, 1).lerp(Color(2.2, 2.0, 1.8), flash)
	if dead:
		m = Color(0.45, 0.45, 0.45)
	sprite.modulate = m


func _draw() -> void:
	if beast == null or beast.state == "slain":
		return
	var s: float = CustomMonsters.draw_scale(beast.base_id, float(beast.scale_f))
	var c := Vector2(0, FOOT.y / s - 26.0)
	if beast.aura.a > 0.0:
		draw_circle(c, 44.0 + sin(float(beast._t) * 3.0) * 3.0, beast.aura)
	if beast.glow.a > 0.0:
		draw_circle(c, 36.0, beast.glow)


func anatomical_region(key: String) -> Dictionary:
	if sprite == null or beast == null:
		return {"supported":false}
	var region: Dictionary = CustomMonsters.anatomical_region(str(beast.art_dir), anim, beast.facing4, frame, key)
	if region.get("supported",false) and region.rect.has_area():
		var box: Rect2 = region.rect
		box.position += sprite.get_rect().position
		region.rect = sprite.get_global_transform() * box
	return region
