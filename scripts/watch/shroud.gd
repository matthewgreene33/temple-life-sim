extends Node2D
## The fog over places your character has never been (systems-map.md §24d).
## Play mode only. People inside a shrouded room show only as dim shapes through it.

const TempleMap = preload("res://scripts/temple_map.gd")

var sim
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	if _t >= 0.25 and not FlatView.hidden:
		_t = 0.0
		queue_redraw()


func _draw() -> void:
	if sim == null or sim.mode == null or sim.mode.watch:
		return
	var known: Dictionary = sim.mode.knowledge.visited
	for id in sim.map.rooms.keys():
		if known.has(id):
			continue
		var r: Rect2i = sim.map.rooms[id]["rect"]
		var rect := Rect2(Vector2(r.position * TempleMap.TILE), Vector2(r.size * TempleMap.TILE))
		draw_rect(rect, Color(0.04, 0.035, 0.05, 0.82))
		var font := ThemeDB.fallback_font
		draw_string(font, rect.get_center() + Vector2(-60, 0), "Not yet explored", HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color(0.8, 0.75, 0.65, 0.6))
