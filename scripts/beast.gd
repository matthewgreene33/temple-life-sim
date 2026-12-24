extends Node2D
## A procedurally generated Great Beast (great-beasts.md), built the Forgotten Beast way
## (docs/reference/df-procedural-beasts-talk.md): one base body, stacked parts, one element and
## one to three aspects. Each layer changes the look, adds parts and moves, and adds weaknesses.
## "Serpent" + horn + Darkness + Vampire = "Horned Darkness Vampire Serpent".
##
## Beasts are fought PART BY PART (great-beasts.md §4). Every part has its own hit points.
## Moves need parts: sever the horn and it can't charge, break both wings and it can't fly away,
## blind every eye and it fights badly. Severed parts become trophies (beast_encounter.gd).
##
## Generation is seeded, so a beast that escapes can come back as the same beast.

const D = preload("res://scripts/beast_data.gd")
const MA = preload("res://scripts/martial_arts.gd")
const TempleMap = preload("res://scripts/temple_map.gd")
const BeastLook = preload("res://scripts/render/beast_look.gd")
const BeastSprite2D = preload("res://scripts/render/beast_sprite_2d.gd")
const CustomSprite2D = preload("res://scripts/render/custom_beast_sprite_2d.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")
const Disciple = preload("res://scripts/disciple.gd")

const GATE := Vector2i(21, 28)

var sim
var map
var rng: RandomNumberGenerator   # shared sim rng, for fighting (generation uses its own seeded rng)

# ---- what it is
var seed_value := 0
var base_id := "serpent"
var element_id := "fire"
var aspect_ids: Array = []
var extra_ids: Array = []
var size_id := "huge"
var temperament := "hungry"
var intelligence := "dumb"
var want := "food"
var beast_name := ""        # "Horned Darkness Vampire Serpent"
var title := ""             # "The Sulking Serpent of West Gorge"
var legend := ""
var false_lore := ""        # a weakness the villagers swear by, which is wrong
var weaknesses: Array = []  # ids in D.WEAKNESSES
var abilities := {}         # tag -> true
var notes: Array = []
var attack_anim := "bite"    # sprite animation for the current strike
var _blows := 0
var battle_pose := false      # on the battle simulator's stage: hold the battle view angle
var battle_mirror := false    # ...turned to face right (a beast on the player's side)
var facing4 := "down"        # which of the sprite's four directions it faces: down, up, left, right

# ---- body
var parts: Array = []       # [{kind, name, hp, max, broken, by}]
var color := Color.GREEN
var belly := Color.WHITE
var glow := Color(0, 0, 0, 0)
var aura := Color(0, 0, 0, 0)
var base_moves: Array = []
var skill := 0.5
var armor := 0.0
var evasion := 0.0
var toughness := 3.0
var scale_f := 1.35
var show_plate := true   # the battle simulator draws its own name plate
var might := 1.0
var seal_frac := 0.0      # how far a sealing has got (0..1): talismans stuck to its hide weaken it


## Each quarter of a seal is one more set of talismans clinging to its hide.
func seal_quarters() -> int:
	return clampi(int(seal_frac * 4.0), 0, 3)
var speed := 2
var flies := false
var phase := ""
var resist_dmg := ""
var weak_dmg := ""
var value := 1.0
var look := {}              # drawing flags collected from layers

# ---- fighter interface state
var fortune := 0.0
var stunned := 0
var _stun_held := false      # the current stun has already cost a minute's walk
## Minutes left of a clean getaway: it broke out of a fight, so nobody can catch hold of it until
## it has put ground between them (or got out).
var broke_away := 0
const BREAKAWAY_MINUTES := 10
var slowed := 0
var hit_flash := 0.0
var wounds := {"bruise": 0.0, "cut": 0.0, "internal": 0.0, "chill": 0.0, "burn": 0.0}
var severed: Array = []     # parts broken since the encounter last looked: [{part, by}]

# ---- behaviour
var tile := GATE
var exit_tile := GATE
var path: Array = []
var state := "hunting"      # hunting, fleeing, slain, gone, sealed, tamed, bargained
var minutes_here := 0.0
var slain_minutes := 0.0
var attackers := {}
var escort_rival := -1
var wounders := {}          # id -> damage dealt; vengeful beasts remember
var visits := 1
var bark_text := ""
var bark_left := 0.0
var _repath := 0.0
var _walk_credit := 0.0   # fractional movement for a severely injured beast
var _t := 0.0
var brain = null            # beast_mind.gd: what it came for, and what it remembers (set by the encounter)
var _trail := PackedVector2Array()   # where this minute's walk started, then each tile reached
## Attack animation (combat view): one strike per base body, played by the anchors, so every
## part (horns, wings, extra heads, tails) follows the body's attack. See _attack_pose().
const ATTACK_TIME := 0.6
var attack_left := 0.0
var attack_held := false
var face := 1.0               # 1 = head to the right, -1 = mirrored toward a target on the left
## The layered sprite (render/beast_sprite_2d.gd), for bodies whose art exists. Bodies without
## art yet still use the hand-drawn shapes in _draw().
var _art: Node2D = null
var _art_tried := false
# ---- hand-made (the Monster Builder, tools/monster_builder; scripts/custom_monsters.gd)
var custom := false         # built by generate_custom() from a builder spec, not rolled
var custom_id := ""         # the builder's id for it
var art_dir := ""           # user:// folder with its rendered sheet.png and sheet.json, or "" for the old drawing


# ================================================================ generation

func generate_from(seed_in: int, first: bool, art_only := false) -> void:
	seed_value = seed_in
	var g := RandomNumberGenerator.new()
	g.seed = seed_in
	# Base body. The first beast of a Season is always a plain serpent, so players learn the shape.
	if first:
		base_id = "serpent"
	else:
		var keys: Array = D.BASES.keys().filter(func(k): return not D.BASES[k].get("custom_only", false) and (not D.BASES[k].get("rare", false) or g.randf() < 0.25))
		if art_only:
			var drawn: Array = keys.filter(func(k): return BeastLook.has_art(k))
			if not drawn.is_empty():
				keys = drawn
		base_id = keys[g.randi_range(0, keys.size() - 1)]
	var base: Dictionary = D.BASES[base_id]
	color = base["color"]
	belly = base["belly"]
	skill = base["skill"]
	speed = base["speed"]
	flies = base.get("flies", false)
	base_moves = base["moves"].duplicate(true)
	notes.append(base["feel"])
	# Size.
	size_id = D.SIZES.keys()[0] if first else _weighted(g, D.SIZES, "weight")
	var sz: Dictionary = D.SIZES[size_id]
	scale_f = sz["scale"]
	might = sz["might"]
	toughness = sz["toughness"]
	# Parts: the base's own, then 0-3 stacked extras (one per slot).
	for k in base["parts"]:
		_add_part(k)
	var eye_count := 2
	var n_extra := 0 if first else g.randi_range(0, 3)
	if first and g.randf() < 0.5:
		n_extra = 1
	var pool: Array = D.EXTRAS.keys()
	var slots_used := {}
	for _i in n_extra:
		var tries := 0
		while tries < 12:
			tries += 1
			var k: String = pool[g.randi_range(0, pool.size() - 1)]
			var e: Dictionary = D.EXTRAS[k]
			if slots_used.has(e["slot"]) or e.get("not", []).has(base_id) or (e.get("rare", false) and g.randf() > 0.2):
				continue
			slots_used[e["slot"]] = true
			extra_ids.append(k)
			for p in e.get("add", []):
				_add_part(p)
			if e.has("eyes"):
				eye_count = e["eyes"]
			_apply_layer(e)
			break
	for _i in eye_count:
		_add_part("eye")
	# Element (one) and aspects (1-3).
	var el_keys: Array = D.ELEMENTS.keys()
	element_id = el_keys[g.randi_range(0, el_keys.size() - 1)]
	var el: Dictionary = D.ELEMENTS[element_id]
	phase = el["phase"]
	resist_dmg = el["resist_dmg"]
	weak_dmg = el["weak_dmg"]
	color = color.lerp(el["tint"], 0.45)
	glow = el["glow"]
	armor += float(el.get("armor", 0.0))
	evasion += float(el.get("evasion", 0.0))
	base_moves.append(el["move"])
	abilities[el["ability"]] = true
	if el["weakness"] != "":
		weaknesses.append(el["weakness"])
	var n_asp := 1 if first else g.randi_range(1, 3)
	var asp_pool: Array = D.ASPECTS.keys()
	for _i in n_asp:
		var k: String = asp_pool[g.randi_range(0, asp_pool.size() - 1)]
		# a rare aspect only sticks some of the time; otherwise another is picked in its place
		var rare: float = float(D.ASPECTS[k].get("rare", 1.0))
		if rare < 1.0 and asp_pool.size() > 1 and g.randf() > rare:
			asp_pool.erase(k)
			k = asp_pool[g.randi_range(0, asp_pool.size() - 1)]
		asp_pool.erase(k)
		aspect_ids.append(k)
		var a: Dictionary = D.ASPECTS[k]
		if a.has("tint"):
			color = color.lerp(a["tint"], 0.55)
		if a.has("aura"):
			aura = a["aura"]
		if a.has("ability"):
			abilities[a["ability"]] = true
		if a.has("resist"):
			resist_dmg = a["resist"]
		value *= float(a.get("value", 1.0))
		for w in a.get("weak", []):
			if not weaknesses.has(w):
				weaknesses.append(w)
		_apply_layer(a)
	# Stacking aspects stacks weaknesses (great-beasts.md §2c-bis), plus one from folklore.
	var common: Array = D.COMMON_WEAKNESSES.filter(func(w): return not weaknesses.has(w))
	weaknesses.append(common[g.randi_range(0, common.size() - 1)])
	if parts.any(func(p): return p["kind"] == "horn") and g.randf() < 0.35:
		weaknesses.append("cut_horn")
	# Mind.
	var temps: Array = D.TEMPERAMENTS.keys()
	temperament = temps[g.randi_range(0, temps.size() - 1)]
	intelligence = "dumb" if first else _weighted_int(g, D.INTELLIGENCE)
	want = D.TEMPERAMENTS[temperament]["want"]
	if want == "territory" and abilities.has("eat_qi"):
		want = "qi"
	_build_names(g)
	tile = GATE


## Builds a beast from a Monster Builder spec (monster.json "game"): the builder picks its body,
## name, element, aspects, size and mind; anything it leaves out is rolled from spec.seed, so the
## same spec always makes the same beast and saves replay it.
func generate_custom(spec: Dictionary) -> void:
	custom = true
	custom_id = str(spec.get("id", ""))
	seed_value = int(spec.get("seed", 1))
	art_dir = str(spec.get("art", ""))
	var g := RandomNumberGenerator.new()
	g.seed = seed_value
	base_id = str(spec.get("base", "serpent"))
	if not D.BASES.has(base_id):
		base_id = "serpent"
	var base: Dictionary = D.BASES[base_id]
	color = base["color"]
	belly = base["belly"]
	skill = base["skill"]
	speed = base["speed"]
	flies = base.get("flies", false)
	armor = float(base.get("armor", 0.0))
	base_moves = base["moves"].duplicate(true)
	notes.append(base["feel"])
	# A chimera's head brings its own animal's head moves and parts.
	var head_base: String = str(spec.get("head_base", ""))
	if head_base != "" and head_base != base_id and D.BASES.has(head_base):
		var head_moves: Array = D.BASES[head_base]["moves"].filter(func(m): return str(m.get("needs", "")) == "head")
		if not head_moves.is_empty():
			base_moves = base_moves.filter(func(m): return str(m.get("needs", "")) != "head")
			for m in head_moves:
				base_moves.append(m.duplicate(true))
		skill = (skill + float(D.BASES[head_base]["skill"])) * 0.5
		notes.append("It wears the head of a %s, as if it had always been its own." % str(D.BASES[head_base]["name"]))
	size_id = str(spec.get("size", ""))
	if not D.SIZES.has(size_id):
		size_id = D.SIZES.keys()[0]
	var sz: Dictionary = D.SIZES[size_id]
	scale_f = sz["scale"]
	might = sz["might"]
	toughness = sz["toughness"]
	for k in base["parts"]:
		_add_part(k)
	var eye_count := 2
	for k in spec.get("extras", []):
		if not D.EXTRAS.has(k) or extra_ids.has(k):
			continue
		var e: Dictionary = D.EXTRAS[k]
		extra_ids.append(k)
		for p in e.get("add", []):
			_add_part(p)
		if e.has("eyes"):
			eye_count = int(e["eyes"])
		_apply_layer(e)
	for _i in eye_count:
		_add_part("eye")
	element_id = str(spec.get("element", ""))
	if not D.ELEMENTS.has(element_id):
		var el_keys: Array = D.ELEMENTS.keys()
		element_id = el_keys[g.randi_range(0, el_keys.size() - 1)]
	var el: Dictionary = D.ELEMENTS[element_id]
	phase = el["phase"]
	resist_dmg = el["resist_dmg"]
	weak_dmg = el["weak_dmg"]
	color = color.lerp(el["tint"], 0.45)
	glow = el["glow"]
	armor += float(el.get("armor", 0.0))
	evasion += float(el.get("evasion", 0.0))
	base_moves.append(el["move"])
	abilities[el["ability"]] = true
	if el["weakness"] != "":
		weaknesses.append(el["weakness"])
	for k in spec.get("aspects", []):
		if not D.ASPECTS.has(k) or aspect_ids.has(k):
			continue
		aspect_ids.append(k)
		var a: Dictionary = D.ASPECTS[k]
		if a.has("tint"):
			color = color.lerp(a["tint"], 0.55)
		if a.has("aura"):
			aura = a["aura"]
		if a.has("ability"):
			abilities[a["ability"]] = true
		if a.has("resist"):
			resist_dmg = a["resist"]
		value *= float(a.get("value", 1.0))
		for w in a.get("weak", []):
			if not weaknesses.has(w):
				weaknesses.append(w)
		_apply_layer(a)
	var picked: Array = spec.get("weaknesses", []).filter(func(w): return D.WEAKNESSES.has(w))
	for w in picked:
		if not weaknesses.has(w):
			weaknesses.append(w)
	if picked.is_empty():
		var common: Array = D.COMMON_WEAKNESSES.filter(func(w): return not weaknesses.has(w))
		if not common.is_empty():
			weaknesses.append(common[g.randi_range(0, common.size() - 1)])
	temperament = str(spec.get("temperament", ""))
	if not D.TEMPERAMENTS.has(temperament):
		var temps: Array = D.TEMPERAMENTS.keys()
		temperament = temps[g.randi_range(0, temps.size() - 1)]
	intelligence = str(spec.get("intelligence", ""))
	if not D.INTELLIGENCE.has(intelligence):
		intelligence = "dumb"
	want = D.TEMPERAMENTS[temperament]["want"]
	if want == "territory" and abilities.has("eat_qi"):
		want = "qi"
	_build_names(g)
	var nm: String = str(spec.get("name", "")).strip_edges()
	if nm != "":
		beast_name = nm
	tile = GATE


func _add_part(kind: String) -> void:
	var pk: Dictionary = D.PART_KINDS[kind]
	var hp: float = float(pk["hp"]) * might
	parts.append({"kind": kind, "name": pk["name"], "hp": hp, "max": hp, "broken": false, "severed": false, "by": -1})


func _apply_layer(layer: Dictionary) -> void:
	if layer.has("move"):
		base_moves.append(layer["move"])
	if layer.has("ability"):
		abilities[layer["ability"]] = true
	if layer.get("flies", false):
		flies = true
	armor += float(layer.get("armor", 0.0))
	evasion += float(layer.get("evasion", 0.0))
	skill += float(layer.get("skill", 0.0))
	for k in layer.keys():
		if typeof(layer[k]) == TYPE_BOOL and layer[k]:
			look[k] = true
	if layer.has("cover"):
		look["cover_" + str(layer["cover"])] = true
	notes.append(layer["note"])


func _build_names(g: RandomNumberGenerator) -> void:
	var base: Dictionary = D.BASES[base_id]
	# Display name: every part word, every aspect word, the element, then the base
	# ("Horned Three-Eyed Darkness Vampire Fire Serpent"). Long names are fine; nothing it
	# rolled is left out.
	var words: Array = []
	for k in extra_ids:
		var w: String = D.EXTRAS[k]["word"]
		if not words.has(w):
			words.append(w)
	for k in aspect_ids:
		var w: String = D.ASPECTS[k]["word"]
		if not words.has(w):
			words.append(w)
	var el_word: String = D.ELEMENTS[element_id]["name"]
	if not words.has(el_word):
		words.append(el_word)
	var size_word: String = "" if size_id == D.SIZES.keys()[0] else D.SIZES[size_id]["name"] + " "
	beast_name = size_word + " ".join(PackedStringArray(words + [base["name"]]))
	# Legend title (§2g): place + feature + mood, in house broken-translation style.
	var place: String = D.PLACES[g.randi_range(0, D.PLACES.size() - 1)]
	var mood: String = D.MOODS[g.randi_range(0, D.MOODS.size() - 1)]
	var feature: String = words[0] if not words.is_empty() else base["name"]
	match g.randi_range(0, 3):
		0:
			title = "The %s %s %s of %s" % [feature, mood, base["name"], place]
		1:
			title = "Lady %s Who %s at Night" % [base["name"], D.SING[g.randi_range(0, D.SING.size() - 1)]]
		2:
			title = "Old %s %s of %s" % [mood, base["name"], place]
		_:
			title = "The %s %s That Eat %s" % [mood, base["name"], D.EATS[g.randi_range(0, D.EATS.size() - 1)]]
	var origin: String = D.ORIGINS[g.randi_range(0, D.ORIGINS.size() - 1)]
	var deed: String = D.DEEDS[g.randi_range(0, D.DEEDS.size() - 1)]
	legend = "The villagers say it %s, and that last spring it %s." % [origin, deed]
	# Sometimes the legend is wrong (§2g): the villagers name a weakness it doesn't have.
	if g.randf() < 0.4:
		var wrong: Array = D.COMMON_WEAKNESSES.filter(func(w): return not weaknesses.has(w) and D.WEAKNESSES[w]["use"] != "")
		if not wrong.is_empty():
			false_lore = wrong[g.randi_range(0, wrong.size() - 1)]
			legend += " Everyone knows it fears %s." % D.WEAKNESSES[false_lore]["name"]
	elif g.randf() < 0.5:
		var real: Array = weaknesses.filter(func(w): return D.WEAKNESSES[w]["use"] != "")
		if not real.is_empty():
			legend += " Grandmothers say it fears %s." % D.WEAKNESSES[real[0]]["name"]


static func _weighted(g: RandomNumberGenerator, table: Dictionary, field: String) -> String:
	var total := 0.0
	for k in table.keys():
		total += float(table[k][field])
	var pick := g.randf() * total
	for k in table.keys():
		pick -= float(table[k][field])
		if pick <= 0.0:
			return k
	return table.keys()[0]


static func _weighted_int(g: RandomNumberGenerator, table: Dictionary) -> String:
	var total := 0
	for k in table.keys():
		total += int(table[k])
	var pick := g.randi_range(1, total)
	for k in table.keys():
		pick -= int(table[k])
		if pick <= 0:
			return k
	return table.keys()[0]


func description() -> String:
	return " ".join(PackedStringArray(notes))


func has_ability(k: String) -> bool:
	return abilities.has(k)


func has_aspect(k: String) -> bool:
	return aspect_ids.has(k)


func healthy_speed() -> int:
	return int(D.BASES[base_id]["speed"])


## Tiles per simulated minute, before terrain or temporary slowdowns.
func movement_rate() -> float:
	if can_fly() or total("leg") == 0:
		return float(healthy_speed())
	return maxf(0.25, float(healthy_speed()) * float(intact("leg")) / total("leg"))


func stride_rate() -> float:
	if can_fly() or total("leg") == 0:
		return 1.0
	return 0.45 + 0.55 * float(intact("leg")) / total("leg")


func intact(kind: String) -> int:
	var n := 0
	for p in parts:
		if p["kind"] == kind and not p["broken"]:
			n += 1
	return n


func total(kind: String) -> int:
	var n := 0
	for p in parts:
		if p["kind"] == kind:
			n += 1
	return n


func can_fly() -> bool:
	return flies and (total("wing") == 0 or intact("wing") > 0)


func is_blind() -> bool:
	return total("eye") > 0 and intact("eye") == 0


func is_day() -> bool:
	var m: float = sim.minute_of_day()
	return m > 360.0 and m < 1110.0


func part_report() -> String:
	var lines: Array = []
	var seen := {}
	for p in parts:
		var k: String = p["kind"]
		if seen.has(k):
			continue
		seen[k] = true
		var n := total(k)
		var ok := intact(k)
		if ok < n:
			lines.append("%s: %d of %d broken" % [D.PART_KINDS[k]["name"], n - ok, n])
	return "; ".join(PackedStringArray(lines)) if not lines.is_empty() else "unhurt"


# ================================================================ fighter interface (same as a disciple's)

func label() -> String:
	return "[b]the %s[/b]" % beast_name


func short_name() -> String:
	return "the " + beast_name


func combat_skill() -> float:
	var s := skill
	if is_blind():
		s -= 0.25
	if weaknesses.has("sunlight") and is_day():
		s -= 0.15
	if slowed > 0:
		s -= 0.1
	s -= 0.06 * seal_quarters()
	return s


func pick_move(r: RandomNumberGenerator) -> Dictionary:
	var ok: Array = base_moves.filter(func(m): return not m.has("needs") or intact(m["needs"]) > 0)
	if ok.is_empty():
		ok = [{"name": "thrashing", "verb": "thrashes against", "dmg": "bruise", "power": 0.9}]
	var m: Dictionary = ok[r.randi_range(0, ok.size() - 1)].duplicate()
	m["element"] = phase
	return m


## Old interface: an unaimed blow.
func take_hit(dmg: String, amount: float) -> float:
	return take_move_hit({"dmg": dmg}, amount, null)["dealt"]


## A blow aimed (or not) at a part. Returns {dealt, part, broke, mult_note}.
func take_move_hit(move: Dictionary, amount: float, attacker) -> Dictionary:
	var dmg: String = move.get("dmg", "bruise")
	var effect: String = move.get("effect", "")
	var mult := 1.0
	var note := ""
	if effect != "shatter":
		mult *= 1.0 - clampf(armor, 0.0, 0.7)
	if dmg == resist_dmg:
		mult *= 0.6
		note = "resisted"
	elif dmg == weak_dmg:
		mult *= 1.5
		note = "weak"
	var pm: float = MA.phase_mult(move.get("element", ""), phase)
	mult *= pm
	if pm > 1.0:
		note = "overcomes"
	# Ghosts: ordinary blows pass through. Qi strikes, blades and signatures still land.
	if has_aspect("ghost") and dmg != "internal" and effect != "disrupt" and not move.get("signature", false) and not move.get("blade", false):
		mult *= 0.25
		note = "passes through"
	if has_aspect("jade") and effect == "disrupt":
		mult *= 1.4
	var dealt := amount * mult
	wounds[dmg] = float(wounds.get(dmg, 0.0)) + dealt
	hit_flash = 0.3
	if attacker != null and "id" in attacker:
		wounders[attacker.id] = float(wounders.get(attacker.id, 0.0)) + dealt
	# Which part?
	var part = _choose_part(move.get("aim", ""))
	var broke := false
	if part != null:
		var pd := dealt * (3.0 if effect == "sever" else 1.0) * (1.5 if effect == "sweep" and part["kind"] == "leg" else 1.0)
		part["hp"] = float(part["hp"]) - pd
		if part["hp"] <= 0.0 and not part["broken"]:
			part["broken"] = true
			# Only an actual cutting sever attempt detaches anatomy. A blunt break is not a trophy.
			part["severed"] = effect == "sever" and dmg == "cut" and part.kind in ["arm", "leg", "tail", "wing", "horn", "tusk", "fin", "whiskers", "mane", "spines", "mouth", "face", "eye"]
			part["hp"] = 0.0
			part["by"] = attacker.id if attacker != null and "id" in attacker else -1
			broke = true
			severed.append({"part": part, "by": attacker})
			_on_part_broken(part)
	if effect == "sweep":
		slowed = 3
	return {"dealt": dealt, "part": part, "broke": broke, "note": note}


func _choose_part(aim: String):
	var live: Array = parts.filter(func(p): return not p["broken"])
	if live.is_empty():
		return null
	if aim != "" and aim != "any" and rng.randf() < 0.65:
		var aimed: Array = live.filter(func(p): return p["kind"] == aim)
		if not aimed.is_empty():
			return aimed[rng.randi_range(0, aimed.size() - 1)]
	# Unaimed: big parts get hit more.
	var tot := 0.0
	for p in live:
		tot += float(p["max"])
	var pick := rng.randf() * tot
	for p in live:
		pick -= float(p["max"])
		if pick <= 0.0:
			return p
	return live[0]


func _on_part_broken(p: Dictionary) -> void:
	if _art != null:
		_art.rebuild()   # a broken horn or the last eye drops its layer
	match p["kind"]:
		"eye":
			if is_blind():
				evasion = 0.0
		"wing":
			if intact("wing") == 0:
				flies = false
		"leg":
			var n := total("leg")
			if n > 0:
				speed = maxi(1, int(round(float(D.BASES[base_id]["speed"]) * float(intact("leg")) / float(n))))
		"spines":
			abilities.erase("thorns")
		"face":
			abilities.erase("mimic")


## Human-readable consequence of losing a part, for the log.
func loss_text(p: Dictionary) -> String:
	var k: String = p["kind"]
	if intact(k) > 0:
		match k:
			"head":
				return "One head falls; %d still snap." % intact(k)
			"eye":
				return "%d eyes left." % intact(k)
		return ""
	var lost: Array = []
	for m in base_moves:
		if m.get("needs", "") == k:
			lost.append(m["name"])
	var t := ""
	match k:
		"eye":
			t = "It is blind!"
		"wing":
			t = "It can't fly away now."
		"leg":
			t = "It can barely drag itself along."
		"face":
			t = "The human face goes slack. No more voices."
		"spines":
			t = "The spines are gone."
	if not lost.is_empty():
		t += (" " if t != "" else "") + "No more %s." % " or ".join(PackedStringArray(lost))
	return t


func health() -> float:
	var w := 0.0
	for k in wounds.keys():
		w += float(wounds[k])
	return clampf(1.0 - w / toughness, 0.0, 1.0)


func is_down() -> bool:
	if health() <= 0.0:
		return true
	for p in parts:
		if p["kind"] == "body" and p["broken"]:
			return true
	return total("head") > 0 and intact("head") == 0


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


# ================================================================ behaviour (great-beasts.md §2e)

func set_arrival() -> void:
	var gate: Vector2i = map.GATE_INSIDE
	match D.BASES[base_id]["arrive"]:
		"well":
			tile = map.WELL_SIDE
			exit_tile = map.WELL_SIDE
		"sky":
			tile = map.random_courtyard_tile(rng)
			exit_tile = gate
		_:
			tile = gate
			exit_tile = gate
	if is_inside_tree():
		position = map.tile_center(tile)


func tick_minute() -> void:
	if state == "slain":
		slain_minutes += 1.0
		if slain_minutes > 90.0:
			state = "gone"
			sim.log_event("The temple drags the %s's body out of the gate." % beast_name, true)
		return
	if state != "hunting" and state != "fleeing":
		return
	# Where this minute's walk starts, for drawing it smoothly (see _process).
	_trail = PackedVector2Array([map.tile_center(tile)])
	if broke_away > 0:
		broke_away -= 1
	# A stun holds it for one minute. It must wear off here too: with nobody left in reach to
	# attack (combat.gd spends stuns on attacks), a stunned beast stood where it was for ever.
	if stunned <= 0:
		_stun_held = false
	elif not _stun_held:
		_stun_held = true
		return
	else:
		stunned = 0
		_stun_held = false
	if slowed > 0:
		slowed -= 1
	minutes_here += 1.0
	if state == "hunting" and minutes_here > float(D.TEMPERAMENTS[temperament]["stay"]) * (1.5 if brain != null else 1.0):
		state = "fleeing"
		path.clear()
		if brain != null and brain.goal != "":
			brain.leaving_calmly = true
			sim.log_event("The %s gives up on what it came for and turns away." % beast_name, true)
		else:
			sim.log_event("The %s grows bored and turns away." % beast_name, true)
	if state == "fleeing":
		# A beast that got what it came for walks out the way it came, so people can still
		# catch it; a hurt or frightened flyer takes to the sky.
		var strolling: bool = brain != null and brain.leaving_calmly and health() >= 0.5
		if can_fly() and not strolling:
			state = "gone"
			sim.log_event("The %s takes to the sky and is gone over the ridge. It may come back." % beast_name, true)
			return
		var way_out: Vector2i = map.walkable_near(exit_tile)   # rubble can block the gate itself
		if path.is_empty() and tile != way_out:
			path = map.find_path(map.walkable_near(tile), way_out)
		# Walled off from every way out: it goes over the wall rather than stand there.
		if tile == way_out or path.is_empty():
			state = "gone"
			var where := "back down the well" if exit_tile == map.WELL_SIDE else "down the mountain"
			sim.log_event("The %s escapes %s. It may come back." % [beast_name, where], true)
			return
	elif brain != null:
		brain.think()   # walks to what it came for, and does it (beast_mind.gd)
		if state != "hunting":
			path = map.find_path(tile, exit_tile)
	else:
		_repath -= 1.0
		if _repath <= 0.0:
			_repath = 3.0
			var prey = _choose_prey()
			if prey != null:
				path = map.find_path(tile, prey.tile)
				if not path.is_empty():
					path.pop_back()   # stop next to them, not on top
	var rate := movement_rate()
	if slowed > 0:
		rate = minf(rate, maxf(1.0, rate - 1.0))
	if state == "fleeing" and brain != null and brain.leaving_calmly and health() >= 0.5:
		rate = minf(rate, 1.0)   # even a calm exit cannot restore injured movement
	if broke_away > 0:
		rate = maxf(rate, 2.0)   # running for it
	if seal_quarters() >= 2:
		rate = minf(rate, maxf(1.0, rate - 1.0))
	_walk_credit += rate
	var steps := floori(_walk_credit + 0.00001)
	_walk_credit = maxf(0.0, _walk_credit - steps)
	# A beast heading somewhere shoulders past people in its way, one step a minute; one that
	# is after a person, or has no plan, stops to fight whoever is in reach.
	var pushing: bool = brain != null and brain.wants_place()
	if pushing and state == "hunting" and _someone_in_reach():
		steps = mini(steps, 1)
	for _i in steps:
		if path.is_empty():
			break
		if state == "hunting" and not pushing and _someone_in_reach():
			break
		var next: Vector2i = path.front()
		if not map.walkable(next):
			path.clear()
			_repath = 0.0
			break
		if not clear_step(next):
			break
		tile = path.pop_front()
		_trail.append(map.tile_center(tile))


## It won its way clear of the fight and runs: no one can re-engage it for a while.
func break_away() -> void:
	state = "fleeing"
	path.clear()
	stunned = 0
	_stun_held = false
	broke_away = BREAKAWAY_MINUTES


## Try to pass in the direction of travel. A blocked step costs the rest of
## this minute, even if the blow opens the gap. Keep the step for next time.
func clear_step(next: Vector2i) -> bool:
	var room: String = map.room_at(next)
	if not map.rooms.has(room) or room == "courtyard" or sim.structures == null:
		return true
	var size: Vector2 = D.BODY_CLEARANCE[base_id] * scale_f / TempleMap.TILE
	var delta_tile := next - tile
	var across := Vector2i(-delta_tile.y, delta_tile.x)
	return sim.structures.clear_for_beast(self, next, across, size, room)


func _choose_prey():
	var rule: String = D.TEMPERAMENTS[temperament]["target"]
	var best = null
	var best_score := -99999.0
	for d in sim.cast:
		if d.is_down() or d.asleep:
			continue
		var dist := absi(d.tile.x - tile.x) + absi(d.tile.y - tile.y)
		var score := -float(dist)
		if d.activity == "fight_beast":
			score += 6.0
		match rule:
			"weakest":
				score += (1.0 - d.health()) * 20.0 - d.fighting * 8.0
			"alone":
				var company := 0
				for o in sim.cast:
					if o != d and absi(o.tile.x - d.tile.x) + absi(o.tile.y - d.tile.y) <= 3:
						company += 1
				score -= company * 5.0
			"wounder":
				score += float(wounders.get(d.id, 0.0)) * 60.0
		if d.id == escort_rival:
			score += 75.0
		if score > best_score:
			best_score = score
			best = d
	return best


func _someone_in_reach() -> bool:
	for d in sim.cast:
		if not d.is_down() and absi(d.tile.x - tile.x) + absi(d.tile.y - tile.y) <= 1:
			return true
	return false


# ================================================================ drawing (great-beasts.md §5: layers back to front)

func _ready() -> void:
	position = map.tile_center(tile)


func _process(delta: float) -> void:
	_t += delta
	# The sim moves in whole game minutes and a beast can cover several tiles in one, so it is
	# drawn along the tiles it walked this minute, as far through it as the clock is through the
	# next one (the same as disciples, disciple.gd _process), instead of hopping once a minute.
	var p: Vector2 = map.tile_center(tile)
	var carry = sim.get("_min_carry") if sim != null else null
	if carry != null and _trail.size() > 0 and not battle_pose:
		var pts := _trail.duplicate()
		pts.append(p)
		p = Disciple._along(pts, clampf(float(carry), 0.0, 1.0))
	else:
		p = position.lerp(p, minf(1.0, delta * 4.0))
	var to: Vector2 = p - position
	if to.length() > 0.4 and not battle_pose:
		facing4 = dir4(to)
	position = p
	if not _art_tried:
		_art_tried = true
		if art_dir != "" and CustomMonsters.has_sheet(art_dir):
			_art = CustomSprite2D.new()
			add_child(_art)
			_art.setup(self)
		elif BeastLook.has_art(base_id) and art_dir == "":
			_art = BeastSprite2D.new()
			add_child(_art)
			_art.setup(self)
	if battle_pose:
		# the Monster Builder's battle-view row when the sheet has one, else the side view
		var has_battle: bool = _art != null and _art.has_method("has_facing") and _art.has_facing("battle")
		facing4 = "battle" if has_battle else ("right" if battle_mirror else "left")
		face = 1.0 if battle_mirror else -1.0
	if _art != null:
		# The Mantis and the cat already lunge around planted feet in their sheets.
		_art.position = Vector2.ZERO if base_id in ["mantis", "cat"] else _attack_offset(attack_amount()) * Vector2(face, 1.0) * scale_f
	if hit_flash > 0.0:
		hit_flash -= delta
	if attack_left > 0.0 and not attack_held:
		attack_left = maxf(0.0, attack_left - delta)
	if bark_left > 0.0:
		bark_left -= delta
	queue_redraw()


## The two base arms have stable positions in the generated part list.
func mantis_arms() -> Array:
	var arms := []
	var index := 0
	for p in parts:
		if p.kind != "arm":
			continue
		if not p.broken:
			arms.append("arm_left" if index == 0 else "arm_right")
		index += 1
		if index == 2:
			break
	return arms


## Start the body type's attack toward a target (anything with a position).
func play_attack(target = null, _move: Dictionary = {}) -> void:
	attack_held = false
	attack_left = ATTACK_TIME
	var fallback := "bite" if str(_move.get("needs", "head")) in ["head", "mouth"] else "crush"
	attack_anim = _move.get("anim", fallback)
	if base_id == "ape" and attack_anim == "punch":
		# looks only: every third blow is a kick
		_blows += 1
		if _blows % 3 == 0:
			attack_anim = "kick"
	if base_id == "mantis":
		# The sweep leads with the left arm. The paired thrust also works
		# with only the right arm, so a broken lead arm never swings.
		var arms := mantis_arms()
		if arms.is_empty():
			attack_anim = "idle"
		elif attack_anim != "scythe" or not arms.has("arm_left"):
			attack_anim = "praying"
	if target != null and is_instance_valid(target) and absf(target.position.x - position.x) > 4.0:
		face = 1.0 if target.position.x > position.x else -1.0
	if target != null and is_instance_valid(target) and target.position.distance_to(position) > 1.0 and not battle_pose:
		facing4 = dir4(target.position - position)


## The nearest of the four sprite directions to a flat-map vector (+y is toward the viewer).
static func dir4(v: Vector2) -> String:
	if absf(v.x) > absf(v.y):
		return "right" if v.x > 0.0 else "left"
	return "down" if v.y > 0.0 else "up"


## Everything this beast rolled, for the examine panel, so nothing hides behind the name.
func traits_text() -> String:
	var lines: Array = []
	lines.append("Body: %s %s" % [D.SIZES[size_id]["name"], D.BASES[base_id]["name"]])
	lines.append("Element: " + str(D.ELEMENTS[element_id]["name"]))
	if not aspect_ids.is_empty():
		lines.append("Aspects: " + ", ".join(PackedStringArray(aspect_ids.map(func(k): return str(D.ASPECTS[k]["word"])))))
	if not extra_ids.is_empty():
		lines.append("Body parts: " + ", ".join(PackedStringArray(extra_ids.map(func(k): return str(D.EXTRAS[k]["word"])))))
	var look_now: Dictionary = BeastLook.look_of(self) if BeastLook.has_art(base_id) and not custom else {}
	if not look_now.is_empty():
		var marks: Array = []
		if look_now.get("head", "") != "":
			marks.append("a %s head" % look_now["head"])
		for kind in look_now["patterns"]:
			var pm: Array = look_now["patterns"][kind]
			var words: String = BeastLook.PATTERN_WORDS.get(pm[0], str(pm[0]))
			marks.append("%s in %s" % [words, str(pm[1]).replace("natural_", "").replace("natural", "green")])
		var surface: String = look_now.get("surface", "")
		if surface != "":
			var sw: String = BeastLook.SURFACE_WORDS.get(surface, surface)
			if look_now.get("filler", "") != look_now["material"]:
				sw += " with %s in its cracks" % str(look_now["filler"]).replace("burning", "fire")
			marks.append(sw)
		for om in look_now.get("overlays", []):
			var ow: String = BeastLook.OVERLAY_WORDS.get(om[0], str(om[0]))
			if not marks.has(ow):
				marks.append(ow)
		lines.append("Markings: " + ", ".join(PackedStringArray(marks)))
		var hs: String = look_now.get("horn_style", "")
		if hs != "":
			lines.append("Horns: " + str(BeastLook.HORN_STYLE_WORDS.get(hs, hs)))
		var ws: String = look_now.get("wing_style", "")
		if ws != "":
			lines.append("Wings: " + str(BeastLook.WING_STYLE_WORDS.get(ws, ws)))
		var tl: String = str(look_now.get("tail", "")).trim_prefix("tail_")
		if tl != "":
			lines.append("Tail: " + str(BeastLook.TAIL_STYLE_WORDS.get(tl, tl)))
		var ss: String = look_now.get("spine_style", "")
		if ss != "":
			lines.append("Spines: " + str(BeastLook.SPINE_STYLE_WORDS.get(ss, ss)))
		if look_now.get("eyes", "") != "" or look_now.get("overlays", []).any(func(om): return str(om[0]).begins_with("ovl_eyes")):
			var st: String = look_now.get("eye_style", "slit")
			lines.append("Eyes: " + str(BeastLook.EYE_STYLE_WORDS.get(st, st)))
	if brain != null:
		lines.append("")
		lines.append(brain.describe())
	return "\n".join(PackedStringArray(lines))


## For a live reaction prompt, a flat SDF beast holds its pre-impact
## animation pose just like the battle-depth sprites.
func hold_attack() -> void:
	attack_held = true
	attack_left = ATTACK_TIME * 0.62


func release_attack() -> void:
	attack_held = false


## Which animation the layered sprite should show, and the frame if the moment picks it:
## [anim, frame], frame -1 meaning "play it on its own clock". Attacks follow the strike's
## timing exactly so the lunge frame lands on the hit.
func anim_frame() -> Array:
	if state == "slain":
		return ["idle", 0]
	if attack_left > 0.0:
		var k := 1.0 - attack_left / ATTACK_TIME
		var f := 0
		if k < 0.35:
			f = 0 if k < 0.18 else 1
		elif k < 0.5:
			f = 2
		elif k < 0.62:
			f = 3
		else:
			f = 4 if k < 0.82 else 5
		return [attack_anim, f]
	if map != null and position.distance_to(map.tile_center(tile)) > 1.5:
		return ["move", -1]
	return ["idle", -1]


## How far into the strike: below 0 is the wind-up, 1 is full reach, then back to rest.
func attack_amount() -> float:
	if attack_left <= 0.0:
		return 0.0
	var k := 1.0 - attack_left / ATTACK_TIME
	if k < 0.35:
		return -0.4 * sin(k / 0.35 * PI * 0.5)
	if k < 0.5:
		return lerpf(-0.4, 1.0, (k - 0.35) / 0.15)
	return 1.0 - smoothstep(0.6, 1.0, k)


## Whole-body lunge (offset) for the current strike, by base body.
func _attack_offset(s: float) -> Vector2:
	var up := sin(clampf(s, 0.0, 1.0) * PI)
	match base_id:
		"cat":
			return Vector2(22.0 * s, -12.0 * up)
		"ox":
			return Vector2(16.0 * s, 0.0)
		"serpent":
			return Vector2(2.0 * s, 0.0)   # the sprite's own lunge does the rest
		"dragon":
			return Vector2(6.0 * s, 0.0)
		"centipede", "carp":
			return Vector2(10.0 * s, -4.0 * up)
		"toad":
			return Vector2(0.0, 4.0 * up)
	return Vector2(5.0 * s, 0.0)


## The strike itself: moves the attachment points, so parts on them follow.
func _attack_pose(a: Dictionary, s: float) -> void:
	if s == 0.0:
		return
	var mv := func(key: String, d: Vector2) -> void:
		a[key] = a[key] + d
	var mv_all := func(key: String, d: Vector2) -> void:
		var arr: Array = []
		for p in a[key]:
			arr.append(p + d)
		a[key] = arr
	match base_id:
		"dragon":
			mv.call("head", Vector2(34.0 * s, -6.0 * s))
		"centipede":
			mv.call("head", Vector2(20.0 * s, 4.0 * s))
			mv_all.call("legs", Vector2(4.0 * s, 0.0))
		"cat":
			mv.call("head", Vector2(6.0 * s, 4.0 * s))
			mv_all.call("arms", Vector2(16.0 * s, -10.0 * s))
		"ox":
			mv.call("head", Vector2(12.0 * s, 12.0 * s))
		"bird":
			mv.call("head", Vector2(18.0 * s, 20.0 * s))
		"ape":
			mv_all.call("arms", Vector2(10.0 * maxf(s, 0.0), 26.0 * s))
			mv.call("head", Vector2(4.0 * s, 4.0 * s))
		"toad":
			mv.call("head", Vector2(6.0 * s, -3.0 * s))
		"carp":
			mv.call("tail", Vector2(-8.0 * s, -18.0 * s))
		"mantis":
			mv_all.call("arms", Vector2(18.0 * s, 14.0 * s))
			mv.call("head", Vector2(4.0 * s, 2.0 * s))
		_:
			mv.call("head", Vector2(12.0 * s, 0.0))


func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 18:
		var a := TAU * float(i) / 18.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _draw() -> void:
	var dead := state == "slain"
	var alive := not dead
	if _art != null:
		_draw_overlays(alive)
		return
	var body := color if alive else color.darkened(0.5)
	if look.get("translucent", false):
		body.a = 0.55
	var stone: bool = look.get("cover_stone", false)
	if stone:
		body = body.lerp(Color(0.5, 0.5, 0.5), 0.4)
	var dark := body.darkened(0.25)
	var bel := belly.lerp(body, 0.4)
	var tt := _t if alive else 0.0
	# 0. Aura and element glow (the emission layer's halo).
	if alive and aura.a > 0.0:
		draw_circle(Vector2.ZERO, 58 * scale_f + sin(_t * 3.0) * 4.0, aura)
	if alive and glow.a > 0.0:
		draw_circle(Vector2.ZERO, 48 * scale_f, glow)
	var strike := attack_amount() if alive else 0.0
	draw_set_transform(_attack_offset(strike) * Vector2(face, 1.0) * scale_f, 0.0, Vector2(scale_f * face, scale_f))
	var a := _body_anchors(tt)
	_attack_pose(a, strike)
	# 1. Back parts: wings, shell, spines.
	var wings: Array = parts.filter(func(p): return p["kind"] == "wing")
	for i in wings.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		var root: Vector2 = a["back"]
		var flap := sin(tt * 6.0) * 10.0
		if wings[i]["broken"]:
			draw_line(root, root + Vector2(-8, side * 12), dark, 3.0)
			continue
		var wcol := body.lightened(0.15)
		if look.get("insect_wings", false):
			wcol = Color(0.85, 0.9, 1.0, 0.5)
		draw_colored_polygon(PackedVector2Array([root, root + Vector2(-26, side * (34 + flap)), root + Vector2(10, side * (26 + flap))]), wcol)
	if look.get("shell", false):
		_ellipse(a["back"] + Vector2(0, -4), 22, 14, Color(0.45, 0.38, 0.25) if alive else Color(0.25, 0.2, 0.15))
	for p in parts:
		if p["kind"] == "spines":
			for i in 5:
				var sp: Vector2 = a["back"] + Vector2(-20 + i * 9, -8)
				if p["broken"]:
					draw_line(sp, sp + Vector2(0, -3), dark, 2.0)
				else:
					draw_colored_polygon(PackedVector2Array([sp + Vector2(-3, 0), sp + Vector2(3, 0), sp + Vector2(0, -14 if not look.get("icicles", false) else -18)]),
						Color(0.8, 0.92, 1.0) if look.get("icicles", false) else dark)
	# 2. Tails.
	var tails: Array = parts.filter(func(p): return p["kind"] == "tail")
	for i in tails.size():
		var root2: Vector2 = a["tail"]
		var ang := PI + (float(i) - float(tails.size() - 1) / 2.0) * 0.35 + sin(tt * 2.0 + i) * 0.15
		var length := 8.0 if tails[i]["broken"] else (30.0 if look.get("fox_tails", false) else 24.0)
		var tip := root2 + Vector2(cos(ang), sin(ang)) * length
		if look.get("scorpion", false) and i == tails.size() - 1 and not tails[i]["broken"]:
			tip = root2 + Vector2(-10, -30)
			draw_line(root2, tip, dark, 6.0)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(8, 2), tip + Vector2(4, 10)]), Color(0.3, 0.15, 0.1))
		elif base_id == "carp" and i == 0 and not tails[i]["broken"]:
			draw_colored_polygon(PackedVector2Array([root2, root2 + Vector2(-20, -16), root2 + Vector2(-14, 0), root2 + Vector2(-20, 16)]), body)
		else:
			draw_line(root2, tip, body if not look.get("fox_tails", false) else body.lightened(0.2), 7.0 if look.get("fox_tails", false) else 5.0)
			if look.get("hand_tail", false) and i == tails.size() - 1 and not tails[i]["broken"]:
				draw_circle(tip, 5, Color(0.9, 0.75, 0.6))
		if tails[i]["broken"]:
			draw_circle(tip, 3, Color(0.6, 0.05, 0.05))
	# 3. Legs and arms behind the body.
	_draw_limbs("leg", a["legs"], dark, tt)
	# 4. Base body.
	_draw_body(a, body, bel, dark, tt)
	_draw_limbs("arm", a["arms"], dark, tt)
	# 5. Heads and head parts.
	var heads: Array = parts.filter(func(p): return p["kind"] == "head")
	var main_head: Vector2 = a["head"]
	for i in heads.size():
		var off := Vector2(-float(i % 3) * 6.0, (float(i) - float(heads.size() - 1) / 2.0) * 13.0)
		var hp: Vector2 = a["head"] + off
		if heads[i]["broken"]:
			draw_circle(hp + Vector2(-6, 0), 5, Color(0.55, 0.05, 0.05))
			continue
		draw_circle(hp, a["head_r"], body)
		if i == 0:
			main_head = hp
	var hr: float = a["head_r"]
	_draw_head_parts(main_head, hr, body, dark, dead)
	if base_id == "toad" and strike > 0.3:   # the toad's attack is its tongue
		var tip := main_head + Vector2(70.0 * strike, 6.0)
		draw_line(main_head + Vector2(hr * 0.6, 4), tip, Color(0.85, 0.35, 0.4), 4.0)
		draw_circle(tip, 4.0, Color(0.9, 0.4, 0.45))
	# 6. Front decorations.
	if look.get("ribs", false) or look.get("cover_bones", false):
		for i in 4:
			draw_arc(a["center"] + Vector2(-10 + i * 7, 0), 8, -PI * 0.9, -PI * 0.1, 6, Color(0.92, 0.9, 0.8), 2.0)
	if look.get("veins", false):
		draw_line(a["center"] + Vector2(-14, -4), a["center"] + Vector2(8, 3), Color(0.8, 0.1, 0.15), 1.5)
		draw_line(a["center"] + Vector2(-4, 6), a["center"] + Vector2(12, -5), Color(0.8, 0.1, 0.15), 1.5)
	if look.get("boils", false):
		for i in 5:
			draw_circle(a["center"] + Vector2(-16 + i * 8, (i % 2) * 6 - 3), 2.5, Color(0.75, 0.8, 0.3))
	if look.get("belly", false):
		_ellipse(a["center"] + Vector2(0, 8), 14, 9, bel.lightened(0.1))
		if alive:
			for i in 3:
				draw_circle(a["center"] + Vector2(-20 + i * 14 + sin(_t * 5.0 + i) * 4.0, 22), 3, dark)
	if look.get("embers", false) and alive:
		for i in 4:
			draw_circle(a["center"] + Vector2(sin(_t * 2.0 + i * 1.7) * 18.0, -14 - fmod(_t * 20.0 + i * 9.0, 30.0)), 1.8, Color(1.0, 0.6, 0.1))
	if look.get("eyes_everywhere", false):
		for i in 7:
			draw_circle(a["center"] + Vector2(-18 + i * 6, -6 + (i % 3) * 5), 1.8, Color(1.0, 0.9, 0.3) if alive else Color(0.3, 0.3, 0.3))
	if look.get("cover_bark", false):
		for i in 3:
			draw_line(a["center"] + Vector2(-14 + i * 10, -8), a["center"] + Vector2(-10 + i * 10, 8), Color(0.25, 0.18, 0.1), 1.5)
	# 7. Damage layer: cuts proportional to wounds.
	var cuts := int((1.0 - health()) * 8.0)
	for i in cuts:
		var c: Vector2 = a["center"] + Vector2(-18 + (i * 7) % 36, -8 + (i * 5) % 16)
		draw_line(c, c + Vector2(6, 4), Color(0.55, 0.05, 0.05), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_overlays(alive)


## What sits on top of the beast whatever draws its body: hit and seal rings, talismans,
## the health bar, its name and what it says.
func _draw_overlays(alive: bool) -> void:
	if hit_flash > 0.0:
		draw_arc(Vector2.ZERO, 44 * scale_f, 0, TAU, 24, Color(1, 0.2, 0.2, 0.8), 3.0)
	if state == "sealed":
		draw_arc(Vector2.ZERO, 50 * scale_f, 0, TAU, 32, Color(1.0, 0.85, 0.3, 0.8), 3.0)
	# Yellow talismans stuck to its hide, two more for every quarter of a seal.
	if alive and seal_frac > 0.01:
		var strips: int = 1 + seal_quarters() * 2
		for i in strips:
			var ang: float = -2.4 + float(i) * 0.75
			var at := Vector2(cos(ang), sin(ang)) * 30.0 * scale_f
			var flap: float = sin(_t * 4.0 + i) * 0.15
			draw_set_transform(at, ang + PI / 2.0 + flap, Vector2.ONE)
			draw_rect(Rect2(Vector2(-3, -7), Vector2(6, 14)), Color(0.96, 0.86, 0.32))
			draw_line(Vector2(0, -5), Vector2(0, 5), Color(0.75, 0.1, 0.08), 1.2)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Health bar, name and speech.
	if not show_plate:
		return
	var font := ThemeDB.fallback_font
	var top := (-80.0 if _art != null else -58.0) * scale_f
	draw_rect(Rect2(Vector2(-40, top), Vector2(80, 6)), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(Vector2(-40, top), Vector2(80 * health(), 6)), Color(0.85, 0.2, 0.2))
	draw_string(font, Vector2(-140, top - 6), beast_name, HORIZONTAL_ALIGNMENT_CENTER, 280, 13, Color(1, 0.85, 0.8))
	if brain != null and (state == "hunting" or state == "fleeing"):
		draw_string(font, Vector2(-140, top + 18), brain.short_text(), HORIZONTAL_ALIGNMENT_CENTER, 280, 11, Color(1, 0.95, 0.75, 0.85))
	if bark_left > 0.0:
		draw_string(font, Vector2(-160, top - 24), bark_text, HORIZONTAL_ALIGNMENT_CENTER, 320, 13, Color(1, 1, 0.85))


## Attachment points per base body (great-beasts.md §5: "parts follow attachment points").
func _body_anchors(tt: float) -> Dictionary:
	var a := {"center": Vector2.ZERO, "head": Vector2(30, -6), "head_r": 12.0, "tail": Vector2(-30, 0), "back": Vector2(0, -12),
		"legs": [Vector2(-16, 14), Vector2(16, 14), Vector2(-8, 16), Vector2(8, 16)], "arms": [Vector2(14, -2), Vector2(18, 2)]}
	match base_id:
		"cat":
			a["head"] = Vector2(34, -14)
			a["head_r"] = 13.0
			a["tail"] = Vector2(-30, -4)
		"ox":
			a["head"] = Vector2(36, 2)
			a["head_r"] = 14.0
			a["tail"] = Vector2(-34, -6)
			a["legs"] = [Vector2(-20, 16), Vector2(20, 16), Vector2(-10, 18), Vector2(10, 18)]
		"bird":
			a["head"] = Vector2(22, -26)
			a["head_r"] = 10.0
			a["tail"] = Vector2(-24, 4)
			a["legs"] = [Vector2(-4, 18), Vector2(6, 18)]
			a["back"] = Vector2(-2, -6)
		"ape":
			a["head"] = Vector2(0, -36)
			a["head_r"] = 13.0
			a["tail"] = Vector2(-14, 10)
			a["legs"] = [Vector2(-10, 22), Vector2(10, 22)]
			a["arms"] = [Vector2(-18, -16), Vector2(18, -16), Vector2(-20, -10), Vector2(20, -10)]
			a["back"] = Vector2(0, -18)
		"toad":
			a["head"] = Vector2(0, -24)
			a["head_r"] = 16.0
			a["tail"] = Vector2(-30, 6)
			a["legs"] = [Vector2(-30, 22), Vector2(30, 22), Vector2(-22, 26), Vector2(22, 26)]
			a["back"] = Vector2(0, -16)
		"centipede":
			a["head"] = Vector2(50, 0)
			a["head_r"] = 11.0
			a["tail"] = Vector2(-52, sin(tt * 6.0 + 9.0) * 4.0)
			var legs: Array = []
			for i in 10:
				legs.append(Vector2(-i * 10.0 + 40, sin(tt * 6.0 + i) * 4.0))
			a["legs"] = legs
			a["back"] = Vector2(0, -6)
		"carp":
			a["head"] = Vector2(30, 0)
			a["head_r"] = 13.0
			a["tail"] = Vector2(-30, 0)
			a["back"] = Vector2(0, -14)
		"dragon":
			a["head"] = Vector2(58, sin(tt * 3.0) * 10.0 - 6.0)
			a["head_r"] = 14.0
			a["tail"] = Vector2(-66, sin(tt * 3.0 + 9.0) * 10.0)
			a["legs"] = [Vector2(30, 10), Vector2(-20, 10), Vector2(10, 12), Vector2(-40, 12)]
			a["back"] = Vector2(0, -10)
		"mantis":
			a["head"] = Vector2(26, -32)
			a["head_r"] = 9.0
			a["tail"] = Vector2(-34, 4)
			a["legs"] = [Vector2(-20, 6), Vector2(-6, 6), Vector2(8, 6), Vector2(-28, 6)]
			a["arms"] = [Vector2(20, -18), Vector2(24, -14)]
			a["back"] = Vector2(-10, -6)
	return a


func _draw_body(a: Dictionary, body: Color, bel: Color, dark: Color, tt: float) -> void:
	match base_id:
		"tortoise":   # only seen if a hand-made tortoise's art is missing
			_ellipse(Vector2(0, 6), 34, 12, bel)
			_ellipse(Vector2(0, -6), 32, 20, body.darkened(0.15))
			for i in 4:
				draw_arc(Vector2(-18 + i * 12, -6), 7, PI, TAU, 6, dark, 2.0)
		"dragon":
			var n := 14
			var freq := 3.0
			var amp := 10.0
			for i in range(n - 1, -1, -1):
				var p := Vector2(48.0 - i * 9.0, sin(tt * freq + i * 0.7) * amp)
				var r := 13.0 - i * 0.6
				draw_circle(p, r, body)
				draw_circle(p + Vector2(0, r * 0.4), r * 0.5, bel)
			for i in 6:
				draw_line(Vector2(36 - i * 9, sin(tt * freq + i * 0.7) * amp - 10), Vector2(30 - i * 9, sin(tt * freq + i * 0.7) * amp - 18), Color(0.9, 0.7, 0.3), 2.0)
		"cat":
			_ellipse(Vector2.ZERO, 32, 16, body)
			_ellipse(Vector2(0, 6), 22, 8, bel)
			for i in 4:
				draw_line(Vector2(-18 + i * 10, -14), Vector2(-14 + i * 10, -4), dark, 3.0)
		"ox":
			_ellipse(Vector2.ZERO, 36, 20, body)
			_ellipse(Vector2(4, 8), 24, 9, bel)
			draw_circle(Vector2(20, -12), 12, body)
		"bird":
			_ellipse(Vector2.ZERO, 22, 18, body)
			_ellipse(Vector2(4, 6), 14, 10, bel)
			draw_line(Vector2(10, -10), a["head"], body, 9.0)
		"ape":
			_ellipse(Vector2(0, -6), 20, 26, body)
			_ellipse(Vector2(0, 0), 12, 16, bel)
		"toad":
			draw_circle(Vector2.ZERO, 34, body)
			draw_circle(Vector2(0, 10), 22, bel)
			for i in 6:
				draw_circle(Vector2(-20 + i * 8, -10 + (i % 2) * 8), 3, dark)
		"centipede":
			for i in 10:
				var p := Vector2(-i * 10.0 + 40, sin(tt * 6.0 + i) * 4.0)
				draw_circle(p, 9, body if i % 2 == 0 else dark)
		"carp":
			_ellipse(Vector2.ZERO, 32, 18, body)
			_ellipse(Vector2(2, 8), 22, 8, bel)
			for i in 6:
				draw_arc(Vector2(-14 + i * 7, -2), 4, -PI * 0.5, PI * 0.5, 5, dark, 1.5)
		"mantis":
			draw_line(Vector2(-36, 4), Vector2(0, 0), body, 10.0)
			draw_line(Vector2(0, 0), Vector2(22, -26), body, 7.0)
			_ellipse(Vector2(-20, 2), 18, 7, body)
	# Fins (carp) and whiskers (dragon or extras) are parts too, drawn on the body.
	for p in parts:
		if p["kind"] == "fin" and not p["broken"]:
			draw_colored_polygon(PackedVector2Array([Vector2(-4, -16), Vector2(10, -16), Vector2(-10, -30)]), dark)
	if look.get("cover_stone", false):
		for i in 4:
			draw_rect(Rect2(Vector2(-18 + i * 9, -10), Vector2(8, 8)), Color(0.45, 0.45, 0.45, 0.6), false, 1.5)


func _draw_limbs(kind: String, anchors: Array, col: Color, tt: float) -> void:
	var limbs: Array = parts.filter(func(p): return p["kind"] == kind)
	if limbs.is_empty() or anchors.is_empty():
		return
	for i in limbs.size():
		var root: Vector2 = anchors[i % anchors.size()]
		if i >= anchors.size():
			root += Vector2(5, 2)
		var swing := sin(tt * 6.0 + i * 1.3) * 4.0
		var tip: Vector2
		if kind == "leg":
			tip = root + Vector2(swing, 16 if base_id != "centipede" else 0)
			if base_id == "centipede":
				tip = root + Vector2(-4, (16 if i % 2 == 0 else -16))
		else:
			tip = root + Vector2(16 + swing, 12)
			if base_id == "mantis":
				tip = root + Vector2(14, 8 + swing)
		if limbs[i]["broken"]:
			tip = root.lerp(tip, 0.35)
			draw_line(root, tip, col, 4.0)
			draw_circle(tip, 2.5, Color(0.6, 0.05, 0.05))
			continue
		draw_line(root, tip, col, 5.0 if base_id != "centipede" else 2.0)
		if kind == "arm" and base_id == "mantis":
			draw_line(tip, tip + Vector2(-10, 10), Color(0.85, 0.9, 0.6), 3.0)
		elif look.get("bird_feet", false) or base_id == "bird":
			draw_line(tip, tip + Vector2(5, 2), Color(0.9, 0.75, 0.2), 2.0)


func _draw_head_parts(h: Vector2, hr: float, body: Color, dark: Color, dead: bool) -> void:
	var organics: bool = not look.get("no_organics", false)
	var eye_col := Color(1.0, 0.15, 0.1) if (has_aspect("darkness") or has_aspect("vampire") or look.get("glow_eyes", false)) else Color(1.0, 0.9, 0.3)
	if dead:
		eye_col = Color(0.3, 0.3, 0.3)
	if not organics:
		eye_col = color.lightened(0.5)
	# Beak / snout.
	if base_id == "bird":
		draw_colored_polygon(PackedVector2Array([h + Vector2(hr - 2, -3), h + Vector2(hr + 12, 1), h + Vector2(hr - 2, 4)]), Color(0.95, 0.75, 0.2))
	if base_id == "mantis":
		draw_colored_polygon(PackedVector2Array([h + Vector2(-hr, -hr), h + Vector2(hr, -hr), h + Vector2(0, hr + 4)]), body)
	# Human face: the eeriest layer.
	for p in parts:
		if p["kind"] == "face":
			if p["broken"]:
				draw_line(h + Vector2(-4, -4), h + Vector2(4, 4), Color(0.6, 0.05, 0.05), 2.0)
			else:
				draw_circle(h + Vector2(2, 0), hr * 0.65, Color(0.92, 0.8, 0.68))
				draw_arc(h + Vector2(2, 3), 3.5, 0.2, PI - 0.2, 6, Color(0.3, 0.1, 0.1), 1.5)
	# Horns / antlers.
	var horns: Array = parts.filter(func(p): return p["kind"] == "horn")
	for i in horns.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		var root := h + Vector2(-2 + (i / 2) * 5, -hr * 0.6 + (side * 4.0 if horns.size() > 1 else 0.0))
		var horn_col := Color(0.92, 0.88, 0.75)
		if horns[i]["broken"]:
			draw_colored_polygon(PackedVector2Array([root + Vector2(-3, 0), root + Vector2(3, 0), root + Vector2(0, -5)]), horn_col.darkened(0.3))
			continue
		var tip := root + Vector2(4, -22 + side * 2.0)
		if look.get("antlers", false):
			draw_line(root, tip, horn_col, 3.0)
			draw_line(root.lerp(tip, 0.5), root.lerp(tip, 0.5) + Vector2(8 * side, -6), horn_col, 2.0)
		else:
			draw_colored_polygon(PackedVector2Array([root + Vector2(-4, 0), root + Vector2(4, 0), tip]), horn_col)
	# Mane and whiskers.
	for p in parts:
		if p["kind"] == "mane" and not p["broken"]:
			for i in 6:
				var ang := -PI * 0.9 + i * 0.3
				draw_line(h + Vector2(cos(ang), sin(ang)) * hr, h + Vector2(cos(ang), sin(ang)) * (hr + 9), dark, 3.0)
		if p["kind"] == "whiskers" and not p["broken"]:
			draw_line(h + Vector2(hr, 2), h + Vector2(hr + 22, -6), Color(0.9, 0.85, 0.6), 1.5)
			draw_line(h + Vector2(hr, 4), h + Vector2(hr + 22, 12), Color(0.9, 0.85, 0.6), 1.5)
	# Eyes (organics layer: stay alive-looking whatever the palette, talk 6:52).
	var eyes: Array = parts.filter(func(p): return p["kind"] == "eye")
	for i in eyes.size():
		var ep: Vector2
		if look.get("spine_eyes", false) and i >= 1:
			ep = Vector2(-30 + i * 10, -14)
		elif eyes.size() == 1:
			ep = h + Vector2(4, -2)
		else:
			ep = h + Vector2(4 - (i / 2) * 5, (-5 if i % 2 == 0 else 5) - (i / 2) * 3)
		var er := 3.5 if eyes.size() > 1 else 6.0
		if eyes[i]["broken"]:
			draw_line(ep + Vector2(-er, -er), ep + Vector2(er, er), Color(0.5, 0.05, 0.05), 2.0)
			draw_line(ep + Vector2(-er, er), ep + Vector2(er, -er), Color(0.5, 0.05, 0.05), 2.0)
		else:
			draw_circle(ep, er, eye_col)
			if organics and not dead:
				draw_circle(ep + Vector2(1, 0), er * 0.4, Color(0.05, 0.02, 0.02))
	# Mouth parts.
	if look.get("fangs", false) and organics:
		draw_line(h + Vector2(hr - 2, -3), h + Vector2(hr + 1, 5), Color.WHITE, 2.0)
		draw_line(h + Vector2(hr - 2, 3), h + Vector2(hr + 1, 11), Color.WHITE, 2.0)
	for p in parts:
		if p["kind"] == "tusk":
			var tp := h + Vector2(hr - 4, 6)
			if p["broken"]:
				draw_line(tp, tp + Vector2(3, 2), Color(0.9, 0.85, 0.6), 3.0)
			else:
				draw_line(tp, tp + Vector2(12, 10), Color(0.95, 0.9, 0.7), 3.0)
	if look.get("tears", false) and not dead:
		draw_line(h + Vector2(4, 4), h + Vector2(4, 14 + sin(_t * 3.0) * 3.0), Color(0.6, 0.8, 1.0, 0.8), 2.0)
