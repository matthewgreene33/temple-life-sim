extends Node2D
## A procedurally generated beast, built the Forgotten Beast way (docs/reference/df-procedural-beasts-talk.md):
## one base body, plus stacked traits that each change the palette, add a part, and/or add a move.
## "Snake" + Darkness + Vampire + Horned = "Darkness Vampire Snake with a Horn".

const TempleMap = preload("res://scripts/temple_map.gd")

const BASES := {
	"snake": {"name": "Snake", "skill": 0.55, "color": Color(0.33, 0.50, 0.24), "belly": Color(0.80, 0.75, 0.45),
		"moves": [{"name": "crushing coils", "verb": "crushes", "dmg": "bruise", "power": 1.3},
			{"name": "fangs", "verb": "bites", "dmg": "cut", "power": 1.2}]},
	"toad": {"name": "Toad", "skill": 0.45, "color": Color(0.45, 0.42, 0.22), "belly": Color(0.85, 0.80, 0.60),
		"moves": [{"name": "belly slam", "verb": "slams", "dmg": "bruise", "power": 1.5},
			{"name": "tongue lash", "verb": "lashes", "dmg": "bruise", "power": 1.0}]},
	"centipede": {"name": "Centipede", "skill": 0.6, "color": Color(0.55, 0.20, 0.12), "belly": Color(0.90, 0.60, 0.30),
		"moves": [{"name": "pincers", "verb": "pinches", "dmg": "cut", "power": 1.3},
			{"name": "hundred legs", "verb": "tramples", "dmg": "cut", "power": 0.9}]},
}

## Each trait: an adjective or a "with ..." suffix, an optional palette, part, move and passive.
const TRAITS := {
	"darkness": {"adj": "Darkness", "tint": Color(0.12, 0.08, 0.18), "aura": Color(0.05, 0.0, 0.1, 0.35), "evasion": 0.15,
		"note": "Shadows cling to it. Hard to hit."},
	"vampire": {"adj": "Vampire", "tint": Color(0.75, 0.70, 0.72), "fangs": true,
		"move": {"name": "drinking bite", "verb": "drinks from", "dmg": "cut", "power": 1.2, "effect": "drain"},
		"note": "Its bite heals it."},
	"horned": {"suffix": "a Horn", "horn": true,
		"move": {"name": "horn", "verb": "gores", "dmg": "cut", "power": 1.8},
		"note": "A great horn on its head."},
	"frost": {"adj": "Frost", "tint": Color(0.70, 0.88, 1.0),
		"move": {"name": "frost breath", "verb": "breathes frost on", "dmg": "chill", "power": 1.4},
		"note": "Its breath freezes."},
	"flame": {"adj": "Flame", "tint": Color(0.95, 0.45, 0.10), "aura": Color(1.0, 0.5, 0.1, 0.25),
		"move": {"name": "fire breath", "verb": "breathes fire on", "dmg": "burn", "power": 1.5},
		"note": "It glows like a forge. Its breath burns."},
	"iron": {"suffix": "Iron Scales", "tint": Color(0.55, 0.56, 0.60), "armor": 0.4,
		"note": "Iron scales turn blades."},
	"eyes": {"adj": "Many-Eyed", "eyes": true, "skill": 0.15,
		"note": "Too many eyes. It sees everything coming."},
}

var sim
var map
var rng: RandomNumberGenerator

var base_id := "snake"
var traits: Array = []
var beast_name := ""
var color := Color.GREEN
var belly := Color.WHITE
var moves: Array = []
var skill := 0.5
var armor := 0.0
var evasion := 0.0
var fortune := 0.0
var stunned := 0
var hit_flash := 0.0
var wounds := {"bruise": 0.0, "cut": 0.0, "internal": 0.0, "chill": 0.0, "burn": 0.0}

var tile := Vector2i(21, 28)   # set to map.GATE_INSIDE when it arrives
var path: Array = []
var state := "hunting"   # hunting, fleeing, slain, gone
var minutes_here := 0.0
var slain_minutes := 0.0
var attackers := {}
var bark_text := ""
var bark_left := 0.0
var _repath := 0.0
var _t := 0.0


func generate(first: bool) -> void:
	var base_keys := BASES.keys()
	base_id = "snake" if first else base_keys[rng.randi_range(0, base_keys.size() - 1)]
	var base: Dictionary = BASES[base_id]
	var pool := TRAITS.keys()
	var n := rng.randi_range(1, 3)
	for _i in n:
		var k: String = pool[rng.randi_range(0, pool.size() - 1)]
		pool.erase(k)
		traits.append(k)
	color = base["color"]
	belly = base["belly"]
	skill = base["skill"]
	moves = base["moves"].duplicate(true)
	var adjs: Array = []
	var suffixes: Array = []
	for k in traits:
		var t: Dictionary = TRAITS[k]
		if t.has("adj"):
			adjs.append(t["adj"])
		if t.has("suffix"):
			suffixes.append(t["suffix"])
		if t.has("tint"):
			color = color.lerp(t["tint"], 0.65)
		if t.has("move"):
			moves.append(t["move"])
		armor += float(t.get("armor", 0.0))
		evasion += float(t.get("evasion", 0.0))
		skill += float(t.get("skill", 0.0))
	beast_name = " ".join(PackedStringArray(adjs + [base["name"]]))
	if not suffixes.is_empty():
		beast_name += " with " + " and ".join(PackedStringArray(suffixes))
	tile = map.GATE_INSIDE


func description() -> String:
	var notes: Array = []
	for k in traits:
		notes.append(TRAITS[k]["note"])
	return " ".join(PackedStringArray(notes))


func has_trait(k: String) -> bool:
	return traits.has(k)


# ---------------------------------------------------------------- fighter interface (same as a disciple's)

func label() -> String:
	return "[b]the %s[/b]" % beast_name


func short_name() -> String:
	return "the " + beast_name


func combat_skill() -> float:
	return skill


func pick_move(r: RandomNumberGenerator) -> Dictionary:
	return moves[r.randi_range(0, moves.size() - 1)]


## Beasts are huge: wounds count for a third, and armour turns some aside.
func take_hit(dmg: String, amount: float) -> float:
	var dealt := amount * (1.0 - armor) / 3.0
	wounds[dmg] = float(wounds.get(dmg, 0.0)) + dealt
	hit_flash = 0.3
	return dealt


func health() -> float:
	var w := 0.0
	for k in wounds.keys():
		w += float(wounds[k])
	return clampf(1.0 - w, 0.0, 1.0)


func is_down() -> bool:
	return health() <= 0.0


func heal_some(amount: float) -> void:
	for k in wounds.keys():
		var take := minf(float(wounds[k]), amount)
		wounds[k] = float(wounds[k]) - take
		amount -= take


func say(text: String) -> void:
	bark_text = text
	bark_left = 2.5


func on_downed(_by) -> void:
	pass


# ---------------------------------------------------------------- behaviour

func tick_minute() -> void:
	if state == "slain":
		slain_minutes += 1.0
		if slain_minutes > 90.0:
			state = "gone"
			sim.log_event("The temple drags the %s's body out of the gate." % beast_name, true)
		return
	minutes_here += 1.0
	if state == "hunting" and minutes_here > 240.0:
		state = "fleeing"
		sim.log_event("The %s grows bored and turns back toward the gate." % beast_name, true)
	if state == "fleeing":
		if tile == map.GATE_INSIDE:
			state = "gone"
			sim.log_event("The %s escapes down the mountain. It may come back." % beast_name, true)
			return
		if path.is_empty():
			path = map.find_path(tile, map.GATE_INSIDE)
	else:
		_repath -= 1.0
		if _repath <= 0.0:
			_repath = 3.0
			var prey = _nearest_prey()
			if prey != null:
				path = map.find_path(tile, prey.tile)
				if not path.is_empty():
					path.pop_back()   # stop next to them, not on top
	# Two tiles a minute, stopping when someone is in reach (unless fleeing).
	for _i in 2:
		if path.is_empty():
			break
		if state == "hunting" and _someone_in_reach():
			break
		tile = path.pop_front()


func _nearest_prey():
	var best = null
	var best_d := 9999
	for d in sim.cast:
		if d.is_down() or d.asleep:
			continue
		var dist := absi(d.tile.x - tile.x) + absi(d.tile.y - tile.y)
		if d.activity == "fight_beast":
			dist -= 6
		if dist < best_d:
			best_d = dist
			best = d
	return best


func _someone_in_reach() -> bool:
	for d in sim.cast:
		if not d.is_down() and absi(d.tile.x - tile.x) + absi(d.tile.y - tile.y) <= 1:
			return true
	return false


# ---------------------------------------------------------------- drawing: base body + trait layers

func _ready() -> void:
	position = map.tile_center(tile)


func _process(delta: float) -> void:
	_t += delta
	position = position.lerp(map.tile_center(tile), minf(1.0, delta * 4.0))
	if hit_flash > 0.0:
		hit_flash -= delta
	if bark_left > 0.0:
		bark_left -= delta
	queue_redraw()


func _draw() -> void:
	var body := color if state != "slain" else color.darkened(0.5)
	var aura := Color(0, 0, 0, 0)
	for k in traits:
		if TRAITS[k].has("aura"):
			aura = TRAITS[k]["aura"]
	if aura.a > 0.0 and state != "slain":
		draw_circle(Vector2.ZERO, 58 + sin(_t * 3.0) * 4.0, aura)
	var head := Vector2.ZERO
	match base_id:
		"snake":
			var pts: Array = []
			for i in 12:
				var x := -i * 9.0
				var y := sin(_t * 4.0 + i * 0.7) * 8.0 if state != "slain" else 0.0
				pts.append(Vector2(x + 40, y))
			for i in range(pts.size() - 1, -1, -1):
				var r := 13.0 - i * 0.6
				draw_circle(pts[i], r, body)
				draw_circle(pts[i] + Vector2(0, r * 0.4), r * 0.5, belly.lerp(body, 0.4))
			head = pts[0] + Vector2(8, 0)
			draw_circle(head, 15, body)
		"toad":
			draw_circle(Vector2.ZERO, 34, body)
			draw_circle(Vector2(0, 10), 22, belly.lerp(body, 0.3))
			for sx in [-1, 1]:
				draw_circle(Vector2(sx * 32, 22), 11, body.darkened(0.2))
			head = Vector2(0, -22)
		"centipede":
			for i in 10:
				var p := Vector2(-i * 10.0 + 40, sin(_t * 6.0 + i) * 4.0)
				draw_circle(p, 9, body)
				for sy in [-1, 1]:
					draw_line(p, p + Vector2(-4, sy * 16), body.darkened(0.3), 2.0)
			head = Vector2(48, 0)
			draw_circle(head, 11, body.darkened(0.15))
			draw_line(head, head + Vector2(12, -8), Color(0.2, 0.1, 0.05), 3.0)
			draw_line(head, head + Vector2(12, 8), Color(0.2, 0.1, 0.05), 3.0)
	# Organics layer: eyes stay alive-looking whatever the palette (the talk's 6:52 point).
	var eye_col := Color(1.0, 0.15, 0.1) if has_trait("darkness") or has_trait("vampire") else Color(1.0, 0.9, 0.3)
	if state == "slain":
		eye_col = Color(0.3, 0.3, 0.3)
	draw_circle(head + Vector2(4, -5), 3.5, eye_col)
	draw_circle(head + Vector2(4, 5), 3.5, eye_col)
	if has_trait("eyes"):
		for i in 5:
			draw_circle(head + Vector2(-6 + i * 3, -11 + (i % 2) * 22), 2.5, eye_col)
	if has_trait("horned"):
		draw_colored_polygon(PackedVector2Array([head + Vector2(-2, -10), head + Vector2(6, -10), head + Vector2(2, -34)]), Color(0.92, 0.88, 0.75))
	if has_trait("vampire"):
		draw_line(head + Vector2(10, -3), head + Vector2(13, 5), Color.WHITE, 2.0)
		draw_line(head + Vector2(10, 3), head + Vector2(13, 11), Color.WHITE, 2.0)
	if has_trait("iron"):
		draw_arc(Vector2.ZERO, 30, 0, TAU, 20, Color(0.8, 0.82, 0.88, 0.5), 2.0)
	if hit_flash > 0.0:
		draw_arc(Vector2.ZERO, 44, 0, TAU, 24, Color(1, 0.2, 0.2, 0.8), 3.0)
	# Health bar and name.
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2(-40, -58), Vector2(80, 6)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(Vector2(-40, -58), Vector2(80 * health(), 6)), Color(0.85, 0.2, 0.2))
	draw_string(font, Vector2(-120, -64), beast_name, HORIZONTAL_ALIGNMENT_CENTER, 240, 13, Color(1, 0.85, 0.8))
