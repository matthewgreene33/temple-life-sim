extends Node2D
## A tall tileset object (a tree, a standing lantern) whose graphic rises into the tile above its
## own. It sorts by the bottom of its tile, so people standing north of it walk behind the top
## of the sprite and people south of it stand in front. The tile itself stays impassable.

const VectoraithTiles = preload("res://scripts/render/vectoraith_tiles.gd")
const FigureClearance = preload("res://scripts/render/figure_clearance.gd")
const WALKER_ALPHA := 0.24

var map
var tile := Vector2i.ZERO
var prop := "tree"
var object_name := "tree"
var _joined := false


func setup(m, t: Vector2i, crop: String, obj: String) -> void:
	map = m
	tile = t
	prop = crop
	object_name = obj
	position = Vector2(t.x * m.TILE, (t.y + 1) * m.TILE)   # y-sort key: the bottom of the tile
	scale = Vector2(1.0, 1.0 / m.OBLIQUE_Y)   # stands upright against the camera tilt
	_joined = _lantern_joined()
	add_to_group("tall_props")


func _process(delta: float) -> void:
	if map.moved.has(tile) and map.objects.get(map.moved[tile], "") == object_name:      # kicked across the yard
		remove_from_group("tall_props")
		setup(map, map.moved[tile], prop, object_name)
	if map.objects.get(tile, "") != object_name:   # burned down, cut, or otherwise gone
		queue_free()
		return
	if FlatView.hidden:
		return
	var home = get_parent().get("structures")
	visible = home == null or not home.is_broken(tile)
	var joined := _lantern_joined()
	if joined != _joined:
		_joined = joined
		queue_redraw()
	var target_alpha := WALKER_ALPHA if _in_front_of_walker() else 1.0
	self_modulate.a = minf(self_modulate.a, target_alpha) if target_alpha < 1.0 else move_toward(self_modulate.a, 1.0, delta * 5.0)


func _picture_bounds() -> Rect2:
	if prop == "none" or (prop == "lantern_anchor" and _joined):
		return Rect2()
	var origin := Vector2(0, -map.TILE)
	if prop in ["lantern_string", "lantern_anchor"]:
		return VectoraithTiles.lantern_bounds(origin, float(map.TILE), _joined)
	var art := VectoraithTiles.prop_rect(prop, origin, float(map.TILE)) if VectoraithTiles.PROPS.has(prop) else VectoraithTiles.crop_rect(prop, origin)
	return Rect2() if art.is_empty() else art[1]


func _in_front_of_walker() -> bool:
	var picture := _picture_bounds()
	if picture.size.y < map.TILE:
		return false
	var first := to_global(picture.position)
	var last := to_global(picture.end)
	var world := Rect2(first, last - first).abs()
	var cast_list = get_parent().get("cast")
	if not (cast_list is Array):
		return false
	for d in cast_list:
		if not FigureClearance.visible_walker(d, map):
			continue
		var feet: Vector2 = d.global_position
		# You can still see the prop in front of someone. Fade it enough to read the figure.
		if feet.y <= global_position.y and world.intersects(FigureClearance.body(feet, map.OBLIQUE_Y)):
			return true
	return false


func _lantern_joined() -> bool:
	match prop:
		"lantern_string":
			return map.has_lantern_span(tile)
		"lantern_anchor":
			return map.has_lantern_span(tile - Vector2i(VectoraithTiles.LANTERN_SPAN, 0))
	return false


func _draw() -> void:
	if prop == "none":
		return
	if prop in ["lantern_string", "lantern_anchor"]:
		if prop == "lantern_string" or not _joined:
			VectoraithTiles.draw_lantern_span(self, Vector2(0, -map.TILE), float(map.TILE), _joined, prop == "lantern_anchor")
	elif VectoraithTiles.PROPS.has(prop):
		VectoraithTiles.draw_prop(self, prop, Vector2(0, -map.TILE), Color.WHITE, float(map.TILE))
	else:
		VectoraithTiles.draw(self, prop, Vector2(0, -map.TILE))


## True if a click at `world` lands on this prop's picture (main.gd's click-to-inspect).
func hit(world: Vector2) -> bool:
	if prop == "none" or is_queued_for_deletion():
		return false
	var local := to_local(world)
	if prop in ["lantern_string", "lantern_anchor"]:
		return _picture_bounds().has_point(local)
	if VectoraithTiles.PROPS.has(prop):
		return VectoraithTiles.hits(VectoraithTiles.prop_rect(prop, Vector2(0, -map.TILE), float(map.TILE)), local)
	return VectoraithTiles.hits(VectoraithTiles.crop_rect(prop, Vector2(0, -map.TILE)), local)
