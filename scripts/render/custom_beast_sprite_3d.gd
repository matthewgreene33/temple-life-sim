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
	sprite.region_rect = CustomMonsters.cell(sheet, anim, facing, frame)["rect"]
	sprite.modulate = tint
