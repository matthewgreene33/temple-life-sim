extends RefCounted
## A legendary blade's data, its body and its simple mind (systems-map.md §26, docs/legendary-blades.md).
## Generation lives in blade_forge.gd; this file is what a blade *is* and how it behaves.
##
## A blade is built the Great Beast way (beast.gd): one base FORM, stacked EXTRAS (rings on the
## spine, a hooked tip, an eye in the guard...), one MATERIAL and one to three ASPECTS, at a RANK.
## build_body() stacks those layers, and every layer gives both looks and abilities: parts,
## moves, ability tags, name words, notes, banes (hidden flaws) and counters (beast weaknesses).
##
## Blades are worn PART BY PART, the way beasts are hurt: snap the tip and it can't thrust, lose
## the nine rings and it can't ring, break every edge and the blade itself is broken. A smith can
## reforge it. Banes are hidden until somebody sees one happen.
##
## Only the layer ids, the part wear and the story are saved: everything else is rebuilt from the
## tables, so a blade saved before the tables grew comes back with its new parts.
##
## Candidates (would-be wielders) are passed as plain dictionaries so this file does not
## depend on disciple.gd:
##   {id, name, traits: {courage, pride, ...0..1}, fighting 0..1, cultivation 0..1, fortune, fame}

const SD = preload("res://scripts/items/sword_data.gd")
const BladeShapes = preload("res://scripts/items/blade_shapes.gd")

## The tables live in sword_data.gd (one place, like beast_data.gd); these names are kept so older
## code (and saves) that read Blade.FORMS / MATERIALS / ASPECTS keep working.
const FORMS := SD.FORMS
const MATERIALS := SD.MATERIALS
const ASPECTS := SD.ASPECTS
const EXTRAS := SD.EXTRAS
const RANKS := SD.RANKS
const BANES := SD.BANES
const PART_KINDS := SD.PART_KINDS
const EXCLUSIVE := SD.EXCLUSIVE

const TEMPERAMENTS := ["proud", "hungry", "loyal", "lonely", "cruel", "playful"]
## Which traits each temperament looks for in a wielder.
const TEMPERAMENT_TASTE := {
	"proud": {"pride": 0.6, "courage": 0.6, "fame": 0.8},
	"hungry": {"courage": 0.5, "temper": 0.5, "fighting": 1.0},
	"loyal": {"honesty": 0.8, "diligence": 0.6, "piety": 0.3},
	"lonely": {"kindness": 0.7, "sociability": -0.4, "curiosity": 0.4},
	"cruel": {"temper": 0.8, "kindness": -0.7, "greed": 0.4},
	"playful": {"curiosity": 0.8, "pride": -0.3, "sociability": 0.4},
}
const CURSES := {
	"bloodlust": {"desc": "pushes its wielder toward cruelty", "cruelty": 0.04, "deviation": 0.0, "possess": 0.002},
	"deviation": {"desc": "twists the qi of whoever cultivates with it", "cruelty": 0.0, "deviation": 0.08, "possess": 0.001},
	"hungry_ghost": {"desc": "has someone else living in it", "cruelty": 0.02, "deviation": 0.03, "possess": 0.01},
}

var form := "jian"
var material := "star_iron"
var aspects: Array = []          # aspect keys, strongest first
var blade_name := ""
var lineage: Array = []          # {era, kind, text, wielder, sect, beast}
var legend_told := ""            # what people around the temple say (may be wrong)
var legend_true := ""            # what actually happened (All-seeing only)
var source_beast := ""           # beast name for bone/horn blades
var home_sect := ""              # the sect it was stolen from, if any
var glow := Color.WHITE

# ---- will (§26b). A blade without a will has temperament "".
var temperament := ""
var wants: Array = []            # {kind: "battle"|"taste"|"return"|"worthy", target: String}
var bonds := {}                  # wielder id (String) -> -1..1
var wielder_id := -1
var days_unused := 0
var sulking := false

# ---- curse
var curse := ""                  # "" or a CURSES key
var curse_strength := 0.0        # 0..1, grows with use

# ---- spirit (sword_spirit.gd): {kind: "beast"|"master", who, nature, strength, story}, or {}
var spirit := {}
var known := {}                  # person id (String) -> 0..3: how much they know about this blade

# ---- body (built from the layers by build_body; only ids and wear are saved)
var rank := "lesser"             # a RANKS key
var extras: Array = []           # EXTRAS keys, one per slot
var body_shape := ""             # blade_shapes.gd body: "silhouette/spine" (100 of them)
var tip_shape := ""              # blade_shapes.gd tip: "point/extra" (100 of them)
var parts: Array = []            # [{kind, name, hp, max, broken}]
var moves: Array = []            # techniques this blade can do, each may need a part kind
var abilities := {}              # tag -> true
var banes: Array = []            # BANES keys: its hidden flaws
var banes_known := {}            # bane -> true once someone has seen it happen
var counters: Array = []         # beast weaknesses (beast_data.gd WEAKNESSES) it carries
var notes: Array = []            # one line per layer, for its description
var look := {}                   # deco ids and spec keys for the drawing (sword_smith.for_blade)
var kind_name := ""              # "Nine-Ringed Shadow Thirsting Sword": what it IS, like a beast's name
var origin := ""                 # where it came from
var false_lore := ""             # what everyone knows about it, which is wrong
var skill := 0.0                 # added to its wielder's skill with it
var evasion := 0.0
var value_mult := 1.0
var sated_day := -1              # the day it last fed (thirsting blades are sluggish after)
var wear_log: Array = []         # [{part, by}] parts broken, newest last


func has_will() -> bool:
	return temperament != ""


func has_aspect(a: String) -> bool:
	return aspects.has(a)


func has_extra(e: String) -> bool:
	return extras.has(e)


func has_ability(a: String) -> bool:
	return abilities.has(a)


func primary_aspect() -> String:
	return aspects[0] if aspects.size() > 0 else ""


# ================================================================ the body (stacked layers)

## Stack the layers, in order: form, extras, material, aspects, rank. Keeps any wear already on
## parts that still exist (a reloaded blade keeps its chipped edge). Safe to call again.
func build_body() -> void:
	if not FORMS.has(form):
		form = "jian"
	if not MATERIALS.has(material):
		material = "star_iron"
	if not RANKS.has(rank):
		rank = "lesser"
	aspects = aspects.filter(func(a): return ASPECTS.has(a))
	extras = extras.filter(func(e): return EXTRAS.has(e))
	var old: Array = parts
	parts = []
	moves = []
	abilities = {}
	banes = []
	counters = []
	notes = []
	look = {"deco": []}
	skill = 0.0
	evasion = 0.0
	value_mult = 1.0
	var f: Dictionary = FORMS[form]
	look["style"] = f["style"]
	for k in f["parts"]:
		_add_part(k)
	for m in f["moves"]:
		moves.append(m.duplicate())
	notes.append(f["feel"])
	for e in extras:
		var ex: Dictionary = EXTRAS[e]
		for k in ex.get("add", []):
			_add_part(k)
		_apply_layer(ex)
	var mat: Dictionary = MATERIALS[material]
	_apply_layer(mat)
	for a in aspects:
		_apply_layer(ASPECTS[a])
		value_mult *= float(ASPECTS[a].get("value", 1.0))
	# Wear that was already on it (a reload, or a rebuilt look) carries over, part by part.
	var used := {}
	for i in parts.size():
		var p: Dictionary = parts[i]
		for j in old.size():
			if used.has(j) or old[j]["kind"] != p["kind"]:
				continue
			used[j] = true
			p["hp"] = minf(float(old[j]["hp"]), float(p["max"]))
			p["broken"] = bool(old[j]["broken"])
			break
	# The Broken extra: its point snapped long ago.
	for e in extras:
		var sb: String = EXTRAS[e].get("start_broken", "")
		if sb != "" and old.is_empty():
			for p in parts:
				if p["kind"] == sb:
					p["hp"] = 0.0
					p["broken"] = true
					break
	_apply_shape()
	kind_name = _kind_name()


## The blade's body and tip (blade_shapes.gd) tune its techniques: a needle point thrusts harder,
## a square-cut end chops harder and barely thrusts, a barbed tip tears, a saw back severs.
func _apply_shape() -> void:
	if body_shape == "" or tip_shape == "":
		return
	var st := BladeShapes.stats(body_shape, tip_shape)
	for m in moves:
		var needs: String = str(m.get("needs", ""))
		if needs == "tip" or needs == "fork" or needs == "hook":
			m["power"] = float(m.get("power", 1.0)) * float(st["thrust"])
			if str(m.get("effect", "")) == "" and str(st["tip_effect"]) != "":
				m["effect"] = st["tip_effect"]
		elif needs == "edge" or needs == "spine" or needs == "teeth":
			m["power"] = float(m.get("power", 1.0)) * float(st["edge"])
			if needs != "edge" and str(m.get("effect", "")) == "" and str(st["edge_effect"]) != "":
				m["effect"] = st["edge_effect"]
	evasion += float(st["evasion"])
	skill += (float(st["speed"]) - 1.0) * 0.5
	notes.insert(1, "Its blade is %s." % BladeShapes.describe(body_shape, tip_shape))


func _add_part(kind: String) -> void:
	var pk: Dictionary = PART_KINDS[kind]
	var hp: float = float(pk["hp"]) * float(RANKS[rank]["scale"]) * (1.6 if material in ["black_iron"] or aspects.has("bone") else 1.0)
	parts.append({"kind": kind, "name": pk["name"], "hp": hp, "max": hp, "broken": false})


func _apply_layer(layer: Dictionary) -> void:
	if layer.has("move"):
		moves.append(layer["move"].duplicate())
	if str(layer.get("ability", "")) != "":
		abilities[layer["ability"]] = true
	for b in layer.get("banes", []):
		if not banes.has(b):
			banes.append(b)
	for c in layer.get("counters", []):
		if not counters.has(c):
			counters.append(c)
	skill += float(layer.get("skill", 0.0))
	evasion += float(layer.get("evasion", 0.0))
	var lk: Dictionary = layer.get("look", {})
	for k in lk.keys():
		if k == "deco":
			for d in lk["deco"]:
				if not look["deco"].has(d):
					look["deco"].append(d)
		else:
			look[k] = lk[k]
	if str(layer.get("note", "")) != "":
		notes.append(layer["note"])


## "Nine-Ringed Shadow Thirsting Sword": part words, then aspect words, then the material if
## there is room, then the form. Heaven-Shaking blades say so first.
func _kind_name() -> String:
	var words: Array = []
	var rw: String = RANKS[rank]["word"]
	if rw != "":
		words.append(rw)
	var n := 0
	for e in extras:
		if n < (2 if aspects.size() < 3 else 1):
			words.append(EXTRAS[e]["word"])
			n += 1
	for a in aspects:
		words.append(ASPECTS[a]["adj"])
	if aspects.size() < 2:
		words.append(MATERIALS[material]["adj"])
	words.append(FORMS[form]["name"])
	return " ".join(PackedStringArray(words))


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


## Every edge gone: what is left is a hilt and a story.
func is_broken() -> bool:
	return total("edge") > 0 and intact("edge") == 0


func broken_parts() -> Array:
	var out: Array = []
	for p in parts:
		if p["broken"]:
			out.append(p["kind"])
	return out


## Parts worn past half but still whole (a notched edge, a bent hook), for the look.
func chipped_parts() -> Array:
	var out: Array = []
	for p in parts:
		if not p["broken"] and float(p["hp"]) < float(p["max"]) * 0.5:
			out.append(p["kind"])
	return out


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
			lines.append("%s: %s" % [PART_KINDS[k]["name"], "broken" if n == 1 else "%d of %d broken" % [n - ok, n]])
		elif p["hp"] < p["max"] * 0.5:
			lines.append("%s: chipped" % PART_KINDS[k]["name"])
	return "; ".join(PackedStringArray(lines)) if not lines.is_empty() else "unmarked"


## The moves it can still do: a move that needs a part is gone with the last of that part.
func usable_moves() -> Array:
	var ok: Array = moves.filter(func(m): return not m.has("needs") or intact(str(m["needs"])) > 0)
	if ok.is_empty() and not is_broken():
		ok = [{"name": "plain cut", "verb": "cuts", "dmg": "cut", "power": 1.0}]
	return ok


## One of its techniques, ready for combat.gd: the move, its five-phase element, how strong this
## blade's rank and steel make it, and the beast weaknesses it carries. {} if it is broken.
func pick_move(r: RandomNumberGenerator, who: int = -1) -> Dictionary:
	if is_broken():
		return {}
	var ok := usable_moves()
	var m: Dictionary = ok[r.randi_range(0, ok.size() - 1)].duplicate()
	m["power"] = float(m.get("power", 1.0)) * strike_mult(who)
	m["element"] = MATERIALS[material]["phase"]
	m["blade"] = true
	m["blade_name"] = blade_name
	if not counters.is_empty():
		m["counters"] = counters.duplicate()
	if has_aspect("gentle"):
		m["nonlethal"] = true
	return m


## How hard its strikes land: rank, steel, how it feels about its wielder, and any damage.
func strike_mult(who: int = -1) -> float:
	var p: float = float(RANKS[rank]["power"]) * float(MATERIALS[material]["sharp"]) * float(FORMS[form]["power"])
	if has_will() and who >= 0:
		p *= 1.0 + bond_with(who) * 0.3
	if sulking:
		p *= 0.75
	# A chipped edge cuts worse; the Broken extra was always broken and is used to it.
	var e_max := 0.0
	var e_hp := 0.0
	for pt in parts:
		if pt["kind"] == "edge":
			e_max += float(pt["max"])
			e_hp += maxf(float(pt["hp"]), 0.0)
	if e_max > 0.0:
		p *= 0.6 + 0.4 * e_hp / e_max
	if has_ability("unbowed"):
		p *= 1.1
	return p


## Wear a part (a parried claw, an armoured hide, a stone pillar). Picks an exposed part unless
## `kind` is given. Returns {part, broke, text} ({} if nothing was hit). Unbreakable blades wear slowly.
func wear(r: RandomNumberGenerator, amount: float, kind: String = "", by: String = "") -> Dictionary:
	var live: Array = parts.filter(func(p): return not p["broken"] and (kind == "" or p["kind"] == kind))
	if live.is_empty():
		return {}
	var tot := 0.0
	for p in live:
		tot += float(PART_KINDS[p["kind"]]["exposed"])
	var pick := r.randf() * tot
	var part: Dictionary = live[0]
	for p in live:
		pick -= float(PART_KINDS[p["kind"]]["exposed"])
		if pick <= 0.0:
			part = p
			break
	if has_ability("unbreakable"):
		amount *= 0.4
	part["hp"] = float(part["hp"]) - amount
	if part["hp"] > 0.0:
		return {"part": part, "broke": false, "text": ""}
	part["broken"] = true
	part["hp"] = 0.0
	wear_log.append({"part": part["kind"], "by": by})
	_on_part_broken(part)
	return {"part": part, "broke": true, "text": loss_text(part)}


func _on_part_broken(p: Dictionary) -> void:
	match p["kind"]:
		"eye":
			abilities.erase("unsurprised")
		"rings":
			counters.erase("bell")
			abilities.erase("dread")
		"comb":
			counters.erase("rooster")
		"stars", "sutra":
			if intact("stars") == 0 and intact("sutra") == 0 and material != "peach_wood" and not has_aspect("ghost"):
				abilities.erase("ward_ghosts")
		"holes":
			counters.erase("wind")
		"chain":
			abilities.erase("fling")
		"tassel":
			evasion = maxf(0.0, evasion - 0.06)


## What losing a part costs, for the log: "The tip snaps off! No more piercing thrust."
func loss_text(p: Dictionary) -> String:
	var k: String = p["kind"]
	if k == "edge" and is_broken():
		return "%s breaks in two." % blade_name
	if intact(k) > 0:
		return "The edge of %s is notched." % blade_name if k == "edge" else ""
	var lost: Array = []
	for m in moves:
		if m.get("needs", "") == k:
			lost.append(m["name"])
	var t := ""
	match k:
		"tip":
			t = "The tip of %s snaps off!" % blade_name
		"eye":
			t = "The eye in the guard of %s cracks and closes." % blade_name
		"rings":
			t = "The rings of %s scatter across the stones." % blade_name
		"chain":
			t = "The chain of %s parts." % blade_name
		"jewel":
			t = "The jewel in %s cracks." % blade_name
		"tassel":
			t = "The tassels of %s are cut away." % blade_name
		_:
			t = "The %s of %s breaks." % [PART_KINDS[k]["name"], blade_name]
	if not lost.is_empty():
		t += " No more %s." % " or ".join(PackedStringArray(lost))
	return t


## A smith puts it right: every part whole again. Returns how many parts were mended.
func reforge() -> int:
	var n := 0
	var sb := ""
	for e in extras:
		sb = str(EXTRAS[e].get("start_broken", sb))
	for p in parts:
		if p["kind"] == sb:
			continue   # nobody mends the Broken blade's point: it would not be the same sword
		if p["broken"] or float(p["hp"]) < float(p["max"]):
			n += 1
		p["hp"] = p["max"]
		p["broken"] = false
	var keep_wear := wear_log
	build_body()
	wear_log = keep_wear
	return n


# ---------------------------------------------------------------- banes (hidden flaws)

## How much weaker it strikes right now, 0..1, and which bane woke. ctx keys (all optional):
##   day: bool, rain: bool, target_phase: String, target_kind: String (a beast base name),
##   honesty, kindness: the wielder's traits (0..1), today: int (sim day)
func bane_check(ctx: Dictionary) -> Dictionary:
	var mult := 1.0
	var woke := ""
	for b in banes:
		var hit := false
		match str(BANES[b]["when"]):
			"day":
				hit = bool(ctx.get("day", false)) and not bool(ctx.get("rain", false))
			"night":
				hit = ctx.has("day") and not bool(ctx["day"])
			"rain":
				hit = bool(ctx.get("rain", false))
			"target_fire":
				hit = str(ctx.get("target_phase", "")) == "fire"
			"target_water":
				hit = str(ctx.get("target_phase", "")) == "water"
			"kin":
				hit = _is_kin(str(ctx.get("target_kind", "")))
			"sated":
				hit = sated_day >= 0 and int(ctx.get("today", -99)) == sated_day
			"liar":
				hit = float(ctx.get("honesty", 0.5)) < 0.3
			"cruel":
				hit = float(ctx.get("kindness", 0.5)) < 0.25
		if hit:
			mult *= float(BANES[b]["mult"])
			if woke == "":
				woke = b
	return {"mult": mult, "bane": woke}


## A bone, horn or venom blade will not bite the kind of beast it came from (or the one in it).
func _is_kin(target_kind: String) -> bool:
	if target_kind == "":
		return false
	var src := source_beast.to_lower()
	var who := str(spirit.get("who", "")).to_lower() if spirit is Dictionary else ""
	var tk := target_kind.to_lower()
	return (src != "" and src.contains(tk)) or (who != "" and who.contains(tk))


## Someone saw a bane happen. Returns true the first time.
func learn_bane(b: String) -> bool:
	if banes_known.has(b) or not banes.has(b):
		return false
	banes_known[b] = true
	return true


## Mark it as fed (a kill): thirsting blades go sluggish until the next day.
func feed(today: int) -> void:
	if has_aspect("thirsting") or has_aspect("jade_hunger"):
		sated_day = today


# ================================================================ will and bonds

func bond_with(who: int) -> float:
	return float(bonds.get(str(who), 0.0))


func _set_bond(who: int, v: float) -> void:
	bonds[str(who)] = clampf(v, -1.0, 1.0)


## Combat strength multiplier for this wielder: a well-bonded blade is stronger, a sulking one weaker.
func power_for(who: int) -> float:
	var p: float = float(FORMS[form]["power"]) * float(MATERIALS[material]["sharp"]) * float(RANKS.get(rank, RANKS["lesser"])["power"])
	if has_will():
		p *= 1.0 + bond_with(who) * 0.3
		if sulking:
			p *= 0.75
	if is_broken():
		p *= 0.4
	return p


## Chance it fails its wielder at a bad moment (a sulking or badly bonded blade).
func fail_chance(who: int) -> float:
	if not has_will():
		return 0.0
	var b := bond_with(who)
	var c := 0.0
	if b < 0.0:
		c += -b * 0.2
	if sulking:
		c += 0.1
	return c


func describe() -> String:
	var asp: Array = []
	for a in aspects:
		asp.append(ASPECTS[a]["desc"])
	var s := "A %s of %s" % [FORMS[form]["long"], MATERIALS[material]["name"]]
	if source_beast != "":
		s += " (from the %s)" % source_beast
	s += "."
	if kind_name != "":
		s += " Its kind: %s." % kind_name
	if asp.size() > 0:
		s += " Its gifts: " + "; ".join(PackedStringArray(asp)) + "."
	if has_will():
		s += " It has a will of its own, and it is %s." % temperament
	if curse != "":
		s += " Cursed: it %s." % CURSES[curse]["desc"]
	if is_broken():
		s += " It is broken."
	elif not broken_parts().is_empty():
		s += " Damage: %s." % part_report()
	return s


## The full write-up, the way the beast's description reads: one line per layer.
func description() -> String:
	return " ".join(PackedStringArray(notes))


## Its techniques, by name, the broken ones struck through.
func move_names() -> Array:
	var out: Array = []
	for m in moves:
		var ok: bool = not m.has("needs") or intact(str(m["needs"])) > 0
		out.append(str(m["name"]) if ok else "[s]%s[/s]" % m["name"])
	return out


## What gives it away in the temple this Season (great-beasts.md omens): the material's omen and
## every aspect's tell.
func omens() -> Array:
	var out: Array = [MATERIALS[material]["omen"]]
	for a in aspects:
		var t: String = ASPECTS[a]["tell"]
		if t != "":
			out.append("Something %s." % t if not t.begins_with("it ") else t.substr(0, 1).to_upper() + t.substr(1) + ".")
	return out


## The compact dictionary the slice's combat code already understands
## (combat.gd make_blade: name, power, dmg, effect, glow, desc). `data` points back here.
func to_combat_dict() -> Dictionary:
	var a := primary_aspect()
	var asp: Dictionary = ASPECTS[a] if a != "" else ASPECTS["frost"]
	var effect: String = asp["effect"]
	# The old combat loop only knows drain and stun; other effects ride along under "effects".
	var legacy_effect := effect if effect in ["drain", "stun"] else ""
	var fx: Array = []
	for k in aspects:
		fx.append(ASPECTS[k]["effect"])
	var gifts: Array = []
	for k in aspects:
		gifts.append(ASPECTS[k]["desc"])
	return {"name": blade_name, "power": asp["legacy"], "dmg": asp["dmg"], "effect": legacy_effect,
		"effects": fx, "glow": glow, "desc": " and ".join(PackedStringArray(gifts)), "data": self, "kind_name": kind_name}


# ---------------------------------------------------------------- choosing a wielder (§26b)

## How worthy a candidate looks to this blade, 0..~1.5. Fortune and cultivation always help.
func worthiness(c: Dictionary) -> float:
	var traits: Dictionary = c.get("traits", {})
	var score := 0.25 * float(c.get("cultivation", 0.0)) + 0.25 * float(c.get("fighting", 0.0)) + float(c.get("fortune", 0.0))
	var taste: Dictionary = TEMPERAMENT_TASTE.get(temperament, {"courage": 0.4, "diligence": 0.4})
	for k in taste:
		var v := 0.0
		if k == "fame":
			v = clampf(float(c.get("fame", 0.0)), 0.0, 1.0)
		elif k == "fighting":
			v = float(c.get("fighting", 0.0))
		else:
			v = float(traits.get(k, 0.5))
		var w: float = float(taste[k])
		if w > 0.0:
			score += w * v * 0.5
		else:
			score += -w * (1.0 - v) * 0.5
	for w in wants:
		if w["kind"] == "return" and str(c.get("sect", "")) == str(w["target"]):
			score += 1.0
	return score


## The "draw it from the stone" event (§25 notice board). Returns
## {winner: id or -1, results: [{id, name, score, text}]}, in the order they tried.
## A blade without a will accepts the first who clears the bar; a willed blade picks the best.
func choose_wielder(candidates: Array, rng: RandomNumberGenerator, bar: float = 0.75) -> Dictionary:
	var results: Array = []
	var best_id := -1
	var best_score := -INF
	for c in candidates:
		var s := worthiness(c) + rng.randf_range(-0.15, 0.15)
		var ok := s >= bar
		var nm := str(c.get("name", "someone"))
		var text := ""
		if ok:
			text = "%s grips the hilt, and %s moves." % [nm, blade_name]
		elif s >= bar - 0.2:
			text = "%s pulls until their face goes red. It shifts, a little, then refuses." % nm
		else:
			text = "%s pulls. Nothing. Someone in the crowd laughs." % nm
		results.append({"id": int(c.get("id", -1)), "name": nm, "score": s, "ok": ok, "text": text})
		if ok and not has_will() and best_id == -1:
			best_id = int(c.get("id", -1))
			best_score = s
		elif ok and has_will() and s > best_score:
			best_score = s
			best_id = int(c.get("id", -1))
	if best_id != -1:
		take_wielder(best_id, clampf((best_score - bar) * 0.8, 0.05, 0.6))
	return {"winner": best_id, "results": results}


func take_wielder(who: int, starting_bond: float = 0.1) -> void:
	wielder_id = who
	days_unused = 0
	sulking = false
	if not bonds.has(str(who)):
		_set_bond(who, starting_bond)


# ---------------------------------------------------------------- bonding and daily life

## Something happened with the blade. kind: "battle", "kill_beast", "cultivate", "polish",
## "neglect", "mistreat" (used for something petty, dropped, pawned), "fled" (wielder ran from a fight),
## "taste" (it struck the beast it wanted). Returns a line for the feed, or "".
func on_event(kind: String, who: int, extra: String = "") -> String:
	var b := bond_with(who)
	var d := 0.0
	match kind:
		"battle":
			d = 0.05 if not has_aspect("gentle") else 0.02
			if temperament == "hungry" or temperament == "proud":
				d += 0.04
			days_unused = 0
		"kill_beast":
			d = 0.2
			days_unused = 0
		"cultivate":
			d = 0.03
			if temperament == "loyal" or temperament == "lonely":
				d += 0.03
		"polish":
			d = 0.02 if temperament != "lonely" else 0.06
		"neglect":
			d = -0.03 if temperament != "lonely" else -0.08
		"mistreat":
			d = -0.15 if temperament != "proud" else -0.3
		"fled":
			d = -0.1 if temperament != "cruel" and temperament != "proud" else -0.25
		"taste":
			d = 0.25
			for w in wants.duplicate():
				if w["kind"] == "taste" and extra.to_lower().contains(str(w["target"]).to_lower()):
					wants.erase(w)
	if curse != "" and (kind == "battle" or kind == "kill_beast"):
		curse_strength = minf(1.0, curse_strength + 0.04)
	_set_bond(who, b + d)
	if has_will() and d >= 0.15:
		return "%s rings in %s's hand, pleased." % [blade_name, extra if extra != "" else "its wielder"]
	return ""


## Once a day. Returns a list of events: {type, text, ...}. Types:
##   "sulk"      the blade is sulking (weaker, may fail)
##   "restless"  it wants battle and has not had it
##   "leave"     it leaves its wielder (callers pick where it goes: choose_wielder or a hiding spot)
##   "whisper"   the curse pushes the wielder toward cruelty: {cruelty}
##   "deviation" extra qi deviation risk while cultivating with it: {risk}
##   "possess"   the blade takes over its wielder for a while
func daily_tick(rng: RandomNumberGenerator, used_today: bool) -> Array:
	var out: Array = []
	if wielder_id < 0:
		return out
	if used_today:
		days_unused = 0
	else:
		days_unused += 1
	if not has_will():
		return out
	if days_unused >= 3:
		on_event("neglect", wielder_id)
	var b := bond_with(wielder_id)
	var was := sulking
	sulking = b < -0.2
	if sulking and not was:
		out.append({"type": "sulk", "text": "%s has gone cold and quiet. It does not want to be drawn." % blade_name})
	for w in wants:
		if w["kind"] == "battle" and days_unused >= 4:
			out.append({"type": "restless", "text": "%s rattles in its scabbard at night." % blade_name})
			break
	if b < -0.6 and rng.randf() < 0.25:
		out.append({"type": "leave", "text": "%s is gone from its rack. It did not want to stay." % blade_name, "from": wielder_id})
		wielder_id = -1
		sulking = false
		return out
	if curse != "":
		var c: Dictionary = CURSES[curse]
		var s := 0.3 + curse_strength
		if float(c["cruelty"]) > 0.0 and rng.randf() < 0.5 * s:
			out.append({"type": "whisper", "cruelty": float(c["cruelty"]) * s,
				"text": "%s whispers about who deserves it." % blade_name})
		if float(c["deviation"]) > 0.0:
			out.append({"type": "deviation", "risk": float(c["deviation"]) * s, "text": ""})
		if rng.randf() < float(c["possess"]) * (1.0 + curse_strength * 4.0) * (1.0 - clampf(b, 0.0, 1.0) * 0.5):
			out.append({"type": "possess", "text": "Something else is looking out of their eyes. %s has taken them." % blade_name})
	return out


# ---------------------------------------------------------------- flying sword (§26d)

## "none", "send" (fling it at range and call it back) or "ride" (stand on it and fly over roofs).
func flight_mode(skill: float, cultivation: float, who: int) -> String:
	var mastery := skill * 0.6 + cultivation * 0.4 + maxf(bond_with(who), 0.0) * 0.2
	if mastery >= 0.8 and FORMS[form]["ride"]:
		return "ride"
	if mastery >= 0.5:
		return "send"
	return "none"


## Range in tiles for a sent sword, and travel speed in tiles per game minute when ridden.
func send_range(skill: float) -> float:
	return (4.0 + skill * 10.0 * float(FORMS[form]["speed"])) * (1.5 if has_ability("fling") else 1.0)


func ride_speed(cultivation: float) -> float:
	return 6.0 + cultivation * 10.0


## What gives it away when it is hidden (§14, §26d). "" if nothing does.
func hiding_tells() -> Array:
	var out: Array = []
	for a in aspects:
		var t: String = ASPECTS[a]["tell"]
		if t != "":
			out.append(t)
	return out


## How hard it is to find when hidden, 0..1 (higher = harder). Shadow blades vanish; great-swords don't.
func concealment() -> float:
	var c: float = FORMS[form]["hide"]
	if has_aspect("shadow"):
		c += 0.3
	if has_extra("nine_rings") or has_extra("singing_holes"):
		c -= 0.2   # it jangles, or it whistles
	c -= 0.15 * hiding_tells().size()
	return clampf(c, 0.0, 1.0)


# ---------------------------------------------------------------- save / load

func to_dict() -> Dictionary:
	return {"form": form, "material": material, "aspects": aspects.duplicate(), "name": blade_name,
		"lineage": lineage.duplicate(true), "legend_told": legend_told, "legend_true": legend_true,
		"source_beast": source_beast, "home_sect": home_sect, "glow": glow.to_html(false),
		"temperament": temperament, "wants": wants.duplicate(true), "bonds": bonds.duplicate(),
		"wielder_id": wielder_id, "days_unused": days_unused, "sulking": sulking,
		"curse": curse, "curse_strength": curse_strength, "spirit": spirit.duplicate(true), "known": known.duplicate(),
		"rank": rank, "extras": extras.duplicate(), "body_shape": body_shape, "tip_shape": tip_shape, "parts": parts.duplicate(true), "banes_known": banes_known.duplicate(),
		"origin": origin, "false_lore": false_lore, "sated_day": sated_day, "wear_log": wear_log.duplicate(true)}


static func from_dict(d: Dictionary):
	var b = load("res://scripts/items/blade.gd").new()
	b.form = str(d.get("form", "jian"))
	b.material = str(d.get("material", "star_iron"))
	b.aspects = Array(d.get("aspects", [])).duplicate()
	b.blade_name = str(d.get("name", ""))
	b.lineage = Array(d.get("lineage", [])).duplicate(true)
	b.legend_told = str(d.get("legend_told", ""))
	b.legend_true = str(d.get("legend_true", ""))
	b.source_beast = str(d.get("source_beast", ""))
	b.home_sect = str(d.get("home_sect", ""))
	b.glow = Color.html(str(d.get("glow", "ffffff")))
	b.temperament = str(d.get("temperament", ""))
	b.wants = Array(d.get("wants", [])).duplicate(true)
	b.bonds = Dictionary(d.get("bonds", {})).duplicate()
	b.wielder_id = int(d.get("wielder_id", -1))
	b.days_unused = int(d.get("days_unused", 0))
	b.sulking = bool(d.get("sulking", false))
	b.curse = str(d.get("curse", ""))
	b.curse_strength = float(d.get("curse_strength", 0.0))
	b.spirit = Dictionary(d.get("spirit", {})).duplicate(true)
	b.known = Dictionary(d.get("known", {})).duplicate()
	# The body: older saves have none of this, and get the parts their layers give them, unworn.
	b.rank = str(d.get("rank", "lesser"))
	b.extras = Array(d.get("extras", [])).duplicate()
	b.body_shape = str(d.get("body_shape", ""))
	b.tip_shape = str(d.get("tip_shape", ""))
	b.parts = Array(d.get("parts", [])).duplicate(true)
	b.banes_known = Dictionary(d.get("banes_known", {})).duplicate()
	b.origin = str(d.get("origin", ""))
	b.false_lore = str(d.get("false_lore", ""))
	b.sated_day = int(d.get("sated_day", -1))
	b.wear_log = Array(d.get("wear_log", [])).duplicate(true)
	b.build_body()
	return b
