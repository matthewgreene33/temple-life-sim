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
