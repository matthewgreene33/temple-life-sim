extends RefCounted
## World-space room for the upright character sprite, including a small margin for movement.


static func body(feet: Vector2, oblique_y: float) -> Rect2:
	var height := 46.0 / oblique_y
	return Rect2(feet - Vector2(14.0, height), Vector2(28.0, height + 5.0))


static func visible_walker(d, map) -> bool:
	return is_instance_valid(d) and d.is_visible_in_tree() and not d.get("gone") and map.walkable(d.tile)


static func overlaps(art: Rect2, figures: Array[Rect2]) -> bool:
	for figure in figures:
		if art.intersects(figure):
			return true
	return false
