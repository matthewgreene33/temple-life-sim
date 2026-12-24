extends RefCounted
## Everything around a Great Beast fight except the blows themselves (great-beasts.md §3, §4):
## omens before it arrives, research and discovering weaknesses, using them, its abilities in
## the temple, sealing it, bargaining with a speaking beast, taming a curious one, trophies,
## statues and the Chronicle. combat.gd owns this and calls into it.
##
## LORE persists for the whole Season, keyed by the beast's seed: what the temple knows about
## each beast, how tame it is, whether it was sealed or struck a bargain. A beast that escapes
## can come back as the same beast, and the temple remembers it.

const D = preload("res://scripts/beast_data.gd")
const Beast = preload("res://scripts/beast.gd")
const GameSetup = preload("res://scripts/game_setup.gd")
const CustomMonsters = preload("res://scripts/custom_monsters.gd")
const SeasonBeasts = preload("res://scripts/season_beasts.gd")
const BeastMind = preload("res://scripts/beast_mind.gd")
const Item = preload("res://scripts/items/item.gd")
const OMEN_LEAD_MIN := 90.0          # first omen at least this long before arrival, if there's time
const ABILITY_EVERY := 20.0
const RETURN_CHANCE := 0.4

var sim
var rng: RandomNumberGenerator
# combat.gd owns this. Reach it as sim.combat: a back-reference would be a RefCounted cycle (a leak).
var _noted := {}          # combat notes ("passes through", ...) already explained this visit

## Each new (not forced, not returning) beast after the first: the Season beast spec it used, or {}
## for one from the game's own generator. Saved, so a replayed save meets the same beasts.
var season_picks: Array = []
var lore := {}            # seed -> {title, name, known:{}, disproved:{}, tame, visits, fate, pact, base, sealed_day}
var chronicle: Array = [] # Chronicle entries: {day, text}
var statues: Array = []   # names of beasts with a statue in the courtyard
var sealed: Array = []    # beasts sealed under the temple (temple memory, systems-map.md §18)
var pending = null        # {seed, first} of the next beast, chosen ahead so omens can describe it
var omens: Array = []     # [{at, text, kind}]
var omens_shown := 0
var approach := {}        # disciple id -> "fight" | "seal" | "tame" | "bargain"
var seal_progress := 0.0
var bargained_this_visit := false
var _ability_acc := 0.0
var _speech_acc := 0.0
var _trophy_id := 100000
var customs := {}         # seed -> Monster Builder spec, for monsters summoned from the F1 menu


# ================================================================ before it comes: omens and research

## Called every minute. If the sim has scheduled a beast and we haven't prepared one, do it now.
func foreshadow() -> void:
	if sim.beast_at < 0.0 or pending != null or sim.combat.beast != null:
		_tick_omens()
		return
	pending = _choose_next()
	var pb = _build(pending)
	_omens_for(pb)
	pb.free()


func _omens_for(pb) -> void:
	var now: float = sim.total_minutes
	var lead: float = float(sim.beast_at) - now
	omens.clear()
	var L: Dictionary = lore[pb.seed_value]
	if lead > 30.0:
		var first_at := now + maxf(1.0, lead - maxf(OMEN_LEAD_MIN, lead * 0.8))
		var mid := now + lead * 0.5
		var late := float(sim.beast_at) - minf(25.0, lead * 0.2)
		if int(L["visits"]) > 0:
			omens.append({"at": first_at, "kind": "return", "text": "The %s has been seen on the lower path again. It remembers the way." % L["name"]})
		else:
			omens.append({"at": first_at, "kind": "tracks", "text": "Foragers come back pale: they found %s." % D.TRACKS[pb.base_id]})
			omens.append({"at": mid, "kind": "element", "text": D.ELEMENTS[pb.element_id]["omen"]})
		omens.append({"at": late, "kind": "eyes", "text": _eyes_omen(pb)})


func _eyes_omen(b) -> String:
	if b.has_ability("only_in_reflection"):
		return "In the well's water, two eyes. Above the well, nothing."
	if b.glow.a > 0.0 or b.aura.a > 0.0:
		return "Two glowing eyes at the edge of the courtyard, low down. Then gone."
	return "Every bird on the mountain goes quiet at once."


func _tick_omens() -> void:
	if omens.is_empty() or pending == null:
		return
	var now: float = sim.total_minutes
	for o in omens.duplicate():
		if now < float(o["at"]):
			continue
		omens.erase(o)
		omens_shown += 1
		sim.log_event("[b]Omen.[/b] " + o["text"], true)
		if o["kind"] == "tracks":
			var livestock: String = D.LIVESTOCK[rng.randi_range(0, D.LIVESTOCK.size() - 1)]
			sim.notices.append({"kind": "warning", "title": "BEWARE", "by": "the Gatekeeper",
				"text": "BEWARE. %s Do not walk at night. Do not walk at day also, if possible." % livestock})
			sim.notices_version += 1
			_research_pending()
		elif o["kind"] == "return":
			_research_pending()


## The most curious literate soul goes to the Scripture Pavilion (great-beasts.md §2f: research).
## They may find a true weakness, or the villagers' wrong one (§2g: sometimes the legend is wrong).
func _research(b) -> void:
	var best = null
	var best_s := -1.0
	for d in sim.cast:
		if d.is_down():
			continue
		var s: float = d.tv("curiosity") + 0.5 * d.tv("diligence") + (0.3 if d.role == "prior" else 0.0)
		if s > best_s:
			best_s = s
			best = d
	if best == null:
		return
	var L: Dictionary = lore[b.seed_value]
	sim.log_event("%s spends the hour in the Scripture Pavilion with the old records. %s" % [sim.link(best), b.legend], true)
	var unknown: Array = b.weaknesses.filter(func(w): return not L["known"].has(w) and D.WEAKNESSES[w]["use"] != "")
	if not unknown.is_empty() and rng.randf() < 0.35 + 0.4 * best_s:
		var w: String = unknown[rng.randi_range(0, unknown.size() - 1)]
		learn(b, w, "an old record in the Pavilion", best)
	elif b.false_lore != "" and not L["disproved"].has(b.false_lore):
		L["believed"] = b.false_lore
		sim.log_event("%s is sure, from the villagers' tale, that it fears %s." % [sim.link(best), D.WEAKNESSES[b.false_lore]["name"]], true)
	best.add_memory("Read about the %s in the Pavilion." % b.beast_name, 0.4)


func learn(b, w: String, how: String, who) -> void:
	var L: Dictionary = lore[b.seed_value]
	if L["known"].has(w):
		return
	L["known"][w] = true
	var by: String = (" (%s)" % sim.link(who)) if who != null else ""
	sim.log_event("[b]Weakness found:[/b] the %s fears %s. Learned from %s%s." % [b.beast_name, D.WEAKNESSES[w]["name"], how, by], true)
	sim.notices.append({"kind": "warning", "title": "KNOW YOUR BEAST", "by": who.full_title() if who != null else "the Pavilion",
		"text": "KNOW YOUR BEAST. The %s is afraid of %s. Please to carry some. Is not a joke." % [b.beast_name, D.WEAKNESSES[w]["name"]]})
	sim.notices_version += 1


func _research_pending() -> void:
	var pb = _build(pending)
	_research(pb)
	pb.free()


## Builds the beast node for a {seed, first} spec. The caller owns (and must free or add) it.
func _build(spec: Dictionary):
	var b = Beast.new()
	b.sim = sim
	b.map = sim.map
	b.rng = rng
	var made := custom_spec(int(spec["seed"]))
	if not made.is_empty():
		b.generate_custom(made)
	else:
		# A returning beast keeps the body it had when it first came.
		var art_only: bool = bool(spec.get("art_only", false)) or bool(lore.get(int(spec["seed"]), {}).get("art_only", false))
		b.generate_from(int(spec["seed"]), bool(spec.get("first", false)), art_only)
		_ensure_lore(b)
		lore[b.seed_value]["art_only"] = art_only
	_ensure_lore(b)
	return b


## The Monster Builder spec for a seed, if that beast is hand-made (New Game screen or F1 menu).
func custom_spec(seed_in: int) -> Dictionary:
	if customs.has(seed_in):
		return customs[seed_in]
	# A ready-made new-art serpent (season_beasts.gd starters), e.g. after loading a save.
	if sim != null and sim.get("season_seed") != null:
		var fb := SeasonBeasts.first_beast(int(sim.season_seed))
		if not fb.is_empty() and int(fb["seed"]) == seed_in:
			customs[seed_in] = fb
			return fb
		for st in SeasonBeasts.starters(int(sim.season_seed)):
			if int(st["seed"]) == seed_in:
				customs[seed_in] = st
				return st
	if GameSetup.active:
		for m in GameSetup.monsters:
			if int(m.get("seed", 0)) == seed_in:
				return m
	return CustomMonsters.by_seed(seed_in)


func _choose_next() -> Dictionary:
	# Monster Builder monsters ticked on the New Game screen come first, in order, each once
	# (an escaped one can still come back, like any beast).
	if GameSetup.active:
		for m in GameSetup.monsters:
			var s := int(m.get("seed", 0))
			if not lore.has(s) or int(lore[s]["visits"]) == 0:
				return {"seed": s, "first": false}
	var returning: Array = []
	for s in lore.keys():
		if lore[s]["fate"] == "escaped" or lore[s]["fate"] == "driven off":
			returning.append(s)
	if not returning.is_empty():
		# A beast with a reason (a grudge, an empty belly) is likelier to come back, and first.
		var best_s: int = int(returning[0])
		var best_drive := -1.0
		for s in returning:
			var dr: float = BeastMind.drive(lore[s].get("mind", {}))
			if dr > best_drive:
				best_drive = dr
				best_s = int(s)
		if rng.randf() < RETURN_CHANCE + 0.3 * best_drive:
			return {"seed": best_s, "first": false}
	# Every other beast is new, never drawn from a fixed list (built monsters only come when ticked
	# on the New Game screen, above): this Season's own beasts, rendered from its seed by the
	# Monster Builder (season_beasts.gd), else one from the game's own generator.
	var first: bool = sim.beasts_seen == 0
	var fallback_seed := rng.randi()
	if first:
		# The first beast is always a small serpent, drawn in the new art from the start.
		var fb := SeasonBeasts.first_beast(int(sim.season_seed))
		if not fb.is_empty():
			customs[int(fb["seed"])] = fb
			return {"seed": int(fb["seed"]), "first": false}
	else:
		var pick := _next_season_beast()
		season_picks.append(pick)
		if not pick.is_empty():
			customs[int(pick["seed"])] = pick
			return {"seed": int(pick["seed"]), "first": false}
		# Nothing of this Season's is ready yet: a serpent wears one of the ready-made new-art
		# serpents instead of the old drawing (other bodies keep the game's own generator).
		var st := _unused_starter_if_serpent(fallback_seed)
		if not st.is_empty():
			customs[int(st["seed"])] = st
			return {"seed": int(st["seed"]), "first": false}
		# Great Cats and Great Apes likewise never come in the old drawing.
		var cat := _dressed_cat_or_ape(fallback_seed)
		if not cat.is_empty():
			customs[fallback_seed] = cat
			return {"seed": fallback_seed, "first": false}
	return {"seed": fallback_seed, "first": first, "art_only": true}


## If the game's own generator would make a serpent from this seed, a ready-made new-art serpent
## that hasn't come this Season, else {}. Depends only on the seed and the lore, so a loaded save
## chooses the same.
func _unused_starter_if_serpent(seed_value: int) -> Dictionary:
	var probe = Beast.new()
	probe.generate_from(seed_value, false, true)
	var is_serpent: bool = probe.base_id == "serpent"
	probe.free()
	if not is_serpent:
		return {}
	var first_seed := int(SeasonBeasts.first_beast(int(sim.season_seed)).get("seed", -1))
	for st in SeasonBeasts.starters(int(sim.season_seed)):
		if int(st["seed"]) != first_seed and not lore.has(int(st["seed"])):
			return st
	return {}


## If the game's own generator would make a cat or ape from this seed, that seed in ready-made
## new art (season_beasts.gd dressed), else {}.
func _dressed_cat_or_ape(seed_value: int) -> Dictionary:
	var probe = Beast.new()
	probe.generate_from(seed_value, false, true)
	var base: String = probe.base_id
	probe.free()
	return SeasonBeasts.dressed(seed_value, base) if base in ["cat", "ape"] else {}


## The next of this Season's rendered beasts that hasn't come yet, or {} if none is ready. A
## loaded save replays the picks it recorded instead of looking at what is on disk now.
func _next_season_beast() -> Dictionary:
	var recorded = sim.get("season_beast_replay")
	if recorded is Array and season_picks.size() < recorded.size():
		var r = recorded[season_picks.size()]
		return r if r is Dictionary else {}
	var used := {}
	for p in season_picks:
		if p is Dictionary and not p.is_empty():
			used[str(p.get("id", ""))] = true
	for spec in SeasonBeasts.ready_list(int(sim.season_seed)):
		if not used.has(str(spec["id"])) and not lore.has(int(spec["seed"])):
			return spec
	return {}


func _ensure_lore(b) -> void:
	if not lore.has(b.seed_value):
		lore[b.seed_value] = {"title": b.title, "name": b.beast_name, "known": {}, "disproved": {}, "believed": "",
			"tame": 0.0, "visits": 0, "fate": "", "pact": "", "base": b.base_id, "mind": BeastMind.blank()}


func road_beast(seed_value: int, rival_id: int, amount: float) -> String:
	var b = _build({"seed": seed_value, "first": false})
	var info: Dictionary = lore[seed_value]
	info["fate"] = "on the road"
	info["escort_rival"] = rival_id
	info["escort_wound"] = amount
	var title: String = b.beast_name
	b.free()
	return title


func prepare_road_pursuit(seed_value: int) -> bool:
	var info: Dictionary = lore.get(seed_value, {})
	if info.is_empty() or info["fate"] != "escaped" or int(info["visits"]) > 0:
		return false
	if pending != null or sim.combat.beast != null or sim.beast_at >= 0.0 or sim.beasts_seen == 0:
		return false
	sim.beast_at = sim.total_minutes + 120.0
	pending = {"seed": seed_value, "first": false}
	var b = _build(pending)
	_omens_for(b)
	b.free()
	return true


## F1 menu: the next beast is this hand-made one (combat.summon_beast() then brings it at once).
func queue_custom(spec: Dictionary) -> void:
	var s := int(spec.get("seed", 1))
	customs[s] = spec
	pending = {"seed": s, "first": false}
	omens.clear()


## combat.summon_beast() takes the prepared beast (or makes one on the spot, e.g. the B key).
func take_pending_beast():
	var spec: Dictionary = pending if pending != null else _choose_next()
	pending = null
	omens.clear()
	var b = _build(spec)
	var L: Dictionary = lore[b.seed_value]
	L["visits"] = int(L["visits"]) + 1
	b.visits = int(L["visits"])
	b.escort_rival = int(L.get("escort_rival", -1))
	if b.escort_rival >= 0:
		var old_wound: float = L.get("escort_wound", 0.0)
		b.wounders[b.escort_rival] = old_wound
		if b.visits == 1:
			b.wounds["cut"] = old_wound
		b.notes.append("An old scar marks its flank.")
	approach.clear()
	_noted.clear()
	seal_progress = 0.0
	# A beast that escaped half-sealed comes back with the old talismans still on it.
	var half: float = float(L.get("half_sealed", 0.0))
	if half > 0.0:
		seal_progress = half * 0.6
		b.seal_frac = seal_progress
		b.title = "%s, the one we almost sealed" % b.title
	bargained_this_visit = false
	_ability_acc = 0.0
	# Its mind: what it has come for this time, from what it wants and what it remembers.
	if not L.has("mind"):
		L["mind"] = BeastMind.blank()
	b.brain = BeastMind.new(b, L["mind"])
	b.brain.choose_goal()
	return b


func arrival_facts(b) -> Dictionary:
	match D.BASES[b.base_id]["arrive"]:
		"well":
			return {"place":"well", "action":"heaves itself up out of the well"}
		"sky":
			return {"place":"courtyard", "action":"drops out of the sky into the courtyard"}
	return {"place":"gate", "action":"comes through the Mountain Gate"}


func arrival_text(b) -> String:
	var how: String = arrival_facts(b).action
	var again := " It has come back." if b.visits > 1 else ""
	var rival = sim.by_id.get(b.escort_rival)
	if rival != null and not rival.dead and not rival.gone and sim.cast.has(rival):
		again += " It sniffs the air, searching for %s." % rival.short_name()
	var why := ""
	if b.brain != null and b.brain.goal != "":
		why = " It %s: %s." % [b.brain._looks_like(), b.brain.intent_text()]
	return "[b]A %s %s![/b]%s %s%s" % [b.beast_name, how, again, b.description(), why]


# ================================================================ during the fight

## Called once per combat round while the beast is in the temple, before the blows.
func round_start(b, near: Array) -> void:
	if _guardian_beast_meets(b):
		return
	_pick_approaches(b, near)
	_abilities(b)
	_speak(b)
	_watch_for_weakness(b)


## Who does what. Most fight. The pious seal a weakened beast; the curious and kind try to
## tame a curious one (guess who tries this first); the Prior talks to a speaking one.
func _pick_approaches(b, near: Array) -> void:
	var L: Dictionary = lore[b.seed_value]
	for d in near:
		if d.activity != "fight_beast" or approach.has(d.id):
			continue
		var a := "fight"
		if b.intelligence == "speaking" and not bargained_this_visit and (d.role == "prior" or d.tv("sociability") > 0.75):
			a = "bargain"
		elif D.TEMPERAMENTS[b.temperament]["tame"] > 0.2 and d.tv("curiosity") + d.tv("kindness") > 1.3 - float(L["tame"]) * 0.3:
			a = "tame"
		elif d.tv("piety") > 0.7 and b.health() < 0.6 and _arm_with_talisman(d):
			a = "seal"
		approach[d.id] = a
		match a:
			"tame":
				d.say("Shh. Shhh. Good beast.")
				sim.log_event("%s puts down their staff and walks slowly toward the %s, hand out." % [sim.link(d), b.beast_name], true)
			"seal":
				d.say("Hold it still!")
				sim.log_event("%s unrolls a yellow talisman and begins the sealing chant." % sim.link(d), true)
	# A weakened beast tips the pious toward sealing even mid-fight.
	if b.health() < 0.5:
		for d in near:
			if approach.get(d.id, "") == "fight" and d.tv("piety") > 0.7 and rng.randf() < 0.2 and _arm_with_talisman(d):
				approach[d.id] = "seal"
				sim.log_event("%s stops fighting: \"Don't kill it. Seal it!\" Out comes a talisman." % sim.link(d), true)


## True the first time a combat note comes up this visit, so the feed explains it once, not every blow.
func first_note(note: String) -> bool:
	if note == "" or _noted.has(note):
		return false
	_noted[note] = true
	return true


func is_peaceful(d) -> bool:
	var a: String = approach.get(d.id, "fight")
	return a == "tame" or a == "bargain" or a == "seal"


## What happens instead of a blow for disciples with another approach. Returns true if handled.
func act(d, b) -> bool:
	match approach.get(d.id, "fight"):
		"seal":
			_seal_step(d, b)
			return true
		"tame":
			_tame_step(d, b)
			return true
		"bargain":
			_bargain(d, b)
			return true
	return _try_weakness(d, b)


# ---------------------------------------------------------------- weaknesses in use (§2f)

func _try_weakness(d, b) -> bool:
	var L: Dictionary = lore[b.seed_value]
	var options: Array = L["known"].keys().filter(func(w): return D.WEAKNESSES[w]["use"] != "")
	if L["believed"] != "" and not L["disproved"].has(L["believed"]):
		options.append(L["believed"])
	if options.is_empty() or rng.randf() > 0.3:
		return false
	var w: String = options[rng.randi_range(0, options.size() - 1)]
	var info: Dictionary = D.WEAKNESSES[w]
	if w == "laughter" and d.tv("sociability") < 0.5:
		return false
	sim.log_event("%s %s %s!" % [sim.link(d), info["use"], b.label()], true)
	if not b.weaknesses.has(w):
		L["disproved"][w] = true
		L["believed"] = ""
		sim.log_event("Nothing happens. The %s looks at %s, unimpressed. The villagers were wrong." % [b.beast_name, sim.link(d)], true)
		d.face -= 0.05
		return true
	b.stunned = 1
	if b.brain != null:
		b.brain.note_fear(w)
		if b.brain.scared_of(w) and b.state == "hunting":
			sim.log_event("The %s remembers %s from last time." % [b.beast_name, info["name"]], true)
			drive_off(b, "%s, which it has learned to dread" % info["name"])
			return true
	var amount: float = 0.07 * float(info["mult"]) * (0.6 + d.combat_skill())
	b.take_move_hit({"dmg": "internal", "signature": true}, amount, d)
	sim.log_event("The %s %s." % [b.beast_name, info["flinch"]], true)
	if b.health() < 0.5 and rng.randf() < 0.12 and b.state == "hunting":
		drive_off(b, "%s and %s" % [D.WEAKNESSES[w]["name"], sim.link(d)])
	return true


## Watching it flinch: real weaknesses sometimes show themselves (the drum tower, a rooster, sunlight).
func _watch_for_weakness(b) -> void:
	var L: Dictionary = lore[b.seed_value]
	if rng.randf() > 0.02:
		return
	var hidden: Array = b.weaknesses.filter(func(w): return not L["known"].has(w) and w != "cut_horn")
	if hidden.is_empty():
		return
	var w: String = hidden[rng.randi_range(0, hidden.size() - 1)]
	if w == "sunlight" and not b.is_day():
		return
	var flinch: String = D.WEAKNESSES[w]["flinch"]
	if flinch == "":
		return
	sim.log_event("By chance, the %s %s. Everyone saw it." % [b.beast_name, flinch], true)
	learn(b, w, "watching it", null)


# ---------------------------------------------------------------- sealing (§4: seal it with talismans)

## An NPC who wants to seal needs a talisman: one in their sleeve, or one fetched from the box.
func _arm_with_talisman(d) -> bool:
	var r = sim.get("rituals")
	if r == null:
		return true
	if r.talismans_of(d) > 0:
		return true
	if r.take_talisman(d):
		sim.log_event("%s runs to the talisman box by the altar and comes back with a yellow strip." % sim.link(d), true)
		return true
	return false


var _seal_rounds := {}   # sealer id -> rounds chanted on the current talisman


func _seal_step(d, b) -> void:
	var r = sim.get("rituals")
	if r != null:
		if r.talismans_of(d) <= 0:
			approach[d.id] = "fight"
			d.say("No more talismans!")
			sim.log_event("%s has no talisman left and picks up a staff instead." % sim.link(d), true)
			return
		_seal_rounds[d.id] = int(_seal_rounds.get(d.id, 0)) + 1
		if int(_seal_rounds[d.id]) >= r.SEAL_ROUNDS_PER_TALISMAN:
			_seal_rounds[d.id] = 0
			r.burn_talisman(d)
			sim.log_event("A talisman in %s's hand flares and burns to ash. (%d left)" % [sim.link(d), r.talismans_of(d)], true)
	var weak_bonus: float = (1.0 - b.health()) * 0.08
	var gain: float = 0.015 + 0.04 * d.tv("piety") + weak_bonus
	if sim.focus.get("blessing", "") == "combat":
		gain *= 1.2
	var q0: int = b.seal_quarters()
	seal_progress += gain
	b.seal_frac = minf(seal_progress, 1.0)
	if b.seal_quarters() > q0 and seal_progress < 1.0:
		var how: Array = ["", "A talisman sticks to the %s's hide. It shakes its head, annoyed.",
			"More talismans cling to the %s. It moves slower now, and its blows land softer.",
			"The %s is half-wrapped in yellow paper, sluggish and weak. One more push!"]
		sim.log_event(how[b.seal_quarters()] % b.beast_name, true)
	if seal_progress >= 1.0 and (b.state == "hunting" or b.state == "fleeing"):
		_sealed(b, d)


func _sealed(b, by) -> void:
	var v := seal_into_vessel(b, by)
	if v.is_empty():
		return
	b.state = "sealed"
	b.path.clear()
	var L: Dictionary = lore[b.seed_value]
	L["fate"] = "sealed"
	var sealers: Array = []
	for id in approach.keys():
		if approach[id] == "seal":
			var s = sim.by_id[id]
			sealers.append(s.short_name())
			s.fame += 0.25
	sealed.append(b.title)
	# Beasts are sealed into a vessel, not under the temple (that is for demons): whatever the
	# sealer has in hand. A sword drinks its strength; anything else becomes contraband.
	L["vessel"] = v["name"]
	for id in approach.keys():
		if approach[id] == "seal":
			sim.by_id[id].add_memory("Sealed the %s into %s." % [b.beast_name, v["name"]], 1.0)
	sim.log_event("[b]The %s is sealed![/b] Yellow talismans flare and it pours, roaring, into %s. Sealers: %s." % [b.beast_name, v["name"], ", ".join(PackedStringArray(sealers))], true)
	sim.log_event(v["line"], true)
	sim.notices.append({"kind": "heroes", "title": "SEALED", "by": by.full_title(),
		"text": "SEALED. The %s is now inside %s. Please not to open. Please not to shake. Please not to remove talismans for any reason, even if they are ugly." % [b.beast_name, v["name"]]})
	sim.notices_version += 1
	chronicle_add("%s was sealed into %s by %s." % [b.title, v["name"], ", ".join(PackedStringArray(sealers))])


## What a beast can be sealed into, and which temperaments are drawn to what.
const VESSEL_OBJECTS := {"statue": "the stone statue", "urn": "a bronze urn", "stele": "the old stele", "lantern_post": "a stone lantern",
	"bell": "the temple bell", "mirror": "a bronze mirror", "burner": "the great incense burner", "tree": "an old tree",
	"well": "the well", "woodpile": "the woodpile", "board": "the notice board", "desk": "a writing desk", "painting": "a hanging painting",
	"log": "the hollow log", "stove": "the kitchen stove"}
const VESSEL_TASTE := {
	"territorial": ["statue", "stele", "bell", "well", "tree"],
	"hungry": ["urn", "stove", "burner", "woodpile", "gourd"],
	"cunning": ["blade", "mirror", "desk"],
	"curious": ["tool", "item", "board", "painting"],
	"vengeful": ["blade"],
	"sorrowful": ["painting", "mirror", "tree", "item"],
}
var vessels: Array = []   # {beast, seed, kind, name, holder (person id), tile, item}
var tempted := {}         # person id -> {"amt": 0..1+, "v": vessel dict, or "demon" for the Array's prisoner}

## What sealed things say. {bn} is the beast's name.
const WHISPERS := {
	"plea": ["Little monk. Little monk. Is very dark in here.", "One talisman, peeled off. Is all. Is nothing.",
		"I can smell the kitchen from here. Let me out and I share.", "You have kind face. Kind face opens doors."],
	"order": ["Come back tonight. When the Bell sleeps. Bring a yellow paper.", "At night. Alone. Peel the red one first.",
		"Do not tell the Elders. Elders are boring. Come at the Hour of the Rat.", "Move me nearer the gate. Then come back at night."],
	"bribe": ["I know where the Elder hides the good tea.", "Free me and I teach you the Tiger Step. Real one.",
		"Your rival will trip tomorrow. I can make it two days.", "I know the name of who stole your thing."],
	"demon": ["The stone is cracking. Help it along.", "One scratch on the inscription. Only one.", "They feed the nodes and starve you. Why?",
		"Under the temple is very old and very patient. And very generous."],
}


func _vessel_spot(v: Dictionary) -> Vector2i:
	if v.has("tile"):
		return v["tile"]
	var h = sim.by_id.get(int(v.get("holder", -1)))
	if v.has("item"):
		for d in sim.cast:
			if _holds_vessel(d,v.item):
				return d.tile
		return Vector2i(-99, -99)
	return h.tile if h != null and not h.get("dead") else Vector2i(-99, -99)


## Sealed things talk. About once an hour each vessel whispers to someone near it: pleas,
## bribes, and instructions to come back at night with a talisman. NPCs who listen grow
## tempted; the tempted go at night. The demon under the temple whispers near the Array's nodes.
func tick_whispers() -> void:
	for v in vessels.duplicate():
		if rng.randf() > 1.0 / 75.0:
			continue
		var at: Vector2i = _vessel_spot(v)
		if at.x < -50:
			continue
		var near: Array = sim.cast.filter(func(d): return not d.is_down() and not d.asleep and absi(d.tile.x - at.x) + absi(d.tile.y - at.y) <= 3)
		if near.is_empty():
			continue
		_whisper(near[rng.randi_range(0, near.size() - 1)], v, v["beast"], v["name"])
	var st = sim.get("structures")
	var arr = st.get("array") if st != null else null
	if arr != null and arr.sealed_thing != "" and not arr.nodes.is_empty() and rng.randf() < 1.0 / 120.0:
		var i: int = rng.randi_range(0, arr.nodes.size() - 1)
		var nt: Vector2i = arr.nodes[i]["tile"]
		var near2: Array = sim.cast.filter(func(d): return not d.is_down() and absi(d.tile.x - nt.x) + absi(d.tile.y - nt.y) <= 4)
		if not near2.is_empty():
			_whisper(near2[rng.randi_range(0, near2.size() - 1)], "demon", arr.sealed_thing, "the %s" % arr.nodes[i]["name"])
	if _night():
		_tempted_act()


func _night() -> bool:
	var m: float = sim.minute_of_day()
	return m >= 22.0 * 60.0 or m < 4.0 * 60.0


func _whisper(d, v, who_name: String, from_name: String) -> void:
	var kind: String = "demon" if v is String else ["plea", "order", "bribe"][rng.randi_range(0, 2)]
	var line: String = WHISPERS[kind][rng.randi_range(0, WHISPERS[kind].size() - 1)]
	var pl = sim.mode.player if sim.get("mode") != null and sim.mode != null else null
	# Only the listener hears it: private, except when you are the one listening.
	sim.log_event("A voice from %s whispers to %s: [i]\"%s\"[/i]" % [from_name, sim.link(d), line], d == pl)
	if d == pl and d.get("controlled"):
		return   # the player decides for themself
	# Who listens: the curious, the greedy and the unhappy; the pious plug their ears.
	var pull: float = 0.15 + 0.25 * d.tv("curiosity") + 0.25 * d.tv("greed") - 0.35 * d.tv("piety") - 0.2 * d.mood
	if d.role in ["elder", "prior"]:
		pull -= 0.25
	if pull <= 0.0:
		if rng.randf() < 0.5:
			d.say("(covers ears) Not listening!")
		return
	var t: Dictionary = tempted.get(d.id, {"amt": 0.0, "v": v})
	t["amt"] = float(t["amt"]) + pull
	t["v"] = v
	tempted[d.id] = t
	d.add_memory("Something in %s spoke to me." % from_name, 0.4)


## The most tempted person slips out at night to do what the voice asked.
func _tempted_act() -> void:
	for id in tempted.keys():
		var t: Dictionary = tempted[id]
		if float(t["amt"]) < 1.0 or not sim.by_id.has(id):
			continue
		var d = sim.by_id[id]
		if d.is_down() or d.get("dead") or d.get("controlled") or d.activity == "unseal":
			continue
		var r = sim.get("rituals")
		if r != null and r.talismans_of(d) <= 0 and not r.take_talisman(d):
			continue
		t["amt"] = 0.0
		d.asleep = false
		if t["v"] is String:
			var arr = sim.structures.array
			var i: int = rng.randi_range(0, arr.nodes.size() - 1)
			d.plan = [{"walk": _walkable_beside(arr.nodes[i]["tile"]), "text": "Walking somewhere, eyes glassy"},
				{"act": "unseal", "mins": 15.0, "text": "Scratching at the stone", "done": func(): arr.sabotage(i, 0.25, d)}]
		else:
			var v: Dictionary = t["v"]
			var at: Vector2i = _vessel_spot(v)
			if at.x < -50:
				continue
			d.plan = [{"walk": _walkable_beside(at), "text": "Creeping out in the dark"},
				{"act": "unseal", "mins": 20.0, "text": "Peeling at a talisman", "done": func(): _npc_unseal(d, v)}]
		sim.log_event("%s gets up in the night, eyes a little glassy, and slips out." % sim.link(d), false)
		d._next_step()
		return


func _npc_unseal(d, v: Dictionary) -> void:
	if not vessels.has(v):
		return
	var res := try_unseal(d, v)
	if res == "freed" or res == "failed":
		for o in sim.cast:
			if o != d and not o.dead and not o.gone and not o.asleep and not o.is_down() and sim.crime.dist(o.tile,d.tile) <= 5 and sim.map.in_view(o.tile,d.tile):
				var action := "break" if res == "freed" else "try to break"
				sim.log_event("%s saw %s %s a seal in the night." % [sim.link(o), sim.link(d), action], true)
				if sim.get("elders") != null:
					sim.elders.summon(d, "breaking a seal at night" if res == "freed" else "trying to break a seal at night", 0.15)
				break


func _walkable_beside(t: Vector2i) -> Vector2i:
	if sim.map.walkable(t):
		return t
	for off in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		if sim.map.walkable(t + off):
			return t + off
	return t


## Sealed beasts go into a vessel, never under the temple (that is for demons). The vessel is
## picked at random from what is at hand (the sealer's and bystanders' blades, tools and
## carried things, and objects nearby), weighted by what this beast's temperament is drawn to.
func seal_into_vessel(b, by) -> Dictionary:
	var bn: String = b.beast_name
	var taste: Array = VESSEL_TASTE.get(b.temperament, [])
	var worst = null
	var worst_w := 0.0
	for id in b.wounders.keys():
		if float(b.wounders[id]) > worst_w and sim.by_id.has(id):
			worst_w = float(b.wounders[id])
			worst = sim.by_id[id]
	var cands: Array = []   # [weight, kind, person, extra]
	var people: Array = [by]
	for d in sim.cast:
		if d != by and not d.is_down() and absi(d.tile.x - b.tile.x) + absi(d.tile.y - b.tile.y) <= 3:
			people.append(d)
	for d in people:
		var near_w: float = 1.0 if d == by else 0.5
		if d.blade != null and not d.blade.has("sealed_beast"):
			var w: float = near_w * (3.0 if taste.has("blade") else 1.0)
			if b.temperament == "vengeful" and d == worst:
				w *= 4.0
			cands.append([w, "blade", d, null])
		var g = sim.get("gear")
		var h = g.hand_of(d) if g != null else null
		if h != null and h.kind in ["broom", "bucket", "hoe", "trowel", "pruners", "rake", "hatchet", "knife"]:
			cands.append([near_w * (3.0 if taste.has("tool") else 1.0), "tool", d, h])
		if d.carrying != null and not d.carrying.has("sealed_beast") and _holds_vessel(d,d.carrying):
			cands.append([near_w * (3.0 if taste.has("item") else 1.0), "item", d, d.carrying])
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var t: Vector2i = b.tile + Vector2i(dx, dy)
			var o: String = sim.map.objects.get(t, "")
			if VESSEL_OBJECTS.has(o) and not _vessel_at(t):
				cands.append([0.6 * (3.0 if taste.has(o) else 1.0), "object", null, t])
	cands.append([0.5 * (3.0 if taste.has("gourd") else 1.0), "gourd", by, null])
	var total := 0.0
	for c in cands:
		total += float(c[0])
	var roll := rng.randf() * total
	var pick: Array = cands[cands.size() - 1]
	for c in cands:
		roll -= float(c[0])
		if roll <= 0.0:
			pick = c
			break
	var who = pick[2]
	var v := {"beast": bn, "seed": b.seed_value, "kind": pick[1], "holder": who.id if who != null else -1}
	match pick[1]:
		"blade":
			who.blade["sealed_beast"] = bn
			who.blade["name"] = "%s (the %s within)" % [str(who.blade["name"]).split(" (the ")[0], bn]
			v["name"] = "%s's blade" % who.short_name()
			v["line"] = "The %s now lives in %s's blade. It hums, heavier and hungrier. Its cuts will bite deeper." % [bn, who.short_name()]
		"tool":
			var held: Dictionary = pick[3]
			var tl: String = str(held["name"])
			v["item"] = _vessel_item(who, "%s (the %s sealed inside)" % [tl.capitalize(), bn], bn, true)
			if v.item.is_empty():
				return {}
			v.item.source_gear_uid = held.uid
			sim.gear.hands.erase(who.id)
			sim.gear._changed()
			v["name"] = "%s's %s" % [who.short_name(), tl]
			v["line"] = "The %s is sealed inside %s's %s. It rattles. The Elders will not like this." % [bn, who.short_name(), tl]
		"item":
			var c: Dictionary = pick[3]
			var base_name: String = str(c["name"]).split(" (the ")[0]
			c["sealed_beast"] = bn
			c["contraband"] = true
			c["name"] = "%s (the %s sealed inside)" % [base_name, bn]
			sim.item_world.get_item(c.item_id).name = c.name
			v["item"] = c
			v["name"] = "the %s %s was carrying" % [base_name, who.short_name()]
			v["line"] = "The %s is sealed inside the %s. It twitches now and then." % [bn, base_name]
		"object":
			var t: Vector2i = pick[3]
			var on: String = VESSEL_OBJECTS[sim.map.objects[t]]
			v["tile"] = t
			v["name"] = on
			v["line"] = "The %s is sealed inside %s. Talismans are pasted all over it. Sometimes, at night, it creaks." % [bn, on]
		_:
			v["item"] = _vessel_item(who, "sealing gourd (the %s inside)" % bn, bn, false)
			if v.item.is_empty():
				return {}
			v["name"] = "a clay gourd"
			v["line"] = "%s stoppers the gourd and binds it in red string. It hangs at their belt." % who.short_name()
	vessels.append(v)
	return v


func _vessel_at(t: Vector2i) -> bool:
	for v in vessels:
		if v.get("tile", Vector2i(-99, -99)) == t:
			return true
	return false


## The vessels this person could try to unseal: their own blade and belongings, or one at a tile.
func vessels_for(d, t := Vector2i(-99, -99)) -> Array:
	var out: Array = []
	for v in vessels:
		if v.get("tile", Vector2i(-99, -99)) == t and t != Vector2i(-99, -99):
			out.append(v)
		elif v["kind"] == "blade" and v["holder"] == d.id and d.blade != null and d.blade.get("sealed_beast", "") == v["beast"]:
			out.append(v)
		elif v.has("item") and _holds_vessel(d,v.item):
			out.append(v)
	return out


## Breaking a seal takes a talisman and learning. Scripture and breathing decide it; fail and the
## talisman burns and the seal bites back. Succeed and the beast is loose again, right here.
func try_unseal(d, v: Dictionary) -> String:
	if v not in vessels or d.dead or d.gone or d.is_down():
		return "unavailable"
	if v.has("tile"):
		if sim.crime.dist(d.tile,v.tile) > 1:
			return "unavailable"
	elif v not in vessels_for(d):
		return "unavailable"
	var r = sim.get("rituals")
	if r != null and r.talismans_of(d) <= 0:
		return "no_talisman"
	if sim.combat.beast != null:
		return "busy"
	if r != null:
		r.burn_talisman(d)
	var chance: float = 0.1 + 0.55 * float(d.skills.get("scripture", 0.0)) + 0.35 * float(d.skills.get("breathing", 0.0))
	if not sim.roll(d, clampf(chance, 0.05, 0.9)):
		d.take_hit("internal", 0.15)
		sim.log_event("%s tries to break the seal on %s. The talisman burns, and the seal bites back." % [sim.link(d), v["name"]], true)
		return "failed"
	vessels.erase(v)
	match v["kind"]:
		"blade":
			if d.blade != null:
				d.blade.erase("sealed_beast")
				d.blade["name"] = str(d.blade["name"]).split(" (the ")[0]
		"tool", "item", "gourd":
			var it: Dictionary = v["item"]
			it.erase("sealed_beast")
			it["contraband"] = false
			it["name"] = str(it["name"]).split(" (the ")[0]
			sim.item_world.get_item(it.item_id).name = it.name
	var keep_pending = pending
	var keep_omens: Array = omens.duplicate()
	pending = {"seed": int(v["seed"]), "first": false}
	sim.combat.summon_beast(d, v.get("tile", d.tile))
	pending = keep_pending
	omens = keep_omens
	var b = sim.combat.beast
	if b != null:
		lore[b.seed_value]["fate"] = "unsealed"
	sim.log_event("[b]%s breaks the seal on %s![/b] The %s bursts out, very awake and very annoyed." % [sim.link(d), v["name"], v["beast"]], true)
	d.add_memory("Unsealed the %s from %s." % [v["beast"], v["name"]], 0.9)
	return "freed"


func _holds_vessel(d, it: Dictionary) -> bool:
	var id: String = it.get("item_id","")
	return sim.item_world.contains(id,sim.item_world.worn_by(d.id)) or (d.carrying == it and sim.item_world.contains(id,sim.item_world.pouch_of(d.id)))


func _vessel_item(by, item_name: String, bn: String, contraband: bool) -> Dictionary:
	_trophy_id += 1
	var it := {"id": _trophy_id, "name": item_name, "value": 30, "owner": by.id if contraband else Item.TEMPLE,
		"mark": "talisman-bound", "location": "worn", "missed": false,
		"sealed_beast": bn, "contraband": contraband}
	var dest: String = sim.item_world.worn_by(by.id)
	return it if sim.register_legacy_item(it,dest) else {}


## A confiscated vessel stays physically with the Elder who took it.
func check_contraband() -> void:
	var elders: Array = sim.cast.filter(func(e): return e.role in ["elder","prior"] and not e.dead and not e.gone and not e.asleep and not e.is_down() and e.fight == null)
	for it in sim.items:
		if not it.get("contraband",false) or not it.has("sealed_beast"):
			continue
		var physical = sim.item_world.get_item(it.get("item_id",""))
		if physical == null:
			continue
		var d = sim.by_id.get(sim.item_world.holder_person(physical))
		if d == null or d not in sim.cast or d.dead or d.gone or not _holds_vessel(d,it):
			continue
		var nearby := elders.filter(func(e): return e != d and sim.crime.dist(e.tile,d.tile) <= 1 and sim.map.in_view(e.tile,d.tile))
		if nearby.is_empty() or rng.randf() > 0.35:
			continue
		var e = nearby[rng.randi_range(0,nearby.size()-1)]
		if not sim.item_world.move_from(it.item_id,physical.holder,sim.item_world.worn_by(e.id),e.id,"confiscate"):
			continue
		if d.carrying == it:
			d.carrying = null
		var owner = sim.by_id.get(it.owner)
		if owner != null:
			owner.items.erase(it)
		sim.item_world.set_owner(it.item_id,Item.TEMPLE,"confiscation")
		it.owner = Item.TEMPLE
		it.location = "held by " + e.short_name()
		it.contraband = false
		for v in vessels:
			if v.get("item") == it:
				v.holder = e.id
		sim.log_event("%s takes the sealed %s from %s." % [sim.link(e),it.name,sim.link(d)],true)
		d.add_memory("The Elders took away the %s." % it.name,0.6)
		if sim.get("elders") != null and sim.elders.has_method("summon"):
			sim.elders.summon(d,"keeping a sealed beast in a %s" % it.name.split(" (the ")[0].to_lower(),0.05)


# ---------------------------------------------------------------- taming (§4: rare and dangerous)

func _tame_step(d, b) -> void:
	var L: Dictionary = lore[b.seed_value]
	var t := float(D.TEMPERAMENTS[b.temperament]["tame"])
	var gain: float = 0.01 + 0.05 * t * (d.tv("kindness") + d.tv("curiosity")) * (1.5 if b.health() < 0.7 else 1.0)
	L["tame"] = minf(1.0, float(L["tame"]) + gain)
	if b.brain != null:
		b.brain.note_kindness(d)
	if rng.randf() < 0.15:
		var lines := ["%s offers the %s a steamed bun. It sniffs it.", "%s hums an old lullaby at the %s. It tilts its head.",
			"%s scratches the %s behind where its ear would be. It lets them.", "%s sits down in front of the %s and just waits."]
		sim.log_event(lines[rng.randi_range(0, lines.size() - 1)] % [sim.link(d), b.beast_name], true)
	if float(L["tame"]) >= 1.0:
		_tamed(b, d)


func _tamed(b, d) -> void:
	b.state = "tamed"
	var L: Dictionary = lore[b.seed_value]
	L["fate"] = "tamed"
	d.fame += 0.4
	d.mood = minf(1.0, d.mood + 0.5)
	d.add_memory("Tamed the %s. It knows my name now." % b.beast_name, 1.0)
	b.say("...")
	sim.log_event("[b]The %s lays its head at %s's feet.[/b] It is tamed. It will guard the mountain paths now, and comes when %s whistles." % [b.beast_name, sim.link(d), d.given_name], true)
	sim.notices.append({"kind": "heroes", "title": "NEW TEMPLE MEMBER", "by": "the Prior",
		"text": "NEW TEMPLE MEMBER. The %s is now friend of temple. Please not to feed it disciples. Please not to feed it at all without asking %s." % [b.beast_name, d.full_title()]})
	sim.notices_version += 1
	chronicle_add("%s was tamed by %s, against all advice." % [b.title, d.short_name()])
	for id in approach.keys():
		var o = sim.by_id[id]
		if o != d and approach[id] == "fight" and o.tv("pride") > 0.6:
			o.add_grudge(d, 0.1, "stole my glory by being nice to it")


## When the beast hits a would-be tamer, some trust is lost on both sides.
func on_beast_hit(b, d) -> void:
	if approach.get(d.id, "") == "tame":
		var L: Dictionary = lore[b.seed_value]
		L["tame"] = maxf(0.0, float(L["tame"]) - 0.1)
		if d.health() < 0.5:
			approach[d.id] = "fight"
			sim.log_event("%s picks their staff back up. Some friendships take longer." % sim.link(d), true)


## Beasts mostly leave a calm would-be tamer alone once trust has started.
func spares(b, d) -> bool:
	if approach.get(d.id, "") != "tame":
		return false
	return rng.randf() < float(lore[b.seed_value]["tame"]) + 0.2


# ---------------------------------------------------------------- bargaining (§4: speaking beasts)

func _bargain(d, b) -> void:
	bargained_this_visit = true
	approach[d.id] = "fight"
	var w: Dictionary = D.WANTS.get(b.want, D.WANTS["food"])
	b.say(w["ask"])
	sim.log_event("%s steps forward and bows to the %s. \"What do you want?\"" % [sim.link(d), b.beast_name], true)
	sim.log_event("The %s speaks: \"%s\"" % [b.beast_name, w["ask"]], true)
	if b.want == "revenge":
		var worst := -1
		var dmg := 0.0
		for id in b.wounders.keys():
			if float(b.wounders[id]) > dmg:
				dmg = float(b.wounders[id])
				worst = id
		if worst >= 0:
			var who = sim.by_id[worst]
			sim.log_event("%s refuses: \"The temple does not give up its own.\" %s looks grateful, and slightly worried." % [sim.link(d), sim.link(who)], true)
			who.add_affection(d, 0.2, "bargained with the beast to keep me safe")
		else:
			sim.log_event("%s refuses. The %s is angrier than before." % [sim.link(d), b.beast_name], true)
		b.skill += 0.05
		return
	var accept: float = 0.4 + 0.3 * d.tv("kindness") - 0.3 * d.tv("pride") + (0.2 if b.health() > 0.7 else -0.1)
	if rng.randf() < accept:
		b.state = "bargained"
		var L: Dictionary = lore[b.seed_value]
		L["fate"] = "bargained"
		L["pact"] = w["pay"]
		L["want"] = b.want
		L["pact_day"] = sim.day() + 1
		L["pact_paid"] = false
		sim.log_event("[b]A bargain is struck.[/b] %s agrees: %s. The %s turns and goes, almost politely." % [sim.link(d), w["pay"], b.beast_name], true)
		sim.notices.append({"kind": "warning", "title": "PACT", "by": d.full_title(),
			"text": "PACT. The temple promise the %s: %s. Do not break promise. It is the kind that checks." % [b.beast_name, w["pay"]]})
		sim.notices_version += 1
		d.fame += 0.2
		chronicle_add("%s left in peace after %s promised it %s." % [b.title, d.short_name(), w["price"]])
		for o in sim.cast:
			if o.tv("pride") > 0.7 and o.activity == "fight_beast" and o != d:
				o.add_memory("Watched %s make a deal with the %s instead of fighting it." % [d.short_name(), b.beast_name], 0.5)
	else:
		sim.log_event("%s will not pay %s. The %s bares its teeth. Talking is over." % [sim.link(d), w["price"], b.beast_name], true)


func _speak(b) -> void:
	if b.intelligence != "speaking":
		return
	_speech_acc += 1.0
	if _speech_acc < 25.0:
		return
	_speech_acc = 0.0
	var lines := ["Small bald ones. Where is the incense?", "I smell your soup. Is it for me?", "Ring that bell again. I dare you.",
		"I was here before your Buddha. Before your bricks.", "Which of you is the clever one? Come here, clever one."]
	b.say(lines[rng.randi_range(0, lines.size() - 1)])


# ---------------------------------------------------------------- abilities in the temple (§2c, §4)

func _abilities(b) -> void:
	_ability_acc += 1.0
	if _ability_acc < ABILITY_EVERY:
		return
	_ability_acc = 0.0
	var room: String = sim.map.room_name(sim.map.room_at(b.tile))
	var keys: Array = b.abilities.keys()
	if keys.is_empty():
		return
	var k: String = keys[rng.randi_range(0, keys.size() - 1)]
	match k:
		"sorrow_cry":
			sim.log_event("The %s weeps aloud. Across the temple, people stop what they're doing and think of home." % b.beast_name, true)
			for d in sim.cast:
				d.mood = maxf(-1.0, d.mood - 0.08)
		"burning_steps":
			sim.log_event("Smoke rises where the %s walked through the %s." % [b.beast_name, room], true)
		"freeze_well":
			sim.log_event("Frost creeps across the stones. The well has a skin of ice.", true)
		"rot":
			sim.log_event("A smell of rot drifts from the kitchen. The pickles have turned.", true)
		"eat_qi":
			sim.log_event("Everyone near the %s feels their qi drain away like bathwater." % b.beast_name, true)
			for d in sim.cast:
				if absi(d.tile.x - b.tile.x) + absi(d.tile.y - b.tile.y) <= 4:
					d.energy = maxf(0.0, d.energy - 0.1)
		"snuff_lanterns":
			sim.log_event("Every lantern in the %s gutters out at once." % room, true)
		"tremors":
			sim.log_event("The %s stamps. Roof tiles slide and shatter in the courtyard." % b.beast_name, true)
		"storm":
			sim.log_event("Thunder cracks right overhead. A pine by the wall smokes.", true)
		"fog":
			sim.log_event("Fog rolls off the %s and fills the courtyard. Nobody can see their own feet." % b.beast_name, true)
		"mimic":
			var victim = sim.cast[rng.randi_range(0, sim.cast.size() - 1)]
			sim.log_event("The %s calls %s by name, in their mother's voice. %s freezes." % [b.beast_name, sim.link(victim), sim.link(victim)], true)
			victim.mood = maxf(-1.0, victim.mood - 0.15)
			victim.add_memory("The beast spoke to me in my mother's voice.", 0.7)
		"spawn_young":
			sim.log_event("A dozen small copies of the %s skitter out from under it and into the corners." % b.beast_name, true)
		"bell_ring":
			sim.log_event("The %s rings like a struck bell. The real bell in the tower answers by itself." % b.beast_name, true)
		"wild_growth":
			sim.log_event("Vines crack up through the floor of the %s and keep going." % room, true)
		"only_in_reflection":
			sim.log_event("Someone glances into a rain barrel and screams: the %s is right behind them. It isn't, when they turn." % b.beast_name, true)


# ---------------------------------------------------------------- parts lost, trophies (§4)

## Called after every blow round: announce broken parts and hand out trophies.
func process_severed(b) -> void:
	for s in b.severed:
		var p: Dictionary = s["part"]
		var by = s["by"]
		var verb := "severs" if p.get("severed",false) else "cripples"
		if p["kind"] == "eye":
			verb = "puts out"
		var who: String = by.label() if by != null else "Someone"
		var extra: String = b.loss_text(p)
		sim.log_event("[b]%s %s one of the %s's %s![/b] %s" % [who, verb, b.beast_name, D.PART_KINDS[p["kind"]]["name"] + ("s" if b.total(p["kind"]) > 1 else ""), extra], true)
		if p.get("severed",false) and by != null and "items" in by and p["kind"] in ["horn", "tail", "head", "tusk", "wing", "whiskers", "fin", "mane", "spines", "face"]:
			give_trophy(by, b, p["kind"])
		if p["kind"] == "horn" and b.weaknesses.has("cut_horn") and b.intact("horn") == 0 and b.state == "hunting":
			learn(b, "cut_horn", "the fight", by)
			drive_off(b, "the loss of its horn")
	b.severed.clear()


const TROPHY_WORDS := {"horn": "horn", "tail": "tail", "head": "head", "tusk": "tusk", "wing": "wing feathers", "whiskers": "whiskers",
	"fin": "fin", "mane": "mane", "spines": "spines", "face": "face (wrapped in cloth)", "hide": "hide", "core": "beast core", "bone": "bones"}
const TROPHY_VALUE := {"horn": 60, "tail": 25, "head": 50, "tusk": 45, "wing": 30, "whiskers": 35, "fin": 20, "mane": 25,
	"spines": 20, "face": 15, "hide": 40, "core": 120, "bone": 20}


## Award ownership, not teleportation: the part is recoverable on the battlefield.
func give_trophy(d, b, kind: String) -> Dictionary:
	_trophy_id += 1
	var value := int(float(TROPHY_VALUE.get(kind, 20)) * b.value * b.might)
	var tile: Vector2i = b.tile
	# A beast may occupy a broken structure; keep the reward reachable from an actual tile.
	if not sim.map.walkable(tile):
		tile = sim.map.walkable_near(tile)
	if not sim.map.walkable(tile):
		return {}
	var it := {"id": _trophy_id, "name": "%s of the %s" % [TROPHY_WORDS.get(kind, kind), b.beast_name], "value": value,
		"owner": d.id, "mark": "beast blood", "location": "on the ground", "missed": false, "trophy": true, "kind": kind,
		"beast_seed": b.seed_value, "claimed": false}
	var ground_id := "ground:" + str(tile)
	sim.item_world.add_container(ground_id,"ground")
	if not sim.register_legacy_item(it,ground_id):
		return {}
	var drop: Dictionary = sim.gear.make("keepsake")
	drop.name = it.name
	drop.valuable = it
	sim.gear._to_ground(tile,drop)
	sim.gear._changed()
	sim.log_event("The %s lies on the ground at %s, awarded to %s if they recover it." % [it.name,sim.map.room_name(sim.map.room_at(tile)),sim.link(d)],true)
	return it


func drive_off(b, cause: String) -> void:
	if b.state != "hunting":
		return
	b.state = "fleeing"
	b.path.clear()
	lore[b.seed_value]["fate"] = "driven off"
	sim.log_event("[b]The %s is driven off by %s![/b] It flees for the %s." % [b.beast_name, cause, "sky" if b.can_fly() else "gate"], true)


# ---------------------------------------------------------------- endings

func on_escaped(b) -> void:
	var L: Dictionary = lore[b.seed_value]
	if b.brain != null:
		b.brain.remember_visit()
	if b.seal_frac >= 0.25:
		L["half_sealed"] = b.seal_frac
		sim.log_event("The %s escapes with talismans still flapping on its hide. They will hold some of it, for a while." % b.beast_name, true)
		chronicle_add("%s escaped half-sealed, yellow paper still on its hide." % b.title)
	if L["fate"] == "":
		L["fate"] = "escaped"
	if L["fate"] == "driven off":
		chronicle_add("%s was driven from the temple, and swore (probably) to return." % b.title)


func on_slain(b, heroes: Array) -> void:
	var L: Dictionary = lore[b.seed_value]
	L["fate"] = "slain"
	# Trophies: the core goes to whoever hurt it most; hide and bones to the others.
	var best = null
	var best_d := -1.0
	for h in heroes:
		var w := float(b.wounders.get(h.id, 0.0))
		if w > best_d:
			best_d = w
			best = h
	if best != null:
		give_trophy(best, b, "core")
	var others: Array = heroes.filter(func(h): return h != best)
	if not others.is_empty():
		give_trophy(others[rng.randi_range(0, others.size() - 1)], b, "hide")
	statues.append(b.beast_name)
	sim.log_event("The carvers will make a small statue of the %s for the courtyard." % b.beast_name, true)
	var names: Array = heroes.map(func(h): return h.short_name())
	chronicle_add("%s was slain in the temple by %s." % [b.title, ", ".join(PackedStringArray(names))])


func chronicle_add(text: String) -> void:
	chronicle.append({"day": sim.day(), "text": text})
	sim.log_event("[i]Entered in the Chronicle: %s[/i]" % text, true)


# ---------------------------------------------------------------- after the encounter

## A tamed beast guards the mountain paths: when a new beast comes, it may meet it first.
func _guardian_beast_meets(b) -> bool:
	if b.state != "hunting" or _noted.has("guardian_met"):
		return false
	_noted["guardian_met"] = true
	for s in lore.keys():
		var L: Dictionary = lore[s]
		if L["fate"] == "tamed" and int(s) != int(b.seed_value) and rng.randf() < 0.6:
			sim.log_event("[b]The tamed %s comes roaring down the mountain path[/b] and throws itself at the %s!" % [L["name"], b.beast_name], true)
			drive_off(b, "the temple's own %s" % L["name"])
			return true
	return false


## Called each morning: beasts out on the mountain get hungrier; old grudges fade a little.
func minds_new_day() -> void:
	for s in lore.keys():
		var L: Dictionary = lore[s]
		if L.has("mind") and L["fate"] in ["escaped", "driven off", "bargained", "on the road"]:
			BeastMind.new_day(L["mind"])


## Called each morning: pacts made with beasts come due. Pay, or it comes back to collect.
func check_pacts() -> void:
	for s in lore.keys():
		var L: Dictionary = lore[s]
		if L["fate"] != "bargained" or not L.has("pact_day") or sim.day() < int(L["pact_day"]):
			continue
		var broken := ""
		var k = sim.get("kitchen")
		match String(L.get("want", "")):
			"food":
				if not bool(L["pact_paid"]):
					var total := 0.0
					if k != null:
						for bag in k.stores:
							bag["qty"] = float(bag["qty"]) * 0.5
							total += float(bag["qty"])
					L["pact_paid"] = true
					sim.log_event("The %s's price is paid: half the Refectory's stores are carried out to the forest edge. Bowls will be thinner." % L["name"], true)
					if total < 3.0:
						broken = "there was not enough food left to pay"
			"gold":
				if not bool(L["pact_paid"]):
					L["pact_paid"] = true
					for d in sim.cast:
						d.coins = maxi(0, int(d.coins) - 1)
					sim.log_event("The donation box goes to the %s, and everyone chips in a coin to refill it." % L["name"], true)
			"qi":
				if not bool(L["pact_paid"]):
					L["pact_paid"] = true
					for d in sim.cast:
						if int(d.rank_level) >= 1:
							d.qi = maxf(0.0, float(d.qi) - 0.3)
							d.energy = maxf(0.0, d.energy - 0.3)
					sim.log_event("In the night the %s drinks from the meditators. The inner disciples wake grey and empty." % L["name"], true)
			"incense":
				if not sim.incense_lit:
					broken = "nobody burned its incense yesterday"
			_:
				L["pact_paid"] = true
		if broken != "":
			L["fate"] = "escaped"
			L["pact"] = ""
			sim.log_event("[color=#ff9080][b]The pact with the %s is broken[/b][/color]: %s. Something on the mountain is coming back." % [L["name"], broken], true)
			if pending == null and sim.combat.beast == null:
				pending = {"seed": int(s), "first": false}
				sim.beast_at = (sim.day() - 1) * 1440.0 + rng.randf_range(600.0, 1000.0)
			return
