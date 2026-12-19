extends Node2D
## Someone from outside the temple walls: a Black Banner raider, an invading soldier, or a
## Gate Kicker come to challenge the temple's honour (systems-map.md §15).
## Speaks the same fighting interface as disciples and beasts, so combat.gd's exchange()
## works on them unchanged.

const TempleMap = preload("res://scripts/temple_map.gd")

var sim
var map
var rng: RandomNumberGenerator

var kind := "raider"            # raider, captain, soldier, officer, challenger
var given := ""
var display_name := ""
var skill := 0.4
var style := {"name": "Black Banner Saber", "move": "saber chop", "verb": "chops", "dmg": "cut"}
var signature := {"name": "Nine Black Ribbons", "verb": "lashes with the Nine Black Ribbons at", "dmg": "cut", "power": 1.8}
var robe := Color(0.12, 0.12, 0.14)
var banner := Color(0.05, 0.05, 0.05)
var fortune := 0.0
var evasion := 0.0
var stunned := 0
var hit_flash := 0.0
var wounds := {"bruise": 0.0, "cut": 0.0, "internal": 0.0, "chill": 0.0, "burn": 0.0}
var down := false

var tile := Vector2i(21, 28)
var path: Array = []
var target := Vector2i(21, 4)
var state := "advancing"        # advancing, holding, fleeing, down, gone, waiting
var engaged_with = null
var bark_text := ""
var bark_left := 0.0
var _repath := 0.0


# ---------------------------------------------------------------- fighting interface

func label() -> String:
	return "[b]%s[/b]" % display_name


func short_name() -> String:
	return display_name


func combat_skill() -> float:
	return skill - (0.15 if health() < 0.5 else 0.0)


func pick_move(r: RandomNumberGenerator) -> Dictionary:
	if r.randf() < 0.15:
		var sig: Dictionary = signature.duplicate()
		sig["signature"] = true
		return sig
	return {"name": style["move"], "verb": style["verb"], "dmg": style["dmg"], "power": 1.0}


func take_hit(dmg: String, amount: float) -> float:
	wounds[dmg] = float(wounds.get(dmg, 0.0)) + amount
	hit_flash = 0.3
	if health() <= 0.0 and not down:
		down = true
		state = "down"
		path.clear()
	return amount


func health() -> float:
	var w: float = wounds["bruise"] * 0.6 + wounds["cut"] * 1.0 + wounds["internal"] * 1.2 + wounds["chill"] * 0.7 + wounds["burn"] * 0.9
	return clampf(1.0 - w, 0.0, 1.0)


func is_down() -> bool:
	return down


func heal_some(amount: float) -> void:
	for k in wounds.keys():
		var take := minf(float(wounds[k]), amount)
		wounds[k] = float(wounds[k]) - take
		amount -= take


func say(text: String) -> void:
	bark_text = text
	bark_left = 3.0


func on_downed(_by) -> void:
	say("Ugh...")


func active() -> bool:
	return state == "advancing" or state == "holding" or state == "waiting"


# ---------------------------------------------------------------- movement (one call per game minute)

func tick_minute() -> void:
	if down or state == "gone":
		return
	if state == "fleeing":
		if tile == sim.season.GATE or tile == sim.season.BACK_CLIFF:
			state = "gone"
			visible = false
			return
		if path.is_empty():
			var exit_tile: Vector2i = sim.season.GATE
			if _dist(tile, sim.season.BACK_CLIFF) < _dist(tile, sim.season.GATE):
				exit_tile = sim.season.BACK_CLIFF
			path = map.find_path(tile, exit_tile)
		_move(2)
		return
	if state == "waiting":
		return
	# Engaged: stop and fight anyone standing in the way.
	if _foe_in_reach():
		return
	if tile == target or _dist(tile, target) <= 1:
		state = "holding"
		return
	_repath -= 1.0
	if path.is_empty() or _repath <= 0.0:
		_repath = 5.0
		path = map.find_path(tile, target)
	_move(2)


func _move(steps: int) -> void:
	for _i in steps:
		if path.is_empty():
			break
		tile = path.pop_front()


func _foe_in_reach() -> bool:
	for d in sim.cast:
		if not d.is_down() and _dist(d.tile, tile) <= 1 and d.goal_key == "season:defend":
			return true
	return false


static func _dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


# ---------------------------------------------------------------- drawing

func _ready() -> void:
	position = map.tile_center(tile)


func _process(delta: float) -> void:
	position = position.lerp(map.tile_center(tile), minf(1.0, delta * 5.0))
	if hit_flash > 0.0:
		hit_flash -= delta
	if bark_left > 0.0:
		bark_left -= delta
	if not FlatView.hidden:
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if down:
		draw_rect(Rect2(Vector2(-14, -2), Vector2(26, 10)), robe)
		draw_circle(Vector2(-16, 3), 6, Color(0.85, 0.7, 0.55))
		draw_string(font, Vector2(-34, 26), display_name, HORIZONTAL_ALIGNMENT_CENTER, 68, 10, Color(1, 0.6, 0.6, 0.8))
		return
	if kind == "raider" or kind == "captain" or kind == "soldier" or kind == "officer":
		# A little pennant on a pole: black for the Black Banner, red for the army.
		draw_line(Vector2(-10, 8), Vector2(-10, -24), Color(0.35, 0.25, 0.15), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-10, -24), Vector2(4, -20), Vector2(-10, -15)]), banner)
	draw_circle(Vector2(0, 4), 10, robe)
	draw_circle(Vector2(0, -8), 6.5, Color(0.85, 0.7, 0.55))
	if kind == "soldier" or kind == "officer":
		draw_arc(Vector2(0, -10), 7, PI, TAU, 10, Color(0.6, 0.55, 0.45), 3.0)
	if kind == "challenger":
		draw_line(Vector2(-10, -15), Vector2(10, -15), Color(0.9, 0.2, 0.2), 2.0)
	if hit_flash > 0.0:
		draw_arc(Vector2.ZERO, 14, 0, TAU, 20, Color(1, 0.2, 0.2, 0.9), 3.0)
	if health() < 0.8:
		draw_rect(Rect2(Vector2(-12, -30), Vector2(24, 3)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(Vector2(-12, -30), Vector2(24 * health(), 3)), Color(0.9, 0.25, 0.2))
	draw_string(font, Vector2(-40, 26), display_name, HORIZONTAL_ALIGNMENT_CENTER, 80, 10, Color(1, 0.75, 0.7, 0.95))
	if bark_left > 0.0 and bark_text != "":
		var w := font.get_string_size(bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10
		var r := Rect2(Vector2(-w * 0.5, -48), Vector2(w, 18))
		draw_rect(r, Color(0.2, 0.05, 0.05, 0.92))
		draw_string(font, r.position + Vector2(5, 13), bark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.9, 0.85))
