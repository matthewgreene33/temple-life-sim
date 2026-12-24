extends Node3D
## A hand-made monster in the diorama: its rendered frames on an upright quad that turns to the
## camera, with a soft blob shadow. Same small interface diorama_view.gd uses for the layered
## sprites (facing, playing, tint, play, show_frame).

const CustomMonsters = preload("res://scripts/custom_monsters.gd")
const PIXELS_PER_UNIT := 32.0
const BLOB_SHADER := preload("res://shaders/hd2d/blob_shadow.gdshader")

var sheet: Dictionary = {}
var facing := "down"
var anim := "idle"
var frame := 0
var playing := true
var stride_rate := 1.0
var tint := Color(1, 1, 1, 1)
var sprite: Sprite3D
## The rows below the feet (a near leg, a haunch, a tail coming forward), laid on the floor in front.
## Upright they would be under it and cut off flat.
var foot: Sprite3D
var _flat := false           # the whole picture lies on the ground (lie_flat)
var _clock := 0.0
var _art := ""
var _injuries: Array = []


func setup(art: String, s: float) -> void:
	_art = art
	sheet = CustomMonsters.sheet(art)
	sprite = Sprite3D.new()
	sprite.centered = false
	sprite.region_enabled = true
	sprite.pixel_size = 1.0 / PIXELS_PER_UNIT
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = true
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	if not sheet.is_empty():
		sprite.texture = sheet["texture"]
		var info: Dictionary = sheet["info"]
		var c := Vector2(info["cell"][0], info["cell"][1])
		var p := Vector2(info["pivot"][0], info["pivot"][1])
		# Sprite3D's offset is in pixels from its bottom-left, y up.
		sprite.offset = Vector2(-p.x, -(c.y - p.y))
	add_child(sprite)
	foot = sprite.duplicate()
	foot.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	foot.rotation.x = -PI / 2.0
	foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	foot.visible = false
	add_child(foot)
	scale = Vector3.ONE * s
	var blob := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 0.9)
	q.orientation = PlaneMesh.FACE_Y
	blob.mesh = q
	var m := ShaderMaterial.new()
	m.shader = BLOB_SHADER
	blob.material_override = m
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blob.position = Vector3(0, 0.01, 0)
	add_child(blob)
	_refresh()


## Puts the picture flat on the ground, its top away from a camera at this yaw, stretched by
## `stretch` along the ground (diorama_view.gd, for serpents).
func lie_flat(camera_yaw: float, stretch: float, lift: float) -> void:
	rotation.y = deg_to_rad(camera_yaw)
	if sprite == null:
		return
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.rotation.x = -PI / 2.0
	sprite.scale = Vector3(1.0, stretch, 1.0)
	sprite.position.y = lift / maxf(scale.y, 0.01)
	_flat = true
	_refresh()


## Keeps an upright picture's rows below the feet on the floor, toward a camera at this yaw, where
## they look as drawn (stretched by `stretch`, as for lie_flat).
func stand(camera_yaw: float, stretch: float, lift: float) -> void:
	rotation.y = deg_to_rad(camera_yaw)
	if foot == null:
		return
	foot.scale = Vector3(1.0, stretch, 1.0)
	foot.position.y = lift / maxf(scale.y, 0.01)
	foot.visible = true
	_refresh()


func set_injuries(parts: Array) -> void:
	var keys: Array = CustomMonsters.severed_keys(parts)
	if keys != _injuries and sprite != null:
		_injuries = keys
		sprite.texture = CustomMonsters.injury_texture(_art, keys)


func play(anim_name: String, restart := false) -> void:
	playing = true
	if anim_name == anim and not restart:
		return
	anim = anim_name
	frame = 0
	_clock = 0.0
	_refresh()


func show_frame(anim_name: String, n: int) -> void:
	playing = false
	anim = anim_name
	var total: int = CustomMonsters.cell(sheet, anim, facing, 0)["frames"] if not sheet.is_empty() else 6
	frame = n * total / 6 if total != 6 else n
	_refresh()


func _process(delta: float) -> void:
	if sheet.is_empty():
		return
	if playing:
		var fps: float = CustomMonsters.cell(sheet, anim, facing, frame)["fps"]
		_clock += delta * (stride_rate if anim=="move" else 1.0)
		if fps > 0.0 and _clock >= 1.0 / fps:
			_clock = 0.0
			frame += 1
	_refresh()


func _refresh() -> void:
	if sheet.is_empty() or sprite == null:
		return
	var rect: Rect2 = CustomMonsters.cell(sheet, anim, facing, frame)["rect"]
	var info: Dictionary = sheet["info"]
	var pivot := Vector2(info["pivot"][0], info["pivot"][1])
	var below := rect.size.y - pivot.y
	# Standing with its foot laid out, the upright picture ends at the feet.
	if foot.visible and not _flat and below > 0.0:
		sprite.region_rect = Rect2(rect.position, Vector2(rect.size.x, pivot.y))
		sprite.offset = Vector2(-pivot.x, 0.0)
		foot.texture = sprite.texture
		foot.region_rect = Rect2(rect.position + Vector2(0.0, pivot.y), Vector2(rect.size.x, below))
		foot.offset = Vector2(-pivot.x, -below)
		foot.modulate = tint
	else:
		sprite.region_rect = rect
		sprite.offset = Vector2(-pivot.x, -below)
	sprite.modulate = tint
