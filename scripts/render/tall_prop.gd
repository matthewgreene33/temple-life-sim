extends Node2D
## A tall tileset object (a tree, a standing lantern) whose graphic rises into the tile above its
## own. It sorts by the bottom of its tile, so people standing north of it walk behind the top
## of the sprite and people south of it stand in front. The tile itself stays impassable.

const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")

var map
var tile := Vector2i.ZERO
var prop := "tree"
var object_name := "tree"


func setup(m, t: Vector2i, crop: String, obj: String) -> void:
	map = m
	tile = t
	prop = crop
	object_name = obj
	position = Vector2(t.x * m.TILE, (t.y + 1) * m.TILE)   # y-sort key: the bottom of the tile
	scale = Vector2(1.0, 1.0 / m.OBLIQUE_Y)   # stands upright against the camera tilt
	add_to_group("tall_props")


func _process(_delta: float) -> void:
	if map.objects.get(tile, "") != object_name:   # burned down, cut, or otherwise gone
		queue_free()


func _draw() -> void:
	if prop == "none":
		return
	if VectoraithTiles.PROPS.has(prop):
		VectoraithTiles.draw_prop(self, prop, Vector2(0, -map.TILE), Color.WHITE, float(map.TILE))
	else:
		VectoraithTiles.draw(self, prop, Vector2(0, -map.TILE))


## True if a click at `world` lands on this prop's picture (main.gd's click-to-inspect).
func hit(world: Vector2) -> bool:
	if prop == "none" or is_queued_for_deletion():
		return false
	var local := to_local(world)
	if VectoraithTiles.PROPS.has(prop):
		return VectoraithTiles.hits(VectoraithTiles.prop_rect(prop, Vector2(0, -map.TILE), float(map.TILE)), local)
	return VectoraithTiles.hits(VectoraithTiles.crop_rect(prop, Vector2(0, -map.TILE)), local)
