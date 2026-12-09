extends Control
## The whole temple from above, for the Esc menu. The same picture as the New Game preview
## (ui/title/temple_minimap.gd), plus a glowing arrow over whatever is happening right now
## (a meal, prayer, a duel, your chore) and a dot where you are.

const TempleMinimap = preload("res://scripts/ui/title/temple_minimap.gd")
const Style = preload("res://scripts/ui/ui_style.gd")

const ARROW_COLOR := Color(1.0, 0.82, 0.3)
const DOT_COLOR := Color(0.45, 0.9, 1.0)

var sim
var _tex: ImageTexture
var _t := 0.0


func refresh() -> void:
	if _tex == null and sim != null and not sim.temple.is_empty() and not sim.temple["layout"].is_empty():
		_tex = ImageTexture.create_from_image(TempleMinimap.render(sim.temple["layout"]))
	queue_redraw()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_t += delta
		queue_redraw()


## [{tile, label}]: everything worth an arrow at this moment.
func _markers() -> Array:
	var out: Array = []
	var m: float = sim.minute_of_day()
	var map = sim.map
	for ev in sim.events_today:
		if m < float(ev["start"]) or m >= float(ev["end"]) or ev.get("resolved", false):
			continue
		if ev["kind"] == "duel":
			out.append({"tile": map.DUEL_SPOT_A, "label": ev["name"]})
		elif ev["kind"] in ["meal", "prayer", "bell"] and map.rooms.has(ev["room"]):
			out.append({"tile": _room_centre(ev["room"]), "label": ev["name"]})
	# Fights happening anywhere (a duel that started, a beast in the yard).
	if sim.combat != null:
		for f in sim.combat.fights:
			if f["kind"] == "duel" and f.get("event") != null and not (f["event"] as Dictionary).is_empty():
				continue   # already marked by its event above
			if f["a"] != null and is_instance_valid(f["a"]):
				out.append({"tile": f["a"].tile, "label": "Fight"})
	var p = sim.mode.player if sim.mode != null else null
	if p != null and is_instance_valid(p) and p.duty_room != "" and not p.chores_done and map.rooms.has(p.duty_room):
		var ev: Dictionary = sim.current_event()
		if not ev.is_empty() and ev["kind"] == "chores":
			out.append({"tile": _room_centre(p.duty_room), "label": "Your chore"})
	return out


func _room_centre(id: String) -> Vector2i:
	var r: Rect2i = sim.map.rooms[id]["rect"]
	return r.position + r.size / 2


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.1, 0.08))
	if _tex == null or sim == null:
		draw_string(ThemeDB.fallback_font, Vector2(12, size.y / 2), "(no map of this temple)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		return
	var ts := Vector2(_tex.get_size())
	var k := minf(size.x / ts.x, size.y / ts.y)
	var r := Rect2((size - ts * k) / 2.0, ts * k)
	draw_texture_rect(_tex, r, false)
	var at := func(t: Vector2i) -> Vector2: return r.position + (Vector2(t) + Vector2(0.5, 0.5)) * k
	var font := ThemeDB.fallback_font
	for mk in _markers():
		var p: Vector2 = at.call(mk["tile"])
		var bob := sin(_t * 4.0) * 4.0
		var glow := 0.5 + 0.5 * sin(_t * 3.0)
		var tip := p + Vector2(0, -4 + bob)
		# The glow: soft rings under the spot and fat translucent copies of the arrow.
		draw_circle(p, 10.0 + glow * 4.0, Color(ARROW_COLOR, 0.18 + glow * 0.12))
		for s in [2.0, 1.5]:
			_arrow(tip, 11.0 * s, Color(ARROW_COLOR, 0.12 + glow * 0.1))
		_arrow(tip, 11.0, ARROW_COLOR.lightened(glow * 0.3))
		var label: String = mk["label"]
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var lp := tip + Vector2(-lw / 2.0, -34.0)
		draw_string_outline(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.85))
		draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Style.GOLD)
	var pl = sim.mode.player if sim.mode != null else null
	if pl != null and is_instance_valid(pl):
		var pp: Vector2 = at.call(pl.tile)
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		draw_circle(pp, 7.0 + pulse * 3.0, Color(DOT_COLOR, 0.25))
		draw_circle(pp, 5.0, Color(0, 0, 0, 0.8))
		draw_circle(pp, 3.6, DOT_COLOR)


## A downward arrow whose point sits at tip.
func _arrow(tip: Vector2, s: float, c: Color) -> void:
	var head := PackedVector2Array([tip, tip + Vector2(-s, -s), tip + Vector2(s, -s)])
	draw_colored_polygon(head, c)
	draw_rect(Rect2(tip + Vector2(-s * 0.4, -s * 2.0), Vector2(s * 0.8, s * 1.05)), c)
