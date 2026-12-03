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

const OMEN_LEAD_MIN := 90.0          # first omen at least this long before arrival, if there's time
const ABILITY_EVERY := 20.0
const RETURN_CHANCE := 0.4

var sim
var rng: RandomNumberGenerator
# combat.gd owns this. Reach it as sim.combat: a back-reference would be a RefCounted cycle (a leak).
var _noted := {}          # combat notes ("passes through", ...) already explained this visit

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
	b.generate_from(int(spec["seed"]), bool(spec["first"]))
	_ensure_lore(b)
	return b


func _choose_next() -> Dictionary:
	var returning: Array = []
	for s in lore.keys():
		if lore[s]["fate"] == "escaped" or lore[s]["fate"] == "driven off":
			returning.append(s)
	if not returning.is_empty() and rng.randf() < RETURN_CHANCE:
		return {"seed": int(returning[rng.randi_range(0, returning.size() - 1)]), "first": false}
	return {"seed": rng.randi(), "first": sim.beasts_seen == 0}


func _ensure_lore(b) -> void:
	if not lore.has(b.seed_value):
		lore[b.seed_value] = {"title": b.title, "name": b.beast_name, "known": {}, "disproved": {}, "believed": "",
			"tame": 0.0, "visits": 0, "fate": "", "pact": "", "base": b.base_id}


## combat.summon_beast() takes the prepared beast (or makes one on the spot, e.g. the B key).
func take_pending_beast():
	var spec: Dictionary = pending if pending != null else _choose_next()
	pending = null
	omens.clear()
	var b = _build(spec)
	var L: Dictionary = lore[b.seed_value]
	L["visits"] = int(L["visits"]) + 1
	b.visits = int(L["visits"])
	approach.clear()
	_noted.clear()
	seal_progress = 0.0
	bargained_this_visit = false
	_ability_acc = 0.0
	return b


func arrival_text(b) -> String:
	var how := "comes through the Mountain Gate"
	match D.BASES[b.base_id]["arrive"]:
		"well":
			how = "heaves itself up out of the well"
		"sky":
			how = "drops out of the sky into the courtyard"
	var again := " It has come back." if b.visits > 1 else ""
	return "[b]A %s %s![/b]%s %s" % [b.beast_name, how, again, b.description()]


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
	seal_progress += gain
	if seal_progress >= 1.0 and (b.state == "hunting" or b.state == "fleeing"):
		_sealed(b, d)


func _sealed(b, by) -> void:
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
			s.add_memory("Sealed the %s under the temple." % b.beast_name, 1.0)
	sealed.append(b.title)
	# The Guardian Array now holds down this beast: if the seal breaks, this is what comes out.
	var st = sim.get("structures")
	if st != null and st.get("array") != null:
		st.array.sealed_thing = "the %s" % b.beast_name
	sim.log_event("[b]The %s is sealed![/b] Yellow talismans flare; it sinks into the stones of the courtyard. Sealers: %s." % [b.beast_name, ", ".join(PackedStringArray(sealers))], true)
	sim.log_event("Something now sleeps under the temple. It may not sleep forever.", true)
	sim.notices.append({"kind": "heroes", "title": "SEALED", "by": by.full_title(),
		"text": "SEALED. The %s is now under the courtyard. Please not to dig. Please not to stamp. Please not to remove talismans for any reason, even if they are ugly." % b.beast_name})
	sim.notices_version += 1
	chronicle_add("%s was sealed beneath the temple by %s." % [b.title, ", ".join(PackedStringArray(sealers))])


# ---------------------------------------------------------------- taming (§4: rare and dangerous)

func _tame_step(d, b) -> void:
	var L: Dictionary = lore[b.seed_value]
	var t := float(D.TEMPERAMENTS[b.temperament]["tame"])
	var gain: float = 0.01 + 0.05 * t * (d.tv("kindness") + d.tv("curiosity")) * (1.5 if b.health() < 0.7 else 1.0)
	L["tame"] = minf(1.0, float(L["tame"]) + gain)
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
			who.add_affection(d, 0.2)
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
		var verb := "severs" if p["kind"] in ["horn", "tail", "arm", "leg", "wing", "head", "tusk", "fin", "whiskers", "spines", "mane"] else "ruins"
		if p["kind"] == "eye":
			verb = "puts out"
		var who: String = by.label() if by != null else "Someone"
		var extra: String = b.loss_text(p)
		sim.log_event("[b]%s %s one of the %s's %s![/b] %s" % [who, verb, b.beast_name, D.PART_KINDS[p["kind"]]["name"] + ("s" if b.total(p["kind"]) > 1 else ""), extra], true)
		if by != null and "items" in by and p["kind"] in ["horn", "tail", "head", "tusk", "wing", "whiskers", "fin", "mane", "spines", "face"]:
			give_trophy(by, b, p["kind"])
		if p["kind"] == "horn" and b.weaknesses.has("cut_horn") and b.intact("horn") == 0 and b.state == "hunting":
			learn(b, "cut_horn", "the fight", by)
			drive_off(b, "the loss of its horn")
	b.severed.clear()


const TROPHY_WORDS := {"horn": "horn", "tail": "tail", "head": "head", "tusk": "tusk", "wing": "wing feathers", "whiskers": "whiskers",
	"fin": "fin", "mane": "mane", "spines": "spines", "face": "face (wrapped in cloth)", "hide": "hide", "core": "beast core", "bone": "bones"}
const TROPHY_VALUE := {"horn": 60, "tail": 25, "head": 50, "tusk": 45, "wing": 30, "whiskers": 35, "fin": 20, "mane": 25,
	"spines": 20, "face": 15, "hide": 40, "core": 120, "bone": 20}


func give_trophy(d, b, kind: String) -> Dictionary:
	_trophy_id += 1
	var value := int(float(TROPHY_VALUE.get(kind, 20)) * b.value * b.scale_f)
	var it := {"id": _trophy_id, "name": "%s of the %s" % [TROPHY_WORDS.get(kind, kind), b.beast_name], "value": value,
		"owner": d.id, "mark": "beast blood", "location": "chest", "missed": false, "trophy": true, "kind": kind}
	d.items.append(it)
	sim.items.append(it)
	d.add_memory("Took the %s as a trophy." % it["name"], 0.7)
	sim.log_event("%s claims the %s as a trophy." % [sim.link(d), it["name"]], true)
	# Who gets the horn is a source of grudges (§4).
	for o in sim.cast:
		if o != d and b.attackers.has(o.id) and o.tv("greed") > 0.65 and value >= 40:
			o.add_grudge(d, 0.2, "took the %s that should be mine" % TROPHY_WORDS.get(kind, kind))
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
		best.add_memory("Hold the core of the %s. It is warm, and hums." % b.beast_name, 0.9)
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
